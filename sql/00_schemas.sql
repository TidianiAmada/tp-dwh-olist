-- =====================================================================
-- 00_schemas.sql — Schémas, extension et tables techniques (exécution unique, rejouable)
--   staging : zone de préparation (copie brute en TEXT, puis tables nettoyées)
--   dwh     : entrepôt (étoile des ventes) + rejets, journal et contrôles
-- =====================================================================

CREATE EXTENSION IF NOT EXISTS unaccent;   -- retirer les accents des villes

CREATE SCHEMA IF NOT EXISTS staging;
CREATE SCHEMA IF NOT EXISTS dwh;

-- Table de rejets (cours, séquence 3 section 5) : une ligne invalide ne disparaît jamais en silence.
CREATE TABLE IF NOT EXISTS dwh.rejets (
    rejet_id        BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id        TEXT,
    order_item_id   TEXT,
    ligne_source    JSONB,           -- la ligne source complète, pour la corriger puis la rejouer
    cause           TEXT NOT NULL,   -- produit_absent, montant_non_numerique, doublon, commande_absente
    etape           TEXT NOT NULL,   -- nettoyage, charge_faits
    montant         NUMERIC(10,2),   -- montant rejeté, utile au rapprochement
    date_execution  TIMESTAMP NOT NULL DEFAULT now()
);

-- Journal d'exécution : une ligne par étape (début, fin, statut, lignes lues, chargées, rejetées).
-- Contrôle simple : lignes_lues = lignes_chargees + lignes_rejetees.
CREATE TABLE IF NOT EXISTS dwh.etl_journal (
    journal_id       BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    etape            TEXT NOT NULL,
    date_debut       TIMESTAMP NOT NULL,
    date_fin         TIMESTAMP NOT NULL,
    statut           TEXT NOT NULL CHECK (statut IN ('succes', 'echec')),
    lignes_lues      BIGINT,
    lignes_chargees  BIGINT,
    lignes_rejetees  BIGINT
);

-- Résultats des contrôles de qualité (un lot par exécution de 09_qualite_journal.sql).
-- Le workflow Hop s'arrête en échec si le dernier lot contient un statut KO.
CREATE TABLE IF NOT EXISTS dwh.controles_qualite (
    controle_id     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    execution       TIMESTAMP NOT NULL,
    famille         TEXT NOT NULL,   -- complétude et unicité, validité, intégrité référentielle, rapprochement
    controle        TEXT NOT NULL,
    attendu         NUMERIC,
    obtenu          NUMERIC,
    statut          TEXT NOT NULL CHECK (statut IN ('OK', 'KO', 'INFO'))
);
