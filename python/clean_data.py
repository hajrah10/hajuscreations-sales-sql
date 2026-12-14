"""
Step 1: Clean the raw Square "Items Detail" exports.

The raw exports are NOT in this repo because they contain customer names,
emails and card details. This script turns them into data/hajuscreations_sales_clean.csv,
which is anonymized and safe to share.

Usage:  python python/clean_data.py path/to/raw_exports_folder
"""
import glob
import sys
import pandas as pd

raw_folder = sys.argv[1] if len(sys.argv) > 1 else "raw_exports"

# 1. Read the exports and stack them into one table
files = sorted(glob.glob(f"{raw_folder}/*items-*.csv"))
df = pd.concat([pd.read_csv(f, dtype=str, keep_default_na=False) for f in files],
               ignore_index=True)
print(f"Raw rows: {len(df)}")

# 2. Turn money text like "$4.99" or "-$6.00" into numbers
def to_number(text):
    return float(text.replace("$", "").replace(",", "")) if text else 0.0

for col in ["Gross Sales", "Discounts", "Net Sales"]:
    df[col] = df[col].map(to_number)
df["Qty"] = df["Qty"].astype(float)

# 3. Remove rows that aren't real store sales, keeping a log of what was removed
removed = []

def remove(rows_to_drop, reason):
    global df
    for _, row in df[rows_to_drop].iterrows():
        removed.append({"date": row["Date"], "item": row["Item"],
                        "net_sales": row["Net Sales"], "reason": reason})
    df = df[~rows_to_drop]

# Refunds, plus the original sale each refund cancelled (matched by Payment ID)
refunded_payments = set(df.loc[df["Event Type"] == "Refund", "Payment ID"])
remove(df["Payment ID"].isin(refunded_payments), "refund or refunded sale")
# Test transactions
remove(df["Item"] == "Test invoice", "test invoice")
remove(df["Net Sales"] < 1.00, "test charge under $1")
remove(df["Channel"] == "Payment Links", "test payment link")
# Commission work (not store sales)
commission = (df["Notes"].str.contains("6th grade|Installment", case=False)
              | (df["Item"] == "Custom Mug Wrap Designs"))
remove(commission, "commission work")

# 4. Label each sale's channel
popup_days = {"2023-08-06", "2024-10-27"}   # Klyde Warren Park pop-ups
event_days = {"2026-04-14", "2026-04-20"}   # other in-person events

def channel(date):
    if date in popup_days:
        return "pop-up"
    if date in event_days:
        return "in-person event"
    return "online"

df["channel"] = df["Date"].map(channel)
df["event_name"] = df["Date"].map(lambda d: "Klyde Warren Park" if d in popup_days else "")
df["square_online_store"] = (df["Channel"] == "HajusCreations") & (df["channel"] == "online")

# 5. Anonymize: replace Square customer IDs with C001, C002... and transaction IDs with O001...
df = df.sort_values(["Date", "Time"])
customers = [c for c in dict.fromkeys(df["Customer ID"]) if c]
customer_key = {c: f"C{i:03d}" for i, c in enumerate(customers, start=1)}
orders = list(dict.fromkeys(df["Transaction ID"]))
order_key = {t: f"O{i:03d}" for i, t in enumerate(orders, start=1)}

# 6. Keep only the columns needed (no names, emails, card info or Square IDs)
clean = pd.DataFrame({
    "order_id": df["Transaction ID"].map(order_key),
    "order_date": df["Date"],
    "order_time": df["Time"],
    "channel": df["channel"],
    "event_name": df["event_name"],
    "square_online_store": df["square_online_store"],
    "customer_key": df["Customer ID"].map(customer_key).fillna(""),
    "category": df["Category"].replace("None", ""),
    "item_name": df["Item"],
    "qty": df["Qty"],
    "gross_sales": df["Gross Sales"],
    "discount": df["Discounts"],
    "net_sales": df["Net Sales"],
})

clean.to_csv("data/hajuscreations_sales_clean.csv", index=False)
pd.DataFrame(removed).to_csv("data/removed_rows_log.csv", index=False)
print(f"Removed rows: {len(removed)}")
print(f"Clean rows: {len(clean)} | Orders: {clean['order_id'].nunique()} "
      f"| Net sales: ${clean['net_sales'].sum():.2f}")
