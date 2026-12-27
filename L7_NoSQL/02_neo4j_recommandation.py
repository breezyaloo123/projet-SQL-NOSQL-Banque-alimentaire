# ============================================================================
# Projet Data Storage Systems (SQL & NoSQL) - Groupe 06 : Banque alimentaire
# Livrable L7 (M4) - Moteur 2 : Neo4j (Base orientee Graphe)
# Besoin reel : Recommandation de missions (filtrage collaboratif) et analyse
#               des passerelles multi-sites entre Marseille, Toulon et Avignon.
# Aucune dependance Python externe requise (API HTTP Neo4j via urllib.request).
# ============================================================================

import base64
import csv
import json
import time
import urllib.request
from collections import Counter

NEO4J_URL = "http://127.0.0.1:7474/db/neo4j/tx/commit"
AUTH_HEADER = "Basic " + base64.b64encode(b"neo4j:BanqueAlim2026").decode("ascii")


def cypher(statement, parameters=None):
    """Execute une requete Cypher via l'API HTTP transactionnelle de Neo4j."""
    payload = json.dumps({
        "statements": [{"statement": statement, "parameters": parameters or {}}]
    }).encode("utf-8")
    req = urllib.request.Request(
        NEO4J_URL,
        data=payload,
        headers={
            "Authorization": AUTH_HEADER,
            "Content-Type": "application/json",
            "Accept": "application/json",
        },
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        data = json.loads(resp.read().decode("utf-8"))
    if data.get("errors"):
        raise RuntimeError(f"Erreur Neo4j: {data['errors']}")
    return data["results"][0]


def wait_neo4j(max_wait=60):
    t0 = time.time()
    while time.time() - t0 < max_wait:
        try:
            cypher("RETURN 1 AS ok")
            return
        except Exception:
            time.sleep(2)
    raise TimeoutError("Neo4j n'a pas repondu dans les temps.")


def main():
    print("=== 1. Connexion a Neo4j et preparation du graphe ===")
    wait_neo4j()
    cypher("MATCH (n) DETACH DELETE n")
    cypher("CREATE CONSTRAINT ant_id IF NOT EXISTS FOR (a:Antenne) REQUIRE a.id IS UNIQUE")
    cypher("CREATE CONSTRAINT ben_id IF NOT EXISTS FOR (b:Benevole) REQUIRE b.id IS UNIQUE")
    cypher("CREATE CONSTRAINT mis_id IF NOT EXISTS FOR (m:Mission) REQUIRE m.id IS UNIQUE")

    # Chargement des CSV avec deduplication des 70 emails (coherent avec L2)
    antennes = list(csv.DictReader(open("antennes.csv", encoding="utf-8")))
    benevoles_raw = list(csv.DictReader(open("benevoles.csv", encoding="utf-8")))
    missions_map = {r["id_mission"]: r for r in csv.DictReader(open("missions.csv", encoding="utf-8"))}

    seen_email = {}
    ben_remap = {}
    bens_clean = {}
    for r in benevoles_raw:
        em = r["email"].replace(" ", "").lower().strip()
        bid = int(r["id_benevole"])
        if em and em in seen_email:
            ben_remap[r["id_benevole"]] = seen_email[em]
        else:
            if em:
                seen_email[em] = bid
            ben_remap[r["id_benevole"]] = bid
            bens_clean[bid] = {
                "id": bid,
                "nom": f"{r['prenom']} {r['nom']}",
                "ville": r["ville"],
                "id_antenne": int(r["id_antenne"]),
            }

    # Filtrer les inscriptions valides confirmees et selectionner les 500 benevoles les plus actifs
    ben_counts = Counter()
    valid_conf = []
    with open("inscriptions.csv", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            m = missions_map.get(r["id_mission"])
            if not m or float(r["montant"]) < 0 or r["date_inscription"] > m["debut"] or r["statut"] != "CONFIRMEE":
                continue
            bid = ben_remap[r["id_benevole"]]
            ben_counts[bid] += 1
            valid_conf.append((bid, int(r["id_mission"]), float(r["montant"]), r["date_inscription"]))

    top_bens = {bid for bid, _ in ben_counts.most_common(500)}
    edges = [e for e in valid_conf if e[0] in top_bens]
    used_missions = {e[1] for e in edges}

    t0 = time.perf_counter()
    # 1) Noeuds Antenne + relation reflexive vers Siege
    cypher("""
        UNWIND $rows AS r
        MERGE (a:Antenne {id: toInteger(r.id_antenne)})
        SET a.nom = r.nom, a.ville = r.ville, a.role = r.role
    """, {"rows": antennes})
    cypher("""
        MATCH (s:Antenne {role: 'siège'}), (a:Antenne {role: 'site'})
        MERGE (a)-[:DEPEND_DE]->(s)
    """)

    # 2) Noeuds Benevole (500 les plus actifs) + [:RATTACHE_A]
    ben_rows = [bens_clean[bid] for bid in top_bens]
    cypher("""
        UNWIND $rows AS r
        MERGE (b:Benevole {id: r.id})
        SET b.nom = r.nom, b.ville = r.ville
        WITH b, r
        MATCH (a:Antenne {id: r.id_antenne})
        MERGE (b)-[:RATTACHE_A]->(a)
    """, {"rows": ben_rows})

    # 3) Noeuds Mission + [:ORGANISEE_PAR]
    mis_rows = [
        {
            "id": int(mid),
            "libelle": missions_map[str(mid)]["libelle"],
            "categorie": missions_map[str(mid)]["categorie"],
            "debut": missions_map[str(mid)]["debut"],
            "id_antenne": int(missions_map[str(mid)]["id_antenne"]),
        }
        for mid in used_missions
    ]
    for i in range(0, len(mis_rows), 2000):
        cypher("""
            UNWIND $rows AS r
            MERGE (m:Mission {id: r.id})
            SET m.libelle = r.libelle, m.categorie = r.categorie, m.debut = r.debut
            WITH m, r
            MATCH (a:Antenne {id: r.id_antenne})
            MERGE (m)-[:ORGANISEE_PAR]->(a)
        """, {"rows": mis_rows[i:i+2000]})

    # 4) Relations [:INSCRIT_A]
    edge_rows = [{"bid": b, "mid": m, "montant": mt, "date_op": d} for (b, m, mt, d) in edges]
    for i in range(0, len(edge_rows), 2000):
        cypher("""
            UNWIND $rows AS r
            MATCH (b:Benevole {id: r.bid}), (m:Mission {id: r.mid})
            MERGE (b)-[rel:INSCRIT_A]->(m)
            SET rel.montant = r.montant, rel.date_op = r.date_op
        """, {"rows": edge_rows[i:i+2000]})

    t_load = time.perf_counter() - t0
    print(f"Graphe charge en {t_load:.2f} s : 4 Antennes, {len(ben_rows)} Benevoles, {len(mis_rows)} Missions, {len(edge_rows)} relations [:INSCRIT_A]")

    # === REQUETE 1 : Recommandation par filtrage collaboratif pour Bertrand Sarah (19045) ===
    print("\n=== 2. [CYPHER 1] Recommandation de missions pour Bertrand Sarah (id=19045) ===")
    t1 = time.perf_counter()
    r1 = cypher("""
        MATCH (cible:Benevole {id: 19045})-[:INSCRIT_A]->(m1:Mission)<-[:INSCRIT_A]-(pair:Benevole)
        WHERE pair <> cible
        WITH cible, pair, COUNT(DISTINCT m1) AS missions_communes
        MATCH (pair)-[:INSCRIT_A]->(reco:Mission)-[:ORGANISEE_PAR]->(site:Antenne)
        WHERE NOT (cible)-[:INSCRIT_A]->(reco)
        RETURN reco.id AS id_mission, reco.libelle AS mission, reco.categorie AS categorie,
               site.nom AS site, COUNT(DISTINCT pair) AS nb_pairs_similaires,
               SUM(missions_communes) AS score_recommandation
        ORDER BY score_recommandation DESC, nb_pairs_similaires DESC
        LIMIT 5
    """)
    dt1 = (time.perf_counter() - t1) * 1000
    print(f"Temps d'execution : {dt1:.1f} ms")
    for row in r1["data"]:
        print(" ", dict(zip(r1["columns"], row["row"])))

    # === REQUETE 2 : Matrice des flux inter-antennes (mobilite multi-sites) ===
    print("\n=== 3. [CYPHER 2] Flux multi-sites (Antenne de rattachement -> Site de mission) ===")
    t2 = time.perf_counter()
    r2 = cypher("""
        MATCH (orig:Antenne)<-[:RATTACHE_A]-(b:Benevole)-[:INSCRIT_A]->(m:Mission)-[:ORGANISEE_PAR]->(dest:Antenne)
        WHERE orig <> dest
        RETURN orig.nom AS antenne_origine, dest.nom AS site_mission,
               COUNT(*) AS nb_deplacements, COUNT(DISTINCT b) AS nb_benevoles_mobiles
        ORDER BY nb_deplacements DESC
    """)
    dt2 = (time.perf_counter() - t2) * 1000
    print(f"Temps d'execution : {dt2:.1f} ms")
    for row in r2["data"]:
        print(" ", dict(zip(r2["columns"], row["row"])))

    # === REQUETE 3 : Top 5 des binomes de benevoles ayant partage le plus de missions ===
    print("\n=== 4. [CYPHER 3] Top 5 binomes de co-participation ===")
    t3 = time.perf_counter()
    r3 = cypher("""
        MATCH (b1:Benevole)-[:INSCRIT_A]->(m:Mission)<-[:INSCRIT_A]-(b2:Benevole)
        WHERE b1.id < b2.id
        RETURN b1.nom AS benevole_1, b2.nom AS benevole_2, COUNT(DISTINCT m) AS missions_ensemble
        ORDER BY missions_ensemble DESC
        LIMIT 5
    """)
    dt3 = (time.perf_counter() - t3) * 1000
    print(f"Temps d'execution : {dt3:.1f} ms")
    for row in r3["data"]:
        print(" ", dict(zip(r3["columns"], row["row"])))


if __name__ == "__main__":
    main()
