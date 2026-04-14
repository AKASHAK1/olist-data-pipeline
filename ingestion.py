"""
ingestion.py — Bronze Layer Data Ingestion
==========================================
WHAT THIS DOES:
    Loads all 9 Olist CSV files into PostgreSQL bronze tables
    using psycopg2 copy_expert — the fastest Python-based method.

WHY copy_expert?
    pandas + SQLAlchemy loads data into Python memory first then
    writes to DB — slow for large files like geolocation (1M rows).
    copy_expert hands the file directly to PostgreSQL internally
    — much faster, production grade approach.

HOW TO RUN:
    python ingestion.py
"""

import os
import psycopg2
from dotenv import load_dotenv

# ================================================================
# STEP 1 — Load credentials from .env file
# ================================================================
# load_dotenv() reads the .env file on your machine.
# os.getenv() reads each value from it.
# No passwords are stored in this file — they live in .env only.
# If .env is missing, the value will be empty and connection fails.
load_dotenv()

DB_CONFIG = {
    "host"    : os.getenv("DB_HOST"),
    "port"    : os.getenv("DB_PORT"),
    "dbname"  : os.getenv("DB_NAME"),
    "user"    : os.getenv("DB_USER"),
    "password": os.getenv("DB_PASSWORD"),
}

DATA_FOLDER = "data"

# ================================================================
# STEP 2 — Define which CSV loads into which bronze table
#          and which columns to fill (excluding loaded_at)
# ================================================================
# Each entry is a dictionary with:
#   csv_file   : name of the CSV file inside the data/ folder
#   table      : bronze table name to load into
#   columns    : exact column names from the CSV
#                (loaded_at is excluded — DB fills it automatically)

FILES = [
    {
        "csv_file": "olist_customers_dataset.csv",
        "table"   : "bronze.customers",
        "columns" : "customer_id, customer_unique_id, customer_zip_code_prefix, customer_city, customer_state",
    },
    {
        "csv_file": "olist_orders_dataset.csv",
        "table"   : "bronze.orders",
        "columns" : "order_id, customer_id, order_status, order_purchase_timestamp, order_approved_at, order_delivered_carrier_date, order_delivered_customer_date, order_estimated_delivery_date",
    },
    {
        "csv_file": "olist_order_items_dataset.csv",
        "table"   : "bronze.order_items",
        "columns" : "order_id, order_item_id, product_id, seller_id, shipping_limit_date, price, freight_value",
    },
    {
        "csv_file": "olist_products_dataset.csv",
        "table"   : "bronze.products",
        "columns" : "product_id, product_category_name, product_name_lenght, product_description_lenght, product_photos_qty, product_weight_g, product_length_cm, product_height_cm, product_width_cm",
    },
    {
        "csv_file": "olist_order_payments_dataset.csv",
        "table"   : "bronze.payments",
        "columns" : "order_id, payment_sequential, payment_type, payment_installments, payment_value",
    },
    {
        "csv_file": "olist_order_reviews_dataset.csv",
        "table"   : "bronze.reviews",
        "columns" : "review_id, order_id, review_score, review_comment_title, review_comment_message, review_creation_date, review_answer_timestamp",
    },
    {
        "csv_file": "olist_sellers_dataset.csv",
        "table"   : "bronze.sellers",
        "columns" : "seller_id, seller_zip_code_prefix, seller_city, seller_state",
    },
    {
        "csv_file": "olist_geolocation_dataset.csv",
        "table"   : "bronze.geolocation",
        "columns" : "geolocation_zip_code_prefix, geolocation_lat, geolocation_lng, geolocation_city, geolocation_state",
    },
    {
        "csv_file": "product_category_name_translation.csv",
        "table"   : "bronze.category_translation",
        "columns" : "product_category_name, product_category_name_english",
    },
]


# ================================================================
# STEP 3 — Function to load one CSV file into one bronze table
# ================================================================
def load_file(cursor, file_path, table, columns):
    """
    Loads one CSV file into one bronze table using copy_expert.

    HOW IT WORKS:
        1. Opens the CSV file
        2. Builds the COPY SQL command
        3. Hands the file directly to PostgreSQL
        4. PostgreSQL reads and writes internally — very fast

    WHY encoding='utf-8-sig'?
        The category_translation CSV has a BOM character at the start.
        utf-8-sig automatically strips that BOM character.
        We use it for ALL files to be safe — it does not hurt clean files.
    """

    with open(file_path, "r", encoding="utf-8-sig") as f:

        # Build the COPY command
        # We specify column names so loaded_at is not included
        # PostgreSQL fills loaded_at automatically with DEFAULT NOW()
        copy_sql = f"""
            COPY {table} ({columns})
            FROM STDIN
            WITH CSV HEADER
        """

        cursor.copy_expert(copy_sql, f)


# ================================================================
# STEP 4 — Main ingestion loop
# ================================================================
def run_ingestion():
    """
    Connects to PostgreSQL and loads all 9 CSV files
    into their bronze tables one by one.
    """

    print("=" * 50)
    print("  Bronze Layer Ingestion")
    print("=" * 50)

    # Connect to PostgreSQL
    print("\nConnecting to PostgreSQL...")
    try:
        conn   = psycopg2.connect(**DB_CONFIG)
        cursor = conn.cursor()
        print("  Connected successfully\n")
    except Exception as e:
        print(f"  Connection failed: {e}")
        print("  Make sure your .env file exists and has correct credentials.")
        exit(1)

    # Loop through all 9 files
    for file_info in FILES:

        csv_file  = file_info["csv_file"]
        table     = file_info["table"]
        columns   = file_info["columns"]
        file_path = os.path.join(DATA_FOLDER, csv_file)

        print(f"Loading {csv_file}")
        print(f"  → into {table}")

        try:
            load_file(cursor, file_path, table, columns)

            # Commit after each file
            # WHY COMMIT AFTER EACH FILE?
            #   If we commit only at the very end and file 7 fails,
            #   we lose all 6 previously loaded files.
            #   Committing after each file means only the failed
            #   file needs to be reloaded — not everything.
            conn.commit()

            # Count rows in the table to confirm
            cursor.execute(f"SELECT COUNT(*) FROM {table}")
            row_count = cursor.fetchone()[0]
            print(f"  ✓ {row_count:,} rows now in {table}\n")

        except Exception as e:
            # If this file fails, rollback only this file
            conn.rollback()
            print(f"  ERROR loading {csv_file}: {e}\n")

    # Close connection
    cursor.close()
    conn.close()
    print("  Connection closed")
    print("\nIngestion complete!")
    print("=" * 50)


# ================================================================
# ENTRY POINT
# ================================================================
if __name__ == "__main__":
    run_ingestion()
