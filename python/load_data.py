"""
Step 2: Load the clean CSV into a SQLite database with 3 tables.

Creates hajuscreations.db in the project folder. Uses only Python's built-in
libraries (csv and sqlite3), so nothing needs to be installed.

Usage:  python python/load_data.py
"""
import csv
import sqlite3

DB_FILE = "hajuscreations.db"
CSV_FILE = "data/hajuscreations_sales_clean.csv"

def blank_to_none(value):
    """Empty cells in the CSV become NULL in the database."""
    return value if value != "" else None

# 1. Connect (this creates the .db file if it doesn't exist) and build the tables
conn = sqlite3.connect(DB_FILE)
with open("sql/01_schema.sql") as f:
    conn.executescript(f.read())

# 2. Read the CSV: each row becomes a dictionary like {"order_id": "O001", ...}
with open(CSV_FILE, newline="", encoding="utf-8") as f:
    rows = list(csv.DictReader(f))

product_ids = {}      # item_name -> product_id, so each product is added once
orders_added = set()  # order_ids already added

for row in rows:
    # 3. Add the product if it's new
    name = row["item_name"]
    if name not in product_ids:
        cur = conn.execute("INSERT INTO products (item_name, category) VALUES (?, ?)",
                           (name, blank_to_none(row["category"])))
        product_ids[name] = cur.lastrowid
    elif row["category"]:
        # Some sales of the same product were missing a category; keep the one we know
        conn.execute("UPDATE products SET category = ? WHERE product_id = ? AND category IS NULL",
                     (row["category"], product_ids[name]))

    # 4. Add the order once, even if it has several items
    if row["order_id"] not in orders_added:
        conn.execute("""INSERT INTO orders (order_id, order_date, order_time, channel,
                                            event_name, square_online_store, customer_key)
                        VALUES (?, ?, ?, ?, ?, ?, ?)""",
                     (row["order_id"], row["order_date"], row["order_time"], row["channel"],
                      blank_to_none(row["event_name"]),
                      1 if row["square_online_store"] == "True" else 0,
                      blank_to_none(row["customer_key"])))
        orders_added.add(row["order_id"])

    # 5. Add the line item, linked to its order and product
    conn.execute("""INSERT INTO order_items (order_id, product_id, qty, gross_sales, discount, net_sales)
                    VALUES (?, ?, ?, ?, ?, ?)""",
                 (row["order_id"], product_ids[name], float(row["qty"]),
                  float(row["gross_sales"]), float(row["discount"]), float(row["net_sales"])))

# 6. Save and print a quick check
conn.commit()
for table in ["products", "orders", "order_items"]:
    count = conn.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0]
    print(f"{table}: {count} rows")
conn.close()
