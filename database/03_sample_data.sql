-- 03_sample_data.sql
-- Минимальные тестовые данные 

INSERT INTO products(product_id, product_name) VALUES
(1, 'Платье летнее'),
(2, 'Кроссовки')
ON CONFLICT (product_id) DO NOTHING;

INSERT INTO users_wb(user_name, user_region) VALUES
('user_001', 'Москва'),
('user_002', 'СПб')
ON CONFLICT (user_name, user_region) DO NOTHING;

-- Позитивный отзыв
INSERT INTO reviews(review_id, product_id, user_id, review_text, rating, review_date)
SELECT 1001, 1, user_id, 'Отличное качество, рекомендую!', 5, CURRENT_DATE
FROM users_wb WHERE user_name='user_001' AND user_region='Москва'
ON CONFLICT (review_id) DO NOTHING;

-- Негативный отзыв
INSERT INTO reviews(review_id, product_id, user_id, review_text, rating, review_date)
SELECT 1002, 2, user_id, 'Ужас, брак, не рекомендую. Сломалось сразу.', 1, CURRENT_DATE
FROM users_wb WHERE user_name='user_002' AND user_region='СПб'
ON CONFLICT (review_id) DO NOTHING;

-- Противоречивый отзыв (для демонстрации аномалий)
INSERT INTO reviews(review_id, product_id, user_id, review_text, rating, review_date)
SELECT 1003, 1, user_id, 'Отлично, всё супер, рекомендую!', 1, CURRENT_DATE
FROM users_wb WHERE user_name='user_001' AND user_region='Москва'
ON CONFLICT (review_id) DO NOTHING;
