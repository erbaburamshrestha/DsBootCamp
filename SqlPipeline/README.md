# Pipeline 1 — SQL Medallion Architecture

An end-to-end data pipeline demo built with **PostgreSQL**, using an **e-commerce domain** (customers, products, orders). It follows the **Medallion Architecture** — a layered approach where data is progressively refined from raw ingestion through to business-ready analytics.

---

## 📁 Files

```
SqlPipeline/
├── ECommerceData/customers.csv               # Raw source — customer master data
├── ECommerceData/products.csv                # Raw source — product catalogue
├── ECommerceData/orders.csv                  # Raw source — transactional orders
└── SqlFile/edallion.sql     # Full pipeline: Bronze → Silver → Gold
```

---

## 🗄️ Data Model

The three CSV files form a simple relational schema:

```
customers (customer_id PK)
    │
    └──< orders (order_id PK, customer_id FK, product_id FK) >──── products (product_id PK)
```

| File | Rows | Primary Key | Description |
|---|---|---|---|
| `customers.csv` | 15 | `customer_id` | Customer profile and location |
| `products.csv` | 15 | `product_id` | Product name, category, price, stock |
| `orders.csv` | 22 | `order_id` | Purchase transactions |

### Intentional Data Quality Issues

The raw files contain dirty data — the Silver layer catches and rejects them:

| Dataset | Issue | Example |
|---|---|---|
| `customers.csv` | Missing phone number | C011 has no phone |
| `customers.csv` | NULL age values | C012, C014 |
| `products.csv` | Negative price | P014 has `price = -5.00` |
| `products.csv` | NULL stock quantity | P013 |
| `orders.csv` | Orphan customer FK | C999 does not exist |
| `orders.csv` | Orphan product FK | P099 does not exist |
| `orders.csv` | NULL quantity | O021 |
| `orders.csv` | Negative discount | O022 has `discount_pct = -10` |

---

## 🏗️ Medallion Architecture

### 🥉 Bronze — Raw Ingestion

> **Goal:** Load data exactly as it arrives. No transformations. Preserve everything.

- All columns stored as `TEXT` to avoid type-casting failures on dirty data
- `ingested_at TIMESTAMPTZ DEFAULT NOW()` stamps every row with load time
- Serves as the permanent audit trail of what was received

```sql
CREATE TABLE IF NOT EXISTS bronze_customers (
    customer_id TEXT,
    first_name  TEXT,
    ...
    ingested_at TIMESTAMPTZ DEFAULT NOW()
);
```

Load CSVs with `\COPY` from the `psql` shell:

```sql
\COPY bronze_customers FROM 'customers.csv' WITH (FORMAT csv, HEADER true);
\COPY bronze_products  FROM 'products.csv'  WITH (FORMAT csv, HEADER true);
\COPY bronze_orders    FROM 'orders.csv'    WITH (FORMAT csv, HEADER true);
```

**Row counts after ingestion:**

| Table | Rows |
|---|---|
| `bronze_customers` | 15 |
| `bronze_products` | 15 |
| `bronze_orders` | 22 |

---

### 🥈 Silver — Cleansed & Validated

> **Goal:** Cast types, handle NULLs, reject invalid rows, enforce referential integrity.

PostgreSQL-specific casting syntax is used throughout (`value::TYPE` instead of `CAST(value AS TYPE)`).

**`silver_customers`**
- Drop rows where `customer_id` is NULL
- Validate email contains `@`
- Cast `signup_date` using `::DATE`
- Cast `age` using `::INTEGER`; treat `'NULL'` string as SQL NULL
- Allow NULL phone (some customers genuinely have none)

**`silver_products`**
- Drop rows where `price::NUMERIC <= 0` — rejects P014 (price = −5.00)
- Cast `stock_quantity::INTEGER`; allow NULL
- Cast `created_date::DATE`
- Use `NUMERIC(10,2)` for price precision

**`silver_orders`**
- Drop rows where quantity is the string `'NULL'` or zero
- Clamp negative `discount_pct` to `0`
- Reject orders whose `customer_id` is not in `silver_customers` (C999 dropped)
- Reject orders whose `product_id` is not in `silver_products` (P099 dropped)
- Foreign keys declared with `REFERENCES` for DB-level integrity

**Row counts after cleaning:**

| Table | Bronze | Silver | Dropped |
|---|---|---|---|
| customers | 15 | 15 | 0 (NULLs kept as nullable fields) |
| products | 15 | 14 | 1 (negative price) |
| orders | 22 | 18 | 4 (orphan FKs, NULL quantity, bad discount clamped) |

---

### 🥇 Gold — Business-Ready Analytics

> **Goal:** Aggregated, denormalised views ready for dashboards and reports.

Views use `CREATE OR REPLACE VIEW` (PostgreSQL syntax).

#### `gold_revenue_by_category`
Revenue grouped by product category, for completed orders only.

| Column | Description |
|---|---|
| `category` | Product category |
| `total_orders` | Number of completed orders |
| `units_sold` | Total quantity sold |
| `net_revenue` | Revenue after discounts |

#### `gold_customer_clv`
Customer Lifetime Value — total spend per customer.

| Column | Description |
|---|---|
| `full_name` | Customer full name (concatenated with `\|\|`) |
| `country` | Country of residence |
| `total_orders` | Number of completed orders |
| `lifetime_value` | Total net spend |
| `first_purchase` | Date of first order |
| `last_purchase` | Date of most recent order |

#### `gold_monthly_sales`
Month-by-month sales trend using `TO_CHAR(date, 'YYYY-MM')`.

| Column | Description |
|---|---|
| `month` | Year-month string (e.g. `2023-03`) |
| `orders_placed` | Orders in that month |
| `unique_customers` | Distinct buyers |
| `monthly_revenue` | Net revenue for the month |

---

## 🚀 How to Run

### Prerequisites

- PostgreSQL 13 or later
- A database and user with `CREATE TABLE` privileges

### Step 1 — Create a database

```bash
createdb ecommerce_demo
psql ecommerce_demo
```

### Step 2 — Run the pipeline

```bash
psql -d ecommerce_demo -f pipeline1_medallion.sql
```

Or from inside `psql`:

```sql
\i pipeline1_medallion.sql
```

### Step 3 — Load the CSVs (from the psql shell)

```sql
\COPY bronze_customers FROM 'customers.csv' WITH (FORMAT csv, HEADER true);
\COPY bronze_products  FROM 'products.csv'  WITH (FORMAT csv, HEADER true);
\COPY bronze_orders    FROM 'orders.csv'    WITH (FORMAT csv, HEADER true);
```

> **Note:** Use `\COPY` (backslash) in `psql` — it runs client-side and works with relative paths. The server-side `COPY` command requires an absolute path and superuser privileges.

### Step 4 — Query the Gold layer

```sql
SELECT * FROM gold_revenue_by_category;
SELECT * FROM gold_customer_clv        LIMIT 5;
SELECT * FROM gold_monthly_sales;
```

### Step 5 — Run the audit

```sql
-- Included at the bottom of pipeline1_medallion.sql
SELECT 'bronze_customers' AS table_name, COUNT(*) AS row_count FROM bronze_customers
UNION ALL
SELECT 'silver_customers', COUNT(*) FROM silver_customers
...
```

---

## 🔑 PostgreSQL vs SQLite — Key Differences

| Feature | SQLite (old) | PostgreSQL (this file) |
|---|---|---|
| Current timestamp | `datetime('now')` | `NOW()` |
| Timestamp type | `TEXT` | `TIMESTAMPTZ` |
| Date casting | `DATE(value)` | `value::DATE` |
| Type casting | `CAST(x AS TYPE)` | `x::TYPE` |
| Decimal type | `REAL` | `NUMERIC(10,2)` |
| Create view | `CREATE VIEW IF NOT EXISTS` | `CREATE OR REPLACE VIEW` |
| Date formatting | `STRFTIME('%Y-%m', date)` | `TO_CHAR(date, 'YYYY-MM')` |
| NULL ordering | default | `ORDER BY ... NULLS LAST` |

---

## 📐 Layer Summary

```
RAW CSV FILES
     │
     ▼
┌─────────────────────────────────┐
│  🥉 BRONZE                      │
│  Raw tables, all TEXT columns   │
│  \COPY from CSV, no changes     │
│  ingested_at TIMESTAMPTZ        │
└────────────────┬────────────────┘
                 │  ::DATE, ::INTEGER, ::NUMERIC
                 │  NULL checks, FK validation
                 ▼
┌─────────────────────────────────┐
│  🥈 SILVER                      │
│  Typed columns, REFERENCES FKs  │
│  Bad rows excluded via WHERE    │
│  cleaned_at TIMESTAMPTZ         │
└────────────────┬────────────────┘
                 │  JOIN, GROUP BY, ROUND, TO_CHAR
                 ▼
┌─────────────────────────────────┐
│  🥇 GOLD                        │
│  CREATE OR REPLACE VIEW         │
│  Revenue, CLV, Monthly trends   │
└─────────────────────────────────┘
```
