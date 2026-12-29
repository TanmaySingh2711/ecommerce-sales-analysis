-- E-commerce Sales Analysis (fictional company, synthetic data)
-- 08_sales_analysis.sql: answers business questions 1 to 10.
-- Read-only. It uses only the final tables and returns 16 results.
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

-- ---------------------------------------------------------------
-- Question 6: How do revenue and order count change month by month?
-- Approach: DATE_FORMAT turns each order date into text such as 2024-01.
--   This text sorts in date order.
-- One row = one month, based on the order date.
-- ---------------------------------------------------------------
SELECT
    DATE_FORMAT(o.order_date, '%Y-%m') AS order_month,
    COUNT(DISTINCT o.order_id) AS delivered_orders,
    ROUND(SUM(i.quantity * i.unit_price - i.discount_amount), 2) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
GROUP BY DATE_FORMAT(o.order_date, '%Y-%m')
ORDER BY order_month;

-- ---------------------------------------------------------------
-- Question 7: What is the average order value overall and by month?
-- Approach: divide revenue by delivered orders, first for all months together.
-- One row = the whole business.
-- simple_average_of_months is shown only for comparison. It is not the correct
--   overall AOV, because it gives a quiet month the same weight as a busy month.
--   The overall AOV gives every order the same weight.
-- ---------------------------------------------------------------
WITH monthly_totals AS (
    SELECT
        DATE_FORMAT(o.order_date, '%Y-%m') AS order_month,
        COUNT(DISTINCT o.order_id) AS delivered_orders,
        SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    WHERE o.order_status = 'Delivered'
    GROUP BY DATE_FORMAT(o.order_date, '%Y-%m')
)
SELECT
    ROUND(SUM(revenue) / NULLIF(SUM(delivered_orders), 0), 2) AS overall_aov,
    ROUND(AVG(revenue / delivered_orders), 2) AS simple_average_of_months
FROM monthly_totals;

-- Question 7, second result: AOV for each month.
-- One row = one month.
SELECT
    DATE_FORMAT(o.order_date, '%Y-%m') AS order_month,
    COUNT(DISTINCT o.order_id) AS delivered_orders,
    ROUND(SUM(i.quantity * i.unit_price - i.discount_amount)
        / NULLIF(COUNT(DISTINCT o.order_id), 0), 2) AS average_order_value
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
GROUP BY DATE_FORMAT(o.order_date, '%Y-%m')
ORDER BY order_month;

-- ---------------------------------------------------------------
-- Question 8: What percentage of all placed orders are cancelled or returned,
--   and which categories are most affected?
-- Approach: in MySQL a true comparison equals 1 and a false one equals 0,
--   so SUM(order_status = 'Cancelled') counts the cancelled orders.
-- One row = all placed orders, whatever their status.
-- ---------------------------------------------------------------
SELECT
    COUNT(*) AS placed_orders,
    SUM(order_status = 'Cancelled') AS cancelled_orders,
    SUM(order_status = 'Returned') AS returned_orders,
    ROUND(SUM(order_status = 'Cancelled') * 100 / NULLIF(COUNT(*), 0), 2) AS cancelled_percent,
    ROUND(SUM(order_status = 'Returned') * 100 / NULLIF(COUNT(*), 0), 2) AS returned_percent,
    ROUND(SUM(order_status IN ('Cancelled', 'Returned')) * 100 / NULLIF(COUNT(*), 0), 2) AS combined_percent
FROM orders;

-- Question 8, second result: the same rates by category.
-- Approach: DISTINCT gives one row per order and category, so an order with
--   three Fashion products counts once in Fashion.
-- One row = one category.
-- An order with several categories counts once in each, so do not add up the rows.
-- The status applies to the whole order. We cannot see which product caused
--   a cancellation or return.
WITH order_categories AS (
    SELECT DISTINCT
        o.order_id,
        o.order_status,
        p.category_id
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    INNER JOIN products AS p ON p.product_id = i.product_id
)
SELECT
    c.category_name,
    COUNT(*) AS placed_orders,
    SUM(oc.order_status = 'Cancelled') AS cancelled_orders,
    SUM(oc.order_status = 'Returned') AS returned_orders,
    SUM(oc.order_status IN ('Cancelled', 'Returned')) AS affected_orders,
    ROUND(SUM(oc.order_status = 'Cancelled') * 100 / NULLIF(COUNT(*), 0), 2) AS cancelled_percent,
    ROUND(SUM(oc.order_status = 'Returned') * 100 / NULLIF(COUNT(*), 0), 2) AS returned_percent,
    ROUND(SUM(oc.order_status IN ('Cancelled', 'Returned')) * 100 / NULLIF(COUNT(*), 0), 2) AS combined_percent
FROM order_categories AS oc
INNER JOIN categories AS c ON c.category_id = oc.category_id
GROUP BY c.category_id, c.category_name
ORDER BY SUM(oc.order_status IN ('Cancelled', 'Returned')) / COUNT(*) DESC, c.category_name;

-- ---------------------------------------------------------------
-- Question 9: Which products have never been sold?
-- Approach: NOT EXISTS keeps a product only if no order item refers to it.
-- One row = one product that is in no order at all.
-- Why not NOT IN: if the subquery returned even one NULL, NOT IN would return
--   no rows at all. NOT EXISTS does not have this problem.
-- ---------------------------------------------------------------
SELECT
    p.product_id,
    p.product_name,
    c.category_name,
    p.list_price
FROM products AS p
INNER JOIN categories AS c ON c.category_id = p.category_id
WHERE NOT EXISTS (
    SELECT 1
    FROM order_items AS i
    WHERE i.product_id = p.product_id
)
ORDER BY p.product_id;

-- Question 9, second result: products that were ordered but never delivered.
-- One row = one product. No rows means that there are none.
SELECT
    p.product_id,
    p.product_name,
    c.category_name,
    p.list_price
FROM products AS p
INNER JOIN categories AS c ON c.category_id = p.category_id
WHERE EXISTS (
        SELECT 1
        FROM order_items AS i
        WHERE i.product_id = p.product_id
    )
  AND NOT EXISTS (
        SELECT 1
        FROM order_items AS i
        INNER JOIN orders AS o ON o.order_id = i.order_id
        WHERE i.product_id = p.product_id
          AND o.order_status = 'Delivered'
    )
ORDER BY p.product_id;

-- ---------------------------------------------------------------
-- Question 10: Which customers have a total spend above the average spend
--   per purchasing customer?
-- Approach: the first CTE gives the spend of each purchasing customer. Its average
--   equals total revenue / purchasing customers, because it has one row per customer.
-- One row = the whole business.
-- ---------------------------------------------------------------
WITH customer_spend AS (
    SELECT
        o.customer_id,
        SUM(i.quantity * i.unit_price - i.discount_amount) AS total_spend
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    WHERE o.order_status = 'Delivered'
    GROUP BY o.customer_id
),
average_spend AS (
    SELECT AVG(total_spend) AS average_value
    FROM customer_spend
)
SELECT
    ROUND(MAX(a.average_value), 2) AS average_spend_per_customer,
    COUNT(*) AS purchasing_customers,
    SUM(s.total_spend > a.average_value) AS customers_above_average,
    ROUND(SUM(s.total_spend > a.average_value) * 100 / NULLIF(COUNT(*), 0), 2) AS percent_of_customers,
    ROUND(SUM(CASE WHEN s.total_spend > a.average_value THEN s.total_spend ELSE 0 END) * 100
        / NULLIF(SUM(s.total_spend), 0), 2) AS percent_of_revenue
FROM customer_spend AS s
CROSS JOIN average_spend AS a;

-- Question 10, second result: the top 20 customers by total spend.
-- Approach: WHERE filters rows before grouping. HAVING filters the groups afterwards,
--   so it can compare each customer's total with the average from the subquery.
-- One row = one customer.
SELECT
    c.customer_id,
    CONCAT(c.first_name, ' ', c.last_name) AS customer_name,
    c.city,
    COUNT(DISTINCT o.order_id) AS delivered_orders,
    ROUND(SUM(i.quantity * i.unit_price - i.discount_amount), 2) AS total_spend
FROM customers AS c
INNER JOIN orders AS o ON o.customer_id = c.customer_id
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
GROUP BY c.customer_id, c.first_name, c.last_name, c.city
HAVING SUM(i.quantity * i.unit_price - i.discount_amount) > (
    SELECT SUM(i2.quantity * i2.unit_price - i2.discount_amount) / COUNT(DISTINCT o2.customer_id)
    FROM orders AS o2
    INNER JOIN order_items AS i2 ON i2.order_id = o2.order_id
    WHERE o2.order_status = 'Delivered'
)
ORDER BY SUM(i.quantity * i.unit_price - i.discount_amount) DESC, c.customer_id
LIMIT 20;
