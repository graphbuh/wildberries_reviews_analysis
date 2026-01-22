-- 01_tables.sql
-- Создание таблиц и индексов для проекта "Анализ отзывов Wildberries"


CREATE EXTENSION IF NOT EXISTS pgcrypto;



-- Товары
CREATE TABLE IF NOT EXISTS products (
  product_id   BIGINT PRIMARY KEY,
  product_name TEXT NOT NULL,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Пользователи (анонимизированные)
CREATE TABLE IF NOT EXISTS users_wb (
  user_id     BIGSERIAL PRIMARY KEY,
  user_name   TEXT NOT NULL,
  user_region TEXT,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_name, user_region)
);

-- Отзывы
CREATE TABLE IF NOT EXISTS reviews (
  review_id    BIGINT PRIMARY KEY,
  product_id   BIGINT NOT NULL REFERENCES products(product_id) ON DELETE CASCADE,
  user_id      BIGINT NOT NULL REFERENCES users_wb(user_id) ON DELETE RESTRICT,
  review_text  TEXT NOT NULL,
  rating       INT NOT NULL CHECK (rating BETWEEN 1 AND 5),
  review_date  DATE NOT NULL,
  inserted_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  review_tsv   tsvector
);

-- Индексы по основным полям
CREATE INDEX IF NOT EXISTS idx_reviews_product_id ON reviews(product_id);
CREATE INDEX IF NOT EXISTS idx_reviews_user_id ON reviews(user_id);
CREATE INDEX IF NOT EXISTS idx_reviews_date ON reviews(review_date);
CREATE INDEX IF NOT EXISTS idx_reviews_rating ON reviews(rating);

-- Полнотекстовый индекс по отзывам (для поиска похожих)
CREATE INDEX IF NOT EXISTS idx_reviews_tsv_gin ON reviews USING GIN (review_tsv);


-- 2) Результаты "NLP" 

-- Тональность
CREATE TABLE IF NOT EXISTS review_sentiment (
  review_id        BIGINT PRIMARY KEY REFERENCES reviews(review_id) ON DELETE CASCADE,
  sentiment_score  NUMERIC(6,3) NOT NULL,
  sentiment_label  TEXT NOT NULL CHECK (sentiment_label IN ('negative','neutral','positive')),
  processed_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Ключевые фразы (упрощенный вариант: слово/фраза + вес)
CREATE TABLE IF NOT EXISTS review_key_phrases (
  review_id   BIGINT REFERENCES reviews(review_id) ON DELETE CASCADE,
  phrase      TEXT NOT NULL,
  weight      NUMERIC(8,4) NOT NULL DEFAULT 1.0,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (review_id, phrase)
);

-- Логи обработки
CREATE TABLE IF NOT EXISTS nlp_processing_log (
  log_id     BIGSERIAL PRIMARY KEY,
  review_id  BIGINT,
  step       TEXT NOT NULL,
  status     TEXT NOT NULL CHECK (status IN ('ok','error')),
  message    TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Эмбеддинги (128 значений). 
CREATE TABLE IF NOT EXISTS review_embeddings (
  review_id   BIGINT PRIMARY KEY REFERENCES reviews(review_id) ON DELETE CASCADE,
  embedding   FLOAT8[] NOT NULL,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (array_length(embedding, 1) = 128)
);


-- 3) Триггеры метаданных (updated_at + tsvector) -------------------------------

CREATE OR REPLACE FUNCTION trg_reviews_set_meta()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at := now();
  NEW.review_tsv := to_tsvector('russian', coalesce(NEW.review_text,''));
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS t_reviews_set_meta ON reviews;
CREATE TRIGGER t_reviews_set_meta
BEFORE INSERT OR UPDATE ON reviews
FOR EACH ROW
EXECUTE FUNCTION trg_reviews_set_meta();
