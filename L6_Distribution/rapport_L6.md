# L6 — Distribution : fragmentation par site, panne et reprise, MongoDB shardé, CAP / PACELC

Groupe 06 — Banque alimentaire. Scripts : `sql/10_site_droits.sql` à `sql/16_mesures_distribution.sql`, `sql/15_mongo_shard.js`, `sql/15b_mongo_mesures.js`. Sorties : `resultats/`.

## 1. Fragmentation par site (Oracle)

**Principe.** Le site d'une inscription est celui de sa mission (RG-03). On fragmente donc horizontalement `mission` et `inscription` selon l'antenne de la mission, dans un schéma par site. Le siège (`banque`) garde les données de référence : antennes, bénévoles, groupes.

| Schéma | Missions | Inscriptions valides | Part des inscriptions |
|---|---:|---:|---:|
| `site_marseille` (antenne 2) | 18 226 | 112 091 | 31,9 % |
| `site_toulon` (antenne 3) | 12 545 | 77 574 | 22,1 % |
| `site_avignon` (antenne 4) | 26 372 | 161 207 | 45,9 % |
| Total des fragments | 57 143 | 350 872 | 100 % |

- Chaque fragment a ses clés primaires et une clé étrangère locale (`inscription` vers `mission`). Un `CHECK` (`id_antenne = N`) interdit d'y ranger la mission d'un autre site.
- `id_benevole` et `id_groupe` désignent des tables du siège : une clé étrangère entre schémas n'est pas possible, ce lien est donc contrôlé par l'application. C'est le prix de la fragmentation.
- **Liens** (`lien_marseille`, `lien_toulon`, `lien_avignon`) et **vues globales** `v_mission_globale` et `v_inscription_globale` (`UNION ALL` des trois fragments) au siège.

**Vérification.** Les vues globales retrouvent exactement la base centrale : 57 143 missions et 350 872 inscriptions. Le chiffre d'affaires par site calculé sur les fragments donne Avignon 2 971 332, Marseille 2 054 212, Toulon 1 436 231, soit les valeurs C5.

**Coût mesuré** (`sql/16_mesures_distribution.sql`, même question, 2e exécution) :

| Requête | Base centrale | Fragments (liens) |
|---|---:|---:|
| Chiffre d'affaires par site | 0,06 s | 0,18 s |
| Même requête, 1re exécution (ouverture des liens) | 0,32 s | 5,23 s |
| Requête locale à un site | — | 0,00 s (1,03 s la 1re fois) |
| Jointure avec les bénévoles du siège | — | 0,10 s |

Une requête globale coûte environ 3 fois plus cher qu'en base centrale, et l'ouverture des liens pèse sur la première. Une requête locale à un site ne coûte rien de plus.

## 2. Panne d'un site et reprise (`sql/lancer_panne.sh`)

La panne de Toulon est simulée en verrouillant le compte `site_toulon` : les connexions par le lien sont refusées (ORA-28000).

| Étape | Constat |
|---|---|
| Fonctionnement normal | trois sites répondent, total 6 461 775 |
| Panne de Toulon, vue globale | échec : `ORA-28000 ... ORA-02063: preceding line from LIEN_TOULON` |
| Panne, procédure `p_ca_resilient` | Marseille et Avignon répondent ; Toulon `INDISPONIBLE` ; total **PARTIEL** 5 025 544, la liste des sites absents est affichée |
| Panne, inscription locale à Marseille | acceptée : le site continue de travailler |
| Panne, opération groupée Marseille + Toulon | refusée en entier : la ligne de Marseille est annulée (0 ligne restante) |
| Reprise (compte déverrouillé) | trois sites répondent ; l'inscription faite à Marseille pendant la panne est présente ; 350 873 inscriptions au total |
| Opération groupée Marseille + Toulon après reprise | acceptée par validation en deux phases : 2 lignes à Marseille, 1 à Toulon |
| Nettoyage des lignes de test | retour à 350 872 inscriptions |

Les lectures globales dégradent leur réponse (partielle et signalée) ; les écritures multi-sites ne la dégradent pas : elles sont refusées en entier. C'est le « tout ou rien » de L4, étendu aux sites.

## 3. Collection MongoDB shardée (`sql/15_mongo_shard.js`, `15b_mongo_mesures.js`)

**Cluster** : 3 shards (jeux de réplicas d'un nœud), un serveur de configuration, un routeur `mongos`. **Collection** `banque.inscription` : 350 872 documents (une inscription valide, avec le site et la catégorie de sa mission).

**Choix de la clé, par la répartition mesurée :**

| Clé candidate | Valeurs distinctes | Plus gros paquet (documents) | Verdict |
|---|---:|---:|---|
| `site` | 3 | 161 207 (46 %) | 3 valeurs seulement : au plus 3 morceaux, un shard surchargé |
| `categorie` | 4 | 88 048 | même défaut |
| `id_benevole` | 21 263 | 36 | bien répartie, mais les requêtes par mission seraient diffusées |
| `id_mission` | 57 142 | 20 | bien répartie et requêtes par mission ciblées |

**Clé retenue : `{ id_mission: "hashed" }`**, répartie dès la création sur les 3 shards (un morceau par shard, mesuré dans `config.chunks`). Répartition obtenue :

| Shard | Documents | Part |
|---|---:|---:|
| shard1 | 116 586 | 33,2 % |
| shard2 | 115 377 | 32,9 % |
| shard3 | 118 909 | 33,9 % |

**Effets sur les requêtes :**

| Requête | Plan | Documents examinés | Temps |
|---|---|---:|---:|
| `id_mission = 127` (sur la clé) | `SINGLE_SHARD`, 1 shard | 12 | 1 ms |
| `id_benevole = 5094`, sans index | `SHARD_MERGE`, 3 shards | 350 872 | 69 ms |
| `id_benevole = 5094`, avec index | `SHARD_MERGE`, 3 shards | 21 | 17 ms |
| Chiffre d'affaires par site | agrégation | tous | Avignon 2 971 332, Marseille 2 054 212, Toulon 1 436 231 (= C5) |

La clé sert la vérification de capacité d'une mission, qui est la requête critique du pic. L'historique d'un bénévole est diffusé aux 3 shards : un index secondaire le rend acceptable.

## 4. Classement CAP / PACELC

| Composant | Si le réseau est coupé (P) | Sans panne (E) | Classement |
|---|---|---|---|
| Oracle fragmenté, validation en deux phases | cohérence : l'écriture multi-sites est refusée, la lecture globale échoue ou devient partielle et signalée | cohérence au prix de la latence : requête globale 3 fois plus lente | **PC / EC** |
| MongoDB shardé (écritures sur le primaire, réplicas à un nœud) | cohérence : un shard injoignable ne répond pas | cohérence au prix de la latence (requête diffusée : 69 ms contre 1 ms) | **PC / EC** |

Limite assumée : les jeux de réplicas du kit n'ont qu'un nœud. Il n'y a donc ni élection ni bascule, et la tolérance à la panne d'un shard n'est pas mesurée, seulement le classement attendu.

## 5. Reproduire
```
bash sql/lancer_distribution.sh        # schémas de site, liens, vues globales
bash sql/lancer_panne.sh               # panne de Toulon et reprise
# MongoDB : cluster du kit démarré, puis 15_mongo_shard.js et 15b_mongo_mesures.js via mongosh
```
