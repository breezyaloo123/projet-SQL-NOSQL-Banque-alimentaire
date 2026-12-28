# Banque alimentaire — Data Storage Systems (SQL & NoSQL)

**Groupe 06 — sujet 6, banque alimentaire** (Marseille, Toulon, Avignon, siège à Paris) · Yassine Zerkani · Alassane Sall · Alex Junior Nguemnin Boutheu

Répartition : L1 et L8 réalisés ensemble ; L2 et L7 par Alassane ; L3 et L6 par Yassine ; L4 et L5 par Alex. Dépôt Git, journal de bord et déclaration d'usage de l'IA : voir section 11.

Plateforme : Oracle (schéma `banque`, 7 tables) pour le cœur transactionnel, MongoDB (inscriptions shardées), Redis (réservation les jours de pic), Neo4j (recommandation). Volumes après nettoyage : 4 antennes, 21 263 bénévoles, 57 143 missions, 350 872 inscriptions valides, 2 360 groupes. Les quatre CSV contiennent des défauts, traités un par un en L1 et L2 (section 3).

## 1. Valeurs de contrôle C1 à C9

| # | Ce qui est mesuré | Valeur | Requête et capture |
|---|---|---|---|
| C1 | Personnes distinctes (e-mail en minuscules, sans espaces ; une ligne sans e-mail = une personne) | 21 263 | `03_valeurs_controle_C1_C9.sql`, annexe A |
| C2 | Opérations non valides par motif | 358 : 229 mission inexistante, 57 montant négatif, 72 date après le début | idem |
| C3 | Opérations valides confirmées | 323 496 | idem |
| C4 | Jour de pic et nombre d'opérations valides | 2026-11-15 : 7 956 | idem |
| C5 | Chiffre d'affaires par site (valides, confirmées) | Avignon 2 971 332 · Marseille 2 054 212 · Toulon 1 436 231 | idem |
| C6 | Personnes avec des opérations valides sur au moins deux sites | 12 183 | idem |
| C7 | Missions en sur-réservation | 40 | idem |
| C8 | Groupes dont les opérations valides touchent au moins deux sites | 1 631 | idem |
| C9 | Places confirmées par catégorie | collecte 80 762 · distribution 81 299 · transport 80 803 · tri 80 632 | idem |

Définitions appliquées : une opération est valide si sa mission existe, si son montant est positif ou nul et si sa date est antérieure ou égale au début de la mission ; le site d'une opération est celui de sa mission.

## 2. Vue d'ensemble : exigences du sujet et réponse

| Livrable | Exigence du sujet | Réponse | Section |
|---|---|---|---|
| L1 | 12 règles de gestion au moins ; schéma E-A avec association porteuse ou ternaire, et réflexive ou héritage ; schéma relationnel ; script avec contraintes nommées | 20 règles ; porteuse `S'INSCRIRE`, réflexive `DIRIGER` ; script de 7 tables, toutes contraintes nommées | 3 |
| L2 | chargement des CSV avec traitement des défauts ; C1 à C9 ; 10 requêtes avec énoncé et résultat (jointure externe, HAVING, corrélée, division, fenêtrage) | tables externes, 358 rejets tracés, 70 doublons regroupés ; C1 à C9 exacts ; Q1 à Q10 | 4 |
| L3 | fichier à plat, dépendances fonctionnelles, 3NF ou BCNF, dénormalisation justifiée | table plate de 28 colonnes, décomposition en 5 tables en BCNF, `montant` conservé | 5 |
| L4 | 2 triggers dont un audit ; package de l'opération groupée tout ou rien refusant la sur-réservation ; anomalie de concurrence à deux sessions puis corrigée | 6 triggers dont l'audit ; `PKG_INSCRIPTION` ; anomalie reproduite (2 places pour 1) puis corrigée | 6 |
| L5 | 3 requêtes lentes avant/après avec blocs lus ; vue matérialisée ou partitionnement ; rôle et vue de restriction ; sécurité par ligne, masquage ou audit, avec preuve par compte | 3 requêtes (2 455 → 36, 2 208 → 38, 2 208 → 4) ; vue matérialisée et partitionnement ; 4 rôles ; VPD, masquage et audit | 7 |
| L6 | fragmentation par site (schémas, liens, vues globales) ; panne et reprise ; collection MongoDB shardée avec clé justifiée par la répartition ; classement CAP/PACELC | 3 schémas de site, liens, vues ; panne de Toulon ; clé `id_mission` hachée ; PC/EC | 8 |
| L7 | au moins deux moteurs NoSQL pour des besoins réels | Redis (pic) et Neo4j (recommandation) | 9 |
| L8 | deux ADR (contexte et contrainte, options, critères, mesures, décision, conséquences, RGPD) | ADR-01 fragmentation, ADR-02 Redis | 10 |

## 3. L1 — Modèle

| Exigence | Réponse | Où |
|---|---|---|
| Au moins 12 règles de gestion | 20 règles (RG-01 à RG-20), chacune avec sa source dans le sujet ou les données | `L1_Modèle/regles_de_gestion.md` |
| Schéma entité-association | 3 entités (antenne, bénévole, mission) et 4 associations : porteuse `S'INSCRIRE` (date, places, montant, statut, groupe) et réflexive `DIRIGER` (antenne–siège), plus `RATTACHER` et `ORGANISER` | `schema_entite_association.md`, `mcd.png` |
| Schéma relationnel | 7 tables : `antenne`, `benevole`, `benevole_doublon`, `mission`, `groupe_inscription`, `inscription`, `inscription_rejet` | `schema_relationnel.md` |
| Script de création, contraintes nommées | clés primaires, étrangères, `CHECK` et `NOT NULL` tous nommés (`pk_`, `fk_`, `ck_`, `nn_`) | `sql/01_creation.sql` |

| Défaut des données | Traitement | Justification |
|---|---|---|
| 70 bénévoles en double (même e-mail normalisé, ids 21264 à 21333) | fiche de plus petit id conservée ; inscriptions reportées ; correspondance dans `BENEVOLE_DOUBLON` | C1 compte les personnes sans perdre d'information (RG-05 à RG-07) |
| 24 bénévoles sans e-mail | chacun compte pour une personne ; l'index unique accepte plusieurs `NULL` | définition du sujet |
| 229 inscriptions vers une mission inexistante | rejet tracé, motif `MISSION_INEXISTANTE` | pas de clé étrangère possible sur la table de rejet |
| 57 montants négatifs | rejet tracé, motif `MONTANT_NEGATIF` ; `CHECK montant >= 0` | RG-10 |
| 72 inscriptions postérieures au début de la mission | rejet tracé, motif `DATE_APRES_DEBUT` | RG-11 |
| 40 missions déjà sur-réservées | conservées, car C7 les compte ; nouvelles écritures bloquées en L4 | RG-13 |
| 146 paires bénévole–mission répétées | acceptées, pas de contrainte d'unicité | les rejeter changerait C3 (RG-19) |

Les règles qu'un `CHECK` ne peut pas exprimer (RG-02, RG-03, RG-10, RG-11, RG-13) sont confiées à des triggers (section 6).

## 4. L2 — Chargement et requêtes

| Exigence | Réponse | Où |
|---|---|---|
| Chargement des CSV avec traitement des défauts | tables externes (`AL32UTF8`), dédoublonnage par e-mail normalisé, rejets tracés, groupes reconstitués avec la date minimale (RG-17), dates converties avec un format explicite | `02_chargement_csv.sql` |
| Valeurs de contrôle C1 à C9 | section 1 | `03_valeurs_controle_C1_C9.sql` |
| 10 requêtes avec énoncé et résultat | tableau ci-dessous | `04_requetes_metier.sql`, annexe B |

Lignes chargées : 4 antennes, 21 263 bénévoles, 70 doublons, 57 143 missions, 2 360 groupes, 350 872 inscriptions, 358 rejets.

| # | Technique exigée | Énoncé | Résultat |
|---|---|---|---|
| Q1 | jointure externe | missions par site, missions sans inscription confirmée, taux de remplissage | Avignon 26 372 / 28 sans inscrit / 55,72 % ; Marseille 18 226 / 23 / 56,35 % ; Toulon 12 545 / 13 / 56,59 % |
| Q2 | `HAVING` | les 10 missions les plus sur-réservées | dépassement maximal de 3 places (mission 1549 : 18 places pour 15) |
| Q3 | sous-requête corrélée | bénévoles au-dessus de la moyenne de leur antenne | Avignon 4 306 · Marseille 2 990 · Toulon 2 315 |
| Q4 | division | bénévoles inscrits dans les 4 catégories | 19 318 |
| Q5 | fenêtrage (`DENSE_RANK`) | top 3 des bénévoles les plus actifs par antenne | Avignon Michel Zoé (30), Marseille Chen Julia (31), Toulon Bertrand Sarah (33) en tête |
| Q6 | agrégation | jour de pic contre moyenne des autres jours | 7 956 opérations et 146 770 € contre 435,17 et 8 013,97 € : 18,3 fois le trafic normal |
| Q7 | agrégation | taux d'annulation par site et catégorie | de 7,57 % à 8,01 % |
| Q8 | agrégation | part des inscriptions hors du site du bénévole | Toulon 9,86 % · Marseille 6,66 % · Avignon 4,36 % |
| Q9 | agrégation | groupes selon le nombre de sites | 1 site : 729 ; 2 sites : 555 ; 3 sites : 1 076 (555 + 1 076 = C8) |
| Q10 | fenêtrage (`SUM OVER`) | CA trimestriel cumulé par site | le cumul au 2026-T4 retrouve C5 |

## 5. L3 — Normalisation

| Exigence | Réponse |
|---|---|
| Fichier des opérations à plat, avec usager et ressource | `INSCRIPTION_PLATE` : 28 colonnes (inscription, bénévole, antenne du bénévole, mission, antenne de la mission, groupe) |
| Dépendances fonctionnelles | `id_inscription` → date, places, montant, statut, groupe, bénévole, mission ; `id_benevole` → nom, prénom, e-mail, téléphone, ville, date, antenne ; `id_mission` → libellé, catégorie, début, durée, capacité, prix, antenne ; `id_antenne` → nom, ville, rôle, siège ; `id_groupe` → date de création |
| Décomposition en 3NF ou BCNF | 2FN : séparation du bénévole et de la mission ; 3FN : séparation de l'antenne ; le groupe devient une table. Cinq tables, toutes en BCNF (chaque déterminant est une clé) |
| Dénormalisation assumée et justifiée | `INSCRIPTION.montant` (= places × prix) conservé |

La table plate recopie les données d'un bénévole à chaque inscription (environ 16 copies par bénévole) : changer un téléphone oblige à modifier toutes les lignes, une mission sans inscription ne peut pas être enregistrée, et supprimer sa dernière inscription la ferait disparaître. **Justification de `montant`** : c'est un prix historique, un changement de tarif ne doit pas réécrire les montants déjà facturés ; les requêtes de chiffre d'affaires évitent ainsi une jointure sur 57 143 missions. Le risque d'incohérence est limité par `ck_insc_montant` et par le trigger RG-10. **Dénormalisation refusée** : une colonne « site » dans `INSCRIPTION`, remplacée par la vue matérialisée de L5.

## 6. L4 — Fiabilité

| Exigence | Réponse | Où |
|---|---|---|
| Au moins deux triggers, dont un journal d'audit | 6 triggers : rattachement à un site (RG-02, RG-03), contrôles d'inscription (montant RG-10, date RG-11, capacité RG-13), plafond de capacité d'une mission, audit des inscriptions et des missions dans `JOURNAL_AUDIT` | `05` et `06` |
| Package de l'opération groupée multi-sites, tout ou rien, refusant la sur-réservation | `PKG_INSCRIPTION.inscrire_groupe` : 2 à 4 missions distinctes sur un ou plusieurs sites, un seul groupe créé ou rien ; verrouillage des missions dans l'ordre croissant ; `annuler_groupe` | `07` |
| Anomalie de concurrence à deux sessions, puis corrigée | mission 990010 à une place, deux sessions simultanées ; contrôle désactivé : 2 places prises ; contrôle actif : la seconde session attend puis est refusée | `09a`, `09c`, annexe C |

| Test (`08_l4_tests_validation.sql`) | Résultat |
|---|---|
| Bénévole ou mission rattaché au siège (T1, T2) | refusé, RG-02 et RG-03 |
| Montant différent de places × prix (T3) ; date après le début (T4) | refusé, `ORA-20003` et `ORA-20004` |
| Ajout sur la mission 1549, déjà à 18 places pour 15 (T5) | refusé, `ORA-20005` ; annulation autorisée (T6) |
| Baisse de la capacité sous les places prises (T7) | refusé, `ORA-20006` |
| Groupe valide sur 3 sites (T8) | créé, 60 € |
| Groupe dont une mission est pleine (T9) | refusé en entier : aucune ligne, aucune trace d'audit |
| Même mission deux fois dans un groupe (T10) ; fiche doublon (T11) | refusé, RG-18 et RG-07 |
| Réinscription à une mission déjà prise (T12) ; annulation de groupe (T13) | acceptée (RG-19) ; 3 lignes annulées, montant historique conservé |

13 tests sur 13 réussis.

**Justification.** Le contrôle de capacité est fait après le verrouillage de la mission (`SELECT … FOR UPDATE`) : une seconde session qui arrive en même temps attend la fin de la première, puis relit le total confirmé, ce qui supprime l'anomalie sans sérialiser les missions différentes. Le verrouillage dans l'ordre croissant des missions évite l'interblocage entre deux groupes qui se croisent. Le tout-ou-rien repose sur une seule transaction : l'appelant valide ou annule.

## 7. L5 — Performance et sécurité

| Requête lente (volume complet) | Blocs lus avant | Blocs lus après | Correction |
|---|---|---|---|
| R1 : recherche de bénévoles par nom | 2 455 | 36 | index sur nom et prénom, clé étrangère `id_benevole` indexée |
| R2 : inscriptions par statut et date | 2 208 | 38 | index sur la date, écriture sans `TRUNC` |
| R3 : inscriptions d'une mission | 2 208 | 4 | index sur la clé étrangère `id_mission` |
| Chiffre d'affaires par site, catégorie et mois (C5) | 2 713 | 4 | vue matérialisée avec réécriture automatique |

Les plans réels (`DBMS_XPLAN.DISPLAY_CURSOR`) sont dans `05_l5_performance.sql` ; un partitionnement trimestriel par intervalle de `INSCRIPTION` est aussi démontré.

| Compte | Mécanisme | Ce qu'il voit | Ce qu'il ne voit pas |
|---|---|---|---|
| `consult_antenne` | rôle et vue sans coordonnées | 21 263 bénévoles (id, nom, prénom, ville, antenne) | e-mail, téléphone ; la table de base et les inscriptions sont refusées |
| `comptable` | vue d'agrégats | statuts et montants : 323 496 confirmées pour 6 461 775 €, CA par site égal à C5 | aucun identifiant de bénévole |
| `coord_marseille` (idem Toulon, Avignon) | sécurité par ligne (VPD) et masquage | 6 863 bénévoles, 18 226 missions, 112 091 inscriptions de son site ; e-mail `l***@example.org`, téléphone `0678******` | les bénévoles et missions des autres sites ; e-mail et téléphone en clair |
| `dpo` | rôle de lecture et audit | vision globale non masquée, lecture de l'audit unifié | aucune écriture |

**Justification.** Les index suivent les clés de jointure et de filtre mesurées ; la vue matérialisée est préférée à une colonne de site dénormalisée (section 5). Le rôle de consultation ne reçoit qu'une vue, pour appliquer la minimisation des données personnelles : seule la fonction qui en a besoin voit les coordonnées. Le VPD filtre côté base, un contournement par le client est donc impossible ; le masquage protège les coordonnées même pour un coordinateur qui lit son propre site ; l'audit unifié enregistre les lectures et écritures de `BENEVOLE`.

## 8. L6 — Distribution

| Exigence | Réponse | Où |
|---|---|---|
| Fragmentation par site, plusieurs schémas, liens, vues globales | missions et inscriptions fragmentées par site de la mission en 3 schémas (`site_marseille`, `site_toulon`, `site_avignon`) ; bénévoles et groupes au siège ; liens de base de données et vues globales | `10` à `12`, `lancer_distribution.sh` |
| Panne de site et reprise | compte du site de Toulon verrouillé, puis rouvert | `13_*`, `lancer_panne.sh`, annexe C |
| Collection MongoDB shardée, clé justifiée par la répartition mesurée | `inscription` (350 872 documents) shardée sur `{ id_mission: "hashed" }` | `14`, `15`, `15b`, `lancer_mongo.sh` |
| Classement CAP / PACELC | Oracle fragmenté et MongoDB : PC/EC | ci-dessous |

| Mesure | Résultat |
|---|---|
| Fragments (missions / inscriptions) | Marseille 18 226 / 112 091 · Toulon 12 545 / 77 574 · Avignon 26 372 / 161 207 |
| Vues globales | 57 143 missions, 350 872 inscriptions, CA identique à C5 |
| CA central contre fragments | 0,06 s contre 0,18 s (5,23 s à la première exécution) |
| Inscriptions hors du site d'origine | 6,23 % ; 1 631 groupes sur 2 360 (69 %) touchent plusieurs sites |
| Panne de Toulon | vue globale en `ORA-28000` ; réponse partielle 5 025 544 sur 6 461 775 ; inscription locale à Marseille réussie ; écriture groupée Marseille + Toulon refusée en entier |
| Reprise | total complet de 6 461 775 retrouvé, sans resynchronisation |
| MongoDB, répartition par shard | 33,2 % · 32,9 % · 33,9 % |
| Requête sur la clé / hors clé | 1 shard, 12 documents, 1 ms / tous les shards, 350 872 documents, 69 ms |

**Justification de la clé.** Une clé « site » n'aurait que trois valeurs, très inégales (Avignon 45,9 %, Marseille 31,9 %, Toulon 22,1 %) : un shard porterait presque la moitié des écritures et la clé ne se diviserait plus. `id_mission` compte 57 143 valeurs ; en hachage la répartition mesurée est de 33,2 / 32,9 / 33,9 %, et les lectures par mission, les plus fréquentes, sont servies par un seul shard. La requête hors clé est diffusée à tous les shards : coût accepté. **CAP / PACELC.** Oracle fragmenté est PC/EC : en cas de partition, la vue globale échoue et l'écriture groupée est refusée plutôt que de risquer l'incohérence ; sans partition, il garde la cohérence au prix d'une latence plus élevée (0,18 s). MongoDB est PC/EC : écriture sur le primaire de chaque shard, lecture sur secondaire possible au prix d'un léger retard.

## 9. L7 — NoSQL

| Exigence | Moteur | Besoin réel de la plateforme | Résultat |
|---|---|---|---|
| Deux moteurs au moins | Redis | ne pas dépasser la capacité les jours de pic : 18,3 fois le trafic normal le 15 novembre | version à deux commandes : 100 réservations acceptées pour 5 places (−95) ; script atomique : 5 acceptées, 0 de trop ; 82 919 réservations par seconde |
| | Neo4j | recommander des missions aux bénévoles à partir de ce que font les autres | graphe de 500 bénévoles les plus actifs, 11 315 missions, 12 723 relations ; recommandation par parcours dans le graphe |
| | MongoDB (L6) | répartir les inscriptions entre shards | section 8 |

**Justification.** Redis garde un compteur par mission (aucune donnée personnelle) ; Oracle reste la source de vérité et n'enregistre que les inscriptions acceptées. Neo4j répond naturellement à « les bénévoles qui ont fait cette mission ont aussi fait… », sans jointures multiples.

## 10. L8 — Décisions d'architecture (ADR)

| | ADR-01 : où stocker les inscriptions | ADR-02 : comment réserver une place les jours de pic |
|---|---|---|
| Contrainte imposée | un site reste exploitable quand les autres sont hors service | aucune sur-réservation sur les nouvelles inscriptions (RG-13) |
| Options (4) | base centrale ; fragmentation par site ; fragmentation avec copie ; MongoDB shardé | verrou Oracle ; Redis atomique devant Oracle ; MongoDB ; Cassandra |
| Critères | cohérence, disponibilité, latence, volumétrie, coût, sécurité | idem |
| Mesures du projet | 0,06 s centrale contre 0,18 s fragmentée ; panne de Toulon sans arrêt des deux autres sites ; 6,23 % d'inscriptions hors site | 111 réservations/s côté Oracle (avec les triggers) contre 82 919/s côté Redis ; lecture 83 333/s contre 109 051/s |
| Décision | fragmentation par site ; coordonnées des bénévoles au siège | Redis pour les réservations seulement ; Oracle pour tout le reste |
| Conséquences et risques | requêtes globales plus lentes ; validation en deux phases à surveiller ; seuil de révision 1 s à chaud ou 20 % hors site | deux systèmes à accorder ; compteur régénéré depuis Oracle ; seuil de révision 50 réservations/s |
| RGPD | coordonnées au siège seul, vue masquée pour les sites ; conservation proposée de 3 ans ; effacement au siège puis dans les trois fragments et les copies dérivées ; serveurs dans l'Union européenne | aucune donnée personnelle dans Redis ; effacement sans action dans Redis ; serveur dans l'Union européenne |

Les deux ADR complets (une page chacun, modèle Nygard) sont dans `L8_ADR/`. Les mesures de l'ADR-02 sont dans `L8_ADR/mesures/`.

## 11. Éléments obligatoires

| Élément | Où |
|---|---|
| Dépôt Git partagé, alimenté par chaque membre | historique du dépôt : commits de Yassine, Alassane et Alex |
| Scripts exécutables dans l'ordre, sans erreur, sur un kit neuf, avec les CSV | ordre d'exécution dans `README.md` ; chaîne L1 → L5 vérifiée sur un schéma neuf ; scripts L6 relancés |
| Journal de bord daté (décisions, erreurs au message exact, résolutions) | `Journal_de_bord.md`, annexe D |
| Déclaration d'usage de l'IA | `Declaration_usage_IA.md`, annexe D |

<<<SAUT>>>

## Annexe A — Valeurs de contrôle C1 à C9 (requête et résultat)

![C1 — connexion banque, requête et résultat](../L2_Chargement_et_requetes/captures_C1_C9/C1.png)
![C2 — connexion banque, requête et résultat](../L2_Chargement_et_requetes/captures_C1_C9/C2.png)
![C3 — connexion banque, requête et résultat](../L2_Chargement_et_requetes/captures_C1_C9/C3.png)
![C4 — connexion banque, requête et résultat](../L2_Chargement_et_requetes/captures_C1_C9/C4.png)
![C5 — connexion banque, requête et résultat](../L2_Chargement_et_requetes/captures_C1_C9/C5.png)
![C6 — connexion banque, requête et résultat](../L2_Chargement_et_requetes/captures_C1_C9/C6.png)
![C7 — connexion banque, requête et résultat](../L2_Chargement_et_requetes/captures_C1_C9/C7.png)
![C8 — connexion banque, requête et résultat](../L2_Chargement_et_requetes/captures_C1_C9/C8.png)
![C9 — connexion banque, requête et résultat](../L2_Chargement_et_requetes/captures_C1_C9/C9.png)
<<<SAUT>>>

## Annexe B — Les 10 requêtes métier (requête et résultat)

![Q1](../L2_Chargement_et_requetes/10_requetes_SQL/R1.png)
![Q2](../L2_Chargement_et_requetes/10_requetes_SQL/R2.png)
![Q3](../L2_Chargement_et_requetes/10_requetes_SQL/R3.png)
![Q4](../L2_Chargement_et_requetes/10_requetes_SQL/R4.png)
![Q5](../L2_Chargement_et_requetes/10_requetes_SQL/R5.png)
![Q6](../L2_Chargement_et_requetes/10_requetes_SQL/R6.png)
![Q7](../L2_Chargement_et_requetes/10_requetes_SQL/R7.png)
![Q8](../L2_Chargement_et_requetes/10_requetes_SQL/R8.png)
![Q9](../L2_Chargement_et_requetes/10_requetes_SQL/R9.png)
![Q10](../L2_Chargement_et_requetes/10_requetes_SQL/R10.png)
<<<SAUT>>>

## Annexe C — Sorties des livrables L4, L5, L6

**L4 — tests de validation (`08_l4_tests_validation.sql`)**

```
[OK - REJET ATTENDU] T1 RG-02 (benevole sur siege) -> ORA-20001: RG-02 violee :
[OK - REJET ATTENDU] T2 RG-03 (mission sur siege) -> ORA-20002: RG-03 violee :
[OK - REJET ATTENDU] T3 RG-10 (montant 99 vs 20) -> ORA-20003: RG-10 violee :
[OK - REJET ATTENDU] T4 RG-11 (date > debut) -> ORA-20004: RG-11 violee :
[OK - REJET ATTENDU] T5 RG-13 (ajout sur 1549 deja 18/15) -> ORA-20005: RG-13
[OK] T6 annulation autorisee sur 1549 -> places_restantes = -2
[OK - REJET ATTENDU] T7 RG-13 (baisse capacite 1549 a 14) -> ORA-20006: RG-13
[OK] T8 groupe valide cree : G02361 | nb_sites = 3 | montant_total = 60 EUR |
[OK - REJET ATTENDU] T9 tout ou rien (990003 pleine) -> ORA-20005: RG-13 violee
[OK] T9 verification rollback : lignes 990001 = 1 (attendu 1) | entrees audit
[OK - REJET ATTENDU] T10 RG-18 (doublon mission) -> ORA-20012: RG-18 violee : la
[OK - REJET ATTENDU] T11 RG-07 (id doublon 21264) -> ORA-20011: Benevole 21264
[OK] T12 RG-19 reinscription autorisee dans nouveau groupe : G02362
[OK] T13 annuler_groupe(G02361) : 3 lignes annulees | montant historique 990001
```

**L4 — anomalie de concurrence à deux sessions, puis correction (`09c_l4_concurrence_demo.sh`)**

```
=== Preparation : mission 990010 (capacite 1)
Missions de test 990010..990012 pretes.
=== 1. ANOMALIE : sans controle (trigger desactive), les deux sessions reussissent
Trigger altered.
session benevole 2 : insertion acceptee
session benevole 2 : COMMIT
session benevole 1 : insertion acceptee
session benevole 1 : COMMIT
places confirmees sur la mission 990010 : 2 pour une capacite de 1
=== 2. CORRECTION : trigger actif (verrou sur la mission, controle apres verrouillage)
Trigger altered.
2 rows deleted.
Commit complete.
session benevole 1 : insertion acceptee
session benevole 1 : COMMIT
session benevole 2 : refusee -> ORA-20005: RG-13 violee : sur-reservation
refusee sur la mission 990010 (2 places confirmees pour une capacite
places confirmees sur la mission 990010 : 1 pour une capacite de 1
=== Nettoyage
```

**L5 — blocs lus avant et après optimisation (`05_l5_performance.sql`)**

```
R1_AVANT        lignes rendues 15   blocs lus 2455
R1_APRES        lignes rendues 15   blocs lus 36
R2_AVANT        lignes rendues 2    blocs lus 2208
R2_APRES        lignes rendues 2    blocs lus 38
R3_AVANT        lignes rendues 10   blocs lus 2208
R3_APRES        lignes rendues 10   blocs lus 4
MV_AVANT        lignes rendues 312  blocs lus 2713
MV_REWRITE_C5   lignes rendues 3    blocs lus 4
```

**L5 — preuve du compte comptable puis du coordinateur de Marseille (`06_l5_securite.sql`)**

```
STATUT	      NB_INSC	  PLACES  TOTAL_EUR
ANNULEE 	27376	   27376     545083
CONFIRMEE      323496	  323496    6461775
Site Avignon					      2971332
Site Marseille					      2054212
Site Toulon					      1436231

ROLE_COORD_SITE
BENEVOLES_VUS MISSIONS_VUES  INSC_VUES
	 6863	      18226	112091
INSC_VISIBLES INSC_AVEC_ID_BENEVOLE BENEVOLES_VISIBLES_MEME_SITE BENEVOLES_AUTRES_SITES_MASQUES_VPD
       112091		     112091			  104985			       7106
```

**L6 — panne et reprise du site de Toulon (`lancer_panne.sh`)**

```
##### 0. Création de la procédure résiliente
Procedure created.
No errors.
##### 1. Fonctionnement normal
marseille  : 2054212
toulon	   : 1436231
avignon    : 2971332
TOTAL (complet) : 6461775
##### 2. PANNE du site de Toulon (compte verrouillé)
Session altered.
User altered.
--- La vue globale échoue tant qu'un site est en panne
SELECT COUNT(*) FROM v_inscription_globale
                     *
ERROR at line 1:
ORA-28000: The account is locked; login denied.
ORA-02063: preceding line from LIEN_TOULON
--- La procédure résiliente répond avec les sites disponibles
marseille  : 2054212
toulon	   : INDISPONIBLE (ORA-28000: The account is locked; login denied.)
avignon    : 2971332
TOTAL PARTIEL, sites absents : toulon : 5025544
--- Pendant la panne, une inscription locale à Marseille continue de fonctionner
1 row created.
Commit complete.
INSCRIPTION_MARSEILLE_PENDANT_PANNE
-----------------------------------
				  1
--- Opération groupée Marseille + Toulon pendant la panne : refusée en entier
1 row created.
  FROM mission@lien_toulon WHERE id_mission = (SELECT MIN(id_mission) FROM mission@lien_toulon)
               *
ERROR at line 3:
ORA-28000: The account is locked; login denied.
ORA-02063: preceding line from LIEN_TOULON
Rollback complete.
LIGNE_GROUPE_MARSEILLE_RESTANTE
-------------------------------
			      0
##### 3. REPRISE du site de Toulon
Session altered.
User altered.
--- Après la reprise : les 3 sites répondent
marseille  : 2054224
toulon	   : 1436231
avignon    : 2971332
TOTAL (complet) : 6461787
INSCRIPTIONS_GLOBALES
---------------------
	       350873
--- L'inscription faite à Marseille pendant la panne est bien là
INSCRIPTION_9000001
-------------------
		  1
--- Opération groupée Marseille + Toulon (validation en deux phases) : acceptée quand tout répond
1 row created.
1 row created.
Commit complete.
SITE		  NB
--------- ----------
Marseille	   2
Toulon		   1
--- Nettoyage des lignes de test
2 rows deleted.
1 row deleted.
Commit complete.
INSCRIPTIONS_GLOBALES
---------------------
	       350872
```

<<<SAUT>>>

## Annexe D — Journal de bord et déclaration d'usage de l'IA

Le journal de bord (`Journal_de_bord.md`) et la déclaration d'usage de l'IA (`Declaration_usage_IA.md`) sont joints au dépôt.
