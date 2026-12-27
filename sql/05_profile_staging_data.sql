-- E-commerce Sales Analysis (fictional company)
-- 05_profile_staging_data.sql: looks for problems in the raw data before cleaning.
-- Read-only: it contains only SELECT statements (and USE to pick the database).
-- It returns 6 result tables.
--
-- utf8mb4_0900_bin compares text exactly, so 'delivered' and 'Delivered' are different.

USE ecommerce_sales;

-- ---------------------------------------------------------------
-- Result 1: rows, distinct values, NULL and empty values for every column
-- ---------------------------------------------------------------
WITH all_values AS (
    SELECT 1 AS column_no, 'stg_customers.customer_id' AS column_checked, customer_id COLLATE utf8mb4_0900_bin AS cell FROM stg_customers
    UNION ALL SELECT 2, 'stg_customers.first_name', first_name FROM stg_customers
    UNION ALL SELECT 3, 'stg_customers.last_name', last_name FROM stg_customers
    UNION ALL SELECT 4, 'stg_customers.email', email FROM stg_customers
    UNION ALL SELECT 5, 'stg_customers.city', city FROM stg_customers
    UNION ALL SELECT 6, 'stg_customers.state', state FROM stg_customers
    UNION ALL SELECT 7, 'stg_customers.signup_date', signup_date FROM stg_customers
    UNION ALL SELECT 8, 'stg_categories.category_id', category_id FROM stg_categories
    UNION ALL SELECT 9, 'stg_categories.category_name', category_name FROM stg_categories
    UNION ALL SELECT 10, 'stg_products.product_id', product_id FROM stg_products
    UNION ALL SELECT 11, 'stg_products.category_id', category_id FROM stg_products
    UNION ALL SELECT 12, 'stg_products.product_name', product_name FROM stg_products
    UNION ALL SELECT 13, 'stg_products.list_price', list_price FROM stg_products
    UNION ALL SELECT 14, 'stg_orders.order_id', order_id FROM stg_orders
    UNION ALL SELECT 15, 'stg_orders.customer_id', customer_id FROM stg_orders
    UNION ALL SELECT 16, 'stg_orders.order_date', order_date FROM stg_orders
    UNION ALL SELECT 17, 'stg_orders.order_status', order_status FROM stg_orders
    UNION ALL SELECT 18, 'stg_order_items.order_item_id', order_item_id FROM stg_order_items
    UNION ALL SELECT 19, 'stg_order_items.order_id', order_id FROM stg_order_items
    UNION ALL SELECT 20, 'stg_order_items.product_id', product_id FROM stg_order_items
    UNION ALL SELECT 21, 'stg_order_items.quantity', quantity FROM stg_order_items
    UNION ALL SELECT 22, 'stg_order_items.unit_price', unit_price FROM stg_order_items
    UNION ALL SELECT 23, 'stg_order_items.discount_amount', discount_amount FROM stg_order_items
    UNION ALL SELECT 24, 'stg_payments.payment_id', payment_id FROM stg_payments
    UNION ALL SELECT 25, 'stg_payments.order_id', order_id FROM stg_payments
    UNION ALL SELECT 26, 'stg_payments.payment_method', payment_method FROM stg_payments
    UNION ALL SELECT 27, 'stg_payments.payment_status', payment_status FROM stg_payments
    UNION ALL SELECT 28, 'stg_payments.payment_date', payment_date FROM stg_payments
    UNION ALL SELECT 29, 'stg_payments.payment_amount', payment_amount FROM stg_payments
)
SELECT
    '1 COLUMN PROFILE' AS result_table,
    column_no,
    column_checked,
    COUNT(*) AS row_total,
    COUNT(DISTINCT cell) AS distinct_values,
    SUM(cell IS NULL) AS null_values,
    SUM(COALESCE(cell = '', 0)) AS empty_values
FROM all_values
GROUP BY column_no, column_checked
ORDER BY column_no;

-- ---------------------------------------------------------------
-- Result 2: exact duplicates, and the same ID with different values
-- An exact duplicate can simply be removed. The same ID with different
-- values would be more serious, because we would have to choose one.
-- ---------------------------------------------------------------
WITH row_versions AS (
    SELECT 'stg_customers' AS table_name, customer_id AS record_id, COUNT(*) AS copies
    FROM stg_customers
    GROUP BY customer_id, first_name COLLATE utf8mb4_0900_bin, last_name COLLATE utf8mb4_0900_bin,
             email COLLATE utf8mb4_0900_bin, city COLLATE utf8mb4_0900_bin,
             state COLLATE utf8mb4_0900_bin, signup_date
    UNION ALL
    SELECT 'stg_categories', category_id, COUNT(*)
    FROM stg_categories
    GROUP BY category_id, category_name COLLATE utf8mb4_0900_bin
    UNION ALL
    SELECT 'stg_products', product_id, COUNT(*)
    FROM stg_products
    GROUP BY product_id, category_id, product_name COLLATE utf8mb4_0900_bin, list_price
    UNION ALL
    SELECT 'stg_orders', order_id, COUNT(*)
    FROM stg_orders
    GROUP BY order_id, customer_id, order_date, order_status COLLATE utf8mb4_0900_bin
    UNION ALL
    SELECT 'stg_order_items', order_item_id, COUNT(*)
    FROM stg_order_items
    GROUP BY order_item_id, order_id, product_id, quantity, unit_price, discount_amount
    UNION ALL
    SELECT 'stg_payments', payment_id, COUNT(*)
    FROM stg_payments
    GROUP BY payment_id, order_id, payment_method COLLATE utf8mb4_0900_bin,
             payment_status COLLATE utf8mb4_0900_bin, payment_date, payment_amount
)
SELECT
    '2 DUPLICATES' AS result_table,
    table_name,
    SUM(copies) AS row_total,
    COUNT(DISTINCT record_id) AS distinct_ids,
    SUM(copies - 1) AS exact_duplicate_copies,
    COUNT(*) - COUNT(DISTINCT record_id) AS same_id_different_values
FROM row_versions
GROUP BY table_name
ORDER BY table_name;

-- ---------------------------------------------------------------
-- Result 3: every distinct value in the text columns
-- The square brackets make extra spaces visible, for example [ Delivered].
-- ---------------------------------------------------------------
WITH text_values AS (
    SELECT 'stg_customers.city' AS column_checked, city COLLATE utf8mb4_0900_bin AS cell FROM stg_customers
    UNION ALL SELECT 'stg_customers.state', state FROM stg_customers
    UNION ALL SELECT 'stg_orders.order_status', order_status FROM stg_orders
    UNION ALL SELECT 'stg_payments.payment_method', payment_method FROM stg_payments
    UNION ALL SELECT 'stg_payments.payment_status', payment_status FROM stg_payments
)
SELECT
    '3 TEXT VALUES' AS result_table,
    column_checked,
    CONCAT('[', COALESCE(cell, 'NULL'), ']') AS exact_value,
    COUNT(*) AS row_total
FROM text_values
GROUP BY column_checked, cell
ORDER BY column_checked, row_total DESC, exact_value;

-- ---------------------------------------------------------------
-- Result 4: date values grouped by format
-- invalid_dates counts text that has the right shape but is not a real date.
-- If some DD-MM-YYYY values were really MM-DD-YYYY, days above 12 would be
-- read as a month and would appear in invalid_dates.
-- ---------------------------------------------------------------
WITH date_values AS (
    SELECT 'stg_customers.signup_date' AS column_checked, signup_date AS cell FROM stg_customers
    UNION ALL SELECT 'stg_orders.order_date', order_date FROM stg_orders
    UNION ALL SELECT 'stg_payments.payment_date', payment_date FROM stg_payments
),
date_formats AS (
    SELECT
        column_checked,
        cell,
        CASE
            WHEN cell IS NULL OR cell = '' THEN 'Empty'
            WHEN cell REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN 'YYYY-MM-DD'
            WHEN cell REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$' THEN 'YYYY-MM-DD HH:MM:SS'
            WHEN cell REGEXP '^[0-9]{2}-[0-9]{2}-[0-9]{4} [0-9]{2}:[0-9]{2}:[0-9]{2}$' THEN 'DD-MM-YYYY HH:MM:SS'
            ELSE 'OTHER'
        END AS format_found
    FROM date_values
),
parsed_dates AS (
    SELECT
        column_checked,
        format_found,
        CASE format_found
            WHEN 'YYYY-MM-DD' THEN CAST(STR_TO_DATE(cell, '%Y-%m-%d') AS DATETIME)
            WHEN 'YYYY-MM-DD HH:MM:SS' THEN STR_TO_DATE(cell, '%Y-%m-%d %H:%i:%s')
            WHEN 'DD-MM-YYYY HH:MM:SS' THEN STR_TO_DATE(cell, '%d-%m-%Y %H:%i:%s')
        END AS real_date
    FROM date_formats
)
SELECT
    '4 DATE FORMATS' AS result_table,
    column_checked,
    format_found,
    COUNT(*) AS row_total,
    SUM(format_found <> 'Empty' AND real_date IS NULL) AS invalid_dates,
    MIN(real_date) AS earliest,
    MAX(real_date) AS latest
FROM parsed_dates
GROUP BY column_checked, format_found
ORDER BY column_checked, format_found;

-- ---------------------------------------------------------------
-- Result 5: number columns
-- ---------------------------------------------------------------
WITH number_values AS (
    SELECT 1 AS column_no, 'stg_products.list_price' AS column_checked, list_price AS cell FROM stg_products
    UNION ALL SELECT 2, 'stg_order_items.quantity', quantity FROM stg_order_items
    UNION ALL SELECT 3, 'stg_order_items.unit_price', unit_price FROM stg_order_items
    UNION ALL SELECT 4, 'stg_order_items.discount_amount', discount_amount FROM stg_order_items
    UNION ALL SELECT 5, 'stg_payments.payment_amount', payment_amount FROM stg_payments
),
checked_numbers AS (
    SELECT
        column_no,
        column_checked,
        CASE WHEN cell REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN CAST(cell AS DECIMAL(12,2)) END AS number_value
    FROM number_values
)
SELECT
    '5 NUMBERS' AS result_table,
    column_checked,
    COUNT(*) AS row_total,
    SUM(number_value IS NULL) AS not_a_number,
    MIN(number_value) AS lowest,
    MAX(number_value) AS highest,
    SUM(COALESCE(number_value = 0, 0)) AS zero_values,
    SUM(COALESCE(number_value < 0, 0)) AS negative_values
FROM checked_numbers
GROUP BY column_no, column_checked
ORDER BY column_no;

-- ---------------------------------------------------------------
-- Result 6: findings compared with what we expect
-- Checks 1 to 18 are the known problems. Checks 19 to 33 look for anything else.
-- OK = as expected. UNEXPECTED = stop and review before cleaning.
-- Rows with several copies are counted once in checks that use DISTINCT.
-- ---------------------------------------------------------------
WITH
clean_orders AS (
    SELECT DISTINCT
        order_id,
        customer_id,
        order_status,
        CASE
            WHEN order_date LIKE '__-__-____ %' THEN STR_TO_DATE(order_date, '%d-%m-%Y %H:%i:%s')
            ELSE STR_TO_DATE(order_date, '%Y-%m-%d %H:%i:%s')
        END AS real_order_date
    FROM stg_orders
),
clean_customers AS (
    SELECT DISTINCT customer_id, email, TRIM(city) AS city, state, signup_date
    FROM stg_customers
),
clean_items AS (
    SELECT DISTINCT
        order_item_id,
        order_id,
        product_id,
        CAST(quantity AS SIGNED) AS quantity,
        CAST(unit_price AS DECIMAL(12,2)) AS unit_price,
        CAST(discount_amount AS DECIMAL(12,2)) AS discount_amount
    FROM stg_order_items
),
item_totals AS (
    SELECT order_id, SUM(quantity * unit_price - discount_amount) AS item_total
    FROM clean_items
    GROUP BY order_id
),
findings AS (
    -- Known problems
    SELECT 1 AS check_no, 'customers: exact duplicate copies' AS finding, 30 AS expected,
        (SELECT COUNT(*) FROM stg_customers) - (SELECT COUNT(DISTINCT customer_id) FROM stg_customers) AS found
    UNION ALL SELECT 2, 'customers: missing city', 40,
        (SELECT COUNT(*) FROM stg_customers WHERE city IS NULL OR TRIM(city) = '')
    UNION ALL SELECT 3, 'customers: extra spaces in city', 25,
        (SELECT COUNT(*) FROM stg_customers WHERE CHAR_LENGTH(city) <> CHAR_LENGTH(TRIM(city)))
    UNION ALL SELECT 4, 'customers: city not written like Mumbai', 25,
        (SELECT COUNT(*) FROM stg_customers
         WHERE TRIM(city) <> ''
           AND TRIM(city) COLLATE utf8mb4_0900_bin
               <> CONCAT(UPPER(LEFT(TRIM(city), 1)), LOWER(SUBSTRING(TRIM(city), 2))) COLLATE utf8mb4_0900_bin)
    UNION ALL SELECT 5, 'customers: old city name', 40,
        (SELECT COUNT(*) FROM stg_customers WHERE TRIM(city) IN ('Bangalore', 'Bombay', 'Madras', 'Calcutta'))
    UNION ALL SELECT 6, 'orders: exact duplicate copies', 60,
        (SELECT COUNT(*) FROM stg_orders) - (SELECT COUNT(DISTINCT order_id) FROM stg_orders)
    UNION ALL SELECT 7, 'orders: extra spaces in order_status', 80,
        (SELECT COUNT(*) FROM stg_orders WHERE CHAR_LENGTH(order_status) <> CHAR_LENGTH(TRIM(order_status)))
    UNION ALL SELECT 8, 'orders: wrong letter case in order_status', 80,
        (SELECT COUNT(*) FROM stg_orders
         WHERE TRIM(order_status) COLLATE utf8mb4_0900_bin
               <> CONCAT(UPPER(LEFT(TRIM(order_status), 1)), LOWER(SUBSTRING(TRIM(order_status), 2))) COLLATE utf8mb4_0900_bin)
    UNION ALL SELECT 9, 'orders: DD-MM-YYYY date format', 1000,
        (SELECT COUNT(*) FROM stg_orders WHERE order_date LIKE '__-__-____ %')
    UNION ALL SELECT 10, 'orders: dated before signup', 40,
        (SELECT COUNT(*)
         FROM clean_orders AS o
         INNER JOIN clean_customers AS c ON c.customer_id = o.customer_id
         WHERE DATE(o.real_order_date) < STR_TO_DATE(c.signup_date, '%Y-%m-%d'))
    UNION ALL SELECT 11, 'order_items: exact duplicate copies', 120,
        (SELECT COUNT(*) FROM stg_order_items) - (SELECT COUNT(DISTINCT order_item_id) FROM stg_order_items)
    UNION ALL SELECT 12, 'order_items: quantity of 0 or below', 60,
        (SELECT COUNT(*) FROM clean_items WHERE quantity <= 0)
    UNION ALL SELECT 13, 'order_items: discount above line value', 60,
        (SELECT COUNT(*) FROM clean_items WHERE quantity > 0 AND discount_amount > quantity * unit_price)
    UNION ALL SELECT 14, 'order_items: product does not exist', 40,
        (SELECT COUNT(*) FROM clean_items AS i
         WHERE NOT EXISTS (SELECT 1 FROM stg_products AS p WHERE p.product_id = i.product_id))
    UNION ALL SELECT 15, 'payments: missing payment_method', 90,
        (SELECT COUNT(*) FROM stg_payments WHERE payment_method IS NULL OR TRIM(payment_method) = '')
    UNION ALL SELECT 16, 'payments: extra spaces in payment_method', 80,
        (SELECT COUNT(*) FROM stg_payments WHERE CHAR_LENGTH(payment_method) <> CHAR_LENGTH(TRIM(payment_method)))
    UNION ALL SELECT 17, 'payments: wrong letter case in payment_method', 80,
        (SELECT COUNT(*) FROM stg_payments
         WHERE TRIM(payment_method) <> ''
           AND TRIM(payment_method) COLLATE utf8mb4_0900_bin NOT IN
               ('UPI', 'Credit Card', 'Debit Card', 'Net Banking', 'Cash on Delivery'))
    UNION ALL SELECT 18, 'payments: Completed without payment_date', 70,
        (SELECT COUNT(*) FROM stg_payments
         WHERE payment_status = 'Completed' AND (payment_date IS NULL OR payment_date = ''))

    -- Anything unexpected
    UNION ALL SELECT 19, 'Different customers with the same email (ignoring case)', 0,
        (SELECT COUNT(*)
         FROM (SELECT email FROM clean_customers GROUP BY email HAVING COUNT(DISTINCT customer_id) > 1) AS d)
    UNION ALL SELECT 20, 'Same product twice in one order, on different item IDs', 0,
        (SELECT COUNT(*)
         FROM (SELECT order_id, product_id FROM clean_items GROUP BY order_id, product_id HAVING COUNT(*) > 1) AS d)
    UNION ALL SELECT 21, 'Orders with more than one payment', 0,
        (SELECT COUNT(*)
         FROM (SELECT order_id FROM stg_payments GROUP BY order_id HAVING COUNT(DISTINCT payment_id) > 1) AS d)
    UNION ALL SELECT 22, 'City names linked to more than one state', 0,
        (SELECT COUNT(*)
         FROM (SELECT city FROM clean_customers WHERE city <> '' GROUP BY city HAVING COUNT(DISTINCT state) > 1) AS d)
    UNION ALL SELECT 23, 'Order items without an order', 0,
        (SELECT COUNT(*) FROM clean_items AS i
         WHERE NOT EXISTS (SELECT 1 FROM stg_orders AS o WHERE o.order_id = i.order_id))
    UNION ALL SELECT 24, 'Orders without a customer', 0,
        (SELECT COUNT(*) FROM clean_orders AS o
         WHERE NOT EXISTS (SELECT 1 FROM stg_customers AS c WHERE c.customer_id = o.customer_id))
    UNION ALL SELECT 25, 'Payments without an order', 0,
        (SELECT COUNT(*) FROM stg_payments AS p
         WHERE NOT EXISTS (SELECT 1 FROM stg_orders AS o WHERE o.order_id = p.order_id))
    UNION ALL SELECT 26, 'Products without a category', 0,
        (SELECT COUNT(*) FROM stg_products AS p
         WHERE NOT EXISTS (SELECT 1 FROM stg_categories AS c WHERE c.category_id = p.category_id))
    UNION ALL SELECT 27, 'Orders without any item', 0,
        (SELECT COUNT(*) FROM clean_orders AS o
         WHERE NOT EXISTS (SELECT 1 FROM stg_order_items AS i WHERE i.order_id = o.order_id))
    UNION ALL SELECT 28, 'Orders without a payment that are not cancelled', 0,
        (SELECT COUNT(*) FROM clean_orders AS o
         WHERE TRIM(o.order_status) <> 'Cancelled'
           AND NOT EXISTS (SELECT 1 FROM stg_payments AS p WHERE p.order_id = o.order_id))
    UNION ALL SELECT 29, 'Payments dated before the order', 0,
        (SELECT COUNT(*)
         FROM stg_payments AS p
         INNER JOIN clean_orders AS o ON o.order_id = p.order_id
         WHERE p.payment_date <> ''
           AND STR_TO_DATE(p.payment_date, '%Y-%m-%d %H:%i:%s') < o.real_order_date)
    UNION ALL SELECT 30, 'Refunded payments without a payment_date', 0,
        (SELECT COUNT(*) FROM stg_payments
         WHERE payment_status = 'Refunded' AND (payment_date IS NULL OR payment_date = ''))
    UNION ALL SELECT 31, 'Pending or Failed payments with a payment_date', 0,
        (SELECT COUNT(*) FROM stg_payments
         WHERE payment_status IN ('Pending', 'Failed') AND payment_date <> '')
    -- Expected to be 120: the 60 bad quantities and the 60 bad discounts
    UNION ALL SELECT 32, 'Orders where payment and item total differ', 120,
        (SELECT COUNT(*)
         FROM item_totals AS t
         INNER JOIN stg_payments AS p ON p.order_id = t.order_id
         WHERE CAST(p.payment_amount AS DECIMAL(12,2)) <> t.item_total)
    UNION ALL SELECT 33, 'Other text columns with extra spaces', 0,
        (SELECT COUNT(*) FROM stg_customers
         WHERE CHAR_LENGTH(CONCAT(first_name, last_name, email, state))
               <> CHAR_LENGTH(CONCAT(TRIM(first_name), TRIM(last_name), TRIM(email), TRIM(state))))
        + (SELECT COUNT(*) FROM stg_categories WHERE CHAR_LENGTH(category_name) <> CHAR_LENGTH(TRIM(category_name)))
        + (SELECT COUNT(*) FROM stg_products WHERE CHAR_LENGTH(product_name) <> CHAR_LENGTH(TRIM(product_name)))
        + (SELECT COUNT(*) FROM stg_payments WHERE CHAR_LENGTH(payment_status) <> CHAR_LENGTH(TRIM(payment_status)))
)
SELECT
    '6 FINDINGS' AS result_table,
    check_no,
    finding,
    expected,
    found,
    IF(found = expected, 'OK', 'UNEXPECTED') AS result
FROM findings
ORDER BY check_no;
