-- HajusCreations sales database (SQLite)
-- The clean CSV has one row per item sold. That repeats the same order details
-- (date, channel, customer) on every row of a multi-item order, and repeats each
-- product's category on every sale. Splitting it into 3 tables stores each fact once.
--
--   products     one row per product
--   orders       one row per order (checkout)
--   order_items  one row per product in an order; links orders and products

DROP VIEW  IF EXISTS sales;
DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS products;

CREATE TABLE products (
    product_id   INTEGER PRIMARY KEY,          -- auto-numbered 1, 2, 3...
    item_name    TEXT NOT NULL UNIQUE,
    category     TEXT                          -- NULL when Square had no category
);

CREATE TABLE orders (
    order_id             TEXT PRIMARY KEY,     -- O001, O002...
    order_date           TEXT NOT NULL,        -- YYYY-MM-DD
    order_time           TEXT NOT NULL,        -- HH:MM:SS
    channel              TEXT NOT NULL CHECK (channel IN ('online', 'pop-up', 'in-person event')),
    event_name           TEXT,
    square_online_store  INTEGER NOT NULL,     -- 1 = sold through the Square Online website
    customer_key         TEXT                  -- anonymous C001, C002...; NULL if no customer saved
);

CREATE TABLE order_items (
    order_item_id  INTEGER PRIMARY KEY,
    order_id       TEXT    NOT NULL REFERENCES orders(order_id),
    product_id     INTEGER NOT NULL REFERENCES products(product_id),
    qty            REAL    NOT NULL,
    gross_sales    REAL    NOT NULL,
    discount       REAL    NOT NULL,
    net_sales      REAL    NOT NULL
);

-- A view joins the 3 tables back into one flat table called "sales",
-- so simple analysis queries don't need to repeat the JOINs every time.
CREATE VIEW sales AS
SELECT o.order_id, o.order_date, o.order_time, o.channel, o.event_name,
       o.square_online_store, o.customer_key,
       p.category, p.item_name,
       oi.qty, oi.gross_sales, oi.discount, oi.net_sales
FROM order_items AS oi
JOIN orders   AS o ON oi.order_id   = o.order_id
JOIN products AS p ON oi.product_id = p.product_id;
