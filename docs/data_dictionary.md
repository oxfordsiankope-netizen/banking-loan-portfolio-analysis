# Data dictionary

Schema `loan_portfolio`. All records are fictional. Currency: Zambian kwacha (ZMW). Snapshot date: 31 Oct 2026.

## branches (8 rows)
| Column | Type | Description |
|---|---|---|
| branch_id | INTEGER PK | Branch identifier |
| branch_name | TEXT UNIQUE | Display name |
| city / province | TEXT | Location |

## customers (20,000 rows; 17,139 have at least one loan)
| Column | Type | Description |
|---|---|---|
| customer_id | INTEGER PK | Synthetic identifier (no names or personal identifiers are stored) |
| branch_id | INTEGER FK | Home branch |
| age | INTEGER | 21–65 |
| employment_type | TEXT | Salaried, Self-employed or Farmer |
| monthly_income | NUMERIC | Monthly income in ZMW; **NULL for 40 customers** (missing in source) |
| credit_score | INTEGER | Internal behavioural score, 300–850 (higher = lower risk) |
| customer_since | DATE | Relationship start date |

## loans (37,192 rows after cleaning)
| Column | Type | Description |
|---|---|---|
| loan_id | INTEGER PK | Loan identifier |
| customer_id | INTEGER FK | Borrower |
| branch_id | INTEGER FK | Booking branch |
| product | TEXT | Personal, Business, Agriculture, Vehicle, Education or Mortgage |
| collateral_type | TEXT | Unsecured, Salary assignment, Vehicle or Property |
| principal_amount | NUMERIC | Original amount disbursed |
| interest_rate_pct | NUMERIC | Nominal annual rate, % |
| term_months | INTEGER | Contractual term |
| disbursement_date | DATE | Jan 2021 – Sep 2026 |
| monthly_instalment | NUMERIC | Annuity instalment = P·r / (1 − (1+r)^−n), with r = rate / 1200 |
| maturity_date | DATE (generated) | disbursement_date + term |

## loan_performance (one row per loan at the snapshot)
| Column | Type | Description |
|---|---|---|
| loan_id | INTEGER PK/FK | Loan |
| snapshot_date | DATE | 2026-10-31 |
| loan_status | TEXT | Current, Arrears, Non-performing, Written off or Closed |
| days_past_due | INTEGER | Days since the oldest unpaid instalment (0 when not on book) |
| outstanding_balance | NUMERIC | Principal outstanding at the snapshot (0 if closed or written off) |
| default_date | DATE | Date the loan reached 90 DPD (NULL if it never defaulted) |
| exposure_at_default | NUMERIC | Balance when payments stopped (defaulted loans only) |
| write_off_date | DATE | Default date + 360 days |
| recovered_amount | NUMERIC | Recoveries before write-off |
| write_off_amount | NUMERIC | exposure_at_default − recovered_amount |
| closed_date | DATE | Maturity or prepayment date for closed loans |

## v_loan_book (analysis view)
One row per loan, joining all four tables and adding: `is_on_book`, `is_npl`, `ever_defaulted`, `dpd_bucket`, `ifrs9_stage`, `score_band`, `dsti`, `dsti_band`, `rate_band`, `vintage_quarter` and `vintage_year`. Defining the bands once in this view keeps every query consistent.
