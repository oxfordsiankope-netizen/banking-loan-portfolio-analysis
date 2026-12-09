-- q11  Herfindahl-Hirschman Index (HHI) of the live book by dimension.
-- HHI = sum of squared shares (in %), ranging up to 10,000 for one segment.
-- "Equivalent number of segments" = 10,000 / HHI.
SET search_path TO loan_portfolio;
WITH s AS (
    SELECT 'Product' AS dimension, product AS segment, SUM(outstanding_balance) AS bal FROM v_loan_book WHERE is_on_book GROUP BY product
    UNION ALL SELECT 'Branch', branch_name, SUM(outstanding_balance) FROM v_loan_book WHERE is_on_book GROUP BY branch_name
    UNION ALL SELECT 'Province', province, SUM(outstanding_balance) FROM v_loan_book WHERE is_on_book GROUP BY province
    UNION ALL SELECT 'Single borrower', customer_id::text, SUM(outstanding_balance) FROM v_loan_book WHERE is_on_book GROUP BY customer_id
), sh AS (
    SELECT dimension, segment, 100 * bal / SUM(bal) OVER (PARTITION BY dimension) AS share_pct FROM s
)
SELECT dimension,
       COUNT(*)                                AS segments,
       ROUND(MAX(share_pct), 2)                AS largest_share_pct,
       ROUND(SUM(share_pct ^ 2), 1)            AS hhi,
       ROUND(10000 / SUM(share_pct ^ 2), 1)    AS equivalent_segments
FROM sh
GROUP BY dimension
ORDER BY hhi DESC;
