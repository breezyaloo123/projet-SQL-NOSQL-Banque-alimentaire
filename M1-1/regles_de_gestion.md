# L1 — Règles de gestion (groupe 06 — Banque alimentaire)

Ce document recense 20 règles de gestion. Les chiffres cités sont tirés des fichiers CSV du groupe 06.

Ces règles ont été établies collectivement par les trois membres du groupe 06.

Deux sortes de preuves :
- **Données** : constaté dans les fichiers CSV.
- **Sujet** : imposé par le texte du projet ou par le fichier LISEZMOI.txt.

Les règles distinguent l'application déclarative (contraintes SQL), le chargement des données historiques (pour préserver C1 à C9) et les contrôles actifs en production (triggers et package PL/SQL en L4).

## Structure des antennes et rattachements
| N° | Règle | Ce qui permet de l'affirmer |
|---|---|---|
| RG-01 | Hiérarchie des antennes : un siège (id 1, role « siège », Paris, sans parent) et des sites (role « site » : Marseille 2, Toulon 3, Avignon 4) rattachés au siège par une clé étrangère réflexive `id_siege`. | **Données** : antennes.csv a 4 lignes. **Sujet** : « un siège et trois sites ». Le rattachement par `id_siege` relève d'un choix de modélisation (association réflexive exigée). |
| RG-02 | Rattachement d'un bénévole : chaque bénévole est rattaché à une seule antenne de type site (`id_antenne` obligatoire). La restriction « site » est vérifiée par trigger, car un CHECK ne peut pas interroger une autre table. | **Données** : jamais le siège (1) dans les 21 333 lignes de benevoles.csv ; antennes 2, 3, 4 seulement. |
| RG-03 | Rattachement d'une mission : chaque mission est localisée sur une seule antenne de type site. Le site d'une inscription est celui de sa mission, jamais celui du bénévole. | **Données** : aucune des 57 143 missions n'est sur le siège. **Sujet** et **LISEZMOI** : « le site d'une opération est celui de sa ressource ». |
| RG-04 | Inscriptions inter-sites : un bénévole d'un site peut s'inscrire à une mission d'un autre site. Le schéma n'impose pas l'égalité entre `benevole.id_antenne` et `mission.id_antenne`. | **Données** : 21 860 inscriptions valides sur 350 872 (6,23 %). Exemple : la bénévole 1 (Marseille) a une inscription à Avignon. |

## Identité des bénévoles et doublons d'e-mail
| N° | Règle | Ce qui permet de l'affirmer |
|---|---|---|
| RG-05 | Unicité d'une personne : deux fiches désignent la même personne si leurs e-mails sont identiques après suppression des espaces et mise en minuscules. Toute adresse non nulle est stockée normalisée (`LOWER(TRIM(email))`) avec un index unique fonctionnel. | **Sujet** : définition de la même personne, avant la liste C1 à C9. Le stockage normalisé est un choix de modélisation. |
| RG-06 | Plusieurs fiches pour une personne : une personne peut avoir plusieurs fiches bénévole (doublons de saisie) ; une fiche appartient à une seule personne. Une fiche sans e-mail compte pour une personne distincte (l'index unique Oracle accepte plusieurs NULL). | **Données** : 70 paires partagent le même e-mail normalisé (IDs 21264 à 21333, même antenne, mêmes nom et prénom, toutes porteuses d'inscriptions). 24 fiches n'ont pas d'e-mail. Exemple : fiches 548 et 21310. **Sujet** : « une ligne sans adresse compte pour une personne ». |
| RG-07 | Traitement des doublons au chargement : la fiche de plus petit `id_benevole` est conservée comme référence, les inscriptions des doublons sont réaffectées vers elle, et la correspondance est archivée dans `benevole_doublon`. | **Choix de traitement**, sans perte d'information. Il fait compter 21 263 personnes pour C1. |
| RG-08 | Format du téléphone : stocké en chaîne (`VARCHAR2(10 CHAR)`) pour préserver le zéro initial. | **Données** : les 21 333 numéros font 10 chiffres et commencent par 06. |

## Missions et tarification
| N° | Règle | Ce qui permet de l'affirmer |
|---|---|---|
| RG-09 | Catégorie et paramètres d'une mission : une des quatre catégories (collecte, distribution, transport, tri), avec `duree_minutes` > 0, `capacite` > 0 et `prix_unitaire` >= 0. | **Données** : 4 catégories exactement ; durées 45, 60, 90 ou 120 ; capacité de 5 à 15 ; prix de 0 à 40, dont 749 missions gratuites. Aucune valeur hors règle. |

## Inscriptions, montants, validité et statuts
| N° | Règle | Ce qui permet de l'affirmer |
|---|---|---|
| RG-10 | Cohérence du montant : toute inscription valide vérifie `montant = nb_places × prix_unitaire`, avec montant >= 0 et nb_places > 0. Les montants négatifs sont rejetés en quarantaine (`inscription_rejet`, motif MONTANT_NEGATIF). Le contrôle exact est assuré par trigger en L4. | **Données** : 57 lignes ont un montant négatif, et ce sont exactement les 57 écarts avec `nb_places × prix_unitaire`. 4 633 inscriptions valides à 0 € sont acceptées (mission gratuite). `nb_places` vaut 1 sur les 351 230 lignes. |
| RG-11 | Antériorité par rapport au début de mission : une inscription est valide seulement si sa mission existe et si `date_inscription` <= `mission.debut`. Sinon elle va dans `inscription_rejet` (MISSION_INEXISTANTE ou DATE_APRES_DEBUT). | **Sujet** : définition d'une opération valide. **Données** : 229 missions inexistantes + 57 montants négatifs + 72 dates postérieures = 358 rejets, sans chevauchement. |
| RG-12 | Statut d'une inscription : CONFIRMEE ou ANNULEE. Une inscription annulée est conservée pour l'historique mais ne compte ni dans le chiffre d'affaires ni dans les places occupées. | **Données** : 323 835 CONFIRMEE et 27 395 ANNULEE. **Sujet** : C3, C5, C7 et C9 ne comptent que les opérations valides confirmées. |
| RG-13 | Sur-réservation : pour une mission, la somme des `nb_places` CONFIRMEE ne dépasse pas `capacite`. Exception au chargement initial : les 40 missions déjà sur-réservées sont conservées. Pour toute nouvelle écriture, le blocage est assuré par trigger et procédure PL/SQL (L4). | **Sujet** : la procédure de L4 « refuse la sur-réservation » ; C7 compte les ressources en sur-réservation. **Données** : 40 missions dépassent leur capacité (surplus maximal de 3 places, total 77) ; elles sont conservées pour reproduire C7 = 40. |

## Inscriptions simples et groupées
| N° | Règle | Ce qui permet de l'affirmer |
|---|---|---|
| RG-14 | Inscription simple ou groupée : une inscription est simple (`id_groupe` vide) ou rattachée à une seule opération groupée. | **Données** : 344 206 lignes simples et 7 024 lignes groupées sur 351 230. |
| RG-15 | Opération groupée multi-sites : `id_groupe` (G + 5 chiffres, facultatif) rattache de 2 à 4 inscriptions passées en une opération, sur un ou plusieurs sites. En L4, la création d'un groupe est « tout ou rien » : un échec annule tout le groupe. | **Données** : 2 360 groupes de 2 lignes (816), 3 lignes (784) ou 4 lignes (760) ; 729 sur un site, 1 631 sur plusieurs (555 sur deux, 1 076 sur trois). **Sujet** : L4 exige « tout ou rien ». |
| RG-16 | Une seule personne et un seul statut par groupe : un `id_groupe` concerne une seule personne (après normalisation de l'e-mail) et toutes ses lignes ont le même statut. | **Données** : les 10 groupes à deux `id_benevole` correspondent tous à des doublons d'e-mail (unifiés par RG-07). 0 groupe à statut mixte ; les 7 024 lignes sont CONFIRMEE. |
| RG-17 | Date d'un groupe : l'horodatage de chaque ligne est conservé sur `inscription` ; la date du groupe (`groupe_inscription.date_creation`) prend le MIN des `date_inscription` de ses lignes. | **Données** : les horodatages diffèrent dans 1 389 groupes. |
| RG-18 | Pas de mission en double dans un groupe : une opération groupée ne contient pas deux fois la même mission. La règle est imposée aux nouveaux groupes par la procédure L4 ; l'exception des données sources est conservée et signalée dans le rapport qualité. | **Données** : respectée par 2 359 groupes sur 2 360 ; 1 groupe la viole. Il est conservé car la définition officielle de validité du sujet ne l'exclut pas. |

## Cas limites des données
| N° | Règle | Ce qui permet de l'affirmer |
|---|---|---|
| RG-19 | Inscriptions répétées à une même mission : un bénévole peut avoir plusieurs inscriptions à la même mission. Aucune contrainte UNIQUE(`id_benevole`, `id_mission`) n'est posée. | **Données** : 146 paires valides en double, dont 128 deux fois CONFIRMEE et 18 ANNULEE puis CONFIRMEE (exemples : bénévole 753, mission 127 ; bénévole 2068, mission 55470). Les rejeter changerait C3. |
| RG-20 | Inscription antérieure à la création du bénévole : ces inscriptions ne sont pas rejetées ; elles sont signalées dans le rapport qualité (table ou vue de contrôle). | **Données** : 175 inscriptions valides ont une `date_inscription` antérieure à `benevole.date_inscription`. **Sujet** : la validité ne porte que sur l'existence de la mission, le montant et la date de début. |

## Ce que ces règles apportent au schéma entité-association
- Association **porteuse** : INSCRIPTION (RG-10, RG-11, RG-12).
- Association **réflexive** : ANTENNE rattachée au siège par `id_siege` (RG-01).
- Entités : ANTENNE, BENEVOLE, BENEVOLE_DOUBLON, MISSION, INSCRIPTION, GROUPE_INSCRIPTION, INSCRIPTION_REJET.
