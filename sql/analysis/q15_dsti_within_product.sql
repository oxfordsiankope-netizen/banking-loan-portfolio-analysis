-- q15  Does affordability (DSTI) still matter once product is held fixed?
-- q07 compares DSTI bands across the whole book, but the 50%+ band can only
-- contain Business and Agriculture loans (other products are capped at 45%
-- DSTI at origination), so that comparison mixes a DSTI effect with a
-- product effect. Here the comparison is made WITHIN each product.
-- Two measures, both on seasoned loans (12+ months on book):
--   lifetime_default_rate_pct : ever reached 90+ DPD (as in q07)
--   default_12m_pct           : reached 90+ DPD within 12 months of disbursement,
--                               so every loan has the same time at risk
SET search_path TO loan_portfolio;
SELECT product, dsti_band,
       COUNT(*)                                                         AS seasoned_loans,
       ROUND(100.0 * COUNT(*) FILTER (WHERE ever_defaulted) / COUNT(*), 2) AS lifetime_default_rate_pct,
       ROUND(100.0 * COUNT(*) FILTER (
             WHERE default_date <= disbursement_date + INTERVAL '12 months') / COUNT(*), 2) AS default_12m_pct
FROM v_loan_book
WHERE disbursement_date <= snapshot_date - INTERVAL '12 months'
  AND monthly_income IS NOT NULL
GROUP BY product, dsti_band
HAVING COUNT(*) >= 30
ORDER BY product, dsti_band;
