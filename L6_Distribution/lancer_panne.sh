#!/bin/bash
# L6 - panne du site de Toulon, puis reprise. Nécessite lancer_distribution.sh déjà exécuté.
export MSYS_NO_PATHCONV=1
HERE="$(cd "$(dirname "$0")" && pwd)"; HEREW="$(cd "$(dirname "$0")" && pwd -W)"
C=localhost:1521/FREEPDB1; S="docker exec oracle-bdd sqlplus -L -s"
# Vérifications préalables : Docker et le conteneur Oracle du kit doivent tourner
docker info >/dev/null 2>&1 || { echo "ERREUR : Docker n'est pas démarré (lancer Docker Desktop)." >&2; exit 1; }
docker exec oracle-bdd true >/dev/null 2>&1 || { echo "ERREUR : le conteneur oracle-bdd ne tourne pas (docker start oracle-bdd)." >&2; exit 1; }
mkdir -p "$HERE/resultats"
docker exec -u root oracle-bdd mkdir -p /tmp/projet/sql
docker cp "$HEREW/." oracle-bdd:/tmp/projet/sql/; docker exec -u root oracle-bdd chmod -R a+rwX /tmp/projet
sysq() { printf "ALTER SESSION SET CONTAINER=FREEPDB1;\n$1\nEXIT\n" | docker exec -i oracle-bdd sqlplus -L -s "/ as sysdba" | grep -v "^$"; }
{
echo "##### 0. Création de la procédure résiliente"; $S banque/banque@$C @/tmp/projet/sql/13_resilient.sql | grep -v "^$"
echo "##### 1. Fonctionnement normal"; $S banque/banque@$C @/tmp/projet/sql/13_normal.sql | grep -v "^$"
echo "##### 2. PANNE du site de Toulon (compte verrouillé)"; sysq "ALTER USER site_toulon ACCOUNT LOCK;"
$S banque/banque@$C @/tmp/projet/sql/13_panne.sql | grep -v "^$"
echo "##### 3. REPRISE du site de Toulon"; sysq "ALTER USER site_toulon ACCOUNT UNLOCK;"
$S banque/banque@$C @/tmp/projet/sql/13_reprise.sql | grep -v "^$"
} 2>&1 | tee "$HERE/resultats/13_panne_reprise.txt"
