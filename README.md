# Banque alimentaire — Data Storage Systems (SQL & NoSQL), groupe 06

Projet de trois membres : L1 et L8 réalisés ensemble ; Yassine (L3, L6), Alassane (L2, L7), Alex (L4, L5).
Sujet n°6 : siège à Paris, sites de Marseille, Toulon et Avignon ; 21 263 bénévoles, 57 143 missions, 350 872 inscriptions valides.

## Contenu

| Dossier | Livrable | Contenu |
|---|---|---|
| `L1_Modèle/` | L1 | règles de gestion, schéma E-A, schéma relationnel, création du schéma `banque` |
| `L2_Chargement_et_requetes/` | L2 | chargement des CSV, valeurs de contrôle C1–C9, 10 requêtes métier |
| `L3_normalisation/` | L3 | dépendances fonctionnelles, 3NF/BCNF, dénormalisation justifiée |
| `L4_Fiabilite/` | L4 | triggers, audit, package d'inscription groupée, concurrence à 2 sessions |
| `L5_Performance_et_securite/` | L5 | index et vue matérialisée, rôles, VPD, masquage, audit unifié |
| `L6_Distribution/` | L6 | fragmentation par site, panne et reprise, MongoDB shardé, CAP/PACELC |
| `L7_NoSQL/` | L7 | Redis (pic de trafic), Neo4j (recommandation) |
| `L8_ADR/` | L8 | ADR-01 (fragmenter par site), ADR-02 (Redis pour les places) |
| `rapport/rapport.md` | Rapport | tableau C1–C9, un tableau par livrable, ADR, annexes |
| `Journal_de_bord.md`, `Declaration_usage_IA.md` | Obligatoires | journal de bord daté, déclaration d'usage de l'IA |

## Prérequis
Kit du cours (Oracle Free dans Docker, conteneur `oracle-bdd`, service `FREEPDB1`), Git Bash, les 4 CSV du groupe dans `/tmp/csv` du conteneur. L7 : Docker et Python 3.

## Ordre d'exécution

| Étape | Utilisateur | Fichier(s) |
|---|---|---|
| 1 | `system` | `L1_Modèle/sql/00_utilisateur.sql` (crée `banque`), `L2_…/02a_setup_directory_system.sql` |
| 2 | `banque` | `L1_Modèle/sql/01_creation.sql`, puis `L2_…/02_chargement_csv.sql` |
| 3 | `banque` | `L2_…/03_valeurs_controle_C1_C9.sql` (vérifier C1–C9), `04_requetes_metier.sql` |
| 4 | `banque` | L4 : `05`, `06`, `07`, `08`, puis `bash 09c_l4_concurrence_demo.sh` (anomalie à deux sessions, puis correction ; utilise `09a` et `09b`) |
| 5 | `system`, `banque` | L5 : `05a_l5_privileges_system.sql`, `05_l5_performance.sql`, puis `python lancer_securite.py` dans `L5_Performance_et_securite/` (exécute `06_l5_securite.sql` bloc par bloc, avec la connexion de chaque bloc) |
| 6 | shell | L6 : `bash lancer_distribution.sh`, `lancer_panne.sh`, `lancer_mongo.sh` (voir `L6_Distribution/README.md`) |
| 7 | shell | L7 : depuis la racine du projet, avec les 4 CSV dans ce dossier, voir `L7_NoSQL/README.md` |

Chaque script se lance avec `sqlplus utilisateur@localhost/FREEPDB1 < script.sql` dans le conteneur (`docker exec -i oracle-bdd sqlplus …`).
Les scripts d'un livrable supposent les précédents exécutés (schéma `banque` chargé).
