# End-to-End Data Engineering Pipeline
### Olist Brazilian E-Commerce Dataset

A production-level data engineering project built on real e-commerce data.
Implements the **Medallion Architecture** (Bronze → Silver → Gold) covering
all major aspects of modern data engineering.

---

## Project Overview

This project builds a complete data pipeline on top of the
[Olist Brazilian E-Commerce Dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)
— 1.5 million rows of real orders, customers, products, payments, and reviews.

The goal is to take raw CSV files and transform them into a clean,
analytics-ready data warehouse with automated pipelines, data quality checks,
and business dashboards.

---

## Architecture — Medallion Architecture

```
Raw CSV Files (Kaggle)
        │
        ▼
┌─────────────────┐
│  Bronze Layer   │  Raw data — loaded as-is, nothing changed
│  (PostgreSQL)   │  9 tables, 1.5 million rows
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│  Silver Layer   │  Cleaned data — proper types, nulls handled,
│  (PostgreSQL)   │  duplicates removed, standardized
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│   Gold Layer    │  Business-ready — star schema, fact + dimension
│  (PostgreSQL)   │  tables, aggregated metrics for dashboards
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│   Dashboards    │  Revenue, delivery performance, seller analytics
│  & Analytics    │
└─────────────────┘
```

---

## Dataset

**Source:** [Kaggle — Olist Brazilian E-Commerce](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)

| File | Description | Rows |
|---|---|---|
| olist_orders_dataset.csv | All orders placed | 99,441 |
| olist_customers_dataset.csv | Customer profiles | 99,441 |
| olist_order_items_dataset.csv | Products in each order | 112,650 |
| olist_products_dataset.csv | Product catalog | 32,951 |
| olist_order_payments_dataset.csv | Payment details | 103,886 |
| olist_order_reviews_dataset.csv | Customer reviews | 99,224 |
| olist_sellers_dataset.csv | Seller profiles | 3,095 |
| olist_geolocation_dataset.csv | ZIP code coordinates | 1,000,163 |
| product_category_name_translation.csv | Portuguese → English | 71 |

---

## Tech Stack

| Component | Technology |
|---|---|
| Database | PostgreSQL |
| Ingestion | Python, psycopg2 |
| Transformation | SQL, Python |
| Orchestration | Apache Airflow *(coming)* |
| Data Quality | Great Expectations *(coming)* |
| Streaming | Apache Kafka *(coming)* |
| Visualization | Metabase / Python *(coming)* |
| Cloud | AWS *(coming)* |

---

## Project Structure

```
├── data/                  ← CSV files go here (download from Kaggle)
├── schema.sql             ← Creates all database schemas and tables
├── ingestion.py           ← Loads CSV files into bronze tables
├── .env.example           ← Template for database credentials
├── requirements.txt       ← Python dependencies
└── README.md              ← This file
```

---

## How To Run This Project

### 1. Clone the repository
```bash
git clone https://github.com/yourusername/olist-data-pipeline.git
cd olist-data-pipeline
```

### 2. Download the dataset
Download from [Kaggle](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)
and place all CSV files inside the `data/` folder.

### 3. Set up PostgreSQL
Make sure PostgreSQL is running locally.
Create a database called `data_engineering_project`.

### 4. Configure credentials
```bash
cp .env.example .env
# Edit .env and fill in your PostgreSQL credentials
```

### 5. Install Python dependencies
```bash
pip install -r requirements.txt
```

### 6. Create database schema
Run `schema.sql` in pgAdmin or via command line:
```bash
psql -U postgres -d data_engineering_project -f schema.sql
```

### 7. Run ingestion
```bash
python ingestion.py
```

Expected output:
```
Bronze Layer Ingestion
Loading olist_orders_dataset.csv → bronze.orders
  ✓ 99,441 rows loaded
...
Ingestion complete!
```

---

## Pipeline Phases

| Phase | Description | Status |
|---|---|---|
| 1 | Bronze Layer — Raw ingestion | ✅ Complete |
| 2 | Data Exploration — SQL analysis | 🔄 In Progress |
| 3 | Silver Layer — Data cleaning | 🔲 Coming |
| 4 | Gold Layer — Data warehouse | 🔲 Coming |
| 5 | Orchestration — Airflow DAGs | 🔲 Coming |
| 6 | Data Quality — Automated checks | 🔲 Coming |
| 7 | Streaming — Apache Kafka | 🔲 Coming |
| 8 | Performance — Indexes, partitioning | 🔲 Coming |
| 9 | Analytics — Dashboards | 🔲 Coming |
| 10 | Cloud — AWS deployment | 🔲 Coming |

---

## Key Design Decisions

**Why Medallion Architecture?**
Industry standard used by Netflix, Uber, Airbnb. Keeps raw data
untouched so you can always reprocess from source if cleaning logic changes.

**Why psycopg2 copy_expert over pandas?**
10-20x faster for large files. copy_expert hands the file directly
to PostgreSQL internally instead of loading into Python memory first.

**Why all TEXT in bronze tables?**
CSV files contain missing values and inconsistent formats. Using NUMERIC
or TIMESTAMP would reject bad rows and fail the load. TEXT accepts
everything — types are fixed in the silver layer.

**Why one database with three schemas?**
Cleaner than three separate databases. Schema prefix makes it
immediately clear which layer you are working with:
`bronze.orders` vs `silver.orders` vs `gold.orders`.

---

## Bronze Layer Schema

All bronze tables follow these rules:
- Every column is `TEXT` — accepts any value from CSV
- One extra column `loaded_at TIMESTAMP` — tracks when row entered pipeline
- No primary keys, no foreign keys — raw layer has no constraints
- Append only — never update or delete

---

## What I Learned Building This

- Medallion Architecture design and implementation
- Production-grade bulk data ingestion using PostgreSQL COPY
- Real-world data quality issues (BOM characters, empty strings vs NULL)
- PostgreSQL schema design and namespace management
- SQL data exploration techniques

---

## Author

Akash
Data Engineering Portfolio Project
