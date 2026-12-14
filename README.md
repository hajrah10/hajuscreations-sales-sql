# HajusCreations Sales Analysis (SQL + Python)

A beginner data project using real sales data from **HajusCreations**, the small handmade-goods business I started at age 12 (stickers, cards, tote bags, mini journals, water bottles).

I cleaned Square sales exports from a selected period (Sep 2022 to Apr 2026), organized them into a 3-table SQLite database, and used SQL to answer questions about my business.

![Net sales by channel](images/sales_by_channel.png)

## Questions
1. Which sales channel brings in the most money: online orders, park pop-ups, or in-person events?
2. How productive is an in-person selling day (sales per hour)?
3. How did sales compare across years?
4. Which products and categories sell best?
5. Do repeat customers spend more?
6. What price points do in-person customers buy at?
7. How much of the sales data is missing product names?

## Key findings
- **In-person events are the strongest channel.** Two events in April 2026 brought in $360, which is 47% of all revenue, at about $63 to $74 per hour. The October 2024 park pop-up made about $11 per hour.
- **Most in-person orders are small.** 52% of pop-up and event orders were $5 to $6.99. A bundle deal could push more orders above $7.
- **63% of revenue has no product name.** Every 2026 event sale was rung up as "Custom Amount," so it's unknown which products sold. Adding products to the Square catalog before events would fix this.
- **Repeat customers spend more.** 9 of 28 tracked customers ordered more than once and spent about $17 each, compared with about $10 for one-time customers. Only 41 of 108 orders have a customer attached, though.

Full results for all 10 queries: [`results/query_results.md`](results/query_results.md)

## Data
- **Source:** Square "Items Detail" sales exports, 160 raw rows
- **Analysis period:** Sep 2022 to Apr 2026
- **After cleaning:** 129 line items, 108 orders, $768.38 net sales
- The raw exports are **not** included because they contain customer names, emails and card details.

### Cleaning rules
| Removed | Rows | Why |
|---|---|---|
| Refunds and the sales they cancelled (including a refunded test invoice) | 18 | Not completed sales |
| Test charges (under $1, plus my own payment-link test) | 9 | Not real customers |
| Commission work (illustration project, mug wrap designs) | 4 | Freelance work, not store sales |

I also:
- Labeled every order's **channel**: `online`, `pop-up` (Klyde Warren Park, 2 days), or `in-person event` (2 days in April 2026)
- Replaced customer and transaction IDs with anonymous keys (`C001`, `O001`...)
- Checked suspected duplicate charges against what I knew about the business. They were real repeat purchases, so I kept them.

Removed-rows log: [`data/removed_rows_log.csv`](data/removed_rows_log.csv)

## Database design
The clean CSV repeats order details (date, channel, customer) on every item in an order. I split it into 3 tables so each fact is stored once:

```mermaid
erDiagram
    orders ||--|{ order_items : contains
    products ||--o{ order_items : "sold as"
    orders {
        TEXT order_id PK
        TEXT order_date
        TEXT order_time
        TEXT channel
        TEXT event_name
        INTEGER square_online_store
        TEXT customer_key
    }
    order_items {
        INTEGER order_item_id PK
        TEXT order_id FK
        INTEGER product_id FK
        REAL qty
        REAL gross_sales
        REAL discount
        REAL net_sales
    }
    products {
        INTEGER product_id PK
        TEXT item_name
        TEXT category
    }
```

A view called `sales` joins the 3 tables back together for simpler queries.

## SQL used
`SELECT` / `WHERE` / `GROUP BY` / `ORDER BY`, aggregate functions (`SUM`, `COUNT`, `AVG`), `JOIN`, `HAVING`, `CASE WHEN`, CTEs (`WITH`), window functions (`SUM() OVER ()`, `LAG()`), and a view.

## Files
| File | What it does |
|---|---|
| `python/clean_data.py` | Cleans the raw Square exports into the anonymized CSV |
| `sql/01_schema.sql` | Creates the 3 tables and the `sales` view |
| `python/load_data.py` | Loads the CSV into a SQLite database (`hajuscreations.db`) |
| `sql/02_analysis_queries.sql` | 10 analysis queries, each with a comment explaining it |
| `python/run_queries.py` | Runs every query, saves the results and makes the chart |

## How to run
```bash
pip install matplotlib                # only needed for the chart
python python/load_data.py            # builds hajuscreations.db
python python/run_queries.py          # writes results/query_results.md and the chart
```
You can also open `hajuscreations.db` in [DB Browser for SQLite](https://sqlitebrowser.org/) and run the queries from `sql/02_analysis_queries.sql` yourself.

## Limits
- Small sample: 108 orders.
- Sales per hour uses the time from the first to the last sale, not actual booth hours.
- The names of the two April 2026 events weren't recorded in Square.

## How this was built
I built this with help from Claude (AI). I set the cleaning rules and channel labels from my own knowledge of the business and used Claude to help write the Python and SQL. I'm currently learning SQL fundamentals on my own.
