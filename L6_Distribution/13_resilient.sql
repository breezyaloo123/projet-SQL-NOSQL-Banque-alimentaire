-- L6 - Procédure du siège qui interroge chaque site séparément : un site en panne ne bloque pas les autres
SET SERVEROUTPUT ON
CREATE OR REPLACE PROCEDURE p_ca_resilient AS
  v_ca NUMBER; v_total NUMBER := 0; v_indispo VARCHAR2(200);
BEGIN
  FOR s IN (SELECT 'marseille' n FROM dual UNION ALL SELECT 'toulon' FROM dual UNION ALL SELECT 'avignon' FROM dual) LOOP
    BEGIN
      EXECUTE IMMEDIATE 'SELECT SUM(montant) FROM inscription@lien_' || s.n || ' WHERE statut = ''CONFIRMEE''' INTO v_ca;
      DBMS_OUTPUT.PUT_LINE(RPAD(s.n, 10) || ' : ' || v_ca);
      v_total := v_total + v_ca;
    EXCEPTION WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE(RPAD(s.n, 10) || ' : INDISPONIBLE (' || SUBSTR(SQLERRM, 1, 60) || ')');
      v_indispo := v_indispo || ' ' || s.n;
    END;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('TOTAL ' || CASE WHEN v_indispo IS NULL THEN '(complet)' ELSE 'PARTIEL, sites absents :' || v_indispo END || ' : ' || v_total);
END;
/
SHOW ERRORS
EXIT
