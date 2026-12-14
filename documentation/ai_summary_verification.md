# How the AI monthly summaries are verified

## What the feature is
AI-generated narrative summaries of aggregated monthly KPIs. It is not forecasting and not prediction. All data is synthetic.

## Pipeline
1. SQL aggregates one row of KPIs per month: maintenance cost, downtime hours, failures, SLA %, the model with the most downtime, the supplier with the most late deliveries, and changes versus the previous month.
2. Each month's KPIs are sent to Gemini as JSON with a strict prompt: use only the figures provided, invent no numbers or causes, and write exactly 3 sentences (what happened, what stood out, what to investigate). Temperature is 0.2.
3. The model list is tried in order (gemini-3.5-flash-lite, gemini-3.1-flash-lite, gemini-3.5-flash). The model used is stored with each summary.
4. Results are saved to `analytics.ai_monthly_summary` and to a CSV backup. Months already saved are never sent again.

## The check
For every summary, a script extracts every number and compares it with the source KPIs for that month. Rounding is allowed (for example 77.8K for 77,812). Month names, years and model codes such as AC-450 are ignored. It also checks that the summary has exactly 3 sentences. A summary that fails is marked REVIEW and is never silently trusted.

## Results
- 26 of 26 months pass the check.
- The first test month (2024-01) matched the SQL monthly cost result exactly (59,626.99), and the month-over-month changes matched the SQL monthly trend.
- The partial month (2026-02, because the data ends in mid-February) was fixed. The first version compared it with a full month. The script now removes those comparisons for a partial month and tells the model to say the data is incomplete. That month was regenerated and rechecked.

## Limits
- The check catches invented numbers. It cannot tell if the wording gets a direction wrong (for example calling a fall an increase), so a few months were also checked by eye.
- A few summaries write "a decrease of -5.7", a double negative. The number is right, but the wording is clumsy.
- Some numbers appear without thousands separators. This is cosmetic.
- Summaries describe the whole company. The Region slicer does not change them.

## Safety and privacy
- Only aggregated monthly figures are sent, never raw rows.
- On the free Gemini tier, Google may use prompts to improve its products. That is acceptable here because the data is synthetic. Real company data should not be sent this way.
- The API key is stored in `.env`, which is in `.gitignore` and is not uploaded.