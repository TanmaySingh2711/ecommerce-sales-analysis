-- E-commerce Sales Analysis (fictional company, synthetic data)
-- 15_verify_advanced_analysis.sql: checks the answers in scripts 13 and 14.
-- Read-only. It returns 1 result with 18 checks.
--
-- Totals are compared before rounding. Growth percentages are compared at 2 decimals.
-- Fixed expected values: 46731004.20 and 1607 come from Objective 6.
-- 2000 customers and 8 categories come from the cleaned data.

USE ecommerce_sales;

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
total AS (
    -- Total revenue without any grouping, used as the expected value
    SELECT SUM(i.quantity * i.unit_price - i.discount_amount) AS revenue
    FROM orders AS o
    INNER JOIN order_items AS i ON i.order_id = o.order_id
    WHERE o.order_status = 'Delivered'
),
running_totals AS (
    SELECT
        month_start,
        SUM(revenue) OVER (
            ORDER BY month_start
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS cumulative_revenue,
        SUM(revenue) OVER (
            PARTITION BY YEAR(month_start)
            ORDER BY month_start
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS year_to_date_revenue
    FROM monthly_revenue
),
growth_lag AS (
    -- Growth calculated with LAG, as in script 13.
    -- Growth is rounded to 2 decimals, as reported. Division can leave a different
    --   number of hidden decimals in each CTE, so unrounded values may not be equal.
    SELECT
        month_start,
        LAG(revenue, 1) OVER (ORDER BY month_start) AS previous_revenue,
        ROUND((revenue - LAG(revenue, 1) OVER (ORDER BY month_start)) * 100
            / LAG(revenue, 1) OVER (ORDER BY month_start), 2) AS growth
    FROM monthly_revenue
),
growth_join AS (
    -- Growth calculated again without LAG, using the previous calendar month
    SELECT
        m.month_start,
        p.revenue AS previous_revenue,
        ROUND((m.revenue - p.revenue) * 100 / p.revenue, 2) AS growth
    FROM monthly_revenue AS m
    INNER JOIN monthly_revenue AS p ON p.month_start = m.month_start - INTERVAL 1 MONTH
),
rank_window AS (
    SELECT
        category_id,
        product_id,
        DENSE_RANK() OVER (PARTITION BY category_id ORDER BY revenue DESC) AS product_rank
    FROM product_revenue
),
rank_count AS (
    -- The same rank without a window function: 1 + the number of higher revenues
    SELECT
        a.category_id,
        a.product_id,
        1 + COUNT(DISTINCT b.revenue) AS product_rank
    FROM product_revenue AS a
    LEFT JOIN product_revenue AS b ON b.category_id = a.category_id AND b.revenue > a.revenue
    GROUP BY a.category_id, a.product_id
),
customer_types AS (
    SELECT
        IF(delivered_orders >= 2, 'Repeat', 'One-time') AS customer_type,
        COUNT(*) AS customers,
        SUM(total_spend) AS revenue
    FROM customer_totals
    GROUP BY IF(delivered_orders >= 2, 'Repeat', 'One-time')
),
order_groups AS (
    SELECT
        CASE
            WHEN delivered_orders = 1 THEN 1
            WHEN delivered_orders = 2 THEN 2
            WHEN delivered_orders <= 5 THEN 3
            WHEN delivered_orders <= 10 THEN 4
            ELSE 5
        END AS group_no,
        COUNT(*) AS customers,
        SUM(delivered_orders) AS delivered_orders,
        SUM(total_spend) AS revenue
    FROM customer_totals
    GROUP BY group_no
),
segment_totals AS (
    SELECT segment_name, COUNT(*) AS customers, SUM(monetary) AS revenue
    FROM rfm_segments
    GROUP BY segment_name
),
checks AS (
    -- Question 14
    SELECT 1 AS check_no, 'Final cumulative revenue = 46731004.20' AS check_name, 46731004.20 AS expected,
        (SELECT MAX(cumulative_revenue) FROM running_totals) AS found
    UNION ALL SELECT 2, 'Both final year-to-date totals = total revenue', (SELECT revenue FROM total),
        (SELECT SUM(year_to_date_revenue) FROM running_totals WHERE MONTH(month_start) = 12)

    -- Question 11
    UNION ALL SELECT 3, 'Months where LAG growth = self-join growth', 23,
        (SELECT COUNT(*)
         FROM growth_lag AS l
         INNER JOIN growth_join AS j ON j.month_start = l.month_start
         WHERE j.previous_revenue = l.previous_revenue AND j.growth = l.growth)

    -- Question 12
    UNION ALL SELECT 4, 'Categories with ranks 1, 2 and 3', 8,
        (SELECT COUNT(*)
         FROM (SELECT category_id
               FROM rank_window
               WHERE product_rank <= 3
               GROUP BY category_id
               HAVING COUNT(DISTINCT product_rank) = 3) AS complete_categories)
    UNION ALL SELECT 5, 'Products whose rank differs without window functions', 0,
        (SELECT COUNT(*)
         FROM rank_window AS w
         INNER JOIN rank_count AS n ON n.product_id = w.product_id
         WHERE n.product_rank <> w.product_rank)
    -- 0 means that no two products in a category have equal revenue
    UNION ALL SELECT 6, 'Tied products inside a category', 0,
        (SELECT COUNT(*)
         FROM (SELECT category_id, revenue
               FROM product_revenue
               GROUP BY category_id, revenue
               HAVING COUNT(*) > 1) AS ties)

    -- Question 13
    UNION ALL SELECT 7, 'One-time + repeat customers', 1607,
        (SELECT SUM(customers) FROM customer_types)
    UNION ALL SELECT 8, 'One-time + repeat revenue = total revenue', (SELECT revenue FROM total),
        (SELECT SUM(revenue) FROM customer_types)
    UNION ALL SELECT 9, 'Customers in the order groups', 1607,
        (SELECT SUM(customers) FROM order_groups)
    UNION ALL SELECT 10, 'Delivered orders in the order groups',
        (SELECT COUNT(*) FROM orders WHERE order_status = 'Delivered'),
        (SELECT SUM(delivered_orders) FROM order_groups)
    UNION ALL SELECT 11, 'Revenue in the order groups = total revenue', (SELECT revenue FROM total),
        (SELECT SUM(revenue) FROM order_groups)

    -- Question 15
    UNION ALL SELECT 12, 'Different customers in RFM', 1607,
        (SELECT COUNT(DISTINCT customer_id) FROM rfm_segments)
    -- Same number of rows and customers = each customer is in exactly one segment
    UNION ALL SELECT 13, 'RFM rows with a segment', 1607,
        (SELECT COUNT(segment_name) FROM rfm_segments)
    UNION ALL SELECT 14, 'Segment revenue = total revenue', (SELECT revenue FROM total),
        (SELECT SUM(revenue) FROM segment_totals)
    UNION ALL SELECT 15, 'Customers with a score outside 1 to 5', 0,
        (SELECT COUNT(*) FROM rfm_scores
         WHERE r_score NOT BETWEEN 1 AND 5 OR f_score NOT BETWEEN 1 AND 5 OR m_score NOT BETWEEN 1 AND 5)
    UNION ALL SELECT 16, 'Equal values with different scores (R + F + M)', 0,
        (SELECT COUNT(*) FROM (SELECT recency_days FROM rfm_scores
                               GROUP BY recency_days HAVING COUNT(DISTINCT r_score) > 1) AS r)
        + (SELECT COUNT(*) FROM (SELECT frequency FROM rfm_scores
                                 GROUP BY frequency HAVING COUNT(DISTINCT f_score) > 1) AS f)
        + (SELECT COUNT(*) FROM (SELECT monetary FROM rfm_scores
                                 GROUP BY monetary HAVING COUNT(DISTINCT m_score) > 1) AS m)
    UNION ALL SELECT 17, 'Customers with recency below 0', 0,
        (SELECT COUNT(*) FROM rfm_values WHERE recency_days < 0)
    UNION ALL SELECT 18, 'RFM customers + customers without a delivered order', 2000,
        (SELECT COUNT(*) FROM rfm_values)
        + (SELECT COUNT(*) FROM customers AS c
           WHERE NOT EXISTS (SELECT 1 FROM orders AS o
                             WHERE o.customer_id = c.customer_id AND o.order_status = 'Delivered'))
)
SELECT
    check_no,
    check_name,
    expected,
    found,
    IF(found = expected, 'PASS', 'FAIL') AS result
FROM checks
ORDER BY check_no;
