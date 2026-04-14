-- ================================================================================
--
--  PROJECT      : Olist E-Commerce Data Engineering Pipeline
--  FILE         : schema.sql
--  DESCRIPTION  : Complete database schema definition
--                 Creates all schemas, tables, and indexes
--                 for the Medallion Architecture pipeline.
--
--  AUTHOR       : Akash
--  DATASET      : Olist Brazilian E-Commerce (Kaggle)
--  DATABASE     : PostgreSQL
--
--  ARCHITECTURE : Medallion Architecture
--                 ┌─────────┐    ┌─────────┐    ┌─────────┐
--                 │ BRONZE  │ →  │ SILVER  │ →  │  GOLD   │
--                 │  Raw    │    │ Cleaned │    │Analytics│
--                 └─────────┘    └─────────┘    └─────────┘
--
--  HOW TO RUN   : Open pgAdmin → Query Tool → Run this file (F5)
--                 Safe to run multiple times (uses IF NOT EXISTS)
--
--  CONTENTS     :
--    Section 1  → Schema creation     (bronze, silver, gold)
--    Section 2  → Bronze layer tables (9 tables — raw data)
--    Section 3  → Verification query
--
--  NOTE         : Silver and Gold tables are created in later phases.
--                 This file only sets up the Bronze layer foundation.
--
-- ================================================================================


-- ================================================================================
-- SECTION 1 — SCHEMAS
-- ================================================================================
--
-- A schema is a namespace inside a database — like a folder for tables.
-- Using schemas lets us have bronze.orders, silver.orders, gold.orders
-- all in one database without naming conflicts.
--
-- BRONZE  → Raw data. Loaded exactly as received from CSV files.
--           No cleaning. No type casting. Accept everything.
--           Append-only — never update or delete rows here.
--
-- SILVER  → Cleaned data. Proper data types. Nulls handled.
--           Duplicates removed. Standardized formats.
--           Built FROM bronze — bronze tables remain untouched.
--
-- GOLD    → Business-ready data. Star schema. Aggregated metrics.
--           Used by dashboards and analysts.
--           Built FROM silver.
--
-- ================================================================================

CREATE SCHEMA IF NOT EXISTS bronze;
CREATE SCHEMA IF NOT EXISTS silver;
CREATE SCHEMA IF NOT EXISTS gold;


-- ================================================================================
-- SECTION 2 — BRONZE LAYER TABLES
-- ================================================================================
--
-- DESIGN PRINCIPLES FOR ALL BRONZE TABLES:
--
--   [1] ALL COLUMNS ARE TEXT
--       CSV files contain missing values, wrong formats, and inconsistencies.
--       NUMERIC/TIMESTAMP columns would reject bad rows and fail the load.
--       TEXT accepts everything. Data types are enforced in the Silver layer.
--
--   [2] NO CONSTRAINTS
--       No PRIMARY KEY, FOREIGN KEY, UNIQUE, or CHECK constraints.
--       Raw layer = accept everything, validate nothing.
--       Constraints are added in the Silver layer after cleaning.
--
--   [3] ONE AUDIT COLUMN ADDED: loaded_at
--       Not present in the source CSV files — added by our pipeline.
--       Records exactly when each row entered our system.
--       Critical for debugging, incremental loads, and late-arriving data.
--
--   [4] APPEND ONLY
--       Once data is loaded into bronze, it is never modified or deleted.
--       Bronze is the permanent raw archive — our safety net.
--       If cleaning logic has a bug, we reprocess from bronze.
--
-- ================================================================================


-- --------------------------------------------------------------------------------
-- TABLE  : bronze.customers
-- SOURCE : olist_customers_dataset.csv
-- ROWS   : ~99,441
--
-- Contains customer profile information.
--
-- IMPORTANT — Two ID columns, different meanings:
--   customer_id        : One per ORDER. Same person placing 3 orders
--                        gets 3 different customer_id values.
--   customer_unique_id : One per REAL PERSON. Truly unique identifier.
--                        Use this to count actual unique customers.
--
-- KNOWN ISSUES (fixed in Silver layer):
--   - City names are inconsistently cased ("sao paulo" vs "São Paulo")
-- --------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS bronze.customers (
    customer_id              TEXT,            -- order-level customer ID
    customer_unique_id       TEXT,            -- person-level unique ID
    customer_zip_code_prefix TEXT,            -- stored as TEXT (leading zeros)
    customer_city            TEXT,            -- inconsistent casing in source
    customer_state           TEXT,            -- 2-letter state code: SP, RJ, MG
    loaded_at                TIMESTAMP        -- pipeline audit: when row was loaded
                             DEFAULT NOW()
);


-- --------------------------------------------------------------------------------
-- TABLE  : bronze.orders
-- SOURCE : olist_orders_dataset.csv
-- ROWS   : ~99,441
--
-- Central table of the dataset. Every order placed on the platform.
-- Tracks the complete lifecycle of an order through multiple timestamps.
--
-- ORDER LIFECYCLE (timestamp columns):
--   order_purchase_timestamp      → customer places the order
--   order_approved_at             → payment is approved
--   order_delivered_carrier_date  → seller ships the package
--   order_delivered_customer_date → customer receives the package
--   order_estimated_delivery_date → promised delivery date
--
-- ORDER STATUS VALUES (from exploration):
--   delivered (96,478) | shipped (1,107) | canceled (625)
--   unavailable (609)  | invoiced (314)  | processing (301)
--   created (5)        | approved (2)
--
-- KNOWN ISSUES (fixed in Silver layer):
--   - Timestamp columns stored as TEXT — converted to TIMESTAMP in Silver
--   - Canceled/unavailable orders must be excluded from revenue calculations
-- --------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS bronze.orders (
    order_id                        TEXT,     -- unique order identifier
    customer_id                     TEXT,     -- links to bronze.customers
    order_status                    TEXT,     -- current state of the order
    order_purchase_timestamp        TEXT,     -- when order was placed (TEXT in bronze)
    order_approved_at               TEXT,     -- when payment was approved
    order_delivered_carrier_date    TEXT,     -- when handed to courier
    order_delivered_customer_date   TEXT,     -- when customer received it
    order_estimated_delivery_date   TEXT,     -- promised delivery date
    loaded_at                       TIMESTAMP
                                    DEFAULT NOW()
);


-- --------------------------------------------------------------------------------
-- TABLE  : bronze.order_items
-- SOURCE : olist_order_items_dataset.csv
-- ROWS   : ~112,650
--
-- Line items within each order. One row per product per order.
-- An order with 3 products has 3 rows here with the same order_id.
--
-- KEY COLUMN:
--   order_item_id : Sequential item number within the order (1, 2, 3...)
--                   Tells you how many items are in each order.
--
-- FINANCIAL COLUMNS:
--   price         : Product price paid by customer
--   freight_value : Shipping cost for this specific item
--   Total paid    : price + freight_value per row
--
-- KNOWN ISSUES (fixed in Silver layer):
--   - price and freight_value stored as TEXT — converted to NUMERIC in Silver
-- --------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS bronze.order_items (
    order_id            TEXT,                 -- links to bronze.orders
    order_item_id       TEXT,                 -- item sequence number (1, 2, 3...)
    product_id          TEXT,                 -- links to bronze.products
    seller_id           TEXT,                 -- links to bronze.sellers
    shipping_limit_date TEXT,                 -- seller must ship by this date
    price               TEXT,                 -- item price (TEXT in bronze)
    freight_value       TEXT,                 -- shipping cost (TEXT in bronze)
    loaded_at           TIMESTAMP
                        DEFAULT NOW()
);


-- --------------------------------------------------------------------------------
-- TABLE  : bronze.products
-- SOURCE : olist_products_dataset.csv
-- ROWS   : ~32,951
--
-- Product catalog with physical dimensions and category information.
--
-- KNOWN ISSUES (fixed in Silver layer):
--   - product_category_name is in PORTUGUESE — joined with
--     bronze.category_translation to get English names
--   - Column name typos in source: "lenght" instead of "length"
--     Kept as-is in bronze (exact copy). Fixed in silver.
--   - Physical dimensions stored as TEXT — converted to NUMERIC in Silver
-- --------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS bronze.products (
    product_id                  TEXT,         -- unique product identifier
    product_category_name       TEXT,         -- category in PORTUGUESE
    product_name_lenght         TEXT,         -- TYPO from source: "lenght"
    product_description_lenght  TEXT,         -- TYPO from source: "lenght"
    product_photos_qty          TEXT,         -- number of product photos
    product_weight_g            TEXT,         -- weight in grams
    product_length_cm           TEXT,         -- length in centimeters
    product_height_cm           TEXT,         -- height in centimeters
    product_width_cm            TEXT,         -- width in centimeters
    loaded_at                   TIMESTAMP
                                DEFAULT NOW()
);


-- --------------------------------------------------------------------------------
-- TABLE  : bronze.payments
-- SOURCE : olist_order_payments_dataset.csv
-- ROWS   : ~103,886
--
-- Payment records for each order. One order can have multiple payment rows
-- if the customer used more than one payment method.
--
-- KEY COLUMN:
--   payment_sequential : Identifies the order of payment methods used.
--                        Sequential = 1 means first payment method,
--                        Sequential = 2 means second payment method, etc.
--
-- PAYMENT TYPES: credit_card | boleto | voucher | debit_card
--   boleto = Brazilian bank slip payment method (unique to Brazil)
--
-- INSTALLMENTS:
--   Brazil commonly allows splitting payments into monthly installments.
--   payment_installments = 12 means customer pays in 12 monthly parts.
--
-- KNOWN ISSUES (fixed in Silver layer):
--   - payment_value stored as TEXT — converted to NUMERIC in Silver
-- --------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS bronze.payments (
    order_id                TEXT,             -- links to bronze.orders
    payment_sequential      TEXT,             -- payment method order (1, 2, 3...)
    payment_type            TEXT,             -- credit_card/boleto/voucher/debit_card
    payment_installments    TEXT,             -- number of monthly installments
    payment_value           TEXT,             -- amount paid (TEXT in bronze)
    loaded_at               TIMESTAMP
                            DEFAULT NOW()
);


-- --------------------------------------------------------------------------------
-- TABLE  : bronze.reviews
-- SOURCE : olist_order_reviews_dataset.csv
-- ROWS   : ~99,224
--
-- Customer satisfaction reviews linked to orders.
--
-- KEY COLUMN:
--   review_score : Star rating from 1 (worst) to 5 (best)
--
-- NOTE:
--   review_comment_title and review_comment_message are optional.
--   Majority of rows have empty comment fields — most customers
--   only provide a star rating without written feedback.
--
-- KNOWN ISSUES (fixed in Silver layer):
--   - review_score stored as TEXT — converted to INTEGER in Silver
--   - Timestamp columns stored as TEXT — converted to TIMESTAMP in Silver
-- --------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS bronze.reviews (
    review_id               TEXT,             -- unique review identifier
    order_id                TEXT,             -- links to bronze.orders
    review_score            TEXT,             -- star rating 1-5 (TEXT in bronze)
    review_comment_title    TEXT,             -- optional short title
    review_comment_message  TEXT,             -- optional detailed feedback
    review_creation_date    TEXT,             -- when review was submitted
    review_answer_timestamp TEXT,             -- when seller responded
    loaded_at               TIMESTAMP
                            DEFAULT NOW()
);


-- --------------------------------------------------------------------------------
-- TABLE  : bronze.sellers
-- SOURCE : olist_sellers_dataset.csv
-- ROWS   : ~3,095
--
-- Seller profiles — merchants who list products on the Olist platform.
-- Smallest table in the dataset at ~3,095 rows.
--
-- KNOWN ISSUES (fixed in Silver layer):
--   - City names are inconsistently cased (same issue as customers)
-- --------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS bronze.sellers (
    seller_id               TEXT,             -- unique seller identifier
    seller_zip_code_prefix  TEXT,             -- stored as TEXT (leading zeros)
    seller_city             TEXT,             -- inconsistent casing in source
    seller_state            TEXT,             -- 2-letter state code
    loaded_at               TIMESTAMP
                            DEFAULT NOW()
);


-- --------------------------------------------------------------------------------
-- TABLE  : bronze.geolocation
-- SOURCE : olist_geolocation_dataset.csv
-- ROWS   : ~1,000,163  ← largest table in the dataset
--
-- Maps Brazilian ZIP code prefixes to geographic coordinates.
-- Used to plot customer and seller locations on maps.
--
-- HOW IT CONNECTS:
--   bronze.customers.customer_zip_code_prefix → geolocation_zip_code_prefix
--   bronze.sellers.seller_zip_code_prefix     → geolocation_zip_code_prefix
--
-- KNOWN ISSUES (fixed in Silver layer):
--   - geolocation_lat and geolocation_lng stored as TEXT
--     — converted to NUMERIC in Silver for geographic calculations
--   - Contains duplicate zip code entries (multiple coordinates per zip)
--     — deduplicated in Silver by taking average lat/lng per zip
-- --------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS bronze.geolocation (
    geolocation_zip_code_prefix TEXT,         -- Brazilian ZIP prefix (5 digits)
    geolocation_lat             TEXT,         -- latitude  e.g. -23.5489
    geolocation_lng             TEXT,         -- longitude e.g. -46.6388
    geolocation_city            TEXT,         -- city name
    geolocation_state           TEXT,         -- 2-letter state code
    loaded_at                   TIMESTAMP
                                DEFAULT NOW()
);


-- --------------------------------------------------------------------------------
-- TABLE  : bronze.category_translation
-- SOURCE : product_category_name_translation.csv
-- ROWS   : 71
--
-- Lookup table — translates Portuguese product category names to English.
-- Used in the Silver layer when joining with bronze.products.
--
-- EXAMPLE TRANSLATIONS:
--   perfumaria         → perfumery
--   artes              → art
--   informatica        → computers
--   cama_mesa_banho    → bed_bath_table
--
-- PIPELINE NOTE:
--   Source file had a BOM character (byte order mark) at the beginning.
--   Handled in ingestion.py using encoding='utf-8-sig'.
-- --------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS bronze.category_translation (
    product_category_name         TEXT,       -- Portuguese category name
    product_category_name_english TEXT,       -- English translation
    loaded_at                     TIMESTAMP
                                  DEFAULT NOW()
);


-- ================================================================================
-- SECTION 3 — VERIFICATION
-- ================================================================================
-- Run this query after executing the script to confirm everything was created.
--
-- EXPECTED RESULT:
--   9 rows returned, all with table_schema = 'bronze'
--
-- ================================================================================

SELECT
    table_schema                                    AS schema_name,
    table_name,
    (
        SELECT COUNT(*)
        FROM information_schema.columns c
        WHERE c.table_schema = t.table_schema
          AND c.table_name   = t.table_name
    )                                               AS column_count
FROM information_schema.tables t
WHERE table_schema = 'bronze'
ORDER BY table_name;
