# TP2 et TP3 — Entrepôt Olist (kit de correction)

Cours « Entrepôt de données » (Lov2teach), séquence 3 — Alimentation ETL. Parties A (SQL), B (Apache Hop), C (qualité).
Le guide pas à pas détaillé accompagne ce kit ; ce fichier n'en reprend que l'essentiel.

## Contenu

```
docker-compose.yml        PostgreSQL 16 + Apache Hop Web 2.20.0 (compose du cours, + volume ./sql)
data/                     déposer ici les 9 CSV Kaggle (non fournis : licence CC BY-NC-SA)
data/second_arrivage/     créé par scripts/generer_second_arrivage.py (données simulées)
sql/tp2/                  TP2 : base Olist, DDL de l'étoile, dim_date, variante flocon, contrôles
sql/00 … 10               TP3 : chaîne ETL en SQL (partie A), qualité et journal (partie C)
hop/tp3-olist/            projet Hop : connexion olist, pipelines, workflows wf_tp2_modele, wf_tp3_chargement, wf_tp3_second_arrivage
scripts/                  exécution de la chaîne SQL (PowerShell / bash), second arrivage
```

## Démarrage rapide

```powershell
docker compose up -d
# CSV Olist dans data/, puis :
.\scripts\executer_sql.ps1 -SansVendeur      # partie A (dim_vendeur sera chargée par Hop)
# Hop Web : http://localhost:8080/ui -> projet tp3-olist -> workflows/wf_tp3_chargement.hwf
python scripts/generer_second_arrivage.py    # puis workflow wf_tp3_second_arrivage.hwf
```

Connexion (cours) : hôte `postgres` depuis Hop, `localhost` depuis le poste ; port 5432 ; base `olist` ;
utilisateur `olist` ; mot de passe `olist_tp`.

## TP2

```powershell
foreach ($s in 'tp2_00_base_olist','tp2_01_dwh_ddl','tp2_02_dim_date','tp2_03_flocon_produit','tp2_04_controles') {
  docker compose exec -T postgres psql -U olist -d olist -v ON_ERROR_STOP=1 -f "/sql/tp2/$s.sql" }
```

Ou dans Hop Web : workflows/wf_tp2_modele.hwf.

## Ordre de chargement du TP3

00 schémas → 01 staging brut (COPY) → 02 nettoyage → 03 DDL → 04 dim_date → 05 dim_produit (SCD 1)
→ 06 dim_client (SCD 2) → dim_vendeur (pipeline Hop, ou 07 en SQL) → 08 faits → 09 qualité et journal.
Second arrivage : 10 → 02 → 05 → 06 → dim_vendeur (vendeurs_maj.csv) → 08 → 09.

Ne pas mélanger, sur une même base, le pipeline Hop et le script 07 pour dim_vendeur.
