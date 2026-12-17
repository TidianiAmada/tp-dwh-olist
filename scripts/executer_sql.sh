#!/usr/bin/env bash
# Exécute la chaîne SQL du TP3 (Partie A) dans le conteneur PostgreSQL (macOS / Linux / Git Bash).
# Usage (depuis le dossier du kit) :
#   ./scripts/executer_sql.sh                  # chargement initial, dim_vendeur en SQL (variante 07)
#   ./scripts/executer_sql.sh --sans-vendeur   # dim_vendeur laissée au pipeline Hop
#   ./scripts/executer_sql.sh --second-arrivage
set -euo pipefail

scripts=(00_schemas 01_staging_brut 02_staging_nettoyage 03_dwh_ddl 04_dim_date
         05_dim_produit_scd1 06_dim_client_scd2 07_dim_vendeur_sql 08_fait_ventes 09_qualite_journal)
for arg in "$@"; do
  case "$arg" in
    --second-arrivage)
      scripts=(10_second_arrivage 02_staging_nettoyage 05_dim_produit_scd1 06_dim_client_scd2
               07_dim_vendeur_sql 08_fait_ventes 09_qualite_journal) ;;
  esac
done
for arg in "$@"; do
  if [ "$arg" = "--sans-vendeur" ]; then
    scripts=("${scripts[@]/07_dim_vendeur_sql}")
  fi
done

for s in "${scripts[@]}"; do
  [ -z "$s" ] && continue
  echo "=== $s.sql ==="
  docker compose exec -T postgres psql -U olist -d olist -v ON_ERROR_STOP=1 -f "/sql/$s.sql"
done
echo "Terminé."
