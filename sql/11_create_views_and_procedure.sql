-- E-commerce Sales Analysis (fictional company, synthetic data)
-- 11_create_views_and_procedure.sql: creates 5 views and sp_sales_report. Safe to run again.
-- It returns 2 results: the views and the procedure. No table data is changed.
--
-- What a view is: a saved SELECT with a name. A normal MySQL view stores the QUERY,
--   not the data. Each time it is used, MySQL runs the query on the current tables.
--   It reuses logic, but it does not make a query faster by itself.
--
-- Definitions, the same as in scripts 08 to 10:
--   Line revenue = quantity * unit_price - discount_amount
--   Revenue      = sum of line revenue for Delivered orders only
--   The other views read revenue from vw_delivered_sales and never calculate it again.
--
-- SQL SECURITY INVOKER: the view runs with the permissions of the person who uses it,
--   not of the person who created it. No DEFINER is written, so this file has no username.
-- Values are not rounded here. Division in MySQL still keeps only a limited number of
--   decimals. Use ROUND in the query that shows the result.
-- There is no ORDER BY in a view. Sorting belongs in the query that uses the view,
--   because each report may need a different order. Sorting here could be wasted work,
--   and the outer query would not have to keep that order.

USE ecommerce_sales;

-- ---------------------------------------------------------------
-- 1. vw_delivered_sales: the base view. This is the single place where revenue is defined.
-- One row = one product line of a delivered order.
-- Example:
--   SELECT city, ROUND(SUM(line_revenue), 2) AS revenue
--   FROM vw_delivered_sales GROUP BY city ORDER BY revenue DESC;
-- ---------------------------------------------------------------
CREATE OR REPLACE
    SQL SECURITY INVOKER
VIEW vw_delivered_sales AS
SELECT
    o.order_id,
    o.order_date,
    o.customer_id,
    cu.city,
    cu.state,
    i.product_id,
    p.product_name,
    c.category_name,
    i.quantity,
    i.unit_price,
    i.discount_amount,
    i.quantity * i.unit_price - i.discount_amount AS line_revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
INNER JOIN customers AS cu ON cu.customer_id = o.customer_id
INNER JOIN products AS p ON p.product_id = i.product_id
INNER JOIN categories AS c ON c.category_id = p.category_id
WHERE o.order_status = 'Delivered';

-- ---------------------------------------------------------------
-- 2. vw_monthly_sales: sales and growth per month.
-- One row = one month with delivered orders.
-- The first month has no previous month, so its growth is NULL.
-- LAG reads the previous row. This is correct because no month is missing (script 09).
-- Example:
--   SELECT order_month, ROUND(revenue, 2) AS revenue, ROUND(mom_growth_percent, 2) AS growth
--   FROM vw_monthly_sales ORDER BY order_month;
-- ---------------------------------------------------------------
CREATE OR REPLACE
    SQL SECURITY INVOKER
VIEW vw_monthly_sales AS
WITH
monthly_totals AS (
    SELECT
        DATE_FORMAT(order_date, '%Y-%m') AS order_month,
        COUNT(DISTINCT order_id) AS delivered_orders,
        SUM(line_revenue) AS revenue
    FROM vw_delivered_sales
    GROUP BY DATE_FORMAT(order_date, '%Y-%m')
),
monthly_comparison AS (
    SELECT
        order_month,
        delivered_orders,
        revenue,
        LAG(revenue, 1) OVER (ORDER BY order_month) AS previous_month_revenue
    FROM monthly_totals
)
SELECT
    order_month,
    delivered_orders,
    revenue,
    revenue / NULLIF(delivered_orders, 0) AS average_order_value,
    previous_month_revenue,
    (revenue - previous_month_revenue) * 100
        / NULLIF(previous_month_revenue, 0) AS mom_growth_percent
FROM monthly_comparison;

-- ---------------------------------------------------------------
-- 3. vw_category_performance: sales and cancellation/return rate per category.
-- One row = one category.
-- Do not add up the order counts. An order with products from two categories
--   is counted once in each. Revenue can be added up.
-- placed_orders includes every status, so it must come from the base tables.
-- Joining on category_name is safe, because the name is UNIQUE in categories.
-- Example:
--   SELECT category_name, ROUND(revenue, 2) AS revenue,
--          ROUND(cancel_return_percent, 2) AS cancel_return_percent
--   FROM vw_category_performance ORDER BY cancel_return_percent DESC;
-- ---------------------------------------------------------------
CREATE OR REPLACE
    SQL SECURITY INVOKER
VIEW vw_category_performance AS
WITH
delivered_totals AS (
    SELECT
        category_name,
        COUNT(DISTINCT order_id) AS delivered_orders,
        SUM(quantity) AS units_sold,
        SUM(line_revenue) AS revenue
    FROM vw_delivered_sales
    GROUP BY category_name
),
order_categories AS (
    -- DISTINCT gives one row per order and category, for orders of every status
    SELECT DISTINCT
        o.order_id,
        o.order_status,
        p.category_id
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    INNER JOIN products AS p ON p.product_id = i.product_id
),
placed_totals AS (
    SELECT
        category_id,
        COUNT(*) AS placed_orders,
        SUM(order_status IN ('Cancelled', 'Returned')) AS cancelled_or_returned_orders
    FROM order_categories
    GROUP BY category_id
),
category_totals AS (
    -- LEFT JOIN keeps a category even if it has no orders
    SELECT
        c.category_name,
        COALESCE(d.delivered_orders, 0) AS delivered_orders,
        COALESCE(d.units_sold, 0) AS units_sold,
        COALESCE(d.revenue, 0) AS revenue,
        COALESCE(t.placed_orders, 0) AS placed_orders,
        COALESCE(t.cancelled_or_returned_orders, 0) AS cancelled_or_returned_orders
    FROM categories AS c
    LEFT JOIN delivered_totals AS d ON d.category_name = c.category_name
    LEFT JOIN placed_totals AS t ON t.category_id = c.category_id
)
SELECT
    category_name,
    delivered_orders,
    units_sold,
    revenue,
    revenue * 100 / NULLIF(SUM(revenue) OVER (), 0) AS percent_of_revenue,
    placed_orders,
    cancelled_or_returned_orders,
    cancelled_or_returned_orders * 100 / NULLIF(placed_orders, 0) AS cancel_return_percent
FROM category_totals;

-- ---------------------------------------------------------------
-- 4. vw_product_performance: sales and rank per product.
-- One row = one product. All products are kept, also those that were never sold.
-- vw_delivered_sales has only sold products, so the list starts from products.
-- DENSE_RANK gives equal revenues the same rank. Unsold products come last.
-- Example:
--   SELECT category_name, category_rank, product_name, ROUND(revenue, 2) AS revenue
--   FROM vw_product_performance WHERE category_rank <= 3
--   ORDER BY category_name, category_rank, product_id;
-- ---------------------------------------------------------------
CREATE OR REPLACE
    SQL SECURITY INVOKER
VIEW vw_product_performance AS
WITH
sold_products AS (
    SELECT
        product_id,
        SUM(quantity) AS units_sold,
        SUM(line_revenue) AS revenue
    FROM vw_delivered_sales
    GROUP BY product_id
),
product_totals AS (
    SELECT
        p.product_id,
        p.product_name,
        c.category_name,
        COALESCE(s.units_sold, 0) AS units_sold,
        COALESCE(s.revenue, 0) AS revenue
    FROM products AS p
    INNER JOIN categories AS c ON c.category_id = p.category_id
    LEFT JOIN sold_products AS s ON s.product_id = p.product_id
)
SELECT
    product_id,
    product_name,
    category_name,
    units_sold,
    revenue,
    DENSE_RANK() OVER (PARTITION BY category_name ORDER BY revenue DESC) AS category_rank
FROM product_totals;

-- ---------------------------------------------------------------
-- 5. vw_customer_rfm: RFM values, scores and segment per customer.
-- One row = one purchasing customer. The email address is left out on purpose.
-- The scores and segment rules are the same as in script 09, which explains them.
-- The snapshot date uses the latest order of any status, so it needs the orders table.
-- Example:
--   SELECT segment_name, COUNT(*) AS customers, ROUND(SUM(monetary), 2) AS revenue
--   FROM vw_customer_rfm GROUP BY segment_name ORDER BY revenue DESC;
-- ---------------------------------------------------------------
CREATE OR REPLACE
    SQL SECURITY INVOKER
VIEW vw_customer_rfm AS
WITH
snapshot AS (
    -- The day after the latest order of any status
    SELECT DATE(MAX(order_date)) + INTERVAL 1 DAY AS snapshot_date
    FROM orders
),
rfm_values AS (
    SELECT
        d.customer_id,
        DATEDIFF(MAX(s.snapshot_date), MAX(d.order_date)) AS recency_days,
        COUNT(DISTINCT d.order_id) AS frequency,
        SUM(d.line_revenue) AS monetary
    FROM vw_delivered_sales AS d
    CROSS JOIN snapshot AS s
    GROUP BY d.customer_id
),
rfm_scores AS (
    -- Scores from 1 to 5, where 5 is best
    SELECT
        customer_id,
        recency_days,
        frequency,
        monetary,
        LEAST(5, FLOOR(PERCENT_RANK() OVER (ORDER BY recency_days DESC) * 5) + 1) AS r_score,
        LEAST(5, FLOOR(PERCENT_RANK() OVER (ORDER BY frequency) * 5) + 1) AS f_score,
        LEAST(5, FLOOR(PERCENT_RANK() OVER (ORDER BY monetary) * 5) + 1) AS m_score
    FROM rfm_values
)
SELECT
    r.customer_id,
    CONCAT(cu.first_name, ' ', cu.last_name) AS customer_name,
    cu.city,
    r.recency_days,
    r.frequency,
    r.monetary,
    r.r_score,
    r.f_score,
    r.m_score,
    -- CASE uses the first rule that matches, so each customer gets one segment
    CASE
        WHEN r.r_score >= 4 AND r.f_score >= 4 AND r.m_score >= 4 THEN 'Champions'
        WHEN r.r_score >= 3 AND r.f_score >= 4 THEN 'Loyal Customers'
        WHEN r.r_score >= 4 AND r.f_score <= 2 THEN 'Recent Low-Frequency'
        WHEN r.r_score <= 2 AND r.f_score >= 3 THEN 'At Risk'
        WHEN r.r_score >= 3 THEN 'Potential Loyalists'
        ELSE 'Hibernating'
    END AS segment_name
FROM rfm_scores AS r
INNER JOIN customers AS cu ON cu.customer_id = r.customer_id;

-- ---------------------------------------------------------------
-- Result: the 5 views and how many rows each one returns
-- ---------------------------------------------------------------
SELECT 'vw_delivered_sales' AS view_name, COUNT(*) AS row_count FROM vw_delivered_sales
UNION ALL SELECT 'vw_monthly_sales', COUNT(*) FROM vw_monthly_sales
UNION ALL SELECT 'vw_category_performance', COUNT(*) FROM vw_category_performance
UNION ALL SELECT 'vw_product_performance', COUNT(*) FROM vw_product_performance
UNION ALL SELECT 'vw_customer_rfm', COUNT(*) FROM vw_customer_rfm;

-- ===============================================================
-- Stored procedure
-- sp_sales_report(p_start_date, p_end_date, p_category_name) returns 2 results:
--   1. Summary: one row for the period and category
--   2. Top 5 products by revenue. With equal revenue, the lower product_id comes first.
-- p_end_date is included. A NULL category means all categories.
-- A period without sales returns zeros in result 1 and no rows in result 2.
-- The procedure only reads data.
--
-- Why DELIMITER is needed: a semicolon normally ends a statement. The procedure
--   contains many semicolons, so the client would send only the first part.
--   Changing the delimiter to $$ keeps the whole procedure together.
--   DELIMITER is a command for the client (Workbench), not for the MySQL server.
--
-- Why the dates are not compared with BETWEEN: order_date has a time. A plain date
--   such as 2025-11-30 means 2025-11-30 00:00:00, so BETWEEN would lose almost every
--   order placed on the last day. "Before the next day" keeps the whole last day.
-- ===============================================================
DROP PROCEDURE IF EXISTS sp_sales_report;

DELIMITER $$

CREATE PROCEDURE sp_sales_report (
    IN p_start_date     DATE,
    IN p_end_date       DATE,
    IN p_category_name  VARCHAR(50)
)
READS SQL DATA
SQL SECURITY INVOKER
BEGIN
    -- 1. Check the inputs. SIGNAL stops the procedure and shows our own message.
    --    SQLSTATE 45000 means an error defined by the user.
    IF p_start_date IS NULL OR p_end_date IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Start date and end date are required.';
    END IF;

    IF p_start_date > p_end_date THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Start date must not be after end date.';
    END IF;

    IF p_category_name IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM categories WHERE category_name = p_category_name) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Category not found. Use a name from categories, or NULL for all.';
    END IF;

    -- 2. Summary. There is no GROUP BY, so it always returns one row.
    --    COALESCE shows 0 when there are no sales. NULLIF prevents division by zero.
    --    With a category, revenue_per_order counts only the items of that category,
    --    so it is not the full average order value (AOV).
    SELECT
        p_start_date AS start_date,
        p_end_date AS end_date,
        COALESCE(p_category_name, 'All categories') AS category,
        COUNT(DISTINCT order_id) AS delivered_orders,
        COUNT(DISTINCT customer_id) AS purchasing_customers,
        COALESCE(SUM(quantity), 0) AS units_sold,
        COALESCE(ROUND(SUM(line_revenue), 2), 0) AS revenue,
        COALESCE(ROUND(SUM(line_revenue) / NULLIF(COUNT(DISTINCT order_id), 0), 2), 0) AS revenue_per_order
    FROM vw_delivered_sales
    WHERE order_date >= p_start_date
      AND order_date < p_end_date + INTERVAL 1 DAY
      AND (p_category_name IS NULL OR category_name = p_category_name);

    -- 3. Top 5 products
    SELECT
        product_id,
        product_name,
        category_name,
        SUM(quantity) AS units_sold,
        ROUND(SUM(line_revenue), 2) AS revenue
    FROM vw_delivered_sales
    WHERE order_date >= p_start_date
      AND order_date < p_end_date + INTERVAL 1 DAY
      AND (p_category_name IS NULL OR category_name = p_category_name)
    GROUP BY product_id, product_name, category_name
    ORDER BY SUM(line_revenue) DESC, product_id
    LIMIT 5;
END$$

DELIMITER ;

-- Result: the procedure exists and uses the permissions of the caller
SELECT
    ROUTINE_NAME AS procedure_name,
    SECURITY_TYPE AS security_type,
    SQL_DATA_ACCESS AS data_access
FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA = 'ecommerce_sales'
  AND ROUTINE_NAME = 'sp_sales_report';

-- Example calls. Copy a line into a new tab without the two dashes.
-- Full period:
--   CALL sp_sales_report('2024-01-01', '2025-12-31', NULL);
-- November 2025:
--   CALL sp_sales_report('2025-11-01', '2025-11-30', NULL);
-- One category for 2025:
--   CALL sp_sales_report('2025-01-01', '2025-12-31', 'Electronics');

-- Wrong calls. Run them one at a time. Each must show an error.
-- Reversed dates:
--   CALL sp_sales_report('2025-12-31', '2025-01-01', NULL);
-- NULL date:
--   CALL sp_sales_report(NULL, '2025-12-31', NULL);
-- Category that does not exist:
--   CALL sp_sales_report('2025-01-01', '2025-12-31', 'Furniture');
