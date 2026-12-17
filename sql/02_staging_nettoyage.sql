-- =====================================================================
-- 02_staging_nettoyage.sql — Partie A, étape 2 : typer et nettoyer dans le staging
--
-- Quatre traitements (cours, séquence 3 section 2) :
--   correction de type    : dates texte -> timestamp, prix « 29,90 » -> 29.90
--   dédoublonnage         : une ligne par clé (customer_unique_id, product_id, (order_id, order_item_id))
--   valeur manquante      : on REMPLACE par une valeur par défaut et on GARDE la ligne
--   normalisation de texte: villes trim -> unaccent -> lower ; états trim -> upper
-- Les lignes écartées (doublons, montants non numériques) vont dans dwh.rejets (étape 'nettoyage').
-- Le second arrivage (tables staging.*_maj, voir 10_second_arrivage.sql) est appliqué à la fin.
-- Rejouable : TRUNCATE des tables nettoyées et suppression des rejets de cette étape.
-- =====================================================================

DROP TABLE IF EXISTS pg_temp.debut_etape;
CREATE TEMP TABLE debut_etape AS SELECT clock_timestamp() AS t;

DELETE FROM dwh.rejets WHERE etape = 'nettoyage';

-- Tables du second arrivage : vides tant que 10_second_arrivage.sql n'a pas tourné
CREATE TABLE IF NOT EXISTS staging.clients_maj (
    customer_unique_id TEXT PRIMARY KEY, customer_city TEXT, customer_state TEXT);
CREATE TABLE IF NOT EXISTS staging.produits_maj (
    product_id TEXT PRIMARY KEY, product_category_name TEXT);
CREATE TABLE IF NOT EXISTS staging.vendeurs_maj (
    seller_id TEXT PRIMARY KEY, seller_zip_code_prefix TEXT, seller_city TEXT, seller_state TEXT);

-- ---------------------------------------------------------------------
-- Commandes : vue typée (la table brute reste intacte pour l'inspecter)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW staging.v_orders_typed AS
SELECT order_id,
       customer_id,
       order_status,
       NULLIF(order_purchase_timestamp, '')::timestamp      AS order_purchase_timestamp,
       NULLIF(order_approved_at, '')::timestamp             AS order_approved_at,
       NULLIF(order_delivered_carrier_date, '')::timestamp  AS order_delivered_carrier_date,
       NULLIF(order_delivered_customer_date, '')::timestamp AS order_delivered_customer_date,
       NULLIF(order_estimated_delivery_date, '')::timestamp AS order_estimated_delivery_date
FROM staging.orders;

-- ---------------------------------------------------------------------
-- Clients : une ligne par personne (customer_unique_id), textes normalisés.
-- La correspondance customer_id -> customer_unique_id reste dans staging.customers.
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS staging.customers_clean (
    customer_unique_id TEXT PRIMARY KEY,
    customer_id        TEXT,
    customer_city      TEXT,
    customer_state     TEXT);
TRUNCATE staging.customers_clean;

INSERT INTO staging.customers_clean (customer_unique_id, customer_id, customer_city, customer_state)
SELECT DISTINCT ON (customer_unique_id)
       customer_unique_id,
       customer_id,
       COALESCE(NULLIF(lower(unaccent(trim(customer_city))), ''), 'inconnu') AS customer_city,
       upper(trim(customer_state))                                         AS customer_state
FROM staging.customers
ORDER BY customer_unique_id, customer_id;

-- ---------------------------------------------------------------------
-- Vendeurs (même normalisation ; le pipeline Hop applique les mêmes règles au CSV)
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS staging.sellers_clean (
    seller_id    TEXT PRIMARY KEY,
    seller_city  TEXT,
    seller_state TEXT);
TRUNCATE staging.sellers_clean;

INSERT INTO staging.sellers_clean (seller_id, seller_city, seller_state)
SELECT DISTINCT ON (seller_id)
       seller_id,
       COALESCE(NULLIF(lower(unaccent(trim(seller_city))), ''), 'inconnu'),
       upper(trim(seller_state))
FROM staging.sellers
ORDER BY seller_id;

-- ---------------------------------------------------------------------
-- Produits : catégorie vide -> 'sem_categoria' ; traduction absente -> nom portugais
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS staging.products_clean (
    product_id    TEXT PRIMARY KEY,
    categorie_pt  TEXT,
    categorie_en  TEXT,
    poids_g       INTEGER,
    longueur_cm   INTEGER,
    hauteur_cm    INTEGER,
    largeur_cm    INTEGER,
    nb_photos     INTEGER);
TRUNCATE staging.products_clean;

INSERT INTO staging.products_clean
SELECT DISTINCT ON (p.product_id)
       p.product_id,
       COALESCE(NULLIF(trim(p.product_category_name), ''), 'sem_categoria'),
       NULL,
       NULLIF(trim(p.product_weight_g), '')::numeric::int,
       NULLIF(trim(p.product_length_cm), '')::numeric::int,
       NULLIF(trim(p.product_height_cm), '')::numeric::int,
       NULLIF(trim(p.product_width_cm), '')::numeric::int,
       NULLIF(trim(p.product_photos_qty), '')::numeric::int
FROM staging.products p
ORDER BY p.product_id;

-- ---------------------------------------------------------------------
-- Lignes de commande : correction de type et dédoublonnage, avec traçabilité
-- ---------------------------------------------------------------------
-- a) montants non numériques (après remplacement de la virgule décimale) -> rejets
INSERT INTO dwh.rejets (order_id, order_item_id, ligne_source, cause, etape, montant)
SELECT i.order_id, i.order_item_id, to_jsonb(i), 'montant_non_numerique', 'nettoyage', NULL
FROM staging.order_items i
WHERE replace(trim(i.price), ',', '.')         !~ '^-?[0-9]+(\.[0-9]+)?$'
   OR replace(trim(i.freight_value), ',', '.') !~ '^-?[0-9]+(\.[0-9]+)?$'
   OR trim(i.order_item_id)                    !~ '^[0-9]+$';

-- b) doublons exacts de (order_id, order_item_id) : le premier est gardé, les autres tracés
INSERT INTO dwh.rejets (order_id, order_item_id, ligne_source, cause, etape, montant)
SELECT order_id, order_item_id, to_jsonb(d) - 'rang', 'doublon', 'nettoyage',
       replace(trim(price), ',', '.')::numeric(10,2)
FROM (SELECT i.*, row_number() OVER (PARTITION BY order_id, trim(order_item_id) ORDER BY ctid) AS rang
      FROM staging.order_items i
      WHERE replace(trim(price), ',', '.')         ~ '^-?[0-9]+(\.[0-9]+)?$'
        AND replace(trim(freight_value), ',', '.') ~ '^-?[0-9]+(\.[0-9]+)?$'
        AND trim(order_item_id)                    ~ '^[0-9]+$') d
WHERE rang > 1;

-- c) lignes propres et typées
CREATE TABLE IF NOT EXISTS staging.order_items_propre (
    order_id               TEXT,
    order_item_id          INTEGER,
    product_id             TEXT,
    seller_id              TEXT,
    shipping_limit_date    TIMESTAMP,
    price                  NUMERIC(10,2),
    freight_value          NUMERIC(10,2),
    PRIMARY KEY (order_id, order_item_id));
TRUNCATE staging.order_items_propre;

INSERT INTO staging.order_items_propre
SELECT DISTINCT ON (order_id, trim(order_item_id)::int)
       order_id,
       trim(order_item_id)::int,
       product_id,
       seller_id,
       NULLIF(trim(shipping_limit_date), '')::timestamp,
       replace(trim(price), ',', '.')::numeric(10,2),
       replace(trim(freight_value), ',', '.')::numeric(10,2)
FROM staging.order_items
WHERE replace(trim(price), ',', '.')         ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND replace(trim(freight_value), ',', '.') ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND trim(order_item_id)                    ~ '^[0-9]+$'
ORDER BY order_id, trim(order_item_id)::int, ctid;

-- ---------------------------------------------------------------------
-- Second arrivage (aucun effet si les tables *_maj sont vides)
-- ---------------------------------------------------------------------
UPDATE staging.customers_clean c
SET customer_city  = COALESCE(NULLIF(lower(unaccent(trim(m.customer_city))), ''), 'inconnu'),
    customer_state = upper(trim(m.customer_state))
FROM staging.clients_maj m
WHERE m.customer_unique_id = c.customer_unique_id;

UPDATE staging.products_clean p
SET categorie_pt = COALESCE(NULLIF(trim(m.product_category_name), ''), 'sem_categoria')
FROM staging.produits_maj m
WHERE m.product_id = p.product_id;

UPDATE staging.sellers_clean s
SET seller_city  = COALESCE(NULLIF(lower(unaccent(trim(m.seller_city))), ''), 'inconnu'),
    seller_state = upper(trim(m.seller_state))
FROM staging.vendeurs_maj m
WHERE m.seller_id = s.seller_id;

-- Traduction des catégories (après le second arrivage, qui peut changer la catégorie)
UPDATE staging.products_clean p
SET categorie_en = COALESCE(
      (SELECT trim(t.product_category_name_english)
       FROM staging.product_category_name_translation t
       WHERE trim(t.product_category_name) = p.categorie_pt
       LIMIT 1),
      p.categorie_pt);

-- Journal : lignes de commande lues = gardées + rejetées au nettoyage
INSERT INTO dwh.etl_journal (etape, date_debut, date_fin, statut, lignes_lues, lignes_chargees, lignes_rejetees)
SELECT '02_staging_nettoyage', (SELECT t FROM debut_etape), clock_timestamp(), 'succes',
       (SELECT count(*) FROM staging.order_items),
       (SELECT count(*) FROM staging.order_items_propre),
       (SELECT count(*) FROM dwh.rejets WHERE etape = 'nettoyage');
