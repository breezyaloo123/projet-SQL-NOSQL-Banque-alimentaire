-- L7 - Exports pour Redis (places restantes) et Neo4j (graphe bénévoles-missions)
SET PAGESIZE 0 LINESIZE 300 TRIMSPOOL ON FEEDBACK OFF HEADING OFF TERMOUT OFF
-- Redis : commandes SET prêtes à charger (une par mission : capacité moins places confirmées)
SPOOL /tmp/projet/resultats/redis_places.txt
SELECT 'SET places:' || m.id_mission || ' ' || (m.capacite - NVL(s.p, 0))
FROM mission m LEFT JOIN (SELECT id_mission, SUM(nb_places) p FROM inscription WHERE statut = 'CONFIRMEE' GROUP BY id_mission) s ON s.id_mission = m.id_mission;
SPOOL OFF
SET MARKUP CSV ON QUOTE OFF
SET HEADING ON PAGESIZE 0
SPOOL /tmp/projet/resultats/n_benevoles.csv
SELECT id_benevole AS id, id_antenne AS site FROM benevole;
SPOOL OFF
SPOOL /tmp/projet/resultats/n_missions.csv
SELECT id_mission AS id, categorie, id_antenne AS site FROM mission;
SPOOL OFF
SPOOL /tmp/projet/resultats/n_inscriptions.csv
SELECT id_benevole AS benevole, id_mission AS mission FROM inscription WHERE statut = 'CONFIRMEE';
SPOOL OFF
EXIT
