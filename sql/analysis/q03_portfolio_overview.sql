-- q03  Headline portfolio KPIs at the snapshot date (31 Oct 2026).
-- Key definitions (see docs/methodology.md):
--   Gross loan book  = outstanding balance of loans still on the balance sheet
--   NPL ratio        = balance of loans 90+ DPD / gross loan book
--   PAR30            = balance of loans 30+ DPD / gross loan book
--   Lifetime default rate = loans that ever reached 90+ DPD / all loans ever disbursed
SET search_path TO loan_portfolio;
WITH k AS (
    SELECT
        COUNT(*)                                                      AS loans_ever_disbursed,
        COUNT(DISTINCT customer_id)                                   AS borrowers,
        SUM(principal_amount)                                         AS principal_disbursed,
        COUNT(*) FILTER (WHERE is_on_book)                            AS loans_on_book,
        SUM(outstanding_balance) FILTER (WHERE is_on_book)            AS gross_loan_book,
        SUM(outstanding_balance) FILTER (WHERE days_past_due >= 30)   AS par30_balance,
        SUM(outstanding_balance) FILTER (WHERE days_past_due >= 90)   AS npl_balance,
        COUNT(*) FILTER (WHERE is_npl)                                AS npl_count,
        COUNT(*) FILTER (WHERE ever_defaulted)                        AS ever_defaulted,
        SUM(write_off_amount)                                         AS cumulative_write_offs,
        SUM(recovered_amount)                                         AS cumulative_recoveries,
        SUM(exposure_at_default) FILTER (WHERE loan_status = 'Written off') AS written_off_ead,
        SUM(outstanding_balance * interest_rate_pct) FILTER (WHERE is_on_book)
          / NULLIF(SUM(outstanding_balance) FILTER (WHERE is_on_book), 0) AS wavg_rate_on_book
    FROM v_loan_book
)
SELECT metric, value, unit FROM k CROSS JOIN LATERAL (VALUES
    ( 1, 'Loans ever disbursed (2021 to Sep 2026)', loans_ever_disbursed::numeric, 'loans'),
    ( 2, 'Distinct borrowers',                       borrowers::numeric,          'customers'),
    ( 3, 'Principal disbursed',                      ROUND(principal_disbursed/1e6, 2), 'ZMW million'),
    ( 4, 'Loans on book at snapshot',                loans_on_book::numeric,      'loans'),
    ( 5, 'Gross loan book (outstanding balance)',    ROUND(gross_loan_book/1e6, 2), 'ZMW million'),
    ( 6, 'PAR30 ratio',                              ROUND(100 * par30_balance / gross_loan_book, 2), '% of gross book'),
    ( 7, 'NPL ratio (90+ DPD)',                      ROUND(100 * npl_balance / gross_loan_book, 2),   '% of gross book'),
    ( 8, 'Non-performing loans',                     npl_count::numeric,          'loans'),
    ( 9, 'Lifetime default rate (count)',            ROUND(100.0 * ever_defaulted / loans_ever_disbursed, 2), '% of loans'),
    (10, 'Cumulative write-offs (net of recoveries)',ROUND(cumulative_write_offs/1e6, 2), 'ZMW million'),
    (11, 'Realised recovery rate on written-off loans', ROUND(100 * cumulative_recoveries / written_off_ead, 2), '% of EAD'),
    (12, 'Balance-weighted interest rate on book',   ROUND(wavg_rate_on_book, 2), '% p.a.')
) AS v(n, metric, value, unit)
ORDER BY n;
