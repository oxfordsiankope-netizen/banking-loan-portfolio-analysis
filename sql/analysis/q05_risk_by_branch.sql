-- q05  PAR30, NPL ratio and lifetime default rate by booking branch.
-- RANK() orders branches by NPL ratio so management sees the worst first.
SET search_path TO loan_portfolio;
SELECT branch_name, province,
       COUNT(*) FILTER (WHERE is_on_book)                                   AS loans_on_book,
       ROUND(SUM(outstanding_balance) FILTER (WHERE is_on_book) / 1e6, 2)   AS gross_book_zmw_m,
       ROUND(100 * SUM(outstanding_balance) FILTER (WHERE days_past_due >= 30)
                 / NULLIF(SUM(outstanding_balance) FILTER (WHERE is_on_book), 0), 2) AS par30_pct,
       ROUND(100 * SUM(outstanding_balance) FILTER (WHERE days_past_due >= 90)
                 / NULLIF(SUM(outstanding_balance) FILTER (WHERE is_on_book), 0), 2) AS npl_ratio_pct,
       ROUND(100.0 * COUNT(*) FILTER (WHERE ever_defaulted) / COUNT(*), 2)  AS lifetime_default_rate_pct,
       ROUND(COALESCE(SUM(write_off_amount), 0) / 1e6, 2)                   AS write_offs_zmw_m,
       RANK() OVER (ORDER BY SUM(outstanding_balance) FILTER (WHERE days_past_due >= 90)
                         / NULLIF(SUM(outstanding_balance) FILTER (WHERE is_on_book), 0) DESC) AS npl_rank
FROM v_loan_book
GROUP BY branch_name, province
ORDER BY npl_rank;
