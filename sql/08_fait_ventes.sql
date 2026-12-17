-- =====================================================================
-- 08_fait_ventes.sql — Partie A, étape 4 : charger la table de faits
--
-- Ordre impératif : dimensions D'ABORD (04 à 07 + pipeline Hop), faits ENSUITE.
-- Sinon la recherche des clés ne trouve rien et tout le CA part sur le client inconnu (-1).
--
-- Recherche des clés de substitution (LEFT JOIN + COALESCE(..., -1)) :
--   date_key    : AAAAMMJJ de la date d'achat ; -1 si absente
--   client_key  : customer_id -> customer_unique_id (staging.customers) -> version COURANTE de dim_client
--   vendeur_key : seller_id -> version COURANTE de dim_vendeur
--   produit_key : product_id ; produit absent -> la ligne part en dwh.rejets (cause produit_absent)
-- Chargement INCRÉMENTAL : seules les lignes absentes de la cible sont insérées
-- (NOT EXISTS sur la clé (order_id, order_item_id)). Conséquences :
--   - rejouable : une 2e exécution n'insère rien ;
--   - historique SCD 2 respecté : une vente déjà chargée garde la version du client
--     qui était courante à son chargement, même après un déménagement.
-- =====================================================================

DROP TABLE IF EXISTS pg_temp.debut_etape;
CREATE TEMP TABLE debut_etape AS SELECT clock_timestamp() AS t;

-- 1) Isoler les lignes orphelines au lieu de les supprimer (rejouable : pas de double rejet)
INSERT INTO dwh.rejets (order_id, order_item_id, ligne_source, cause, etape, montant)
SELECT s.order_id, s.order_item_id::text, to_jsonb(s), 'produit_absent', 'charge_faits', s.price
FROM staging.order_items_propre s
WHERE NOT EXISTS (SELECT 1 FROM dwh.dim_produit p WHERE p.product_id = s.product_id)
  AND NOT EXISTS (SELECT 1 FROM dwh.rejets r
                  WHERE r.order_id = s.order_id AND r.order_item_id = s.order_item_id::text
                    AND r.cause = 'produit_absent');

INSERT INTO dwh.rejets (order_id, order_item_id, ligne_source, cause, etape, montant)
SELECT s.order_id, s.order_item_id::text, to_jsonb(s), 'commande_absente', 'charge_faits', s.price
FROM staging.order_items_propre s
WHERE NOT EXISTS (SELECT 1 FROM staging.v_orders_typed o WHERE o.order_id = s.order_id)
  AND EXISTS (SELECT 1 FROM dwh.dim_produit p WHERE p.product_id = s.product_id)
  AND NOT EXISTS (SELECT 1 FROM dwh.rejets r
                  WHERE r.order_id = s.order_id AND r.order_item_id = s.order_item_id::text
                    AND r.cause = 'commande_absente');

-- 2) Charger les lignes valides absentes de la cible
INSERT INTO dwh.fait_ventes
       (date_key, client_key, produit_key, vendeur_key, order_id, order_item_id, order_status, price, freight_value)
SELECT COALESCE(dd.date_key, -1),
       COALESCE(dc.client_key, -1),
       dp.produit_key,
       COALESCE(dv.vendeur_key, -1),
       s.order_id,
       s.order_item_id,
       o.order_status,
       s.price,
       s.freight_value
FROM staging.order_items_propre s
JOIN staging.v_orders_typed o   ON o.order_id = s.order_id
JOIN dwh.dim_produit dp         ON dp.product_id = s.product_id
LEFT JOIN (SELECT DISTINCT ON (customer_id) customer_id, customer_unique_id
           FROM staging.customers ORDER BY customer_id) c
                                ON c.customer_id = o.customer_id
LEFT JOIN dwh.dim_date dd       ON dd.date_key = to_char(o.order_purchase_timestamp, 'YYYYMMDD')::int
LEFT JOIN dwh.dim_client dc     ON dc.customer_unique_id = c.customer_unique_id AND dc.est_courant
LEFT JOIN dwh.dim_vendeur dv    ON dv.seller_id = s.seller_id AND dv.est_courant
WHERE NOT EXISTS (SELECT 1 FROM dwh.fait_ventes f
                  WHERE f.order_id = s.order_id AND f.order_item_id = s.order_item_id);

-- Journal : lues = chargées + rejetées (cumul de la cible)
INSERT INTO dwh.etl_journal (etape, date_debut, date_fin, statut, lignes_lues, lignes_chargees, lignes_rejetees)
SELECT '08_fait_ventes', (SELECT t FROM debut_etape), clock_timestamp(), 'succes',
       (SELECT count(*) FROM staging.order_items_propre),
       (SELECT count(*) FROM dwh.fait_ventes),
       (SELECT count(*) FROM dwh.rejets WHERE etape = 'charge_faits');
