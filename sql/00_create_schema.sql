-- =====================================================================
-- 00  Create schema: raw staging tables + clean, constrained tables
-- Project: Banking Loan Portfolio & Credit Risk Analysis (synthetic data)
-- Database: PostgreSQL 14+
--
-- Two layers, as in a real bank data warehouse:
--   stg_*  : the extract exactly as received (no constraints, may be dirty)
--   clean  : validated tables with keys, checks and foreign keys
-- Safe to rerun: drops and rebuilds only the loan_portfolio schema.
-- =====================================================================
DROP SCHEMA IF EXISTS loan_portfolio CASCADE;
CREATE SCHEMA loan_portfolio;
SET search_path TO loan_portfolio;

-- ---------- staging (raw extract) ----------
CREATE TABLE stg_branches (
    branch_id   INTEGER, branch_name TEXT, city TEXT, province TEXT
);
CREATE TABLE stg_customers (
    customer_id INTEGER, branch_id INTEGER, age INTEGER, employment_type TEXT,
    monthly_income NUMERIC(14,2), credit_score INTEGER, customer_since DATE
);
CREATE TABLE stg_loans (
    loan_id INTEGER, customer_id INTEGER, branch_id INTEGER, product TEXT,
    collateral_type TEXT, principal_amount NUMERIC(16,2), interest_rate_pct NUMERIC(6,2),
    term_months INTEGER, disbursement_date DATE, monthly_instalment NUMERIC(14,2)
);
CREATE TABLE stg_loan_performance (
    loan_id INTEGER, snapshot_date DATE, loan_status TEXT, days_past_due INTEGER,
    outstanding_balance NUMERIC(16,2), default_date DATE, exposure_at_default NUMERIC(16,2),
    write_off_date DATE, recovered_amount NUMERIC(16,2), write_off_amount NUMERIC(16,2),
    closed_date DATE
);

-- ---------- clean (analysis) tables ----------
CREATE TABLE branches (
    branch_id   INTEGER PRIMARY KEY,
    branch_name TEXT NOT NULL UNIQUE,
    city        TEXT NOT NULL,
    province    TEXT NOT NULL
);

CREATE TABLE customers (
    customer_id     INTEGER PRIMARY KEY,
    branch_id       INTEGER NOT NULL REFERENCES branches(branch_id),
    age             INTEGER NOT NULL CHECK (age BETWEEN 18 AND 90),
    employment_type TEXT    NOT NULL CHECK (employment_type IN ('Salaried','Self-employed','Farmer')),
    monthly_income  NUMERIC(14,2) CHECK (monthly_income > 0),      -- NULL allowed: missing in source
    credit_score    INTEGER NOT NULL CHECK (credit_score BETWEEN 300 AND 850),
    customer_since  DATE    NOT NULL
);

CREATE TABLE loans (
    loan_id            INTEGER PRIMARY KEY,
    customer_id        INTEGER NOT NULL REFERENCES customers(customer_id),
    branch_id          INTEGER NOT NULL REFERENCES branches(branch_id),
    product            TEXT    NOT NULL CHECK (product IN ('Personal','Business','Agriculture','Vehicle','Education','Mortgage')),
    collateral_type    TEXT    NOT NULL CHECK (collateral_type IN ('Unsecured','Salary assignment','Vehicle','Property')),
    principal_amount   NUMERIC(16,2) NOT NULL CHECK (principal_amount > 0),
    interest_rate_pct  NUMERIC(6,2)  NOT NULL CHECK (interest_rate_pct BETWEEN 0 AND 100),
    term_months        INTEGER NOT NULL CHECK (term_months > 0),
    disbursement_date  DATE    NOT NULL,
    monthly_instalment NUMERIC(14,2) NOT NULL CHECK (monthly_instalment > 0),
    maturity_date      DATE GENERATED ALWAYS AS ((disbursement_date + make_interval(months => term_months))::date) STORED
);

CREATE TABLE loan_performance (
    loan_id             INTEGER PRIMARY KEY REFERENCES loans(loan_id),
    snapshot_date       DATE    NOT NULL,
    loan_status         TEXT    NOT NULL CHECK (loan_status IN ('Current','Arrears','Non-performing','Written off','Closed')),
    days_past_due       INTEGER NOT NULL CHECK (days_past_due >= 0),
    outstanding_balance NUMERIC(16,2) NOT NULL CHECK (outstanding_balance >= 0),
    default_date        DATE,
    exposure_at_default NUMERIC(16,2),
    write_off_date      DATE,
    recovered_amount    NUMERIC(16,2),
    write_off_amount    NUMERIC(16,2),
    closed_date         DATE,
    -- business rules enforced by the database itself
    CHECK (loan_status <> 'Non-performing' OR days_past_due >= 90),
    CHECK (loan_status NOT IN ('Current','Arrears') OR days_past_due < 90),
    CHECK (loan_status NOT IN ('Closed','Written off') OR outstanding_balance = 0),
    CHECK (loan_status NOT IN ('Non-performing','Written off') OR default_date IS NOT NULL)
);

CREATE INDEX idx_loans_customer     ON loans (customer_id);
CREATE INDEX idx_loans_branch       ON loans (branch_id);
CREATE INDEX idx_loans_disbursement ON loans (disbursement_date);
CREATE INDEX idx_perf_status        ON loan_performance (loan_status);

-- ---------- analysis view: one row per loan with derived risk fields ----------
-- Defining the bands ONCE here means every query uses identical definitions.
CREATE VIEW v_loan_book AS
SELECT
    l.*,
    p.snapshot_date, p.loan_status, p.days_past_due, p.outstanding_balance,
    p.default_date, p.exposure_at_default, p.write_off_date,
    p.recovered_amount, p.write_off_amount, p.closed_date,
    b.branch_name, b.province,
    c.employment_type, c.monthly_income, c.credit_score,
    -- live book = loans still on the balance sheet at the snapshot date
    (p.loan_status IN ('Current','Arrears','Non-performing'))           AS is_on_book,
    (p.loan_status = 'Non-performing')                                    AS is_npl,
    (p.default_date IS NOT NULL)                                          AS ever_defaulted,
    CASE WHEN p.loan_status NOT IN ('Current','Arrears','Non-performing') THEN NULL
         WHEN p.days_past_due = 0   THEN '1. Current (0)'
         WHEN p.days_past_due < 30  THEN '2. 1-29 DPD'
         WHEN p.days_past_due < 60  THEN '3. 30-59 DPD'
         WHEN p.days_past_due < 90  THEN '4. 60-89 DPD'
         WHEN p.days_past_due < 180 THEN '5. 90-179 DPD'
         WHEN p.days_past_due < 365 THEN '6. 180-364 DPD'
         ELSE                            '7. 365+ DPD' END                AS dpd_bucket,
    -- IFRS 9 style staging using days-past-due backstops only (simplified)
    CASE WHEN p.loan_status NOT IN ('Current','Arrears','Non-performing') THEN NULL
         WHEN p.days_past_due >= 90 THEN 3
         WHEN p.days_past_due >= 30 THEN 2
         ELSE 1 END                                                        AS ifrs9_stage,
    CASE WHEN c.credit_score < 550 THEN '1. <550'
         WHEN c.credit_score < 600 THEN '2. 550-599'
         WHEN c.credit_score < 650 THEN '3. 600-649'
         WHEN c.credit_score < 700 THEN '4. 650-699'
         ELSE                           '5. 700+' END                      AS score_band,
    ROUND(l.monthly_instalment / NULLIF(c.monthly_income, 0), 4)           AS dsti,
    CASE WHEN c.monthly_income IS NULL THEN '9. Unknown income'
         WHEN l.monthly_instalment / c.monthly_income < 0.20 THEN '1. <20%'
         WHEN l.monthly_instalment / c.monthly_income < 0.35 THEN '2. 20-34%'
         WHEN l.monthly_instalment / c.monthly_income < 0.50 THEN '3. 35-49%'
         ELSE                                                     '4. 50%+' END AS dsti_band,
    CASE WHEN l.interest_rate_pct < 20 THEN '1. <20%'
         WHEN l.interest_rate_pct < 25 THEN '2. 20-24.99%'
         WHEN l.interest_rate_pct < 30 THEN '3. 25-29.99%'
         ELSE                               '4. 30%+' END                  AS rate_band,
    DATE_TRUNC('quarter', l.disbursement_date)::date                       AS vintage_quarter,
    EXTRACT(YEAR FROM l.disbursement_date)::int                            AS vintage_year
FROM loans l
JOIN loan_performance p ON p.loan_id = l.loan_id
JOIN customers c        ON c.customer_id = l.customer_id
JOIN branches b         ON b.branch_id = l.branch_id;
