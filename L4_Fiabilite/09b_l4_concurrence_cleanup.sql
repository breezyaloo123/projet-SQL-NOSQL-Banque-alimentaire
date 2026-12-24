-- 09b_l4_concurrence_cleanup.sql (version definitive)
SET ECHO OFF FEEDBACK ON
DECLARE
  v_groupes SYS.ODCIVARCHAR2LIST;
BEGIN
  SELECT DISTINCT id_groupe
  BULK COLLECT INTO v_groupes
  FROM inscription
  WHERE id_mission IN (990010, 990011, 990012)
    AND id_groupe IS NOT NULL;

  DELETE FROM inscription WHERE id_mission IN (990010, 990011, 990012);

  IF v_groupes.COUNT > 0 THEN
    FORALL i IN 1 .. v_groupes.COUNT
      DELETE FROM groupe_inscription WHERE id_groupe = v_groupes(i);
  END IF;

  DELETE FROM mission WHERE id_mission IN (990010, 990011, 990012);
  COMMIT;
END;
/

-- Controle final : C7 doit rester egal a 40
SELECT COUNT(*) AS c7_missions_sur_reservation
FROM (
  SELECT m.id_mission
  FROM mission m
  JOIN inscription i ON i.id_mission = m.id_mission
  WHERE i.statut = 'CONFIRMEE'
  GROUP BY m.id_mission, m.capacite
  HAVING SUM(i.nb_places) > m.capacite
);