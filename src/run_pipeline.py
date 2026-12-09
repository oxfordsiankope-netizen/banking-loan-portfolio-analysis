"""
Run the whole SQL pipeline end to end and save every analysis result to results/.

Steps
  1. sql/00_create_schema.sql      (drop and rebuild the loan_portfolio schema)
  2. load data/raw/*.csv into the staging tables (same as sql/01_load_raw_data.psql)
  3. sql/02_clean_and_load.sql     (cleaning rules -> analysis tables)
  4. every sql/analysis/q*.sql     -> results/<same name>.csv

Connection: set DATABASE_URL, e.g.
  export DATABASE_URL="postgresql://postgres:yourpassword@localhost:5432/banking"
Usage:
  python src/run_pipeline.py
"""
from __future__ import annotations

import os
from pathlib import Path

import pandas as pd
import psycopg2

ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / "data" / "raw"
SQL = ROOT / "sql"
RESULTS = ROOT / "results"

STAGING = {
    "stg_branches": "branches.csv",
    "stg_customers": "customers.csv",
    "stg_loans": "loans.csv",
    "stg_loan_performance": "loan_performance.csv",
}


def run_script(cur, path: Path) -> None:
    cur.execute(path.read_text(encoding="utf-8"))


def main() -> None:
    dsn = os.environ.get("DATABASE_URL", "postgresql://localhost/banking")
    RESULTS.mkdir(exist_ok=True)
    with psycopg2.connect(dsn) as conn, conn.cursor() as cur:
        print("1. creating schema")
        run_script(cur, SQL / "00_create_schema.sql")

        print("2. loading raw CSV files into staging")
        for table, fname in STAGING.items():
            with open(RAW / fname, encoding="utf-8") as fh:
                cur.copy_expert(f"COPY loan_portfolio.{table} FROM STDIN WITH (FORMAT csv, HEADER true)", fh)

        print("3. cleaning and loading analysis tables")
        run_script(cur, SQL / "02_clean_and_load.sql")
        print("   ", dict(zip([d[0] for d in cur.description], cur.fetchone())))
        conn.commit()

        print("4. running analysis queries")
        for path in sorted((SQL / "analysis").glob("q*.sql")):
            run_script(cur, path)  # SET search_path ...; SELECT ...  -> last statement's rows
            cols = [d[0] for d in cur.description]
            df = pd.DataFrame(cur.fetchall(), columns=cols)
            df.to_csv(RESULTS / f"{path.stem}.csv", index=False)
            print(f"   {path.stem:<38} {len(df):>4} rows")

        # stop loudly if any quality assertion fails
        checks = pd.read_csv(RESULTS / "q02_reconciliation_checks.csv")
        failed = checks[checks.result != "PASS"]
        if len(failed):
            raise SystemExit(f"Reconciliation checks failed:\n{failed.to_string(index=False)}")
        print("All reconciliation checks passed.")


if __name__ == "__main__":
    main()
