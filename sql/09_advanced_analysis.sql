-- E-commerce Sales Analysis (fictional company, synthetic data)
-- 09_advanced_analysis.sql: answers business questions 11 to 15.
-- Read-only. It uses only the final tables and returns 11 results.
--
-- Definitions:
--   Line revenue = quantity * unit_price - discount_amount
--   Revenue, order counts and customer spend use Delivered orders only.
-- Values are rounded only in the final SELECT.

USE ecommerce_sales;

-- ---------------------------------------------------------------
-- Question 11, check first: is any calendar month missing?
-- LAG() looks at the previous ROW, not the previous calendar month. If a month
--   were missing, LAG would compare the wrong months without any warning.
-- One row = the whole period. missing_months must be 0.
-- ---------------------------------------------------------------
WITH
monthly_revenue AS (
    -- One row per month: revenue of delivered orders
    SELECT
        CAST(DATE_FORMAT(o.order_date, '%Y-%m-01') AS DATE) AS month_start,
        SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    WHERE o.order_status = 'Delivered'
    GROUP BY CAST(DATE_FORMAT(o.order_date, '%Y-%m-01') AS DATE)
)
SELECT
    MIN(month_start) AS first_month,
    MAX(month_start) AS last_month,
    COUNT(*) AS months_found,
    TIMESTAMPDIFF(MONTH, MIN(month_start), MAX(month_start)) + 1 AS months_expected,
    TIMESTAMPDIFF(MONTH, MIN(month_start), MAX(month_start)) + 1 - COUNT(*) AS missing_months
FROM monthly_revenue;

-- ---------------------------------------------------------------
-- Question 11: What is the month-over-month revenue growth percentage?
-- Approach: LAG(revenue, 1) brings the value of the previous row into the current row.
--   LAG(revenue, 12) brings the same month of the previous year, which compares
--   the same season.
-- Growth % = (this month - earlier month) / earlier month * 100
-- One row = one month.
-- The first month has no previous month, so its growth is NULL. A 0 would wrongly
--   say that revenue did not change. For the same reason, 2024 has no yearly growth.
-- December 2025 is understated, because some late orders were still Placed or Shipped.
-- ---------------------------------------------------------------
WITH
monthly_revenue AS (
    -- One row per month: revenue of delivered orders
    SELECT
        CAST(DATE_FORMAT(o.order_date, '%Y-%m-01') AS DATE) AS month_start,
        SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    WHERE o.order_status = 'Delivered'
    GROUP BY CAST(DATE_FORMAT(o.order_date, '%Y-%m-01') AS DATE)
),
monthly_comparison AS (
    SELECT
        month_start,
        revenue,
        LAG(revenue, 1) OVER (ORDER BY month_start) AS previous_month_revenue,
        LAG(revenue, 12) OVER (ORDER BY month_start) AS same_month_last_year
    FROM monthly_revenue
)
SELECT
    DATE_FORMAT(month_start, '%Y-%m') AS order_month,
    ROUND(revenue, 2) AS revenue,
    ROUND(previous_month_revenue, 2) AS previous_month_revenue,
    ROUND(revenue - previous_month_revenue, 2) AS change_in_inr,
    ROUND((revenue - previous_month_revenue) * 100
        / NULLIF(previous_month_revenue, 0), 2) AS mom_growth_percent,
    ROUND(same_month_last_year, 2) AS same_month_last_year,
    ROUND((revenue - same_month_last_year) * 100
        / NULLIF(same_month_last_year, 0), 2) AS yoy_growth_percent
FROM monthly_comparison
ORDER BY month_start;

-- ---------------------------------------------------------------
-- Question 12: What are the top 3 products by revenue within each category?
-- Approach: DENSE_RANK() ranks the products. PARTITION BY restarts the ranking
--   for each category.
-- One row = one product.
--
-- Example of a tie, for revenues 500, 400, 400 and 300:
--   ROW_NUMBER: 1, 2, 3, 4   always different, so one tied product looks better
--   RANK:       1, 2, 2, 4   equal values share a rank, then a number is skipped
--   DENSE_RANK: 1, 2, 2, 3   equal values share a rank, and no number is skipped
-- With DENSE_RANK, tied products are all kept, so a category could show more
--   than 3 rows. Tied products are listed in product_id order.
--
-- Why the rank is filtered outside the CTE: WHERE runs before window functions,
--   so the rank does not exist yet at that point. The CTE calculates it first,
--   and the outer query can then filter it.
-- ---------------------------------------------------------------
WITH
product_revenue AS (
    -- One row per product: units and revenue of delivered orders
    SELECT
        p.category_id,
        p.product_id,
        p.product_name,
        SUM(i.quantity) AS units_sold,
        SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    INNER JOIN products AS p ON p.product_id = i.product_id
    WHERE o.order_status = 'Delivered'
    GROUP BY p.category_id, p.product_id, p.product_name
),
ranked_products AS (
    SELECT
        category_id,
        product_id,
        product_name,
        units_sold,
        revenue,
        DENSE_RANK() OVER (PARTITION BY category_id ORDER BY revenue DESC) AS product_rank,
        SUM(revenue) OVER (PARTITION BY category_id) AS category_revenue
    FROM product_revenue
)
SELECT
    c.category_name,
    r.product_rank,
    r.product_id,
    r.product_name,
    r.units_sold,
    ROUND(r.revenue, 2) AS revenue,
    ROUND(r.revenue * 100 / NULLIF(r.category_revenue, 0), 2) AS percent_of_category
FROM ranked_products AS r
INNER JOIN categories AS c ON c.category_id = r.category_id
WHERE r.product_rank <= 3
ORDER BY c.category_name, r.product_rank, r.product_id;

-- ---------------------------------------------------------------
-- Question 13: What percentage of purchasing customers are repeat customers,
--   and what share of revenue do they contribute?
-- Approach: count the delivered orders per customer, then give each customer a type.
--   SUM(...) OVER () adds up all groups, which gives the total for the percentages.
-- One row = one customer type.
-- Customers who joined late had less time to buy again, so the repeat rate is
--   not a perfect measure of loyalty.
-- ---------------------------------------------------------------
WITH
customer_totals AS (
    -- One row per purchasing customer: delivered orders and spend
    SELECT
        o.customer_id,
        COUNT(DISTINCT o.order_id) AS delivered_orders,
        SUM(i.quantity * i.unit_price - i.discount_amount) AS total_spend
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    WHERE o.order_status = 'Delivered'
    GROUP BY o.customer_id
),
customer_types AS (
    SELECT
        CASE WHEN delivered_orders >= 2 THEN 'Repeat' ELSE 'One-time' END AS customer_type,
        delivered_orders,
        total_spend
    FROM customer_totals
),
type_totals AS (
    SELECT
        customer_type,
        COUNT(*) AS customers,
        SUM(delivered_orders) AS delivered_orders,
        SUM(total_spend) AS revenue
    FROM customer_types
    GROUP BY customer_type
)
SELECT
    customer_type,
    customers,
    ROUND(customers * 100 / NULLIF(SUM(customers) OVER (), 0), 2) AS percent_of_customers,
    delivered_orders,
    ROUND(revenue, 2) AS revenue,
    ROUND(revenue * 100 / NULLIF(SUM(revenue) OVER (), 0), 2) AS percent_of_revenue,
    ROUND(revenue / NULLIF(customers, 0), 2) AS average_spend_per_customer
FROM type_totals
ORDER BY customer_type;

-- Question 13, second result: customers grouped by number of delivered orders.
-- One row = one group. group_no only keeps the groups in the right order.
WITH
customer_totals AS (
    -- One row per purchasing customer: delivered orders and spend
    SELECT
        o.customer_id,
        COUNT(DISTINCT o.order_id) AS delivered_orders,
        SUM(i.quantity * i.unit_price - i.discount_amount) AS total_spend
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    WHERE o.order_status = 'Delivered'
    GROUP BY o.customer_id
),
customer_groups AS (
    SELECT
        CASE
            WHEN delivered_orders = 1 THEN 1
            WHEN delivered_orders = 2 THEN 2
            WHEN delivered_orders <= 5 THEN 3
            WHEN delivered_orders <= 10 THEN 4
            ELSE 5
        END AS group_no,
        CASE
            WHEN delivered_orders = 1 THEN '1 order'
            WHEN delivered_orders = 2 THEN '2 orders'
            WHEN delivered_orders <= 5 THEN '3 to 5 orders'
            WHEN delivered_orders <= 10 THEN '6 to 10 orders'
            ELSE '11 or more orders'
        END AS order_group,
        delivered_orders,
        total_spend
    FROM customer_totals
),
group_totals AS (
    SELECT
        group_no,
        order_group,
        COUNT(*) AS customers,
        SUM(delivered_orders) AS delivered_orders,
        SUM(total_spend) AS revenue
    FROM customer_groups
    GROUP BY group_no, order_group
)
SELECT
    order_group,
    customers,
    ROUND(customers * 100 / NULLIF(SUM(customers) OVER (), 0), 2) AS percent_of_customers,
    delivered_orders,
    ROUND(revenue, 2) AS revenue,
    ROUND(revenue * 100 / NULLIF(SUM(revenue) OVER (), 0), 2) AS percent_of_revenue
FROM group_totals
ORDER BY group_no;

-- ---------------------------------------------------------------
-- Question 14: What is the cumulative revenue over time, by month?
-- Approach: SUM() OVER adds up revenue from the first row to the current row.
--   ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW says exactly that.
--   PARTITION BY YEAR(month_start) makes a separate group for each year, so the
--   yearly total starts again in January 2025.
-- One row = one month.
-- ---------------------------------------------------------------
WITH
monthly_revenue AS (
    -- One row per month: revenue of delivered orders
    SELECT
        CAST(DATE_FORMAT(o.order_date, '%Y-%m-01') AS DATE) AS month_start,
        SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    WHERE o.order_status = 'Delivered'
    GROUP BY CAST(DATE_FORMAT(o.order_date, '%Y-%m-01') AS DATE)
),
running_totals AS (
    SELECT
        month_start,
        revenue,
        SUM(revenue) OVER (
            ORDER BY month_start
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS cumulative_revenue,
        SUM(revenue) OVER (
            PARTITION BY YEAR(month_start)
            ORDER BY month_start
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS year_to_date_revenue,
        SUM(revenue) OVER () AS total_revenue
    FROM monthly_revenue
)
SELECT
    DATE_FORMAT(month_start, '%Y-%m') AS order_month,
    ROUND(revenue, 2) AS revenue,
    ROUND(cumulative_revenue, 2) AS cumulative_revenue,
    ROUND(year_to_date_revenue, 2) AS year_to_date_revenue,
    ROUND(cumulative_revenue * 100 / NULLIF(total_revenue, 0), 2) AS cumulative_percent
FROM running_totals
ORDER BY month_start;

-- ---------------------------------------------------------------
-- Question 15: How can customers be segmented using RFM
--   (Recency, Frequency, Monetary)?
-- Approach, one step per CTE:
--   1. snapshot:     a fixed date, the day after the latest order in the data.
--                    Today's date is not used, because results would change every day.
--   2. rfm_values:   Recency (days since the last delivered order), Frequency
--                    (delivered orders) and Monetary (revenue) per customer.
--   3. rfm_scores:   a score from 1 to 5 for each value, where 5 is best.
--   4. rfm_segments: the first matching rule gives the segment.
-- The CTEs are repeated in each query, because a CTE exists only inside one statement.
--
-- How the score works:
--   PERCENT_RANK() gives each customer a position from 0 (lowest) to 1 (highest).
--   * 5, FLOOR and + 1 turn the position into 1 to 5. The highest position gives 6,
--   so LEAST limits it to 5.
--   Recency is sorted from most days to fewest, so recent buyers get high scores.
--
-- Why not NTILE(5): it makes 5 groups of almost equal size by counting rows, so
--   customers with the same number of orders could get different scores.
--   PERCENT_RANK gives equal values the same position and so the same score.
--   The price is that the groups can have different sizes.
--
-- The segment rules are our own business choice, not a fixed standard.
-- ---------------------------------------------------------------

-- Question 15, first result: how many registered customers are in RFM?
-- Approach: the subquery lists every customer with a delivered order. After the
--   LEFT JOIN, customers without one have NULL there, and COUNT(column) skips NULLs.
-- One row = the whole customer base.
SELECT
    COUNT(*) AS registered_customers,
    COUNT(b.customer_id) AS customers_in_rfm,
    COUNT(*) - COUNT(b.customer_id) AS customers_not_in_rfm
FROM customers AS c
LEFT JOIN (
    SELECT DISTINCT customer_id
    FROM orders
    WHERE order_status = 'Delivered'
) AS b ON b.customer_id = c.customer_id;

-- Question 15, second result: summary of the three values.
-- One row = one measure.
WITH
snapshot AS (
    -- The day after the latest order of any status
    SELECT DATE(MAX(order_date)) + INTERVAL 1 DAY AS snapshot_date
    FROM orders
),
rfm_values AS (
    -- One row per purchasing customer
    SELECT
        o.customer_id,
        DATEDIFF(MAX(s.snapshot_date), MAX(o.order_date)) AS recency_days,
        COUNT(DISTINCT o.order_id) AS frequency,
        SUM(i.quantity * i.unit_price - i.discount_amount) AS monetary
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    CROSS JOIN snapshot AS s
    WHERE o.order_status = 'Delivered'
    GROUP BY o.customer_id
)
SELECT 'Recency (days)' AS measure, ROUND(MIN(recency_days), 2) AS minimum_value,
    ROUND(AVG(recency_days), 2) AS average_value, ROUND(MAX(recency_days), 2) AS maximum_value
FROM rfm_values
UNION ALL
SELECT 'Frequency (orders)', ROUND(MIN(frequency), 2), ROUND(AVG(frequency), 2), ROUND(MAX(frequency), 2)
FROM rfm_values
UNION ALL
SELECT 'Monetary (INR)', ROUND(MIN(monetary), 2), ROUND(AVG(monetary), 2), ROUND(MAX(monetary), 2)
FROM rfm_values;

-- Question 15, third result: how many customers have each score?
-- One row = one score. Group sizes differ because equal values stay together.
WITH
snapshot AS (
    -- The day after the latest order of any status
    SELECT DATE(MAX(order_date)) + INTERVAL 1 DAY AS snapshot_date
    FROM orders
),
rfm_values AS (
    -- One row per purchasing customer
    SELECT
        o.customer_id,
        DATEDIFF(MAX(s.snapshot_date), MAX(o.order_date)) AS recency_days,
        COUNT(DISTINCT o.order_id) AS frequency,
        SUM(i.quantity * i.unit_price - i.discount_amount) AS monetary
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    CROSS JOIN snapshot AS s
    WHERE o.order_status = 'Delivered'
    GROUP BY o.customer_id
),
rfm_scores AS (
    -- Scores from 1 to 5, where 5 is best
    SELECT
        customer_id,
        recency_days,
        frequency,
        monetary,
        LEAST(5, FLOOR(PERCENT_RANK() OVER (ORDER BY recency_days DESC) * 5) + 1) AS r_score,
        LEAST(5, FLOOR(PERCENT_RANK() OVER (ORDER BY frequency) * 5) + 1) AS f_score,
        LEAST(5, FLOOR(PERCENT_RANK() OVER (ORDER BY monetary) * 5) + 1) AS m_score
    FROM rfm_values
),
score_list AS (
    SELECT 1 AS score
    UNION ALL SELECT 2
    UNION ALL SELECT 3
    UNION ALL SELECT 4
    UNION ALL SELECT 5
)
SELECT
    l.score,
    SUM(s.r_score = l.score) AS recency_customers,
    SUM(s.f_score = l.score) AS frequency_customers,
    SUM(s.m_score = l.score) AS monetary_customers
FROM score_list AS l
CROSS JOIN rfm_scores AS s
GROUP BY l.score
ORDER BY l.score;

-- Question 15, fourth result: the segments.
-- One row = one segment. The LEFT JOIN keeps a segment even if it has no customers.
WITH
snapshot AS (
    -- The day after the latest order of any status
    SELECT DATE(MAX(order_date)) + INTERVAL 1 DAY AS snapshot_date
    FROM orders
),
rfm_values AS (
    -- One row per purchasing customer
    SELECT
        o.customer_id,
        DATEDIFF(MAX(s.snapshot_date), MAX(o.order_date)) AS recency_days,
        COUNT(DISTINCT o.order_id) AS frequency,
        SUM(i.quantity * i.unit_price - i.discount_amount) AS monetary
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    CROSS JOIN snapshot AS s
    WHERE o.order_status = 'Delivered'
    GROUP BY o.customer_id
),
rfm_scores AS (
    -- Scores from 1 to 5, where 5 is best
    SELECT
        customer_id,
        recency_days,
        frequency,
        monetary,
        LEAST(5, FLOOR(PERCENT_RANK() OVER (ORDER BY recency_days DESC) * 5) + 1) AS r_score,
        LEAST(5, FLOOR(PERCENT_RANK() OVER (ORDER BY frequency) * 5) + 1) AS f_score,
        LEAST(5, FLOOR(PERCENT_RANK() OVER (ORDER BY monetary) * 5) + 1) AS m_score
    FROM rfm_values
),
rfm_segments AS (
    -- CASE uses the first rule that matches, so each customer gets one segment
    SELECT
        customer_id,
        recency_days,
        frequency,
        monetary,
        r_score,
        f_score,
        m_score,
        CASE
            WHEN r_score >= 4 AND f_score >= 4 AND m_score >= 4 THEN 'Champions'
            WHEN r_score >= 3 AND f_score >= 4 THEN 'Loyal Customers'
            WHEN r_score >= 4 AND f_score <= 2 THEN 'Recent Low-Frequency'
            WHEN r_score <= 2 AND f_score >= 3 THEN 'At Risk'
            WHEN r_score >= 3 THEN 'Potential Loyalists'
            ELSE 'Hibernating'
        END AS segment_name
    FROM rfm_scores
),
segment_list AS (
    SELECT 1 AS segment_no, 'Champions' AS segment_name
    UNION ALL SELECT 2, 'Loyal Customers'
    UNION ALL SELECT 3, 'Recent Low-Frequency'
    UNION ALL SELECT 4, 'At Risk'
    UNION ALL SELECT 5, 'Potential Loyalists'
    UNION ALL SELECT 6, 'Hibernating'
),
segment_totals AS (
    SELECT
        l.segment_no,
        l.segment_name,
        COUNT(s.customer_id) AS customers,
        AVG(s.recency_days) AS average_recency,
        AVG(s.frequency) AS average_orders,
        AVG(s.monetary) AS average_spend,
        COALESCE(SUM(s.monetary), 0) AS revenue
    FROM segment_list AS l
    LEFT JOIN rfm_segments AS s ON s.segment_name = l.segment_name
    GROUP BY l.segment_no, l.segment_name
)
SELECT
    segment_name,
    customers,
    ROUND(customers * 100 / NULLIF(SUM(customers) OVER (), 0), 2) AS percent_of_customers,
    ROUND(average_recency, 2) AS average_recency_days,
    ROUND(average_orders, 2) AS average_orders,
    ROUND(average_spend, 2) AS average_spend,
    ROUND(revenue, 2) AS revenue,
    ROUND(revenue * 100 / NULLIF(SUM(revenue) OVER (), 0), 2) AS percent_of_revenue
FROM segment_totals
ORDER BY segment_no;

-- Question 15, fifth result: the top 10 Champions by spend.
-- One row = one customer. Equal spend is ordered by customer_id.
WITH
snapshot AS (
    -- The day after the latest order of any status
    SELECT DATE(MAX(order_date)) + INTERVAL 1 DAY AS snapshot_date
    FROM orders
),
rfm_values AS (
    -- One row per purchasing customer
    SELECT
        o.customer_id,
        DATEDIFF(MAX(s.snapshot_date), MAX(o.order_date)) AS recency_days,
        COUNT(DISTINCT o.order_id) AS frequency,
        SUM(i.quantity * i.unit_price - i.discount_amount) AS monetary
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    CROSS JOIN snapshot AS s
    WHERE o.order_status = 'Delivered'
    GROUP BY o.customer_id
),
rfm_scores AS (
    -- Scores from 1 to 5, where 5 is best
    SELECT
        customer_id,
        recency_days,
        frequency,
        monetary,
        LEAST(5, FLOOR(PERCENT_RANK() OVER (ORDER BY recency_days DESC) * 5) + 1) AS r_score,
        LEAST(5, FLOOR(PERCENT_RANK() OVER (ORDER BY frequency) * 5) + 1) AS f_score,
        LEAST(5, FLOOR(PERCENT_RANK() OVER (ORDER BY monetary) * 5) + 1) AS m_score
    FROM rfm_values
),
rfm_segments AS (
    -- CASE uses the first rule that matches, so each customer gets one segment
    SELECT
        customer_id,
        recency_days,
        frequency,
        monetary,
        r_score,
        f_score,
        m_score,
        CASE
            WHEN r_score >= 4 AND f_score >= 4 AND m_score >= 4 THEN 'Champions'
            WHEN r_score >= 3 AND f_score >= 4 THEN 'Loyal Customers'
            WHEN r_score >= 4 AND f_score <= 2 THEN 'Recent Low-Frequency'
            WHEN r_score <= 2 AND f_score >= 3 THEN 'At Risk'
            WHEN r_score >= 3 THEN 'Potential Loyalists'
            ELSE 'Hibernating'
        END AS segment_name
    FROM rfm_scores
)
SELECT
    s.customer_id,
    CONCAT(c.first_name, ' ', c.last_name) AS customer_name,
    c.city,
    s.recency_days,
    s.frequency,
    ROUND(s.monetary, 2) AS monetary,
    s.r_score,
    s.f_score,
    s.m_score
FROM rfm_segments AS s
INNER JOIN customers AS c ON c.customer_id = s.customer_id
WHERE s.segment_name = 'Champions'
ORDER BY s.monetary DESC, s.customer_id
LIMIT 10;
