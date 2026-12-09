-- q16  How sensitive is the ECL in q13 to its assumptions?
-- The Stage 2 PD of 50% is an assumption (no transition history), and the
-- Stage 1 PD comes from a single 12-month window. This query re-computes the
-- total ECL under simple alternative assumptions, one change at a time.
-- Same PD, LGD and EAD inputs as q13.
SET search_path TO loan_portfolio;
WITH pd_12m AS (
    SELECT score_band,
           COUNT(*) FILTER (WHERE default_date > DATE '2025-10-31' AND default_date <= DATE '2026-10-31')::numeric
             / COUNT(*) AS pd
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
book AS (
    SELECT v.ifrs9_stage, v.outstanding_balance AS ead, p.pd AS pd1, g.lgd
    FROM v_loan_book v
    JOIN pd_12m p USING (score_band)
    JOIN lgd g    USING (collateral_type)
    WHERE v.is_on_book
),
scen(n, scenario, s1_mult, s2_pd, lgd_add) AS (VALUES
    (1, 'Base case (as q13)',                        1.0, 0.50, 0.00),
    (2, 'Stage 2 PD 25% instead of 50%',             1.0, 0.25, 0.00),
    (3, 'Stage 2 PD 100% instead of 50%',            1.0, 1.00, 0.00),
    (4, 'Stage 1 PD x 1.5 (stress year)',            1.5, 0.50, 0.00),
    (5, 'LGD +10 percentage points (all loans)',     1.0, 0.50, 0.10),
    (6, 'Combined: Stage 1 PD x1.5, Stage 2 PD 100%, LGD +10pp', 1.5, 1.00, 0.10)
)
SELECT s.scenario,
       ROUND(SUM(b.ead * CASE b.ifrs9_stage WHEN 1 THEN LEAST(b.pd1 * s.s1_mult, 1)
                                            WHEN 2 THEN s.s2_pd ELSE 1.0 END
                       * LEAST(b.lgd + s.lgd_add, 1)) / 1e6, 2) AS ecl_zmw_m,
       ROUND(100 * SUM(b.ead * CASE b.ifrs9_stage WHEN 1 THEN LEAST(b.pd1 * s.s1_mult, 1)
                                                  WHEN 2 THEN s.s2_pd ELSE 1.0 END
                       * LEAST(b.lgd + s.lgd_add, 1)) / SUM(b.ead), 2)  AS coverage_pct
FROM scen s CROSS JOIN book b
GROUP BY s.n, s.scenario
ORDER BY s.n;
