# E-commerce Sales Analysis: Project Definition

**Tool:** MySQL 8 | **Currency:** INR (₹) | **Status:** Planning. No data has been loaded or analysed yet.

> The company in this project is fictional. It was created for a portfolio project and is not a real client or employer.

---

## Stage 1: Business Problem

### Company background

The business is a **fictional** online store based in India.
It sells products across several categories to customers in multiple cities.
Customers order online and pay using different payment methods.
All prices and revenue are in Indian Rupees (INR).

### Problem statement

The store records its customers, products, orders and payments, but it has no clear view of what drives **revenue**, **growth** and **repeat purchases**. As a result, teams cannot easily tell which products, cities and customers deserve the most attention.

### Project goal

Use MySQL to turn the store's sales data into clear answers about revenue, growth and customer behaviour that support better business decisions.

### Stakeholders and their decisions

| Stakeholder | Decision they will make |
|---|---|
| Sales | Which categories and cities to focus on, and how to respond to monthly sales changes |
| Marketing | Which customer groups to retain, reward or win back |
| Product / Inventory | Which products to stock more of, promote, review or discontinue |
| Finance | How to track revenue and growth, and where cancellations and returns need attention |

### Scope

**Included**

- Revenue, orders and average order value
- Performance by category, product, city and payment method
- Monthly trends and growth
- Cancelled and returned orders
- Repeat customers and RFM customer segmentation

**Not included**

- Profit or margin, because product costs are not planned in the data
- Taxes, shipping charges and refund amounts
- Website traffic, advertising spend and stock levels
- Forecasting and machine learning
- Real-time reporting

### Assumptions

1. The dataset is **still to be decided**. If it lacks a planned column, the affected questions will be reviewed.
2. Each order has one customer, one order date and one current status, such as delivered, cancelled or returned.
3. Status applies to the whole order. Partial cancellations and partial returns are not tracked.
4. An order can contain several products, with one row per product in `order_items`.
5. `unit_price` is the price at the time of the order. `discount_amount` is the total INR discount for that order line, not per unit.
6. Each order has one payment record, so joining payments does not count revenue twice.
7. City means the city saved in the customer's record.
8. Monthly analysis uses the order date, not the delivery date.

---

## Stage 2: Business Questions

Unless stated otherwise, "orders", "revenue" and "sold" refer to **delivered orders only**.

| No. | Business question | Why it matters | Stakeholder | Tables needed | Main SQL concept | Difficulty |
|---|---|---|---|---|---|---|
| 1 | What are the total revenue, total orders and total purchasing customers? | Gives a baseline view of business size | Finance | orders, order_items | Join, SUM, COUNT(DISTINCT) | Basic |
| 2 | Which product categories generate the most revenue? | Shows where to focus sales effort | Sales | orders, order_items, products, categories | Multi-table join, GROUP BY | Basic |
| 3 | Which 10 products generate the most revenue? | Helps keep key products in stock | Product / Inventory | orders, order_items, products | Join, GROUP BY, ORDER BY, LIMIT | Basic |
| 4 | Which cities generate the most revenue? | Guides regional sales planning | Sales | customers, orders, order_items | Join, GROUP BY | Basic |
| 5 | How are orders and revenue split across payment methods? | Shows how customers prefer to pay | Finance | payments, orders, order_items | Join, GROUP BY, COUNT(DISTINCT) | Basic |
| 6 | How do revenue and order count change month by month? | Reveals trends and possible seasonal patterns | Sales | orders, order_items | Date functions, GROUP BY | Intermediate |
| 7 | What is the average order value overall and by month? | Shows whether customers spend more or less per order | Finance | orders, order_items | Date functions, aggregate calculation | Intermediate |
| 8 | What percentage of all placed orders are cancelled or returned, and which categories are most affected? | Highlights lost sales and possible product problems | Finance, Product / Inventory | orders, order_items, products, categories | CASE, conditional aggregation, join | Intermediate |
| 9 | Which products have never been sold? | Identifies products to promote, review or discontinue | Product / Inventory | products, order_items, orders | Subquery with NOT EXISTS | Intermediate |
| 10 | Which customers have a total spend above the average spend per purchasing customer? | Identifies high-value customers to reward | Marketing | customers, orders, order_items | HAVING, subquery | Intermediate |
| 11 | What is the month-over-month revenue growth percentage? | Measures how fast revenue is growing or falling | Finance | orders, order_items | CTE, LAG window function, date functions | Advanced |
| 12 | What are the top 3 products by revenue within each category? | Finds leading products that an overall top 10 may hide | Product / Inventory | orders, order_items, products, categories | CTE, ranking window function, PARTITION BY | Advanced |
| 13 | What percentage of purchasing customers are repeat customers, and what share of revenue do they contribute? | Shows how much the business depends on loyal customers | Marketing | orders, order_items | CTE, CASE, conditional aggregation | Advanced |
| 14 | What is the cumulative revenue over time, by month? | Tracks total progress across the period | Finance | orders, order_items | CTE, SUM() OVER window function, date functions | Advanced |
| 15 | How can customers be segmented using RFM (Recency, Frequency, Monetary)? | Supports targeted retention and win-back campaigns | Marketing | customers, orders, order_items | CTEs, NTILE window function, date functions, CASE | Advanced |

### Notes on interpretation

- **Question 8:** For category rates, an order counts once in each category it contains. Category rate = cancelled or returned orders containing the category / all placed orders containing the category × 100.
- **Question 9:** "Never sold" means the product does not appear in any delivered order. A product that appears only in cancelled or returned orders is therefore included.
- **Question 11:** The first month has no previous month, so its growth will be shown as NULL.
- **Question 15:** Recency = days since the customer's last delivered order, Frequency = number of delivered orders, and Monetary = total revenue from the customer. Recency will be measured from a fixed date based on the latest order in the dataset, not from today's date.

### SQL skills covered

| Skill | Questions |
|---|---|
| Joins | All 15 (question 9 uses one inside the subquery) |
| GROUP BY | 2 to 8, 10 to 15 |
| HAVING | 10 |
| Subqueries | 9, 10 |
| CTEs | 11 to 15 |
| Window functions | 11, 12, 14, 15 |
| Date functions | 6, 7, 11, 14, 15 |

---

## Stage 3: KPIs

| KPI | Simple meaning | Exact formula | Unit | Related questions |
|---|---|---|---|---|
| Total Revenue | Sales value of delivered orders after discounts | SUM(quantity × unit_price − discount_amount), delivered orders only | INR (₹) | 1, 2, 3, 4, 5, 6, 7, 10, 11, 12, 13, 14, 15 |
| Total Orders | Number of delivered orders | Count of distinct delivered orders | Count | 1, 5, 6, 7 |
| Purchasing Customers | Customers who have received at least one order | Count of distinct customers with at least 1 delivered order | Count | 1, 10, 13 |
| Average Order Value (AOV) | Average amount spent per delivered order | Total Revenue / Total Orders | INR (₹) per order | 7 |
| Repeat Customer Rate | Share of purchasing customers who bought more than once | Customers with 2 or more delivered orders / Purchasing Customers × 100 | % | 13 |
| Month-over-Month (MoM) Growth | Revenue change compared with the previous month | (Current month revenue − previous month revenue) / previous month revenue × 100 | % | 11 |
| Cancellation/Return Rate | Share of placed orders that were cancelled or returned | Cancelled or returned orders / all placed orders × 100 | % | 8 |

"All placed orders" means every order in the data, whatever its status. This is the only KPI that is not limited to delivered orders.

### Why revenue counts only delivered orders

A cancelled order does not become a completed sale, and the value of a returned order is normally refunded.
Orders still in progress could also be cancelled later.
Counting only delivered orders avoids overstating revenue and keeps every revenue-based KPI consistent.

### Planned columns

This is a planning list only, not a database schema. Data types, keys and constraints will be decided during database design.

| Table | Columns needed | Used for |
|---|---|---|
| customers | customer_id, customer_name, city | City analysis, high-value customers, RFM |
| categories | category_id, category_name | Category analysis |
| products | product_id, product_name, category_id | Product analysis and linking products to categories |
| orders | order_id, customer_id, order_date, order_status | Delivered-order filter, trends, cancellations, customer behaviour |
| order_items | order_item_id, order_id, product_id, quantity, unit_price, discount_amount | All revenue calculations and links to products |
| payments | payment_id, order_id, payment_method | Payment method analysis |

Revenue is always calculated from `order_items`, so a payment amount is not needed for these questions.
