-- ADR-02 : débit de la réservation d'une place côté Oracle (verrou de la mission, contrôle, insertion, validation), une seule session
SET SERVEROUTPUT ON FEEDBACK OFF
DECLARE
  t0 NUMBER; v_cap NUMBER; v_pris NUMBER; n CONSTANT NUMBER := 900;
BEGIN
  INSERT INTO mission VALUES (900009,'Test débit','tri',SYSDATE+30,60,999,10,2);
  COMMIT;
  t0 := DBMS_UTILITY.GET_TIME;
  FOR i IN 1..n LOOP
    SELECT capacite INTO v_cap FROM mission WHERE id_mission = 900009 FOR UPDATE;
    SELECT NVL(SUM(nb_places),0) INTO v_pris FROM inscription WHERE id_mission = 900009 AND statut = 'CONFIRMEE';
    IF v_pris + 1 <= v_cap THEN
      INSERT INTO inscription (id_inscription, id_benevole, id_mission, date_inscription, nb_places, montant, statut)
      VALUES (seq_inscription.NEXTVAL, 1, 900009, SYSDATE, 1, 10, 'CONFIRMEE');
    END IF;
    COMMIT;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE(n || ' réservations en ' || ((DBMS_UTILITY.GET_TIME - t0) / 100) || ' s, soit ' || ROUND(n / ((DBMS_UTILITY.GET_TIME - t0) / 100)) || ' réservations par seconde');
  DELETE FROM inscription WHERE id_mission = 900009;
  DELETE FROM mission WHERE id_mission = 900009;
  COMMIT;
END;
/
EXIT
