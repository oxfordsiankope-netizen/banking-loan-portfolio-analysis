-- q09  New defaults per calendar quarter, by product, as a share of loans
-- that were performing at the start of that quarter (a quarterly default rate).
-- This is the view that reveals time shocks, such as the 2024 stress overlay.
SET search_path TO loan_portfolio;
WITH q AS (
    SELECT generate_series(DATE '2021-07-01', DATE '2026-07-01', INTERVAL '3 months')::date AS quarter_start
),
exposed AS (
    SELECT q.quarter_start, v.product,
           COUNT(*) AS performing_at_start,
           COUNT(*) FILTER (WHERE v.default_date >= q.quarter_start
                              AND v.default_date <  q.quarter_start + INTERVAL '3 months') AS new_defaults
    FROM q
    JOIN v_loan_book v
      ON v.disbursement_date < q.quarter_start
     AND (v.default_date IS NULL OR v.default_date >= q.quarter_start)
     AND (v.closed_date  IS NULL OR v.closed_date  >= q.quarter_start)
    GROUP BY q.quarter_start, v.product
)
SELECT quarter_start, product, performing_at_start, new_defaults,
       ROUND(100.0 * new_defaults / NULLIF(performing_at_start, 0), 2) AS quarterly_default_rate_pct
FROM exposed
ORDER BY quarter_start, product;
