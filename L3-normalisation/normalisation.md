# L3 — Normalisation — groupe 06 Banque alimentaire

Méthode : pour chaque table, on liste les dépendances fonctionnelles (DF), puis on vérifie 1FN, 2FN, 3FN et BCNF.

## 0. Avant / après : de la table plate aux 5 tables

**Avant (table plate imaginaire, tout dans une seule ligne)** : on regroupe les 4 CSV en une table
`INSCRIPTION_PLATE (id_inscription, date_inscription, nb_places, montant, statut, id_groupe, id_benevole, nom, prenom, email, telephone, ville, date_inscription_benevole, id_antenne_benevole, nom_antenne_benevole, ville_antenne_benevole, role_antenne, id_mission, libelle, categorie, debut, duree_minutes, capacite, prix_unitaire, id_antenne_mission, nom_antenne_mission, ville_antenne_mission, date_creation_groupe)`.

Anomalies que cette table provoquerait :
- **Redondance** : les données d'un bénévole sont recopiées à chacune de ses inscriptions (350 872 lignes pour 21 263 bénévoles, soit environ 16 copies par personne). Idem pour les 57 143 missions.
- **Mise à jour** : changer le téléphone d'un bénévole oblige à modifier toutes ses lignes ; il suffit d'en oublier une pour avoir deux téléphones.
- **Insertion** : impossible d'enregistrer une mission qui n'a encore aucune inscription (Q1 en trouve 64 au statut confirmé). De même pour un bénévole sans inscription.
- **Suppression** : supprimer la dernière inscription d'une mission ferait disparaître la mission.

**Découpage, étape par étape** :
1. **1FN** : toutes les valeurs sont déjà atomiques, rien à découper.
2. **2FN** : id_inscription est la clé, mais les colonnes du bénévole dépendent de id_benevole seul, et celles de la mission de id_mission seul. On crée **BENEVOLE** (id_benevole → nom, prenom, email, ...) et **MISSION** (id_mission → libelle, categorie, ...).
3. **3FN** : dans BENEVOLE, nom/ville de l'antenne dépendent de id_antenne, pas de id_benevole ; dans MISSION, pareil. On crée **ANTENNE** (id_antenne → nom, ville, role, id_siege).
4. **Groupe** : date_creation_groupe dépend de id_groupe seul. On crée **GROUPE_INSCRIPTION**.
5. **Résultat** : ANTENNE, BENEVOLE, MISSION, INSCRIPTION, GROUPE_INSCRIPTION. Ce sont les tables de `sql/01_creation.sql`.

## 1. Dépendances fonctionnelles

| Table | DF (gauche → droite) |
|---|---|
| ANTENNE | id_antenne → nom, ville, role, id_siege |
| BENEVOLE | id_benevole → nom, prenom, email, telephone, ville, date_inscription, id_antenne |
| MISSION | id_mission → libelle, categorie, debut, duree_minutes, capacite, prix_unitaire, id_antenne |
| INSCRIPTION | id_inscription → date_inscription, nb_places, montant, statut, id_benevole, id_mission, id_groupe |
| GROUPE_INSCRIPTION | id_groupe → date_creation |

Dépendances qui ne viennent pas de la clé primaire :
- **email** → id_benevole : l'e-mail normalisé est unique (RG-05). C'est une clé candidate (uk_benevole_email), donc pas de violation.
- **(id_benevole, id_mission, date_inscription)** : pas unique, car une personne peut se réinscrire (RG-19). Ce n'est donc pas une clé.
- **montant = prix_unitaire × nb_places** : dépendance calculée, qui traverse deux tables (voir § 3).

## 2. Vérification par forme normale

| Forme | Résultat | Justification |
|---|---|---|
| 1FN | respectée | tous les attributs sont atomiques (pas de liste ni de champ répété) |
| 2FN | respectée | toutes les clés primaires sont simples (une seule colonne), donc aucune dépendance partielle possible |
| 3FN | respectée | aucun attribut non-clé ne dépend d'un autre attribut non-clé : la ville du bénévole ne détermine pas son antenne (RG-16 : une personne peut habiter une ville et dépendre d'une autre antenne) ; l'antenne ne déduit pas la ville de la mission |
| BCNF | respectée | chaque déterminant est une clé (id_x) ou une clé candidate (email) |

Ce que la normalisation a évité dans le modèle : sans table GROUPE_INSCRIPTION, `date_creation` serait répétée sur chaque ligne d'un groupe (2 à 4 lignes) et deviendrait incohérente à la première mise à jour. Sans table ANTENNE, nom et ville de l'antenne seraient recopiés dans 21 263 bénévoles et 57 143 missions.

## 3. Dénormalisation justifiée

**Candidat : `INSCRIPTION.montant`** (redondant avec `MISSION.prix_unitaire × INSCRIPTION.nb_places`).
- Pourquoi le garder : c'est un montant historique : si le prix d'une mission change un jour, le montant déjà facturé doit rester celui de l'inscription. Dans les données actuelles, le prix n'a jamais changé (0 écart), l'argument est donc un choix de conception, pas un constat. Les requêtes de chiffre d'affaires (Q6, C5) lisent `montant` directement, sans jointure sur 57 143 missions.
- Contrôle : les données sources respectent `montant = prix × nb_places` dans tous les cas sauf 57 montants négatifs, rejetés en C2 (RG-10).
- Coût accepté : un risque d'incohérence si on modifie le prix ; il est limité par le contrôle `ck_insc_montant` (montant ≥ 0) et pourra être surveillé par un trigger (L4).

**Autre candidat étudié : une colonne de site dans INSCRIPTION** (site de la mission, pour les requêtes Q8, Q10 et C5).
- Non retenu : la mesure faite en L5 montre qu'une vue matérialisée suffit. Le calcul du chiffre d'affaires par site et par mois passe de 2 726 à 2 blocs lus (voir L5, requête S3). Elle évite de dénormaliser les tables de base.

## 4. Conclusion

Le schéma est en **BCNF**. Une seule dénormalisation est conservée : `montant`, justifiée par l'historique des prix.
