-- E-commerce Sales Analysis (fictional company, synthetic data)
-- 18_index_performance.sql: tests whether one index helps.
-- RUN IT ONE PART AT A TIME, in the order A, B, C, D, E. The order matters.
--   Select all lines of one part, then press Ctrl+Shift+Enter.
-- No table data is changed. ANALYZE TABLE only refreshes the row estimates.
--
-- What an index is: a sorted copy of some columns that points to the rows.
--   MySQL can go straight to the matching rows instead of reading the whole table.
-- What it costs: extra storage, and slower INSERT, UPDATE and DELETE, because the
--   index must be updated too.
--
-- Candidate: idx_orders_status_date on orders (order_status, order_date).
-- Why order_status comes first: it is compared with =, and order_date with a range.
--   All Delivered entries are then together and sorted by date, so MySQL reads one
--   continuous block. With order_date first, it would have to read every status
--   in the date range.
--
-- Three test queries. They use the same revenue definition as vw_delivered_sales,
--   but read only the two tables they need. The view would add three more joins
--   to every plan.
--   Test 1: one month with a date range. The index should help most here.
--   Test 2: the same month with DATE_FORMAT(order_date, ...). The index stores
--           order_date, not the result of the function, so MySQL cannot use it for
--           the date part. It may still use it for order_status.
--   Test 3: all 24 months. Most orders are Delivered, so the index may not help.
--
-- EXPLAIN shows the plan and the estimated rows. It does not run the query.
-- EXPLAIN ANALYZE runs the query and shows the actual rows and time.
-- We do not force the index with a hint. MySQL decides.

USE ecommerce_sales;

-- ===============================================================
-- PART A: which indexes exist now?   2 results
-- ===============================================================
-- Result 1: one row = one index. 13 rows are expected.
-- A foreign key needs an index on its column. MySQL creates one only if no suitable
--   index exists. order_items.order_id and payments.order_id are already covered by
--   their UNIQUE constraints, so they have no separate foreign key index.
SELECT
    TABLE_NAME AS table_name,
    INDEX_NAME AS index_name,
    GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX SEPARATOR ', ') AS indexed_columns,
    CASE
        WHEN INDEX_NAME = 'PRIMARY' THEN 'Primary key'
        WHEN MAX(NON_UNIQUE) = 0 THEN 'UNIQUE constraint'
        WHEN LEFT(INDEX_NAME, 3) = 'fk_' THEN 'Foreign key'
        ELSE 'Added for performance'
    END AS created_by
FROM information_schema.STATISTICS
WHERE TABLE_SCHEMA = 'ecommerce_sales'
  AND TABLE_NAME IN ('customers', 'categories', 'products', 'orders', 'order_items', 'payments')
GROUP BY TABLE_NAME, INDEX_NAME
ORDER BY TABLE_NAME, INDEX_NAME;

-- Result 2: does the test index already exist? It must be 0 before Part B.
-- MySQL has no CREATE INDEX IF NOT EXISTS. If the result is 1, remove the index first,
--   so that Part B really shows the plan without it:
--   DROP INDEX idx_orders_status_date ON orders;
SELECT COUNT(DISTINCT INDEX_NAME) AS test_index_exists
FROM information_schema.STATISTICS
WHERE TABLE_SCHEMA = 'ecommerce_sales'
  AND TABLE_NAME = 'orders'
  AND INDEX_NAME = 'idx_orders_status_date';

-- ===============================================================
-- PART B: BEFORE the index   13 results
-- ===============================================================
ANALYZE TABLE orders, order_items;

-- Test 1: November 2025 with a proper date range
EXPLAIN
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND o.order_date >= '2025-11-01' AND o.order_date < '2025-12-01';

-- Test 1, run 1 (ignore: it may include loading data into memory)
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND o.order_date >= '2025-11-01' AND o.order_date < '2025-12-01';

-- Test 1, run 2
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND o.order_date >= '2025-11-01' AND o.order_date < '2025-12-01';

-- Test 1, run 3
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND o.order_date >= '2025-11-01' AND o.order_date < '2025-12-01';

-- Test 2: the same month, but with a function on the column
EXPLAIN
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND DATE_FORMAT(o.order_date, '%Y-%m') = '2025-11';

-- Test 2, run 1 (ignore: it may include loading data into memory)
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND DATE_FORMAT(o.order_date, '%Y-%m') = '2025-11';

-- Test 2, run 2
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND DATE_FORMAT(o.order_date, '%Y-%m') = '2025-11';

-- Test 2, run 3
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND DATE_FORMAT(o.order_date, '%Y-%m') = '2025-11';

-- Test 3: all 24 months
EXPLAIN
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND o.order_date >= '2024-01-01' AND o.order_date < '2026-01-01';

-- Test 3, run 1 (ignore: it may include loading data into memory)
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND o.order_date >= '2024-01-01' AND o.order_date < '2026-01-01';

-- Test 3, run 2
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND o.order_date >= '2024-01-01' AND o.order_date < '2026-01-01';

-- Test 3, run 3
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND o.order_date >= '2024-01-01' AND o.order_date < '2026-01-01';

-- ===============================================================
-- PART C: AFTER the index   13 results
-- Error 1061 (Duplicate key name) means that the index already exists.
-- ===============================================================
CREATE INDEX idx_orders_status_date ON orders (order_status, order_date);

ANALYZE TABLE orders;

-- Test 1: November 2025 with a proper date range
EXPLAIN
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND o.order_date >= '2025-11-01' AND o.order_date < '2025-12-01';

-- Test 1, run 1 (ignore: it may include loading data into memory)
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND o.order_date >= '2025-11-01' AND o.order_date < '2025-12-01';

-- Test 1, run 2
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND o.order_date >= '2025-11-01' AND o.order_date < '2025-12-01';

-- Test 1, run 3
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND o.order_date >= '2025-11-01' AND o.order_date < '2025-12-01';

-- Test 2: the same month, but with a function on the column
EXPLAIN
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND DATE_FORMAT(o.order_date, '%Y-%m') = '2025-11';

-- Test 2, run 1 (ignore: it may include loading data into memory)
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND DATE_FORMAT(o.order_date, '%Y-%m') = '2025-11';

-- Test 2, run 2
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND DATE_FORMAT(o.order_date, '%Y-%m') = '2025-11';

-- Test 2, run 3
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND DATE_FORMAT(o.order_date, '%Y-%m') = '2025-11';

-- Test 3: all 24 months
EXPLAIN
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND o.order_date >= '2024-01-01' AND o.order_date < '2026-01-01';

-- Test 3, run 1 (ignore: it may include loading data into memory)
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND o.order_date >= '2024-01-01' AND o.order_date < '2026-01-01';

-- Test 3, run 2
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND o.order_date >= '2024-01-01' AND o.order_date < '2026-01-01';

-- Test 3, run 3
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND o.order_date >= '2024-01-01' AND o.order_date < '2026-01-01';

-- ===============================================================
-- PART D: the same data, with the index hidden   5 results
-- An INVISIBLE index still exists and is still updated, but MySQL does not use it
--   for queries. This is a fair comparison, because nothing else changes.
-- ===============================================================
ALTER TABLE orders ALTER INDEX idx_orders_status_date INVISIBLE;

-- Test 1: November 2025 with a proper date range, index hidden
EXPLAIN
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND o.order_date >= '2025-11-01' AND o.order_date < '2025-12-01';

-- Test 1, run 1 (ignore: it may include loading data into memory)
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND o.order_date >= '2025-11-01' AND o.order_date < '2025-12-01';

-- Test 1, run 2
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND o.order_date >= '2025-11-01' AND o.order_date < '2025-12-01';

-- Test 1, run 3
EXPLAIN ANALYZE
SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
FROM orders AS o
INNER JOIN order_items AS i ON i.order_id = o.order_id
WHERE o.order_status = 'Delivered'
  AND o.order_date >= '2025-11-01' AND o.order_date < '2025-12-01';

ALTER TABLE orders ALTER INDEX idx_orders_status_date VISIBLE;

-- The last result must show YES
SELECT DISTINCT INDEX_NAME AS index_name, IS_VISIBLE AS is_visible
FROM information_schema.STATISTICS
WHERE TABLE_SCHEMA = 'ecommerce_sales'
  AND TABLE_NAME = 'orders'
  AND INDEX_NAME = 'idx_orders_status_date';

-- ===============================================================
-- PART E: decision
-- Keep the index if, in Part C, Test 1 uses idx_orders_status_date and reads clearly
--   fewer rows from orders than in Part B. Small time differences are not a reason.
-- To keep it, do nothing.
-- To drop it, run the next line without the two dashes, and set @index_decision
--   to 'DROP' in script 19.
-- DROP INDEX idx_orders_status_date ON orders;
-- ===============================================================
