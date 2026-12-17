-- =====================================================================
-- tp2_02_dim_date.sql — Étape 5 du TP2 : générer dwh.dim_date avec generate_series
--
-- 1. Vérifier les vraies bornes des commandes (Olist : 2016-09-04 au 2018-10-17)
-- 2. Générer les années complètes qui les englobent : 2016-01-01 au 2018-12-31
--    = 366 + 365 + 365 = 1 096 jours, plus le membre -1 => 1 097 lignes.
-- Rejouable : ON CONFLICT DO NOTHING (la ligne -1 est créée par tp2_01_dwh_ddl.sql).
-- =====================================================================

-- 1. Bornes réelles
SELECT MIN(order_purchase_timestamp) AS premiere_commande,
       MAX(order_purchase_timestamp) AS derniere_commande
FROM orders;

-- 2. Une ligne par jour des années couvertes par les commandes
INSERT INTO dwh.dim_date
    (date_key, date_complete, annee, trimestre, mois, nom_mois, jour_semaine, nom_jour, est_weekend)
SELECT to_char(d, 'YYYYMMDD')::int,
       d,
       EXTRACT(YEAR    FROM d)::smallint,
       EXTRACT(QUARTER FROM d)::smallint,
       EXTRACT(MONTH   FROM d)::smallint,
       (ARRAY['janvier','février','mars','avril','mai','juin','juillet',
              'août','septembre','octobre','novembre','décembre'])[EXTRACT(MONTH FROM d)::int],
       EXTRACT(ISODOW FROM d)::smallint,
       (ARRAY['lundi','mardi','mercredi','jeudi','vendredi','samedi','dimanche'])[EXTRACT(ISODOW FROM d)::int],
       EXTRACT(ISODOW FROM d) IN (6, 7)
FROM (SELECT g::date AS d
      FROM generate_series(
             (SELECT date_trunc('year', MIN(order_purchase_timestamp)) FROM orders),
             (SELECT date_trunc('year', MAX(order_purchase_timestamp)) + interval '1 year - 1 day' FROM orders),
             interval '1 day') AS g) AS jours
ON CONFLICT (date_key) DO NOTHING;

-- 3. Contrôles : 1 097 lignes pour Olist ; aucune commande hors période
SELECT count(*) AS nb_lignes_dim_date FROM dwh.dim_date;
SELECT count(*) AS commandes_sans_date_dans_dim_date
FROM orders o
WHERE o.order_purchase_timestamp IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM dwh.dim_date d
                  WHERE d.date_key = to_char(o.order_purchase_timestamp, 'YYYYMMDD')::int);
