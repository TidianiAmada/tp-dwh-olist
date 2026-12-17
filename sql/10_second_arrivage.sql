-- =====================================================================
-- 10_second_arrivage.sql — Partie A, étape 5 : charger le second arrivage (SIMULÉ)
--
-- Prérequis : python scripts/generer_second_arrivage.py (crée data/second_arrivage/*.csv)
-- Ce script charge les fichiers de mises à jour dans staging.*_maj ; on REJOUE ensuite
-- 02 (applique les mises à jour) -> 05 -> 06 -> dim_vendeur -> 08 -> 09.
-- Résultat attendu (points de contrôle du cours) :
--   - chaque client modifié a deux versions dont une seule courante ;
--   - dim_produit garde le même nombre de lignes (SCD 1 : écrasement) ;
--   - fait_ventes garde le même nombre de lignes et le même total ;
--   - une deuxième exécution ne change aucun comptage.
-- =====================================================================

TRUNCATE staging.clients_maj, staging.produits_maj, staging.vendeurs_maj;

COPY staging.clients_maj  FROM '/data/second_arrivage/clients_maj.csv'  WITH (FORMAT csv, HEADER true);
COPY staging.produits_maj FROM '/data/second_arrivage/produits_maj.csv' WITH (FORMAT csv, HEADER true);
COPY staging.vendeurs_maj FROM '/data/second_arrivage/vendeurs_maj.csv' WITH (FORMAT csv, HEADER true);
