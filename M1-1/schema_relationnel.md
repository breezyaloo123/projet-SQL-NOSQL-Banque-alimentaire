# L1 — Schéma relationnel (notation standard) — groupe 06 Banque alimentaire

Notation : <u>clé primaire</u> soulignée, #clé_étrangère. Dérivé du MCD ([schema_entite_association.md](schema_entite_association.md)).

## Schéma relationnel

- ANTENNE (<u>id_antenne</u>, nom, ville, role, #id_siege)
- BENEVOLE (<u>id_benevole</u>, nom, prenom, email, telephone, ville, date_inscription, #id_antenne)
- MISSION (<u>id_mission</u>, libelle, categorie, debut, duree_minutes, capacite, prix_unitaire, #id_antenne)
- INSCRIPTION (<u>id_inscription</u>, date_inscription, nb_places, montant, statut, #id_benevole, #id_mission, #id_groupe)
- GROUPE_INSCRIPTION (<u>id_groupe</u>, date_creation)
- BENEVOLE_DOUBLON (<u>id_benevole_doublon</u>, email_source, #id_benevole)
- INSCRIPTION_REJET (<u>id_inscription</u>, id_benevole, id_mission, date_inscription, nb_places, montant, statut, id_groupe, motif)

## Passage du MCD au relationnel
| Élément du MCD | Traduction |
|---|---|
| Entité ANTENNE, BENEVOLE, MISSION | une table, l'identifiant devient clé primaire |
| DIRIGER (réflexive, ANTENNE (0,1) côté site) | clé étrangère `id_siege` dans ANTENNE, vers ANTENNE |
| RATTACHER (BENEVOLE (1,1)) | clé étrangère `id_antenne` dans BENEVOLE |
| ORGANISER (MISSION (1,1)) | clé étrangère `id_antenne` dans MISSION |
| S'INSCRIRE (porteuse, (0,n) des deux côtés) | une table INSCRIPTION : ses attributs, plus les clés étrangères `id_benevole` et `id_mission` |
| Attribut `id_groupe` + date du groupe (RG-17) | table ajoutée GROUPE_INSCRIPTION, clé étrangère `id_groupe` dans INSCRIPTION |
| Doublons (RG-07), rejets (RG-10, RG-11) | tables techniques BENEVOLE_DOUBLON et INSCRIPTION_REJET |

## Contraintes à nommer dans sql/01_creation.sql

Notation : NN = obligatoire (NOT NULL), UK = unicité. Préfixes de noms : pk_, fk_, uk_, ck_.

**ANTENNE**(**id_antenne**, nom NN, ville NN, role NN, #id_siege)
- ck_antenne_role : role IN ('siège', 'site')
- fk_antenne_siege : id_siege → ANTENNE(id_antenne) (réflexive, NULL pour le siège)
- Trigger : un site a un siège pour parent, le siège n'a pas de parent (RG-01)

**BENEVOLE**(**id_benevole**, nom NN, prenom NN, email, telephone NN, ville NN, #id_antenne NN, date_inscription NN)
- uk_benevole_email : index unique fonctionnel sur LOWER(TRIM(email)), l'e-mail restant stocké tel quel (NULL accepté plusieurs fois) (RG-05, RG-06)
- fk_benevole_antenne : id_antenne → ANTENNE
- Trigger : l'antenne est de role 'site' (RG-02)
- ck_benevole_tel : téléphone = 10 chiffres (RG-08)

**BENEVOLE_DOUBLON**(**id_benevole_doublon**, #id_benevole NN, email_source)
- fk_doublon_benevole : id_benevole → BENEVOLE (fiche de référence) (RG-07)

**MISSION**(**id_mission**, libelle NN, categorie NN, #id_antenne NN, debut NN, duree_minutes NN, capacite NN, prix_unitaire NN)
- ck_mission_categorie : categorie IN ('collecte', 'distribution', 'transport', 'tri') (RG-09)
- ck_mission_duree : duree_minutes > 0
- ck_mission_capacite : capacite > 0
- ck_mission_prix : prix_unitaire >= 0
- fk_mission_antenne : id_antenne → ANTENNE
- Trigger : l'antenne est de role 'site' (RG-03)

**GROUPE_INSCRIPTION**(**id_groupe**, date_creation NN)
- ck_groupe_format : id_groupe de la forme 'G' + 5 chiffres (RG-15)
- date_creation = MIN(date_inscription) de ses lignes (RG-17)

**INSCRIPTION**(**id_inscription**, #id_benevole NN, #id_mission NN, #id_groupe, date_inscription NN, nb_places NN, montant NN, statut NN)
- fk_inscription_benevole : id_benevole → BENEVOLE
- fk_inscription_mission : id_mission → MISSION
- fk_inscription_groupe : id_groupe → GROUPE_INSCRIPTION (NULL si inscription simple) (RG-14)
- ck_inscription_statut : statut IN ('CONFIRMEE', 'ANNULEE') (RG-12)
- ck_inscription_places : nb_places > 0
- ck_inscription_montant : montant >= 0 (RG-10)
- Pas de UNIQUE(id_benevole, id_mission) (RG-19)
- Triggers (L4) : date_inscription <= MISSION.debut (RG-11) ; montant = nb_places × prix_unitaire (RG-10) ; somme des places CONFIRMEE <= capacite (RG-13) ; pas de mission en double dans un groupe (RG-18)

**INSCRIPTION_REJET**(**id_inscription**, id_benevole, id_mission, date_inscription, nb_places, montant, statut, id_groupe, motif NN)
- Aucune clé étrangère : elle garde des lignes à mission inexistante ou montant négatif
- ck_rejet_motif : motif IN ('MISSION_INEXISTANTE', 'MONTANT_NEGATIF', 'DATE_APRES_DEBUT') (RG-10, RG-11)

## Ordre de création (dépendances)
1. ANTENNE  2. BENEVOLE  3. BENEVOLE_DOUBLON  4. MISSION  5. GROUPE_INSCRIPTION  6. INSCRIPTION  7. INSCRIPTION_REJET

## Ordre de chargement des CSV
antennes → benevoles (fiches de référence) → doublons → missions → groupes → inscriptions valides ; les 358 lignes non valides vont dans INSCRIPTION_REJET.
