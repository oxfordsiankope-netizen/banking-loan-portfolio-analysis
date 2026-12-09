-- q13  Simplified IFRS 9 expected credit loss (ECL) = PD x LGD x EAD.
--
--  PD (12-month): observed in the data. Take every loan that was performing
--     (on book, not defaulted) on 31 Oct 2025 and measure the share that
--     defaulted in the following 12 months, by credit-score band.
--  Stage 1 (0-29 DPD):  PD = 12-month PD of the score band
--  Stage 2 (30-89 DPD): PD = 50% (stated assumption: no transition history
--                       is available to estimate lifetime PD for arrears)
--  Stage 3 (90+ DPD):   PD = 100% (already defaulted)
--  LGD: realised LGD by collateral type from q12.
--  EAD: outstanding balance at the snapshot (no undrawn limits in this book).
-- This is an illustrative model for a portfolio project, not a compliant
-- IFRS 9 implementation (no forward-looking macro scenarios or discounting).
SET search_path TO loan_portfolio;
WITH pd_12m AS (
    SELECT score_band,
           COUNT(*)                                                    AS performing_oct_2025,
           COUNT(*) FILTER (WHERE default_date >  DATE '2025-10-31'
                              AND default_date <= DATE '2026-10-31')  AS defaulted_next_12m,
           COUNT(*) FILTER (WHERE default_date > DATE '2025-10-31' AND default_date <= DATE '2026-10-31')::numeric
             / COUNT(*)                                                AS pd
    FROM v_loan_book
    WHERE disbursement_date <= DATE '2025-10-31'
      AND (default_date IS NULL OR default_date > DATE '2025-10-31')
      AND (closed_date  IS NULL OR closed_date  > DATE '2025-10-31')
    GROUP BY score_band
),
lgd AS (
    SELECT collateral_type, 1 - SUM(recovered_amount) / SUM(exposure_at_default) AS lgd
    FROM v_loan_book WHERE loan_status = 'Written off' GROUP BY collateral_type
),
loan_ecl AS (
    SELECT v.ifrs9_stage, v.outstanding_balance AS ead,
           CASE v.ifrs9_stage WHEN 1 THEN p.pd WHEN 2 THEN 0.50 ELSE 1.0 END AS pd,
           g.lgd
    FROM v_loan_book v
    JOIN pd_12m p USING (score_band)
    JOIN lgd g    USING (collateral_type)
    WHERE v.is_on_book
)
SELECT COALESCE('Stage ' || ifrs9_stage::text, 'Total') AS stage,
       COUNT(*)                                          AS loans,
       ROUND(SUM(ead) / 1e6, 2)                          AS ead_zmw_m,
       ROUND(100 * SUM(ead * pd) / SUM(ead), 2)          AS avg_pd_pct,
       ROUND(100 * SUM(ead * pd * lgd) / NULLIF(SUM(ead * pd), 0), 2) AS avg_lgd_pct,
       ROUND(SUM(ead * pd * lgd) / 1e6, 2)               AS ecl_zmw_m,
       ROUND(100 * SUM(ead * pd * lgd) / SUM(ead), 2)    AS coverage_pct
FROM loan_ecl
GROUP BY ROLLUP (ifrs9_stage)
ORDER BY ifrs9_stage NULLS LAST;
