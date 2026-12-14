# AeroTech Industrial Operations & Service Intelligence Platform

**One platform that shows where industrial equipment fails, what maintenance costs, how fast service is delivered and which suppliers keep their promises.**

![Executive overview](powerbi/screenshots/01_executive_overview.png)

> **All AeroTech enterprise data is synthetic.** It was generated with Python using a fixed random seed, with realistic patterns planted on purpose. The findings below describe those generation rules, not a real company, and nothing here is a real production deployment.

## Problem statement

AeroTech Industrial Systems, a fictional manufacturer of air compressors, pumps, motors, generators and vacuum systems, also installs and services what it sells. Reliability, cost, service and supplier data sit in separate places, so management never sees the full picture.

This project joins them into a single analytics model and a set of interactive dashboards that explain what is happening, why it matters and where to look first.

## Questions answered

- **Reliability:** which models, categories and sites fail most, and does machine age matter?
- **Cost:** what does maintenance cost, and where is the spend concentrated?
- **Service:** how fast are requests answered and resolved, and where are SLAs missed?
- **Supply:** which suppliers deliver on time, and which parts drive demand?

## Architecture

```mermaid
flowchart LR
    A["Synthetic enterprise data<br/>Python · Pandas · NumPy"] --> DB
    B["UCI AI4I 2020<br/>public sensor dataset"] --> DB
    DB[("PostgreSQL<br/>raw and analytics schemas")]
    DB --> SQL["27 SQL queries<br/>CTEs · window functions"]
    DB --> PY["5 notebooks<br/>EDA · statistics · priority matrix"]
    DB --> KPI["Monthly KPIs"]
    KPI --> AI["Gemini API<br/>monthly narratives"]
    AI --> CHK["Number verification<br/>against source KPIs"]
    CHK --> DB
    DB --> PBI["Power BI<br/>star schema · DAX · dashboards"]
    SQL --> INS["Business insights"]
    PY --> INS
    PBI --> INS
```

## What the analysis surfaces

Data covers January 2024 to February 2026 (synthetic).

| Area | Finding |
|---|---|
| Reliability | Two models, AC-450 and PM-220, fail about 2.5x more often per machine (about 10 versus 3 to 4.5) and make up 70% of the Critical-priority machines |
| Cost | Corrective work accounts for 82% of the $1.94M maintenance spend; the average repair costs $609 versus $253 for planned maintenance |
| Service | SLA compliance is 77.7% overall, with Middle East & Africa at 49.2% against roughly 83% elsewhere; median resolution time grows from 15 hours (Critical) to 160 hours (Low) |
| Suppliers | 5 of 50 suppliers deliver on time for fewer than 42% of orders; the portfolio average is 83.4% |
| Machine age | Older equipment costs slightly more per repair (r = 0.14), a real but modest effect confirmed with Pearson and Spearman tests |

## Dashboards

| Page | Purpose |
|---|---|
| Executive Overview | KPI cards with targets, monthly cost trend, regional comparison, cost mix, AI monthly summary |
| Equipment Reliability | Failures per model, downtime by category, age versus cost, top 10 machines needing attention |
| Downtime Explorer | Decomposition tree from region to category to model |
| Service, Parts & Suppliers | SLA by region, resolution time by priority, technician workload, parts demand, supplier performance |
| Equipment Detail | Drill-through page with one machine's full history |

Interactive features: synced Year and Region slicers, month selector, metric switcher, Top N selector, dynamic titles, KPI target colours, drill-through, hover tooltip page, page navigation and a reset button.

![Reliability](powerbi/screenshots/02_equipment_reliability.png)
![Service and suppliers](powerbi/screenshots/04_service_and_suppliers.png)

## Data model

A star schema in Power BI Import mode: six dimensions (equipment, customer site, technician, spare part, supplier, date) and four fact tables (service request, work order, part usage, purchase order). Every fact table has a documented grain, and part costs are aggregated per work order before joining, so costs are never double counted.

![Data model](powerbi/data_model.png)

## AI-generated monthly summaries

Each month's aggregated KPIs go to the Gemini API as structured JSON, with a strict instruction to use only the figures provided (temperature 0.2). The three-sentence summaries are cached in `analytics.ai_monthly_summary` and shown in Power BI next to the selected month.

A verification step compares every number in each summary with its source KPI. All 26 monthly summaries passed. The partial last month (data ends mid-February 2026) is flagged so it is never compared with a full month. This feature produces narrative summaries of historical figures; it is not forecasting. Method and limits: [`documentation/ai_summary_verification.md`](documentation/ai_summary_verification.md).

![AI summary](powerbi/screenshots/05_ai_summary.png)

## Tech stack

| Layer | Tools |
|---|---|
| Data generation and analysis | Python, Pandas, NumPy, SciPy, Matplotlib, Seaborn, Jupyter |
| Database | PostgreSQL 19, pgAdmin 4, SQLAlchemy |
| Business intelligence | Power BI Desktop, DAX |
| AI | Google Gemini API (free tier) |
| Version control | Git, GitHub |

## Repository structure

```
datasets/        raw, processed and synthetic CSV files, data dictionary
python/          5 notebooks, data loader, Gemini summary script
sql/             schema creation, indexes, 27 business queries
powerbi/         dashboard (.pbix), data model image, screenshots
reports/         KPI dictionary and business reports
documentation/   database schema, assumptions and limitations, AI verification note
```

## Getting started

1. Clone the repository and create the environment:
   ```
   python -m venv venv
   venv\Scripts\activate
   pip install -r requirements.txt
   ```
2. Copy `.env.example` to `.env` and fill in your database login and Gemini key. The `.env` file is never uploaded to GitHub.
3. In PostgreSQL, create a database named `aerotech` and run `sql/01_database_creation.sql`.
4. Load the data and add indexes:
   ```
   python python/load_data_to_postgres.py
   ```
   then run `sql/02_indexes.sql`.
5. Optional: regenerate the AI summaries with `python python/gemini_monthly_summary.py`.
6. Open `powerbi/AeroTech_Operations.pbix`. Data is stored inside the file, so no database connection is needed to explore it.

## Data and licences

All AeroTech enterprise data is synthetic, generated with a fixed random seed and built-in business patterns so that the analysis has realistic findings to uncover. Definitions of every column and KPI are in [`datasets/data_dictionary.md`](datasets/data_dictionary.md) and [`reports/kpi_dictionary.md`](reports/kpi_dictionary.md); assumptions are in [`documentation/assumptions_and_limitations.md`](documentation/assumptions_and_limitations.md).

Sensor analysis uses the public **AI4I 2020 Predictive Maintenance Dataset** (S. Matzka, UCI Machine Learning Repository, CC BY 4.0), kept in its own table and not mapped to AeroTech equipment.

## Limitations

- All enterprise data is synthetic, and its patterns were planted on purpose, so the findings describe the generation rules, not a real business.
- The data covers January 2024 to February 2026. The last month is incomplete, and the dashboard and AI summary say so.
- The sensor analysis (AI4I) is exploratory only. It is not a predictive maintenance system.
- The maintenance priority matrix is a rule-based business framework, not a machine-learning model.
- The AI summaries cover the whole company, so the Region slicer does not change them. The number check catches invented figures, but it cannot tell if the wording gets a direction wrong.

