# L1 — Schéma entité-association (MCD, notation Merise) — groupe 06 Banque alimentaire

![MCD](mcd.svg)

Fichiers : [mcd.svg](mcd.svg) (vectoriel) et [mcd.png](mcd.png) (pour le rapport). Régénérer avec `python outils/dessiner_mcd.py docs/mcd.svg`.

## Notation
- Rectangle : **entité** ; l'identifiant est souligné.
- Rectangle arrondi : **association** ; elle peut porter des attributs.
- (min,max) au bout de chaque lien : nombre de fois qu'une occurrence de l'entité participe à l'association.

## Entités
| Entité | Identifiant | Attributs |
|---|---|---|
| ANTENNE | id_antenne | nom, ville, role |
| BENEVOLE | id_benevole | nom, prenom, email, telephone, ville, date_inscription |
| MISSION | id_mission | libelle, categorie, debut, duree_minutes, capacite, prix_unitaire |

## Associations et cardinalités
| Association | Entités et cardinalités | Sens de lecture | Règle |
|---|---|---|---|
| **DIRIGER** (réflexive) | ANTENNE (0,n) côté siège ; ANTENNE (0,1) côté site | un siège dirige 0 à n sites ; un site a au plus un siège (le siège n'en a pas) | RG-01 |
| **RATTACHER** | ANTENNE (0,n) ; BENEVOLE (1,1) | une antenne compte 0 à n bénévoles ; un bénévole a une seule antenne | RG-02 |
| **ORGANISER** | ANTENNE (0,n) ; MISSION (1,1) | une antenne organise 0 à n missions ; une mission a une seule antenne | RG-03 |
| **S'INSCRIRE** (porteuse) | BENEVOLE (0,n) ; MISSION (0,n) | un bénévole s'inscrit à 0 à n missions ; une mission reçoit 0 à n inscriptions | RG-10 à RG-12, RG-19 |

- **Association réflexive** : DIRIGER (ANTENNE ↔ ANTENNE).
- **Association porteuse** : S'INSCRIRE, qui porte id_inscription, date_inscription, nb_places, montant, statut et id_groupe.

## Points à justifier à l'oral
- **S'INSCRIRE a un identifiant propre** `id_inscription` : en Merise pur, une association est identifiée par le couple de ses entités, ce qui interdirait deux inscriptions du même bénévole à la même mission. Or RG-19 les autorise (128 couples confirmés en double dans les données).
- **Le groupe est un attribut de l'association** (`id_groupe`, vide pour une inscription simple, RG-14). La table GROUPE_INSCRIPTION n'apparaît qu'au niveau relationnel, pour porter la date du groupe (RG-17).
- **Hors MCD** : BENEVOLE_DOUBLON (RG-07) et INSCRIPTION_REJET (RG-10, RG-11) sont des tables techniques du chargement, pas des objets du métier.
- **Les contraintes de valeur** (capacité > 0, statut CONFIRMEE ou ANNULEE, 2 à 4 inscriptions par groupe) ne se dessinent pas : elles sont dans le schéma relationnel et dans les triggers de L4.
