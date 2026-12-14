"""
gemini_monthly_summary.py
AI-generated narrative summaries of aggregated monthly KPIs.
(This is NOT forecasting and NOT prediction. All AeroTech data is SYNTHETIC.)

What it does
1. Calculates monthly KPIs from PostgreSQL (schema: analytics).
2. Sends each month's KPIs as JSON to Gemini with a strict prompt.
3. Saves results to analytics.ai_monthly_summary plus a CSV backup.
   Months already saved are skipped (cache), so the API is never called twice.
4. Checks every number in each summary against the source KPIs.

Run:  python python/gemini_monthly_summary.py --limit 2    (test with 2 months)
      python python/gemini_monthly_summary.py              (all months)
"""
import argparse
import json
import os
import re
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

import pandas as pd
from dotenv import load_dotenv
from google import genai
from google.genai import types
from sqlalchemy import create_engine, text
from sqlalchemy.engine import URL

sys.stdout.reconfigure(encoding="utf-8", errors="replace")   # avoids Windows print errors

# ------------------------------------------------------------------ settings
ROOT = Path(__file__).resolve().parent.parent
load_dotenv(ROOT / ".env")

API_KEY = os.getenv("GEMINI_API_KEY", "")
if not API_KEY or API_KEY == "paste_your_key_here":
    sys.exit("STOP: no real GEMINI_API_KEY found in .env")
MODELS = [m.strip() for m in os.getenv("GEMINI_MODELS", "gemini-3.5-flash-lite").split(",") if m.strip()]
TEMPERATURE = 0.2          # low = steadier wording
PAUSE_SECONDS = 6          # pause between calls, to respect free-tier per-minute limits

engine = create_engine(URL.create(
    "postgresql+psycopg2",
    username=os.getenv("DB_USER"), password=os.getenv("DB_PASSWORD"),
    host=os.getenv("DB_HOST"), port=int(os.getenv("DB_PORT")),
    database=os.getenv("DB_NAME"),
))
client = genai.Client(api_key=API_KEY)
dead_models = set()        # models that cannot be used any more in this run

SYSTEM_PROMPT = """You write a short monthly management summary for AeroTech Industrial Systems, a fictional company with synthetic data.
You receive one month of KPIs as JSON.
Rules:
- Use ONLY the figures provided in the JSON. Do not invent numbers, causes, reasons, forecasts or predictions.
- Quote numbers exactly as given. Do not calculate new numbers.
- Never mention a figure that is null or missing.
- Money is in US dollars. Percent changes compare with the previous month.
- Write exactly 3 short sentences in plain English:
  1) what happened this month, 2) what stood out, 3) what management should investigate.
- If partial_month is true, say in the first sentence that this month's data is incomplete, do not compare it with the previous month, and do not suggest investigating low totals that come from the missing days.
- Output the 3 sentences only. No title, no bullet points, no markdown."""

# ------------------------------------------------------------------ database
DDL = """
CREATE TABLE IF NOT EXISTS analytics.ai_monthly_summary (
    month_key    VARCHAR(7)  PRIMARY KEY,
    summary_text TEXT        NOT NULL,
    model_name   VARCHAR(60) NOT NULL,
    generated_at TIMESTAMP   NOT NULL,
    check_status VARCHAR(10) NOT NULL,
    check_notes  TEXT
)
"""

Q_COST = """
WITH parts AS (
    SELECT work_order_id, SUM(line_cost) AS parts_cost
    FROM analytics.fact_part_usage
    GROUP BY work_order_id
)
SELECT TO_CHAR(w.completed_at, 'YYYY-MM') AS month_key,
       ROUND(SUM(w.labour_cost + COALESCE(p.parts_cost, 0)), 2) AS maintenance_cost,
       ROUND(COALESCE(SUM(w.downtime_hours) FILTER (WHERE w.maintenance_type = 'Corrective'), 0), 1) AS downtime_hours,
       COUNT(*) FILTER (WHERE w.maintenance_type = 'Corrective') AS failures
FROM analytics.fact_work_order w
LEFT JOIN parts p ON p.work_order_id = w.work_order_id
WHERE w.status = 'Completed'
GROUP BY TO_CHAR(w.completed_at, 'YYYY-MM')
ORDER BY 1
"""

Q_SLA = """
SELECT TO_CHAR(created_at, 'YYYY-MM') AS month_key,
       COUNT(*) AS resolved_requests,
       COUNT(*) FILTER (WHERE EXTRACT(EPOCH FROM (resolved_at - created_at)) / 3600
                              <= sla_resolve_target_hours) AS met_sla
FROM analytics.fact_service_request
WHERE status = 'Resolved'
GROUP BY TO_CHAR(created_at, 'YYYY-MM')
"""

Q_MODEL = """
SELECT month_key, model_name AS top_downtime_model, model_downtime AS top_downtime_model_hours
FROM (
    SELECT TO_CHAR(w.completed_at, 'YYYY-MM') AS month_key,
           e.model_name,
           ROUND(SUM(w.downtime_hours), 1) AS model_downtime,
           ROW_NUMBER() OVER (PARTITION BY TO_CHAR(w.completed_at, 'YYYY-MM')
                              ORDER BY SUM(w.downtime_hours) DESC, e.model_name) AS rn
    FROM analytics.fact_work_order w
    JOIN analytics.dim_equipment e ON e.equipment_id = w.equipment_id
    WHERE w.maintenance_type = 'Corrective' AND w.status = 'Completed'
    GROUP BY TO_CHAR(w.completed_at, 'YYYY-MM'), e.model_name
) t
WHERE rn = 1
"""

Q_LATE = """
SELECT month_key, supplier_name AS late_supplier, late_orders
FROM (
    SELECT TO_CHAR(po.order_date, 'YYYY-MM') AS month_key,
           s.supplier_name,
           COUNT(*) AS late_orders,
           ROW_NUMBER() OVER (PARTITION BY TO_CHAR(po.order_date, 'YYYY-MM')
                              ORDER BY COUNT(*) DESC, s.supplier_name) AS rn
    FROM analytics.fact_purchase_order po
    JOIN analytics.dim_supplier s ON s.supplier_id = po.supplier_id
    WHERE po.status = 'Delivered' AND po.actual_delivery_date > po.promised_delivery_date
    GROUP BY TO_CHAR(po.order_date, 'YYYY-MM'), s.supplier_name
) t
WHERE rn = 1
"""


def build_kpis():
    """One row per month. Date bases follow reports/kpi_dictionary.md."""
    cost = pd.read_sql(Q_COST, engine)
    sla = pd.read_sql(Q_SLA, engine)
    model = pd.read_sql(Q_MODEL, engine)
    late = pd.read_sql(Q_LATE, engine)
    df = (cost.merge(sla, on="month_key", how="left")
              .merge(model, on="month_key", how="left")
              .merge(late, on="month_key", how="left")
              .sort_values("month_key").reset_index(drop=True))
    df["sla_compliance_pct"] = (df["met_sla"] / df["resolved_requests"] * 100).round(1)
    df["cost_change_pct"] = (df["maintenance_cost"].pct_change() * 100).round(1)
    df["downtime_change_pct"] = (df["downtime_hours"].pct_change() * 100).round(1)
    df["failures_change"] = df["failures"].diff()
    df["sla_change_pp"] = df["sla_compliance_pct"].diff().round(1)
    df["partial_month"] = df["month_key"] == df["month_key"].max()   # data ends mid-way through the last month
    return df


def clean(v, as_int=False):
    """Turn empty values into None and numpy numbers into plain Python numbers."""
    if v is None or pd.isna(v):
        return None
    if as_int:
        return int(v)
    return v.item() if hasattr(v, "item") else v


def month_record(row):
    rec = {
        "month": row["month_key"],
        "maintenance_cost_usd": clean(row["maintenance_cost"]),
        "downtime_hours": clean(row["downtime_hours"]),
        "failures": clean(row["failures"], as_int=True),
        "sla_compliance_pct": clean(row["sla_compliance_pct"]),
        "top_downtime_model": clean(row["top_downtime_model"]),
        "top_downtime_model_hours": clean(row["top_downtime_model_hours"]),
        "supplier_with_most_late_deliveries": clean(row["late_supplier"]),
        "that_supplier_late_orders": clean(row["late_orders"], as_int=True),
        "cost_change_vs_prev_month_pct": clean(row["cost_change_pct"]),
        "downtime_change_vs_prev_month_pct": clean(row["downtime_change_pct"]),
        "failures_change_vs_prev_month": clean(row["failures_change"], as_int=True),
        "sla_change_vs_prev_month_pp": clean(row["sla_change_pp"]),
        "partial_month": bool(row["partial_month"]),
    }
    if rec["partial_month"]:        # an incomplete month must not be compared with a full one
        for k in ("cost_change_vs_prev_month_pct", "downtime_change_vs_prev_month_pct",
                  "failures_change_vs_prev_month", "sla_change_vs_prev_month_pp"):
            rec[k] = None
    return rec


# ------------------------------------------------------------------ Gemini
def ask_gemini(kpi):
    """Try each model in order. Returns (model_name, text) or (None, error_message)."""
    last_error = "no model available"
    for model in MODELS:
        if model in dead_models:
            continue
        for attempt in (1, 2):
            try:
                resp = client.models.generate_content(
                    model=model,
                    contents=json.dumps(kpi, ensure_ascii=False),
                    config=types.GenerateContentConfig(
                        system_instruction=SYSTEM_PROMPT, temperature=TEMPERATURE),
                )
                answer = (resp.text or "").strip()
                if answer:
                    return model, answer
                last_error = f"{model}: empty answer"
                break
            except Exception as e:
                msg = str(e)
                last_error = f"{model}: {type(e).__name__}: {msg[:160]}"
                if "429" in msg or "RESOURCE_EXHAUSTED" in msg:
                    if "PerDay" in msg or "per day" in msg.lower():
                        dead_models.add(model)        # daily quota finished: use next model
                        break
                    print("    per-minute limit reached, waiting 35 seconds...")
                    time.sleep(35)
                    continue                          # retry the same model once
                if "404" in msg or "NOT_FOUND" in msg:
                    dead_models.add(model)
                break
    return None, last_error


# ------------------------------------------------------------------ number check
MONTH_NAMES = "January|February|March|April|May|June|July|August|September|October|November|December"


def check_summary(summary, kpi):
    """Every number in the summary must exist in the source KPIs. Returns a list of problems."""
    allowed = [abs(float(v)) for v in kpi.values()
               if isinstance(v, (int, float)) and not isinstance(v, bool)]
    t = re.sub(r"\b\d{4}-\d{2}\b", " ", summary)                       # 2025-01
    t = re.sub(rf"\b(?:{MONTH_NAMES})\b(?:\s+\d{{4}})?", " ", t)       # January 2025
    t = re.sub(r"\b[A-Z]{1,3}-\d+\b", " ", t)                          # model names like AC-450
    t = re.sub(r"\b(?:19|20)\d{2}\b", " ", t)                          # years
    problems = []
    for m in re.finditer(r"(\d[\d,]*(?:\.\d+)?)\s?([KkMm])?(?![A-Za-z])", t):
        raw = m.group(1).replace(",", "")
        if not raw:
            continue
        num = float(raw)
        decimals = len(raw.split(".")[1]) if "." in raw else 0
        scale = {"K": 1_000, "M": 1_000_000}.get((m.group(2) or "").upper(), 1)
        tolerance = (0.5 * 10 ** -decimals + 1e-9) * scale             # allows normal rounding
        if not any(abs(num * scale - v) <= tolerance for v in allowed):
            problems.append(f"number '{m.group(0).strip()}' is not in the source KPIs")
    sentences = [s for s in re.split(r"(?<=[.!?])\s+", summary.strip()) if s]
    if len(sentences) != 3:
        problems.append(f"{len(sentences)} sentences instead of 3")
    return problems


# ------------------------------------------------------------------ saving
def save_row(month_key, summary, model, status, notes):
    with engine.begin() as conn:
        conn.execute(text("""
            INSERT INTO analytics.ai_monthly_summary
                (month_key, summary_text, model_name, generated_at, check_status, check_notes)
            VALUES (:m, :s, :mod, :g, :st, :n)
            ON CONFLICT (month_key) DO UPDATE SET
                summary_text = EXCLUDED.summary_text,
                model_name   = EXCLUDED.model_name,
                generated_at = EXCLUDED.generated_at,
                check_status = EXCLUDED.check_status,
                check_notes  = EXCLUDED.check_notes
        """), {"m": month_key, "s": summary, "mod": model,
               "g": datetime.now(timezone.utc).replace(tzinfo=None),
               "st": status, "n": notes})


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--limit", type=int, default=0, help="only process this many months (test run)")
    ap.add_argument("--force", action="store_true", help="regenerate every month")
    ap.add_argument("--redo-flagged", action="store_true", help="regenerate months marked REVIEW")
    args = ap.parse_args()

    with engine.begin() as conn:
        conn.execute(text(DDL))
    kpis = build_kpis()
    out_dir = ROOT / "datasets" / "processed"
    out_dir.mkdir(parents=True, exist_ok=True)
    kpis.to_csv(out_dir / "monthly_kpis.csv", index=False, encoding="utf-8-sig")
    print("Months in data:", len(kpis), "| first:", kpis["month_key"].iloc[0], "| last:", kpis["month_key"].iloc[-1])
    print("Models to try, in order:", MODELS)

    saved = pd.read_sql("SELECT month_key, check_status FROM analytics.ai_monthly_summary", engine)
    done = dict(zip(saved["month_key"], saved["check_status"]))
    todo = [row for _, row in kpis.iterrows()
            if args.force or row["month_key"] not in done
            or (args.redo_flagged and done.get(row["month_key"]) == "REVIEW")]
    if args.limit:
        todo = todo[:args.limit]
    print(f"Already saved: {len(done)} | to do now: {len(todo)}\n")

    for row in todo:
        kpi = month_record(row)
        model, answer = ask_gemini(kpi)
        if model is None:
            print(f"{kpi['month']}: FAILED -> {answer}")
            print("Stopping. Saved months are kept. Fix the problem or run again later.")
            break
        summary = " ".join(answer.replace("*", "").split())
        problems = check_summary(summary, kpi)
        status = "PASS" if not problems else "REVIEW"
        save_row(kpi["month"], summary, model, status, "; ".join(problems) or None)
        print(f"{kpi['month']} | cost {kpi['maintenance_cost_usd']:,.2f} | {model} | {status}")
        print("   ", summary)
        if problems:
            print("    CHECK NOTES:", "; ".join(problems))
        time.sleep(PAUSE_SECONDS)

    result = pd.read_sql("SELECT * FROM analytics.ai_monthly_summary ORDER BY month_key", engine)
    result.to_csv(out_dir / "ai_monthly_summary.csv", index=False, encoding="utf-8-sig")
    print("\nSaved in database:", len(result), "months | PASS:", int((result["check_status"] == "PASS").sum()),
          "| REVIEW:", int((result["check_status"] == "REVIEW").sum()))


if __name__ == "__main__":
    main()