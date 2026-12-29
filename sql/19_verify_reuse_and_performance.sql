-- E-commerce Sales Analysis (fictional company, synthetic data)
-- 19_verify_reuse_and_performance.sql: checks the views, the procedure and the index.
-- Read-only. It returns 5 results: 1 table with 32 checks, then 2 results from each CALL.
--
-- Fixed expected values come from scripts 09, 10, 11 and 14.
-- Totals are compared before rounding.

USE ecommerce_sales;

-- The decision from script 18: 'KEEP' or 'DROP'
SET @index_decision = 'KEEP';

WITH
base_lines AS (
    -- A direct calculation from the base tables, without any view
    SELECT i.quantity * i.unit_price - i.discount_amount AS line_revenue
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    WHERE o.order_status = 'Delivered'
),
rfm AS (
    SELECT customer_id, segment_name
    FROM vw_customer_rfm
),
table_indexes AS (
    -- One row per index, with its columns in order
    SELECT
        TABLE_NAME AS table_name,
        INDEX_NAME AS index_name,
        GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX) AS indexed_columns
    FROM information_schema.STATISTICS
    WHERE TABLE_SCHEMA = 'ecommerce_sales'
      AND TABLE_NAME IN ('customers', 'categories', 'products', 'orders', 'order_items', 'payments')
    GROUP BY TABLE_NAME, INDEX_NAME
),
checks AS (
    -- Views and procedure exist
    SELECT 1 AS check_no, 'Views that exist with SQL SECURITY INVOKER' AS check_name, 5 AS expected,
        (SELECT COUNT(*) FROM information_schema.VIEWS
         WHERE TABLE_SCHEMA = 'ecommerce_sales' AND SECURITY_TYPE = 'INVOKER'
           AND TABLE_NAME IN ('vw_delivered_sales', 'vw_monthly_sales', 'vw_category_performance',
                              'vw_product_performance', 'vw_customer_rfm')) AS found
    UNION ALL SELECT 2, 'sp_sales_report exists with SQL SECURITY INVOKER', 1,
        (SELECT COUNT(*) FROM information_schema.ROUTINES
         WHERE ROUTINE_SCHEMA = 'ecommerce_sales' AND ROUTINE_TYPE = 'PROCEDURE'
           AND ROUTINE_NAME = 'sp_sales_report' AND SECURITY_TYPE = 'INVOKER')

    -- vw_delivered_sales
    UNION ALL SELECT 3, 'vw_delivered_sales: revenue', 46731004.20,
        (SELECT SUM(line_revenue) FROM vw_delivered_sales)
    UNION ALL SELECT 4, 'vw_delivered_sales: revenue = base tables', (SELECT SUM(line_revenue) FROM base_lines),
        (SELECT SUM(line_revenue) FROM vw_delivered_sales)
    UNION ALL SELECT 5, 'vw_delivered_sales: rows = base tables', (SELECT COUNT(*) FROM base_lines),
        (SELECT COUNT(*) FROM vw_delivered_sales)
    UNION ALL SELECT 6, 'vw_delivered_sales: different orders', 8504,
        (SELECT COUNT(DISTINCT order_id) FROM vw_delivered_sales)

    -- vw_monthly_sales
    UNION ALL SELECT 7, 'vw_monthly_sales: rows', 24, (SELECT COUNT(*) FROM vw_monthly_sales)
    UNION ALL SELECT 8, 'vw_monthly_sales: revenue', 46731004.20, (SELECT SUM(revenue) FROM vw_monthly_sales)

    -- vw_category_performance
    UNION ALL SELECT 9, 'vw_category_performance: rows', 8, (SELECT COUNT(*) FROM vw_category_performance)
    UNION ALL SELECT 10, 'vw_category_performance: revenue', 46731004.20,
        (SELECT SUM(revenue) FROM vw_category_performance)
    -- 2698 = the affected orders of the 8 categories in script 11, added up only as a check
    UNION ALL SELECT 11, 'vw_category_performance: cancelled or returned', 2698,
        (SELECT SUM(cancelled_or_returned_orders) FROM vw_category_performance)

    -- vw_product_performance
    UNION ALL SELECT 12, 'vw_product_performance: rows', 120, (SELECT COUNT(*) FROM vw_product_performance)
    UNION ALL SELECT 13, 'vw_product_performance: revenue', 46731004.20,
        (SELECT SUM(revenue) FROM vw_product_performance)
    UNION ALL SELECT 14, 'Products with 0 units and 0 revenue', 5,
        (SELECT COUNT(*) FROM vw_product_performance WHERE units_sold = 0 AND revenue = 0)
    UNION ALL SELECT 15, 'Of these, products that were never ordered', 5,
        (SELECT COUNT(*) FROM vw_product_performance AS v
         WHERE v.units_sold = 0 AND v.revenue = 0
           AND NOT EXISTS (SELECT 1 FROM order_items AS i WHERE i.product_id = v.product_id))

    -- vw_customer_rfm
    UNION ALL SELECT 16, 'vw_customer_rfm: rows', 1607, (SELECT COUNT(*) FROM rfm)
    UNION ALL SELECT 17, 'vw_customer_rfm: different customers', 1607, (SELECT COUNT(DISTINCT customer_id) FROM rfm)
    UNION ALL SELECT 18, 'Segment: Champions', 268,
        (SELECT COUNT(*) FROM rfm WHERE segment_name = 'Champions')
    UNION ALL SELECT 19, 'Segment: Loyal Customers', 182,
        (SELECT COUNT(*) FROM rfm WHERE segment_name = 'Loyal Customers')
    UNION ALL SELECT 20, 'Segment: Recent Low-Frequency', 217,
        (SELECT COUNT(*) FROM rfm WHERE segment_name = 'Recent Low-Frequency')
    UNION ALL SELECT 21, 'Segment: At Risk', 275,
        (SELECT COUNT(*) FROM rfm WHERE segment_name = 'At Risk')
    UNION ALL SELECT 22, 'Segment: Potential Loyalists', 293,
        (SELECT COUNT(*) FROM rfm WHERE segment_name = 'Potential Loyalists')
    UNION ALL SELECT 23, 'Segment: Hibernating', 372,
        (SELECT COUNT(*) FROM rfm WHERE segment_name = 'Hibernating')

    -- Privacy
    UNION ALL SELECT 24, 'Email columns in the views', 0,
        (SELECT COUNT(*) FROM information_schema.COLUMNS
         WHERE TABLE_SCHEMA = 'ecommerce_sales' AND LEFT(TABLE_NAME, 3) = 'vw_'
           AND COLUMN_NAME LIKE '%email%')

    -- The final tables still have the same number of rows
    UNION ALL SELECT 25, 'Rows in customers', 2000, (SELECT COUNT(*) FROM customers)
    UNION ALL SELECT 26, 'Rows in categories', 8, (SELECT COUNT(*) FROM categories)
    UNION ALL SELECT 27, 'Rows in products', 120, (SELECT COUNT(*) FROM products)
    UNION ALL SELECT 28, 'Rows in orders', 10000, (SELECT COUNT(*) FROM orders)
    UNION ALL SELECT 29, 'Rows in order_items', 21110, (SELECT COUNT(*) FROM order_items)
    UNION ALL SELECT 30, 'Rows in payments', 9800, (SELECT COUNT(*) FROM payments)

    -- Index
    UNION ALL SELECT 31, CONCAT('Visible test index, decision: ', @index_decision),
        IF(@index_decision = 'KEEP', 1, 0),
        (SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS
         WHERE TABLE_SCHEMA = 'ecommerce_sales' AND TABLE_NAME = 'orders'
           AND INDEX_NAME = 'idx_orders_status_date' AND IS_VISIBLE = 'YES')
    UNION ALL SELECT 32, 'Identical indexes on the same table', 0,
        (SELECT COUNT(*)
         FROM table_indexes AS a
         INNER JOIN table_indexes AS b
             ON b.table_name = a.table_name
            AND b.indexed_columns = a.indexed_columns
            AND b.index_name > a.index_name)
)
SELECT
    check_no,
    check_name,
    expected,
    found,
    IF(found = expected, 'PASS', 'FAIL') AS result
FROM checks
ORDER BY check_no;

-- Full period: revenue must be 46731004.20
CALL sp_sales_report('2024-01-01', '2025-12-31', NULL);

-- November 2025: revenue must be 3198944.40
CALL sp_sales_report('2025-11-01', '2025-11-30', NULL);
