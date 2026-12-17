-- =====================================================================
-- 06_dim_client_scd2.sql — Partie A, étape 3b : Client en SCD type 2
--
-- Les six étapes de l'algorithme du cours (séquence 3, section 3), dans l'ordre :
--   1. Comparer staging à la VERSION COURANTE de dim_client (même customer_unique_id,
--      attributs suivis : ville, état).
--   2. Repérer les clients modifiés et les clients nouveaux, dans une table temporaire.
--   3. Clôturer l'ancienne version des modifiés : date_fin = date du chargement, est_courant = false.
--   4. Insérer leur nouvelle version : date_debut = date du chargement, date_fin = 9999-12-31.
--   5. Insérer les clients nouveaux (première version, mêmes bornes).
--   6. Vérifier qu'il existe exactement une version courante par clé naturelle.
-- Les deux défauts classiques évités ici : ne pas filtrer les clients INCHANGÉS à l'étape 2
-- (ils recevraient une nouvelle ligne à chaque exécution) et oublier l'étape 3
-- (deux versions courantes pour un même client).
-- Rejouable : sans changement en source, la table temporaire est vide et rien ne bouge.
-- =====================================================================

-- Étapes 1 et 2
DROP TABLE IF EXISTS pg_temp.clients_a_traiter;
CREATE TEMP TABLE clients_a_traiter AS
SELECT s.customer_unique_id,
       s.customer_city  AS ville,
       s.customer_state AS etat,
       CASE WHEN d.client_key IS NULL THEN 'nouveau' ELSE 'modifie' END AS nature
FROM staging.customers_clean s
LEFT JOIN dwh.dim_client d
       ON d.customer_unique_id = s.customer_unique_id
      AND d.est_courant
WHERE d.client_key IS NULL                                            -- clé absente : nouveau
   OR (d.ville, d.etat) IS DISTINCT FROM (s.customer_city, s.customer_state);  -- attribut changé

-- Étape 3 : clôturer
UPDATE dwh.dim_client d
SET date_fin    = CURRENT_DATE,
    est_courant = FALSE
FROM clients_a_traiter t
WHERE t.nature = 'modifie'
  AND d.customer_unique_id = t.customer_unique_id
  AND d.est_courant;

-- Étape 4 : nouvelle version des clients modifiés
INSERT INTO dwh.dim_client (customer_unique_id, ville, etat, date_debut, date_fin, est_courant)
SELECT customer_unique_id, ville, etat, CURRENT_DATE, DATE '9999-12-31', TRUE
FROM clients_a_traiter
WHERE nature = 'modifie';

-- Étape 5 : clients nouveaux
INSERT INTO dwh.dim_client (customer_unique_id, ville, etat, date_debut, date_fin, est_courant)
SELECT customer_unique_id, ville, etat, CURRENT_DATE, DATE '9999-12-31', TRUE
FROM clients_a_traiter
WHERE nature = 'nouveau';

-- Étape 6 : contrôle (résultat attendu : aucune ligne)
SELECT customer_unique_id
FROM dwh.dim_client
GROUP BY customer_unique_id
HAVING COUNT(*) FILTER (WHERE est_courant) <> 1;
