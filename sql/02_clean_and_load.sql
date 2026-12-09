-- =====================================================================
-- 02  Clean the staging data and load the analysis tables.
-- Every cleaning decision below is documented in docs/data_quality_report.md.
-- =====================================================================
SET search_path TO loan_portfolio;

TRUNCATE loan_performance, loans, customers, branches;

INSERT INTO branches SELECT DISTINCT branch_id, branch_name, city, province FROM stg_branches;

-- Decision 1: keep customers with missing income (they still hold real loans);
-- income-based analysis reports them as an explicit 'Unknown' group.
INSERT INTO customers
SELECT DISTINCT customer_id, branch_id, age, employment_type, monthly_income, credit_score, customer_since
FROM stg_customers;

-- Decision 2: remove exact duplicate loan rows created by the extract (DISTINCT ON loan_id).
-- Decision 3: standardise product labels (trim whitespace, Title Case).
INSERT INTO loans (loan_id, customer_id, branch_id, product, collateral_type, principal_amount,
                   interest_rate_pct, term_months, disbursement_date, monthly_instalment)
SELECT DISTINCT ON (loan_id)
       loan_id, customer_id, branch_id, INITCAP(TRIM(product)), collateral_type, principal_amount,
       interest_rate_pct, term_months, disbursement_date, monthly_instalment
FROM stg_loans
ORDER BY loan_id;

INSERT INTO loan_performance
SELECT DISTINCT ON (loan_id) *
FROM stg_loan_performance
ORDER BY loan_id;

ANALYZE branches; ANALYZE customers; ANALYZE loans; ANALYZE loan_performance;

-- Quick confirmation
SELECT (SELECT COUNT(*) FROM branches)         AS branches,
       (SELECT COUNT(*) FROM customers)        AS customers,
       (SELECT COUNT(*) FROM loans)            AS loans,
       (SELECT COUNT(*) FROM loan_performance) AS performance_rows;
