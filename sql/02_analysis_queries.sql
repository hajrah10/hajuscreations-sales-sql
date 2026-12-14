-- HajusCreations sales analysis (SQLite)
-- Run python/load_data.py first to build hajuscreations.db.
-- Queries 1-8 use the "sales" view (the 3 tables joined into one flat table).
-- Queries 9-10 query the 3 tables directly with JOINs.
-- Each query starts with a numbered title line so python/run_queries.py can split them.

-- Q1. Business snapshot
-- COUNT(DISTINCT order_id) counts orders, not line items,
-- because one order can have several rows.
SELECT COUNT(*)                                            AS line_items,
       COUNT(DISTINCT order_id)                            AS orders,
       ROUND(SUM(gross_sales), 2)                          AS gross_sales,
       ROUND(SUM(discount), 2)                             AS discounts,
       ROUND(SUM(net_sales), 2)                            AS net_sales,
       ROUND(SUM(net_sales) / COUNT(DISTINCT order_id), 2) AS avg_order_value
FROM sales;

-- Q2. Revenue, orders, average order value and revenue share by channel
-- GROUP BY channel totals each sales channel. The window function SUM(...) OVER ()
-- adds up all channels so each row can show its share of the total.
SELECT channel,
       COUNT(DISTINCT order_id)                                        AS orders,
       ROUND(SUM(net_sales), 2)                                        AS net_sales,
       ROUND(SUM(net_sales) / COUNT(DISTINCT order_id), 2)             AS avg_order_value,
       ROUND(100.0 * SUM(net_sales) / SUM(SUM(net_sales)) OVER (), 1)  AS pct_of_revenue
FROM sales
GROUP BY channel
ORDER BY net_sales DESC;

-- Q3. In-person selling days: revenue and sales per hour
-- Looks only at pop-ups and events. The selling window is estimated from the first to
-- the last sale of the day, so sales per hour is a rough measure.
SELECT order_date,
       channel,
       COALESCE(event_name, 'Event (name TBD)')            AS event,
       COUNT(DISTINCT order_id)                            AS orders,
       ROUND(SUM(net_sales), 2)                            AS net_sales,
       MIN(order_time)                                     AS first_sale,
       MAX(order_time)                                     AS last_sale,
       ROUND(SUM(net_sales) /
             ((julianday(MAX(order_time)) - julianday(MIN(order_time))) * 24), 2) AS sales_per_hour
FROM sales
WHERE channel IN ('pop-up', 'in-person event')
GROUP BY order_date, channel, event_name
ORDER BY order_date;

-- Q4. Revenue by year with change from the previous year in the data (CTE + LAG)
-- The CTE totals each year first. LAG() pulls the previous year's total onto the
-- same row so the change can be calculated.
WITH yearly AS (
    SELECT strftime('%Y', order_date)   AS year,
           COUNT(DISTINCT order_id)     AS orders,
           ROUND(SUM(net_sales), 2)     AS net_sales
    FROM sales
    GROUP BY year
)
SELECT year,
       orders,
       net_sales,
       LAG(net_sales) OVER (ORDER BY year)                        AS prev_year_sales,
       ROUND(net_sales - LAG(net_sales) OVER (ORDER BY year), 2)  AS change
FROM yearly
ORDER BY year;

-- Q5. Top named products (excluding "Custom Amount")
-- "Custom Amount" is a manual price typed into Square with no product name, so it is
-- left out to rank the real products by revenue and units sold.
SELECT item_name,
       COALESCE(category, 'Uncategorized')  AS category,
       SUM(qty)                             AS units,
       ROUND(SUM(net_sales), 2)             AS net_sales
FROM sales
WHERE item_name <> 'Custom Amount'
GROUP BY item_name, category
ORDER BY net_sales DESC, units DESC
LIMIT 10;

-- Q6. Data quality check: how much revenue has no product name?
-- CASE WHEN splits each channel's revenue into named items vs "Custom Amount" entries.
SELECT channel,
       ROUND(SUM(CASE WHEN item_name = 'Custom Amount' THEN net_sales ELSE 0 END), 2) AS custom_amount_sales,
       ROUND(SUM(net_sales), 2)                                                       AS total_sales,
       ROUND(100.0 * SUM(CASE WHEN item_name = 'Custom Amount' THEN net_sales ELSE 0 END)
             / SUM(net_sales), 1)                                                     AS pct_unnamed
FROM sales
GROUP BY channel
ORDER BY pct_unnamed DESC;

-- Q7. Repeat vs. one-time customers (CTE)
-- Only orders with a customer attached can be tracked. The CTE counts orders and spend
-- per customer, and the outer query compares one-time and repeat buyers.
WITH customer_orders AS (
    SELECT customer_key,
           COUNT(DISTINCT order_id)  AS orders,
           SUM(net_sales)            AS spend
    FROM sales
    WHERE customer_key IS NOT NULL
    GROUP BY customer_key
)
SELECT CASE WHEN orders >= 2 THEN 'Repeat (2+ orders)' ELSE 'One-time' END AS customer_type,
       COUNT(*)                         AS customers,
       SUM(orders)                      AS orders,
       ROUND(SUM(spend), 2)             AS net_sales,
       ROUND(SUM(spend) / COUNT(*), 2)  AS sales_per_customer
FROM customer_orders
GROUP BY customer_type;

-- Q8. Order size bands for in-person sales (CASE buckets)
-- Totals each pop-up or event order, then sorts orders into price bands.
WITH order_totals AS (
    SELECT order_id, SUM(net_sales) AS order_total
    FROM sales
    WHERE channel IN ('pop-up', 'in-person event')
    GROUP BY order_id
)
SELECT CASE WHEN order_total < 5  THEN '1) Under $5'
            WHEN order_total < 7  THEN '2) $5 to $6.99'
            WHEN order_total < 10 THEN '3) $7 to $9.99'
            ELSE                       '4) $10 and up' END AS order_size,
       COUNT(*)                                            AS orders,
       ROUND(SUM(order_total), 2)                          AS net_sales,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)  AS pct_of_orders
FROM order_totals
GROUP BY order_size
ORDER BY order_size;

-- Q9. Category performance (JOIN across all 3 tables)
-- order_items holds the money, products holds the category, orders holds the channel.
-- Excludes "Custom Amount" because it has no category.
SELECT COALESCE(p.category, 'Uncategorized')  AS category,
       COUNT(DISTINCT p.product_id)           AS products,
       SUM(oi.qty)                            AS units,
       ROUND(SUM(oi.net_sales), 2)            AS net_sales,
       SUM(CASE WHEN o.channel = 'online' THEN oi.qty ELSE 0 END) AS units_online,
       SUM(CASE WHEN o.channel <> 'online' THEN oi.qty ELSE 0 END) AS units_in_person
FROM order_items AS oi
JOIN products AS p ON oi.product_id = p.product_id
JOIN orders   AS o ON oi.order_id   = o.order_id
WHERE p.item_name <> 'Custom Amount'
GROUP BY category
ORDER BY net_sales DESC;

-- Q10. Products that sold both online and in person (JOIN + HAVING)
-- HAVING filters groups after GROUP BY: keeps only products sold in 2+ channels.
SELECT p.item_name,
       COUNT(DISTINCT o.channel)          AS channels,
       GROUP_CONCAT(DISTINCT o.channel)   AS sold_in,
       SUM(oi.qty)                        AS units
FROM order_items AS oi
JOIN products AS p ON oi.product_id = p.product_id
JOIN orders   AS o ON oi.order_id   = o.order_id
WHERE p.item_name <> 'Custom Amount'
GROUP BY p.item_name
HAVING COUNT(DISTINCT o.channel) >= 2
ORDER BY units DESC;
