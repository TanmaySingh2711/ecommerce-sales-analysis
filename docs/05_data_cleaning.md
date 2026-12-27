# Data Cleaning

This document explains how the raw data was cleaned and moved into the final tables. The company is fictional and the data is synthetic.

**Status:** Run and verified in MySQL 8.0.46 on 27 December 2026. All checks in script 09 passed.

---

## 1. Cleaning Flow

```mermaid
flowchart LR
    A[Staging tables<br/>never changed] --> B[Working tables<br/>cleaned here]
    B --> C[Final tables<br/>strict rules]
    B --> D[cleaning_log<br/>every change]
    B --> E[rejected_order_items<br/>rows left out]
```

- **Staging tables (`stg_`)** are the evidence of what the data looked like. They are only read.
- **Working tables (`wrk_`)** hold the copy that is cleaned. They can be deleted and rebuilt at any time.
- **Final tables** accept only valid rows, because of their constraints.
- **`cleaning_log`** has one row per change, with the old value, the new value and the row number in staging.

If the cleaning script meets a value it does not know, such as a new city or date format, it stops with an error. It does not guess.

---

## 2. Problems and Rules

"Rows found" comes from profiling (script 05). "Rows changed" comes from `cleaning_log`. Profiling also ran 15 checks for other problems and found nothing unexpected.

| Problem | Table | Rows found | Rule used | Rows changed | Reason |
|---|---|---:|---|---|---|
| Exact duplicate rows | customers | 30 | Keep the lowest `load_row_id` | 30 removed | The copies add no information |
| Missing city | customers | 40 | Set to `Unknown` and keep the state | 40 fixed | A state can have several cities, so we do not guess |
| Extra spaces in city | customers | 25 | `TRIM` | 25 fixed | Spaces would create separate groups |
| Wrong letter case in city | customers | 25 | Mapping table | 25 fixed | One spelling per city |
| Alternative city name | customers | 40 | Mapping table, old name to current name | 40 fixed | Bangalore and Bengaluru are the same city |
| Exact duplicate rows | orders | 60 | Keep the lowest `load_row_id` | 60 removed | Duplicates would count orders twice |
| Extra spaces in order_status | orders | 80 | `TRIM` | 80 fixed | Delivered orders could be missed |
| Wrong letter case in order_status | orders | 80 | Mapping table | 80 fixed | One spelling per status |
| DD-MM-YYYY date format | orders | 1,000 | Check the pattern, then `STR_TO_DATE` | 1,000 fixed | Dates must be real dates for monthly analysis |
| Order before customer signup | orders, customers | 40 | Set the signup date to the first order date | 40 fixed | A customer must exist before ordering |
| Exact duplicate rows | order_items | 120 | Keep the lowest `load_row_id` | 120 removed | Duplicates would increase revenue |
| Quantity of 0 or below | order_items | 60 | Recalculate from the payment amount | 60 fixed | The payment amount shows the correct line value |
| Discount above line value | order_items | 60 | Recalculate from the payment amount | 60 fixed | The payment amount shows the correct line value |
| Product does not exist | order_items | 40 | Move to `rejected_order_items` | 40 rejected | The real product is unknown |
| Missing payment_method | payments | 90 | Set to `Unknown` | 90 fixed | We do not guess a method |
| Extra spaces in payment_method | payments | 80 | `TRIM` | 80 fixed | Spaces would create separate groups |
| Wrong letter case in payment_method | payments | 80 | Mapping table | 80 fixed | One spelling per method |
| Completed without payment_date | payments | 70 | Use the order date | 70 fixed | An estimate. A Completed payment must have a date |

### How a broken quantity or discount is repaired

The payment shows what the whole order cost. If exactly one line is broken, its correct value can be calculated:

```text
Line net value = payment_amount - net value of the order's other lines
Quantity       = (line net value + discount_amount) / unit_price
Discount       = quantity * unit_price - line net value
```

A repair is accepted only if:

- the order has a payment and exactly one broken line,
- a quantity is a whole number above 0,
- a discount is between 0 and the line value.

Otherwise the line is rejected with a reason. Lines with a missing product still count in the sum, because they were paid for.

---

## 3. Before and After

These are real rows from `cleaning_log`. Square brackets make extra spaces visible.

| Problem | Record | Column | Before | After |
|---|---|---|---|---|
| Extra spaces | Customer 420 | city | `[Pune ]` | `[Pune]` |
| Wrong letter case | Payment 283 | payment_method | `[cASH ON dELIVERY]` | `[Cash on Delivery]` |
| DD-MM-YYYY date format | Order 2 | order_date | `[01-01-2024 07:42:03]` | `[2024-01-01 07:42:03]` |
| Order before signup | Customer 53 | signup_date | `[2024-03-22]` | `[2024-03-12]` |
| Discount above line value | Order item 1 | discount_amount | `[1113.00]` | `[163.60]` |

**The last example, step by step:** order 1 has one line, 1 unit at 818.00. The payment was 654.40. The correct discount is therefore 818.00 - 654.40 = 163.60.

---

## 4. Rejected Rows

40 order lines were rejected, all because their product does not exist (IDs 901 to 905). They are kept in `rejected_order_items`. No quantity or discount repair was uncertain, so none of those lines was rejected.

| Order status | Lines | Value (INR) | Share of all item value |
|---|---:|---:|---:|
| Delivered | 33 | 129,617.15 | 0.23% |
| Cancelled | 4 | 9,576.95 | 0.02% |
| Returned | 3 | 2,761.00 | 0.00% |
| **Total** | **40** | **141,955.10** | **0.26%** |

"All item value" is INR 55,260,955.05. It includes every order status, so it is **not** revenue.

**Effect on later analysis**

- Only the Delivered lines affect revenue. It will be INR 129,617.15 lower than if these lines were kept.
- Average order value is 5,495.18 instead of 5,510.42, a difference of INR 15.24.
- No order lost all of its items, so the number of orders does not change.

### Row counts

| Table | Staging | Duplicates removed | Rejected | Final |
|---|---:|---:|---:|---:|
| customers | 2,030 | 30 | 0 | 2,000 |
| categories | 8 | 0 | 0 | 8 |
| products | 120 | 0 | 0 | 120 |
| orders | 10,060 | 60 | 0 | 10,000 |
| order_items | 21,270 | 120 | 40 | 21,110 |
| payments | 9,800 | 0 | 0 | 9,800 |

---

## 5. Assumptions and Their Effect on Analysis

| Assumption | Effect on later analysis |
|---|---|
| Missing cities are `Unknown` | They appear as their own group in city analysis. Do not report `Unknown` as a real city |
| Missing payment methods are `Unknown` | They appear as their own group in payment analysis |
| The signup date is moved to the first order date | We cannot prove which date was wrong. Do not use these customers to measure the time from signup to first order |
| Missing payment dates use the order date | They are estimates. Revenue uses the order date, so it is not affected |
| Payment amounts are correct | Quantity and discount repairs depend on this. Repaired orders match their payment by design, which is not independent proof |
| Lines with a missing product are left out | Revenue is slightly lower than the payments received. These orders do not match their payment amount |

Pending and Failed payments have no payment date. This is correct, not a problem.

---

## 6. How to Run Everything Again

Run the scripts in this order. All SQL is run in MySQL Workbench.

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
| 9 | `sql/07_clean_data.sql` | Safe to run again |
| 10 | `sql/08_load_final_tables.sql` | Safe to run again. If it fails, run `ROLLBACK;` |
| 11 | `sql/09_verify_clean_data.sql` | Read-only. Every check should say PASS |
