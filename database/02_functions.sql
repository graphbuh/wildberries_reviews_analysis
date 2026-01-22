-- 02_functions.sql
-- PL/pgSQL-функции и логика анализа

-- Логгер шагов обработки
CREATE OR REPLACE FUNCTION nlp_log(
  p_review_id BIGINT,
  p_step TEXT,
  p_status TEXT,
  p_message TEXT
)
RETURNS VOID AS $$
BEGIN
  INSERT INTO nlp_processing_log(review_id, step, status, message)
  VALUES (p_review_id, p_step, p_status, p_message);
END;
$$ LANGUAGE plpgsql;


-- 1) Тональность : считаем число позитивных/негативных совпадений
-- и слегка учитываем рейтинг
CREATE OR REPLACE FUNCTION calc_sentiment(p_text TEXT, p_rating INT)
RETURNS TABLE(score NUMERIC, label TEXT) AS $$
DECLARE
  t TEXT := lower(coalesce(p_text,''));
  pos INT := 0;
  neg INT := 0;
BEGIN
  SELECT count(*) INTO pos
  FROM regexp_matches(t, '(отличн|супер|класс|рекоменд|понрав|хорош|удобн|качеств)', 'g');

  SELECT count(*) INTO neg
  FROM regexp_matches(t, '(плох|ужас|не рекоменд|разочар|брак|слом|протек|воня|не подош)', 'g');

  score := (pos - neg) + (p_rating - 3) * 0.5;

  IF score >= 1 THEN
    label := 'positive';
  ELSIF score <= -1 THEN
    label := 'negative';
  ELSE
    label := 'neutral';
  END IF;

  RETURN NEXT;
END;
$$ LANGUAGE plpgsql;


CREATE OR REPLACE FUNCTION process_review_sentiment(p_review_id BIGINT)
RETURNS VOID AS $$
DECLARE
  t TEXT;
  r INT;
  s RECORD;
BEGIN
  SELECT review_text, rating INTO t, r
  FROM reviews
  WHERE review_id = p_review_id;

  IF NOT FOUND THEN
    RETURN;
  END IF;

  SELECT * INTO s FROM calc_sentiment(t, r);

  INSERT INTO review_sentiment(review_id, sentiment_score, sentiment_label)
  VALUES (p_review_id, s.score, s.label)
  ON CONFLICT (review_id)
  DO UPDATE SET
    sentiment_score = EXCLUDED.sentiment_score,
    sentiment_label = EXCLUDED.sentiment_label,
    processed_at = now();
END;
$$ LANGUAGE plpgsql;


-- 2) Ключевые фразы (упрощенно): токены (a-z, а-я, 0-9), длина >= 5,
-- исключаем небольшой список стоп-слов.
CREATE OR REPLACE FUNCTION extract_key_phrases(
  p_text TEXT,
  p_limit INT DEFAULT 10
)
RETURNS TABLE (phrase TEXT, weight NUMERIC)
AS $$
BEGIN
  RETURN QUERY
  WITH tokens AS (
    SELECT regexp_split_to_table(lower(coalesce(p_text, '')), '[^a-zа-я0-9]+') AS w
  ),
  filtered AS (
    SELECT w
    FROM tokens
    WHERE length(w) >= 5
      AND w NOT IN ('очень','просто','когда','теперь','только','котор','которая','потому','сразу','вообще')
  )
  SELECT w AS phrase, count(*)::NUMERIC AS weight
  FROM filtered
  GROUP BY w
  ORDER BY count(*) DESC
  LIMIT p_limit;
END;
$$ LANGUAGE plpgsql;


CREATE OR REPLACE FUNCTION process_review_key_phrases(p_review_id BIGINT)
RETURNS VOID AS $$
DECLARE
  t TEXT;
BEGIN
  SELECT review_text INTO t
  FROM reviews
  WHERE review_id = p_review_id;

  IF NOT FOUND THEN
    RETURN;
  END IF;

  DELETE FROM review_key_phrases WHERE review_id = p_review_id;

  INSERT INTO review_key_phrases(review_id, phrase, weight)
  SELECT p_review_id, phrase, weight
  FROM extract_key_phrases(t, 10);
END;
$$ LANGUAGE plpgsql;


-- 3) Эмбеддинг 128:  детерминированный вектор по md5
CREATE OR REPLACE FUNCTION gen_embedding_128(p_text TEXT)
RETURNS FLOAT8[] AS $$
DECLARE
  h TEXT := md5(coalesce(p_text,''));
  v FLOAT8[] := ARRAY[]::FLOAT8[];
  i INT;
  ch TEXT;
  n INT;
BEGIN
  FOR i IN 1..128 LOOP
    ch := substr(h, ((i - 1) % 32) + 1, 1);
    n := ('x' || ch)::bit(4)::int;         -- 0..15
    v := array_append(v, (n - 7.5) / 7.5); -- примерно -1..+1
  END LOOP;
  RETURN v;
END;
$$ LANGUAGE plpgsql;


CREATE OR REPLACE FUNCTION process_review_embedding(p_review_id BIGINT)
RETURNS VOID AS $$
DECLARE
  t TEXT;
BEGIN
  SELECT review_text INTO t
  FROM reviews
  WHERE review_id = p_review_id;

  IF NOT FOUND THEN
    RETURN;
  END IF;

  INSERT INTO review_embeddings(review_id, embedding)
  VALUES (p_review_id, gen_embedding_128(t))
  ON CONFLICT (review_id)
  DO UPDATE SET
    embedding = EXCLUDED.embedding,
    created_at = now();
END;
$$ LANGUAGE plpgsql;


-- 4) Общий обработчик + логирование
CREATE OR REPLACE FUNCTION process_review_all(p_review_id BIGINT)
RETURNS VOID AS $$
BEGIN
  PERFORM process_review_sentiment(p_review_id);
  PERFORM nlp_log(p_review_id, 'sentiment', 'ok', 'sentiment processed');

  PERFORM process_review_key_phrases(p_review_id);
  PERFORM nlp_log(p_review_id, 'key_phrases', 'ok', 'key phrases processed');

  PERFORM process_review_embedding(p_review_id);
  PERFORM nlp_log(p_review_id, 'embedding', 'ok', 'embedding processed');
EXCEPTION WHEN OTHERS THEN
  PERFORM nlp_log(p_review_id, 'process_review_all', 'error', SQLERRM);
END;
$$ LANGUAGE plpgsql;


-- Триггер: при вставке нового отзыва запускаем анализ
CREATE OR REPLACE FUNCTION trg_after_review_insert_all()
RETURNS TRIGGER AS $$
BEGIN
  PERFORM process_review_all(NEW.review_id);
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS t_after_review_insert_all ON reviews;
CREATE TRIGGER t_after_review_insert_all
AFTER INSERT ON reviews
FOR EACH ROW
EXECUTE FUNCTION trg_after_review_insert_all();


-- 5) Похожие отзывы: полнотекстовый поиск
CREATE OR REPLACE FUNCTION find_similar_reviews_text(p_review_id BIGINT, p_limit INT DEFAULT 5)
RETURNS TABLE(similar_review_id BIGINT, rank REAL) AS $$
DECLARE
  q tsquery;
BEGIN
  SELECT plainto_tsquery('russian', review_text) INTO q
  FROM reviews
  WHERE review_id = p_review_id;

  RETURN QUERY
  SELECT r.review_id, ts_rank(r.review_tsv, q) AS rank
  FROM reviews r
  WHERE r.review_id <> p_review_id
    AND r.review_tsv @@ q
  ORDER BY rank DESC
  LIMIT p_limit;
END;
$$ LANGUAGE plpgsql;


-- 6) Аномалии: противоречие между рейтингом и тональностью
CREATE OR REPLACE VIEW v_anomalous_reviews AS
SELECT
  r.review_id,
  r.product_id,
  r.user_id,
  r.rating,
  s.sentiment_label,
  s.sentiment_score,
  r.review_date
FROM reviews r
JOIN review_sentiment s USING (review_id)
WHERE (r.rating <= 2 AND s.sentiment_label = 'positive')
   OR (r.rating >= 4 AND s.sentiment_label = 'negative');
