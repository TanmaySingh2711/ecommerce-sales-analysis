-- E-commerce Sales Analysis (fictional company, synthetic data)
-- 10_basic_analysis.sql: answers business questions 1 to 5.
-- Read-only. It uses only the final tables and returns 7 results.
--
-- Definitions used in every query:
--   Line revenue = quantity * unit_price - discount_amount
--   Revenue      = sum of line revenue for Delivered orders only
--   AOV          = revenue / delivered orders
-- Values are rounded only in the final SELECT.

USE ecommerce_sales;

-- ---------------------------------------------------------------
-- Question 1: What are the total revenue, total orders and total purchasing customers?
-- Approach: join delivered orders to their items and add up the line revenue.
--   An order appears once per item after the join, so orders and customers
--   are counted with DISTINCT.
-- One row = the whole business.
-- ---------------------------------------------------------------
SELECT
    ROUND(SUM(i.quantity * i.unit_price - i.discount_amount), 2) AS total_revenue,
    COUNT(DISTINCT o.order_id) AS delivered_orders,
    COUNT(DISTINCT o.customer_id) AS purchasing_customers,
    ROUND(SUM(i.quantity * i.unit_price - i.discount_amount)
        / NULLIF(COUNT(DISTINCT o.order_id), 0), 2) AS average_order_value
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered';

-- Question 1, second result: how many orders have each status?
-- Approach: count all placed orders, without joining items.
-- One row = one order status.
SELECT
    order_status,
    COUNT(*) AS order_count,
    ROUND(COUNT(*) * 100 / NULLIF((SELECT COUNT(*) FROM orders), 0), 2) AS percent_of_placed_orders
FROM orders
GROUP BY order_status
ORDER BY order_count DESC, order_status;

-- ---------------------------------------------------------------
-- Question 2: Which product categories generate the most revenue?
-- Approach: the CTE keeps one row per delivered line. Each line is then linked
--   to its product and category.
-- One row = one category.
-- Do not add up delivered_orders. An order with products from two categories
--   is counted once in each. Revenue can be added up, because each line
--   belongs to only one category.
-- ---------------------------------------------------------------
WITH delivered_lines AS (
    SELECT
        i.order_id,
        i.product_id,
        i.quantity,
        i.quantity * i.unit_price - i.discount_amount AS line_revenue
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    WHERE o.order_status = 'Delivered'
)
SELECT
    c.category_name,
    COUNT(DISTINCT d.order_id) AS delivered_orders,
    SUM(d.quantity) AS units_sold,
    ROUND(SUM(d.line_revenue), 2) AS revenue,
    ROUND(SUM(d.line_revenue) * 100
        / NULLIF((SELECT SUM(line_revenue) FROM delivered_lines), 0), 2) AS percent_of_revenue
FROM delivered_lines AS d
INNER JOIN products AS p ON p.product_id = d.product_id
INNER JOIN categories AS c ON c.category_id = p.category_id
GROUP BY c.category_id, c.category_name
ORDER BY SUM(d.line_revenue) DESC, c.category_name;

-- ---------------------------------------------------------------
-- Question 3: Which 10 products generate the most revenue?
-- Approach: the same as question 2, but grouped by product.
--   Products are grouped by ID, because two products could share a name.
-- One row = one product.
-- ---------------------------------------------------------------
WITH delivered_lines AS (
    SELECT
        i.product_id,
        i.quantity,
        i.quantity * i.unit_price - i.discount_amount AS line_revenue
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    WHERE o.order_status = 'Delivered'
)
SELECT
    p.product_id,
    p.product_name,
    c.category_name,
    SUM(d.quantity) AS units_sold,
    ROUND(SUM(d.line_revenue), 2) AS revenue,
    ROUND(SUM(d.line_revenue) * 100
        / NULLIF((SELECT SUM(line_revenue) FROM delivered_lines), 0), 2) AS percent_of_revenue
FROM delivered_lines AS d
INNER JOIN products AS p ON p.product_id = d.product_id
INNER JOIN categories AS c ON c.category_id = p.category_id
GROUP BY p.product_id, p.product_name, c.category_name
ORDER BY SUM(d.line_revenue) DESC, p.product_id
LIMIT 10;

-- ---------------------------------------------------------------
-- Question 4: Which cities generate the most revenue?
-- Approach: link each delivered line to the city in the customer's record.
--   City and state are grouped together, because two states can have
--   cities with the same name.
-- One row = one city. 'Unknown' means that the city was missing in the raw data.
--   It is not a city. Its customers live in several states, so the state is
--   replaced with one label to keep them in one row.
-- ---------------------------------------------------------------
WITH delivered_lines AS (
    SELECT
        o.order_id,
        o.customer_id,
        i.quantity * i.unit_price - i.discount_amount AS line_revenue
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    WHERE o.order_status = 'Delivered'
),
customer_locations AS (
    SELECT
        customer_id,
        city,
        CASE WHEN city = 'Unknown' THEN 'Several states' ELSE state END AS state_label
    FROM customers
)
SELECT
    cl.city,
    cl.state_label AS state,
    COUNT(DISTINCT d.customer_id) AS purchasing_customers,
    COUNT(DISTINCT d.order_id) AS delivered_orders,
    ROUND(SUM(d.line_revenue), 2) AS revenue,
    ROUND(SUM(d.line_revenue) * 100
        / NULLIF((SELECT SUM(line_revenue) FROM delivered_lines), 0), 2) AS percent_of_revenue,
    ROUND(SUM(d.line_revenue) / NULLIF(COUNT(DISTINCT d.customer_id), 0), 2) AS revenue_per_customer
FROM delivered_lines AS d
INNER JOIN customer_locations AS cl ON cl.customer_id = d.customer_id
GROUP BY cl.city, cl.state_label
ORDER BY SUM(d.line_revenue) DESC, cl.city;

-- ---------------------------------------------------------------
-- Question 5: How are orders and revenue split across payment methods?
-- Approach: first total the items to one row per order, then join the payment.
--   Both sides then have one row per order, so nothing is counted twice.
--   Revenue comes from order_items, never from payment_amount.
--   LEFT JOIN keeps delivered orders that have no payment record.
-- One row = one payment method. 'Unknown' means the method was missing in the raw data.
-- ---------------------------------------------------------------
WITH delivered_order_totals AS (
    SELECT
        o.order_id,
        SUM(i.quantity * i.unit_price - i.discount_amount) AS order_revenue
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    WHERE o.order_status = 'Delivered'
    GROUP BY o.order_id
)
SELECT
    COALESCE(p.payment_method, 'No payment record') AS payment_method,
    COUNT(*) AS delivered_orders,
    ROUND(COUNT(*) * 100
        / NULLIF((SELECT COUNT(*) FROM delivered_order_totals), 0), 2) AS percent_of_orders,
    ROUND(SUM(t.order_revenue), 2) AS revenue,
    ROUND(SUM(t.order_revenue) * 100
        / NULLIF((SELECT SUM(order_revenue) FROM delivered_order_totals), 0), 2) AS percent_of_revenue,
    ROUND(SUM(t.order_revenue) / NULLIF(COUNT(*), 0), 2) AS average_order_value
FROM delivered_order_totals AS t
LEFT JOIN payments AS p ON p.order_id = t.order_id
GROUP BY COALESCE(p.payment_method, 'No payment record')
ORDER BY SUM(t.order_revenue) DESC, payment_method;

-- Question 5, second result: do any delivered orders have no payment record?
-- One row = one count. 0 means that no order is missing from the table above.
SELECT
    COUNT(*) AS delivered_orders_without_payment
FROM orders AS o
WHERE o.order_status = 'Delivered'
  AND NOT EXISTS (
        SELECT 1
        FROM payments AS p
        WHERE p.order_id = o.order_id
  );
