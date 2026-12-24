-- L6 / ADR-01 - Coût de la fragmentation : même question en base centrale puis sur les fragments
SET TIMING ON LINESIZE 150 FEEDBACK OFF SERVEROUTPUT OFF
PROMPT === M1 : chiffre d'affaires par site, base CENTRALE (1re exécution puis 2e)
SELECT a.nom, SUM(i.montant) ca FROM inscription i JOIN mission m ON m.id_mission = i.id_mission JOIN antenne a ON a.id_antenne = m.id_antenne WHERE i.statut='CONFIRMEE' GROUP BY a.nom ORDER BY 1;
SELECT a.nom, SUM(i.montant) ca FROM inscription i JOIN mission m ON m.id_mission = i.id_mission JOIN antenne a ON a.id_antenne = m.id_antenne WHERE i.statut='CONFIRMEE' GROUP BY a.nom ORDER BY 1;
PROMPT === M1 : même résultat, sur les FRAGMENTS par la vue globale (liens)
SELECT site, SUM(montant) ca FROM v_inscription_globale WHERE statut='CONFIRMEE' GROUP BY site ORDER BY 1;
SELECT site, SUM(montant) ca FROM v_inscription_globale WHERE statut='CONFIRMEE' GROUP BY site ORDER BY 1;
PROMPT === M2 : une requête LOCALE à un site (historique d'une mission de Marseille), lien vers le fragment
SELECT COUNT(*) FROM inscription@lien_marseille WHERE id_mission = (SELECT MIN(id_mission) FROM mission@lien_marseille);
SELECT COUNT(*) FROM inscription@lien_marseille WHERE id_mission = (SELECT MIN(id_mission) FROM mission@lien_marseille);
PROMPT === M3 : jointure distribuée avec les bénévoles du siège (inscriptions de bénévoles de Toulon sur les 3 sites)
SELECT g.site, COUNT(*) nb FROM v_inscription_globale g JOIN benevole b ON b.id_benevole = g.id_benevole WHERE b.id_antenne = 3 GROUP BY g.site ORDER BY 1;
SELECT g.site, COUNT(*) nb FROM v_inscription_globale g JOIN benevole b ON b.id_benevole = g.id_benevole WHERE b.id_antenne = 3 GROUP BY g.site ORDER BY 1;
PROMPT === Part des inscriptions valides faites hors du site de rattachement du bénévole
SELECT ROUND(100 * SUM(CASE WHEN b.id_antenne <> m.id_antenne THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_hors_site, COUNT(*) AS inscriptions
FROM inscription i JOIN benevole b ON b.id_benevole = i.id_benevole JOIN mission m ON m.id_mission = i.id_mission;
EXIT
