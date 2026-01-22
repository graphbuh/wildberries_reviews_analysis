from dotenv import load_dotenv
from db_connection import get_conn

CREATE_MV_SQL = """
DROP MATERIALIZED VIEW IF EXISTS mv_product_review_stats;
CREATE MATERIALIZED VIEW mv_product_review_stats AS
SELECT
  r.product_id,
  count(*) AS reviews_cnt,
  avg(r.rating)::NUMERIC(5,2) AS avg_rating,
  sum((s.sentiment_label='positive')::int) AS pos_cnt,
  sum((s.sentiment_label='negative')::int) AS neg_cnt
FROM reviews r
LEFT JOIN review_sentiment s USING (review_id)
GROUP BY r.product_id;

CREATE INDEX IF NOT EXISTS idx_mv_product_review_stats_pid
ON mv_product_review_stats(product_id);
"""

def create_or_refresh_mv():
    load_dotenv()
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(CREATE_MV_SQL)
        conn.commit()

def show_top_products(limit=10):
    load_dotenv()
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("""
            SELECT p.product_id, p.product_name, m.reviews_cnt, m.avg_rating, m.neg_cnt
            FROM mv_product_review_stats m
            JOIN products p ON p.product_id = m.product_id
            ORDER BY m.neg_cnt DESC, m.reviews_cnt DESC
            LIMIT %s;
            """, (limit,))
            rows = cur.fetchall()
            for r in rows:
                print(dict(r))

if __name__ == "__main__":
    create_or_refresh_mv()
    show_top_products()
