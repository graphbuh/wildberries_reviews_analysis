import csv
import os
from pathlib import Path
from dotenv import load_dotenv
from db_connection import get_conn

LOAD_STAGING_SQL = """
CREATE TABLE IF NOT EXISTS stg_reviews_raw (
  product_id_text   TEXT,
  product_name      TEXT,
  user_name         TEXT,
  user_region       TEXT,
  review_id_text    TEXT,
  review_text       TEXT,
  rating_text       TEXT,
  review_date_text  TEXT
);
"""

def load_csv_to_staging(csv_path: str):
    """Загружает CSV в staging-таблицу stg_reviews_raw (простая схема)."""
    load_dotenv()
    csv_path = str(Path(csv_path).expanduser())

    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(LOAD_STAGING_SQL)
            cur.execute("TRUNCATE stg_reviews_raw;")

            with open(csv_path, "r", encoding="utf-8", newline="") as f:
                reader = csv.DictReader(f)
                rows = []
                for row in reader:
                    rows.append((
                        row.get("product_id") or row.get("productId") or row.get("product_id_text"),
                        row.get("product_name") or row.get("name") or row.get("product_name"),
                        row.get("user_name") or row.get("user") or row.get("user_name"),
                        row.get("user_region") or row.get("region") or row.get("user_region"),
                        row.get("review_id") or row.get("id") or row.get("review_id_text"),
                        row.get("review_text") or row.get("text") or row.get("review_text"),
                        row.get("rating") or row.get("rate") or row.get("rating_text"),
                        row.get("review_date") or row.get("date") or row.get("review_date_text"),
                    ))

            cur.executemany(
                """INSERT INTO stg_reviews_raw(
                       product_id_text, product_name, user_name, user_region,
                       review_id_text, review_text, rating_text, review_date_text
                     ) VALUES (%s,%s,%s,%s,%s,%s,%s,%s)""",
                rows
            )
        conn.commit()


def normalize_from_staging():
    """Перекладывает данные из staging в нормализованные таблицы проекта."""
    load_dotenv()
    with get_conn() as conn:
        with conn.cursor() as cur:
            # товары
            cur.execute("""
            INSERT INTO products(product_id, product_name)
            SELECT DISTINCT
              product_id_text::BIGINT,
              COALESCE(NULLIF(product_name,''), 'unknown')
            FROM stg_reviews_raw
            WHERE product_id_text ~ '^\\d+$'
            ON CONFLICT (product_id) DO NOTHING;
            """)

            # пользователи
            cur.execute("""
            INSERT INTO users_wb(user_name, user_region)
            SELECT DISTINCT
              COALESCE(NULLIF(user_name,''), 'unknown'),
              NULLIF(user_region,'')
            FROM stg_reviews_raw
            ON CONFLICT (user_name, user_region) DO NOTHING;
            """)

            # отзывы (включатся триггеры и автоматический анализ)
            cur.execute("""
            INSERT INTO reviews(review_id, product_id, user_id, review_text, rating, review_date)
            SELECT
              r.review_id_text::BIGINT,
              r.product_id_text::BIGINT,
              u.user_id,
              COALESCE(r.review_text,''),
              r.rating_text::INT,
              r.review_date_text::DATE
            FROM stg_reviews_raw r
            JOIN users_wb u
              ON u.user_name = COALESCE(NULLIF(r.user_name,''), 'unknown')
             AND u.user_region IS NOT DISTINCT FROM NULLIF(r.user_region,'')
            WHERE r.review_id_text ~ '^\\d+$'
              AND r.product_id_text ~ '^\\d+$'
              AND r.rating_text ~ '^\\d+$'
              AND r.review_date_text IS NOT NULL
            ON CONFLICT (review_id) DO NOTHING;
            """)
        conn.commit()


if __name__ == "__main__":
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument("--csv", required=True, help="Path to CSV file with reviews")
    args = ap.parse_args()

    load_csv_to_staging(args.csv)
    normalize_from_staging()
    print("Done. Data loaded and normalized.")
