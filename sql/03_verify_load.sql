-- E-commerce Sales Analysis (fictional company)
-- 03_verify_load.sql: checks that the CSV files were loaded correctly.
-- Read-only: it contains only SELECT statements (and USE to pick the database).
-- Run it after the load script. It returns 6 result tables.
--
-- The expected values come from scripts/generate_data.py and the CSV files.
-- If the generator settings change, update the expected values here too.
--
-- utf8mb4_0900_bin compares text exactly, so 'delivered' is not equal to 'Delivered'.
-- The normal collation (utf8mb4_0900_ai_ci) treats them as equal.

USE ecommerce_sales;

-- ---------------------------------------------------------------
-- Result 1: row counts, first and last ID, and hidden carriage returns
-- A carriage return (\r) at the end of a row means wrong line endings.
-- ---------------------------------------------------------------
WITH expected AS (
    SELECT 1 AS check_no, 'stg_customers' AS table_name, 2030 AS expected_rows, 1 AS expected_first, 2000 AS expected_last
    UNION ALL SELECT 2, 'stg_categories', 8, 1, 8
    UNION ALL SELECT 3, 'stg_products', 120, 1, 120
    UNION ALL SELECT 4, 'stg_orders', 10060, 1, 10000
    UNION ALL SELECT 5, 'stg_order_items', 21270, 1, 21150
    UNION ALL SELECT 6, 'stg_payments', 9800, 1, 9800
),
loaded AS (
    SELECT
        'stg_customers'                   AS table_name,
        COUNT(*)                          AS loaded_rows,
        MIN(CAST(customer_id AS UNSIGNED)) AS first_id,
        MAX(CAST(customer_id AS UNSIGNED)) AS last_id,
        SUM(signup_date LIKE '%\r%')      AS carriage_returns
    FROM stg_customers
    UNION ALL
    SELECT 'stg_categories', COUNT(*), MIN(CAST(category_id AS UNSIGNED)), MAX(CAST(category_id AS UNSIGNED)),
           SUM(category_name LIKE '%\r%')
    FROM stg_categories
    UNION ALL
    SELECT 'stg_products', COUNT(*), MIN(CAST(product_id AS UNSIGNED)), MAX(CAST(product_id AS UNSIGNED)),
           SUM(list_price LIKE '%\r%')
    FROM stg_products
    UNION ALL
    SELECT 'stg_orders', COUNT(*), MIN(CAST(order_id AS UNSIGNED)), MAX(CAST(order_id AS UNSIGNED)),
           SUM(order_status LIKE '%\r%')
    FROM stg_orders
    UNION ALL
    SELECT 'stg_order_items', COUNT(*), MIN(CAST(order_item_id AS UNSIGNED)), MAX(CAST(order_item_id AS UNSIGNED)),
           SUM(discount_amount LIKE '%\r%')
    FROM stg_order_items
    UNION ALL
    SELECT 'stg_payments', COUNT(*), MIN(CAST(payment_id AS UNSIGNED)), MAX(CAST(payment_id AS UNSIGNED)),
           SUM(payment_amount LIKE '%\r%')
    FROM stg_payments
)
SELECT
    '1 ROW COUNTS' AS result_table,
    e.table_name,
    e.expected_rows,
    l.loaded_rows,
    e.expected_first,
    l.first_id,
    e.expected_last,
    l.last_id,
    l.carriage_returns,
    IF(l.loaded_rows = e.expected_rows
        AND l.first_id = e.expected_first
        AND l.last_id = e.expected_last
        AND l.carriage_returns = 0, 'PASS', 'FAIL') AS result
FROM expected AS e
INNER JOIN loaded AS l ON l.table_name = e.table_name
ORDER BY e.check_no;

-- ---------------------------------------------------------------
-- Result 2: deliberate data problems
-- "Extra spaces" and "wrong case" are counted separately, so no row is counted twice.
-- ---------------------------------------------------------------
WITH problems AS (
    -- customers
    -- Exact duplicates: every copy after the first one counts as 1
    SELECT 1 AS check_no, 'stg_customers' AS table_name, 'Exact duplicate rows' AS problem, 30 AS expected,
        (SELECT COALESCE(SUM(copies - 1), 0)
         FROM (SELECT COUNT(*) AS copies
               FROM stg_customers
               GROUP BY customer_id, first_name, last_name, email, city, state, signup_date) AS d) AS found
    UNION ALL
    SELECT 2, 'stg_customers', 'Missing city', 40,
        (SELECT COUNT(*) FROM stg_customers WHERE city IS NULL OR city = '')
    UNION ALL
    SELECT 3, 'stg_customers', 'Extra spaces in city', 25,
        (SELECT COUNT(*) FROM stg_customers WHERE CHAR_LENGTH(city) <> CHAR_LENGTH(TRIM(city)))
    UNION ALL
    SELECT 4, 'stg_customers', 'Wrong letter case in city', 25,
        (SELECT COUNT(*) FROM stg_customers
         WHERE city IN ('Mumbai', 'Delhi', 'Bengaluru', 'Hyderabad', 'Pune', 'Chennai',
                        'Kolkata', 'Ahmedabad', 'Jaipur', 'Lucknow', 'Surat', 'Kochi')
           AND city COLLATE utf8mb4_0900_bin NOT IN
                       ('Mumbai', 'Delhi', 'Bengaluru', 'Hyderabad', 'Pune', 'Chennai',
                        'Kolkata', 'Ahmedabad', 'Jaipur', 'Lucknow', 'Surat', 'Kochi'))
    UNION ALL
    SELECT 5, 'stg_customers', 'Alternative city name', 40,
        (SELECT COUNT(*) FROM stg_customers WHERE city IN ('Bangalore', 'Bombay', 'Madras', 'Calcutta'))

    -- orders
    UNION ALL
    SELECT 6, 'stg_orders', 'Exact duplicate rows', 60,
        (SELECT COALESCE(SUM(copies - 1), 0)
         FROM (SELECT COUNT(*) AS copies
               FROM stg_orders
               GROUP BY order_id, customer_id, order_date, order_status) AS d)
    UNION ALL
    SELECT 7, 'stg_orders', 'Extra spaces in order_status', 80,
        (SELECT COUNT(*) FROM stg_orders WHERE CHAR_LENGTH(order_status) <> CHAR_LENGTH(TRIM(order_status)))
    UNION ALL
    SELECT 8, 'stg_orders', 'Wrong letter case in order_status', 80,
        (SELECT COUNT(*) FROM stg_orders
         WHERE order_status IN ('Placed', 'Shipped', 'Delivered', 'Cancelled', 'Returned')
           AND order_status COLLATE utf8mb4_0900_bin NOT IN
               ('Placed', 'Shipped', 'Delivered', 'Cancelled', 'Returned'))
    UNION ALL
    -- Each _ stands for exactly one character, so this matches DD-MM-YYYY
    SELECT 9, 'stg_orders', 'DD-MM-YYYY date format', 1000,
        (SELECT COUNT(*) FROM stg_orders WHERE order_date LIKE '__-__-____ %')
    UNION ALL
    -- DISTINCT stops duplicate customer rows from counting an order twice
    SELECT 10, 'stg_orders', 'Order before customer signup', 40,
        (SELECT COUNT(*)
         FROM stg_orders AS o
         INNER JOIN (SELECT DISTINCT customer_id, signup_date FROM stg_customers) AS c
             ON c.customer_id = o.customer_id
         WHERE DATE(CASE
                        WHEN o.order_date LIKE '__-__-____ %'
                            THEN STR_TO_DATE(o.order_date, '%d-%m-%Y %H:%i:%s')
                        ELSE STR_TO_DATE(o.order_date, '%Y-%m-%d %H:%i:%s')
                    END) < STR_TO_DATE(c.signup_date, '%Y-%m-%d'))

    -- order_items
    UNION ALL
    SELECT 11, 'stg_order_items', 'Exact duplicate rows', 120,
        (SELECT COALESCE(SUM(copies - 1), 0)
         FROM (SELECT COUNT(*) AS copies
               FROM stg_order_items
               GROUP BY order_item_id, order_id, product_id, quantity, unit_price, discount_amount) AS d)
    UNION ALL
    SELECT 12, 'stg_order_items', 'Quantity of 0 or below', 60,
        (SELECT COUNT(*) FROM stg_order_items WHERE CAST(quantity AS SIGNED) <= 0)
    UNION ALL
    -- Rows with a bad quantity are left out because they are counted above
    SELECT 13, 'stg_order_items', 'Discount above line value', 60,
        (SELECT COUNT(*) FROM stg_order_items
         WHERE CAST(quantity AS SIGNED) > 0
           AND CAST(discount_amount AS DECIMAL(12,2))
               > CAST(quantity AS SIGNED) * CAST(unit_price AS DECIMAL(12,2)))
    UNION ALL
    SELECT 14, 'stg_order_items', 'Product does not exist', 40,
        (SELECT COUNT(*) FROM stg_order_items AS i
         WHERE NOT EXISTS (SELECT 1 FROM stg_products AS p WHERE p.product_id = i.product_id))

    -- payments
    UNION ALL
    SELECT 15, 'stg_payments', 'Missing payment_method', 90,
        (SELECT COUNT(*) FROM stg_payments WHERE payment_method IS NULL OR payment_method = '')
    UNION ALL
    SELECT 16, 'stg_payments', 'Extra spaces in payment_method', 80,
        (SELECT COUNT(*) FROM stg_payments WHERE CHAR_LENGTH(payment_method) <> CHAR_LENGTH(TRIM(payment_method)))
    UNION ALL
    SELECT 17, 'stg_payments', 'Wrong letter case in payment_method', 80,
        (SELECT COUNT(*) FROM stg_payments
         WHERE payment_method IN ('UPI', 'Credit Card', 'Debit Card', 'Net Banking', 'Cash on Delivery')
           AND payment_method COLLATE utf8mb4_0900_bin NOT IN
               ('UPI', 'Credit Card', 'Debit Card', 'Net Banking', 'Cash on Delivery'))
    UNION ALL
    SELECT 18, 'stg_payments', 'Completed without payment_date', 70,
        (SELECT COUNT(*) FROM stg_payments
         WHERE payment_status = 'Completed'
           AND (payment_date IS NULL OR payment_date = ''))
)
SELECT
    '2 DATA PROBLEMS' AS result_table,
    check_no,
    table_name,
    problem,
    expected,
    found,
    IF(found = expected, 'PASS', 'FAIL') AS result
FROM problems
ORDER BY check_no;

-- ---------------------------------------------------------------
-- Result 3: relationships between the staging tables
-- Only the planned product IDs 901 to 905 should be missing.
-- ---------------------------------------------------------------
WITH relationships AS (
    SELECT 1 AS check_no, 'Order items without an order' AS relationship_check, 0 AS expected,
        (SELECT COUNT(*) FROM stg_order_items AS i
         WHERE NOT EXISTS (SELECT 1 FROM stg_orders AS o WHERE o.order_id = i.order_id)) AS found
    UNION ALL
    SELECT 2, 'Orders without a customer', 0,
        (SELECT COUNT(*) FROM stg_orders AS o
         WHERE NOT EXISTS (SELECT 1 FROM stg_customers AS c WHERE c.customer_id = o.customer_id))
    UNION ALL
    SELECT 3, 'Payments without an order', 0,
        (SELECT COUNT(*) FROM stg_payments AS p
         WHERE NOT EXISTS (SELECT 1 FROM stg_orders AS o WHERE o.order_id = p.order_id))
    UNION ALL
    SELECT 4, 'Products without a category', 0,
        (SELECT COUNT(*) FROM stg_products AS p
         WHERE NOT EXISTS (SELECT 1 FROM stg_categories AS c WHERE c.category_id = p.category_id))
    UNION ALL
    SELECT 5, 'Order items with a planned missing product (901-905)', 40,
        (SELECT COUNT(*) FROM stg_order_items WHERE product_id IN ('901', '902', '903', '904', '905'))
    UNION ALL
    SELECT 6, 'Order items with any other missing product', 0,
        (SELECT COUNT(*) FROM stg_order_items AS i
         WHERE i.product_id NOT IN ('901', '902', '903', '904', '905')
           AND NOT EXISTS (SELECT 1 FROM stg_products AS p WHERE p.product_id = i.product_id))
    UNION ALL
    SELECT 7, 'Products that never appear in an order', 5,
        (SELECT COUNT(*) FROM stg_products AS p
         WHERE NOT EXISTS (SELECT 1 FROM stg_order_items AS i WHERE i.product_id = p.product_id))
)
SELECT
    '3 RELATIONSHIPS' AS result_table,
    check_no,
    relationship_check,
    expected,
    found,
    IF(found = expected, 'PASS', 'FAIL') AS result
FROM relationships
ORDER BY check_no;

-- ---------------------------------------------------------------
-- Result 4: rupee amounts are in the correct columns
-- The totals include the deliberate problems and duplicates. They are NOT revenue.
-- They only prove that the loaded values are the same as in the CSV files.
-- ---------------------------------------------------------------
WITH amounts AS (
    SELECT 1 AS check_no, 'stg_products.list_price' AS amount_column, 264030.00 AS expected_total,
        SUM(CAST(list_price AS DECIMAL(12,2))) AS loaded_total,
        SUM(list_price NOT REGEXP '^[0-9]+[.][0-9][0-9]$') AS not_an_amount
    FROM stg_products
    UNION ALL
    SELECT 2, 'stg_order_items.unit_price', 48356448.00,
        SUM(CAST(unit_price AS DECIMAL(12,2))),
        SUM(unit_price NOT REGEXP '^[0-9]+[.][0-9][0-9]$')
    FROM stg_order_items
    UNION ALL
    SELECT 3, 'stg_order_items.discount_amount', 2887422.60,
        SUM(CAST(discount_amount AS DECIMAL(12,2))),
        SUM(discount_amount NOT REGEXP '^[0-9]+[.][0-9][0-9]$')
    FROM stg_order_items
    UNION ALL
    SELECT 4, 'stg_payments.payment_amount', 54265922.05,
        SUM(CAST(payment_amount AS DECIMAL(12,2))),
        SUM(payment_amount NOT REGEXP '^[0-9]+[.][0-9][0-9]$')
    FROM stg_payments
)
SELECT
    '4 AMOUNTS' AS result_table,
    amount_column,
    expected_total,
    loaded_total,
    not_an_amount,
    IF(loaded_total = expected_total AND not_an_amount = 0, 'PASS', 'FAIL') AS result
FROM amounts
ORDER BY check_no;

-- ---------------------------------------------------------------
-- Result 5: the 6 final tables exist, have 5 foreign keys in total, and are empty
-- An error "table doesn't exist" here means 01_create_tables.sql was not run.
-- ---------------------------------------------------------------
WITH final_tables AS (
    SELECT 1 AS check_no, 'customers' AS final_table, 0 AS expected_fks, (SELECT COUNT(*) FROM customers) AS row_total
    UNION ALL SELECT 2, 'categories', 0, (SELECT COUNT(*) FROM categories)
    UNION ALL SELECT 3, 'products', 1, (SELECT COUNT(*) FROM products)
    UNION ALL SELECT 4, 'orders', 1, (SELECT COUNT(*) FROM orders)
    UNION ALL SELECT 5, 'order_items', 2, (SELECT COUNT(*) FROM order_items)
    UNION ALL SELECT 6, 'payments', 1, (SELECT COUNT(*) FROM payments)
),
foreign_keys AS (
    SELECT TABLE_NAME AS final_table, COUNT(*) AS fk_total
    FROM information_schema.TABLE_CONSTRAINTS
    WHERE CONSTRAINT_SCHEMA = 'ecommerce_sales'
      AND CONSTRAINT_TYPE = 'FOREIGN KEY'
    GROUP BY TABLE_NAME
)
SELECT
    '5 FINAL TABLES' AS result_table,
    f.final_table,
    f.expected_fks,
    COALESCE(k.fk_total, 0) AS found_fks,
    f.row_total,
    IF(COALESCE(k.fk_total, 0) = f.expected_fks AND f.row_total = 0, 'PASS', 'FAIL') AS result
FROM final_tables AS f
LEFT JOIN foreign_keys AS k ON k.final_table = f.final_table
ORDER BY f.check_no;

-- ---------------------------------------------------------------
-- Result 6: the first 3 rows of each table
-- JSON_OBJECT shows each column name beside its value, so 6 different
-- tables fit in one result. MySQL may show the names in a different order.
-- ---------------------------------------------------------------
SELECT '6 SAMPLE ROWS' AS result_table, 'stg_customers' AS table_name, load_row_id,
    JSON_OBJECT('customer_id', customer_id, 'first_name', first_name, 'last_name', last_name,
                'email', email, 'city', city, 'state', state, 'signup_date', signup_date) AS loaded_values
FROM stg_customers
WHERE load_row_id <= 3
UNION ALL
SELECT '6 SAMPLE ROWS', 'stg_categories', load_row_id,
    JSON_OBJECT('category_id', category_id, 'category_name', category_name)
FROM stg_categories
WHERE load_row_id <= 3
UNION ALL
SELECT '6 SAMPLE ROWS', 'stg_products', load_row_id,
    JSON_OBJECT('product_id', product_id, 'category_id', category_id,
                'product_name', product_name, 'list_price', list_price)
FROM stg_products
WHERE load_row_id <= 3
UNION ALL
SELECT '6 SAMPLE ROWS', 'stg_orders', load_row_id,
    JSON_OBJECT('order_id', order_id, 'customer_id', customer_id,
                'order_date', order_date, 'order_status', order_status)
FROM stg_orders
WHERE load_row_id <= 3
UNION ALL
SELECT '6 SAMPLE ROWS', 'stg_order_items', load_row_id,
    JSON_OBJECT('order_item_id', order_item_id, 'order_id', order_id, 'product_id', product_id,
                'quantity', quantity, 'unit_price', unit_price, 'discount_amount', discount_amount)
FROM stg_order_items
WHERE load_row_id <= 3
UNION ALL
SELECT '6 SAMPLE ROWS', 'stg_payments', load_row_id,
    JSON_OBJECT('payment_id', payment_id, 'order_id', order_id, 'payment_method', payment_method,
                'payment_status', payment_status, 'payment_date', payment_date, 'payment_amount', payment_amount)
FROM stg_payments
WHERE load_row_id <= 3
ORDER BY table_name, load_row_id;
