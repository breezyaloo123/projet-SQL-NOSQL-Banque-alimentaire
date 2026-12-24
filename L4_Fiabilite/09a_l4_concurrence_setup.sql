-- =====================================================================
-- 09a_l4_concurrence_setup.sql  (utilisateur BANQUE)      Livrable L4
-- Cree 3 missions de test dediees a la demo de concurrence 2 sessions.
-- =====================================================================
SET ECHO OFF FEEDBACK ON
DELETE FROM inscription WHERE id_mission IN (990010, 990011, 990012);
DELETE FROM mission WHERE id_mission IN (990010, 990011, 990012);

-- 990010 : 1 seule place disponible (Marseille) -> cible de la competition
INSERT INTO mission VALUES (990010, 'DEMO Concurrence Marseille', 'collecte',     TRUNC(SYSDATE) + 30, 60, 1, 10.00, 2);
INSERT INTO mission VALUES (990011, 'DEMO Concurrence Toulon',    'distribution', TRUNC(SYSDATE) + 30, 60, 2, 15.00, 3);
INSERT INTO mission VALUES (990012, 'DEMO Concurrence Avignon',   'tri',          TRUNC(SYSDATE) + 30, 60, 2, 20.00, 4);
COMMIT;
PROMPT Missions de test 990010..990012 pretes.