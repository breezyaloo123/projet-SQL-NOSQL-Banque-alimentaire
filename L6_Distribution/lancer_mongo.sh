#!/bin/bash
# L6 - collection MongoDB shardée : export depuis Oracle, cluster, chargement, sharding, mesures.
# Variable facultative : KIT = dossier du kit du cours (par défaut D:/SQL/bdd-kit).
export MSYS_NO_PATHCONV=1
HERE="$(cd "$(dirname "$0")" && pwd)"; HEREW="$(cd "$(dirname "$0")" && pwd -W)"
KIT="${KIT:-D:/SQL/bdd-kit}"; C=localhost:1521/FREEPDB1
# Vérifications préalables : Docker et le conteneur Oracle du kit doivent tourner
docker info >/dev/null 2>&1 || { echo "ERREUR : Docker n'est pas démarré (lancer Docker Desktop)." >&2; exit 1; }
docker exec oracle-bdd true >/dev/null 2>&1 || { echo "ERREUR : le conteneur oracle-bdd ne tourne pas (docker start oracle-bdd)." >&2; exit 1; }
mkdir -p "$HERE/resultats"
set -e
echo ">>> 1. Export des inscriptions valides depuis Oracle (JSON)"
docker exec -u root oracle-bdd mkdir -p /tmp/projet/sql /tmp/projet/resultats
docker cp "$HEREW/14_export_json.sql" oracle-bdd:/tmp/projet/sql/; docker exec -u root oracle-bdd chmod -R a+rwX /tmp/projet
docker exec oracle-bdd sqlplus -L -s banque/banque@$C @/tmp/projet/sql/14_export_json.sql
docker cp oracle-bdd:/tmp/projet/resultats/inscriptions.jsonl "$HEREW/inscriptions.jsonl"
echo "    $(wc -l < "$HERE/inscriptions.jsonl") documents exportés"
echo ">>> 2. Démarrage et initialisation du cluster MongoDB du kit"
docker compose -f "$KIT/2-mongodb-cluster/docker-compose.yml" up -d configsvr1 shard1a shard2a shard3a mongos
docker cp "$KIT/2-mongodb-cluster/init-cluster.sh" mongos:/tmp/init.sh
until docker exec mongos mongosh --quiet --eval 'db.adminCommand({ping:1}).ok' >/dev/null 2>&1; do sleep 3; done
docker exec mongos bash /tmp/init.sh | tail -2
echo ">>> 3. Chargement, choix de la clé, sharding"
docker cp "$HEREW/inscriptions.jsonl" mongos:/tmp/inscriptions.jsonl
docker cp "$HEREW/15_mongo_shard.js" mongos:/tmp/15.js
docker cp "$HEREW/15b_mongo_mesures.js" mongos:/tmp/15b.js
{ docker exec mongos mongosh --quiet --file /tmp/15.js; docker exec mongos mongosh --quiet --file /tmp/15b.js; } 2>&1 | tee "$HERE/resultats/15_mongo_shard.txt"
echo ">>> Terminé. Résultats dans resultats/15_mongo_shard.txt"
