-- q02  Post-cleaning assertions. Every row should say PASS.
-- These are business-rule and reconciliation tests, not hard-coded figures,
-- so they stay valid if the data is regenerated with a different seed.
SET search_path TO loan_portfolio;
WITH t AS (
    SELECT
        (SELECT COUNT(DISTINCT loan_id) FROM stg_loans)                                 AS distinct_raw_loans,
        (SELECT COUNT(*) FROM loans)                                                    AS clean_loans,
        (SELECT COUNT(*) FROM loan_performance)                                         AS perf_rows,
        (SELECT COUNT(*) FROM v_loan_book)                                              AS view_rows,
        (SELECT SUM(principal_amount) FROM loans)                                       AS principal_total,
        (SELECT SUM(s) FROM (SELECT SUM(principal_amount) s FROM loans GROUP BY branch_id) x) AS principal_by_branch,
        (SELECT SUM(outstanding_balance) FROM loan_performance)                         AS balance_total,
        (SELECT SUM(outstanding_balance) FROM v_loan_book WHERE is_on_book)             AS on_book_balance,
        (SELECT COUNT(*) FROM v_loan_book WHERE outstanding_balance > principal_amount + 0.01) AS balance_above_principal,
        (SELECT COUNT(*) FROM v_loan_book WHERE default_date < disbursement_date)       AS default_before_disbursement,
        (SELECT COUNT(*) FROM v_loan_book WHERE loan_status = 'Written off'
            AND ABS(exposure_at_default - recovered_amount - write_off_amount) > 0.02)  AS writeoff_not_reconciling,
        (SELECT COUNT(*) FROM v_loan_book WHERE disbursement_date > snapshot_date)      AS future_loans
)
SELECT check_name, CASE WHEN ok THEN 'PASS' ELSE 'FAIL' END AS result, detail FROM (
    SELECT 1 AS n, 'Clean loans = distinct raw loan IDs' AS check_name, clean_loans = distinct_raw_loans AS ok,
           clean_loans || ' vs ' || distinct_raw_loans AS detail FROM t
    UNION ALL SELECT 2, 'Every loan has exactly one performance record', perf_rows = clean_loans, perf_rows || ' vs ' || clean_loans FROM t
    UNION ALL SELECT 3, 'No loans lost in joins (view rows = loans)', view_rows = clean_loans, view_rows || ' vs ' || clean_loans FROM t
    UNION ALL SELECT 4, 'Principal by branch sums to total', principal_by_branch = principal_total, principal_total::text FROM t
    UNION ALL SELECT 5, 'All outstanding balance sits on live loans', balance_total = on_book_balance, balance_total::text FROM t
    UNION ALL SELECT 6, 'No balance exceeds original principal', balance_above_principal = 0, balance_above_principal::text FROM t
    UNION ALL SELECT 7, 'No default dated before disbursement', default_before_disbursement = 0, default_before_disbursement::text FROM t
    UNION ALL SELECT 8, 'Written-off EAD = recovery + write-off', writeoff_not_reconciling = 0, writeoff_not_reconciling::text FROM t
    UNION ALL SELECT 9, 'No loans disbursed after snapshot', future_loans = 0, future_loans::text FROM t
) c ORDER BY n;
