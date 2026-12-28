# Journal de bord — groupe 06 (Banque alimentaire)

Entrées reprises de l'historique Git du dépôt (dates et auteurs des commits).

| Date | Auteur | Travail |
|---|---|---|
| 2026-12-22 | Yassine | L1 : règles de gestion, schéma E-A, schéma relationnel, script de création |
| 2026-12-22 | Alassane | L2 : chargement des CSV, valeurs de contrôle C1–C9, 10 requêtes métier |
| 2026-12-23 | Alassane | L2 : captures C1–C9 et des 10 requêtes |
| 2026-12-23 | Yassine | L3 : normalisation (DF, BCNF, dénormalisation justifiée) |
| 2026-12-24 | Alex | L4 : table d'audit, triggers métier, package d'inscription groupée, tests |
| 2026-12-24 | Yassine | L6 : fragmentation par site, panne et reprise, MongoDB shardé, CAP/PACELC |
| 2026-12-25 | Alex | L4 : triggers de validation et d'audit, nettoyage de la démo de concurrence |
| 2026-12-26 | Alex | L5 : index, vue matérialisée, rôles, VPD, audit unifié, masquage |
| 2026-12-26 | Alassane | L7 : Redis (pic de trafic) et Neo4j (recommandation) |
| 2026-12-27 | Alex | L5 : privilèges nécessaires à la vue matérialisée |
| 2026-12-27 | Yassine | Intégration : alignement de L2 sur L1, L8 (ADR), rapport, README racine |

## Erreurs rencontrées et résolution

| Erreur (message exact) | Cause | Résolution |
|---|---|---|
| `ORA-02290: violation de contraintes (BANQUE.CK_ANTENNE_ROLE)` | L2 insérait `siège` / `site`, L1 n'accepte que `SIEGE` / `SITE` | L2 charge `SIEGE` / `SITE` |
| `ORA-02290` sur le motif de rejet | L2 utilisait `RESSOURCE_INEXISTANTE`, L1 : `MISSION_INEXISTANTE` | motif aligné sur L1 |
| `ORA-01861: le littéral ne concorde pas avec le format` | date texte insérée dans une colonne `DATE` (dépend du NLS) | `TO_DATE(…, 'YYYY-MM-DD HH24:MI:SS')` explicite |
| `ORA-46357` (VPD) à la relance | boucle sur la vue d'audit sans `DISTINCT` | `SELECT DISTINCT policy_name` |
| `ORA-28000: the account is locked` | panne simulée du site de Toulon | comportement attendu (L6) ; reprise par `ALTER USER … UNLOCK` |
| `PLS-00678: RETURN statement not allowed inside Compound Triggers` | `RETURN` dans le trigger composé `trg_inscription_regles` (L4) : trigger invalide, règles RG-10, RG-11, RG-13 non appliquées | `RETURN` remplacé par un indicateur `v_trouvee` |
| `05a_l5_privileges_system.sql` accordait `CREATE MATERIALIZED VIEW` et `QUERY REWRITE` à `CLUB` | script L5 écrit pour l'utilisateur `CLUB` | privilèges accordés à `BANQUE` |
| `PLS-00302: component 'FLUSH_UNIFIED_AUDIT_TRAIL' must be declared` | procédure absente depuis Oracle 21c | appel rendu optionnel (audit unifié écrit immédiatement) |
| `ORA-00904: "EXPRESSION": invalid identifier` | colonne inexistante dans `REDACTION_COLUMNS` | `function_parameters` |
| `SP2-0310` en lançant `06_l5_securite.sql` d'un bloc | le fichier est fait de blocs à connexions différentes | `lancer_securite.py` exécute chaque bloc avec sa connexion |
| `User has no SELECT privilege on V$SESSION` dans les plans de `05_l5_performance.sql` | `DBMS_XPLAN.DISPLAY_CURSOR` exige l'accès aux vues `V$` | `SELECT_CATALOG_ROLE` accordé à `BANQUE` dans `05a_l5_privileges_system.sql` |
| `ORA-00979: NVL(...): must appear in the GROUP BY clause or be used in an aggregate function` | collision d'alias `AS motif_rejet` avec `ORDER BY GROUPING(motif_rejet)` sur C2 (`ROLLUP`) | remplacé par `CASE WHEN GROUPING(motif) = 1 THEN 'TOTAL' ELSE motif END AS motif_rejet` |
| `fatal: 'origin/main' is not a commit and a branch 'dev_alassane' cannot be created from it` | branche distante non récupérée localement avant création de `dev_alassane` | `git fetch origin` puis `git checkout -b dev_alassane origin/main` |
| `fatal: not enough memory for initialization` (Git Credential Manager) | saturation RAM Windows (Docker/Oracle + SQL Developer + navigateur) lors d'un `git push` | libération mémoire / fusion via Pull Request GitHub |

---

## Partie L2 · Chargement et requêtes (M1-2)

- **19/11/2026 — Audit exploratoire des CSV (`donnees_groupe_06.zip`)** :
  - Recensement des volumes (`antennes.csv` : 4, `benevoles.csv` : 21 333, `missions.csv` : 57 143, `inscriptions.csv` : 351 230) et des défauts volontaires : `70` doublons d'e-mails (casse/espaces), `24` bénévoles sans e-mail, `358` opérations non valides (`229` missions inexistantes, `72` dates postérieures au début de mission, `57` montants négatifs) et `40` missions en sur-réservation historique.
  - Décision : fusion tracée des `70` doublons dans `BENEVOLE_DOUBLON` avec réattachement de leurs `1 148` inscriptions au bénévole canonique, et rejet tracé des `358` lignes invalides dans `INSCRIPTION_REJET` (pour C2).
  - Piège évité sur **C6** : grouper par `id_benevole` brut donnait `12 193` au lieu de **`12 183`** (double comptage des personnes en doublon). Le réattachement corrige C6 et confirme que `100 %` des `2 360` groupes (`id_groupe`) appartiennent à une seule personne distincte.
- **01/12/2026 — Chargement Oracle 26ai Free, C1–C9 et 10 requêtes métier** :
  - Chargement 100 % SQL via 4 tables externes Oracle (`ORGANIZATION EXTERNAL`, encodage `AL32UTF8`, ~16 s) avec script préalable `02a_setup_directory_system.sql` en `SYSTEM` (l'utilisateur `BANQUE` — `banque/banque@localhost:1521/FREEPDB1` — n'ayant pas `CREATE ANY DIRECTORY`).
  - Impasse sur la requête métier **Q4 (division relationnelle)** : la première écriture par double `NOT EXISTS` dépassait 40 s sur `350 872` lignes sans index ; réécrite en division par comptage (`HAVING COUNT(DISTINCT m.categorie) = (SELECT COUNT(DISTINCT categorie) FROM mission)`), exécutée en < 1 s (`19 318` bénévoles polyvalents).
  - Validation **C1–C9** : concordance exacte entre l'audit CSV et Oracle (`C1 = 21 263`, `C2 = 358`, `C3 = 323 496`, `C4 = 2026-11-15 / 7 956`, `C5 = 2 054 212 / 1 436 231 / 2 971 332 €`, `C6 = 12 183`, `C7 = 40`, `C8 = 1 631`, `C9 = 81 299 / 80 803 / 80 762 / 80 632`).
- **21–23/12/2026 — Alignement sur le schéma du groupe, captures SQL Developer et GitHub** :
  - Réadaptation complète des scripts L2 au schéma final à 7 tables retenu collectivement, suppression des tables temporaires `EXT_*`, réalisation des captures SQL Developer (`captures_C1_C9/C1.png`–`C9.png` et `10_requetes_SQL/R1.png`–`R10.png`) et harmonisation du dossier en `L2_Chargement_et_requetes`.

## Partie L7 · NoSQL (M4)

- **25/12/2026 — Choix des 2 moteurs NoSQL (Redis 7 + Neo4j 5) et déploiement Docker** :
  - Choix du duo **Redis 7** (Clé-valeur / In-memory) + **Neo4j 5** (Graphe) pour répondre directement aux deux besoins cités dans le sujet (*pic de trafic* et *recommandation*), en complément d'Oracle et MongoDB (L6).
  - Mise en place d'un `docker-compose-nosql.yml` léger (`maxmemory 128mb` pour Redis, heap `512m` pour Neo4j) et de deux scripts Python **sans aucune dépendance externe** (Python standard uniquement) afin d'assurer la reproductibilité sur une installation neuve.
- **25–26/12/2026 — Exécution, mesures et captures Redis & Neo4j** :
  - **Redis 7 (pic collecte nationale `2026-11-15`)** : `3 136` missions du pic chargées en pipeline (`9 415` commandes, `0` erreur) en `1,72 s` pour **`2,25 MiB`** en RAM ; classements temps réel `ZSET` (`Avignon : 3 358`, `Marseille : 2 317`, `Toulon : 1 622` = `7 297` confirmées, 100 % cohérent avec Oracle) ; script Lua atomique `EVAL` (`8` demandes sur `5` places → `5` acceptées, `3` refusées, `0` sur-réservation) ; benchmark sur `1 000` lectures `HGET places_restantes` = **`0,85 ms/req`** (**`1 179 req/s`**).
  - **Neo4j 5 (recommandation & flux multi-sites)** : chargement en `9,10 s` de `4` Antennes, `500` Bénévoles les plus actifs (dédupliqués), `11 315` Missions et `12 723` relations `[:INSCRIT_A]` ; recommandation Cypher Top 5 pour `Bertrand Sarah (19045)` (5 missions sur `Site Toulon`, `score = 2`, sans filtre géographique codé en dur) ; matrice des flux multi-sites en `250,1 ms` (`1 092` déplacements inter-antennes, confirmant Avignon comme pôle d'attraction et Toulon comme antenne la plus mobile).
  - Captures réalisées dans `redis-cli` et **Neo4j Browser** (`L7_NoSQL/captures/`), rédaction de `L7_NoSQL/README.md` et push sur `dev_alassane` (commit `d327567`).
