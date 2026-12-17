-- =====================================================================
-- 04_dim_date.sql — Générer la dimension Date avec generate_series
-- Bornes : années complètes entre la plus ancienne et la plus récente date
-- d'achat (Olist : 2016-01-01 à 2018-12-31, soit 1 096 jours + le membre -1).
-- Noms des mois et des jours écrits en français : indépendants de la langue du serveur.
-- Rejouable : ON CONFLICT DO NOTHING.
-- =====================================================================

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
             (SELECT date_trunc('year', min(order_purchase_timestamp)) FROM staging.v_orders_typed),
             (SELECT date_trunc('year', max(order_purchase_timestamp)) + interval '1 year - 1 day' FROM staging.v_orders_typed),
             interval '1 day') AS g) AS jours
ON CONFLICT (date_key) DO NOTHING;
