SET SERVEROUTPUT ON LINESIZE 150
PROMPT --- La vue globale échoue tant qu'un site est en panne
SELECT COUNT(*) FROM v_inscription_globale;
PROMPT --- La procédure résiliente répond avec les sites disponibles
EXEC p_ca_resilient
PROMPT --- Pendant la panne, une inscription locale à Marseille continue de fonctionner
INSERT INTO inscription@lien_marseille
  SELECT 9000001, 1, id_mission, NULL, SYSDATE, 1, prix_unitaire, 'CONFIRMEE'
  FROM mission@lien_marseille WHERE id_mission = (SELECT MIN(id_mission) FROM mission@lien_marseille);
COMMIT;
SELECT COUNT(*) AS inscription_marseille_pendant_panne FROM inscription@lien_marseille WHERE id_inscription = 9000001;
PROMPT --- Opération groupée Marseille + Toulon pendant la panne : refusée en entier
INSERT INTO inscription@lien_marseille
  SELECT 9000002, 1, id_mission, 'G99999', SYSDATE, 1, prix_unitaire, 'CONFIRMEE'
  FROM mission@lien_marseille WHERE id_mission = (SELECT MIN(id_mission) FROM mission@lien_marseille);
INSERT INTO inscription@lien_toulon
  SELECT 9000003, 1, id_mission, 'G99999', SYSDATE, 1, prix_unitaire, 'CONFIRMEE'
  FROM mission@lien_toulon WHERE id_mission = (SELECT MIN(id_mission) FROM mission@lien_toulon);
ROLLBACK;
SELECT COUNT(*) AS ligne_groupe_marseille_restante FROM inscription@lien_marseille WHERE id_inscription = 9000002;
EXIT
