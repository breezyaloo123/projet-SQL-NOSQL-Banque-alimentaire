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
