// ============================================================================
// Projet Data Storage Systems (SQL & NoSQL) - Groupe 06 : Banque alimentaire
// Livrable L7 (M4) : Requetes Cypher pretes pour Neo4j Browser (http://localhost:7474)
// Identifiants : neo4j / BanqueAlim2026
// ============================================================================

// 1. Recommandation de missions par filtrage collaboratif pour Bertrand Sarah (id = 19045)
MATCH (cible:Benevole {id: 19045})-[:INSCRIT_A]->(m1:Mission)<-[:INSCRIT_A]-(pair:Benevole)
WHERE pair <> cible
WITH cible, pair, COUNT(DISTINCT m1) AS missions_communes
MATCH (pair)-[:INSCRIT_A]->(reco:Mission)-[:ORGANISEE_PAR]->(site:Antenne)
WHERE NOT (cible)-[:INSCRIT_A]->(reco)
RETURN reco.id AS id_mission, reco.libelle AS mission, reco.categorie AS categorie,
       site.nom AS site, COUNT(DISTINCT pair) AS nb_pairs_similaires,
       SUM(missions_communes) AS score_recommandation
ORDER BY score_recommandation DESC, nb_pairs_similaires DESC
LIMIT 5;

// 2. Matrice des flux multi-sites (Antenne d'origine -> Site de la mission)
MATCH (orig:Antenne)<-[:RATTACHE_A]-(b:Benevole)-[:INSCRIT_A]->(m:Mission)-[:ORGANISEE_PAR]->(dest:Antenne)
WHERE orig <> dest
RETURN orig.nom AS antenne_origine, dest.nom AS site_mission,
       COUNT(*) AS nb_deplacements, COUNT(DISTINCT b) AS nb_benevoles_mobiles
ORDER BY nb_deplacements DESC;

// 3. Visualisation graphique du reseau de Bertrand Sarah (19045) dans Neo4j Browser
MATCH p = (b:Benevole {id: 19045})-[:INSCRIT_A]->(m:Mission)-[:ORGANISEE_PAR]->(a:Antenne)
RETURN p LIMIT 25;
