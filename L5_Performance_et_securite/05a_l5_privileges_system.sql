-- ============================================================================
-- Projet Data Storage Systems (SQL & NoSQL) - Groupe 06 : Banque alimentaire
-- Livrable L5 (prerequis SYSTEM) : Privileges necessaires a 05_l5_performance.sql
-- A executer en tant que SYSTEM sur FREEPDB1 (connexion BDD-system)
-- Rejouable.
-- ============================================================================
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
SET ECHO OFF FEEDBACK ON

GRANT CREATE MATERIALIZED VIEW, QUERY REWRITE TO banque;
-- Lecture des plans reels (DBMS_XPLAN.DISPLAY_CURSOR) : V$SESSION, V$SQL, V$SQL_PLAN_STATISTICS_ALL
GRANT SELECT_CATALOG_ROLE TO banque;

SELECT grantee, privilege
FROM dba_sys_privs
WHERE grantee = 'BANQUE'
  AND privilege IN ('CREATE MATERIALIZED VIEW', 'QUERY REWRITE')
ORDER BY privilege;