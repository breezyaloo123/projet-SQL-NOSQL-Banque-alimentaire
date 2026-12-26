-- =====================================================================
-- 06_l5_securite.sql  (PDB FREEPDB1)
-- Livrable L5 : RBAC, vues de restriction (minimisation RGPD),
--               VPD (DBMS_RLS), Data Redaction (DBMS_REDACT),
--               Audit unifie (UNIFIED_AUDIT_TRAIL), et preuves par compte.
-- Chaque bloc indique la connexion SQL Developer a utiliser.
-- Rejouable : @S0 supprime proprement les objets des essais precedents.
-- =====================================================================

-- @S0 Remise a zero idempotente
-- connexion: system/oracle (FREEPDB1)
BEGIN
    FOR p IN (
        SELECT object_name, policy_name
        FROM dba_policies
        WHERE object_owner = 'BANQUE'
          AND object_name IN ('BENEVOLE', 'MISSION', 'INSCRIPTION')
    ) LOOP
        DBMS_RLS.DROP_POLICY('BANQUE', p.object_name, p.policy_name);
    END LOOP;

    FOR p IN (
        SELECT object_name, policy_name
        FROM redaction_policies
        WHERE object_owner = 'BANQUE'
    ) LOOP
        DBMS_REDACT.DROP_POLICY('BANQUE', p.object_name, p.policy_name);
    END LOOP;

    FOR p IN (
        SELECT DISTINCT policy_name
        FROM audit_unified_enabled_policies
        WHERE policy_name = 'POL_AUDIT_BANQUE_BENEVOLE'
    ) LOOP
        EXECUTE IMMEDIATE 'NOAUDIT POLICY POL_AUDIT_BANQUE_BENEVOLE';
    END LOOP;

    FOR p IN (
        SELECT DISTINCT policy_name
        FROM audit_unified_policies
        WHERE policy_name = 'POL_AUDIT_BANQUE_BENEVOLE'
    ) LOOP
        EXECUTE IMMEDIATE 'DROP AUDIT POLICY POL_AUDIT_BANQUE_BENEVOLE';
    END LOOP;

    FOR u IN (
        SELECT username
        FROM dba_users
        WHERE username IN (
            'CONSULT_ANTENNE', 'COMPTABLE_BANQUE',
            'COORD_MARSEILLE', 'COORD_TOULON', 'COORD_AVIGNON',
            'DPO_BANQUE'
        )
    ) LOOP
        EXECUTE IMMEDIATE 'DROP USER ' || u.username || ' CASCADE';
    END LOOP;

    FOR r IN (
        SELECT role
        FROM dba_roles
        WHERE role IN (
            'ROLE_CONSULT_ANTENNE', 'ROLE_COMPTABLE',
            'ROLE_COORD_SITE', 'ROLE_DPO'
        )
    ) LOOP
        EXECUTE IMMEDIATE 'DROP ROLE ' || r.role;
    END LOOP;
END;
/

-- @S1 Creation des vues de restriction (minimisation RGPD)
-- connexion: banque/banque (FREEPDB1)
CREATE OR REPLACE VIEW v_benevoles_consult AS
SELECT id_benevole, nom, prenom, ville, date_inscription, id_antenne
FROM benevole;
-- Exclut email et telephone.

CREATE OR REPLACE VIEW v_missions_dispo AS
SELECT id_mission, libelle, categorie, debut, duree_minutes,
       capacite, prix_unitaire, id_antenne
FROM mission;

CREATE OR REPLACE VIEW v_inscriptions_compta AS
SELECT id_inscription, id_mission, id_groupe, date_inscription,
       nb_places, montant, statut
FROM inscription;
-- Exclut id_benevole : les montants sans les personnes.

-- @S2 Creation des roles RBAC et des 6 comptes de test
-- connexion: system/oracle (FREEPDB1)
CREATE ROLE role_consult_antenne;
GRANT SELECT ON banque.v_benevoles_consult TO role_consult_antenne;
GRANT SELECT ON banque.v_missions_dispo    TO role_consult_antenne;

CREATE ROLE role_comptable;
GRANT SELECT ON banque.v_inscriptions_compta TO role_comptable;
GRANT SELECT ON banque.mv_ca_site_categ_mois TO role_comptable;

CREATE ROLE role_coord_site;
GRANT SELECT ON banque.antenne     TO role_coord_site;
GRANT SELECT ON banque.benevole    TO role_coord_site;
GRANT SELECT ON banque.mission     TO role_coord_site;
GRANT SELECT ON banque.inscription TO role_coord_site;

CREATE ROLE role_dpo;
GRANT SELECT ON banque.benevole    TO role_dpo;
GRANT SELECT ON banque.antenne     TO role_dpo;
GRANT AUDIT_VIEWER                 TO role_dpo;

CREATE USER consult_antenne  IDENTIFIED BY "consult_tp";
CREATE USER comptable_banque IDENTIFIED BY "compta_tp";
CREATE USER coord_marseille  IDENTIFIED BY "mars_tp";
CREATE USER coord_toulon     IDENTIFIED BY "toul_tp";
CREATE USER coord_avignon    IDENTIFIED BY "avig_tp";
CREATE USER dpo_banque       IDENTIFIED BY "dpo_tp";

GRANT CREATE SESSION, role_consult_antenne TO consult_antenne;
GRANT CREATE SESSION, role_comptable       TO comptable_banque;
GRANT CREATE SESSION, role_coord_site      TO coord_marseille, coord_toulon, coord_avignon;
GRANT CREATE SESSION, role_dpo             TO dpo_banque;

-- @S3 Securite par ligne VPD (DBMS_RLS)
-- connexion: system/oracle (FREEPDB1)

-- Politique sur BENEVOLE et MISSION (filtre direct sur id_antenne)
CREATE OR REPLACE FUNCTION banque.f_vpd_antenne (
    p_schema VARCHAR2,
    p_objet  VARCHAR2
) RETURN VARCHAR2 AS
    v_user VARCHAR2(128) := SYS_CONTEXT('USERENV', 'SESSION_USER');
BEGIN
    CASE v_user
        WHEN 'COORD_MARSEILLE' THEN RETURN 'id_antenne = 2';
        WHEN 'COORD_TOULON'    THEN RETURN 'id_antenne = 3';
        WHEN 'COORD_AVIGNON'   THEN RETURN 'id_antenne = 4';
        WHEN 'BANQUE'          THEN RETURN NULL;
        WHEN 'DPO_BANQUE'      THEN RETURN NULL;
        WHEN 'SYSTEM'          THEN RETURN NULL;
        WHEN 'SYS'             THEN RETURN NULL;
        -- Necessaire pour permettre la lecture via V_BENEVOLES_CONSULT / V_MISSIONS_DISPO
        WHEN 'CONSULT_ANTENNE' THEN RETURN NULL;
        ELSE RETURN '1 = 0';   -- fail-closed
    END CASE;
END;
/

-- Politique sur INSCRIPTION : site de la mission (RG-03), pas du benevole (RG-04)
CREATE OR REPLACE FUNCTION banque.f_vpd_inscription (
    p_schema VARCHAR2,
    p_objet  VARCHAR2
) RETURN VARCHAR2 AS
    v_user VARCHAR2(128) := SYS_CONTEXT('USERENV', 'SESSION_USER');
BEGIN
    CASE v_user
        WHEN 'COORD_MARSEILLE' THEN
            RETURN 'id_mission IN (SELECT m.id_mission FROM banque.mission m WHERE m.id_antenne = 2)';
        WHEN 'COORD_TOULON' THEN
            RETURN 'id_mission IN (SELECT m.id_mission FROM banque.mission m WHERE m.id_antenne = 3)';
        WHEN 'COORD_AVIGNON' THEN
            RETURN 'id_mission IN (SELECT m.id_mission FROM banque.mission m WHERE m.id_antenne = 4)';
        WHEN 'BANQUE'           THEN RETURN NULL;
        WHEN 'SYSTEM'           THEN RETURN NULL;
        WHEN 'SYS'              THEN RETURN NULL;
        -- Necessaire pour permettre la lecture via V_INSCRIPTIONS_COMPTA (sans id_benevole)
        WHEN 'COMPTABLE_BANQUE' THEN RETURN NULL;
        ELSE RETURN '1 = 0';   -- fail-closed
    END CASE;
END;
/

BEGIN
    DBMS_RLS.ADD_POLICY(
        object_schema   => 'BANQUE',
        object_name     => 'BENEVOLE',
        policy_name     => 'P_BENEVOLE_ANTENNE',
        function_schema => 'BANQUE',
        policy_function => 'F_VPD_ANTENNE',
        statement_types => 'SELECT, INSERT, UPDATE, DELETE',
        update_check    => TRUE
    );
    DBMS_RLS.ADD_POLICY(
        object_schema   => 'BANQUE',
        object_name     => 'MISSION',
        policy_name     => 'P_MISSION_ANTENNE',
        function_schema => 'BANQUE',
        policy_function => 'F_VPD_ANTENNE',
        statement_types => 'SELECT, INSERT, UPDATE, DELETE',
        update_check    => TRUE
    );
    DBMS_RLS.ADD_POLICY(
        object_schema   => 'BANQUE',
        object_name     => 'INSCRIPTION',
        policy_name     => 'P_INSCRIPTION_SITE',
        function_schema => 'BANQUE',
        policy_function => 'F_VPD_INSCRIPTION',
        statement_types => 'SELECT, INSERT, UPDATE, DELETE',
        update_check    => TRUE
    );
END;
/

-- @S4 Masquage dynamique (DBMS_REDACT) sur TELEPHONE et EMAIL pour COORD_*
-- connexion: system/oracle (FREEPDB1)
BEGIN
    DBMS_REDACT.ADD_POLICY(
        object_schema          => 'BANQUE',
        object_name            => 'BENEVOLE',
        policy_name            => 'R_BENEVOLE_COORD',
        column_name            => 'TELEPHONE',
        function_type          => DBMS_REDACT.REGEXP,
        regexp_pattern         => '[0-9]',
        regexp_replace_string  => '*',
        regexp_position        => 5,
        regexp_occurrence      => 0,
        regexp_match_parameter => 'c',
        expression             => 'SYS_CONTEXT(''USERENV'', ''SESSION_USER'') IN (''COORD_MARSEILLE'', ''COORD_TOULON'', ''COORD_AVIGNON'')'
    );

    -- Ajoute le masquage d'EMAIL dans la meme politique R_BENEVOLE_COORD
    -- Note : les e-mails du jeu de donnees ont tous plus de 1 caractere avant '@'
    -- (sinon adapter le masque). Les 24 valeurs NULL restent NULL.
    DBMS_REDACT.ALTER_POLICY(
        object_schema          => 'BANQUE',
        object_name            => 'BENEVOLE',
        policy_name            => 'R_BENEVOLE_COORD',
        action                 => DBMS_REDACT.ADD_COLUMN,
        column_name            => 'EMAIL',
        function_type          => DBMS_REDACT.REGEXP,
        regexp_pattern         => '[^@]+',
        regexp_replace_string  => '***',
        regexp_position        => 2,
        regexp_occurrence      => 1,
        regexp_match_parameter => 'c'
    );
END;
/

-- @S5 Audit unifie sur les lectures et ecritures de BENEVOLE
-- connexion: system/oracle (FREEPDB1)
CREATE AUDIT POLICY pol_audit_banque_benevole
ACTIONS SELECT, INSERT, UPDATE, DELETE ON banque.benevole;
AUDIT POLICY pol_audit_banque_benevole;

-- =====================================================================
-- PREUVES PAR COMPTE (ouvrir une connexion par bloc et capturer ecran)
-- =====================================================================

-- @P1 Preuve CONSULT_ANTENNE (vue restreinte, aucun acces table de base)
-- connexion: consult_antenne/consult_tp (FREEPDB1)
SELECT role FROM session_roles;
SELECT COUNT(*) AS benevoles_vus FROM banque.v_benevoles_consult;   -- Attendu : 21 263
SELECT id_benevole, nom, prenom, ville, id_antenne
FROM banque.v_benevoles_consult WHERE id_benevole IN (1, 2, 4, 7) ORDER BY 1;
-- Refus attendus (ORA-00942 ou ORA-01031) :
SELECT email, telephone FROM banque.benevole WHERE id_benevole = 1;
SELECT COUNT(*) FROM banque.inscription;

-- @P2 Preuve COMPTABLE_BANQUE (montants sans personnes)
-- connexion: comptable_banque/compta_tp (FREEPDB1)
SELECT statut, COUNT(*) AS nb_insc, SUM(nb_places) AS places, SUM(montant) AS total_eur
FROM banque.v_inscriptions_compta
GROUP BY statut ORDER BY statut;
-- Attendu : ANNULEE 27 376 / 545 083 | CONFIRMEE 323 496 / 6 461 775
SELECT site, SUM(ca_confirme) AS ca FROM banque.mv_ca_site_categ_mois GROUP BY site ORDER BY site;
-- Refus attendus :
SELECT id_benevole FROM banque.v_inscriptions_compta FETCH FIRST 1 ROW ONLY; -- ORA-00904
SELECT COUNT(*) FROM banque.inscription;                                    -- ORA-00942
SELECT COUNT(*) FROM banque.benevole;                                       -- ORA-00942

-- @P3 Preuve COORD_MARSEILLE (VPD id_antenne = 2 +