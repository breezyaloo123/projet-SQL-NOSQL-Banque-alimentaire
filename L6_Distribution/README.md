# L6 — Distribution : lancer les scripts

Git Bash, depuis ce dossier. Résultats dans `resultats/`.

**Prérequis :** Docker démarré, conteneur `oracle-bdd` actif, schéma `banque` chargé (L1 et L2 : 350872 inscriptions, 57143 missions). Pour MongoDB : kit du cours dans `D:/SQL/bdd-kit`, ou `KIT=<chemin> bash lancer_mongo.sh`.

| Ordre | Commande | Effet |
|---|---|---|
| 1 | `bash lancer_distribution.sh` | schémas `site_marseille`, `site_toulon`, `site_avignon`, liens, vues globales, mesure du coût |
| 2 | `bash lancer_panne.sh` | panne de Toulon (compte verrouillé), puis reprise ; à lancer après 1 |
| 3 | `bash lancer_mongo.sh` | export JSON, cluster MongoDB, collection shardée sur `id_mission` haché, mesures |

Résultats attendus : vues globales = 57143 missions et 350872 inscriptions, chiffre d'affaires par site égal à C5 ; panne : total partiel 5025544 ; MongoDB : environ un tiers des documents par shard.

## Fichiers

| Fichier | Rôle |
|---|---|
| `lancer_distribution.sh` | enchaîne les scripts 00b, 10, 11 (×3 sites), 12 et 16 |
| `lancer_panne.sh` | enchaîne 13 : procédure résiliente, fonctionnement normal, panne, reprise |
| `lancer_mongo.sh` | enchaîne 14, démarre le cluster du kit, puis 15 et 15b |
| `00b_droits_sys.sql` | SYS : droits utiles à L5 et L6, création des comptes de site |
| `10_site_droits.sql` | le siège autorise chaque site à lire `mission` et `inscription` |
| `11_fragment_site.sql` | crée et remplit le fragment d'un site (paramètre : numéro d'antenne) |
| `12_liens_vues.sql` | liens `lien_*` et vues `v_mission_globale`, `v_inscription_globale` ; vérifie les totaux |
| `13_resilient.sql` | procédure `p_ca_resilient` : interroge chaque site séparément, réponse partielle signalée |
| `13_normal.sql`, `13_panne.sql`, `13_reprise.sql` | scénarios joués avant, pendant et après la panne |
| `14_export_json.sql` | exporte les inscriptions valides en JSON |
| `15_mongo_shard.js` | charge la collection, mesure les clés candidates, la shard sur `id_mission` haché |
| `15b_mongo_mesures.js` | répartition par shard, plans de requêtes ciblée et diffusée, contrôle de C5 |
| `16_mesures_distribution.sql` | même requête en base centrale et sur les fragments |
| `rapport_L6.md` | décisions, mesures, CAP / PACELC |
| `resultats/` | sorties des trois lanceurs |

Décisions et mesures : `rapport_L6.md`.
