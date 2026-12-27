# ADR-01 · Fragmenter les missions et les inscriptions par site de la mission

**Statut :** proposé le 23/12/2026.

## 1. Contexte
La banque alimentaire a un siège (Paris) et trois sites (Marseille, Toulon, Avignon). Le site d'une inscription est celui de sa mission (RG-03). Volumes : 57 143 missions et 350 872 inscriptions valides, réparties Avignon 45,9 % (161 207), Marseille 31,9 % (112 091), Toulon 22,1 % (77 574). Seules 6,23 % des inscriptions sont faites par un bénévole d'un autre site que celui de la mission, mais 1 631 des 2 360 opérations groupées (69 %) engagent au moins deux sites. Le pic est la collecte nationale annuelle.
**Contrainte imposée :** les données d'un site doivent rester exploitables par ce site quand les autres sont hors service.

## 2. Options envisagées
- **A. Base centrale au siège** : un seul schéma, un seul serveur.
- **B. Fragmentation par site** (Oracle) : un schéma par site pour `mission` et `inscription`, liens et vues globales au siège ; bénévoles et groupes au siège.
- **C. Fragmentation par site avec copie complète au siège** : comme B, plus une vue matérialisée globale rafraîchie au siège.
- **D. MongoDB shardé** : collection d'inscriptions répartie sur plusieurs shards par clé hachée.

## 3. Critères
| Critère | A · centrale | B · fragmentée | C · fragmentée + copie | D · MongoDB shardé |
|---|---|---|---|---|
| Cohérence | ++ (une seule base) | + (validation en deux phases, pas de clé étrangère entre schémas) | + (copie en retard entre deux rafraîchissements) | + (pas de jointure ni de transaction multi-collections simple) |
| Disponibilité | −− (le siège tombe, tout tombe) | + (un site continue sans les autres) | + | + (selon les réplicas) |
| Latence | ++ (0,06 s) | − (0,18 s en global, 5,23 s la 1re fois) | + (lecture sur la copie) | + (1 ms ciblé, 69 ms diffusé) |
| Volumétrie | + (350 872 lignes sans effort) | + | − (données en double) | ++ |
| Coût | ++ | + | − | − (cluster de 5 processus) |
| Sécurité | ++ (L5 : rôle, VPD, audit) | + (une surface par schéma) | − (plus de copies à protéger) | + |

## 4. Mesures
- Fragments : 18 226 + 12 545 + 26 372 = 57 143 missions ; 112 091 + 77 574 + 161 207 = 350 872 inscriptions. Les vues globales retrouvent ces totaux et le chiffre d'affaires de C5 (`L6_Distribution/12_liens_vues.sql`).
- Même requête (chiffre d'affaires par site) : 0,06 s en base centrale, 0,18 s sur les fragments (`L6_Distribution/16_mesures_distribution.sql`).
- Panne simulée de Toulon (`L6_Distribution/lancer_panne.sh`) : la vue globale échoue (`ORA-28000 ... LIEN_TOULON`), la procédure `p_ca_resilient` répond pour deux sites sur trois (total partiel 5 025 544 sur 6 461 775), une inscription locale à Marseille réussit, une opération groupée Marseille + Toulon est refusée en entier.

## 5. Décision
Nous choisissons **B** : chaque site garde ses missions et inscriptions et continue de travailler seul en cas de panne, et seule la lecture globale paie un surcoût de l'ordre de trois fois.

## 6. Conséquences et risques
- **Facile :** écritures locales à un site pendant la panne d'un autre ; requêtes locales sans surcoût ; reprise sans resynchronisation (aucune donnée n'est copiée).
- **Difficile :** les requêtes globales sont plus lentes et échouent si un site manque (parade : lecture partielle signalée). Pas de clé étrangère de `inscription` vers `benevole` ni vers `groupe_inscription` : l'intégrité repose sur l'application et sur L4.
- **Risque :** une validation en deux phases interrompue laisse une transaction en doute. Parade : surveillance de `DBA_2PC_PENDING`.
- **Seuil de révision :** si la requête globale du tableau de bord dépasse 1 s à chaud, ou si la part des inscriptions hors site dépasse 20 % (6,23 % aujourd'hui), nous reprendrons **C**, une copie globale rafraîchie, ou **A**.

## 7. Volet RGPD
- **Données personnelles :** nom, prénom, e-mail, téléphone, ville du bénévole, et sa participation (inscriptions).
- **Minimisation :** les coordonnées restent **au siège** (table `benevole`) ; les fragments des sites ne contiennent que `id_benevole`. Un responsable de site passe par la vue `v_benevole_site` (e-mail et téléphone masqués) et ne voit que son site (L5).
- **Conservation :** durée à fixer avec le délégué à la protection des données ; proposition : 3 ans après la dernière inscription, purge par script (suppression des inscriptions puis du bénévole).
- **Effacement :** supprimer la fiche au siège rend les inscriptions des fragments non identifiables, car elles ne portent qu'un numéro ; il faut aussi supprimer ces lignes dans les trois fragments et dans les copies dérivées (export JSON pour MongoDB, graphe Neo4j) ; les sauvegardes sont conservées 30 jours (à confirmer).
- **Localisation :** tous les serveurs sont dans l'Union européenne ; aucun transfert hors UE ; les liens entre schémas restent sur le réseau interne.

## 8. Liens
L6 (`L6_Distribution/rapport_L6.md`), L4 (opération groupée), L5 (sécurité), ADR-02.
