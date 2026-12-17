-- =====================================================================
-- 09_qualite_journal.sql — Partie C : contrôles de qualité et journal
--
-- Quatre familles (cours, séquence 3 section 5) :
--   complétude et unicité, validité, intégrité référentielle, rapprochement source/cible.
-- Règle de rapprochement : source = cible + rejets, pour les LIGNES et pour les MONTANTS.
-- Tous les contrôles sont écrits en UNE requête : ils partagent la même date d'exécution.
-- Statut : OK (attendu), KO (anomalie bloquante), INFO (à commenter dans le rapport).
-- Le workflow Hop échoue si le dernier lot contient au moins un KO.
-- =====================================================================

INSERT INTO dwh.controles_qualite (execution, famille, controle, attendu, obtenu, statut)
WITH
  src AS (SELECT count(*) AS nb, COALESCE(sum(price), 0) AS somme FROM staging.order_items_propre),
  cib AS (SELECT count(*) AS nb, COALESCE(sum(price), 0) AS somme FROM dwh.fait_ventes),
  rej AS (SELECT count(*) AS nb, COALESCE(sum(montant), 0) AS somme
          FROM dwh.rejets WHERE etape = 'charge_faits'),
  c(famille, controle, attendu, obtenu, regle) AS (
    -- Rapprochement source / cible
    SELECT 'rapprochement', 'Lignes : source = cible + rejets', src.nb::numeric, (cib.nb + rej.nb)::numeric, 'egal'
      FROM src, cib, rej
    UNION ALL
    SELECT 'rapprochement', 'Montants (price) : source = cible + rejets', src.somme, cib.somme + rej.somme, 'egal'
      FROM src, cib, rej
    UNION ALL
    SELECT 'rapprochement', 'Lignes brutes = lignes propres + rejets du nettoyage',
           (SELECT count(*) FROM staging.order_items),
           (SELECT count(*) FROM staging.order_items_propre)
             + (SELECT count(*) FROM dwh.rejets WHERE etape = 'nettoyage'), 'egal'
    -- Complétude et unicité
    UNION ALL
    SELECT 'complétude et unicité', 'Clients source = versions courantes de dim_client',
           (SELECT count(*) FROM staging.customers_clean),
           (SELECT count(*) FROM dwh.dim_client WHERE est_courant AND client_key <> -1), 'egal'
    UNION ALL
    SELECT 'complétude et unicité', 'Vendeurs source = versions courantes de dim_vendeur',
           (SELECT count(*) FROM staging.sellers_clean),
           (SELECT count(*) FROM dwh.dim_vendeur WHERE est_courant AND vendeur_key <> -1), 'egal'
    UNION ALL
    SELECT 'complétude et unicité', 'Clients avec plus d''une version courante', 0,
           (SELECT count(*) FROM (SELECT customer_unique_id FROM dwh.dim_client WHERE est_courant
                                  GROUP BY 1 HAVING count(*) > 1) x), 'egal'
    UNION ALL
    SELECT 'complétude et unicité', 'Vendeurs avec plus d''une version courante', 0,
           (SELECT count(*) FROM (SELECT seller_id FROM dwh.dim_vendeur WHERE est_courant
                                  GROUP BY 1 HAVING count(*) > 1) x), 'egal'
    UNION ALL
    SELECT 'complétude et unicité', 'Commandes dont customer_id est vide', 0,
           (SELECT count(*) FROM staging.orders WHERE NULLIF(trim(customer_id), '') IS NULL), 'egal'
    UNION ALL
    SELECT 'complétude et unicité', 'Commandes sans date de livraison (normal si non livrées)', NULL,
           (SELECT count(*) FROM staging.v_orders_typed WHERE order_delivered_customer_date IS NULL), 'info'
    -- Validité
    UNION ALL
    SELECT 'validité', 'Lignes de faits avec un prix ou des frais négatifs', 0,
           (SELECT count(*) FROM dwh.fait_ventes WHERE price < 0 OR freight_value < 0), 'egal'
    UNION ALL
    SELECT 'validité', 'Commandes livrées avant leur date d''achat', NULL,
           (SELECT count(*) FROM staging.v_orders_typed
             WHERE order_delivered_customer_date < order_purchase_timestamp), 'info'
    -- Intégrité référentielle
    UNION ALL
    SELECT 'intégrité référentielle', 'Lignes dont le produit est absent de dim_produit (en rejets)', NULL,
           (SELECT count(*) FROM dwh.rejets WHERE cause = 'produit_absent'), 'info'
    UNION ALL
    SELECT 'intégrité référentielle', 'Faits rattachés au client inconnu (-1)', NULL,
           (SELECT count(*) FROM dwh.fait_ventes WHERE client_key = -1), 'info'
    UNION ALL
    SELECT 'intégrité référentielle', 'Faits rattachés au vendeur inconnu (-1)', NULL,
           (SELECT count(*) FROM dwh.fait_ventes WHERE vendeur_key = -1), 'info'
    UNION ALL
    SELECT 'intégrité référentielle', 'Faits rattachés à la date inconnue (-1)', NULL,
           (SELECT count(*) FROM dwh.fait_ventes WHERE date_key = -1), 'info'
  )
SELECT now(), famille, controle, attendu, obtenu,
       CASE WHEN regle = 'info' THEN 'INFO'
            WHEN attendu = obtenu THEN 'OK'
            ELSE 'KO' END
FROM c;

-- Journal de l'étape qualité : statut echec si un contrôle est KO
INSERT INTO dwh.etl_journal (etape, date_debut, date_fin, statut, lignes_lues, lignes_chargees, lignes_rejetees)
SELECT '09_qualite', max(execution), clock_timestamp(),
       CASE WHEN bool_or(statut = 'KO') THEN 'echec' ELSE 'succes' END,
       count(*), count(*) FILTER (WHERE statut <> 'KO'), count(*) FILTER (WHERE statut = 'KO')
FROM dwh.controles_qualite
WHERE execution = (SELECT max(execution) FROM dwh.controles_qualite);

-- Affichage du dernier lot de contrôles
SELECT famille, controle, attendu, obtenu, statut
FROM dwh.controles_qualite
WHERE execution = (SELECT max(execution) FROM dwh.controles_qualite)
ORDER BY controle_id;
