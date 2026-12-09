-- q07  Default rates by credit-score band, DSTI band and interest-rate band.
-- One long table (dimension, band) so the three views can be charted together.
-- Uses lifetime default rate on SEASONED loans (12+ months on book) so that
-- recent loans, which have had little time to default, do not dilute the rate.
SET search_path TO loan_portfolio;
WITH seasoned AS (
    SELECT * FROM v_loan_book WHERE disbursement_date <= snapshot_date - INTERVAL '12 months'
), stacked AS (
    SELECT 'Credit score' AS dimension, score_band AS band, ever_defaulted, principal_amount, interest_rate_pct FROM seasoned
    UNION ALL SELECT 'DSTI (instalment / income)', dsti_band, ever_defaulted, principal_amount, interest_rate_pct FROM seasoned
    UNION ALL SELECT 'Interest rate', rate_band, ever_defaulted, principal_amount, interest_rate_pct FROM seasoned
    UNION ALL SELECT 'Employment type', employment_type, ever_defaulted, principal_amount, interest_rate_pct FROM seasoned
)
SELECT dimension, band,
       COUNT(*)                                                        AS seasoned_loans,
       COUNT(*) FILTER (WHERE ever_defaulted)                          AS defaulted,
       ROUND(100.0 * COUNT(*) FILTER (WHERE ever_defaulted) / COUNT(*), 2) AS default_rate_pct,
       ROUND(AVG(interest_rate_pct), 2)                                AS avg_rate_pct
FROM stacked
GROUP BY dimension, band
ORDER BY dimension, band;
