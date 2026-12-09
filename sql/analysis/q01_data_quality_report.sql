-- q01  Data-quality report on the RAW staging extract.
-- Each row is one test: how many records failed it, and what we did about it.
SET search_path TO loan_portfolio;
WITH checks AS (
    SELECT 1 AS n, 'stg_loans' AS table_name, 'Duplicate loan_id rows (extra copies)' AS check_name,
           (SELECT COUNT(*) - COUNT(DISTINCT loan_id) FROM stg_loans) AS failing_rows,
           'Removed: kept one row per loan_id' AS action
    UNION ALL SELECT 2, 'stg_loans', 'Product label not in standard list (case/whitespace)',
           (SELECT COUNT(*) FROM stg_loans
             WHERE product NOT IN ('Personal','Business','Agriculture','Vehicle','Education','Mortgage')),
           'Standardised with INITCAP(TRIM())'
    UNION ALL SELECT 3, 'stg_loans', 'Product label still invalid after standardising',
           (SELECT COUNT(*) FROM stg_loans
             WHERE INITCAP(TRIM(product)) NOT IN ('Personal','Business','Agriculture','Vehicle','Education','Mortgage')),
           'None needed if 0'
    UNION ALL SELECT 4, 'stg_customers', 'Missing monthly_income',
           (SELECT COUNT(*) FROM stg_customers WHERE monthly_income IS NULL),
           'Kept; reported as Unknown income band; excluded only from DSTI analysis'
    UNION ALL SELECT 5, 'stg_loans', 'Loan linked to a customer that does not exist (orphan)',
           (SELECT COUNT(*) FROM stg_loans l LEFT JOIN stg_customers c USING (customer_id) WHERE c.customer_id IS NULL),
           'Would be excluded and logged'
    UNION ALL SELECT 6, 'stg_loans', 'Non-positive principal, rate or term',
           (SELECT COUNT(*) FROM stg_loans WHERE principal_amount <= 0 OR interest_rate_pct <= 0 OR term_months <= 0),
           'Would be excluded and logged'
    UNION ALL SELECT 7, 'stg_loans', 'Disbursed before customer relationship began',
           (SELECT COUNT(*) FROM stg_loans l JOIN stg_customers c USING (customer_id)
             WHERE l.disbursement_date < c.customer_since),
           'Would be investigated'
    UNION ALL SELECT 8, 'stg_loans', 'Disbursed after snapshot date (future-dated)',
           (SELECT COUNT(*) FROM stg_loans WHERE disbursement_date > DATE '2026-10-31'),
           'Would be excluded'
    UNION ALL SELECT 9, 'stg_loans', 'Loan branch differs from customer home branch',
           (SELECT COUNT(*) FROM stg_loans l JOIN stg_customers c USING (customer_id) WHERE l.branch_id <> c.branch_id),
           'Informational: analysis uses the booking branch on the loan'
    UNION ALL SELECT 10, 'stg_loan_performance', 'Loans without a performance record',
           (SELECT COUNT(DISTINCT l.loan_id) FROM stg_loans l LEFT JOIN stg_loan_performance p USING (loan_id) WHERE p.loan_id IS NULL),
           'Would be excluded and logged'
    UNION ALL SELECT 11, 'stg_loan_performance', 'Instalment inconsistent with annuity formula (>1 ZMW difference)',
           (SELECT COUNT(*) FROM stg_loans
             WHERE ABS(monthly_instalment - principal_amount * (interest_rate_pct/1200)
                       / (1 - POWER(1 + interest_rate_pct/1200, -term_months))) > 1),
           'Would be investigated'
)
SELECT n AS check_no, table_name, check_name, failing_rows,
       CASE WHEN failing_rows = 0 THEN 'PASS' ELSE 'ISSUE FOUND' END AS result, action
FROM checks ORDER BY n;
