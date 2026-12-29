-- E-commerce Sales Analysis (fictional company)
-- 01_create_tables.sql: creates the database, the 6 final tables and the 6 staging tables.
-- Run it once. If a final table already exists, the script stops and changes nothing in it.
--
-- Parent tables come before the tables that reference them.
-- AUTO_INCREMENT creates an ID only when none is supplied, so CSV files can keep their own IDs.
-- MySQL always names a primary key PRIMARY, so primary keys have no custom name here.
-- InnoDB creates an index for a foreign key if no suitable index exists.

CREATE DATABASE IF NOT EXISTS ecommerce_sales
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_0900_ai_ci;

USE ecommerce_sales;

-- ===============================================================
-- PART A: final tables with strict rules
-- ===============================================================

-- 1. customers: one row per registered customer
CREATE TABLE customers (
    customer_id  INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    first_name   VARCHAR(50)   NOT NULL,
    last_name    VARCHAR(50)   NOT NULL,
    email        VARCHAR(254)  NOT NULL,
    city         VARCHAR(50)   NOT NULL,
    state        VARCHAR(50)   NOT NULL,
    signup_date  DATE          NOT NULL,

    PRIMARY KEY (customer_id),
    CONSTRAINT uq_customers_email UNIQUE (email)
) ENGINE = InnoDB
  DEFAULT CHARACTER SET = utf8mb4
  COLLATE = utf8mb4_0900_ai_ci;

-- 2. categories: one row per product category
CREATE TABLE categories (
    category_id    INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    category_name  VARCHAR(50)   NOT NULL,

    PRIMARY KEY (category_id),
    CONSTRAINT uq_categories_category_name UNIQUE (category_name)
) ENGINE = InnoDB
  DEFAULT CHARACTER SET = utf8mb4
  COLLATE = utf8mb4_0900_ai_ci;

-- 3. products: one row per product
CREATE TABLE products (
    product_id    INT UNSIGNED   NOT NULL AUTO_INCREMENT,
    category_id   INT UNSIGNED   NOT NULL,
    product_name  VARCHAR(150)   NOT NULL,
    list_price    DECIMAL(10,2)  NOT NULL,  -- current catalogue price, INR

    PRIMARY KEY (product_id),
    CONSTRAINT fk_products_categories
        FOREIGN KEY (category_id) REFERENCES categories (category_id)
        ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT chk_products_list_price CHECK (list_price > 0)
) ENGINE = InnoDB
  DEFAULT CHARACTER SET = utf8mb4
  COLLATE = utf8mb4_0900_ai_ci;

-- 4. orders: one row per order
CREATE TABLE orders (
    order_id      INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    customer_id   INT UNSIGNED  NOT NULL,
    order_date    DATETIME      NOT NULL,
    order_status  VARCHAR(20)   NOT NULL,

    PRIMARY KEY (order_id),
    CONSTRAINT fk_orders_customers
        FOREIGN KEY (customer_id) REFERENCES customers (customer_id)
        ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT chk_orders_order_status
        CHECK (order_status IN ('Placed', 'Shipped', 'Delivered', 'Cancelled', 'Returned'))
) ENGINE = InnoDB
  DEFAULT CHARACTER SET = utf8mb4
  COLLATE = utf8mb4_0900_ai_ci;

-- 5. order_items: one row per product within an order
-- Line revenue = quantity * unit_price - discount_amount
CREATE TABLE order_items (
    order_item_id    INT UNSIGNED       NOT NULL AUTO_INCREMENT,
    order_id         INT UNSIGNED       NOT NULL,
    product_id       INT UNSIGNED       NOT NULL,
    quantity         SMALLINT UNSIGNED  NOT NULL,
    unit_price       DECIMAL(10,2)      NOT NULL,            -- price when ordered, INR
    discount_amount  DECIMAL(10,2)      NOT NULL DEFAULT 0,  -- for the whole line, INR

    PRIMARY KEY (order_item_id),
    CONSTRAINT uq_order_items_order_product UNIQUE (order_id, product_id),
    CONSTRAINT fk_order_items_orders
        FOREIGN KEY (order_id) REFERENCES orders (order_id)
        ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_order_items_products
        FOREIGN KEY (product_id) REFERENCES products (product_id)
        ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT chk_order_items_quantity CHECK (quantity > 0),
    CONSTRAINT chk_order_items_unit_price CHECK (unit_price > 0),
    CONSTRAINT chk_order_items_discount_amount
        CHECK (discount_amount >= 0 AND discount_amount <= quantity * unit_price)
) ENGINE = InnoDB
  DEFAULT CHARACTER SET = utf8mb4
  COLLATE = utf8mb4_0900_ai_ci;

-- 6. payments: at most one row per order
-- payment_amount is not a source of revenue. Use order_items for revenue.
CREATE TABLE payments (
    payment_id      INT UNSIGNED   NOT NULL AUTO_INCREMENT,
    order_id        INT UNSIGNED   NOT NULL,
    payment_method  VARCHAR(20)    NOT NULL,
    payment_status  VARCHAR(20)    NOT NULL,
    payment_date    DATETIME       NULL,      -- NULL when no payment was completed
    payment_amount  DECIMAL(10,2)  NOT NULL,  -- INR

    PRIMARY KEY (payment_id),
    CONSTRAINT uq_payments_order_id UNIQUE (order_id),
    CONSTRAINT fk_payments_orders
        FOREIGN KEY (order_id) REFERENCES orders (order_id)
        ON DELETE RESTRICT ON UPDATE RESTRICT,
    -- 'Unknown' is for payments without a recorded method. We do not guess one.
    CONSTRAINT chk_payments_payment_method
        CHECK (payment_method IN ('UPI', 'Credit Card', 'Debit Card', 'Net Banking', 'Cash on Delivery', 'Unknown')),
    CONSTRAINT chk_payments_payment_status
        CHECK (payment_status IN ('Pending', 'Completed', 'Failed', 'Refunded')),
    CONSTRAINT chk_payments_payment_amount CHECK (payment_amount >= 0),
    -- A payment date is stored only when the payment was completed
    CONSTRAINT chk_payments_payment_date
        CHECK (
            (payment_status IN ('Completed', 'Refunded') AND payment_date IS NOT NULL)
            OR (payment_status IN ('Pending', 'Failed') AND payment_date IS NULL)
        )
) ENGINE = InnoDB
  DEFAULT CHARACTER SET = utf8mb4
  COLLATE = utf8mb4_0900_ai_ci;

-- ===============================================================
-- PART B: staging tables, an exact copy of the raw CSV files with their mistakes
-- Why they accept messy data:
--   * Every CSV column is VARCHAR(255) NULL, so a bad date or number can still be
--     loaded, counted and corrected later.
--   * There are no FOREIGN KEY, UNIQUE or CHECK rules, so no row is rejected.
--   * load_row_id numbers the rows. It is the only way to tell exact duplicates apart.
-- ===============================================================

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

-- Result: 12 table names are expected
SHOW TABLES;
