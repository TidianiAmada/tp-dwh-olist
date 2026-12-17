# Exécute la chaîne SQL du TP3 (Partie A) dans le conteneur PostgreSQL, depuis Windows PowerShell.
# Usage (depuis le dossier du kit) :
#   .\scripts\executer_sql.ps1                 # chargement initial, dim_vendeur en SQL (variante 07)
#   .\scripts\executer_sql.ps1 -SansVendeur    # chargement initial, dim_vendeur laissée au pipeline Hop
#   .\scripts\executer_sql.ps1 -SecondArrivage # applique le second arrivage puis recharge
param(
  [switch]$SansVendeur,
  [switch]$SecondArrivage
)
$ErrorActionPreference = "Stop"

if ($SecondArrivage) {
  $scripts = @("10_second_arrivage", "02_staging_nettoyage", "05_dim_produit_scd1", "06_dim_client_scd2",
               "07_dim_vendeur_sql", "08_fait_ventes", "09_qualite_journal")
} else {
  $scripts = @("00_schemas", "01_staging_brut", "02_staging_nettoyage", "03_dwh_ddl", "04_dim_date",
               "05_dim_produit_scd1", "06_dim_client_scd2", "07_dim_vendeur_sql", "08_fait_ventes",
               "09_qualite_journal")
}
if ($SansVendeur) { $scripts = $scripts | Where-Object { $_ -ne "07_dim_vendeur_sql" } }

foreach ($s in $scripts) {
  Write-Host "=== $s.sql ===" -ForegroundColor Cyan
  docker compose exec -T postgres psql -U olist -d olist -v ON_ERROR_STOP=1 -f "/sql/$s.sql"
  if ($LASTEXITCODE -ne 0) { Write-Host "Échec sur $s.sql" -ForegroundColor Red; exit 1 }
}
Write-Host "Terminé." -ForegroundColor Green
