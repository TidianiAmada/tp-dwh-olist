-- =====================================================================
-- tp2_04_controles.sql — Points de contrôle du TP2
--   1. Le DDL s'exécute sans erreur : les 5 tables existent avec leur membre -1.
--   2. dim_date couvre toute la période des commandes.
--   3. Chaque fait est rattaché à une colonne source identifiée (commentaires du DDL).
--   4. Le grain est respecté : (order_id, order_item_id) est unique dans la source.
-- =====================================================================

-- 1. Tables de l'étoile et membres inconnus
SELECT t.table_name,
       (SELECT count(*) FROM information_schema.columns c
         WHERE c.table_schema = 'dwh' AND c.table_name = t.table_name) AS nb_colonnes
FROM information_schema.tables t
WHERE t.table_schema = 'dwh'
  AND t.table_name IN ('dim_date', 'dim_client', 'dim_produit', 'dim_vendeur', 'fait_ventes')
ORDER BY t.table_name;

SELECT 'dim_date' AS dimension, count(*) AS membre_inconnu FROM dwh.dim_date WHERE date_key = -1
UNION ALL SELECT 'dim_client',  count(*) FROM dwh.dim_client  WHERE client_key = -1
UNION ALL SELECT 'dim_produit', count(*) FROM dwh.dim_produit WHERE produit_key = -1
UNION ALL SELECT 'dim_vendeur', count(*) FROM dwh.dim_vendeur WHERE vendeur_key = -1;

-- 2. Couverture de la période : attendu 0
SELECT count(*) AS commandes_hors_dim_date
FROM orders o
WHERE o.order_purchase_timestamp IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM dwh.dim_date d
                  WHERE d.date_key = to_char(o.order_purchase_timestamp, 'YYYYMMDD')::int);

-- 3. Colonne source de chaque colonne de fait
SELECT a.attname AS colonne, col_description(a.attrelid, a.attnum) AS source
FROM pg_attribute a
WHERE a.attrelid = 'dwh.fait_ventes'::regclass AND a.attnum > 0 AND NOT a.attisdropped
ORDER BY a.attnum;

-- 4. Le grain choisi est une clé : attendu 0 doublon
SELECT count(*) AS doublons_de_grain
FROM (SELECT order_id, order_item_id FROM order_items
      GROUP BY 1, 2 HAVING count(*) > 1) x;

-- Question du TP2 : customer_id convient-il comme clé naturelle du client ?
-- customer_id est unique dans orders (une ligne par commande) : c'est justement le problème,
-- un même client réel a un customer_id par commande. On compte les personnes à plusieurs customer_id.
SELECT count(DISTINCT customer_id)        AS nb_customer_id,
       count(DISTINCT customer_unique_id) AS nb_personnes,
       count(DISTINCT customer_unique_id) FILTER (WHERE n > 1) AS personnes_avec_plusieurs_customer_id
FROM (SELECT customer_unique_id, customer_id,
             count(*) OVER (PARTITION BY customer_unique_id) AS n
      FROM customers) x;
