-- q08  Vintage analysis: cumulative default rate by disbursement year (cohort)
-- and months on book (MOB). A loan counts as defaulted at MOB m if its
-- default_date falls within m months of disbursement.
-- Right-censoring: a cohort is only shown at MOB m if ALL its loans have
-- been on book for at least m months, otherwise the rate would be understated.
SET search_path TO loan_portfolio;
WITH mob AS (SELECT generate_series(3, 60, 3) AS months_on_book),
cohort AS (
    SELECT vintage_year, disbursement_date, default_date, snapshot_date FROM v_loan_book
),
grid AS (
    SELECT c.vintage_year, m.months_on_book,
           COUNT(*) AS loans,
           COUNT(*) FILTER (WHERE c.default_date <= c.disbursement_date + make_interval(months => m.months_on_book)) AS defaulted_by_mob,
           MAX(c.disbursement_date) AS latest_disbursement,
           MAX(c.snapshot_date) AS snapshot_date
    FROM cohort c CROSS JOIN mob m
    GROUP BY c.vintage_year, m.months_on_book
)
SELECT vintage_year, months_on_book, loans, defaulted_by_mob,
       ROUND(100.0 * defaulted_by_mob / loans, 2) AS cumulative_default_rate_pct
FROM grid
WHERE latest_disbursement + make_interval(months => months_on_book) <= snapshot_date
ORDER BY vintage_year, months_on_book;
