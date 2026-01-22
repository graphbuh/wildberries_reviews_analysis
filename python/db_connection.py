import os
import psycopg2
from psycopg2.extras import DictCursor

def get_conn():
    """Создает подключение к PostgreSQL из переменных окружения."""
    return psycopg2.connect(
        host=os.getenv("PGHOST", "localhost"),
        port=int(os.getenv("PGPORT", "5432")),
        dbname=os.getenv("PGDATABASE", "wb_reviews"),
        user=os.getenv("PGUSER", "postgres"),
        password=os.getenv("PGPASSWORD", ""),
        cursor_factory=DictCursor,
    )
