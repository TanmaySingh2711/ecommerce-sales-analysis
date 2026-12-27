-- E-commerce Sales Analysis (fictional company)
-- 06_update_payment_method_rule.sql: allows 'Unknown' as a payment method.
-- Run this once, before cleaning.
--
-- Why: 90 payments have no payment method. We do not guess a method, and the
-- column does not allow NULL. 'Unknown' keeps the payment and shows honestly
-- that the method is missing.
-- 01_create_tables.sql keeps the original rule. This script records the later change.

USE ecommerce_sales;

-- 1. Stop if the payments table is not empty.
-- The CHECK accepts only 0. Any other number causes an error, and Workbench stops.
-- A temporary table disappears when the connection closes.
DROP TEMPORARY TABLE IF EXISTS tmp_payments_check;

CREATE TEMPORARY TABLE tmp_payments_check (
    payment_rows  INT  NOT NULL,
    CONSTRAINT chk_payments_table_must_be_empty CHECK (payment_rows = 0)
);

INSERT INTO tmp_payments_check (payment_rows)
SELECT COUNT(*) FROM payments;

-- 2. Replace the rule, keeping the same name
ALTER TABLE payments
    DROP CHECK chk_payments_payment_method;

ALTER TABLE payments
    ADD CONSTRAINT chk_payments_payment_method
        CHECK (payment_method IN ('UPI', 'Credit Card', 'Debit Card', 'Net Banking', 'Cash on Delivery', 'Unknown'));

DROP TEMPORARY TABLE tmp_payments_check;

-- 3. Show the new rule. It should contain Unknown.
SELECT
    CONSTRAINT_NAME AS constraint_name,
    CHECK_CLAUSE    AS new_rule
FROM information_schema.CHECK_CONSTRAINTS
WHERE CONSTRAINT_SCHEMA = 'ecommerce_sales'
  AND CONSTRAINT_NAME = 'chk_payments_payment_method';
