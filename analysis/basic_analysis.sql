-- basic_analysis.sql
-- Набор запросов для отчета

-- 1) Отзывы с тональностью
SELECT
  r.review_id, r.product_id, r.rating, r.review_date,
  s.sentiment_label, s.sentiment_score,
  left(r.review_text, 80) AS text_preview
FROM reviews r
LEFT JOIN review_sentiment s USING (review_id)
ORDER BY r.review_date DESC;

-- 2) Витрина по товарам (materialized view)
-- Создание/обновление см. в advanced_analysis.py или ниже
-- REFRESH MATERIALIZED VIEW mv_product_review_stats;

-- 3) Топ ключевых слов по товару 
SELECT kp.phrase, sum(kp.weight) AS total_weight
FROM review_key_phrases kp
JOIN reviews r USING (review_id)
WHERE r.product_id = 1
GROUP BY kp.phrase
ORDER BY total_weight DESC, kp.phrase
LIMIT 20;

-- 4) Аномалии
SELECT * FROM v_anomalous_reviews ORDER BY review_date DESC;

-- 5) Похожие отзывы по тексту 
SELECT * FROM find_similar_reviews_text(1002::BIGINT, 5);

-- 6) Проверка эмбеддингов
SELECT review_id, array_length(embedding, 1) AS emb_len
FROM review_embeddings
ORDER BY review_id;

-- 7) Логи обработки
SELECT step, status, message, created_at
FROM nlp_processing_log
ORDER BY log_id DESC
LIMIT 50;
