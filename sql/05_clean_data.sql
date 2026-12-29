-- E-commerce Sales Analysis (fictional company)
-- 05_clean_data.sql: copies the staging data into working tables and cleans it there.
-- Run 04_profile_staging_data.sql first. Safe to run again: it rebuilds its own tables each time.
--
-- The staging tables (stg_) are only read, never changed.
-- The final tables are not touched here. Script 06 fills them.
-- Only wrk_ tables, cleaning_log and rejected_order_items are dropped and rebuilt.
--
-- Pattern used in most steps: first write the change to cleaning_log, then make it.
-- load_row_id links every change to the original row in staging.
--
-- If a statement fails, stop and read the message. Do not run script 06.

USE ecommerce_sales;

-- Workbench safe update mode blocks updates without a key in the WHERE clause.
-- Turn it off for this session only. It is restored at the end.
SET @old_safe_updates = @@SESSION.sql_safe_updates;
SET SESSION sql_safe_updates = 0;

-- ===============================================================
-- A. Safety guard
-- wrk_guard accepts only a count of 0. A problem gives a higher count,
-- which breaks the CHECK rule and stops the script.
-- ===============================================================
DROP TABLE IF EXISTS wrk_guard;

CREATE TABLE wrk_guard (
    guard_name     VARCHAR(100)  NOT NULL,
    problem_count  INT           NOT NULL,
    CONSTRAINT chk_wrk_guard_must_be_zero CHECK (problem_count = 0)
) ENGINE = InnoDB DEFAULT CHARACTER SET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

-- Strict mode makes MySQL reject bad values. Without it, they could be changed silently.
INSERT INTO wrk_guard (guard_name, problem_count)
SELECT 'Strict mode is off', IF(FIND_IN_SET('STRICT_TRANS_TABLES', @@SESSION.sql_mode) > 0, 0, 1);

-- ===============================================================
-- B. Audit tables
-- ===============================================================
DROP TABLE IF EXISTS cleaning_log;

CREATE TABLE cleaning_log (
    log_id       INT UNSIGNED  NOT NULL AUTO_INCREMENT PRIMARY KEY,
    problem      VARCHAR(100)  NOT NULL,
    table_name   VARCHAR(50)   NOT NULL,
    record_id    INT UNSIGNED  NOT NULL,  -- customer_id, order_id, order_item_id or payment_id
    load_row_id  INT UNSIGNED  NOT NULL,  -- row in the staging table
    column_name  VARCHAR(50)   NOT NULL,
    old_value    VARCHAR(255)  NULL,
    new_value    VARCHAR(255)  NULL,
    action       VARCHAR(10)   NOT NULL,
    CONSTRAINT chk_cleaning_log_action CHECK (action IN ('Fixed', 'Removed', 'Rejected'))
) ENGINE = InnoDB DEFAULT CHARACTER SET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

DROP TABLE IF EXISTS rejected_order_items;

CREATE TABLE rejected_order_items (
    load_row_id      INT UNSIGNED   NOT NULL PRIMARY KEY,
    order_item_id    INT UNSIGNED   NOT NULL,
    order_id         INT UNSIGNED   NOT NULL,
    product_id       INT UNSIGNED   NOT NULL,
    quantity         INT            NOT NULL,
    unit_price       DECIMAL(10,2)  NOT NULL,
    discount_amount  DECIMAL(10,2)  NOT NULL,
    reason           VARCHAR(255)   NOT NULL
) ENGINE = InnoDB DEFAULT CHARACTER SET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

-- ===============================================================
-- C. Working tables
-- Columns ending in _text hold the raw text. The matching typed column is
-- filled later, after the text has been checked.
-- The primary key also proves that each ID is unique after step 1.
-- ===============================================================
DROP TABLE IF EXISTS wrk_customers;

CREATE TABLE wrk_customers (
    customer_id       INT UNSIGNED  NOT NULL PRIMARY KEY,
    load_row_id       INT UNSIGNED  NOT NULL,
    first_name        VARCHAR(255)  NULL,
    last_name         VARCHAR(255)  NULL,
    email             VARCHAR(255)  NULL,
    city              VARCHAR(255)  NULL,
    state             VARCHAR(255)  NULL,
    signup_date_text  VARCHAR(255)  NULL,
    signup_date       DATE          NULL
) ENGINE = InnoDB DEFAULT CHARACTER SET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

DROP TABLE IF EXISTS wrk_categories;

CREATE TABLE wrk_categories (
    category_id    INT UNSIGNED  NOT NULL PRIMARY KEY,
    load_row_id    INT UNSIGNED  NOT NULL,
    category_name  VARCHAR(255)  NULL
) ENGINE = InnoDB DEFAULT CHARACTER SET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

DROP TABLE IF EXISTS wrk_products;

CREATE TABLE wrk_products (
    product_id       INT UNSIGNED   NOT NULL PRIMARY KEY,
    load_row_id      INT UNSIGNED   NOT NULL,
    category_id      INT UNSIGNED   NOT NULL,
    product_name     VARCHAR(255)   NULL,
    list_price_text  VARCHAR(255)   NULL,
    list_price       DECIMAL(10,2)  NULL
) ENGINE = InnoDB DEFAULT CHARACTER SET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

DROP TABLE IF EXISTS wrk_orders;

CREATE TABLE wrk_orders (
    order_id         INT UNSIGNED  NOT NULL PRIMARY KEY,
    load_row_id      INT UNSIGNED  NOT NULL,
    customer_id      INT UNSIGNED  NOT NULL,
    order_date_text  VARCHAR(255)  NULL,
    order_date       DATETIME      NULL,
    order_status     VARCHAR(255)  NULL
) ENGINE = InnoDB DEFAULT CHARACTER SET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

DROP TABLE IF EXISTS wrk_order_items;

-- quantity is a signed INT here, because negative values exist until they are repaired
CREATE TABLE wrk_order_items (
    order_item_id         INT UNSIGNED   NOT NULL PRIMARY KEY,
    load_row_id           INT UNSIGNED   NOT NULL,
    order_id              INT UNSIGNED   NOT NULL,
    product_id            INT UNSIGNED   NOT NULL,
    quantity_text         VARCHAR(255)   NULL,
    unit_price_text       VARCHAR(255)   NULL,
    discount_amount_text  VARCHAR(255)   NULL,
    quantity              INT            NULL,
    unit_price            DECIMAL(10,2)  NULL,
    discount_amount       DECIMAL(10,2)  NULL,
    line_problem          VARCHAR(100)   NULL  -- filled in step 10 for broken lines
) ENGINE = InnoDB DEFAULT CHARACTER SET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

DROP TABLE IF EXISTS wrk_payments;

-- UNIQUE (order_id) proves that each order has at most one payment
CREATE TABLE wrk_payments (
    payment_id           INT UNSIGNED   NOT NULL PRIMARY KEY,
    load_row_id          INT UNSIGNED   NOT NULL,
    order_id             INT UNSIGNED   NOT NULL UNIQUE,
    payment_method       VARCHAR(255)   NULL,
    payment_status       VARCHAR(255)   NULL,
    payment_date_text    VARCHAR(255)   NULL,
    payment_date         DATETIME       NULL,
    payment_amount_text  VARCHAR(255)   NULL,
    payment_amount       DECIMAL(10,2)  NULL
) ENGINE = InnoDB DEFAULT CHARACTER SET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

-- ===============================================================
-- Step 1. Remove exact duplicates
-- ROW_NUMBER() numbers identical rows 1, 2, 3... We keep number 1, which has
-- the lowest load_row_id. The _bin collation makes the comparison exact.
-- ===============================================================

-- customers
INSERT INTO cleaning_log (problem, table_name, record_id, load_row_id, column_name, old_value, new_value, action)
WITH numbered AS (
    SELECT
        load_row_id,
        customer_id,
        ROW_NUMBER() OVER (
            PARTITION BY customer_id, first_name COLLATE utf8mb4_0900_bin, last_name COLLATE utf8mb4_0900_bin,
                         email COLLATE utf8mb4_0900_bin, city COLLATE utf8mb4_0900_bin,
                         state COLLATE utf8mb4_0900_bin, signup_date
            ORDER BY load_row_id
        ) AS copy_number
    FROM stg_customers
)
SELECT 'Exact duplicate rows', 'customers', customer_id, load_row_id, 'All columns',
       CONCAT('Copy number ', copy_number), NULL, 'Removed'
FROM numbered
WHERE copy_number > 1
ORDER BY load_row_id;

INSERT INTO wrk_customers (customer_id, load_row_id, first_name, last_name, email, city, state, signup_date_text)
SELECT s.customer_id, s.load_row_id, s.first_name, s.last_name, s.email, s.city, s.state, s.signup_date
FROM stg_customers AS s
LEFT JOIN cleaning_log AS l
    ON l.load_row_id = s.load_row_id
    AND l.table_name = 'customers'
    AND l.action = 'Removed'
WHERE l.log_id IS NULL;

-- categories and products: the primary key would stop the script if an ID repeated
INSERT INTO wrk_categories (category_id, load_row_id, category_name)
SELECT category_id, load_row_id, category_name
FROM stg_categories;

INSERT INTO wrk_products (product_id, load_row_id, category_id, product_name, list_price_text)
SELECT product_id, load_row_id, category_id, product_name, list_price
FROM stg_products;

-- orders
INSERT INTO cleaning_log (problem, table_name, record_id, load_row_id, column_name, old_value, new_value, action)
WITH numbered AS (
    SELECT
        load_row_id,
        order_id,
        ROW_NUMBER() OVER (
            PARTITION BY order_id, customer_id, order_date, order_status COLLATE utf8mb4_0900_bin
            ORDER BY load_row_id
        ) AS copy_number
    FROM stg_orders
)
SELECT 'Exact duplicate rows', 'orders', order_id, load_row_id, 'All columns',
       CONCAT('Copy number ', copy_number), NULL, 'Removed'
FROM numbered
WHERE copy_number > 1
ORDER BY load_row_id;

INSERT INTO wrk_orders (order_id, load_row_id, customer_id, order_date_text, order_status)
SELECT s.order_id, s.load_row_id, s.customer_id, s.order_date, s.order_status
FROM stg_orders AS s
LEFT JOIN cleaning_log AS l
    ON l.load_row_id = s.load_row_id
    AND l.table_name = 'orders'
    AND l.action = 'Removed'
WHERE l.log_id IS NULL;

-- order_items
INSERT INTO cleaning_log (problem, table_name, record_id, load_row_id, column_name, old_value, new_value, action)
WITH numbered AS (
    SELECT
        load_row_id,
        order_item_id,
        ROW_NUMBER() OVER (
            PARTITION BY order_item_id, order_id, product_id, quantity, unit_price, discount_amount
            ORDER BY load_row_id
        ) AS copy_number
    FROM stg_order_items
)
SELECT 'Exact duplicate rows', 'order_items', order_item_id, load_row_id, 'All columns',
       CONCAT('Copy number ', copy_number), NULL, 'Removed'
FROM numbered
WHERE copy_number > 1
ORDER BY load_row_id;

INSERT INTO wrk_order_items (order_item_id, load_row_id, order_id, product_id, quantity_text, unit_price_text, discount_amount_text)
SELECT s.order_item_id, s.load_row_id, s.order_id, s.product_id, s.quantity, s.unit_price, s.discount_amount
FROM stg_order_items AS s
LEFT JOIN cleaning_log AS l
    ON l.load_row_id = s.load_row_id
    AND l.table_name = 'order_items'
    AND l.action = 'Removed'
WHERE l.log_id IS NULL;

-- payments: the primary key would stop the script if an ID repeated
INSERT INTO wrk_payments (payment_id, load_row_id, order_id, payment_method, payment_status, payment_date_text, payment_amount_text)
SELECT payment_id, load_row_id, order_id, payment_method, payment_status, payment_date, payment_amount
FROM stg_payments;

-- ===============================================================
-- Step 2. Trim spaces and turn empty text into NULL
-- ===============================================================

-- Profiling found extra spaces only in city, order_status and payment_method.
-- Stop if any other text column has spaces to trim or has no value.
INSERT INTO wrk_guard (guard_name, problem_count)
SELECT 'Untidy text in customers', COUNT(*)
FROM wrk_customers
WHERE first_name IS NULL OR first_name = '' OR CHAR_LENGTH(first_name) <> CHAR_LENGTH(TRIM(first_name))
   OR last_name IS NULL OR last_name = '' OR CHAR_LENGTH(last_name) <> CHAR_LENGTH(TRIM(last_name))
   OR email IS NULL OR email = '' OR CHAR_LENGTH(email) <> CHAR_LENGTH(TRIM(email))
   OR state IS NULL OR state = '' OR CHAR_LENGTH(state) <> CHAR_LENGTH(TRIM(state));

INSERT INTO wrk_guard (guard_name, problem_count)
SELECT 'Untidy text in categories', COUNT(*)
FROM wrk_categories
WHERE category_name IS NULL OR category_name = '' OR CHAR_LENGTH(category_name) <> CHAR_LENGTH(TRIM(category_name));

INSERT INTO wrk_guard (guard_name, problem_count)
SELECT 'Untidy text in products', COUNT(*)
FROM wrk_products
WHERE product_name IS NULL OR product_name = '' OR CHAR_LENGTH(product_name) <> CHAR_LENGTH(TRIM(product_name));

INSERT INTO cleaning_log (problem, table_name, record_id, load_row_id, column_name, old_value, new_value, action)
SELECT 'Extra spaces in city', 'customers', customer_id, load_row_id, 'city', city, TRIM(city), 'Fixed'
FROM wrk_customers
WHERE CHAR_LENGTH(city) <> CHAR_LENGTH(TRIM(city))
ORDER BY customer_id;

INSERT INTO cleaning_log (problem, table_name, record_id, load_row_id, column_name, old_value, new_value, action)
SELECT 'Extra spaces in order_status', 'orders', order_id, load_row_id, 'order_status', order_status, TRIM(order_status), 'Fixed'
FROM wrk_orders
WHERE CHAR_LENGTH(order_status) <> CHAR_LENGTH(TRIM(order_status))
ORDER BY order_id;

INSERT INTO cleaning_log (problem, table_name, record_id, load_row_id, column_name, old_value, new_value, action)
SELECT 'Extra spaces in payment_method', 'payments', payment_id, load_row_id, 'payment_method', payment_method, TRIM(payment_method), 'Fixed'
FROM wrk_payments
WHERE CHAR_LENGTH(payment_method) <> CHAR_LENGTH(TRIM(payment_method))
ORDER BY payment_id;

-- NULLIF(x, '') returns NULL when x is empty.
-- Empty text becoming NULL is not logged on its own, because no information changes.
-- Missing values are logged when they are filled, in steps 5 and 9.
UPDATE wrk_customers
SET city = NULLIF(TRIM(city), '');

UPDATE wrk_orders
SET order_status = NULLIF(TRIM(order_status), '');

UPDATE wrk_payments
SET payment_method = NULLIF(TRIM(payment_method), ''),
    payment_date_text = NULLIF(TRIM(payment_date_text), '');

-- ===============================================================
-- Steps 3 and 4. Standardise order_status, payment_method and city
-- wrk_value_map lists every accepted spelling and its correct form.
-- Joins on it ignore letter case, so 'DELIVERED' finds 'Delivered'.
-- A value that is not in the list stops the script.
-- ===============================================================
DROP TABLE IF EXISTS wrk_value_map;

CREATE TABLE wrk_value_map (
    map_name      VARCHAR(30)  NOT NULL,
    raw_value     VARCHAR(50)  NOT NULL,
    clean_value   VARCHAR(50)  NOT NULL,
    PRIMARY KEY (map_name, raw_value)
) ENGINE = InnoDB DEFAULT CHARACTER SET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

INSERT INTO wrk_value_map (map_name, raw_value, clean_value)
VALUES
    ('order_status', 'Placed', 'Placed'),
    ('order_status', 'Shipped', 'Shipped'),
    ('order_status', 'Delivered', 'Delivered'),
    ('order_status', 'Cancelled', 'Cancelled'),
    ('order_status', 'Returned', 'Returned'),
    ('payment_method', 'UPI', 'UPI'),
    ('payment_method', 'Credit Card', 'Credit Card'),
    ('payment_method', 'Debit Card', 'Debit Card'),
    ('payment_method', 'Net Banking', 'Net Banking'),
    ('payment_method', 'Cash on Delivery', 'Cash on Delivery'),
    ('payment_status', 'Pending', 'Pending'),
    ('payment_status', 'Completed', 'Completed'),
    ('payment_status', 'Failed', 'Failed'),
    ('payment_status', 'Refunded', 'Refunded'),
    -- city: correct letter case. Old names are included, so their case is fixed too.
    ('city', 'Mumbai', 'Mumbai'),
    ('city', 'Delhi', 'Delhi'),
    ('city', 'Bengaluru', 'Bengaluru'),
    ('city', 'Hyderabad', 'Hyderabad'),
    ('city', 'Pune', 'Pune'),
    ('city', 'Chennai', 'Chennai'),
    ('city', 'Kolkata', 'Kolkata'),
    ('city', 'Ahmedabad', 'Ahmedabad'),
    ('city', 'Jaipur', 'Jaipur'),
    ('city', 'Lucknow', 'Lucknow'),
    ('city', 'Surat', 'Surat'),
    ('city', 'Kochi', 'Kochi'),
    ('city', 'Bangalore', 'Bangalore'),
    ('city', 'Bombay', 'Bombay'),
    ('city', 'Madras', 'Madras'),
    ('city', 'Calcutta', 'Calcutta'),
    -- old_city: old name to current name
    ('old_city', 'Bangalore', 'Bengaluru'),
    ('old_city', 'Bombay', 'Mumbai'),
    ('old_city', 'Madras', 'Chennai'),
    ('old_city', 'Calcutta', 'Kolkata');

-- Stop if a value is unknown. A missing order_status or payment_status also stops.
INSERT INTO wrk_guard (guard_name, problem_count)
SELECT 'Unknown order_status', COUNT(*)
FROM wrk_orders AS o
LEFT JOIN wrk_value_map AS m ON m.map_name = 'order_status' AND m.raw_value = o.order_status
WHERE m.raw_value IS NULL;

INSERT INTO wrk_guard (guard_name, problem_count)
SELECT 'Unknown payment_method', COUNT(*)
FROM wrk_payments AS p
LEFT JOIN wrk_value_map AS m ON m.map_name = 'payment_method' AND m.raw_value = p.payment_method
WHERE p.payment_method IS NOT NULL
  AND m.raw_value IS NULL;

-- payment_status was clean in profiling, so it must match exactly, including letter case
INSERT INTO wrk_guard (guard_name, problem_count)
SELECT 'Unknown payment_status', COUNT(*)
FROM wrk_payments AS p
LEFT JOIN wrk_value_map AS m ON m.map_name = 'payment_status' AND m.raw_value = p.payment_status
WHERE m.raw_value IS NULL
   OR p.payment_status COLLATE utf8mb4_0900_bin <> m.clean_value;

INSERT INTO wrk_guard (guard_name, problem_count)
SELECT 'Unknown city', COUNT(*)
FROM wrk_customers AS c
LEFT JOIN wrk_value_map AS m ON m.map_name = 'city' AND m.raw_value = c.city
WHERE c.city IS NOT NULL
  AND m.raw_value IS NULL;

-- Step 3. order_status
INSERT INTO cleaning_log (problem, table_name, record_id, load_row_id, column_name, old_value, new_value, action)
SELECT 'Wrong letter case in order_status', 'orders', o.order_id, o.load_row_id, 'order_status', o.order_status, m.clean_value, 'Fixed'
FROM wrk_orders AS o
INNER JOIN wrk_value_map AS m ON m.map_name = 'order_status' AND m.raw_value = o.order_status
WHERE o.order_status COLLATE utf8mb4_0900_bin <> m.clean_value
ORDER BY o.order_id;

UPDATE wrk_orders AS o
INNER JOIN wrk_value_map AS m ON m.map_name = 'order_status' AND m.raw_value = o.order_status
SET o.order_status = m.clean_value;

-- Step 3. payment_method
INSERT INTO cleaning_log (problem, table_name, record_id, load_row_id, column_name, old_value, new_value, action)
SELECT 'Wrong letter case in payment_method', 'payments', p.payment_id, p.load_row_id, 'payment_method', p.payment_method, m.clean_value, 'Fixed'
FROM wrk_payments AS p
INNER JOIN wrk_value_map AS m ON m.map_name = 'payment_method' AND m.raw_value = p.payment_method
WHERE p.payment_method COLLATE utf8mb4_0900_bin <> m.clean_value
ORDER BY p.payment_id;

UPDATE wrk_payments AS p
INNER JOIN wrk_value_map AS m ON m.map_name = 'payment_method' AND m.raw_value = p.payment_method
SET p.payment_method = m.clean_value;

-- Step 4a. city: letter case
INSERT INTO cleaning_log (problem, table_name, record_id, load_row_id, column_name, old_value, new_value, action)
SELECT 'Wrong letter case in city', 'customers', c.customer_id, c.load_row_id, 'city', c.city, m.clean_value, 'Fixed'
FROM wrk_customers AS c
INNER JOIN wrk_value_map AS m ON m.map_name = 'city' AND m.raw_value = c.city
WHERE c.city COLLATE utf8mb4_0900_bin <> m.clean_value
ORDER BY c.customer_id;

UPDATE wrk_customers AS c
INNER JOIN wrk_value_map AS m ON m.map_name = 'city' AND m.raw_value = c.city
SET c.city = m.clean_value;

-- Step 4b. city: old name to current name
INSERT INTO cleaning_log (problem, table_name, record_id, load_row_id, column_name, old_value, new_value, action)
SELECT 'Alternative city name', 'customers', c.customer_id, c.load_row_id, 'city', c.city, m.clean_value, 'Fixed'
FROM wrk_customers AS c
INNER JOIN wrk_value_map AS m ON m.map_name = 'old_city' AND m.raw_value = c.city
ORDER BY c.customer_id;

UPDATE wrk_customers AS c
INNER JOIN wrk_value_map AS m ON m.map_name = 'old_city' AND m.raw_value = c.city
SET c.city = m.clean_value;

-- ===============================================================
-- Step 5. Fill missing city and payment_method with 'Unknown'
-- We do not guess. A state can have several cities.
-- ===============================================================
INSERT INTO cleaning_log (problem, table_name, record_id, load_row_id, column_name, old_value, new_value, action)
SELECT 'Missing city', 'customers', customer_id, load_row_id, 'city', NULL, 'Unknown', 'Fixed'
FROM wrk_customers
WHERE city IS NULL
ORDER BY customer_id;

UPDATE wrk_customers
SET city = 'Unknown'
WHERE city IS NULL;

INSERT INTO cleaning_log (problem, table_name, record_id, load_row_id, column_name, old_value, new_value, action)
SELECT 'Missing payment_method', 'payments', payment_id, load_row_id, 'payment_method', NULL, 'Unknown', 'Fixed'
FROM wrk_payments
WHERE payment_method IS NULL
ORDER BY payment_id;

UPDATE wrk_payments
SET payment_method = 'Unknown'
WHERE payment_method IS NULL;

-- ===============================================================
-- Step 6. Convert text to real dates
-- The pattern is checked first, so STR_TO_DATE always gets the matching format.
-- In strict mode an impossible date, such as 31-02-2024, causes an error.
-- ===============================================================
INSERT INTO wrk_guard (guard_name, problem_count)
SELECT 'Unknown order_date format', COUNT(*)
FROM wrk_orders
WHERE order_date_text IS NULL
   OR (order_date_text NOT REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$'
       AND order_date_text NOT REGEXP '^[0-9]{2}-[0-9]{2}-[0-9]{4} [0-9]{2}:[0-9]{2}:[0-9]{2}$');

INSERT INTO wrk_guard (guard_name, problem_count)
SELECT 'Unknown signup_date format', COUNT(*)
FROM wrk_customers
WHERE signup_date_text IS NULL
   OR signup_date_text NOT REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2}$';

-- payment_date may be missing, so only filled values are checked
INSERT INTO wrk_guard (guard_name, problem_count)
SELECT 'Unknown payment_date format', COUNT(*)
FROM wrk_payments
WHERE payment_date_text IS NOT NULL
  AND payment_date_text NOT REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$';

UPDATE wrk_orders
SET order_date = CASE
        WHEN order_date_text REGEXP '^[0-9]{4}-' THEN STR_TO_DATE(order_date_text, '%Y-%m-%d %H:%i:%s')
        ELSE STR_TO_DATE(order_date_text, '%d-%m-%Y %H:%i:%s')
    END;

UPDATE wrk_customers
SET signup_date = STR_TO_DATE(signup_date_text, '%Y-%m-%d');

UPDATE wrk_payments
SET payment_date = STR_TO_DATE(payment_date_text, '%Y-%m-%d %H:%i:%s')
WHERE payment_date_text IS NOT NULL;

INSERT INTO cleaning_log (problem, table_name, record_id, load_row_id, column_name, old_value, new_value, action)
SELECT 'DD-MM-YYYY date format', 'orders', order_id, load_row_id, 'order_date', order_date_text, order_date, 'Fixed'
FROM wrk_orders
WHERE order_date_text NOT REGEXP '^[0-9]{4}-'
ORDER BY order_id;

-- ===============================================================
-- Step 7. Convert text to numbers
-- Only the type changes, not the value, so nothing is logged.
-- ===============================================================
INSERT INTO wrk_guard (guard_name, problem_count)
SELECT 'Not a valid number in order_items', COUNT(*)
FROM wrk_order_items
WHERE quantity_text IS NULL OR quantity_text NOT REGEXP '^-?[0-9]+$'
   OR unit_price_text IS NULL OR unit_price_text NOT REGEXP '^[0-9]+[.][0-9]{2}$'
   OR discount_amount_text IS NULL OR discount_amount_text NOT REGEXP '^[0-9]+[.][0-9]{2}$';

INSERT INTO wrk_guard (guard_name, problem_count)
SELECT 'Not a valid number in payments', COUNT(*)
FROM wrk_payments
WHERE payment_amount_text IS NULL OR payment_amount_text NOT REGEXP '^[0-9]+[.][0-9]{2}$';

INSERT INTO wrk_guard (guard_name, problem_count)
SELECT 'Not a valid number in products', COUNT(*)
FROM wrk_products
WHERE list_price_text IS NULL OR list_price_text NOT REGEXP '^[0-9]+[.][0-9]{2}$';

UPDATE wrk_order_items
SET quantity = CAST(quantity_text AS SIGNED),
    unit_price = CAST(unit_price_text AS DECIMAL(10,2)),
    discount_amount = CAST(discount_amount_text AS DECIMAL(10,2));

UPDATE wrk_payments
SET payment_amount = CAST(payment_amount_text AS DECIMAL(10,2));

UPDATE wrk_products
SET list_price = CAST(list_price_text AS DECIMAL(10,2));

-- unit_price is used in the repairs below, so it must be above 0
INSERT INTO wrk_guard (guard_name, problem_count)
SELECT 'unit_price is 0', COUNT(*)
FROM wrk_order_items
WHERE unit_price <= 0;

-- ===============================================================
-- Step 8. Fix signup dates that are later than the first order
-- Assumption: the customer must have existed when they first ordered.
-- One customer is logged once, even if several of their orders were too early.
-- ===============================================================
INSERT INTO cleaning_log (problem, table_name, record_id, load_row_id, column_name, old_value, new_value, action)
SELECT 'Order before customer signup', 'customers', c.customer_id, c.load_row_id, 'signup_date',
       c.signup_date, f.first_order_day, 'Fixed'
FROM wrk_customers AS c
INNER JOIN (
    SELECT customer_id, DATE(MIN(order_date)) AS first_order_day
    FROM wrk_orders
    GROUP BY customer_id
) AS f ON f.customer_id = c.customer_id
WHERE c.signup_date > f.first_order_day
ORDER BY c.customer_id;

UPDATE wrk_customers AS c
INNER JOIN (
    SELECT customer_id, DATE(MIN(order_date)) AS first_order_day
    FROM wrk_orders
    GROUP BY customer_id
) AS f ON f.customer_id = c.customer_id
SET c.signup_date = f.first_order_day
WHERE c.signup_date > f.first_order_day;

-- ===============================================================
-- Step 9. Fill missing payment dates for Completed payments
-- The order date is an estimate. Pending and Failed payments correctly stay NULL.
-- ===============================================================
INSERT INTO cleaning_log (problem, table_name, record_id, load_row_id, column_name, old_value, new_value, action)
SELECT 'Completed without payment_date', 'payments', p.payment_id, p.load_row_id, 'payment_date',
       NULL, o.order_date, 'Fixed'
FROM wrk_payments AS p
INNER JOIN wrk_orders AS o ON o.order_id = p.order_id
WHERE p.payment_status = 'Completed'
  AND p.payment_date IS NULL
ORDER BY p.payment_id;

UPDATE wrk_payments AS p
INNER JOIN wrk_orders AS o ON o.order_id = p.order_id
SET p.payment_date = o.order_date
WHERE p.payment_status = 'Completed'
  AND p.payment_date IS NULL;

-- ===============================================================
-- Step 10. Repair quantity and discount
-- Idea: the payment shows what the whole order cost. If exactly one line is
-- broken, payment_amount - the other lines = the correct value of that line.
-- Lines with a missing product still count, because they were paid for.
-- ===============================================================

-- 10a. Mark the broken lines
UPDATE wrk_order_items
SET line_problem = CASE
        WHEN quantity <= 0 THEN 'Quantity of 0 or below'
        WHEN discount_amount > quantity * unit_price THEN 'Discount above line value'
    END;

-- 10b. Collect what is needed for each broken line
DROP TABLE IF EXISTS wrk_item_repair;

CREATE TABLE wrk_item_repair (
    order_item_id     INT UNSIGNED   NOT NULL PRIMARY KEY,
    line_problem      VARCHAR(100)   NOT NULL,
    broken_lines      INT            NOT NULL,  -- broken lines in the same order
    payment_amount    DECIMAL(10,2)  NULL,      -- NULL if the order has no payment
    other_lines_net   DECIMAL(14,2)  NOT NULL,  -- value of the order's other lines
    line_net_value    DECIMAL(14,2)  NULL,      -- payment_amount - other_lines_net
    new_quantity      INT            NULL,
    new_discount      DECIMAL(14,2)  NULL,
    reject_reason     VARCHAR(255)   NULL       -- NULL means the repair is certain
) ENGINE = InnoDB DEFAULT CHARACTER SET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

INSERT INTO wrk_item_repair (order_item_id, line_problem, broken_lines, payment_amount, other_lines_net, line_net_value)
SELECT
    i.order_item_id,
    i.line_problem,
    t.broken_lines,
    p.payment_amount,
    t.good_lines_net,
    p.payment_amount - t.good_lines_net
FROM wrk_order_items AS i
INNER JOIN (
    SELECT
        order_id,
        SUM(line_problem IS NOT NULL) AS broken_lines,
        SUM(IF(line_problem IS NULL, quantity * unit_price - discount_amount, 0)) AS good_lines_net
    FROM wrk_order_items
    GROUP BY order_id
) AS t ON t.order_id = i.order_id
LEFT JOIN wrk_payments AS p ON p.order_id = i.order_id
WHERE i.line_problem IS NOT NULL;

-- 10c. Calculate the possible new value
-- quantity = (line net value + discount) / unit price
UPDATE wrk_item_repair AS r
INNER JOIN wrk_order_items AS i ON i.order_item_id = r.order_item_id
SET r.new_quantity = ROUND((r.line_net_value + i.discount_amount) / i.unit_price)
WHERE r.line_problem = 'Quantity of 0 or below';

-- discount = quantity * unit price - line net value
UPDATE wrk_item_repair AS r
INNER JOIN wrk_order_items AS i ON i.order_item_id = r.order_item_id
SET r.new_discount = i.quantity * i.unit_price - r.line_net_value
WHERE r.line_problem = 'Discount above line value';

-- 10d. Accept a repair only when it is certain
-- Multiplying the rounded quantity back proves that it was a whole number.
UPDATE wrk_item_repair AS r
INNER JOIN wrk_order_items AS i ON i.order_item_id = r.order_item_id
SET r.reject_reason = CASE
        WHEN r.payment_amount IS NULL THEN 'Cannot repair: the order has no payment'
        WHEN r.broken_lines <> 1 THEN 'Cannot repair: the order has more than one broken line'
        WHEN r.line_problem = 'Quantity of 0 or below'
             AND (r.new_quantity <= 0
                  OR r.new_quantity * i.unit_price <> r.line_net_value + i.discount_amount)
            THEN 'Cannot repair: the quantity is not a whole number above 0'
        WHEN r.line_problem = 'Discount above line value'
             AND (r.new_discount < 0 OR r.new_discount > i.quantity * i.unit_price)
            THEN 'Cannot repair: the discount is not between 0 and the line value'
    END;

-- 10e. Log and apply the certain repairs
INSERT INTO cleaning_log (problem, table_name, record_id, load_row_id, column_name, old_value, new_value, action)
SELECT r.line_problem, 'order_items', i.order_item_id, i.load_row_id, 'quantity', i.quantity, r.new_quantity, 'Fixed'
FROM wrk_item_repair AS r
INNER JOIN wrk_order_items AS i ON i.order_item_id = r.order_item_id
WHERE r.reject_reason IS NULL
  AND r.line_problem = 'Quantity of 0 or below'
ORDER BY i.order_item_id;

INSERT INTO cleaning_log (problem, table_name, record_id, load_row_id, column_name, old_value, new_value, action)
SELECT r.line_problem, 'order_items', i.order_item_id, i.load_row_id, 'discount_amount', i.discount_amount, r.new_discount, 'Fixed'
FROM wrk_item_repair AS r
INNER JOIN wrk_order_items AS i ON i.order_item_id = r.order_item_id
WHERE r.reject_reason IS NULL
  AND r.line_problem = 'Discount above line value'
ORDER BY i.order_item_id;

UPDATE wrk_order_items AS i
INNER JOIN wrk_item_repair AS r ON r.order_item_id = i.order_item_id
SET i.quantity = COALESCE(r.new_quantity, i.quantity),
    i.discount_amount = COALESCE(r.new_discount, i.discount_amount)
WHERE r.reject_reason IS NULL;

-- 10f. Reject the lines that could not be repaired
INSERT INTO rejected_order_items (load_row_id, order_item_id, order_id, product_id, quantity, unit_price, discount_amount, reason)
SELECT i.load_row_id, i.order_item_id, i.order_id, i.product_id, i.quantity, i.unit_price, i.discount_amount, r.reject_reason
FROM wrk_order_items AS i
INNER JOIN wrk_item_repair AS r ON r.order_item_id = i.order_item_id
WHERE r.reject_reason IS NOT NULL;

INSERT INTO cleaning_log (problem, table_name, record_id, load_row_id, column_name, old_value, new_value, action)
SELECT r.line_problem, 'order_items', i.order_item_id, i.load_row_id, 'All columns', r.reject_reason, NULL, 'Rejected'
FROM wrk_order_items AS i
INNER JOIN wrk_item_repair AS r ON r.order_item_id = i.order_item_id
WHERE r.reject_reason IS NOT NULL
ORDER BY i.order_item_id;

DELETE i
FROM wrk_order_items AS i
INNER JOIN wrk_item_repair AS r ON r.order_item_id = i.order_item_id
WHERE r.reject_reason IS NOT NULL;

-- ===============================================================
-- Step 11. Reject order items whose product does not exist
-- Their orders and payments are kept.
-- ===============================================================
INSERT INTO rejected_order_items (load_row_id, order_item_id, order_id, product_id, quantity, unit_price, discount_amount, reason)
SELECT i.load_row_id, i.order_item_id, i.order_id, i.product_id, i.quantity, i.unit_price, i.discount_amount,
       'Product does not exist in the products table'
FROM wrk_order_items AS i
LEFT JOIN wrk_products AS p ON p.product_id = i.product_id
WHERE p.product_id IS NULL;

INSERT INTO cleaning_log (problem, table_name, record_id, load_row_id, column_name, old_value, new_value, action)
SELECT 'Product does not exist', 'order_items', i.order_item_id, i.load_row_id, 'product_id', i.product_id, NULL, 'Rejected'
FROM wrk_order_items AS i
LEFT JOIN wrk_products AS p ON p.product_id = i.product_id
WHERE p.product_id IS NULL
ORDER BY i.order_item_id;

DELETE i
FROM wrk_order_items AS i
LEFT JOIN wrk_products AS p ON p.product_id = i.product_id
WHERE p.product_id IS NULL;

-- ===============================================================
-- Finish
-- ===============================================================

-- Script 06 looks for this row, so it cannot load half-cleaned data
INSERT INTO wrk_guard (guard_name, problem_count)
VALUES ('Cleaning finished', 0);

SET SESSION sql_safe_updates = @old_safe_updates;

-- Summary: what was changed, and how often
SELECT
    '05 CLEANING SUMMARY' AS result_table,
    table_name,
    problem,
    action,
    COUNT(*) AS changes
FROM cleaning_log
GROUP BY table_name, problem, action
ORDER BY table_name, problem, action;
