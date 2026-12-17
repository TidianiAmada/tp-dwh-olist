-- =====================================================================
-- 01_staging_brut.sql — Partie A, étape 1 : charger les CSV dans staging (COPY)
--
-- Toutes les colonnes en TEXT : une date mal formée ou une cellule vide ne fait pas
-- échouer le chargement ; on voit le défaut au lieu de perdre la ligne.
-- Rejouable : TRUNCATE avant chaque COPY (sinon une 2e exécution double les lignes).
-- Les chemins /data/... sont ceux vus par le SERVEUR PostgreSQL (volume ./data:/data).
-- =====================================================================

DROP TABLE IF EXISTS pg_temp.debut_etape;
CREATE TEMP TABLE debut_etape AS SELECT clock_timestamp() AS t;

CREATE TABLE IF NOT EXISTS staging.orders (
    order_id TEXT, customer_id TEXT, order_status TEXT, order_purchase_timestamp TEXT,
    order_approved_at TEXT, order_delivered_carrier_date TEXT,
    order_delivered_customer_date TEXT, order_estimated_delivery_date TEXT);

CREATE TABLE IF NOT EXISTS staging.customers (
    customer_id TEXT, customer_unique_id TEXT, customer_zip_code_prefix TEXT,
    customer_city TEXT, customer_state TEXT);

CREATE TABLE IF NOT EXISTS staging.sellers (
    seller_id TEXT, seller_zip_code_prefix TEXT, seller_city TEXT, seller_state TEXT);

CREATE TABLE IF NOT EXISTS staging.products (
    product_id TEXT, product_category_name TEXT, product_name_lenght TEXT,
    product_description_lenght TEXT, product_photos_qty TEXT, product_weight_g TEXT,
    product_length_cm TEXT, product_height_cm TEXT, product_width_cm TEXT);

CREATE TABLE IF NOT EXISTS staging.product_category_name_translation (
    product_category_name TEXT, product_category_name_english TEXT);

CREATE TABLE IF NOT EXISTS staging.order_items (
    order_id TEXT, order_item_id TEXT, product_id TEXT, seller_id TEXT,
    shipping_limit_date TEXT, price TEXT, freight_value TEXT);

CREATE TABLE IF NOT EXISTS staging.order_payments (
    order_id TEXT, payment_sequential TEXT, payment_type TEXT,
    payment_installments TEXT, payment_value TEXT);

CREATE TABLE IF NOT EXISTS staging.order_reviews (
    review_id TEXT, order_id TEXT, review_score TEXT, review_comment_title TEXT,
    review_comment_message TEXT, review_creation_date TEXT, review_answer_timestamp TEXT);

TRUNCATE staging.orders, staging.customers, staging.sellers, staging.products,
         staging.product_category_name_translation, staging.order_items,
         staging.order_payments, staging.order_reviews;

-- HEADER true ignore la 1re ligne (y compris le BOM du fichier de traduction).
-- FORMAT csv gère virgules, guillemets et retours à la ligne dans les commentaires d'avis.
COPY staging.orders         FROM '/data/olist_orders_dataset.csv'         WITH (FORMAT csv, HEADER true);
COPY staging.customers      FROM '/data/olist_customers_dataset.csv'      WITH (FORMAT csv, HEADER true);
COPY staging.sellers        FROM '/data/olist_sellers_dataset.csv'        WITH (FORMAT csv, HEADER true);
COPY staging.products       FROM '/data/olist_products_dataset.csv'       WITH (FORMAT csv, HEADER true);
COPY staging.product_category_name_translation
                            FROM '/data/product_category_name_translation.csv' WITH (FORMAT csv, HEADER true);
COPY staging.order_items    FROM '/data/olist_order_items_dataset.csv'    WITH (FORMAT csv, HEADER true);
COPY staging.order_payments FROM '/data/olist_order_payments_dataset.csv' WITH (FORMAT csv, HEADER true);
COPY staging.order_reviews  FROM '/data/olist_order_reviews_dataset.csv'  WITH (FORMAT csv, HEADER true);
-- olist_geolocation_dataset.csv (1 million de lignes) n'est pas utilisé par l'étoile des ventes.

-- Journal : la copie brute ne rejette rien
INSERT INTO dwh.etl_journal (etape, date_debut, date_fin, statut, lignes_lues, lignes_chargees, lignes_rejetees)
SELECT '01_staging_brut', (SELECT t FROM debut_etape), clock_timestamp(), 'succes', n, n, 0
FROM (SELECT (SELECT count(*) FROM staging.orders) + (SELECT count(*) FROM staging.customers)
           + (SELECT count(*) FROM staging.sellers) + (SELECT count(*) FROM staging.products)
           + (SELECT count(*) FROM staging.product_category_name_translation)
           + (SELECT count(*) FROM staging.order_items) + (SELECT count(*) FROM staging.order_payments)
           + (SELECT count(*) FROM staging.order_reviews) AS n) x;
