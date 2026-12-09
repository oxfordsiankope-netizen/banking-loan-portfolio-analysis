-- q12  Realised loss given default (LGD) by collateral type, from loans that
-- have completed the default-to-write-off cycle.  LGD = 1 - recovery / EAD.
SET search_path TO loan_portfolio;
SELECT collateral_type,
       COUNT(*)                                              AS written_off_loans,
       ROUND(SUM(exposure_at_default) / 1e6, 2)              AS ead_zmw_m,
       ROUND(SUM(recovered_amount) / 1e6, 2)                 AS recovered_zmw_m,
       ROUND(100 * SUM(recovered_amount) / SUM(exposure_at_default), 2)     AS recovery_rate_pct,
       ROUND(100 * (1 - SUM(recovered_amount) / SUM(exposure_at_default)), 2) AS realised_lgd_pct
FROM v_loan_book
WHERE loan_status = 'Written off'
GROUP BY collateral_type
ORDER BY realised_lgd_pct DESC;
