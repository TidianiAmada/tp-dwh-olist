"""Génère le « second arrivage » SIMULÉ du TP3 à partir des CSV Olist.

Olist ne contient aucun historique de changement : on fabrique donc quelques modifications,
annoncées comme données simulées, pour tester les SCD :
  - clients_maj.csv   : 25 clients réels qui déménagent        -> SCD 2 (nouvelle version)
  - produits_maj.csv  : 15 produits recatégorisés               -> SCD 1 (écrasement)
  - vendeurs_maj.csv  : 10 vendeurs qui changent de ville/État  -> SCD 2 via Hop
Le tirage est déterministe (tri par identifiant) : tous les étudiants obtiennent les mêmes fichiers.

Usage :  python scripts/generer_second_arrivage.py [dossier_olist] [dossier_sortie]
         (par défaut : data -> data/second_arrivage)
Aucune bibliothèque externe n'est nécessaire.
"""
import csv
import os
import sys
import unicodedata

src = sys.argv[1] if len(sys.argv) > 1 else "data"
dst = sys.argv[2] if len(sys.argv) > 2 else os.path.join("data", "second_arrivage")
os.makedirs(dst, exist_ok=True)

# Destinations de déménagement (avec accents volontaires : le nettoyage doit les absorber)
DESTINATIONS = [
    ("20040", "rio de janeiro", "RJ"), ("30110", "belo horizonte", "MG"),
    ("80010", "curitiba", "PR"), ("40010", "salvador", "BA"),
    ("90010", "porto alegre", "RS"), ("70040", "brasília", "DF"),
    ("60010", "fortaleza", "CE"), ("50010", "recife", "PE"),
]


def lire(nom):
    with open(os.path.join(src, nom), encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def ecrire(nom, entete, lignes):
    with open(os.path.join(dst, nom), "w", encoding="utf-8", newline="") as f:
        w = csv.writer(f)
        w.writerow(entete)
        w.writerows(lignes)
    print(f"{nom:20s} {len(lignes):3d} lignes")


def normaliser(ville):
    """Même règle que le nettoyage SQL : trim, sans accents, minuscules."""
    sans_accents = unicodedata.normalize("NFKD", ville.strip()).encode("ascii", "ignore").decode()
    return sans_accents.lower()


def demenager(rang, villes_actuelles):
    """Choisit une destination absente des villes actuelles (après nettoyage)."""
    connues = {normaliser(v) for v in villes_actuelles}
    for k in range(len(DESTINATIONS)):
        d = DESTINATIONS[(rang + k) % len(DESTINATIONS)]
        if normaliser(d[1]) not in connues:
            return d
    return DESTINATIONS[0]


# 1. Clients : un client réel = customer_unique_id ; on prend les 25 premiers par ordre alphabétique
clients = {}   # customer_unique_id -> ensemble des villes vues (un client peut en avoir plusieurs)
for c in lire("olist_customers_dataset.csv"):
    clients.setdefault(c["customer_unique_id"], set()).add(c["customer_city"])
choisis = sorted(clients)[:25]
ecrire("clients_maj.csv",
       ["customer_unique_id", "customer_city", "customer_state"],
       [[u, *demenager(i, clients[u])[1:]] for i, u in enumerate(choisis)])

# 2. Produits : 15 produits catégorisés reçoivent une autre catégorie existante
produits = sorted((p for p in lire("olist_products_dataset.csv") if p["product_category_name"]),
                  key=lambda p: p["product_id"])
categories = sorted({p["product_category_name"] for p in produits})
lignes = []
for i, p in enumerate(produits[:15]):
    autres = [c for c in categories if c != p["product_category_name"]] or categories
    lignes.append([p["product_id"], autres[(i * 7) % len(autres)]])
ecrire("produits_maj.csv", ["product_id", "product_category_name"], lignes)

# 3. Vendeurs : même en-tête que olist_sellers_dataset.csv (le pipeline Hop lit les deux)
vendeurs = sorted(lire("olist_sellers_dataset.csv"), key=lambda s: s["seller_id"])[:10]
ecrire("vendeurs_maj.csv", ["seller_id", "seller_zip_code_prefix", "seller_city", "seller_state"],
       [[s["seller_id"], *demenager(i + 3, {s["seller_city"]})] for i, s in enumerate(vendeurs)])
