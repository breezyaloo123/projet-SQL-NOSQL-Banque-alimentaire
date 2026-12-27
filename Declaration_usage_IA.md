# Déclaration d'usage de l'IA générative — Groupe 06 (Banque alimentaire)

## 1. Outils d'IA générative utilisés
- **Antigravity (Google DeepMind / Gemini)** : assistant principal utilisé en local pour l'exploration des CSV, la génération/débogage des scripts SQL/PL-SQL/Python/Docker et la structuration de la documentation technique.
- **Claude Code (Anthropic)** : utilisé ponctuellement par un membre du groupe lors de la structuration initiale de la documentation L1/L3.

---

## 2. Usages réalisés
L'IA a été mobilisée comme **accélérateur de développement et d'analyse**, jamais comme boîte noire :
- **Audit exploratoire** : écriture de scripts Python d'inspection des 4 CSV du groupe 06 pour recenser les volumes, anomalies (70 doublons d'e-mails, 358 inscriptions invalides, 40 sur-réservations) et calculer une référence indépendante des valeurs de contrôle C1 à C9.
- **Écriture et optimisation de scripts** : génération des scripts DDL (contraintes nommées), tables externes Oracle, requêtes métier L2, triggers et package PL/SQL L4, plans `DBMS_XPLAN` et politiques VPD/RLS L5, configurations Docker (MongoDB shardé L6, Redis 7 et Neo4j 5 L7) et type objet M2-1.
- **Rédaction et synthèse** : aide à la mise en forme des tableaux de mesures, des diagrammes Merise/Mermaid et de la structure imposée des ADR (volet RGPD inclus).

---

## 3. Ce que nous avons vérifié, gardé et corrigé nous-mêmes
- **Validation collective du schéma** : nous avons refusé la première proposition de modèle générée par l'IA (8 tables avec `CATEGORIE_MISSION`, `id_parrain` et colonne virtuelle `email_normalise`) pour imposer le **schéma consensuel à 7 tables** retenu en équipe (`id_siege`, `categorie` en `CHECK`, `GROUPE_INSCRIPTION(id_groupe, date_creation)`, `BENEVOLE_DOUBLON`, `INSCRIPTION_REJET`), et fait réadapter l'ensemble des scripts et de la base en conséquence.
- **Exécution réelle et contrôle indépendant** : toutes les valeurs de contrôle **C1 à C9**, les **10 requêtes métier**, les plans d'exécution **avant/après**, les comptes de sécurité RLS et les requêtes **Redis / Neo4j** ont été exécutés sur nos propres conteneurs Docker (schéma Oracle **`BANQUE`** — `banque/banque@localhost:1521/FREEPDB1`) et vérifiés manuellement dans **SQL Developer**, **Neo4j Browser** et **PowerShell** (avec nos propres captures d'écran).
- **Vérification des règles métier** : nous avons explicitement contrôlé les subtilités du domaine (aucune mission affectée au Siège Paris, site d'une inscription = site de sa mission, unicité des bénévoles par e-mail normalisé) avant de valider les requêtes.

---

## 4. Cas concrets où l'IA s'est trompée (et comment nous l'avons détecté)

### Cas 1 — Biais méthodologique dans la vérification des dépendances fonctionnelles (L3)
- **Erreur de l'IA** : dans la première version de `L3_Normalisation`, l'IA avait proposé de prouver qu'il y avait « 0 violation de DF » en exécutant des requêtes `GROUP BY ... HAVING COUNT(DISTINCT ...) > 1` sur la vue `V_OPERATIONS_A_PLAT` — or cette vue était construite **à partir des tables déjà normalisées** (où les clés primaires garantissaient déjà artificiellement 0 violation).
- **Détection** : en questionnant directement la méthode (*« Comment as-tu vérifié qu'il n'y a aucune violation de ces DF ? »*), nous avons repéré ce raisonnement circulaire.
- **Correction** : nous avons distingué clairement l'état des **CSV bruts** (où `email_normalise → id_benevole` était réellement violée **70 fois** et `id_groupe → id_benevole` **10 fois**) de l'état post-déduplication L2, et ajouté un contre-exemple de DF fausse (`id_benevole → mission_id_antenne` violée `12 183` fois = C6) pour prouver que la requête détecte bien les violations.

### Cas 2 — Erreurs SQL / outillage générées à la première passe
- **Erreur C2 (`ORA-00979`)** : la requête `ROLLUP` générée initialement par l'IA utilisait `NVL(motif_rejet, 'TOTAL') AS motif_rejet`, provoquant `ORA-00979` sous Oracle 26ai Free. Détectée immédiatement à l'exécution réelle sur `oracle-bdd` et corrigée avec `CASE WHEN GROUPING(motif) = 1 THEN 'TOTAL' ELSE motif END AS motif_rejet`.
- **Erreur de performance (L3 & L2 Q4)** : la division relationnelle en double `NOT EXISTS` et l'`UPDATE` corrélé de `MISSION.PLACES_CONFIRMEES` générés au premier jet bloquaient sur nos `350 872` lignes ; détectés en chronométrant l'exécution réelle et remplacés par `HAVING COUNT(DISTINCT ...)` et `MERGE INTO` (< 1 s).
