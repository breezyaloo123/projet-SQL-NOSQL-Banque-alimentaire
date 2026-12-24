-- =====================================================================
-- 09b_l4_concurrence_cleanup.sql  (utilisateur BANQUE)    Livrable L4
-- Supprime les missions et groupes crees par le test de concurrence
-- et re-verifie que C7 vaut toujours 40.
-- =====================================================================
SET ECHO OFF FEEDBACK ON
DELETE FROM groupe_inscription
WHERE id_groupe IN (
  SELECT DISTINCT id_groupe FROM inscription
  WHERE id_mission IN (990010, 990011, 990012) AND id_groupe IS NOT NULL
);
-- Note : si FK_INSC_GROUPE bloque, supprimer d'abord INSCRIPTION en memorisant les id_groupe :