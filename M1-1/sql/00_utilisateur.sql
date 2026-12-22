-- =====================================================================
-- 00_utilisateur.sql  (exécuté en tant que SYSTEM, dans la PDB FREEPDB1)
-- Crée l'utilisateur dédié BANQUE (schéma du projet, groupe 06).
-- Pourquoi un utilisateur à part : le schéma CLUB du kit contient déjà une
-- table ANTENNE (ateliers du cours) que le projet ne doit pas écraser.
-- Rejouable.
-- =====================================================================
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
SET ECHO OFF FEEDBACK ON

-- L'utilisateur est créé une seule fois ; s'il existe déjà (ORA-01920) on le garde.
-- Le schéma est vidé par 01_creation.sql, ce qui rend l'ensemble rejouable.
BEGIN
  EXECUTE IMMEDIATE 'CREATE USER banque IDENTIFIED BY banque DEFAULT TABLESPACE users QUOTA UNLIMITED ON users';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE != -1920 THEN RAISE; END IF;   -- -1920 : l'utilisateur existe déjà
END;
/

GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE,
      CREATE PROCEDURE, CREATE TRIGGER, CREATE TYPE, CREATE SYNONYM,
      CREATE MATERIALIZED VIEW, CREATE DATABASE LINK, CREATE ROLE
  TO banque;
-- Les droits sur DBMS_RLS (sécurité par ligne, L5) seront donnés en L5 par SYS :
--   GRANT EXECUTE ON dbms_rls TO banque;

PROMPT Utilisateur BANQUE créé.
EXIT
