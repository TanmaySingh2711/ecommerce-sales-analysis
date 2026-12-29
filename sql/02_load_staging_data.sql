-- E-commerce Sales Analysis (fictional company)
-- 02_load_staging_data.sql: loads the 6 raw CSV files into the staging tables.
-- Run 01_create_tables.sql first.
--
-- Before running:
--   * LOAD DATA needs a fixed path. Replace C:/path/to/ with your own folder,
--     and use forward slashes. Save your copy as sql/local_load.sql, which git ignores.
--   * local_infile must be allowed on the server and in the Workbench connection.
--     See docs/03_data_loading.md.
--
-- Each staging table is emptied first, so running this again does not double the data.
-- TRUNCATE is used only on stg_ tables, never on the final tables.
-- Each file is loaded as it is. An empty CSV field arrives as an empty string ('').

USE ecommerce_sales;

-- 1. customers
TRUNCATE TABLE stg_customers;

LOAD DATA LOCAL INFILE 'C:/path/to/ecommerce-sales-analysis/data/customers.csv'
INTO TABLE stg_customers
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(customer_id, first_name, last_name, email, city, state, signup_date);

SHOW WARNINGS;

-- 2. categories
TRUNCATE TABLE stg_categories;

LOAD DATA LOCAL INFILE 'C:/path/to/ecommerce-sales-analysis/data/categories.csv'
INTO TABLE stg_categories
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(category_id, category_name);

SHOW WARNINGS;

-- 3. products
TRUNCATE TABLE stg_products;

LOAD DATA LOCAL INFILE 'C:/path/to/ecommerce-sales-analysis/data/products.csv'
INTO TABLE stg_products
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(product_id, category_id, product_name, list_price);

SHOW WARNINGS;

-- 4. orders
TRUNCATE TABLE stg_orders;

LOAD DATA LOCAL INFILE 'C:/path/to/ecommerce-sales-analysis/data/orders.csv'
INTO TABLE stg_orders
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(order_id, customer_id, order_date, order_status);

SHOW WARNINGS;

-- 5. order_items
TRUNCATE TABLE stg_order_items;

LOAD DATA LOCAL INFILE 'C:/path/to/ecommerce-sales-analysis/data/order_items.csv'
INTO TABLE stg_order_items
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(order_item_id, order_id, product_id, quantity, unit_price, discount_amount);

SHOW WARNINGS;

-- 6. payments
TRUNCATE TABLE stg_payments;

LOAD DATA LOCAL INFILE 'C:/path/to/ecommerce-sales-analysis/data/payments.csv'
INTO TABLE stg_payments
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(payment_id, order_id, payment_method, payment_status, payment_date, payment_amount);

SHOW WARNINGS;
