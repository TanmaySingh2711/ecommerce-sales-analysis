# Reuse and Performance

**Status:** Run in MySQL 8.0.46 on 27 December 2026. All 32 checks passed.

> The company is fictional and the data is synthetic.

Scripts: [16_create_views.sql](../sql/16_create_views.sql), [17_create_sales_report_procedure.sql](../sql/17_create_sales_report_procedure.sql), [18_index_performance.sql](../sql/18_index_performance.sql) and [19_verify_reuse_and_performance.sql](../sql/19_verify_reuse_and_performance.sql).

---

## 1. Views

A normal MySQL view is a saved query with a name. It stores the **query, not the data**. It reuses logic, but it does not make a query faster by itself.

| View | One row represents | Used for | Questions it helps answer |
|---|---|---|---|
| vw_delivered_sales | One product line of a delivered order | The single place where revenue is defined | 1, 2, 3, 4, 6, 7, 10 to 15 |
| vw_monthly_sales | One month | Monthly revenue, AOV and growth | 6, 7, 11, 14 |
| vw_category_performance | One category | Sales and the cancellation/return rate | 2, 8 |
| vw_product_performance | One product, including products never sold | Product sales and rank in the category | 3, 9, 12 |
| vw_customer_rfm | One purchasing customer | RFM values, scores and segment | 10, 13, 15 |

| View | Rows |
|---|---:|
| vw_delivered_sales | 17,871 |
| vw_monthly_sales | 24 |
| vw_category_performance | 8 |
| vw_product_performance | 120 |
| vw_customer_rfm | 1,607 |

Question 5 (payment methods) also needs the `payments` table, so no view answers it.

### Choices

- **One definition of revenue.** Only `vw_delivered_sales` calculates it. The other views read it from there.
- **Base tables where needed.** Cancelled orders, unsold products and the RFM snapshot date are not in `vw_delivered_sales`.
- **`SQL SECURITY INVOKER`.** A view runs with the permissions of the person who uses it, not of the person who created it. The scripts contain no `DEFINER` and no username.
- **No rounding inside a view.** Rounding belongs in the query that shows the result.
- **No `ORDER BY` inside a view.** Each report may need a different order, so sorting belongs in the query that uses the view.
- **No email address.** `vw_customer_rfm` shows the name and city only.

### How everything connects

```mermaid
flowchart LR
    orders[(orders)] --> ds[vw_delivered_sales]
    order_items[(order_items)] --> ds
    customers[(customers)] --> ds
    products[(products)] --> ds
    categories[(categories)] --> ds
    ds --> ms[vw_monthly_sales]
    ds --> cp[vw_category_performance]
    ds --> pp[vw_product_performance]
    ds --> rfm[vw_customer_rfm]
    ds --> sp[[sp_sales_report]]
    orders -.->|all statuses| cp
    products -.->|unsold products| pp
    orders -.->|snapshot date| rfm
    categories -.->|name check| sp
```

A solid line is the main source. A dotted line is a base table that is also read directly; only the main ones are shown.

---

## 2. Stored Procedure: sp_sales_report

**Inputs**

| Input | Type | Meaning |
|---|---|---|
| p_start_date | DATE | First day of the period |
| p_end_date | DATE | Last day of the period, included |
| p_category_name | VARCHAR(50) | A category name, or NULL for all categories |

**Outputs**

1. Summary: period, category, delivered orders, purchasing customers, units sold, revenue and revenue per order. A period without sales shows zeros.
2. Top 5 products by revenue. With equal revenue, the lower `product_id` comes first.

With a category, revenue per order counts only the items of that category. It is **not** the full average order value.

**Validation:** the procedure stops with a clear message if a date is NULL, if the start date is after the end date, or if the category does not exist.

**Why not `BETWEEN`:** `order_date` includes a time. A plain date such as `2025-11-30` means midnight at the start of that day, so `BETWEEN` would lose almost every order placed on the last day. The procedure uses `order_date < p_end_date + INTERVAL 1 DAY`.

**Example calls**

```sql
CALL sp_sales_report('2024-01-01', '2025-12-31', NULL);
CALL sp_sales_report('2025-11-01', '2025-11-30', NULL);
CALL sp_sales_report('2025-01-01', '2025-12-31', 'Electronics');
```

**Results of these calls**

| Period | Category | Delivered orders | Purchasing customers | Units sold | Revenue | Revenue per order |
|---|---|---:|---:|---:|---:|---:|
| 2024-01-01 to 2025-12-31 | All categories | 8,504 | 1,607 | 25,420 | 46,731,004.20 | 5,495.18 |
| 2025-11-01 to 2025-11-30 | All categories | 576 | 472 | 1,751 | 3,198,944.40 | 5,553.72 |
| 2025-01-01 to 2025-12-31 | Electronics | 1,095 | 702 | 1,557 | 12,472,409.45 | 11,390.33 |

**Wrong calls that were tested**

| Input | Error message (error code 1644) |
|---|---|
| Reversed dates | Start date must not be after end date. |
| NULL date | Start date and end date are required. |
| Category `Furniture` | Category not found. Use a name from categories, or NULL for all. |

---

## 3. Index Test

**Question:** does an index on `orders (order_status, order_date)` make queries read fewer rows?

### Indexes before the test

| Created by | Indexes |
|---|---|
| Primary key (6) | `PRIMARY` on each of the 6 tables |
| UNIQUE constraint (4) | `uq_customers_email`, `uq_categories_category_name`, `uq_order_items_order_product`, `uq_payments_order_id` |
| Foreign key (3) | `fk_products_categories`, `fk_orders_customers`, `fk_order_items_products` |

There are 5 foreign keys but only 3 foreign key indexes. The UNIQUE constraints already cover `order_items.order_id` and `payments.order_id`. No existing index covered `order_status` or `order_date`, so the new index is not a duplicate.

### Method

- The index is `idx_orders_status_date`. `order_status` comes first because it is compared with `=`, and `order_date` is a range. The matching rows are then next to each other in the index.
- `EXPLAIN` shows the plan and estimated rows. `EXPLAIN ANALYZE` runs the query and shows the actual rows and time.
- Each timed query was run 3 times. The first run is ignored.
- The index was not forced with a hint. MySQL chose it.

### Results

Access type and rows are for the `orders` table. Time is for the whole query (run 2 and run 3).

| Test | Access type before → after | Index used after | Rows read before → after | Time before (ms) | Time after (ms) |
|---|---|---|---|---:|---:|
| 1. November 2025, date range | ALL → range | idx_orders_status_date | 10,000 → 576 | 5.59 and 5.49 | 2.69 and 2.58 |
| 2. November 2025, `DATE_FORMAT` on the column | ALL → ref | idx_orders_status_date, status part only | 10,000 → 8,504 | 6.63 and 6.73 | 5.79 and 6.05 |
| 3. All 24 months | ALL → range | idx_orders_status_date | 10,000 → 8,504 | 37.7 and 41.5 | 48.6 and 41.6 |

Before the index, no index was used on `orders`. The estimated rows were 9,990 in every test. After the index they were 576 for test 1 and 4,995 for tests 2 and 3. The actual number for tests 2 and 3 was 8,504, so an estimate can be far from the truth.

**Fair comparison:** the index was then made `INVISIBLE` and test 1 was repeated on the same data.

| Test 1 | Access type | Rows read | Time (ms) |
|---|---|---:|---:|
| Index visible | range | 576 | 2.69 and 2.58 |
| Index hidden | ALL | 10,000 | 5.52 and 5.49 |

### What the results show

- **Test 1:** MySQL read only the 576 rows it needed. The time fell by about 3 ms, which is roughly half.
- **Test 2:** the index stores `order_date`, not the result of `DATE_FORMAT(order_date, ...)`. MySQL could use only the status part and read 8,504 rows instead of 576. A date range is the better way to filter a month.
- **Test 3:** the time did not improve. 8,504 of 10,000 orders are Delivered, so almost everything must be read anyway.

The index holds every `orders` column these queries need, including the primary key. MySQL therefore did not have to read the table itself. This is called a **covering index**.

### Decision: keep the index

Test 1 reads 576 rows instead of 10,000, and MySQL chose the index without a hint. `sp_sales_report` filters by status and date range in the same way, although its own plan was not measured.

**This is not a large speed-up in practice.** The saving is about 3 ms on a small table. **The cost** is extra storage and slightly slower inserts, updates and deletes. This cost was not measured.

---

## 4. Verification

[Script 19](../sql/19_verify_reuse_and_performance.sql) ran 32 checks. All passed.

| Area | Checks | What was proved |
|---|---|---|
| Views and procedure | 1 and 2 | All 5 views and the procedure exist with `SQL SECURITY INVOKER` |
| vw_delivered_sales | 3 to 6 | Revenue is 46,731,004.20 from 8,504 orders, the same as a direct calculation from the base tables |
| vw_monthly_sales | 7 and 8 | 24 rows, and revenue adds up to the total |
| vw_category_performance | 9 to 11 | 8 rows, revenue adds up, and cancelled or returned orders match question 8 |
| vw_product_performance | 12 to 15 | 120 rows, revenue adds up, and 5 products were never ordered |
| vw_customer_rfm | 16 to 23 | 1,607 different customers, and every segment has the same size as in question 15 |
| Privacy | 24 | No view has an email column |
| Table data | 25 to 30 | Row counts of the 6 final tables are unchanged |
| Index | 31 and 32 | The index is kept and visible, and no table has two identical indexes |

---

## 5. How to Run the Full Project Again

`setup.bat` or `setup.sh` runs all SQL scripts in this order with one command, see the [README](../README.md#how-to-run). To run them by hand, use MySQL Workbench:

| Step | Script | Notes |
|---|---|---|
| 1 | `scripts/generate_data.py` | Only needed if the CSV files are missing |
| 2 | `sql/00_create_database.sql` | |
| 3 | `sql/01_create_tables.sql` | Once only |
| 4 | `sql/02_create_staging_tables.sql` | |
| 5 | Local copy of `sql/03_load_staging_data.sql` | See [04_data_loading.md](04_data_loading.md) |
| 6 | `sql/04_verify_load.sql` | Its result 5 passes only while the final tables are empty |
| 7 | `sql/05_profile_staging_data.sql` | Read-only |
| 8 | `sql/06_update_payment_method_rule.sql` | Once only. It stops if `payments` has rows |
| 9 | `sql/07_clean_data.sql` | |
| 10 | `sql/08_load_final_tables.sql` | If it fails, run `ROLLBACK;` |
| 11 | `sql/09_verify_clean_data.sql` | Every check should say PASS |
| 12 | `sql/10_basic_analysis.sql` and `sql/11_intermediate_analysis.sql` | Questions 1 to 10 |
| 13 | `sql/12_verify_analysis.sql` | Every check should say PASS |
| 14 | `sql/13_advanced_sales_analysis.sql` and `sql/14_customer_analysis.sql` | Questions 11 to 15 |
| 15 | `sql/15_verify_advanced_analysis.sql` | Every check should say PASS |
| 16 | `sql/16_create_views.sql` | Safe to run again |
| 17 | `sql/17_create_sales_report_procedure.sql` | Needs the views |
| 18 | `sql/18_index_performance.sql` | One part at a time |
| 19 | `sql/19_verify_reuse_and_performance.sql` | Every check should say PASS |
