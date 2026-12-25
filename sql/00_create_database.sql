-- E-commerce Sales Analysis (fictional company)
-- 00_create_database.sql: creates the empty project database.
-- Safe to run more than once. It does not delete anything.

-- 1. Create the database only if it does not already exist
CREATE DATABASE IF NOT EXISTS ecommerce_sales
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_0900_ai_ci;

-- 2. Make it the active database for the statements that follow
USE ecommerce_sales;

-- 3. Check the result
SELECT
    DATABASE()               AS current_database,
    @@character_set_database AS character_set,
    @@collation_database     AS collation_name,
    VERSION()                AS mysql_version;
