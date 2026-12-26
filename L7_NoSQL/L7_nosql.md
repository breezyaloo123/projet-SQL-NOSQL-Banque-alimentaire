# L7 · NoSQL (M4) — Banque alimentaire (Groupe 06)

Fichiers de ce dossier (prêts pour Git, aucune dépendance Python externe requise) :
- [docker-compose-nosql.yml](./docker-compose-nosql.yml) : pile Docker légère (**Redis 7** + **Neo4j 5 Community**)
- [01_redis_pic_trafic.py](./01_redis_pic_trafic.py) : cache des missions du pic, classements temps réel (`ZSET`), réservation atomique Lua et benchmark de latence
- [02_neo4j_recommandation.py](./02_neo4j_recommandation.py) : chargement du graphe réel + 3 requêtes Cypher (recommandation, mobilité multi-sites, binômes)
- [02_neo4j_requetes.cypher](./02_neo4j_requetes.cypher) : requêtes Cypher prêtes pour **Neo4j Browser** (`http://localhost:7474`)

---

## 1. Architecture polyglotte retenue (2 moteurs NoSQL complémentaires en L7)

En complément d'**Oracle** (source de vérité ACID transactionnelle, L1–L6) et de **MongoDB shardé** (L6), nous déployons **2 moteurs NoSQL dédiés** répondant chacun à un besoin explicitement cité dans le sujet :

```mermaid
flowchart LR
    APP["Application Banque Alimentaire"]
    APP -->|"Ecritures ACID, CA, multi-sites"| ORA["Oracle 26ai Free (CP / PC-EC)"]
    APP -->|"Pic collecte nationale (cache < 1 ms, compteurs)"| RED["Redis 7 (Cle-valeur / PA-EL)"]
    APP -->|"Recommandations & flux multi-sites"| NEO["Neo4j 5 (Graphe)"]
    APP -->|"Historique sharde par benevole"| MON["MongoDB 7 sharde (L6)"]
```

---

## 2. Moteur 1 — Redis 7 (Clé-valeur / In-memory) : absorption du pic de trafic

### Besoin métier réel
Lors de la **collecte nationale annuelle (`2026-11-15`)**, la plateforme encaisse **7 956 opérations valides en une journée** (dont `7 297` confirmées), soit **18,3×** le trafic habituel (`435` ops/jour). Interroger Oracle à chaque affichage de disponibilité ou tableau de bord saturait inutilement la base transactionnelle.

### Structures de données utilisées
- **Hash (`mission:<id>`) + `EXPIRE 3600`** : fiche mission et compteur `places_restantes` en mémoire.
- **Sorted Sets (`ZSET`)** : classements temps réel en $O(\log N)$ (`leaderboard:sites:pic_2026_11_15`, `leaderboard:categories:pic_2026_11_15`, `leaderboard:missions:pic_2026_11_15`).
- **Script Lua (`EVAL`)** : décrémentation conditionnelle atomique (`GET >= n` puis `DECRBY n` en une opération indivisible côté serveur Redis, zéro sur-réservation).

### Mesures réelles obtenues sur nos données (`01_redis_pic_trafic.py`)
- **Chargement en pipeline** : `3 136` missions du pic (`9 415` commandes Redis, `0` erreur) en **`1,72 s`**, pour seulement **`2,25 MiB` en RAM**.
- **Classement temps réel du pic `2026-11-15`** (`7 297` confirmées = cohérent à 100 % avec R2 de L5) :
  - Sites : `Site Avignon` (`3 358`) · `Site Marseille` (`2 317`) · `Site Toulon` (`1 622`).
  - Catégories : `transport` (`1 927`) · `distribution` (`1 912`) · `tri` (`1 821`) · `collecte` (`1 637`).
- **Réservation atomique Lua** : `8` demandes sur une mission de capacité `5` → **`5` acceptées, `3` refusées** (`0` sur-réservation, reste `0`).
- **Benchmark de latence** : **`1 000` lectures `HGET places_restantes`** en **`848,05 ms`** soit **`0,85 ms/req`** (**`1 179 req/s`** sur une connexion unique).

---

## 3. Moteur 2 — Neo4j 5 (Graphe) : recommandation et mobilité multi-sites

### Besoin métier réel
Le sujet mentionne explicitement les **besoins de recommandation** et les opérations **multi-sites** (`12 183` bénévoles actifs sur ≥ 2 sites). En SQL relationnel, calculer un filtrage collaboratif à 3 sauts (`bénévole → mission → autre bénévole → nouvelle mission → site`) impose plusieurs auto-jointures coûteuses ; en base orientée graphe, la traversée suit directement les pointeurs d'arêtes.

### Modèle de graphe chargé (`02_neo4j_recommandation.py`)
- **Nœuds** : `4 Antenne`, `500 Benevole` (les plus actifs, dédupliqués), `11 315 Mission`.
- **Relations** : `(:Antenne)-[:DEPEND_DE]->(:Antenne)`, `(:Benevole)-[:RATTACHE_A]->(:Antenne)`, `(:Mission)-[:ORGANISEE_PAR]->(:Antenne)`, **`12 723` relations `(:Benevole)-[:INSCRIT_A]->(:Mission)`** (chargées en `9,10 s`).

### Résultats réels des 3 requêtes Cypher

1. **Recommandation par filtrage collaboratif pour `Bertrand Sarah` (`id = 19045`)** :
   - Top 5 missions non encore réalisées, recommandées d'après les pairs partageant le plus de missions communes (`score = 2`) :
     - `Mission distribution 54589` (`Site Toulon`), `Mission transport 51221` (`Site Toulon`), `Mission tri 48227` (`Site Toulon`), `Mission distribution 55900` (`Site Toulon`), `Mission tri 52404` (`Site Toulon`).
2. **Matrice des flux multi-sites (`250 ms`)** — déplacements hors antenne de rattachement :
   - `Site Toulon → Site Avignon` : **226** déplacements (`114` bénévoles mobiles)
   - `Site Marseille → Site Avignon` : **202** déplacements (`100` bénévoles)
   - `Site Toulon → Site Marseille` : **182** déplacements (`103` bénévoles)
   - `Site Avignon → Site Marseille` : **179** déplacements (`106` bénévoles)
   - `Site Avignon → Site Toulon` : **171** déplacements (`106` bénévoles)
   - `Site Marseille → Site Toulon` : **132** déplacements (`84` bénévoles)
3. **Top 5 binômes de co-participation (`269 ms`)** : `Tom Dupont & Manon Morel`, `Ali Lefebvre & Ali Blanc`, `Louis Girard & Ali Durand`, `Clara Benali & Emma Mercier`, `Zoé Robert & Yanis Roussel` (`2` missions partagées).

---

## 4. Comment tester

```powershell
# 1. Demarrer Redis + Neo4j
docker compose -f L7_NoSQL/docker-compose-nosql.yml up -d

# 2. Executer les benchmarks Redis et Neo4j
python L7_NoSQL/01_redis_pic_trafic.py
python L7_NoSQL/02_neo4j_recommandation.py
```

- **Redis CLI** : `docker exec -it nosql-redis redis-cli ZREVRANGE leaderboard:sites:pic_2026_11_15 0 -1 WITHSCORES`
- **Neo4j Browser (capture visuelle du graphe !)** : ouvrir `http://localhost:7474` (`neo4j` / `BanqueAlim2026`) et coller les requêtes de [02_neo4j_requetes.cypher](./02_neo4j_requetes.cypher).
