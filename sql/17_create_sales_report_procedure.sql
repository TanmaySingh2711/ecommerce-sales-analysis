-- E-commerce Sales Analysis (fictional company, synthetic data)
-- 17_create_sales_report_procedure.sql: creates sp_sales_report.
-- Run 16_create_views.sql first. Safe to run again. It returns 1 result.
--
-- sp_sales_report(p_start_date, p_end_date, p_category_name) returns 2 results:
--   1. Summary: one row for the period and category
--   2. Top 5 products by revenue. With equal revenue, the lower product_id comes first.
-- p_end_date is included. A NULL category means all categories.
-- A period without sales returns zeros in result 1 and no rows in result 2.
-- The procedure only reads data.
--
-- Why DELIMITER is needed: a semicolon normally ends a statement. The procedure
--   contains many semicolons, so the client would send only the first part.
--   Changing the delimiter to $$ keeps the whole procedure together.
--   DELIMITER is a command for the client (Workbench), not for the MySQL server.
--
-- Why the dates are not compared with BETWEEN: order_date has a time. A plain date
--   such as 2025-11-30 means 2025-11-30 00:00:00, so BETWEEN would lose almost every
--   order placed on the last day. "Before the next day" keeps the whole last day.

USE ecommerce_sales;

DROP PROCEDURE IF EXISTS sp_sales_report;

DELIMITER $$

CREATE PROCEDURE sp_sales_report (
    IN p_start_date     DATE,
    IN p_end_date       DATE,
    IN p_category_name  VARCHAR(50)
)
READS SQL DATA
SQL SECURITY INVOKER
BEGIN
    -- 1. Check the inputs. SIGNAL stops the procedure and shows our own message.
    --    SQLSTATE 45000 means an error defined by the user.
    IF p_start_date IS NULL OR p_end_date IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Start date and end date are required.';
    END IF;

    IF p_start_date > p_end_date THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Start date must not be after end date.';
    END IF;

    IF p_category_name IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM categories WHERE category_name = p_category_name) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Category not found. Use a name from categories, or NULL for all.';
    END IF;

    -- 2. Summary. There is no GROUP BY, so it always returns one row.
    --    COALESCE shows 0 when there are no sales. NULLIF prevents division by zero.
    --    With a category, revenue_per_order counts only the items of that category,
    --    so it is not the full average order value (AOV).
    SELECT
        p_start_date AS start_date,
        p_end_date AS end_date,
        COALESCE(p_category_name, 'All categories') AS category,
        COUNT(DISTINCT order_id) AS delivered_orders,
        COUNT(DISTINCT customer_id) AS purchasing_customers,
        COALESCE(SUM(quantity), 0) AS units_sold,
        COALESCE(ROUND(SUM(line_revenue), 2), 0) AS revenue,
        COALESCE(ROUND(SUM(line_revenue) / NULLIF(COUNT(DISTINCT order_id), 0), 2), 0) AS revenue_per_order
    FROM vw_delivered_sales
    WHERE order_date >= p_start_date
      AND order_date < p_end_date + INTERVAL 1 DAY
      AND (p_category_name IS NULL OR category_name = p_category_name);

    -- 3. Top 5 products
    SELECT
        product_id,
        product_name,
        category_name,
        SUM(quantity) AS units_sold,
        ROUND(SUM(line_revenue), 2) AS revenue
    FROM vw_delivered_sales
    WHERE order_date >= p_start_date
      AND order_date < p_end_date + INTERVAL 1 DAY
      AND (p_category_name IS NULL OR category_name = p_category_name)
    GROUP BY product_id, product_name, category_name
    ORDER BY SUM(line_revenue) DESC, product_id
    LIMIT 5;
END$$

DELIMITER ;

-- Result: the procedure exists and uses the permissions of the caller
SELECT
    ROUTINE_NAME AS procedure_name,
    SECURITY_TYPE AS security_type,
    SQL_DATA_ACCESS AS data_access
FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA = 'ecommerce_sales'
  AND ROUTINE_NAME = 'sp_sales_report';

-- Example calls. Copy a line into a new tab without the two dashes.
-- Full period:
--   CALL sp_sales_report('2024-01-01', '2025-12-31', NULL);
-- November 2025:
--   CALL sp_sales_report('2025-11-01', '2025-11-30', NULL);
-- One category for 2025:
--   CALL sp_sales_report('2025-01-01', '2025-12-31', 'Electronics');

-- Wrong calls. Run them one at a time. Each must show an error.
-- Reversed dates:
--   CALL sp_sales_report('2025-12-31', '2025-01-01', NULL);
-- NULL date:
--   CALL sp_sales_report(NULL, '2025-12-31', NULL);
-- Category that does not exist:
--   CALL sp_sales_report('2025-01-01', '2025-12-31', 'Furniture');
