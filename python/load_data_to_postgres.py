"""Load the CSV files into PostgreSQL (database: aerotech)."""
import os
from pathlib import Path

import pandas as pd
from dotenv import load_dotenv
from sqlalchemy import create_engine, text
from sqlalchemy.engine import URL

ROOT = Path(__file__).resolve().parent.parent
load_dotenv(ROOT / ".env")

url = URL.create(
    "postgresql+psycopg2",
    username=os.getenv("DB_USER"),
    password=os.getenv("DB_PASSWORD"),
    host=os.getenv("DB_HOST"),
    port=int(os.getenv("DB_PORT")),
    database=os.getenv("DB_NAME"),
)
engine = create_engine(url)

SYN = ROOT / "datasets" / "synthetic_data"

# Order matters: a table must be loaded AFTER the tables it points to.
tables = [
    ("analytics", "dim_date", SYN / "dim_date.csv"),
    ("analytics", "dim_customer_site", SYN / "dim_customer_site.csv"),
    ("analytics", "dim_technician", SYN / "dim_technician.csv"),
    ("analytics", "dim_spare_part", SYN / "dim_spare_part.csv"),
    ("analytics", "dim_supplier", SYN / "dim_supplier.csv"),
    ("analytics", "dim_equipment", SYN / "dim_equipment.csv"),
    ("analytics", "fact_service_request", SYN / "fact_service_request.csv"),
    ("analytics", "fact_work_order", SYN / "fact_work_order.csv"),
    ("analytics", "fact_part_usage", SYN / "fact_part_usage.csv"),
    ("analytics", "fact_purchase_order", SYN / "fact_purchase_order.csv"),
    ("raw", "ai4i_predictive_maintenance",
     ROOT / "datasets" / "processed" / "ai4i_predictive_maintenance.csv"),
]

# Empty the tables first, so you can safely run this script again.
all_names = ", ".join(f"{schema}.{name}" for schema, name, _ in tables)
with engine.begin() as conn:
    conn.execute(text(f"TRUNCATE {all_names} CASCADE"))

for schema, name, path in tables:
    df = pd.read_csv(path)
    df.to_sql(name, engine, schema=schema, if_exists="append",
              index=False, chunksize=1000, method="multi")
    print(f"Loaded {len(df):>6} rows into {schema}.{name}")

# Check: count the rows that are really inside the database
print("\nRows now inside PostgreSQL:")
with engine.connect() as conn:
    for schema, name, _ in tables:
        n = conn.execute(text(f"SELECT COUNT(*) FROM {schema}.{name}")).scalar()
        print(f"  {schema}.{name}: {n}")