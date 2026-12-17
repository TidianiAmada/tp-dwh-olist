-- =====================================================================
-- tp2_01_dwh_ddl.sql — Étape 4 du TP2 : DDL du schéma dwh (même fichier que sql/03_dwh_ddl.sql du TP3)
--
-- Conventions du cours (séquence 2) :
--   - clés de substitution : date_key, client_key, produit_key, vendeur_key
--   - membre « inconnu » : clé -1 dans chaque dimension
--   - SCD 2 : date_debut, date_fin (9999-12-31 pour la version courante), est_courant
-- Grain de la table de faits : UNE LIGNE D'ARTICLE DE COMMANDE (order_id, order_item_id).
-- Dimension dégénérée : order_id (et order_status, ajouté pour filtrer le chiffre d'affaires).
-- Rejouable : CREATE ... IF NOT EXISTS et ON CONFLICT DO NOTHING.
-- =====================================================================

CREATE SCHEMA IF NOT EXISTS dwh;

-- ---------------------------------------------------------------------
-- Dimension Date (clé AAAAMMJJ, comme dans le cours)
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dwh.dim_date (
    date_key      INTEGER  PRIMARY KEY,
    date_complete DATE,                   -- NULL pour le membre inconnu
    annee         SMALLINT,
    trimestre     SMALLINT,
    mois          SMALLINT,
    nom_mois      VARCHAR(20) NOT NULL,
    jour_semaine  SMALLINT,               -- 1 = lundi ... 7 = dimanche (ISO)
    nom_jour      VARCHAR(20) NOT NULL,
    est_weekend   BOOLEAN
);

-- ---------------------------------------------------------------------
-- Dimension Client — SCD 2 sur ville et état
-- Clé naturelle : customer_unique_id (customer_id change à chaque commande)
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dwh.dim_client (
    client_key         INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_unique_id TEXT NOT NULL,
    ville              TEXT,
    etat               CHAR(2),
    date_debut         DATE NOT NULL,
    date_fin           DATE NOT NULL DEFAULT '9999-12-31',
    est_courant        BOOLEAN NOT NULL DEFAULT TRUE
);
-- Une seule version courante par client : garanti par la base, pas seulement par le flux
CREATE UNIQUE INDEX IF NOT EXISTS ux_dim_client_courant
    ON dwh.dim_client (customer_unique_id) WHERE est_courant;
CREATE INDEX IF NOT EXISTS ix_dim_client_nk ON dwh.dim_client (customer_unique_id, date_debut, date_fin);

-- ---------------------------------------------------------------------
-- Dimension Produit — SCD 1 (on écrase : une recatégorisation corrige le passé)
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dwh.dim_produit (
    produit_key   INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id    TEXT NOT NULL UNIQUE,
    categorie_pt  TEXT,
    categorie_en  TEXT,
    poids_g       INTEGER,
    longueur_cm   INTEGER,
    hauteur_cm    INTEGER,
    largeur_cm    INTEGER,
    nb_photos     INTEGER,
    date_maj      TIMESTAMP NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------
-- Dimension Vendeur — SCD 2, alimentée par le pipeline Apache Hop
-- (transformation « Dimension lookup/update »). Colonnes techniques attendues par Hop :
--   vendeur_key (« Table maximum + 1 »), version (obligatoire pour Hop),
--   date_debut / date_fin (plage de validité), est_courant (« Last version »).
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dwh.dim_vendeur (
    vendeur_key  INTEGER PRIMARY KEY,
    version      INTEGER,
    date_debut   DATE,
    date_fin     DATE,
    seller_id    TEXT,
    ville        TEXT,
    etat         CHAR(2),
    est_courant  BOOLEAN
);
CREATE INDEX IF NOT EXISTS ix_dim_vendeur_nk ON dwh.dim_vendeur (seller_id, date_debut, date_fin);

-- ---------------------------------------------------------------------
-- Membres « inconnus » (clé -1) : une vente dont la dimension est introuvable
-- pointe vers -1 au lieu d'être perdue ou de faire échouer le chargement.
-- OVERRIDING SYSTEM VALUE impose une valeur à une colonne d'identité.
-- ---------------------------------------------------------------------
INSERT INTO dwh.dim_date (date_key, date_complete, annee, trimestre, mois, nom_mois, jour_semaine, nom_jour, est_weekend)
VALUES (-1, NULL, NULL, NULL, NULL, 'Inconnu', NULL, 'Inconnu', NULL)
ON CONFLICT DO NOTHING;

INSERT INTO dwh.dim_client (client_key, customer_unique_id, ville, etat, date_debut, date_fin, est_courant)
OVERRIDING SYSTEM VALUE
VALUES (-1, 'Inconnu', 'Inconnu', 'XX', '1900-01-01', '9999-12-31', TRUE)
ON CONFLICT DO NOTHING;

INSERT INTO dwh.dim_produit (produit_key, product_id, categorie_pt, categorie_en)
OVERRIDING SYSTEM VALUE
VALUES (-1, 'Inconnu', 'inconnu', 'unknown')
ON CONFLICT DO NOTHING;

INSERT INTO dwh.dim_vendeur (vendeur_key, version, date_debut, date_fin, seller_id, ville, etat, est_courant)
VALUES (-1, 1, '1900-01-01', '9999-12-31', 'Inconnu', 'Inconnu', 'XX', TRUE)
ON CONFLICT DO NOTHING;

-- ---------------------------------------------------------------------
-- Table de faits des ventes (DDL du TP2)
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dwh.fait_ventes (
    date_key       INTEGER       NOT NULL REFERENCES dwh.dim_date (date_key),
    client_key     INTEGER       NOT NULL REFERENCES dwh.dim_client (client_key),
    produit_key    INTEGER       NOT NULL REFERENCES dwh.dim_produit (produit_key),
    vendeur_key    INTEGER       NOT NULL REFERENCES dwh.dim_vendeur (vendeur_key),
    order_id       VARCHAR(32)   NOT NULL,   -- dimension dégénérée
    order_item_id  INTEGER       NOT NULL,
    order_status   VARCHAR(20)   NOT NULL,   -- dimension dégénérée (filtre du CA)
    price          NUMERIC(10,2) NOT NULL,   -- fait additif
    freight_value  NUMERIC(10,2) NOT NULL,   -- fait additif
    PRIMARY KEY (order_id, order_item_id)
);
CREATE INDEX IF NOT EXISTS ix_fait_ventes_date    ON dwh.fait_ventes (date_key);
CREATE INDEX IF NOT EXISTS ix_fait_ventes_client  ON dwh.fait_ventes (client_key);
CREATE INDEX IF NOT EXISTS ix_fait_ventes_produit ON dwh.fait_ventes (produit_key);
CREATE INDEX IF NOT EXISTS ix_fait_ventes_vendeur ON dwh.fait_ventes (vendeur_key);

-- ---------------------------------------------------------------------
-- Traçabilité (point de contrôle du TP2) : chaque colonne de fait est rattachée
-- à une colonne source identifiée. Visible avec \d+ dwh.fait_ventes ou dans pgAdmin.
-- ---------------------------------------------------------------------
COMMENT ON TABLE  dwh.fait_ventes IS 'Grain : une ligne = un article d''une commande Olist (order_id, order_item_id)';
COMMENT ON COLUMN dwh.fait_ventes.price         IS 'Source : order_items.price — additif';
COMMENT ON COLUMN dwh.fait_ventes.freight_value IS 'Source : order_items.freight_value — additif';
COMMENT ON COLUMN dwh.fait_ventes.order_id      IS 'Source : order_items.order_id — dimension dégénérée';
COMMENT ON COLUMN dwh.fait_ventes.order_item_id IS 'Source : order_items.order_item_id — rang de l''article';
COMMENT ON COLUMN dwh.fait_ventes.order_status  IS 'Source : orders.order_status — dimension dégénérée';
COMMENT ON COLUMN dwh.fait_ventes.date_key      IS 'Source : orders.order_purchase_timestamp -> dim_date';
COMMENT ON COLUMN dwh.fait_ventes.client_key    IS 'Source : orders.customer_id -> customers.customer_unique_id -> dim_client';
COMMENT ON COLUMN dwh.fait_ventes.produit_key   IS 'Source : order_items.product_id -> dim_produit';
COMMENT ON COLUMN dwh.fait_ventes.vendeur_key   IS 'Source : order_items.seller_id -> dim_vendeur';
