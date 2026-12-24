-- L6 - Siège (BANQUE) : liens vers les 3 sites et vues globales
SET FEEDBACK ON LINESIZE 150
DROP DATABASE LINK IF EXISTS lien_marseille;
DROP DATABASE LINK IF EXISTS lien_toulon;
DROP DATABASE LINK IF EXISTS lien_avignon;
CREATE DATABASE LINK lien_marseille CONNECT TO site_marseille IDENTIFIED BY site_marseille USING 'localhost:1521/FREEPDB1';
CREATE DATABASE LINK lien_toulon    CONNECT TO site_toulon    IDENTIFIED BY site_toulon    USING 'localhost:1521/FREEPDB1';
CREATE DATABASE LINK lien_avignon   CONNECT TO site_avignon   IDENTIFIED BY site_avignon   USING 'localhost:1521/FREEPDB1';

CREATE OR REPLACE VIEW v_mission_globale AS
  SELECT 'Marseille' AS site, m.* FROM mission@lien_marseille m
  UNION ALL SELECT 'Toulon',  m.* FROM mission@lien_toulon m
  UNION ALL SELECT 'Avignon', m.* FROM mission@lien_avignon m;
CREATE OR REPLACE VIEW v_inscription_globale AS
  SELECT 'Marseille' AS site, i.* FROM inscription@lien_marseille i
  UNION ALL SELECT 'Toulon',  i.* FROM inscription@lien_toulon i
  UNION ALL SELECT 'Avignon', i.* FROM inscription@lien_avignon i;

PROMPT === Vérification : les vues globales retrouvent exactement les tables centrales ===
SELECT (SELECT COUNT(*) FROM v_mission_globale)     AS missions_globales,
       (SELECT COUNT(*) FROM mission)               AS missions_centrales,
       (SELECT COUNT(*) FROM v_inscription_globale) AS inscriptions_globales,
       (SELECT COUNT(*) FROM inscription)           AS inscriptions_centrales FROM dual;
PROMPT === Chiffre d'affaires par site, calculé sur les fragments (comparer à C5, sur les inscriptions valides confirmées) ===
SELECT site, SUM(montant) AS ca FROM v_inscription_globale WHERE statut = 'CONFIRMEE' GROUP BY site ORDER BY site;
PROMPT === Jointure distribuée : places confirmées par site de mission, bénévole local du siège ===
SELECT a.nom AS site_rattachement_benevole, g.site AS site_mission, COUNT(*) AS nb
FROM v_inscription_globale g JOIN benevole b ON b.id_benevole = g.id_benevole JOIN antenne a ON a.id_antenne = b.id_antenne
WHERE g.statut = 'CONFIRMEE' GROUP BY a.nom, g.site ORDER BY 1, 2;
EXIT
