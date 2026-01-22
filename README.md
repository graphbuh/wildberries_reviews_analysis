# Wildberries Reviews Analysis (PostgreSQL)

Учебный проект по проектированию БД и анализу отзывов Wildberries на PostgreSQL.
Основная идея: при вставке отзыва в таблицу `reviews` автоматически выполняется анализ текста
(тональность, ключевые фразы, эмбеддинг 128) и пишутся логи обработки.

## Структура
См. папки `database/`, `python/`, `analysis/`, `config/`.

## Быстрый старт (Windows + pgAdmin)
1. Создать базу данных `wb_reviews`.
2. Выполнить по порядку:
   - `database/01_tables.sql`
   - `database/02_functions.sql`
   - `database/03_sample_data.sql`
3. Проверить:
   - `SELECT * FROM review_sentiment;`
   - `SELECT * FROM review_key_phrases;`
   - `SELECT review_id, array_length(embedding,1) FROM review_embeddings;`
   - `SELECT * FROM v_anomalous_reviews;`

## Загрузка своих данных (CSV)
1. Установить зависимости:

   pip install -r config/requirements.txt
2. Скопировать `config/.env.example` в `.env` и заполнить пароль.
3. Загрузить CSV:

   python python/data_loader.py --csv path/to/reviews.csv

## Аналитика
- SQL-запросы: `analysis/basic_analysis.sql`
- Materialized View (витрина): `analysis/advanced_analysis.py`

## Выводы
- БД нормализована (товары, пользователи, отзывы) и расширена таблицами для результатов анализа.
- Реализована автоматическая обработка через триггер на вставку отзыва.
- Для ускорения отчетов предлагается витрина (materialized view) по товарам.
