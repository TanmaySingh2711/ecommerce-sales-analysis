-- E-commerce Sales Analysis (fictional company)
-- 08_load_final_tables.sql: moves the cleaned data into the 6 final tables.
-- Run 07_clean_data.sql first. Safe to run again.
--
-- Everything happens in one transaction: either all tables load, or none do.
-- IF ANY STATEMENT FAILS: run  ROLLBACK;  in the same Workbench tab.
-- That cancels every change since START TRANSACTION.
--
-- INSERT IGNORE and REPLACE are not used, because they could hide bad rows.

USE ecommerce_sales;

-- Stop here if script 07 did not finish. The CHECK on wrk_guard accepts only 0.
INSERT INTO wrk_guard (guard_name, problem_count)
SELECT 'Script 07 did not finish', IF(COUNT(*) > 0, 0, 1)
FROM wrk_guard
WHERE guard_name = 'Script 07 finished';

-- The DELETE statements below have no WHERE clause, so safe update mode must be off
SET @old_safe_updates = @@SESSION.sql_safe_updates;
SET SESSION sql_safe_updates = 0;

START TRANSACTION;

-- 1. Empty the final tables, so a re-run does not fail on existing IDs.
-- Child tables come first, because foreign keys protect the parents.
-- DELETE is used because TRUNCATE cannot be rolled back.
DELETE FROM payments;
DELETE FROM order_items;
DELETE FROM orders;
DELETE FROM products;
DELETE FROM categories;
DELETE FROM customers;

-- 2. Insert the cleaned rows. Parent tables come first. Original IDs are kept.
INSERT INTO customers (customer_id, first_name, last_name, email, city, state, signup_date)
SELECT customer_id, first_name, last_name, email, city, state, signup_date
FROM wrk_customers
ORDER BY customer_id;

INSERT INTO categories (category_id, category_name)
SELECT category_id, category_name
FROM wrk_categories
ORDER BY category_id;

INSERT INTO products (product_id, category_id, product_name, list_price)
SELECT product_id, category_id, product_name, list_price
FROM wrk_products
ORDER BY product_id;

INSERT INTO orders (order_id, customer_id, order_date, order_status)
SELECT order_id, customer_id, order_date, order_status
FROM wrk_orders
ORDER BY order_id;

INSERT INTO order_items (order_item_id, order_id, product_id, quantity, unit_price, discount_amount)
SELECT order_item_id, order_id, product_id, quantity, unit_price, discount_amount
FROM wrk_order_items
ORDER BY order_item_id;

INSERT INTO payments (payment_id, order_id, payment_method, payment_status, payment_date, payment_amount)
SELECT payment_id, order_id, payment_method, payment_status, payment_date, payment_amount
FROM wrk_payments
ORDER BY payment_id;

-- 3. Save everything
COMMIT;

SET SESSION sql_safe_updates = @old_safe_updates;

-- 4. Show the result
SELECT '08 LOADED ROWS' AS result_table, 'customers' AS final_table, COUNT(*) AS loaded_rows FROM customers
UNION ALL SELECT '08 LOADED ROWS', 'categories', COUNT(*) FROM categories
UNION ALL SELECT '08 LOADED ROWS', 'products', COUNT(*) FROM products
UNION ALL SELECT '08 LOADED ROWS', 'orders', COUNT(*) FROM orders
UNION ALL SELECT '08 LOADED ROWS', 'order_items', COUNT(*) FROM order_items
UNION ALL SELECT '08 LOADED ROWS', 'payments', COUNT(*) FROM payments;
