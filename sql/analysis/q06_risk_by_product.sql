-- q06  Portfolio mix and credit quality by product and collateral.
SET search_path TO loan_portfolio;
SELECT product,
       COUNT(*)                                                             AS loans_ever,
       COUNT(*) FILTER (WHERE is_on_book)                                   AS loans_on_book,
       ROUND(SUM(outstanding_balance) FILTER (WHERE is_on_book) / 1e6, 2)   AS gross_book_zmw_m,
       ROUND(100 * SUM(outstanding_balance) FILTER (WHERE is_on_book)
                 / SUM(SUM(outstanding_balance) FILTER (WHERE is_on_book)) OVER (), 2) AS share_of_book_pct,
       ROUND(AVG(interest_rate_pct), 2)                                     AS avg_rate_pct,
       ROUND(100 * SUM(outstanding_balance) FILTER (WHERE days_past_due >= 30)
                 / NULLIF(SUM(outstanding_balance) FILTER (WHERE is_on_book), 0), 2) AS par30_pct,
       ROUND(100 * SUM(outstanding_balance) FILTER (WHERE days_past_due >= 90)
                 / NULLIF(SUM(outstanding_balance) FILTER (WHERE is_on_book), 0), 2) AS npl_ratio_pct,
       ROUND(100.0 * COUNT(*) FILTER (WHERE ever_defaulted) / COUNT(*), 2)  AS lifetime_default_rate_pct
FROM v_loan_book
GROUP BY product
ORDER BY gross_book_zmw_m DESC;
