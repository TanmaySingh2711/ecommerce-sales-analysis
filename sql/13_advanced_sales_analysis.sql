-- E-commerce Sales Analysis (fictional company, synthetic data)
-- 13_advanced_sales_analysis.sql: answers business questions 11, 12 and 14.
-- Read-only. It uses only the final tables and returns 4 results.
--
-- Definitions:
--   Line revenue = quantity * unit_price - discount_amount
--   Revenue, order counts and customer spend use Delivered orders only.
-- Values are rounded only in the final SELECT.

USE ecommerce_sales;

-- ---------------------------------------------------------------
-- Question 11, check first: is any calendar month missing?
-- LAG() looks at the previous ROW, not the previous calendar month. If a month
--   were missing, LAG would compare the wrong months without any warning.
-- One row = the whole period. missing_months must be 0.
-- ---------------------------------------------------------------
WITH
monthly_revenue AS (
    -- One row per month: revenue of delivered orders
    SELECT
        CAST(DATE_FORMAT(o.order_date, '%Y-%m-01') AS DATE) AS month_start,
        SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    WHERE o.order_status = 'Delivered'
    GROUP BY CAST(DATE_FORMAT(o.order_date, '%Y-%m-01') AS DATE)
)
SELECT
    MIN(month_start) AS first_month,
    MAX(month_start) AS last_month,
    COUNT(*) AS months_found,
    TIMESTAMPDIFF(MONTH, MIN(month_start), MAX(month_start)) + 1 AS months_expected,
    TIMESTAMPDIFF(MONTH, MIN(month_start), MAX(month_start)) + 1 - COUNT(*) AS missing_months
FROM monthly_revenue;

-- ---------------------------------------------------------------
-- Question 11: What is the month-over-month revenue growth percentage?
-- Approach: LAG(revenue, 1) brings the value of the previous row into the current row.
--   LAG(revenue, 12) brings the same month of the previous year, which compares
--   the same season.
-- Growth % = (this month - earlier month) / earlier month * 100
-- One row = one month.
-- The first month has no previous month, so its growth is NULL. A 0 would wrongly
--   say that revenue did not change. For the same reason, 2024 has no yearly growth.
-- December 2025 is understated, because some late orders were still Placed or Shipped.
-- ---------------------------------------------------------------
WITH
monthly_revenue AS (
    -- One row per month: revenue of delivered orders
    SELECT
        CAST(DATE_FORMAT(o.order_date, '%Y-%m-01') AS DATE) AS month_start,
        SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    WHERE o.order_status = 'Delivered'
    GROUP BY CAST(DATE_FORMAT(o.order_date, '%Y-%m-01') AS DATE)
),
monthly_comparison AS (
    SELECT
        month_start,
        revenue,
        LAG(revenue, 1) OVER (ORDER BY month_start) AS previous_month_revenue,
        LAG(revenue, 12) OVER (ORDER BY month_start) AS same_month_last_year
    FROM monthly_revenue
)
SELECT
    DATE_FORMAT(month_start, '%Y-%m') AS order_month,
    ROUND(revenue, 2) AS revenue,
    ROUND(previous_month_revenue, 2) AS previous_month_revenue,
    ROUND(revenue - previous_month_revenue, 2) AS change_in_inr,
    ROUND((revenue - previous_month_revenue) * 100
        / NULLIF(previous_month_revenue, 0), 2) AS mom_growth_percent,
    ROUND(same_month_last_year, 2) AS same_month_last_year,
    ROUND((revenue - same_month_last_year) * 100
        / NULLIF(same_month_last_year, 0), 2) AS yoy_growth_percent
FROM monthly_comparison
ORDER BY month_start;

-- ---------------------------------------------------------------
-- Question 12: What are the top 3 products by revenue within each category?
-- Approach: DENSE_RANK() ranks the products. PARTITION BY restarts the ranking
--   for each category.
-- One row = one product.
--
-- Example of a tie, for revenues 500, 400, 400 and 300:
--   ROW_NUMBER: 1, 2, 3, 4   always different, so one tied product looks better
--   RANK:       1, 2, 2, 4   equal values share a rank, then a number is skipped
--   DENSE_RANK: 1, 2, 2, 3   equal values share a rank, and no number is skipped
-- With DENSE_RANK, tied products are all kept, so a category could show more
--   than 3 rows. Tied products are listed in product_id order.
--
-- Why the rank is filtered outside the CTE: WHERE runs before window functions,
--   so the rank does not exist yet at that point. The CTE calculates it first,
--   and the outer query can then filter it.
-- ---------------------------------------------------------------
WITH
product_revenue AS (
    -- One row per product: units and revenue of delivered orders
    SELECT
        p.category_id,
        p.product_id,
        p.product_name,
        SUM(i.quantity) AS units_sold,
        SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    INNER JOIN products AS p ON p.product_id = i.product_id
    WHERE o.order_status = 'Delivered'
    GROUP BY p.category_id, p.product_id, p.product_name
),
ranked_products AS (
    SELECT
        category_id,
        product_id,
        product_name,
        units_sold,
        revenue,
        DENSE_RANK() OVER (PARTITION BY category_id ORDER BY revenue DESC) AS product_rank,
        SUM(revenue) OVER (PARTITION BY category_id) AS category_revenue
    FROM product_revenue
)
SELECT
    c.category_name,
    r.product_rank,
    r.product_id,
    r.product_name,
    r.units_sold,
    ROUND(r.revenue, 2) AS revenue,
    ROUND(r.revenue * 100 / NULLIF(r.category_revenue, 0), 2) AS percent_of_category
FROM ranked_products AS r
INNER JOIN categories AS c ON c.category_id = r.category_id
WHERE r.product_rank <= 3
ORDER BY c.category_name, r.product_rank, r.product_id;

-- ---------------------------------------------------------------
-- Question 14: What is the cumulative revenue over time, by month?
-- Approach: SUM() OVER adds up revenue from the first row to the current row.
--   ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW says exactly that.
--   PARTITION BY YEAR(month_start) makes a separate group for each year, so the
--   yearly total starts again in January 2025.
-- One row = one month.
-- ---------------------------------------------------------------
WITH
monthly_revenue AS (
    -- One row per month: revenue of delivered orders
    SELECT
        CAST(DATE_FORMAT(o.order_date, '%Y-%m-01') AS DATE) AS month_start,
        SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    WHERE o.order_status = 'Delivered'
    GROUP BY CAST(DATE_FORMAT(o.order_date, '%Y-%m-01') AS DATE)
),
running_totals AS (
    SELECT
        month_start,
        revenue,
        SUM(revenue) OVER (
            ORDER BY month_start
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS cumulative_revenue,
        SUM(revenue) OVER (
            PARTITION BY YEAR(month_start)
            ORDER BY month_start
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS year_to_date_revenue,
        SUM(revenue) OVER () AS total_revenue
    FROM monthly_revenue
)
SELECT
    DATE_FORMAT(month_start, '%Y-%m') AS order_month,
    ROUND(revenue, 2) AS revenue,
    ROUND(cumulative_revenue, 2) AS cumulative_revenue,
    ROUND(year_to_date_revenue, 2) AS year_to_date_revenue,
    ROUND(cumulative_revenue * 100 / NULLIF(total_revenue, 0), 2) AS cumulative_percent
FROM running_totals
ORDER BY month_start;
