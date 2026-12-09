-- q04  Ageing of the live book by days-past-due bucket and IFRS 9 stage.
-- Window function SUM() OVER () gives each bucket's share of the whole book.
SET search_path TO loan_portfolio;
SELECT dpd_bucket,
       ifrs9_stage,
       COUNT(*)                                                        AS loans,
       ROUND(SUM(outstanding_balance) / 1e6, 2)                        AS balance_zmw_m,
       ROUND(100 * SUM(outstanding_balance) / SUM(SUM(outstanding_balance)) OVER (), 2) AS pct_of_book,
       ROUND(100 * SUM(SUM(outstanding_balance)) OVER (ORDER BY dpd_bucket DESC)
                 / SUM(SUM(outstanding_balance)) OVER (), 2)           AS pct_of_book_at_or_worse
FROM v_loan_book
WHERE is_on_book
GROUP BY dpd_bucket, ifrs9_stage
ORDER BY dpd_bucket;
