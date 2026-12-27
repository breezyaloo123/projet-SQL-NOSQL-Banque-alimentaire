#!/bin/bash
# L6 - fragmentation par site : 3 schémas, liens, vues globales.
# Se lance depuis n'importe où : bash lancer_distribution.sh
export MSYS_NO_PATHCONV=1
HERE="$(cd "$(dirname "$0")" && pwd)"; HEREW="$(cd "$(dirname "$0")" && pwd -W)"
C=localhost:1521/FREEPDB1; S="docker exec oracle-bdd sqlplus -L -s"
# Vérifications préalables : Docker et le conteneur Oracle du kit doivent tourner
docker info >/dev/null 2>&1 || { echo "ERREUR : Docker n'est pas démarré (lancer Docker Desktop)." >&2; exit 1; }
docker exec oracle-bdd true >/dev/null 2>&1 || { echo "ERREUR : le conteneur oracle-bdd ne tourne pas (docker start oracle-bdd)." >&2; exit 1; }
mkdir -p "$HERE/resultats"
docker exec -u root oracle-bdd mkdir -p /tmp/projet/sql
docker cp "$HEREW/." oracle-bdd:/tmp/projet/sql/; docker exec -u root oracle-bdd chmod -R a+rwX /tmp/projet
{
echo "##### Droits SYS et création des schémas de site"; $S "/ as sysdba" @/tmp/projet/sql/00b_droits_sys.sql | grep -v "^$"
echo "##### Droits du siège"; $S banque/banque@$C @/tmp/projet/sql/10_site_droits.sql | grep -v "^$"
for s in "marseille 2" "toulon 3" "avignon 4"; do set -- $s
  echo "##### Fragment du site $1"; $S site_$1/site_$1@$C @/tmp/projet/sql/11_fragment_site.sql $2 | grep -v "^$"
done
echo "##### Liens et vues globales"; $S banque/banque@$C @/tmp/projet/sql/12_liens_vues.sql | grep -v "^$"
echo "##### Coût de la fragmentation"; $S banque/banque@$C @/tmp/projet/sql/16_mesures_distribution.sql | grep -v "^$"
} 2>&1 | tee "$HERE/resultats/11_distribution.txt"
