-- q14  The 12-month PD table used by q13, shown on its own so it can be
-- inspected and charted. Also a quick check that PD falls as score rises
-- (a basic "rank-ordering" test of the credit score).
SET search_path TO loan_portfolio;
WITH perf AS (
    SELECT score_band,
           COUNT(*) AS performing_oct_2025,
           COUNT(*) FILTER (WHERE default_date > DATE '2025-10-31' AND default_date <= DATE '2026-10-31') AS defaulted_next_12m
    FROM v_loan_book
    WHERE disbursement_date <= DATE '2025-10-31'
      AND (default_date IS NULL OR default_date > DATE '2025-10-31')
      AND (closed_date  IS NULL OR closed_date  > DATE '2025-10-31')
    GROUP BY score_band
)
SELECT score_band, performing_oct_2025, defaulted_next_12m,
       ROUND(100.0 * defaulted_next_12m / performing_oct_2025, 2) AS pd_12m_pct,
       CASE WHEN LAG(1.0 * defaulted_next_12m / performing_oct_2025) OVER (ORDER BY score_band)
                 > 1.0 * defaulted_next_12m / performing_oct_2025 OR LAG(score_band) OVER (ORDER BY score_band) IS NULL
            THEN 'yes' ELSE 'NO' END AS lower_than_previous_band
FROM perf
ORDER BY score_band;
