-- E-commerce Sales Analysis (fictional company, synthetic data)
-- 12_verify_analysis.sql: checks that the answers in scripts 10 and 11 agree.
-- Read-only. It returns 1 result with 17 checks.
--
-- Every total is calculated again from the tables. Totals are compared before
-- rounding, so no rounding difference is expected.
-- Fixed expected values: 5495.18, 5510.42 and 129617.15 come from the cleaning step (script 09).
-- 10000, 24, 5 and 0 come from the dataset design.

USE ecommerce_sales;

WITH
delivered_lines AS (
    SELECT
        o.order_id,
        o.customer_id,
        o.order_date,
        i.product_id,
        i.quantity * i.unit_price - i.discount_amount AS line_revenue
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    WHERE o.order_status = 'Delivered'
),
-- The totals that everything else is compared with
totals AS (
    SELECT
        (SELECT SUM(line_revenue) FROM delivered_lines) AS revenue,
        (SELECT COUNT(*) FROM orders WHERE order_status = 'Delivered') AS delivered_orders
),
-- Each breakdown is grouped first, as in the analysis, and added up afterwards
by_category AS (
    SELECT c.category_id, SUM(d.line_revenue) AS revenue
    FROM delivered_lines AS d
    INNER JOIN products AS p ON p.product_id = d.product_id
    INNER JOIN categories AS c ON c.category_id = p.category_id
    GROUP BY c.category_id
),
by_product AS (
    SELECT p.product_id, SUM(d.line_revenue) AS revenue
    FROM delivered_lines AS d
    INNER JOIN products AS p ON p.product_id = d.product_id
    GROUP BY p.product_id
),
by_city AS (
    SELECT c.city, SUM(d.line_revenue) AS revenue, COUNT(DISTINCT d.order_id) AS delivered_orders
    FROM delivered_lines AS d
    INNER JOIN customers AS c ON c.customer_id = d.customer_id
    GROUP BY c.city
),
order_totals AS (
    SELECT order_id, SUM(line_revenue) AS order_revenue
    FROM delivered_lines
    GROUP BY order_id
),
by_method AS (
    SELECT p.payment_method, SUM(t.order_revenue) AS revenue, COUNT(*) AS delivered_orders
    FROM order_totals AS t
    LEFT JOIN payments AS p ON p.order_id = t.order_id
    GROUP BY p.payment_method
),
by_month AS (
    SELECT
        DATE_FORMAT(order_date, '%Y-%m') AS order_month,
        SUM(line_revenue) AS revenue,
        COUNT(DISTINCT order_id) AS delivered_orders
    FROM delivered_lines
    GROUP BY DATE_FORMAT(order_date, '%Y-%m')
),
by_customer AS (
    SELECT customer_id, SUM(line_revenue) AS revenue
    FROM delivered_lines
    GROUP BY customer_id
),
checks AS (
    -- Revenue adds up to the same total
    SELECT 1 AS check_no, 'Revenue by category = total revenue' AS check_name,
        (SELECT revenue FROM totals) AS expected, (SELECT SUM(revenue) FROM by_category) AS found
    UNION ALL SELECT 2, 'Revenue by product = total revenue',
        (SELECT revenue FROM totals), (SELECT SUM(revenue) FROM by_product)
    UNION ALL SELECT 3, 'Revenue by city = total revenue',
        (SELECT revenue FROM totals), (SELECT SUM(revenue) FROM by_city)
    UNION ALL SELECT 4, 'Revenue by payment method = total revenue',
        (SELECT revenue FROM totals), (SELECT SUM(revenue) FROM by_method)
    UNION ALL SELECT 5, 'Revenue by month = total revenue',
        (SELECT revenue FROM totals), (SELECT SUM(revenue) FROM by_month)
    UNION ALL SELECT 6, 'Revenue by customer = total revenue',
        (SELECT revenue FROM totals), (SELECT SUM(revenue) FROM by_customer)

    -- Delivered orders add up. Categories are left out, because an order can have several.
    UNION ALL SELECT 7, 'Orders by city = delivered orders',
        (SELECT delivered_orders FROM totals), (SELECT SUM(delivered_orders) FROM by_city)
    UNION ALL SELECT 8, 'Orders by payment method = delivered orders',
        (SELECT delivered_orders FROM totals), (SELECT SUM(delivered_orders) FROM by_method)
    UNION ALL SELECT 9, 'Orders by month = delivered orders',
        (SELECT delivered_orders FROM totals), (SELECT SUM(delivered_orders) FROM by_month)

    -- The results agree with the cleaning step
    UNION ALL SELECT 10, 'AOV = value from the cleaning step', 5495.18,
        (SELECT ROUND(revenue / delivered_orders, 2) FROM totals)
    UNION ALL SELECT 11, 'AOV with the rejected delivered lines added back', 5510.42,
        (SELECT ROUND((revenue + 129617.15) / delivered_orders, 2) FROM totals)
    -- Independent proof of revenue: payments received for delivered orders, minus the
    -- rejected delivered lines. payment_amount is used only as a check, never as revenue.
    UNION ALL SELECT 12, 'Delivered payments - rejected lines = total revenue',
        (SELECT revenue FROM totals),
        (SELECT SUM(p.payment_amount) - 129617.15
         FROM payments AS p
         INNER JOIN orders AS o ON o.order_id = p.order_id
         WHERE o.order_status = 'Delivered')

    -- Nothing is missing
    UNION ALL SELECT 13, 'Orders in the 5 known statuses', 10000,
        (SELECT COUNT(*) FROM orders
         WHERE order_status IN ('Placed', 'Shipped', 'Delivered', 'Cancelled', 'Returned'))
    UNION ALL SELECT 14, 'Months with delivered orders, 2024-01 to 2025-12', 24,
        (SELECT COUNT(*) FROM by_month WHERE order_month BETWEEN '2024-01' AND '2025-12')
    UNION ALL SELECT 15, 'Products that were never ordered', 5,
        (SELECT COUNT(*) FROM products AS p
         WHERE NOT EXISTS (SELECT 1 FROM order_items AS i WHERE i.product_id = p.product_id))
    UNION ALL SELECT 16, 'Delivered orders without items', 0,
        (SELECT COUNT(*) FROM orders AS o
         WHERE o.order_status = 'Delivered'
           AND NOT EXISTS (SELECT 1 FROM order_items AS i WHERE i.order_id = o.order_id))
    UNION ALL SELECT 17, 'Delivered orders without a payment', 0,
        (SELECT COUNT(*) FROM orders AS o
         WHERE o.order_status = 'Delivered'
           AND NOT EXISTS (SELECT 1 FROM payments AS p WHERE p.order_id = o.order_id))
)
SELECT
    check_no,
    check_name,
    expected,
    found,
    IF(found = expected, 'PASS', 'FAIL') AS result
FROM checks
ORDER BY check_no;
