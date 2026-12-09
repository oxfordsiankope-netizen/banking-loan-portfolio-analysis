-- q10  Single-name concentration: the 20 largest borrower exposures.
-- Running SUM() OVER (ORDER BY ...) shows the cumulative share of the book.
SET search_path TO loan_portfolio;
WITH borrower AS (
    SELECT customer_id, employment_type, credit_score,
           COUNT(*)                 AS live_loans,
           SUM(outstanding_balance) AS exposure,
           MAX(days_past_due)       AS worst_dpd
    FROM v_loan_book
    WHERE is_on_book
    GROUP BY customer_id, employment_type, credit_score
), ranked AS (
    SELECT b.*,
           ROW_NUMBER() OVER (ORDER BY exposure DESC, customer_id) AS exposure_rank,
           exposure / SUM(exposure) OVER ()                        AS share
    FROM borrower b
)
SELECT exposure_rank, customer_id, employment_type, credit_score, live_loans,
       ROUND(exposure, 2)                                                  AS exposure_zmw,
       ROUND(100 * share, 3)                                               AS share_of_book_pct,
       ROUND(100 * SUM(share) OVER (ORDER BY exposure_rank), 3)            AS cumulative_share_pct,
       worst_dpd
FROM ranked
WHERE exposure_rank <= 20
ORDER BY exposure_rank;
