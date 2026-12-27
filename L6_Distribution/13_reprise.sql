SET SERVEROUTPUT ON LINESIZE 150
PROMPT --- Après la reprise : les 3 sites répondent
EXEC p_ca_resilient
SELECT COUNT(*) AS inscriptions_globales FROM v_inscription_globale;
PROMPT --- L'inscription faite à Marseille pendant la panne est bien là
SELECT COUNT(*) AS inscription_9000001 FROM inscription@lien_marseille WHERE id_inscription = 9000001;
PROMPT --- Opération groupée Marseille + Toulon (validation en deux phases) : acceptée quand tout répond
INSERT INTO inscription@lien_marseille
  SELECT 9000002, 1, id_mission, 'G99999', SYSDATE, 1, prix_unitaire, 'CONFIRMEE'
  FROM mission@lien_marseille WHERE id_mission = (SELECT MIN(id_mission) FROM mission@lien_marseille);
INSERT INTO inscription@lien_toulon
  SELECT 9000003, 1, id_mission, 'G99999', SYSDATE, 1, prix_unitaire, 'CONFIRMEE'
  FROM mission@lien_toulon WHERE id_mission = (SELECT MIN(id_mission) FROM mission@lien_toulon);
COMMIT;
SELECT site, COUNT(*) AS nb FROM v_inscription_globale WHERE id_inscription >= 9000000 GROUP BY site ORDER BY 1;
PROMPT --- Nettoyage des lignes de test
DELETE FROM inscription@lien_marseille WHERE id_inscription >= 9000000;
DELETE FROM inscription@lien_toulon WHERE id_inscription >= 9000000;
COMMIT;
SELECT COUNT(*) AS inscriptions_globales FROM v_inscription_globale;
EXIT
