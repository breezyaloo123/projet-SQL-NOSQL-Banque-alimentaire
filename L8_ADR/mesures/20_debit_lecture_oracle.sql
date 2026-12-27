-- ADR-02 : débit de lecture des places restantes d'une mission côté Oracle (une session)
SET SERVEROUTPUT ON FEEDBACK OFF
DECLARE
  t0 NUMBER; v NUMBER; n CONSTANT NUMBER := 20000;
BEGIN
  t0 := DBMS_UTILITY.GET_TIME;
  FOR i IN 1..n LOOP
    SELECT m.capacite - NVL((SELECT SUM(nb_places) FROM inscription WHERE id_mission = m.id_mission AND statut = 'CONFIRMEE'), 0)
      INTO v FROM mission m WHERE m.id_mission = 127;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE(n || ' lectures en ' || ((DBMS_UTILITY.GET_TIME - t0) / 100) || ' s, soit ' || ROUND(n / ((DBMS_UTILITY.GET_TIME - t0) / 100)) || ' lectures par seconde');
END;
/
EXIT
