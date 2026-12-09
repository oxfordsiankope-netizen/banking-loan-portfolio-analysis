# Data-quality report

The raw extract (`data/raw/`) is first loaded into **staging tables** without constraints, so that nothing is silently rejected. `sql/analysis/q01_data_quality_report.sql` then tests it. Results ([`results/q01_data_quality_report.csv`](../results/q01_data_quality_report.csv)):

| # | Check | Rows affected | Decision | Why |
|---|---|---:|---|---|
| 1 | Duplicate loan rows | 12 | Keep one row per `loan_id` | The rows are exact copies created by the extract. Keeping them would double-count 12 loans' principal and balance. |
| 2 | Non-standard product labels (e.g. `BUSINESS`, ` personal`) | 60 | Standardise with `INITCAP(TRIM())` | These are formatting differences, not genuinely new products. Check 3 confirms none remain invalid afterwards. |
| 4 | Missing monthly income | 40 customers | **Keep** them and show them as "Unknown income" | Their loans are real exposures. Dropping them would understate the book, so they are excluded only from DSTI analysis. |
| 5–11 | Orphan loans, non-positive amounts, disbursement before onboarding or after the snapshot, branch mismatch, missing performance records, instalments inconsistent with the annuity formula | 0 | None needed | These were tested and passed. They are kept as standing controls. |

After cleaning, `q02_reconciliation_checks.sql` must return **PASS** on all nine assertions, and `run_pipeline.py` stops with an error if any fails:

| Assertion | Result |
|---|---|
| Clean loans = distinct raw loan IDs (37,192) | PASS |
| Every loan has exactly one performance record | PASS |
| No loans lost in joins | PASS |
| Principal by branch sums to the total (K4,054,471,200.00) | PASS |
| All outstanding balance sits on live loans (K2,060,473,250.34) | PASS |
| No balance exceeds original principal | PASS |
| No default dated before disbursement | PASS |
| Written-off EAD = recovery + write-off | PASS |
| No loans disbursed after the snapshot | PASS |

The clean tables also enforce business rules as database `CHECK` constraints (see `sql/00_create_schema.sql`). For example, a Non-performing loan must have 90 or more DPD, and a Closed or Written-off loan must have a zero balance.
