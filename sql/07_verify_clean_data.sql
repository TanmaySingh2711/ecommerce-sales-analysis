-- E-commerce Sales Analysis (fictional company)
-- 07_verify_clean_data.sql: proves that the cleaned data is correct and complete.
-- Read-only: it contains only SELECT statements (and USE to pick the database).
-- Run it after 06_load_final_tables.sql. It returns 9 result tables.
--
-- utf8mb4_0900_bin compares text exactly, including capital letters.

USE ecommerce_sales;

-- ---------------------------------------------------------------
-- Result 1: rows in the final tables
-- order_items: 21150 unique lines - 40 lines with a missing product = 21110
-- ---------------------------------------------------------------
WITH final_counts AS (
    SELECT 1 AS check_no, 'customers' AS final_table, 2000 AS expected_rows, (SELECT COUNT(*) FROM customers) AS found_rows
    UNION ALL SELECT 2, 'categories', 8, (SELECT COUNT(*) FROM categories)
    UNION ALL SELECT 3, 'products', 120, (SELECT COUNT(*) FROM products)
    UNION ALL SELECT 4, 'orders', 10000, (SELECT COUNT(*) FROM orders)
    UNION ALL SELECT 5, 'order_items', 21110, (SELECT COUNT(*) FROM order_items)
    UNION ALL SELECT 6, 'payments', 9800, (SELECT COUNT(*) FROM payments)
)
SELECT
    '1 FINAL ROWS' AS result_table,
    final_table,
    expected_rows,
    found_rows,
    IF(found_rows = expected_rows, 'PASS', 'FAIL') AS result
FROM final_counts
ORDER BY check_no;

-- ---------------------------------------------------------------
-- Result 2: reconciliation
-- staging rows - duplicates removed - rejected rows = final rows
-- ---------------------------------------------------------------
WITH staging_counts AS (
    SELECT 1 AS check_no, 'customers' AS table_name, (SELECT COUNT(*) FROM stg_customers) AS staging_rows, (SELECT COUNT(*) FROM customers) AS final_rows
    UNION ALL SELECT 2, 'categories', (SELECT COUNT(*) FROM stg_categories), (SELECT COUNT(*) FROM categories)
    UNION ALL SELECT 3, 'products', (SELECT COUNT(*) FROM stg_products), (SELECT COUNT(*) FROM products)
    UNION ALL SELECT 4, 'orders', (SELECT COUNT(*) FROM stg_orders), (SELECT COUNT(*) FROM orders)
    UNION ALL SELECT 5, 'order_items', (SELECT COUNT(*) FROM stg_order_items), (SELECT COUNT(*) FROM order_items)
    UNION ALL SELECT 6, 'payments', (SELECT COUNT(*) FROM stg_payments), (SELECT COUNT(*) FROM payments)
),
removed_rows AS (
    SELECT
        table_name,
        SUM(action = 'Removed') AS duplicates_removed,
        SUM(action = 'Rejected') AS rejected_rows
    FROM cleaning_log
    GROUP BY table_name
)
SELECT
    '2 RECONCILIATION' AS result_table,
    s.table_name,
    s.staging_rows,
    COALESCE(r.duplicates_removed, 0) AS duplicates_removed,
    COALESCE(r.rejected_rows, 0) AS rejected_rows,
    s.staging_rows - COALESCE(r.duplicates_removed, 0) - COALESCE(r.rejected_rows, 0) AS calculated_rows,
    s.final_rows,
    IF(s.staging_rows - COALESCE(r.duplicates_removed, 0) - COALESCE(r.rejected_rows, 0) = s.final_rows, 'PASS', 'FAIL') AS result
FROM staging_counts AS s
LEFT JOIN removed_rows AS r ON r.table_name = s.table_name
ORDER BY s.check_no;

-- ---------------------------------------------------------------
-- Result 3: every one of the 18 problems is in cleaning_log
-- 'Order before customer signup' counts customers, not orders. The numbers are
-- equal here because each affected customer has exactly one early order.
-- ---------------------------------------------------------------
WITH expected_log AS (
    SELECT 1 AS check_no, 'customers' AS table_name, 'Exact duplicate rows' AS problem, 'Removed' AS action, 30 AS expected
    UNION ALL SELECT 2, 'customers', 'Missing city', 'Fixed', 40
    UNION ALL SELECT 3, 'customers', 'Extra spaces in city', 'Fixed', 25
    UNION ALL SELECT 4, 'customers', 'Wrong letter case in city', 'Fixed', 25
    UNION ALL SELECT 5, 'customers', 'Alternative city name', 'Fixed', 40
    UNION ALL SELECT 6, 'orders', 'Exact duplicate rows', 'Removed', 60
    UNION ALL SELECT 7, 'orders', 'Extra spaces in order_status', 'Fixed', 80
    UNION ALL SELECT 8, 'orders', 'Wrong letter case in order_status', 'Fixed', 80
    UNION ALL SELECT 9, 'orders', 'DD-MM-YYYY date format', 'Fixed', 1000
    UNION ALL SELECT 10, 'customers', 'Order before customer signup', 'Fixed', 40
    UNION ALL SELECT 11, 'order_items', 'Exact duplicate rows', 'Removed', 120
    UNION ALL SELECT 12, 'order_items', 'Quantity of 0 or below', 'Fixed', 60
    UNION ALL SELECT 13, 'order_items', 'Discount above line value', 'Fixed', 60
    UNION ALL SELECT 14, 'order_items', 'Product does not exist', 'Rejected', 40
    UNION ALL SELECT 15, 'payments', 'Missing payment_method', 'Fixed', 90
    UNION ALL SELECT 16, 'payments', 'Extra spaces in payment_method', 'Fixed', 80
    UNION ALL SELECT 17, 'payments', 'Wrong letter case in payment_method', 'Fixed', 80
    UNION ALL SELECT 18, 'payments', 'Completed without payment_date', 'Fixed', 70
),
found_log AS (
    SELECT table_name, problem, action, COUNT(*) AS changes
    FROM cleaning_log
    GROUP BY table_name, problem, action
),
compared AS (
    SELECT e.check_no, e.table_name, e.problem, e.action, e.expected, COALESCE(f.changes, 0) AS found
    FROM expected_log AS e
    LEFT JOIN found_log AS f
        ON f.table_name = e.table_name AND f.problem = e.problem AND f.action = e.action
    UNION ALL
    -- The total would show any log entry that is not in the list above
    SELECT 19, 'All tables', 'Total log entries', 'All', 2020, (SELECT COUNT(*) FROM cleaning_log)
)
SELECT
    '3 CLEANING LOG' AS result_table,
    check_no,
    table_name,
    problem,
    action,
    expected,
    found,
    IF(found = expected, 'PASS', 'FAIL') AS result
FROM compared
ORDER BY check_no;

-- ---------------------------------------------------------------
-- Result 4: none of the 18 problems is left in the final tables
-- ---------------------------------------------------------------
WITH remaining AS (
    SELECT 1 AS check_no, 'customers' AS table_name, 'Exact duplicate rows' AS problem,
        (SELECT COUNT(*) - COUNT(DISTINCT customer_id) FROM customers) AS found
    UNION ALL SELECT 2, 'customers', 'Missing city',
        (SELECT COUNT(*) FROM customers WHERE city IS NULL OR TRIM(city) = '')
    UNION ALL SELECT 3, 'customers', 'Extra spaces in city',
        (SELECT COUNT(*) FROM customers WHERE CHAR_LENGTH(city) <> CHAR_LENGTH(TRIM(city)))
    UNION ALL SELECT 4, 'customers', 'City not in the standard list (exact spelling)',
        (SELECT COUNT(*) FROM customers
         WHERE city COLLATE utf8mb4_0900_bin NOT IN
               ('Mumbai', 'Delhi', 'Bengaluru', 'Hyderabad', 'Pune', 'Chennai', 'Kolkata',
                'Ahmedabad', 'Jaipur', 'Lucknow', 'Surat', 'Kochi', 'Unknown'))
    UNION ALL SELECT 5, 'customers', 'Alternative city name',
        (SELECT COUNT(*) FROM customers WHERE city IN ('Bangalore', 'Bombay', 'Madras', 'Calcutta'))
    UNION ALL SELECT 6, 'orders', 'Exact duplicate rows',
        (SELECT COUNT(*) - COUNT(DISTINCT order_id) FROM orders)
    UNION ALL SELECT 7, 'orders', 'Extra spaces in order_status',
        (SELECT COUNT(*) FROM orders WHERE CHAR_LENGTH(order_status) <> CHAR_LENGTH(TRIM(order_status)))
    UNION ALL SELECT 8, 'orders', 'Wrong letter case in order_status',
        (SELECT COUNT(*) FROM orders
         WHERE order_status COLLATE utf8mb4_0900_bin NOT IN ('Placed', 'Shipped', 'Delivered', 'Cancelled', 'Returned'))
    -- Writes each final date back as text in both formats. One of them must equal the raw text,
    -- so this also proves that no day and month were swapped.
    UNION ALL SELECT 9, 'orders', 'Order date differs from the raw text',
        (SELECT COUNT(*)
         FROM stg_orders AS s
         INNER JOIN orders AS o ON o.order_id = CAST(s.order_id AS UNSIGNED)
         WHERE s.order_date <> DATE_FORMAT(o.order_date, '%d-%m-%Y %H:%i:%s')
           AND s.order_date <> DATE_FORMAT(o.order_date, '%Y-%m-%d %H:%i:%s'))
    UNION ALL SELECT 10, 'orders', 'Order before customer signup',
        (SELECT COUNT(*) FROM orders AS o
         INNER JOIN customers AS c ON c.customer_id = o.customer_id
         WHERE DATE(o.order_date) < c.signup_date)
    UNION ALL SELECT 11, 'order_items', 'Exact duplicate rows',
        (SELECT COUNT(*) - COUNT(DISTINCT order_item_id) FROM order_items)
    UNION ALL SELECT 12, 'order_items', 'Quantity of 0 or below',
        (SELECT COUNT(*) FROM order_items WHERE quantity <= 0)
    UNION ALL SELECT 13, 'order_items', 'Discount above line value',
        (SELECT COUNT(*) FROM order_items WHERE discount_amount > quantity * unit_price)
    UNION ALL SELECT 14, 'order_items', 'Product does not exist',
        (SELECT COUNT(*) FROM order_items AS i
         WHERE NOT EXISTS (SELECT 1 FROM products AS p WHERE p.product_id = i.product_id))
    UNION ALL SELECT 15, 'payments', 'Missing payment_method',
        (SELECT COUNT(*) FROM payments WHERE payment_method IS NULL OR TRIM(payment_method) = '')
    UNION ALL SELECT 16, 'payments', 'Extra spaces in payment_method',
        (SELECT COUNT(*) FROM payments WHERE CHAR_LENGTH(payment_method) <> CHAR_LENGTH(TRIM(payment_method)))
    UNION ALL SELECT 17, 'payments', 'Wrong letter case in payment_method',
        (SELECT COUNT(*) FROM payments
         WHERE payment_method COLLATE utf8mb4_0900_bin NOT IN
               ('UPI', 'Credit Card', 'Debit Card', 'Net Banking', 'Cash on Delivery', 'Unknown'))
    UNION ALL SELECT 18, 'payments', 'Completed without payment_date',
        (SELECT COUNT(*) FROM payments WHERE payment_status = 'Completed' AND payment_date IS NULL)
)
SELECT
    '4 PROBLEMS LEFT' AS result_table,
    check_no,
    table_name,
    problem,
    found,
    IF(found = 0, 'PASS', 'FAIL') AS result
FROM remaining
ORDER BY check_no;

-- ---------------------------------------------------------------
-- Result 5: rules that a CHECK constraint cannot enforce
-- Rules 1 to 7 are listed in docs/02_database_design.md.
-- Rule 5 is split into three parts:
--   5a. orders that were not repaired and have no rejected line: independent proof
--   5b. orders with a repaired line: they match by design, because the repair used
--       the payment amount. This is NOT independent proof.
--   5c. orders with a rejected line: payment = remaining items + rejected line
-- ---------------------------------------------------------------
WITH
item_totals AS (
    SELECT order_id, SUM(quantity * unit_price - discount_amount) AS item_total
    FROM order_items
    GROUP BY order_id
),
rejected_totals AS (
    SELECT order_id, SUM(quantity * unit_price - discount_amount) AS rejected_total
    FROM rejected_order_items
    GROUP BY order_id
),
repaired_orders AS (
    SELECT DISTINCT i.order_id
    FROM cleaning_log AS l
    INNER JOIN order_items AS i ON i.order_item_id = l.record_id
    WHERE l.table_name = 'order_items'
      AND l.action = 'Fixed'
),
payment_check AS (
    SELECT
        p.order_id,
        p.payment_amount,
        COALESCE(t.item_total, 0) AS item_total,
        r.rejected_total,
        o.order_id IS NOT NULL AS was_repaired
    FROM payments AS p
    LEFT JOIN item_totals AS t ON t.order_id = p.order_id
    LEFT JOIN rejected_totals AS r ON r.order_id = p.order_id
    LEFT JOIN repaired_orders AS o ON o.order_id = p.order_id
),
rules AS (
    SELECT 1 AS sort_no, '1' AS rule_no, 'Orders dated before signup' AS rule_checked, 0 AS expected,
        (SELECT COUNT(*) FROM orders AS o
         INNER JOIN customers AS c ON c.customer_id = o.customer_id
         WHERE DATE(o.order_date) < c.signup_date) AS found
    UNION ALL SELECT 2, '2', 'Payments dated before the order', 0,
        (SELECT COUNT(*) FROM payments AS p
         INNER JOIN orders AS o ON o.order_id = p.order_id
         WHERE p.payment_date < o.order_date)
    UNION ALL SELECT 3, '3', 'Orders without any item', 0,
        (SELECT COUNT(*) FROM orders AS o
         WHERE NOT EXISTS (SELECT 1 FROM order_items AS i WHERE i.order_id = o.order_id))
    UNION ALL SELECT 4, '4', 'Delivered orders without a payment', 0,
        (SELECT COUNT(*) FROM orders AS o
         WHERE o.order_status = 'Delivered'
           AND NOT EXISTS (SELECT 1 FROM payments AS p WHERE p.order_id = o.order_id))
    UNION ALL SELECT 5, '5a', 'Payment differs from items: orders not repaired', 0,
        (SELECT COUNT(*) FROM payment_check
         WHERE was_repaired = 0 AND rejected_total IS NULL AND payment_amount <> item_total)
    UNION ALL SELECT 6, '5b', 'Payment differs from items: repaired orders (match by design)', 0,
        (SELECT COUNT(*) FROM payment_check
         WHERE was_repaired = 1 AND rejected_total IS NULL AND payment_amount <> item_total)
    UNION ALL SELECT 7, '5c', 'Payment differs from items + rejected line', 0,
        (SELECT COUNT(*) FROM payment_check
         WHERE rejected_total IS NOT NULL AND payment_amount <> item_total + rejected_total)
    UNION ALL SELECT 8, '6', 'Order and payment statuses that do not fit together', 0,
        (SELECT COUNT(*) FROM payments AS p
         INNER JOIN orders AS o ON o.order_id = p.order_id
         WHERE (o.order_status = 'Delivered' AND p.payment_status <> 'Completed')
            OR (o.order_status = 'Returned' AND p.payment_status <> 'Refunded')
            OR (o.order_status = 'Cancelled' AND p.payment_status NOT IN ('Refunded', 'Failed'))
            OR (o.order_status IN ('Placed', 'Shipped') AND p.payment_status NOT IN ('Completed', 'Pending')))
    UNION ALL SELECT 9, '7', 'Dates in the future', 0,
        (SELECT COUNT(*) FROM customers WHERE signup_date > CURRENT_DATE)
        + (SELECT COUNT(*) FROM orders WHERE order_date > NOW())
        + (SELECT COUNT(*) FROM payments WHERE payment_date > NOW())
    UNION ALL SELECT 10, '-', 'Products that are in no order', 5,
        (SELECT COUNT(*) FROM products AS p
         WHERE NOT EXISTS (SELECT 1 FROM order_items AS i WHERE i.product_id = p.product_id))
    UNION ALL SELECT 11, '-', 'Products never sold (in no delivered order)', 5,
        (SELECT COUNT(*) FROM products AS p
         WHERE NOT EXISTS (SELECT 1 FROM order_items AS i
                           INNER JOIN orders AS o ON o.order_id = i.order_id
                           WHERE i.product_id = p.product_id AND o.order_status = 'Delivered'))
    UNION ALL SELECT 12, '-', 'Repaired orders checked in 5b', 120,
        (SELECT COUNT(*) FROM payment_check WHERE was_repaired = 1)
    UNION ALL SELECT 13, '-', 'Orders with a rejected line checked in 5c', 40,
        (SELECT COUNT(*) FROM payment_check WHERE rejected_total IS NOT NULL)
)
SELECT
    '5 BUSINESS RULES' AS result_table,
    rule_no,
    rule_checked,
    expected,
    found,
    IF(found = expected, 'PASS', 'FAIL') AS result
FROM rules
ORDER BY sort_no;

-- ---------------------------------------------------------------
-- Result 6: value of the rejected lines, by order status
-- All item value = final lines + rejected lines, for every order status.
-- Only the Delivered row affects revenue.
-- ---------------------------------------------------------------
WITH rejected_by_status AS (
    SELECT
        o.order_status,
        r.reason,
        COUNT(*) AS rejected_rows,
        SUM(r.quantity * r.unit_price - r.discount_amount) AS rejected_value
    FROM rejected_order_items AS r
    INNER JOIN orders AS o ON o.order_id = r.order_id
    GROUP BY o.order_status, r.reason
),
all_value AS (
    SELECT
        (SELECT SUM(quantity * unit_price - discount_amount) FROM order_items)
        + (SELECT COALESCE(SUM(quantity * unit_price - discount_amount), 0) FROM rejected_order_items) AS total_value
),
report AS (
    SELECT 1 AS sort_no, order_status, reason, rejected_rows, rejected_value
    FROM rejected_by_status
    UNION ALL
    SELECT 2, 'ALL STATUSES', 'All reasons', SUM(rejected_rows), SUM(rejected_value)
    FROM rejected_by_status
)
SELECT
    '6 REJECTED VALUE' AS result_table,
    r.order_status,
    r.reason,
    r.rejected_rows,
    r.rejected_value AS rejected_value_inr,
    a.total_value AS all_item_value_inr,
    ROUND(r.rejected_value / a.total_value * 100, 2) AS percent_of_all_value
FROM report AS r
CROSS JOIN all_value AS a
ORDER BY r.sort_no, r.order_status;

-- ---------------------------------------------------------------
-- Result 7: effect of the rejected lines on average order value (AOV)
-- This measures the effect of cleaning. It is not a business finding.
-- ---------------------------------------------------------------
WITH delivered AS (
    SELECT
        (SELECT COUNT(*) FROM orders WHERE order_status = 'Delivered') AS delivered_orders,
        (SELECT COUNT(*) FROM orders AS o
         WHERE o.order_status = 'Delivered'
           AND NOT EXISTS (SELECT 1 FROM order_items AS i WHERE i.order_id = o.order_id)) AS delivered_orders_without_items,
        (SELECT SUM(i.quantity * i.unit_price - i.discount_amount)
         FROM order_items AS i
         INNER JOIN orders AS o ON o.order_id = i.order_id
         WHERE o.order_status = 'Delivered') AS final_value,
        (SELECT COALESCE(SUM(r.quantity * r.unit_price - r.discount_amount), 0)
         FROM rejected_order_items AS r
         INNER JOIN orders AS o ON o.order_id = r.order_id
         WHERE o.order_status = 'Delivered') AS rejected_value
)
SELECT
    '7 AOV EFFECT' AS result_table,
    delivered_orders,
    delivered_orders_without_items,
    ROUND(final_value / delivered_orders, 2) AS aov_with_final_data,
    ROUND((final_value + rejected_value) / delivered_orders, 2) AS aov_if_nothing_rejected,
    ROUND(rejected_value / delivered_orders, 2) AS aov_difference
FROM delivered;

-- ---------------------------------------------------------------
-- Result 8: the staging tables have not changed since the data was loaded
-- Expected values come from 03_verify_load.sql.
-- ---------------------------------------------------------------
WITH staging_checks AS (
    SELECT 1 AS check_no, 'stg_customers rows' AS item_checked, 2030.00 AS expected, (SELECT COUNT(*) FROM stg_customers) AS found
    UNION ALL SELECT 2, 'stg_categories rows', 8, (SELECT COUNT(*) FROM stg_categories)
    UNION ALL SELECT 3, 'stg_products rows', 120, (SELECT COUNT(*) FROM stg_products)
    UNION ALL SELECT 4, 'stg_orders rows', 10060, (SELECT COUNT(*) FROM stg_orders)
    UNION ALL SELECT 5, 'stg_order_items rows', 21270, (SELECT COUNT(*) FROM stg_order_items)
    UNION ALL SELECT 6, 'stg_payments rows', 9800, (SELECT COUNT(*) FROM stg_payments)
    UNION ALL SELECT 7, 'stg_products list_price total', 264030.00,
        (SELECT SUM(CAST(list_price AS DECIMAL(12,2))) FROM stg_products)
    UNION ALL SELECT 8, 'stg_order_items unit_price total', 48356448.00,
        (SELECT SUM(CAST(unit_price AS DECIMAL(12,2))) FROM stg_order_items)
    UNION ALL SELECT 9, 'stg_order_items discount_amount total', 2887422.60,
        (SELECT SUM(CAST(discount_amount AS DECIMAL(12,2))) FROM stg_order_items)
    UNION ALL SELECT 10, 'stg_payments payment_amount total', 54265922.05,
        (SELECT SUM(CAST(payment_amount AS DECIMAL(12,2))) FROM stg_payments)
    UNION ALL SELECT 11, 'stg_customers rows still without a city', 40,
        (SELECT COUNT(*) FROM stg_customers WHERE city = '')
    UNION ALL SELECT 12, 'stg_orders rows still in DD-MM-YYYY format', 1000,
        (SELECT COUNT(*) FROM stg_orders WHERE order_date LIKE '__-__-____ %')
)
SELECT
    '8 STAGING UNCHANGED' AS result_table,
    item_checked,
    expected,
    found,
    IF(found = expected, 'PASS', 'FAIL') AS result
FROM staging_checks
ORDER BY check_no;

-- ---------------------------------------------------------------
-- Result 9: one real example of each change, from cleaning_log
-- The square brackets make extra spaces visible.
-- ---------------------------------------------------------------
SELECT
    '9 EXAMPLES' AS result_table,
    l.table_name,
    l.problem,
    l.record_id,
    l.load_row_id,
    l.column_name,
    CONCAT('[', COALESCE(l.old_value, 'NULL'), ']') AS old_value,
    CONCAT('[', COALESCE(l.new_value, 'NULL'), ']') AS new_value,
    l.action
FROM cleaning_log AS l
INNER JOIN (
    SELECT MIN(log_id) AS first_log_id
    FROM cleaning_log
    GROUP BY table_name, problem, action
) AS f ON f.first_log_id = l.log_id
ORDER BY l.log_id;
