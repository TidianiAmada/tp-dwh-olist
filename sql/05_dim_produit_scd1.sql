-- =====================================================================
-- 05_dim_produit_scd1.sql — Partie A, étape 3a : Produit en SCD type 1
--
-- SCD 1 = on ÉCRASE l'ancienne valeur, sans historique :
--   produit nouveau                    -> INSERT
--   produit connu, attribut modifié    -> UPDATE (date_maj mise à jour)
--   produit connu, rien de changé      -> aucune écriture (WHERE ... IS DISTINCT FROM)
-- Rejouable : une deuxième exécution sans changement ne modifie aucune ligne.
-- =====================================================================

INSERT INTO dwh.dim_produit AS d
       (product_id, categorie_pt, categorie_en, poids_g, longueur_cm, hauteur_cm, largeur_cm, nb_photos)
SELECT product_id, categorie_pt, categorie_en, poids_g, longueur_cm, hauteur_cm, largeur_cm, nb_photos
FROM staging.products_clean
ON CONFLICT (product_id) DO UPDATE
SET categorie_pt = EXCLUDED.categorie_pt,
    categorie_en = EXCLUDED.categorie_en,
    poids_g      = EXCLUDED.poids_g,
    longueur_cm  = EXCLUDED.longueur_cm,
    hauteur_cm   = EXCLUDED.hauteur_cm,
    largeur_cm   = EXCLUDED.largeur_cm,
    nb_photos    = EXCLUDED.nb_photos,
    date_maj     = now()
WHERE (d.categorie_pt, d.categorie_en, d.poids_g, d.longueur_cm, d.hauteur_cm, d.largeur_cm, d.nb_photos)
      IS DISTINCT FROM
      (EXCLUDED.categorie_pt, EXCLUDED.categorie_en, EXCLUDED.poids_g, EXCLUDED.longueur_cm,
       EXCLUDED.hauteur_cm, EXCLUDED.largeur_cm, EXCLUDED.nb_photos);
