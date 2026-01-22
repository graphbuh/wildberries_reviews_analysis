"""
Эмбеддинги 128 генерируются внутри PostgreSQL функцией gen_embedding_128(text).

"""

from dotenv import load_dotenv
from db_connection import get_conn

def get_embedding(review_id: int):
    load_dotenv()
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT embedding FROM review_embeddings WHERE review_id=%s::BIGINT;", (review_id,))
            row = cur.fetchone()
            return None if not row else row["embedding"]

if __name__ == "__main__":
    emb = get_embedding(1001)
    print("Embedding length:", None if emb is None else len(emb))
