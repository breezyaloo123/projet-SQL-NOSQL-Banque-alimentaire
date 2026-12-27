# L2 · Chargement et requêtes (M1-2) — Banque alimentaire (Groupe 06)

## 1. Chargement des CSV et traitement des défauts

### Ordre d'exécution (sur un kit Oracle 26ai Free neuf)
1. Copier les 4 CSV (`antennes.csv`, `benevoles.csv`, `missions.csv`, `inscriptions.csv`) dans `/tmp/csv` du conteneur `oracle-bdd` :
   ```bash
   docker exec oracle-bdd mkdir -p /tmp/csv
   docker cp antennes.csv     oracle-bdd:/tmp/csv/
   docker cp benevoles.csv    oracle-bdd:/tmp/csv/
   docker cp missions.csv     oracle-bdd:/tmp/csv/
   docker cp inscriptions.csv oracle-bdd:/tmp/csv/
   ```
2. Exécuter [02a_setup_directory_system.sql](./02a_setup_directory_system.sql) en tant que **`SYSTEM`** (`BDD-system` sur `FREEPDB1`) pour déclarer le `DIRECTORY` Oracle `DIR_CSV_G06`.
3. Exécuter [02_chargement_csv.sql](./02_chargement_csv.sql) en tant que **`BANQUE`** (`banque/banque` sur `FREEPDB1`) pour charger les 4 CSV via tables externes UTF-8 (`AL32UTF8`) avec traitement des défauts.

### Volumes chargés et traitement des défauts

| Table cible | Lignes chargées | Traitement appliqué |
| :--- | ---: | :--- |
| `ANTENNE` | **4** | Siège (`id = 1`, `id_siege = NULL`) inséré avant les 3 sites régionaux (`id_siege = 1`). |
| `BENEVOLE` | **21 263** | Déduplication sur `LOWER(REPLACE(TRIM(email), ' ', ''))` ; les 24 lignes sans e-mail sont conservées comme personnes distinctes. |
| `BENEVOLE_DOUBLON` | **70** | Traçabilité des 70 comptes en doublon (`id_benevole_doublon`, `email_source`, `#id_benevole`). |
| `MISSION` | **57 143** | Chargement direct avec validation des contraintes (`categorie`, `duree_minutes > 0`, `capacite > 0`, `prix_unitaire >= 0`). |
| `GROUPE_INSCRIPTION` | **2 360** | En-tête des opérations groupées valides (`id_groupe`, `date_creation`). |
| `INSCRIPTION` | **350 872** | Opérations valides uniquement, avec réattachement des 1 148 opérations issues de comptes doublons. |
| `INSCRIPTION_REJET` | **358** | Rejet tracé des opérations non valides (`motif` : `RESSOURCE_INEXISTANTE`, `DATE_APRES_DEBUT`, `MONTANT_NEGATIF`). |

---

## 2. Valeurs de contrôle C1 à C9

Script exécutable : [03_valeurs_controle_C1_C9.sql](./03_valeurs_controle_C1_C9.sql).

| Code | Mesure | Résultat vérifié sous Oracle |
| :--- | :--- | :--- |
| **C1** | Nombre de personnes distinctes | **21 263** |
| **C2** | Nombre d'opérations non valides et répartition par motif | **358** (`RESSOURCE_INEXISTANTE` : 229 · `DATE_APRES_DEBUT` : 72 · `MONTANT_NEGATIF` : 57) |
| **C3** | Nombre d'opérations valides confirmées | **323 496** |
| **C4** | Jour avec le plus d'opérations valides et leur nombre | **`2026-11-15`** — **7 956** opérations valides |
| **C5** | Chiffre d'affaires par site (valides confirmées) | **Site Marseille** : `2 054 212 €` · **Site Toulon** : `1 436 231 €` · **Site Avignon** : `2 971 332 €` |
| **C6** | Personnes ayant des opérations valides sur ≥ 2 sites | **12 183** |
| **C7** | Ressources (missions) en sur-réservation | **40** |
| **C8** | Opérations groupées (`id_groupe`) engageant ≥ 2 sites | **1 631** |
| **C9** | Places confirmées par catégorie de mission | `distribution` : **81 299** · `transport` : **80 803** · `collecte` : **80 762** · `tri` : **80 632** |

---

## 3. Les 10 requêtes métier (énoncés et résultats)

Script exécutable : [04_requetes_metier.sql](./04_requetes_metier.sql).

### Q1 — Jointure externe (`LEFT JOIN`)
- **Énoncé** : Pour chaque site régional, afficher le nombre total de missions planifiées, le nombre de missions sans aucune inscription confirmée et le taux de remplissage moyen (y compris les missions vides).
- **Résultat** :
  - `Site Avignon` : `26 372` missions · `28` sans inscrit · `55,72 %`
  - `Site Marseille` : `18 226` missions · `23` sans inscrit · `56,35 %`
  - `Site Toulon` : `12 545` missions · `13` sans inscrit · `56,59 %`

### Q2 — Clause `HAVING`
- **Énoncé** : Lister les 10 missions les plus fortement en sur-réservation (`SUM(nb_places) > capacite`), avec site, catégorie, capacité, places confirmées et dépassement.
- **Résultat** : 10 missions en dépassement maximal de **+3 places** (`id_mission` : `1549`, `6114`, `11683`, `30768`, `34526`, `37448`, `37568`, `38609`, `41131`, `45210` — ex. mission `1549` à Marseille, `tri`, `18` places confirmées pour `15` de capacité).

### Q3 — Sous-requête corrélée
- **Énoncé** : Compter, par antenne de rattachement, le nombre de bénévoles dont le total d'inscriptions confirmées est strictement supérieur à la moyenne des bénévoles de leur propre antenne.
- **Résultat** :
  - `Site Avignon` : `4 306` bénévoles (moyenne de ce groupe : `18,69`)
  - `Site Marseille` : `2 990` bénévoles (moyenne : `18,68`)
  - `Site Toulon` : `2 315` bénévoles (moyenne : `18,86`)

### Q4 — Division relationnelle
- **Énoncé** : Trouver le nombre de bénévoles polyvalents ayant au moins une inscription confirmée dans **toutes** les catégories de missions (`collecte`, `tri`, `distribution`, `transport`).
- **Résultat** : **`19 318`** bénévoles.

### Q5 — Fonction de fenêtrage (`DENSE_RANK() OVER PARTITION BY`)
- **Énoncé** : Identifier le Top 3 des bénévoles les plus actifs (inscriptions confirmées) pour chaque antenne de rattachement.
- **Résultat** :
  - `Site Avignon` : 1. `Michel Zoé` (`30`), 2. `Haddad Lucie` (`29`), 3. `Garcia Gabriel` (`29`)
  - `Site Marseille` : 1. `Chen Julia` (`31`), 2. `Bonnet Yanis` (`30`), 3. `Martinez Léo` (`30`)
  - `Site Toulon` : 1. `Bertrand Sarah` (`33`), 2. `Thomas Hugo` (`32`), 3. `Lefebvre Louise` (`31`)

### Q6 — Analyse du pic de trafic (collecte nationale annuelle)
- **Énoncé** : Comparer le volume d'inscriptions valides et le CA du jour de pic (`2026-11-15`) à la moyenne journalière des autres jours.
- **Résultat** :
  - `Pic (2026-11-15)` (1 jour) : **`7 956` ops/jour** · **`146 770 €`**
  - `Autres jours (moyenne)` (788 jours) : **`435,17` ops/jour** · **`8 013,97 €`** *(soit un pic à **18,3×** le trafic normal)*

### Q7 — Taux d'annulation par site et catégorie
- **Énoncé** : Calculer le nombre d'inscriptions confirmées, annulées et le taux d'annulation (%) pour chaque couple `(site, catégorie)`.
- **Résultat** : 12 lignes homogènes entre **`7,57 %`** (`Site Toulon / distribution`) et **`8,01 %`** (`Site Marseille / collecte`).

### Q8 — Mobilité inter-antennes des bénévoles
- **Énoncé** : Mesurer la part des inscriptions confirmées réalisées sur un site différent de l'antenne de rattachement du bénévole.
- **Résultat** :
  - `Site Toulon` : `7 250 / 73 563` (**`9,86 %`**)
  - `Site Marseille` : `6 896 / 103 541` (**`6,66 %`**)
  - `Site Avignon` : `6 390 / 146 392` (**`4,36 %`**)

### Q9 — Répartition des opérations groupées multi-sites
- **Énoncé** : Répartir les opérations groupées valides selon le nombre de sites distincts engagés (`1`, `2` ou `3` sites), avec moyenne de missions et montant confirmé moyen.
- **Résultat** :
  - `1 site` : `729` groupes · `2,95` missions/groupe · `59,64 €`
  - `2 sites` : `555` groupes · `2,00` missions/groupe · `40,15 €`
  - `3 sites` : `1 076` groupes · `3,50` missions/groupe · `70,98 €` *(note : `555 + 1 076 = 1 631`, cohérent avec C8)*

### Q10 — Fonction de fenêtrage (`SUM() OVER`) — CA trimestriel cumulé par site
- **Énoncé** : Afficher le chiffre d'affaires trimestriel confirmé de chaque site et son cumul progressif du `2024-T4` au `2026-T4`.
- **Résultat** : 27 lignes (9 trimestres × 3 sites), aboutissant exactement aux totaux C5 au `2026-T4` :
  - `Site Avignon` : `120 473 €` (`2024-T4`) → **`2 971 332 €`** (`2026-T4`)
  - `Site Marseille` : `85 029 €` (`2024-T4`) → **`2 054 212 €`** (`2026-T4`)
  - `Site Toulon` : `60 360 €` (`2024-T4`) → **`1 436 231 €`** (`2026-T4`)
