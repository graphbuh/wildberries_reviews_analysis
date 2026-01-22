"""
В проекте основная логика NLP реализована внутри PostgreSQL (PL/pgSQL).
Этот модуль оставлен как пример: при необходимости можно принудительно
пересчитать анализ для выбранных отзывов через вызов функции process_review_all().
"""

from dotenv import load_dotenv
from db_connection import get_conn

def recompute_for_review_ids(review_ids):
    load_dotenv()
    with get_conn() as conn:
        with conn.cursor() as cur:
            for rid in review_ids:
                cur.execute("SELECT process_review_all(%s::BIGINT);", (rid,))
        conn.commit()

if __name__ == "__main__":
    recompute_for_review_ids([1001, 1002, 1003])
    print("Recomputed NLP for sample review_ids.")
