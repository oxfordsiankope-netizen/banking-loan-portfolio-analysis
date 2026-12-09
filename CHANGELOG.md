# Changelog

## v2.0 (December 2026): reproducible credit-risk rebuild
- **Data:** replaced the unseeded `RANDOM()` SQL generator with a seeded Python generator (`src/generate_data.py`). The raw CSVs are committed, so every figure reproduces exactly.
- **Richer loan book:** added outstanding balance, days past due, default date, exposure at default, write-offs, recoveries, credit score, employment type, collateral, a Mortgage product and risk-based pricing.
- **Fixed generator logic:** loans past maturity no longer remain "Active"; they close at maturity, prepay, or are in arrears or default.
- **Realistic data-quality issues** are injected and then cleaned in a staging → clean pipeline, with every decision documented.
- **New metrics:** PAR30, NPL ratio, IFRS 9 staging, vintage curves, quarterly default rates, cohort 12-month PD, realised LGD, simplified ECL, HHI and top-borrower concentration.
- **SQL reorganised** into one question per file (`sql/analysis/q01`–`q14`), replacing the course-style task numbering (12A–17) and the duplicated combined file. Added window functions and a shared analysis view.
- **Python layer:** pipeline runner, pandas re-implementation of the metrics, 8 reconciliation tests and an executed notebook with charts.
- **Docs:** new README, methodology, data dictionary, data-quality report, analyst report and interview guide. The v1 Word report was removed because its figures relate to the old dataset; it remains in git history.

## v1.0 (October 2026)
- PostgreSQL analysis of 40,000 synthetic loans: default shares by income, loan size, rate band, product, branch and borrowing frequency, plus data-quality checks.
