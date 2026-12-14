"""Remove one saved month so the main script regenerates only that month."""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from sqlalchemy import text
import gemini_monthly_summary as g

with g.engine.begin() as conn:
    conn.execute(text("DELETE FROM analytics.ai_monthly_summary WHERE month_key = '2026-02'"))
print("Removed 2026-02 from the saved summaries.")