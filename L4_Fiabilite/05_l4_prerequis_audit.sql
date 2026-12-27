-- =====================================================================
-- 05_l4_prerequis_audit.sql  (utilisateur BANQUE)        Livrable L4
-- Cree la table JOURNAL_AUDIT et les sequences initialisees apres L2.
-- Rejouable (supprime et recree les objets L4 prerequis).
-- Note : retirez EXIT en fin de fichier si execute depuis un IDE.
-- =====================================================================
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
SET ECHO OFF FEEDBACK ON SERVEROUTPUT ON

-- ---------------------------------------------------------------------
-- 1. Table JOURNAL_AUDIT (aucune donnee nominative, cle technique seule)
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS journal_audit PURGE;

CREATE TABLE journal_audit (
  id_audit           NUMBER(12)     CONSTRAINT pk_journal_audit  PRIMARY KEY,
  nom_table          VARCHAR2(30)   CONSTRAINT nn_audit_table    NOT NULL,
  operation          VARCHAR2(10)   CONSTRAINT nn_audit_op       NOT NULL,
  cle_ligne          VARCHAR2(60)   CONSTRAINT nn_audit_cle      NOT NULL,
  utilisateur_oracle VARCHAR2(128)  CONSTRAINT nn_audit_user_ora NOT NULL,
  utilisateur_os     VARCHAR2(128),
  machine_cliente    VARCHAR2(128),
  id_session         VARCHAR2(30),
  date_operation     TIMESTAMP(6)   DEFAULT SYSTIMESTAMP
                                    CONSTRAINT nn_audit_date     NOT NULL,
  anciennes_valeurs  VARCHAR2(4000),
  nouvelles_valeurs  VARCHAR2(4000),
  CONSTRAINT ck_audit_op CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE'))
);

-- ---------------------------------------------------------------------
-- 2. Sequences initialisees dynamiquement au-dessus des donnees L2
-- ---------------------------------------------------------------------
DECLARE
  v_max_insc   NUMBER;
  v_max_groupe NUMBER;

  PROCEDURE drop_seq_if_exists(p_nom IN VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE 'DROP SEQUENCE ' || p_nom;
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE != -2289 THEN RAISE; END IF; -- ORA-02289 : sequence absente
  END;
BEGIN
  drop_seq_if_exists('seq_inscription');
  drop_seq_if_exists('seq_groupe');
  drop_seq_if_exists('seq_audit');

  -- Prend le MAX sur INSCRIPTION et INSCRIPTION_REJET pour eviter tout conflit d'ID
  SELECT GREATEST(
           (SELECT NVL(MAX(id_inscription), 0) FROM inscription),
           (SELECT NVL(MAX(id_inscription), 0) FROM inscription_rejet)
         ) + 1
  INTO v_max_insc
  FROM dual;

  SELECT NVL(MAX(TO_NUMBER(SUBSTR(id_groupe, 2))), 0) + 1
  INTO v_max_groupe
  FROM groupe_inscription
  WHERE REGEXP_LIKE(id_groupe, '^G[0-9]{5}$');

  IF v_max_groupe > 99999 THEN
    RAISE_APPLICATION_ERROR(-20014, 'Plage G00001..G99999 saturee.');
  END IF;

  EXECUTE IMMEDIATE
    'CREATE SEQUENCE seq_inscription START WITH ' || v_max_insc || ' INCREMENT BY 1 CACHE 20 NOCYCLE';
  EXECUTE IMMEDIATE
    'CREATE SEQUENCE seq_groupe START WITH ' || v_max_groupe || ' INCREMENT BY 1 NOCACHE NOCYCLE';
  EXECUTE IMMEDIATE
    'CREATE SEQUENCE seq_audit START WITH 1 INCREMENT BY 1 CACHE 20 NOCYCLE';

  DBMS_OUTPUT.PUT_LINE('seq_inscription initialisee a : ' || v_max_insc);
  DBMS_OUTPUT.PUT_LINE('seq_groupe initialisee a      : ' || v_max_groupe
                       || ' (prochain id : G' || LPAD(TO_CHAR(v_max_groupe), 5, '0') || ')');
END;
/

PROMPT Prerequis L4 (JOURNAL_AUDIT et sequences) crees.
EXIT