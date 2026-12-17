-- =====================================================================
-- 07_dim_vendeur_sql.sql — VARIANTE SQL de la dimension Vendeur (SCD 2)
--
-- Dans le TP, dim_vendeur est chargée par le pipeline Hop p_dim_vendeur.hpl (partie B).
-- Ce script fait la même chose en SQL : solution de secours si Hop n'est pas disponible,
-- et référence pour comparer les comptages. N'exécutez PAS les deux sur la même base.
-- Comme Hop : vendeur_key = maximum de la table + 1, et une colonne version.
-- =====================================================================

DROP TABLE IF EXISTS pg_temp.vendeurs_a_traiter;
CREATE TEMP TABLE vendeurs_a_traiter AS
SELECT s.seller_id, s.seller_city AS ville, s.seller_state AS etat,
       CASE WHEN d.vendeur_key IS NULL THEN 'nouveau' ELSE 'modifie' END AS nature,
       COALESCE(d.version, 0) + 1 AS version
FROM staging.sellers_clean s
LEFT JOIN dwh.dim_vendeur d ON d.seller_id = s.seller_id AND d.est_courant
WHERE d.vendeur_key IS NULL
   OR (d.ville, d.etat) IS DISTINCT FROM (s.seller_city, s.seller_state);

UPDATE dwh.dim_vendeur d
SET date_fin = CURRENT_DATE, est_courant = FALSE
FROM vendeurs_a_traiter t
WHERE t.nature = 'modifie' AND d.seller_id = t.seller_id AND d.est_courant;

INSERT INTO dwh.dim_vendeur (vendeur_key, version, date_debut, date_fin, seller_id, ville, etat, est_courant)
SELECT (SELECT GREATEST(COALESCE(max(vendeur_key), 0), 0) FROM dwh.dim_vendeur)
         + row_number() OVER (ORDER BY seller_id),
       version, CURRENT_DATE, DATE '9999-12-31', seller_id, ville, etat, TRUE
FROM vendeurs_a_traiter;
