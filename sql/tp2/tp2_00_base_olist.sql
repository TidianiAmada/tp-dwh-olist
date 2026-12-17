-- =====================================================================
-- tp2_00_base_olist.sql — Base opérationnelle Olist (prérequis des TP1 et TP2)
--
-- Charge les 8 CSV utiles dans des tables typées du schéma public, avec les noms
-- utilisés par le cours (orders, order_items, customers, products, sellers, ...).
-- C'est la base « normalisée » que l'on interroge au TP1 et dont on part au TP2.
-- Rejouable : DROP TABLE IF EXISTS puis rechargement complet.
-- Chemins /data/... = dossier ./data monté dans le conteneur PostgreSQL.
-- =====================================================================

DROP TABLE IF EXISTS order_reviews, order_payments, order_items, orders,
                     customers, sellers, products, product_category_name_translation;

CREATE TABLE customers (
    customer_id              VARCHAR(32) PRIMARY KEY,   -- change à chaque commande
    customer_unique_id       VARCHAR(32) NOT NULL,      -- la personne
    customer_zip_code_prefix VARCHAR(5),
    customer_city            TEXT,
    customer_state           CHAR(2));

CREATE TABLE sellers (
    seller_id              VARCHAR(32) PRIMARY KEY,
    seller_zip_code_prefix VARCHAR(5),
    seller_city            TEXT,
    seller_state           CHAR(2));

CREATE TABLE products (
    product_id                 VARCHAR(32) PRIMARY KEY,
    product_category_name      TEXT,
    product_name_lenght        NUMERIC,   -- orthographe du fichier source conservée
    product_description_lenght NUMERIC,
    product_photos_qty         NUMERIC,
    product_weight_g           NUMERIC,
    product_length_cm          NUMERIC,
    product_height_cm          NUMERIC,
    product_width_cm           NUMERIC);

CREATE TABLE product_category_name_translation (
    product_category_name         TEXT PRIMARY KEY,
    product_category_name_english TEXT);

CREATE TABLE orders (
    order_id                      VARCHAR(32) PRIMARY KEY,
    customer_id                   VARCHAR(32) REFERENCES customers (customer_id),
    order_status                  VARCHAR(20),
    order_purchase_timestamp      TIMESTAMP,
    order_approved_at             TIMESTAMP,
    order_delivered_carrier_date  TIMESTAMP,
    order_delivered_customer_date TIMESTAMP,
    order_estimated_delivery_date TIMESTAMP);

CREATE TABLE order_items (
    order_id            VARCHAR(32) REFERENCES orders (order_id),
    order_item_id       INTEGER,
    product_id          VARCHAR(32),          -- pas de clé étrangère : un produit peut manquer
    seller_id           VARCHAR(32),
    shipping_limit_date TIMESTAMP,
    price               NUMERIC(10,2),
    freight_value       NUMERIC(10,2),
    PRIMARY KEY (order_id, order_item_id));

CREATE TABLE order_payments (
    order_id             VARCHAR(32) REFERENCES orders (order_id),
    payment_sequential   INTEGER,
    payment_type         VARCHAR(20),
    payment_installments INTEGER,
    payment_value        NUMERIC(10,2),
    PRIMARY KEY (order_id, payment_sequential));

CREATE TABLE order_reviews (               -- review_id n'est pas unique dans Olist
    review_id               VARCHAR(32),
    order_id                VARCHAR(32),
    review_score            SMALLINT,
    review_comment_title    TEXT,
    review_comment_message  TEXT,
    review_creation_date    TIMESTAMP,
    review_answer_timestamp TIMESTAMP);

-- Une cellule vide non entre guillemets est lue comme NULL par le format CSV
COPY customers      FROM '/data/olist_customers_dataset.csv'      WITH (FORMAT csv, HEADER true);
COPY sellers        FROM '/data/olist_sellers_dataset.csv'        WITH (FORMAT csv, HEADER true);
COPY products       FROM '/data/olist_products_dataset.csv'       WITH (FORMAT csv, HEADER true);
COPY product_category_name_translation
                    FROM '/data/product_category_name_translation.csv' WITH (FORMAT csv, HEADER true);
COPY orders         FROM '/data/olist_orders_dataset.csv'         WITH (FORMAT csv, HEADER true);
COPY order_items    FROM '/data/olist_order_items_dataset.csv'    WITH (FORMAT csv, HEADER true);
COPY order_payments FROM '/data/olist_order_payments_dataset.csv' WITH (FORMAT csv, HEADER true);
COPY order_reviews  FROM '/data/olist_order_reviews_dataset.csv'  WITH (FORMAT csv, HEADER true);

-- Comptages (Olist : 99 441 commandes, 112 650 articles, 103 886 paiements, 99 224 avis)
SELECT 'orders' AS table_source, count(*) FROM orders
UNION ALL SELECT 'order_items', count(*) FROM order_items
UNION ALL SELECT 'order_payments', count(*) FROM order_payments
UNION ALL SELECT 'order_reviews', count(*) FROM order_reviews
UNION ALL SELECT 'customers', count(*) FROM customers
UNION ALL SELECT 'products', count(*) FROM products
UNION ALL SELECT 'sellers', count(*) FROM sellers;
