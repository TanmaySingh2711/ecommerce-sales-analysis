-- E-commerce Sales Analysis (fictional company)
-- 02_create_staging_tables.sql: creates the 6 staging tables.
-- Safe to run more than once. It does not delete anything.
--
-- Staging tables hold an exact copy of the raw CSV files, including the mistakes.
-- Why they accept messy data:
--   * Every CSV column is VARCHAR(255) NULL, so a bad date or number can still be
--     loaded, counted and corrected later.
--   * There are no FOREIGN KEY, UNIQUE or CHECK rules, so no row is rejected.
--   * load_row_id numbers the rows. It is the only way to tell exact duplicates apart.
-- The strict final tables are filled from here after cleaning (Objective 5).

USE ecommerce_sales;

-- 1. Raw copy of customers.csv
CREATE TABLE IF NOT EXISTS stg_customers (
    load_row_id  INT UNSIGNED  NOT NULL AUTO_INCREMENT PRIMARY KEY,
    customer_id  VARCHAR(255)  NULL,
    first_name   VARCHAR(255)  NULL,
    last_name    VARCHAR(255)  NULL,
    email        VARCHAR(255)  NULL,
    city         VARCHAR(255)  NULL,
    state        VARCHAR(255)  NULL,
    signup_date  VARCHAR(255)  NULL
) ENGINE = InnoDB
  DEFAULT CHARACTER SET = utf8mb4
  COLLATE = utf8mb4_0900_ai_ci;

-- 2. Raw copy of categories.csv
CREATE TABLE IF NOT EXISTS stg_categories (
    load_row_id    INT UNSIGNED  NOT NULL AUTO_INCREMENT PRIMARY KEY,
    category_id    VARCHAR(255)  NULL,
    category_name  VARCHAR(255)  NULL
) ENGINE = InnoDB
  DEFAULT CHARACTER SET = utf8mb4
  COLLATE = utf8mb4_0900_ai_ci;

-- 3. Raw copy of products.csv
CREATE TABLE IF NOT EXISTS stg_products (
    load_row_id   INT UNSIGNED  NOT NULL AUTO_INCREMENT PRIMARY KEY,
    product_id    VARCHAR(255)  NULL,
    category_id   VARCHAR(255)  NULL,
    product_name  VARCHAR(255)  NULL,
    list_price    VARCHAR(255)  NULL
) ENGINE = InnoDB
  DEFAULT CHARACTER SET = utf8mb4
  COLLATE = utf8mb4_0900_ai_ci;

-- 4. Raw copy of orders.csv
-- order_date contains two text formats, so it cannot be DATETIME yet.
CREATE TABLE IF NOT EXISTS stg_orders (
    load_row_id   INT UNSIGNED  NOT NULL AUTO_INCREMENT PRIMARY KEY,
    order_id      VARCHAR(255)  NULL,
    customer_id   VARCHAR(255)  NULL,
    order_date    VARCHAR(255)  NULL,
    order_status  VARCHAR(255)  NULL
) ENGINE = InnoDB
  DEFAULT CHARACTER SET = utf8mb4
  COLLATE = utf8mb4_0900_ai_ci;

-- 5. Raw copy of order_items.csv
-- quantity contains negative values, which SMALLINT UNSIGNED would not accept.
CREATE TABLE IF NOT EXISTS stg_order_items (
    load_row_id      INT UNSIGNED  NOT NULL AUTO_INCREMENT PRIMARY KEY,
    order_item_id    VARCHAR(255)  NULL,
    order_id         VARCHAR(255)  NULL,
    product_id       VARCHAR(255)  NULL,
    quantity         VARCHAR(255)  NULL,
    unit_price       VARCHAR(255)  NULL,
    discount_amount  VARCHAR(255)  NULL
) ENGINE = InnoDB
  DEFAULT CHARACTER SET = utf8mb4
  COLLATE = utf8mb4_0900_ai_ci;

-- 6. Raw copy of payments.csv
CREATE TABLE IF NOT EXISTS stg_payments (
    load_row_id     INT UNSIGNED  NOT NULL AUTO_INCREMENT PRIMARY KEY,
    payment_id      VARCHAR(255)  NULL,
    order_id        VARCHAR(255)  NULL,
    payment_method  VARCHAR(255)  NULL,
    payment_status  VARCHAR(255)  NULL,
    payment_date    VARCHAR(255)  NULL,
    payment_amount  VARCHAR(255)  NULL
) ENGINE = InnoDB
  DEFAULT CHARACTER SET = utf8mb4
  COLLATE = utf8mb4_0900_ai_ci;

-- 7. Check the result: 6 table names are expected
SHOW TABLES LIKE 'stg\_%';
