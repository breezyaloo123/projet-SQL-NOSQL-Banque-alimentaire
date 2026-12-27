# ADR-02 · Compter les places restantes dans Redis pendant la collecte nationale

**Statut :** proposé le 23/12/2026.

## 1. Contexte
Pendant la collecte nationale, des milliers de bénévoles s'inscrivent en même temps, et chaque inscription doit vérifier qu'il reste de la place. En L4, le trigger et le verrou posé par `PKG_INSCRIPTION` empêchent la sur-réservation mais sérialisent les inscriptions d'une même mission. Volumes : 57 143 missions de capacité 5 à 15, 350 872 inscriptions valides, 40 missions déjà sur-réservées (C7). Le jour de pic des données est le 15/11/2026 avec 7 956 inscriptions (C4), soit moins de 3 par seconde même concentrées sur une heure. **Hypothèse de dimensionnement :** la campagne nationale réelle multiplierait ce volume par 100 ou plus ; c'est elle que la décision anticipe.
**Contrainte imposée :** aucune sur-réservation sur les nouvelles inscriptions (RG-13).

## 2. Options envisagées
- **A. Oracle, verrou de la mission** (`FOR UPDATE` dans le trigger et le package) : la solution de L4.
- **B. Redis, compteur par mission et script atomique** : filtre en mémoire devant Oracle, qui reste la source de vérité.
- **C. MongoDB shardé, mise à jour conditionnelle** : décrémenter un champ `places` seulement s'il est suffisant.
- **D. Cassandra, transaction légère** (`IF places >= 1`) : écriture conditionnelle par consensus.

## 3. Critères
| Critère | A · Oracle | B · Redis | C · MongoDB | D · Cassandra |
|---|---|---|---|---|
| Cohérence | ++ (ACID, 0 sur-réservation) | + (atomique sur un nœud ; exige de resynchroniser avec Oracle) | + (atomique sur un document) | + (consensus, coûteux) |
| Disponibilité | − (un serveur) | − (nœud unique en TP) | + (réplicas) | ++ |
| Latence | − (111 réservations/s mesurées) | ++ (82 919/s, médiane 0,335 ms) | + | − |
| Volumétrie | + | ++ (57 143 compteurs, 4 Mo) | + | + |
| Coût | ++ (déjà en place) | + (un conteneur léger) | − (cluster de 5 processus) | −− |
| Sécurité | ++ (VPD, audit) | − (pas de chiffrement ni de compte par défaut) | + | + |

## 4. Mesures
- **Anomalie, Redis** (100 clients simultanés, 5 places) : méthode séparée `GET` puis `DECR` = 100 réservations acceptées, −95 place restante ; script atomique = 5 acceptées, 0 restante (`L8_ADR/mesures/18_redis_demo.sh`).
- **Écriture :** script atomique 82 919 requêtes/s (50 clients, médiane 0,335 ms). Côté Oracle, la réservation complète (verrou, contrôle, insertion avec les deux triggers, validation) fait **111 par seconde** sur une session (`L8_ADR/mesures/20_debit_oracle.sql`, 900 réservations en 8,13 s).
- **Lecture :** Oracle lit les places restantes d'une mission à 83 333 lectures/s sur une session (`L8_ADR/mesures/20_debit_lecture_oracle.sql`), Redis à 109 051/s : **pas d'avantage décisif en lecture**.
- **Oracle (L4) :** sur une mission pleine, la réservation est refusée par `ORA-20005 RG-13 violée : sur-réservation refusée` (test T5 : mission 1549, 19 places pour une capacité de 15) ; la démonstration à deux sessions utilise les missions 990010 à 990012.

## 5. Décision
Nous choisissons **B, pour les réservations seulement** : Redis filtre les réservations (82 919 par seconde) et Oracle n'écrit que les inscriptions acceptées, parce que l'écriture est le seul point où Oracle (111 par seconde avec ses triggers) serait le goulot si le pic réel atteint ou dépasse l'hypothèse ci-dessus. Les lectures restent dans Oracle.

## 6. Conséquences et risques
- **Facile :** absorber le pic ; refuser vite une mission pleine sans toucher Oracle.
- **Difficile :** deux systèmes à garder d'accord. L'inscription n'est définitive qu'une fois écrite dans Oracle ; si l'écriture échoue, le compteur est rendu par `INCRBY`.
- **Risque :** perte du compteur au redémarrage de Redis. Parade : régénération complète depuis Oracle (`L8_ADR/mesures/17_export_nosql.sql`, 57 143 clés chargées sans erreur).
- **Risque :** nœud unique. Parade : un réplica ; accepté que les dernières écritures puissent être perdues puis corrigées par la resynchronisation.
- **Seuil de révision :** au volume actuel (moins de 3 par seconde au pic des données), l'option A suffit. Si le pic réel de la collecte reste sous 50 réservations par seconde, la moitié de ce qu'Oracle tient, nous reprendrons A et retirerons Redis.

## 7. Volet RGPD
- **Données personnelles :** **aucune** dans Redis : une clé `places:<id_mission>` et un entier. Les compteurs ne contiennent ni bénévole ni coordonnée (minimisation).
- **Qui voit quoi :** seul le service d'inscription accède à Redis ; l'identité du bénévole n'est inscrite que dans Oracle.
- **Conservation :** un compteur n'a pas de durée propre ; il est supprimé avec la mission, et peut être régénéré depuis Oracle à tout moment.
- **Effacement :** effacer un bénévole ne demande aucune action dans Redis, qui ne l'identifie pas ; l'effacement se fait dans Oracle et dans les copies dérivées (ADR-01).
- **Localisation :** le nœud Redis est dans l'Union européenne, comme Oracle ; aucun transfert hors UE ; les instantanés sur disque ne contiennent que des compteurs.

## 8. Liens
L4 (`L4_Fiabilite/`), L7 (`L7_NoSQL/`), ADR-01.
