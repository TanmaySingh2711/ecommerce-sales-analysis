# Database Design

This document explains the design of the `ecommerce_sales` database (MySQL 8.0). The company is fictional, and all customer data is synthetic.

---

## 1. Tables and Relationships

### Tables

Question numbers refer to the 15 business questions in [01_project_definition.md](01_project_definition.md).

| Table | Purpose | One row represents | Business questions it supports |
|---|---|---|---|
| customers | Stores who the customers are and where they live | One registered customer | 4, 10, 15 |
| categories | Stores the list of product categories | One product category | 2, 8, 12 |
| products | Stores the product catalogue | One product | 2, 3, 8, 9, 12 |
| orders | Records who ordered, when, and the order's current status | One order placed by one customer | All 15 |
| order_items | Records what was bought in each order, how many and at what price | One product within one order | All 15 |
| payments | Records how an order was paid for | One payment record for one order | 5 |

### Relationships

| Relationship | Type |
|---|---|
| One customer can have many orders. Each order belongs to one customer. | One-to-many |
| One category has many products. Each product belongs to one category. | One-to-many |
| One order has many order items. Each order item belongs to one order. | One-to-many |
| One product can appear in many order items. Each order item refers to one product. | One-to-many |
| One order has at most one payment record. Each payment record belongs to one order. | One-to-zero-or-one |

The single payment record is a project simplification. A real store may record several payments for one order, such as a failed attempt followed by a successful one.

### Why `order_items` is needed

One order can contain many products, and one product can appear in many orders. This is a **many-to-many** relationship, which two tables cannot store cleanly on their own.

`order_items` sits between them and turns it into two one-to-many relationships:

```text
orders  1 ── many  order_items  many ── 1  products
```

It also holds facts that belong to the combination of an order and a product: the quantity, the price paid and the discount. These do not belong to the order alone or the product alone.

### Normalisation

Normalisation means organising data so that each fact is stored in the right place, without unnecessary repetition.

| Normal form | Rule in simple words | Without it | In this design |
|---|---|---|---|
| 1NF | Each cell holds one value, with no lists or repeating columns | An order stores `Phone, Charger` in one column | Each product in an order has its own row in `order_items` |
| 2NF | 1NF, and every non-key column depends on the whole key, not part of it | A table with the key (order, product) also stores the product name, which depends only on the product | The product name is stored once, in `products` |
| 3NF | 2NF, and non-key columns do not depend on other non-key columns | `products` stores the category name next to the category ID, so renaming a category means updating many rows | The category name is stored once, in `categories` |

**One practical choice:** city and state are both kept in `customers`. A separate locations table would reduce repeated text, but it would add a join with little benefit for this project. City names can also repeat across states, so a city name alone does not always identify its state.

### Known limits of this structure

- Foreign keys cannot force every order to have at least one item. A query in [09_verify_clean_data.sql](../sql/09_verify_clean_data.sql) checked this and found no order without items.
- An order may have no payment record. Payment analysis must check for these orders so that they are not silently left out.
- Only the current order status is stored, not its history. The database cannot show when an order was shipped, delivered or returned.

---

## 2. Columns and Data Types

### Data dictionary

PK = primary key, FK = foreign key, UQ = unique. Example values are made up to show the format. They are not project data.

#### customers

| Column | Data type | NULL allowed? | Key | Description | Example |
|---|---|---|---|---|---|
| customer_id | INT UNSIGNED | No | PK | Unique ID of the customer | 101 |
| first_name | VARCHAR(50) | No | | First name (synthetic) | Asha |
| last_name | VARCHAR(50) | No | | Last name (synthetic) | Verma |
| email | VARCHAR(254) | No | UQ | Email address (synthetic) | asha.verma@example.com |
| city | VARCHAR(50) | No | | City in the customer's record | Pune |
| state | VARCHAR(50) | No | | State or union territory | Maharashtra |
| signup_date | DATE | No | | Date the customer registered | 2025-01-15 |

#### categories

| Column | Data type | NULL allowed? | Key | Description | Example |
|---|---|---|---|---|---|
| category_id | INT UNSIGNED | No | PK | Unique ID of the category | 3 |
| category_name | VARCHAR(50) | No | UQ | Name of the category | Electronics |

#### products

| Column | Data type | NULL allowed? | Key | Description | Example |
|---|---|---|---|---|---|
| product_id | INT UNSIGNED | No | PK | Unique ID of the product | 301 |
| category_id | INT UNSIGNED | No | FK → categories | Category the product belongs to | 3 |
| product_name | VARCHAR(150) | No | | Name of the product | Wireless Mouse |
| list_price | DECIMAL(10,2) | No | | Current catalogue price per unit, in INR | 1499.00 |

#### orders

| Column | Data type | NULL allowed? | Key | Description | Example |
|---|---|---|---|---|---|
| order_id | INT UNSIGNED | No | PK | Unique ID of the order | 5001 |
| customer_id | INT UNSIGNED | No | FK → customers | Customer who placed the order | 101 |
| order_date | DATETIME | No | | Date and time the order was placed | 2025-03-10 14:35:00 |
| order_status | VARCHAR(20) | No | | Current status: Placed, Shipped, Delivered, Cancelled or Returned | Delivered |

#### order_items

| Column | Data type | NULL allowed? | Key | Description | Example |
|---|---|---|---|---|---|
| order_item_id | INT UNSIGNED | No | PK | Unique ID of the order line | 9001 |
| order_id | INT UNSIGNED | No | FK → orders, UQ with product_id | Order this line belongs to | 5001 |
| product_id | INT UNSIGNED | No | FK → products, UQ with order_id | Product that was bought | 301 |
| quantity | SMALLINT UNSIGNED | No | | Number of units bought | 2 |
| unit_price | DECIMAL(10,2) | No | | Price per unit at the time of purchase, in INR | 1299.00 |
| discount_amount | DECIMAL(10,2) | No (default 0) | | Total discount for the whole line, in INR | 100.00 |

#### payments

| Column | Data type | NULL allowed? | Key | Description | Example |
|---|---|---|---|---|---|
| payment_id | INT UNSIGNED | No | PK | Unique ID of the payment record | 7001 |
| order_id | INT UNSIGNED | No | FK → orders, UQ | Order this payment is for | 5001 |
| payment_method | VARCHAR(20) | No | | UPI, Credit Card, Debit Card, Net Banking, Cash on Delivery or Unknown | UPI |
| payment_status | VARCHAR(20) | No | | Pending, Completed, Failed or Refunded | Completed |
| payment_date | DATETIME | Yes | | When the payment was completed. NULL if it never was | 2025-03-10 14:36:00 |
| payment_amount | DECIMAL(10,2) | No | | Amount in the payment record, in INR | 2498.00 |

### Why these data types

| Choice | Reason |
|---|---|
| INT UNSIGNED for IDs | IDs are never negative, and the range (over 4 billion) is far more than needed. Every foreign key uses exactly the same type as the key it references. |
| SMALLINT UNSIGNED for quantity | Allows up to 65,535 units per line, which is ample, and uses less space than INT. |
| DECIMAL(10,2) for money | Stores exact values up to 99,999,999.99. FLOAT and DOUBLE store approximate values, so small errors can appear when many amounts are added. |
| DATETIME for order_date and payment_date | The time of day is useful for transactions. All times are treated as Indian Standard Time. |
| DATE for signup_date | Only the day matters. |
| VARCHAR for text | Uses only the space each value needs, up to a set limit. |

### Why these text lengths

| Columns | Length | Reason |
|---|---|---|
| first_name, last_name, city, category_name | 50 | Comfortable room for normal names |
| state | 50 | The longest name, "Dadra and Nagar Haveli and Daman and Diu", has 40 characters |
| email | 254 | The practical maximum length of an email address |
| product_name | 150 | Product names often include brand, model and size |
| order_status, payment_method, payment_status | 20 | The longest allowed value, "Cash on Delivery", has 16 characters |

### Important column rules

- **`list_price` and `unit_price` are both needed.** `list_price` is today's catalogue price and can change. `unit_price` is the price at the time of purchase and must stay fixed. Using `list_price` for old orders would change past revenue whenever a price changes.
- **`discount_amount` covers the whole line, not each unit.** Line revenue is `quantity × unit_price − discount_amount`. In the example above: 2 × 1299.00 − 100.00 = 2498.00.
- **Calculated values are not stored.** Line totals, order totals and customer age can become wrong if the data behind them changes, so they are left out or calculated when needed.
- **`payment_amount` is not a source of revenue.** It is what the payment record says and may differ from the order value. Revenue always comes from `order_items`.
- **`payment_date` is kept after a refund.** It records when the payment was originally completed. Refund dates are not tracked.
- **A cancelled Cash on Delivery order that was never paid** has the payment status Failed and no payment date.
- **Products are grouped by `product_id`, not only by name,** because two products could share a name.

---

## 3. Keys and Constraints

The table script is [01_create_tables.sql](../sql/01_create_tables.sql). **Status:** run without errors in MySQL 8.0.46. The cleaned data was loaded later, see [05_data_cleaning.md](05_data_cleaning.md).

### Foreign keys

| Constraint | Column | References |
|---|---|---|
| fk_products_categories | products.category_id | categories.category_id |
| fk_orders_customers | orders.customer_id | customers.customer_id |
| fk_order_items_orders | order_items.order_id | orders.order_id |
| fk_order_items_products | order_items.product_id | products.product_id |
| fk_payments_orders | payments.order_id | orders.order_id |

Every foreign key uses `ON DELETE RESTRICT` and `ON UPDATE RESTRICT`. MySQL refuses to delete a row, or change its ID, while other rows still refer to it. This protects sales history. With `CASCADE`, deleting one customer's orders could silently delete their order items too and change past revenue.

### Unique constraints

| Constraint | Column(s) | Reason |
|---|---|---|
| uq_customers_email | customers.email | Prevents two customer records with the same email |
| uq_categories_category_name | categories.category_name | Prevents the same category from being created twice |
| uq_order_items_order_product | order_items (order_id, product_id) | A product appears once per order, and `quantity` holds the number of units |
| uq_payments_order_id | payments.order_id | Limits each order to one payment record |

### Check constraints

| Constraint | Rule |
|---|---|
| chk_products_list_price | list_price > 0 |
| chk_orders_order_status | Placed, Shipped, Delivered, Cancelled or Returned |
| chk_order_items_quantity | quantity > 0 |
| chk_order_items_unit_price | unit_price > 0 |
| chk_order_items_discount_amount | discount_amount is between 0 and quantity × unit_price |
| chk_payments_payment_method | UPI, Credit Card, Debit Card, Net Banking, Cash on Delivery or Unknown |
| chk_payments_payment_status | Pending, Completed, Failed or Refunded |
| chk_payments_payment_amount | payment_amount >= 0 |
| chk_payments_payment_date | Completed or Refunded payments must have a payment date. Pending or Failed payments must not |

### Design change: `Unknown` payment method

The first version of `chk_payments_payment_method` did not allow `Unknown`. Profiling the raw data showed 90 payments without a method. Guessing a method would be wrong, and the column does not allow NULL. Leaving these payments out would remove real payments.

[06_update_payment_method_rule.sql](../sql/06_update_payment_method_rule.sql) therefore adds `Unknown` to the list. [01_create_tables.sql](../sql/01_create_tables.sql) keeps the original rule, so both scripts are needed to build the current design.

### Notes

- MySQL always names a primary key `PRIMARY`, so primary keys have no custom name.
- `AUTO_INCREMENT` creates an ID only when none is supplied. CSV files can still provide their own IDs.
- InnoDB creates an index for a foreign key when a suitable one is missing. Here that applies to `products.category_id`, `orders.customer_id` and `order_items.product_id`. The unique constraints already cover `order_items.order_id` and `payments.order_id`. One performance index was added later, see below.
- The collation ignores upper and lower case, so the status checks would also accept `delivered`. Spelling and capital letters were standardised during cleaning.

### Performance index

| Index | Columns | Reason |
|---|---|---|
| idx_orders_status_date | orders (order_status, order_date) | Revenue reports filter by status and date range |

[18_index_performance.sql](../sql/18_index_performance.sql) creates it. In the test, a query for one month read 576 rows from `orders` instead of 10,000. The full test is in [08_reuse_and_performance.md](08_reuse_and_performance.md).

### Rules to test with queries

A `CHECK` can only look at columns in the same row. It cannot look at other rows or tables, or use the current date. These rules were tested with queries during cleaning, see [09_verify_clean_data.sql](../sql/09_verify_clean_data.sql):

1. An order date is not before the customer's signup date.
2. A payment date is not before the order date.
3. Every order has at least one order item.
4. Every delivered order has a payment record.
5. The payment amount agrees with the order value calculated from `order_items`.
6. Order and payment statuses make sense together. For example, a returned order should not have a pending payment.
7. No date is in the future.

### How the data was loaded

These final tables are strict, so messy rows from a raw CSV file are rejected.

```text
Raw CSV files → staging tables (no strict constraints) → cleaning → final tables (strict)
```

1. **Data loading:** raw data went into separate staging tables that accept messy values.
2. **Data cleaning:** the data was checked, corrected and moved into these final tables.

The staging tables are not part of this script.

---

## 4. ER Diagram

### Workbench diagram

![ER diagram of the ecommerce_sales database with 6 tables and 5 relationships](../images/er_diagram.png)

Workbench does not show `UNSIGNED` in the diagram.

### Mermaid diagram

PK = primary key, FK = foreign key, UK = unique key. Mermaid does not allow spaces or commas in type names, so `INT_UNSIGNED` means `INT UNSIGNED` and `DECIMAL` means `DECIMAL(10,2)`.

```mermaid
erDiagram
    customers ||--o{ orders : places
    categories ||--o{ products : contains
    orders ||--o{ order_items : includes
    products ||--o{ order_items : "appears in"
    orders ||--o| payments : "paid by"

    customers {
        INT_UNSIGNED customer_id PK
        VARCHAR(50) first_name
        VARCHAR(50) last_name
        VARCHAR(254) email UK
        VARCHAR(50) city
        VARCHAR(50) state
        DATE signup_date
    }
    categories {
        INT_UNSIGNED category_id PK
        VARCHAR(50) category_name UK
    }
    products {
        INT_UNSIGNED product_id PK
        INT_UNSIGNED category_id FK
        VARCHAR(150) product_name
        DECIMAL list_price
    }
    orders {
        INT_UNSIGNED order_id PK
        INT_UNSIGNED customer_id FK
        DATETIME order_date
        VARCHAR(20) order_status
    }
    order_items {
        INT_UNSIGNED order_item_id PK
        INT_UNSIGNED order_id FK "unique with product_id"
        INT_UNSIGNED product_id FK "unique with order_id"
        SMALLINT_UNSIGNED quantity
        DECIMAL unit_price
        DECIMAL discount_amount
    }
    payments {
        INT_UNSIGNED payment_id PK
        INT_UNSIGNED order_id FK, UK
        VARCHAR(20) payment_method
        VARCHAR(20) payment_status
        DATETIME payment_date "NULL allowed"
        DECIMAL payment_amount
    }
```

`||` means exactly one, `o{` means zero or many, and `o|` means zero or one. The diagram shows what the database enforces, so an order can have zero items here even though every valid order should have at least one.

---

## 5. Design Check

This checks that the design holds the columns each question needs. It was written before the analysis. The answers are in [06_analysis_results.md](06_analysis_results.md) and [07_advanced_analysis_results.md](07_advanced_analysis_results.md).

**Revenue columns** = `order_items.quantity`, `order_items.unit_price`, `order_items.discount_amount`, with `orders.order_status` used to keep delivered orders. `order_items` joins to `orders` on `order_id`.

### Business questions

| Question number | Business question | Tables | Columns used | Can it be answered? |
|---|---|---|---|---|
| 1 | Total revenue, orders and purchasing customers | orders, order_items | Revenue columns, order_id, customer_id | Yes |
| 2 | Revenue by category | orders, order_items, products, categories | Revenue columns, product_id, category_id, category_name | Yes |
| 3 | Top 10 products by revenue | orders, order_items, products | Revenue columns, product_id, product_name | Yes |
| 4 | Revenue by city | customers, orders, order_items | Revenue columns, customer_id, city, state | Yes |
| 5 | Orders and revenue by payment method | payments, orders, order_items | Revenue columns, order_id, payment_method | Yes |
| 6 | Monthly revenue and order count | orders, order_items | Revenue columns, order_id, order_date | Yes |
| 7 | Average order value, overall and by month | orders, order_items | Revenue columns, order_id, order_date | Yes |
| 8 | Cancellation and return rate, overall and by category | orders, order_items, products, categories | order_id, order_status, product_id, category_id, category_name | Yes |
| 9 | Products never sold | products, order_items, orders | product_id, product_name, order_id, order_status | Yes |
| 10 | Customers who spend more than average | customers, orders, order_items | Revenue columns, customer_id, first_name, last_name | Yes |
| 11 | Month-over-month revenue growth | orders, order_items | Revenue columns, order_date | Yes |
| 12 | Top 3 products in each category | orders, order_items, products, categories | Revenue columns, product_id, product_name, category_id, category_name | Yes |
| 13 | Repeat customers and their revenue share | orders, order_items | Revenue columns, order_id, customer_id | Yes |
| 14 | Cumulative revenue by month | orders, order_items | Revenue columns, order_date | Yes |
| 15 | RFM segmentation | customers, orders, order_items | Revenue columns, customer_id, first_name, last_name, order_id, order_date | Yes |

### KPIs

| KPI | Tables | Columns used | Can it be calculated? |
|---|---|---|---|
| Total Revenue | orders, order_items | Revenue columns | Yes |
| Total Orders | orders | order_id, order_status | Yes |
| Purchasing Customers | orders | customer_id, order_status | Yes |
| Average Order Value | orders, order_items | Revenue columns, order_id | Yes |
| Repeat Customer Rate | orders | customer_id, order_id, order_status | Yes |
| Month-over-Month Growth | orders, order_items | Revenue columns, order_date | Yes |
| Cancellation/Return Rate | orders | order_id, order_status | Yes |

### Traps to avoid

- **Do not add up category counts in question 8.** One order can contain several categories and is counted once in each, so the total would be higher than the real number of orders.
- **Never sum `payment_amount` after joining `payments` to `order_items`.** The join repeats the payment amount for every item in the order, so the total would be too high.
- **Start question 5 from `orders` and use a `LEFT JOIN` to `payments`.** An inner join would silently drop delivered orders that have no payment record.
- **Use city and state together in question 4.** Different states can have cities with the same name.
