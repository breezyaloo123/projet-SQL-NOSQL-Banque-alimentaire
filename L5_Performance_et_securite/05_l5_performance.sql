-- =====================================================================
-- 05_l5_performance.sql  (utilisateur BANQUE, PDB FREEPDB1)
-- Livrable L5 : Plans avant/apres optimisation (R1, R2, R3),
--               indexation M2-2, vue materialisee (Query Rewrite),
--               partitionnement trimestriel (demonstration complementaire).
-- Executer dans SQL Developer avec F5 (Executer comme script).
-- Rejouable : nettoie les index, la MV et INSCRIPTION_PART au depart.
-- =====================================================================

SET SERVEROUTPUT OFF
SET LINESIZE 160 PAGESIZE 200
SET FEEDBACK ON

-- ---------------------------------------------------------------------
-- 0. Remise a zero idempotente + statistiques a jour (etat initial L1)
-- ---------------------------------------------------------------------
BEGIN
    FOR idx IN (
        SELECT index_name
        FROM user_indexes
        WHERE index_name IN (
            'IX_BENEVOLE_NOM',
            'IX_BENEVOLE_UPPER_NOM_PRENOM',
            'IX_INSC_BENEVOLE_STATUT_MTN',
            'IX_INSC_DATE_STATUT_MTN',
            'IX_INSC_MISSION_STATUT_COV',
            'BX_INSC_PART_STATUT'
        )
    ) LOOP
        EXECUTE IMMEDIATE 'DROP INDEX ' || idx.index_name;
    END LOOP;

    FOR mv IN (
        SELECT mview_name FROM user_mviews WHERE mview_name = 'MV_CA_SITE_CATEG_MOIS'
    ) LOOP
        EXECUTE IMMEDIATE 'DROP MATERIALIZED VIEW ' || mv.mview_name;
    END LOOP;

    FOR t IN (
        SELECT table_name FROM user_tables WHERE table_name = 'INSCRIPTION_PART'
    ) LOOP
        EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' PURGE';
    END LOOP;
END;
/

BEGIN
    DBMS_STATS.GATHER_SCHEMA_STATS(
        ownname          => USER,
        estimate_percent => DBMS_STATS.AUTO_SAMPLE_SIZE,
        cascade          => TRUE
    );
END;
/

-- =====================================================================
-- REQUETE 1 (R1) : Historique confirme des benevoles "MARTIN Lucas"
-- Selectivite : 15 benevoles / 21 263 (0,07 %) ; 211 inscriptions / 350 872 (0,06 %)
-- =====================================================================

-- R1.AVANT : aucun index sur NOM/PRENOM ni sur la FK INSCRIPTION.id_benevole
SELECT /*+ GATHER_PLAN_STATISTICS */ /* R1_AVANT */
       b.id_benevole,
       b.nom,
       b.prenom,
       COUNT(i.id_inscription) AS nb_confirmees,
       SUM(i.montant)          AS total_montant
FROM benevole b
JOIN inscription i ON i.id_benevole = b.id_benevole
WHERE UPPER(b.nom) = 'MARTIN'
  AND b.prenom     = 'Lucas'
  AND i.statut     = 'CONFIRMEE'
GROUP BY b.id_benevole, b.nom, b.prenom
ORDER BY b.id_benevole;

SELECT PLAN_TABLE_OUTPUT
FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST -PREDICATE'));

-- Test pedagogique M2-2 (piege 1) : un index simple sur NOM ne sert pas
-- quand on ecrit UPPER(b.nom) = 'MARTIN'.
CREATE INDEX ix_benevole_nom ON benevole (nom);
BEGIN DBMS_STATS.GATHER_TABLE_STATS(USER, 'BENEVOLE', cascade => TRUE); END;
/

SELECT /*+ GATHER_PLAN_STATISTICS */ /* R1_PIEGES_NOM */
       COUNT(*) AS nb_trouves
FROM benevole b
WHERE UPPER(b.nom) = 'MARTIN' AND b.prenom = 'Lucas';

SELECT PLAN_TABLE_OUTPUT
FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST -PREDICATE'));

-- Test pedagogique M2-2 (piege 2) : prefixe connu vs joker en tete
SELECT /*+ GATHER_PLAN_STATISTICS */ /* R1_LIKE_PREFIX */
       COUNT(*) AS nb_mar_prefix
FROM benevole WHERE nom LIKE 'Mar%';
SELECT PLAN_TABLE_OUTPUT
FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST -PREDICATE'));

SELECT /*+ GATHER_PLAN_STATISTICS */ /* R1_LIKE_SUFFIX */
       COUNT(*) AS nb_tin_suffix
FROM benevole WHERE nom LIKE '%tin';
SELECT PLAN_TABLE_OUTPUT
FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST -PREDICATE'));

-- R1.OPTIMISATION : index sur expression composite + index couvrant FK
CREATE INDEX ix_benevole_upper_nom_prenom ON benevole (UPPER(nom), prenom);
CREATE INDEX ix_insc_benevole_statut_mtn  ON inscription (id_benevole, statut, montant);
BEGIN
    DBMS_STATS.GATHER_TABLE_STATS(USER, 'BENEVOLE', cascade => TRUE);
    DBMS_STATS.GATHER_TABLE_STATS(USER, 'INSCRIPTION', cascade => TRUE);
END;
/

-- R1.APRES : INDEX RANGE SCAN sur BENEVOLE + NESTED LOOPS + index couvrant INSCRIPTION
SELECT /*+ GATHER_PLAN_STATISTICS */ /* R1_APRES */
       b.id_benevole,
       b.nom,
       b.prenom,
       COUNT(i.id_inscription) AS nb_confirmees,
       SUM(i.montant)          AS total_montant
FROM benevole b
JOIN inscription i ON i.id_benevole = b.id_benevole
WHERE UPPER(b.nom) = 'MARTIN'
  AND b.prenom     = 'Lucas'
  AND i.statut     = 'CONFIRMEE'
GROUP BY b.id_benevole, b.nom, b.prenom
ORDER BY b.id_benevole;

SELECT PLAN_TABLE_OUTPUT
FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST -PREDICATE'));

-- Variante 100 % couvrante (sans COUNT(id_inscription) qui oblige a lire la table
-- INSCRIPTION si id_inscription n'est pas dans l'index) : COUNT(*) !
SELECT /*+ GATHER_PLAN_STATISTICS */ /* R1_APRES_COUVRANT */
       b.id_benevole,
       b.nom,
       b.prenom,
       COUNT(*)       AS nb_confirmees,
       SUM(i.montant) AS total_montant
FROM benevole b
JOIN inscription i ON i.id_benevole = b.id_benevole
WHERE UPPER(b.nom) = 'MARTIN'
  AND b.prenom     = 'Lucas'
  AND i.statut     = 'CONFIRMEE'
GROUP BY b.id_benevole, b.nom, b.prenom
ORDER BY b.id_benevole;

SELECT PLAN_TABLE_OUTPUT
FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST -PREDICATE'));

-- =====================================================================
-- REQUETE 2 (R2) : Pic de la collecte nationale (2026-11-15)
-- Selectivite : 7 956 lignes / 350 872 (2,27 %)
-- =====================================================================

-- R2.AVANT : ecriture non sargable (TRUNC) et aucun index sur date_inscription
SELECT /*+ GATHER_PLAN_STATISTICS */ /* R2_AVANT */
       statut,
       COUNT(*)     AS nb_inscriptions,
       SUM(montant) AS montant_total
FROM inscription
WHERE TRUNC(date_inscription) = DATE '2026-11-15'
GROUP BY statut
ORDER BY statut;

SELECT PLAN_TABLE_OUTPUT
FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST -PREDICATE'));

-- R2.OPTIMISATION : creation de l'index couvrant sur date_inscription
CREATE INDEX ix_insc_date_statut_mtn ON inscription (date_inscription, statut, montant);
BEGIN DBMS_STATS.GATHER_TABLE_STATS(USER, 'INSCRIPTION', cascade => TRUE); END;
/

-- R2.PIEGE : meme avec l'index, TRUNC(date_inscription) empeche le RANGE SCAN
SELECT /*+ GATHER_PLAN_STATISTICS */ /* R2_TRUNC_AVEC_INDEX */
       statut,
       COUNT(*)     AS nb_inscriptions,
       SUM(montant) AS montant_total
FROM inscription
WHERE TRUNC(date_inscription) = DATE '2026-11-15'
GROUP BY statut
ORDER BY statut;

SELECT PLAN_TABLE_OUTPUT
FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST -PREDICATE'));

-- R2.APRES : reecriture sargable par plage [2026-11-15, 2026-11-16[
-- Attendu : INDEX RANGE SCAN sur IX_INSC_DATE_STATUT_MTN (0 acces table)
SELECT /*+ GATHER_PLAN_STATISTICS */ /* R2_APRES */
       statut,
       COUNT(*)     AS nb_inscriptions,
       SUM(montant) AS montant_total
FROM inscription
WHERE date_inscription >= DATE '2026-11-15'
  AND date_inscription <  DATE '2026-11-16'
GROUP BY statut
ORDER BY statut;

SELECT PLAN_TABLE_OUTPUT
FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST -PREDICATE'));

-- =====================================================================
-- REQUETE 3 (R3) : Places et CA confirmes sur 10 missions (1000..1009)
-- Selectivite : 76 lignes valides / 350 872 (0,022 %) ; 67 CONFIRMEE
-- Utile aussi en L4 pour le controle anti sur-reservation (RG-13).
-- =====================================================================

-- R3.AVANT : aucun index sur la FK INSCRIPTION.id_mission
SELECT /*+ GATHER_PLAN_STATISTICS */ /* R3_AVANT */
       i.id_mission,
       COUNT(*)         AS nb_confirmees,
       SUM(i.nb_places) AS places_confirmees,
       SUM(i.montant)   AS ca_confirme
FROM inscription i
WHERE i.id_mission BETWEEN 1000 AND 1009
  AND i.statut = 'CONFIRMEE'
GROUP BY i.id_mission
ORDER BY i.id_mission;

SELECT PLAN_TABLE_OUTPUT
FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST -PREDICATE'));

-- R3.OPTIMISATION : index couvrant sur (id_mission, statut, nb_places, montant)
CREATE INDEX ix_insc_mission_statut_cov
    ON inscription (id_mission, statut, nb_places, montant);
BEGIN DBMS_STATS.GATHER_TABLE_STATS(USER, 'INSCRIPTION', cascade => TRUE); END;
/

-- R3.APRES : INDEX RANGE SCAN seul (aucun TABLE ACCESS BY INDEX ROWID)
SELECT /*+ GATHER_PLAN_STATISTICS */ /* R3_APRES */
       i.id_mission,
       COUNT(*)         AS nb_confirmees,
       SUM(i.nb_places) AS places_confirmees,
       SUM(i.montant)   AS ca_confirme
FROM inscription i
WHERE i.id_mission BETWEEN 1000 AND 1009
  AND i.statut = 'CONFIRMEE'
GROUP BY i.id_mission
ORDER BY i.id_mission;

SELECT PLAN_TABLE_OUTPUT
FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST -PREDICATE'));

-- Verification de la structure des index (M2-2 : BLEVEL, LEAF_BLOCKS, CF)
SELECT index_name,
       table_name,
       index_type,
       blevel,
       leaf_blocks,
       distinct_keys,
       clustering_factor
FROM user_indexes
WHERE table_name IN ('BENEVOLE', 'INSCRIPTION')
ORDER BY table_name, index_name;

-- =====================================================================
-- VUE MATERIALISEE (livrable principal) : MV_CA_SITE_CATEG_MOIS
-- Pre-calcul : 3 sites x 4 categories x 26 mois = 312 lignes (vs 323 496)
-- =====================================================================

-- MV.AVANT : requete analytique multi-jointures (avant creation de la MV)
SELECT /*+ GATHER_PLAN_STATISTICS */ /* MV_AVANT */
       a.id_antenne,
       a.nom                        AS site,
       m.categorie,
       TRUNC(i.date_inscription,'MM') AS mois,
       SUM(i.montant)               AS ca_confirme,
       SUM(i.nb_places)             AS places_confirmees,
       COUNT(*)                     AS nb_inscriptions
FROM inscription i
JOIN mission m ON m.id_mission = i.id_mission
JOIN antenne a ON a.id_antenne = m.id_antenne
WHERE i.statut = 'CONFIRMEE'
GROUP BY a.id_antenne, a.nom, m.categorie, TRUNC(i.date_inscription,'MM')
ORDER BY a.id_antenne, m.categorie, mois;

SELECT PLAN_TABLE_OUTPUT
FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST -PREDICATE'));

-- Creation de la vue materialisee avec Query Rewrite
CREATE MATERIALIZED VIEW mv_ca_site_categ_mois
BUILD IMMEDIATE
REFRESH COMPLETE ON DEMAND
ENABLE QUERY REWRITE
AS
SELECT a.id_antenne,
       a.nom                          AS site,
       m.categorie,
       TRUNC(i.date_inscription,'MM') AS mois,
       SUM(i.montant)                 AS ca_confirme,
       SUM(i.nb_places)               AS places_confirmees,
       COUNT(*)                       AS nb_inscriptions
FROM inscription i
JOIN mission m ON m.id_mission = i.id_mission
JOIN antenne a ON a.id_antenne = m.id_antenne
WHERE i.statut = 'CONFIRMEE'
GROUP BY a.id_antenne, a.nom, m.categorie, TRUNC(i.date_inscription,'MM');

BEGIN DBMS_STATS.GATHER_TABLE_STATS(USER, 'MV_CA_SITE_CATEG_MOIS'); END;
/

-- MV.APRES : meme requete d'aggregation par site (reecrite vers la MV !)
SELECT /*+ GATHER_PLAN_STATISTICS */ /* MV_REWRITE_C5 */
       a.id_antenne,
       a.nom          AS site,
       SUM(i.montant) AS ca_confirme
FROM inscription i
JOIN mission m ON m.id_mission = i.id_mission
JOIN antenne a ON a.id_antenne = m.id_antenne
WHERE i.statut = 'CONFIRMEE'
GROUP BY a.id_antenne, a.nom
ORDER BY a.id_antenne;

SELECT PLAN_TABLE_OUTPUT
FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST -PREDICATE'));

-- Verification de coherence C5 et C9 directement depuis la MV
SELECT COUNT(*) AS nb_lignes_mv FROM mv_ca_site_categ_mois;

SELECT site, SUM(ca_confirme) AS ca_verif_c5
FROM mv_ca_site_categ_mois
GROUP BY site
ORDER BY site;

SELECT categorie, SUM(places_confirmees) AS places_verif_c9
FROM mv_ca_site_categ_mois
GROUP BY categorie
ORDER BY places_verif_c9 DESC;

-- Commande d'actualisation apres ajout de nouvelles inscriptions (L4) :
-- EXEC DBMS_MVIEW.REFRESH('MV_CA_SITE_CATEG_MOIS', 'C');

-- =====================================================================
-- PARTITIONNEMENT (demonstration complementaire) : INSCRIPTION_PART
-- RANGE + INTERVAL trimestriel -> 9 partitions (P_AVANT_2025 + 2025_T1..2026_T4)
-- + index bitmap local sur STATUT (analytique uniquement, pas OLTP)
-- =====================================================================
CREATE TABLE inscription_part
PARTITION BY RANGE (date_inscription)
INTERVAL (NUMTOYMINTERVAL(3, 'MONTH'))
  (PARTITION p_avant_2025 VALUES LESS THAN (DATE '2025-01-01'))
AS
SELECT * FROM inscription;

BEGIN DBMS_STATS.GATHER_TABLE_STATS(USER, 'INSCRIPTION_PART'); END;
/

SELECT partition_name, high_value, num_rows
FROM user_tab_partitions
WHERE table_name = 'INSCRIPTION_PART'
ORDER BY partition_position;

-- Elagage de partitions : trimestre de la collecte nationale (2026-T4 = 29 752 lignes, 8,48 %)
SELECT /*+ GATHER_PLAN_STATISTICS */ /* PART_2026_T4 */
       COUNT(*)     AS nb_lignes_t4,
       SUM(CASE WHEN statut = 'CONFIRMEE' THEN montant ELSE 0 END) AS ca_confirme_t4
FROM inscription_part
WHERE date_inscription >= DATE '2026-10-01'
  AND date_inscription <  DATE '2027-01-01';

SELECT PLAN_TABLE_OUTPUT
FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST -PREDICATE'));

-- Comparaison sans partitionnement ni filtre d'index couvrant (table non partitionnee)
SELECT /*+ GATHER_PLAN_STATISTICS FULL(inscription) */ /* NOPART_2026_T4 */
       COUNT(*)     AS nb_lignes_t4,
       SUM(CASE WHEN statut = 'CONFIRMEE' THEN montant ELSE 0 END) AS ca_confirme_t4
FROM inscription
WHERE date_inscription >= DATE '2026-10-01'
  AND date_inscription <  DATE '2027-01-01';

SELECT PLAN_TABLE_OUTPUT
FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST -PREDICATE'));

-- Index bitmap local sur faible cardinalite (2 valeurs : CONFIRMEE / ANNULEE)
CREATE BITMAP INDEX bx_insc_part_statut ON inscription_part (statut) LOCAL;
BEGIN DBMS_STATS.GATHER_TABLE_STATS(USER, 'INSCRIPTION_PART', cascade => TRUE); END;
/

SELECT /*+ GATHER_PLAN_STATISTICS */ /* BITMAP_ANNULEE */
       COUNT(*) AS nb_annulees
FROM inscription_part
WHERE statut = 'ANNULEE';

SELECT PLAN_TABLE_OUTPUT
FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST -PREDICATE'));

-- Rappel : supprimer ix_benevole_nom (redondant avec ix_benevole_upper_nom_prenom)
-- si vous mesurez ensuite le cout en ecriture en L4.
DROP INDEX ix_benevole_nom;

PROMPT L5 Performance termine.
EXIT