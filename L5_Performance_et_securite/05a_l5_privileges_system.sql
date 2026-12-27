-- ============================================================================
-- Projet Data Storage Systems (SQL & NoSQL) - Groupe 06 : Banque alimentaire
-- Livrable L5 (prerequis SYSTEM) : Privileges necessaires a 05_l5_performance.sql
-- A executer en tant que SYSTEM sur FREEPDB1 (connexion BDD-system)
-- Rejouable.
-- Note : si le groupe unifie ses scripts sur BANQUE au lieu de CLUB,
-- remplacer "club" par "banque".
-- ============================================================================
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
SET ECHO OFF FEEDBACK ON

GRANT CREATE MATERIALIZED VIEW, QUERY REWRITE TO club;

SELECT grantee, privilege
FROM dba_sys_privs
WHERE grantee = 'CLUB'
  AND privilege IN ('CREATE MATERIALIZED VIEW', 'QUERY REWRITE')
ORDER BY privilege;