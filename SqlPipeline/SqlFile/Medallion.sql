-- ============================================================
--   DATA PIPELINE DEMO — PIPELINE 1: SQL
--   Architecture: Medallion (Bronze → Silver → Gold)
--   Database: PostgreSQL
-- ============================================================

-- ============================================================
-- 🥉 BRONZE LAYER — Raw Ingestion (as-is from CSV)
--    No transformations. Preserve everything, even dirty data.
-- ============================================================


CREATE TABLE IF NOT EXISTS bronze_customers (
    customer_id    TEXT,
    first_name     TEXT,
    last_name      TEXT,
    email          TEXT,
    phone          TEXT,
    city           TEXT,
    country        TEXT,
    signup_date    TEXT,
    age            TEXT,           -- kept as TEXT to ingest NULLs gracefully
    ingested_at    TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS bronze_products (
    product_id     TEXT,
    product_name   TEXT,
    category       TEXT,
    price          TEXT,           -- kept TEXT; contains a bad negative value
    stock_quantity TEXT,
    supplier       TEXT,
    created_date   TEXT,
    ingested_at    TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS bronze_orders (
    order_id       TEXT,
    customer_id    TEXT,
    product_id     TEXT,
    quantity       TEXT,
    order_date     TEXT,
    status         TEXT,
    payment_method TEXT,
    discount_pct   TEXT,
    ingested_at    TIMESTAMPTZ DEFAULT NOW()
);

-- ── Insert raw customer data ───────────────────────────────
INSERT INTO bronze_customers (customer_id, first_name, last_name, email, phone, city, country, signup_date, age) VALUES
('C001', 'Alice',   'Johnson',  'alice.johnson@email.com', '+1-555-0101',  'New York',       'USA',          '2022-01-15', '28'),
('C002', 'Bob',     'Smith',    'bob.smith@email.com',     '+1-555-0102',  'Los Angeles',    'USA',          '2022-02-20', '35'),
('C003', 'Carol',   'Williams', 'carol.w@email.com',       '+44-555-0103', 'London',         'UK',           '2022-03-10', '42'),
('C004', 'David',   'Brown',    'david.brown@email.com',   '+1-555-0104',  'Chicago',        'USA',          '2022-04-05', '29'),
('C005', 'Eva',     'Martinez', 'eva.m@email.com',         '+34-555-0105', 'Madrid',         'Spain',        '2022-05-18', '31'),
('C006', 'Frank',   'Lee',      'frank.lee@email.com',     '+1-555-0106',  'San Francisco',  'USA',          '2022-06-22', '45'),
('C007', 'Grace',   'Kim',      'grace.kim@email.com',     '+82-555-0107', 'Seoul',          'South Korea',  '2022-07-14', '26'),
('C008', 'Henry',   'Wilson',   'henry.w@email.com',       '+1-555-0108',  'Houston',        'USA',          '2022-08-09', '38'),
('C009', 'Iris',    'Chen',     'iris.chen@email.com',     '+86-555-0109', 'Shanghai',       'China',        '2022-09-30', '33'),
('C010', 'Jack',    'Davis',    'jack.davis@email.com',    '+1-555-0110',  'Phoenix',        'USA',          '2022-10-11', '40'),
('C011', 'Kara',    'Lopez',    'kara.l@email.com',        NULL,           'Miami',          'USA',          '2022-11-05', '27'),   -- missing phone
('C012', 'Liam',    'Taylor',   'liam.t@email.com',        '+1-555-0112',  'Boston',         'USA',          '2022-12-20', 'NULL'), -- NULL age
('C013', 'Mia',     'Anderson', 'mia.a@email.com',         '+49-555-0113', 'Berlin',         'Germany',      '2023-01-08', '36'),
('C014', 'Noah',    'Thomas',   'noah.t@email.com',        '+1-555-0114',  'Seattle',        'USA',          '2023-02-14', 'NULL'), -- NULL age
('C015', 'Olivia',  'Harris',   'olivia.h@email.com',      '+33-555-0115', 'Paris',          'France',       '2023-03-25', '30');

-- ── Insert raw product data ────────────────────────────────
INSERT INTO bronze_products (product_id, product_name, category, price, stock_quantity, supplier, created_date) VALUES
('P001', 'Wireless Headphones',  'Electronics', '79.99',  '150',  'TechCorp',  '2021-06-01'),
('P002', 'Running Shoes',        'Sports',      '59.99',  '200',  'SportWorld','2021-07-15'),
('P003', 'Coffee Maker',         'Kitchen',     '49.99',  '80',   'HomeGoods', '2021-08-20'),
('P004', 'Python Programming Book','Books',     '39.99',  '300',  'EduPress',  '2021-09-10'),
('P005', 'Yoga Mat',             'Sports',      '29.99',  '120',  'SportWorld','2021-10-05'),
('P006', 'Bluetooth Speaker',    'Electronics', '49.99',  '90',   'TechCorp',  '2021-11-12'),
('P007', 'Desk Lamp',            'Home',        '24.99',  '175',  'HomeGoods', '2021-12-01'),
('P008', 'Water Bottle',         'Sports',      '19.99',  '400',  'SportWorld','2022-01-18'),
('P009', 'Mechanical Keyboard',  'Electronics', '129.99', '60',   'TechCorp',  '2022-02-22'),
('P010', 'Notebook Set',         'Stationery',  '14.99',  '500',  'EduPress',  '2022-03-30'),
('P011', 'Smart Watch',          'Electronics', '199.99', '45',   'TechCorp',  '2022-04-10'),
('P012', 'Cooking Pan Set',      'Kitchen',     '89.99',  '70',   'HomeGoods', '2022-05-05'),
('P013', 'Resistance Bands',     'Sports',      '24.99',  'NULL', 'SportWorld','2022-06-14'), -- NULL stock
('P014', 'USB-C Hub',            'Electronics', '-5.00',  '110',  'TechCorp',  '2022-07-20'), -- negative price
('P015', 'Journal',              'Stationery',  '12.99',  '600',  'EduPress',  '2022-08-08');

-- ── Insert raw order data ──────────────────────────────────
INSERT INTO bronze_orders (order_id, customer_id, product_id, quantity, order_date, status, payment_method, discount_pct) VALUES
('O001', 'C001', 'P001', '1',    '2023-01-10', 'completed', 'credit_card', '0'),
('O002', 'C002', 'P003', '2',    '2023-01-12', 'completed', 'paypal',      '5'),
('O003', 'C003', 'P009', '1',    '2023-01-15', 'completed', 'credit_card', '10'),
('O004', 'C004', 'P005', '3',    '2023-01-18', 'cancelled', 'debit_card',  '0'),
('O005', 'C005', 'P002', '1',    '2023-01-20', 'completed', 'credit_card', '0'),
('O006', 'C001', 'P006', '1',    '2023-02-02', 'completed', 'credit_card', '0'),
('O007', 'C006', 'P011', '1',    '2023-02-05', 'pending',   'credit_card', '0'),
('O008', 'C007', 'P008', '4',    '2023-02-10', 'completed', 'paypal',      '0'),
('O009', 'C008', 'P004', '2',    '2023-02-14', 'completed', 'debit_card',  '15'),
('O010', 'C009', 'P010', '5',    '2023-02-20', 'completed', 'credit_card', '0'),
('O011', 'C010', 'P007', '1',    '2023-03-01', 'completed', 'paypal',      '5'),
('O012', 'C011', 'P002', '2',    '2023-03-05', 'completed', 'credit_card', '0'),
('O013', 'C012', 'P013', '1',    '2023-03-10', 'pending',   'credit_card', '0'),
('O014', 'C013', 'P012', '1',    '2023-03-15', 'completed', 'credit_card', '20'),
('O015', 'C014', 'P015', '3',    '2023-03-20', 'completed', 'paypal',      '0'),
('O016', 'C015', 'P001', '1',    '2023-03-25', 'cancelled', 'debit_card',  '0'),
('O017', 'C002', 'P011', '1',    '2023-04-01', 'completed', 'credit_card', '10'),
('O018', 'C003', 'P014', '2',    '2023-04-05', 'completed', 'paypal',      '0'),
('O019', 'C999', 'P001', '1',    '2023-04-08', 'completed', 'credit_card', '0'),  -- orphan customer
('O020', 'C005', 'P099', '1',    '2023-04-10', 'completed', 'credit_card', '0'),  -- orphan product
('O021', 'C001', 'P003', 'NULL', '2023-04-12', 'completed', 'credit_card', '0'),  -- NULL quantity
('O022', 'C006', 'P006', '1',    '2023-04-15', 'completed', 'credit_card', '-10');-- negative discount


-- Or Import these CSVs directly into the bronze tables using your database's bulk import tools (e.g., COPY in PostgreSQL) for faster ingestion in a real-world scenario.
-- For example:
-- COPY bronze_customers FROM '/path/to/customers.csv' WITH (FORMAT csv, HEADER true);
-- COPY bronze_products FROM '/path/to/products.csv' WITH (FORMAT csv, HEADER true);
-- COPY bronze_orders FROM '/path/to/orders.csv' WITH (FORMAT csv, HEADER true);


-- ============================================================
-- 🥈 SILVER LAYER — Cleansed & Validated
--    Cast types, handle NULLs, reject bad rows, enforce FKs
-- ============================================================

CREATE TABLE IF NOT EXISTS silver_customers (
    customer_id  TEXT PRIMARY KEY,
    first_name   TEXT NOT NULL,
    last_name    TEXT NOT NULL,
    email        TEXT NOT NULL,
    phone        TEXT,                      -- nullable; some records missing
    city         TEXT NOT NULL,
    country      TEXT NOT NULL,
    signup_date  DATE NOT NULL,
    age          INTEGER,                   -- nullable (two records were NULL)
    cleaned_at   TIMESTAMPTZ DEFAULT NOW()
);

INSERT INTO silver_customers (
    customer_id, first_name, last_name, email,
    phone, city, country, signup_date, age
)
SELECT
    customer_id,
    first_name,
    last_name,
    email,
    NULLIF(TRIM(phone), '')             AS phone,
    city,
    country,
    signup_date::DATE                   AS signup_date,
    CASE
        WHEN age IN ('NULL', '')
          OR age IS NULL THEN NULL
        ELSE age::INTEGER
    END                                 AS age
FROM bronze_customers
WHERE
    customer_id IS NOT NULL
    AND email    LIKE '%@%'             -- basic email validation
    AND signup_date IS NOT NULL;


CREATE TABLE IF NOT EXISTS silver_products (
    product_id     TEXT PRIMARY KEY,
    product_name   TEXT NOT NULL,
    category       TEXT NOT NULL,
    price          NUMERIC(10,2) NOT NULL,
    stock_quantity INTEGER,              -- nullable (one row was NULL)
    supplier       TEXT NOT NULL,
    created_date   DATE NOT NULL,
    cleaned_at     TIMESTAMPTZ DEFAULT NOW()
);

INSERT INTO silver_products (
    product_id, product_name, category, price,
    stock_quantity, supplier, created_date
)
SELECT
    product_id,
    product_name,
    category,
    price::NUMERIC(10,2)                AS price,
    CASE
        WHEN stock_quantity IN ('NULL', '')
          OR stock_quantity IS NULL THEN NULL
        ELSE stock_quantity::INTEGER
    END                                 AS stock_quantity,
    supplier,
    created_date::DATE                  AS created_date
FROM bronze_products
WHERE
    product_id   IS NOT NULL
    AND product_name IS NOT NULL
    AND price::NUMERIC(10,2) > 0;       -- rejects P014 (price = -5.00)


CREATE TABLE IF NOT EXISTS silver_orders (
    order_id       TEXT PRIMARY KEY,
    customer_id    TEXT NOT NULL REFERENCES silver_customers(customer_id),
    product_id     TEXT NOT NULL REFERENCES silver_products(product_id),
    quantity       INTEGER NOT NULL,
    order_date     DATE NOT NULL,
    status         TEXT NOT NULL,
    payment_method TEXT NOT NULL,
    discount_pct   NUMERIC(5,2) NOT NULL DEFAULT 0,
    cleaned_at     TIMESTAMPTZ DEFAULT NOW()
);

INSERT INTO silver_orders (
    order_id, customer_id, product_id, quantity,
    order_date, status, payment_method, discount_pct
)
SELECT
    o.order_id,
    o.customer_id,
    o.product_id,
    o.quantity::INTEGER                  AS quantity,
    o.order_date::DATE                   AS order_date,
    o.status,
    o.payment_method,
    CASE
        WHEN o.discount_pct::NUMERIC < 0
        THEN 0                           -- clamp negative discounts to 0
        ELSE o.discount_pct::NUMERIC
    END                                  AS discount_pct
FROM bronze_orders o
WHERE
    o.order_id     IS NOT NULL
    AND o.quantity NOT IN ('NULL', '')   -- drop O021 (NULL quantity)
    AND o.quantity::INTEGER > 0
    AND o.customer_id IN (SELECT customer_id FROM silver_customers)  -- drop C999
    AND o.product_id  IN (SELECT product_id  FROM silver_products);  -- drop P099


-- ============================================================
-- 🥇 GOLD LAYER — Business-Ready Aggregations
--    Denormalised, aggregated views for analytics & reporting
-- ============================================================

-- ── Gold View 1: Revenue by Product Category ───────────────
CREATE OR REPLACE VIEW gold_revenue_by_category AS
SELECT
    p.category,
    COUNT(DISTINCT o.order_id)                                AS total_orders,
    SUM(o.quantity)                                           AS units_sold,
    ROUND(
        SUM(
            p.price * o.quantity * (1 - o.discount_pct / 100.0)
        ), 2
    )                                                         AS net_revenue
FROM silver_orders   o
JOIN silver_products p ON o.product_id = p.product_id
WHERE o.status = 'completed'
GROUP BY p.category
ORDER BY net_revenue DESC;

-- ── Gold View 2: Customer Lifetime Value (CLV) ─────────────
CREATE OR REPLACE VIEW gold_customer_clv AS
SELECT
    c.customer_id,
    c.first_name || ' ' || c.last_name                       AS full_name,
    c.country,
    COUNT(o.order_id)                                         AS total_orders,
    ROUND(
        SUM(
            p.price * o.quantity * (1 - o.discount_pct / 100.0)
        ), 2
    )                                                         AS lifetime_value,
    MIN(o.order_date)                                         AS first_purchase,
    MAX(o.order_date)                                         AS last_purchase
FROM silver_customers c
LEFT JOIN silver_orders   o ON c.customer_id = o.customer_id
                            AND o.status = 'completed'
LEFT JOIN silver_products p ON o.product_id  = p.product_id
GROUP BY c.customer_id, c.first_name, c.last_name, c.country
ORDER BY lifetime_value DESC NULLS LAST;

-- ── Gold View 3: Monthly Sales Trend ──────────────────────
CREATE OR REPLACE VIEW gold_monthly_sales AS
SELECT
    TO_CHAR(o.order_date, 'YYYY-MM')                          AS month,
    COUNT(DISTINCT o.order_id)                                AS orders_placed,
    COUNT(DISTINCT o.customer_id)                             AS unique_customers,
    ROUND(
        SUM(
            p.price * o.quantity * (1 - o.discount_pct / 100.0)
        ), 2
    )                                                         AS monthly_revenue
FROM silver_orders   o
JOIN silver_products p ON o.product_id = p.product_id
WHERE o.status = 'completed'
GROUP BY TO_CHAR(o.order_date, 'YYYY-MM')
ORDER BY month;


-- ============================================================
-- 🔍 QUICK AUDIT — row counts at each layer
-- ============================================================
SELECT 'bronze_customers' AS table_name, COUNT(*) AS row_count FROM bronze_customers
UNION ALL
SELECT 'silver_customers',               COUNT(*)              FROM silver_customers
UNION ALL
SELECT 'bronze_products',                COUNT(*)              FROM bronze_products
UNION ALL
SELECT 'silver_products',                COUNT(*)              FROM silver_products
UNION ALL
SELECT 'bronze_orders',                  COUNT(*)              FROM bronze_orders
UNION ALL
SELECT 'silver_orders',                  COUNT(*)              FROM silver_orders
ORDER BY table_name;
