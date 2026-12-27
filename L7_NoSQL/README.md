# L7 · NoSQL (M4) — Guide des fichiers du dossier

Ce dossier contient l'implémentation complète et **100 % rejouable** des deux moteurs NoSQL retenus pour la **Banque alimentaire (Groupe 06)** : **Redis 7** (absorption du pic de trafic de la collecte nationale) et **Neo4j 5** (recommandation de missions et analyse des flux multi-sites).

---

## Rôle et importance de chaque fichier

| Fichier | Rôle exact | Pourquoi il est indispensable |
| :--- | :--- | :--- |
| **[docker-compose-nosql.yml](./docker-compose-nosql.yml)** | Déploie les deux conteneurs Docker `nosql-redis` (Redis 7, port `6379`) et `nosql-neo4j` (Neo4j 5 Community, ports `7474` / `7687`) avec une empreinte mémoire maîtrisée. | Garantit un environnement **identique et reproductible** sur n'importe quelle machine (Windows, macOS, Linux) lors de la relance par l'enseignante. |
| **[01_redis_pic_trafic.py](./01_redis_pic_trafic.py)** | Charge depuis les CSV les `3 136` missions du jour de pic (`2026-11-15`) dans Redis (Hashes + TTL + Sorted Sets `ZSET`), exécute le test de réservation atomique Lua anti-sur-réservation et mesure la latence sur `1 000` lectures (`0,85 ms/req`). | Redis ne disposant pas d'import CSV natif, ce script (sans aucune dépendance externe, Python standard uniquement) rend le livrable Redis **rejouable en une commande** et produit les mesures exactes du rapport. |
| **[02_neo4j_recommandation.py](./02_neo4j_recommandation.py)** | Charge le graphe réel (`4` Antennes, `500` Bénévoles les plus actifs dédupliqués, `11 315` Missions, `12 723` relations `[:INSCRIT_A]`) via l'API HTTP de Neo4j, puis exécute et chronomètre les 3 requêtes Cypher (recommandation, mobilité multi-sites, binômes). | Automatise le nettoyage/déduplication des CSV (cohérent avec L2) et l'import dans Neo4j sans `pip install`, tout en vérifiant les résultats en ligne de commande. |
| **[02_neo4j_requetes.cypher](./02_neo4j_requetes.cypher)** | Regroupe les requêtes Cypher commentées (filtrage collaboratif, matrice des flux multi-sites et visualisation graphique de `Bertrand Sarah`). | Permet d'exécuter les requêtes directement dans **Neo4j Browser** (`http://localhost:7474`, `neo4j` / `BanqueAlim2026`) pour explorer le graphe et réaliser les captures d'écran du rapport. |
| **[L7_nosql.md](./L7_nosql.md)** | Rapport technique complet du livrable L7 (justification des 2 moteurs, architecture polyglotte, structures de données et résultats mesurés). | Synthèse prête à être intégrée dans le rapport final du groupe. |

---

## Ordre d'exécution (sur une installation neuve)

Depuis la racine du dépôt (où se trouvent les 4 CSV du groupe 06) :

```powershell
# 1. Démarrer Redis 7 et Neo4j 5
docker compose -f L7_NoSQL/docker-compose-nosql.yml up -d

# 2. Exécuter le cas d'usage Redis (pic de trafic)
python L7_NoSQL/01_redis_pic_trafic.py

# 3. Charger le graphe Neo4j et exécuter les recommandations Cypher
python L7_NoSQL/02_neo4j_recommandation.py
```
