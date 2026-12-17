-- =====================================================================
-- tp2_03_flocon_produit.sql — Étape 6 du TP2 : variante en flocon de la dimension Produit
--
-- Étoile (retenue)   : dwh.dim_produit contient directement categorie_pt et categorie_en.
-- Flocon (variante)  : dim_produit -> dim_categorie -> dim_categorie_trad (schéma dwh_flocon).
-- Le script crée la variante, la remplit depuis la base Olist et compare les deux formes :
-- nombre de jointures, redondance des libellés, même résultat.
-- Rejouable : le schéma dwh_flocon est recréé à chaque exécution.
-- =====================================================================

DROP SCHEMA IF EXISTS dwh_flocon CASCADE;
CREATE SCHEMA dwh_flocon;

CREATE TABLE dwh_flocon.dim_categorie (
    categorie_key  INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    categorie_pt   TEXT NOT NULL UNIQUE);

CREATE TABLE dwh_flocon.dim_categorie_trad (
    categorie_key  INTEGER PRIMARY KEY REFERENCES dwh_flocon.dim_categorie (categorie_key),
    categorie_en   TEXT NOT NULL);

CREATE TABLE dwh_flocon.dim_produit (
    produit_key    INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id     VARCHAR(32) NOT NULL UNIQUE,
    categorie_key  INTEGER NOT NULL REFERENCES dwh_flocon.dim_categorie (categorie_key),
    poids_g        INTEGER);

-- Remplissage depuis la base opérationnelle
INSERT INTO dwh_flocon.dim_categorie (categorie_pt)
SELECT DISTINCT COALESCE(NULLIF(trim(product_category_name), ''), 'sem_categoria')
FROM products
ORDER BY 1;

INSERT INTO dwh_flocon.dim_categorie_trad (categorie_key, categorie_en)
SELECT c.categorie_key, COALESCE(t.product_category_name_english, c.categorie_pt)
FROM dwh_flocon.dim_categorie c
LEFT JOIN product_category_name_translation t ON t.product_category_name = c.categorie_pt;

INSERT INTO dwh_flocon.dim_produit (product_id, categorie_key, poids_g)
SELECT p.product_id, c.categorie_key, p.product_weight_g::int
FROM products p
JOIN dwh_flocon.dim_categorie c
  ON c.categorie_pt = COALESCE(NULLIF(trim(p.product_category_name), ''), 'sem_categoria');

-- Comparaison 1 : redondance. En étoile, chaque libellé est répété sur tous ses produits.
SELECT (SELECT count(*) FROM dwh_flocon.dim_produit)   AS libelles_stockes_en_etoile,
       (SELECT count(*) FROM dwh_flocon.dim_categorie) AS libelles_stockes_en_flocon;

-- Comparaison 2 : le CA par catégorie en anglais, calculé ici depuis la base opérationnelle
-- (la table de faits sera chargée au TP3). Flocon : 3 jointures pour atteindre categorie_en.
SELECT t.categorie_en, SUM(oi.price) AS ca
FROM order_items oi
JOIN dwh_flocon.dim_produit p        ON p.product_id = oi.product_id
JOIN dwh_flocon.dim_categorie c      ON c.categorie_key = p.categorie_key
JOIN dwh_flocon.dim_categorie_trad t ON t.categorie_key = c.categorie_key
GROUP BY t.categorie_en
ORDER BY ca DESC
LIMIT 5;

-- Après le TP3, les deux requêtes du cours donnent le même CA :
--   Étoile (1 jointure) :
--     SELECT p.categorie_en, SUM(f.price) FROM dwh.fait_ventes f
--     JOIN dwh.dim_produit p ON p.produit_key = f.produit_key GROUP BY p.categorie_en;
--   Flocon (3 jointures) : fait -> dim_produit -> dim_categorie -> dim_categorie_trad.
