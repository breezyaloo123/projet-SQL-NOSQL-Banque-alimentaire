-- =====================================================================
-- 06_l4_triggers.sql  (utilisateur BANQUE)                Livrable L4
-- Triggers metier (RG-02, RG-03, RG-10, RG-11, RG-13) et audit DML.
-- A executer IMPERATIVEMENT apres 02_chargement_csv.sql et 05_*.sql.
-- Note : retirez EXIT en fin de fichier si execute depuis un IDE.
-- =====================================================================
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
SET ECHO OFF FEEDBACK ON SERVEROUTPUT ON

-- ---------------------------------------------------------------------
-- 1. RG-02 : un benevole doit etre rattache a une antenne de role SITE
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_benevole_role_site
BEFORE INSERT OR UPDATE OF id_antenne ON benevole
FOR EACH ROW
DECLARE
  v_role antenne.role%TYPE;
BEGIN
  SELECT role INTO v_role
  FROM antenne
  WHERE id_antenne = :NEW.id_antenne;

  IF v_role <> 'SITE' THEN
    RAISE_APPLICATION_ERROR(
      -20001,
      'RG-02 violee : un benevole doit etre rattache a une antenne SITE (antenne '
      || :NEW.id_antenne || ' = ' || v_role || ').'
    );
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    -- Laisse FK_BENEVOLE_ANTENNE lever ORA-02291 si id_antenne inconnu
    NULL;
END;
/
SHOW ERRORS TRIGGER trg_benevole_role_site

-- ---------------------------------------------------------------------
-- 2. RG-03 : une mission doit appartenir a une antenne de role SITE
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_mission_role_site
BEFORE INSERT OR UPDATE OF id_antenne ON mission
FOR EACH ROW
DECLARE
  v_role antenne.role%TYPE;
BEGIN
  SELECT role INTO v_role
  FROM antenne
  WHERE id_antenne = :NEW.id_antenne;

  IF v_role <> 'SITE' THEN
    RAISE_APPLICATION_ERROR(
      -20002,
      'RG-03 violee : une mission doit appartenir a une antenne SITE (antenne '
      || :NEW.id_antenne || ' = ' || v_role || ').'
    );
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    -- Laisse FK_MISSION_ANTENNE lever ORA-02291 si id_antenne inconnu
    NULL;
END;
/
SHOW ERRORS TRIGGER trg_mission_role_site

-- ---------------------------------------------------------------------
-- 3. RG-13 (cote MISSION) : interdit de reduire la capacite sous les
--    places deja confirmees. Autorise la hausse (regularisation C7).
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_mission_capacite
BEFORE UPDATE OF capacite ON mission
FOR EACH ROW
DECLARE
  v_places_confirmees NUMBER;
BEGIN
  IF :NEW.capacite < :OLD.capacite THEN
    SELECT NVL(SUM(nb_places), 0)
    INTO v_places_confirmees
    FROM inscription
    WHERE id_mission = :NEW.id_mission
      AND statut = 'CONFIRMEE';

    IF v_places_confirmees > :NEW.capacite THEN
      RAISE_APPLICATION_ERROR(
        -20006,
        'RG-13 violee : impossible de baisser la capacite de la mission '
        || :NEW.id_mission || ' a ' || :NEW.capacite
        || ' (' || v_places_confirmees || ' places confirmees).'
      );
    END IF;
  END IF;
END;
/
SHOW ERRORS TRIGGER trg_mission_capacite

-- ---------------------------------------------------------------------
-- 4. RG-10, RG-11, RG-13 (sur INSCRIPTION) : compound trigger
--    Evite ORA-04091 (table mutante) et serialise les controles de
--    capacite via SELECT ... FOR UPDATE sur MISSION (cle croissante).
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_inscription_regles
FOR INSERT OR UPDATE OF id_mission, date_inscription, nb_places, montant, statut
ON inscription
COMPOUND TRIGGER

  TYPE t_delta_par_mission IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  g_deltas t_delta_par_mission;

  PROCEDURE ajouter_delta(p_id_mission IN NUMBER, p_delta IN NUMBER) IS
    v_cle PLS_INTEGER;
  BEGIN
    IF p_id_mission IS NULL OR p_delta = 0 THEN
      RETURN;
    END IF;
    v_cle := p_id_mission;
    IF g_deltas.EXISTS(v_cle) THEN
      g_deltas(v_cle) := g_deltas(v_cle) + p_delta;
    ELSE
      g_deltas(v_cle) := p_delta;
    END IF;
  END ajouter_delta;

BEFORE STATEMENT IS
BEGIN
  g_deltas.DELETE;
END BEFORE STATEMENT;

BEFORE EACH ROW IS
  v_debut        mission.debut%TYPE;
  v_prix         mission.prix_unitaire%TYPE;
  v_montant_calc NUMBER;
  v_controler_m  BOOLEAN := FALSE;
  v_controler_d  BOOLEAN := FALSE;
  v_trouvee      BOOLEAN := TRUE;
  v_old_conf     NUMBER  := 0;
  v_new_conf     NUMBER  := 0;
BEGIN
  IF INSERTING THEN
    v_controler_m := TRUE;
    v_controler_d := TRUE;
  ELSIF UPDATING THEN
    -- Ne pas recalculer/bloquer montant sur une simple annulation (prix historique)
    IF :NEW.id_mission <> :OLD.id_mission
       OR NVL(:NEW.nb_places, -1) <> NVL(:OLD.nb_places, -1)
       OR NVL(:NEW.montant, -1) <> NVL(:OLD.montant, -1) THEN
      v_controler_m := TRUE;
    END IF;
    IF :NEW.id_mission <> :OLD.id_mission
       OR NVL(:NEW.date_inscription, DATE '1900-01-01')
          <> NVL(:OLD.date_inscription, DATE '1900-01-01') THEN
      v_controler_d := TRUE;
    END IF;
  END IF;

  IF v_controler_m OR v_controler_d THEN
    BEGIN
      SELECT debut, prix_unitaire
      INTO v_debut, v_prix
      FROM mission
      WHERE id_mission = :NEW.id_mission;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        -- Laisse FK_INSC_MISSION lever ORA-02291 (ou NN_INSC_MISSION si NULL)
        v_trouvee := FALSE;
    END;

    -- RG-11 : date_inscription <= mission.debut
    IF v_trouvee AND v_controler_d AND :NEW.date_inscription > v_debut THEN
      RAISE_APPLICATION_ERROR(
        -20004,
        'RG-11 violee : date_inscription ('
        || TO_CHAR(:NEW.date_inscription, 'YYYY-MM-DD HH24:MI:SS')
        || ') posterieure au debut de la mission ' || :NEW.id_mission
        || ' (' || TO_CHAR(v_debut, 'YYYY-MM-DD HH24:MI:SS') || ').'
      );
    END IF;

    -- RG-10 : montant = nb_places * prix_unitaire (ignore si nb_places <= 0 pour laisser CK_INSC_PLACES agir)
    IF v_trouvee AND v_controler_m AND :NEW.nb_places IS NOT NULL AND :NEW.nb_places > 0 THEN
      v_montant_calc := ROUND(:NEW.nb_places * v_prix, 2);
      IF INSERTING AND :NEW.montant IS NULL THEN
        :NEW.montant := v_montant_calc;
      ELSIF :NEW.montant IS NOT NULL AND :NEW.montant <> v_montant_calc THEN
        RAISE_APPLICATION_ERROR(
          -20003,
          'RG-10 violee : montant fourni (' || TO_CHAR(:NEW.montant)
          || ') different de nb_places * prix_unitaire ('
          || TO_CHAR(v_montant_calc) || ') pour la mission ' || :NEW.id_mission || '.'
        );
      END IF;
    END IF;
  END IF;

  -- Enregistrement du delta net de places CONFIRMEE par mission
  IF INSERTING THEN
    IF :NEW.statut = 'CONFIRMEE' THEN
      v_new_conf := NVL(:NEW.nb_places, 0);
    END IF;
    ajouter_delta(:NEW.id_mission, v_new_conf);
  ELSIF UPDATING THEN
    IF :OLD.statut = 'CONFIRMEE' THEN
      v_old_conf := NVL(:OLD.nb_places, 0);
    END IF;
    IF :NEW.statut = 'CONFIRMEE' THEN
      v_new_conf := NVL(:NEW.nb_places, 0);
    END IF;
    IF :OLD.id_mission = :NEW.id_mission THEN
      ajouter_delta(:NEW.id_mission, v_new_conf - v_old_conf);
    ELSE
      ajouter_delta(:OLD.id_mission, -v_old_conf);
      ajouter_delta(:NEW.id_mission, v_new_conf);
    END IF;
  END IF;
END BEFORE EACH ROW;

AFTER STATEMENT IS
  v_id_mission        PLS_INTEGER;
  v_capacite          mission.capacite%TYPE;
  v_places_confirmees NUMBER;
BEGIN
  -- Parcours croissant par cle PLS_INTEGER => ordre de verrouillage deterministe
  v_id_mission := g_deltas.FIRST;
  WHILE v_id_mission IS NOT NULL LOOP
    IF g_deltas(v_id_mission) > 0 THEN
      BEGIN
        SELECT capacite
        INTO v_capacite
        FROM mission
        WHERE id_mission = v_id_mission
        FOR UPDATE;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          v_capacite := NULL;
      END;

      IF v_capacite IS NOT NULL THEN
        -- En READ COMMITTED, ce SELECT demarre apres l'obtention du verrou :
        -- il voit donc tout COMMIT concurrent acheve avant le deverrouillage.
        SELECT NVL(SUM(nb_places), 0)
        INTO v_places_confirmees
        FROM inscription
        WHERE id_mission = v_id_mission
          AND statut = 'CONFIRMEE';

        IF v_places_confirmees > v_capacite THEN
          RAISE_APPLICATION_ERROR(
            -20005,
            'RG-13 violee : sur-reservation refusee sur la mission '
            || v_id_mission || ' (' || v_places_confirmees
            || ' places confirmees pour une capacite de ' || v_capacite || ').'
          );
        END IF;
      END IF;
    END IF;
    v_id_mission := g_deltas.NEXT(v_id_mission);
  END LOOP;
END AFTER STATEMENT;

END trg_inscription_regles;
/
SHOW ERRORS TRIGGER trg_inscription_regles

-- ---------------------------------------------------------------------
-- 5. Audit DML transactionnel sur INSCRIPTION (INSERT / UPDATE / DELETE)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_audit_inscription
AFTER INSERT OR UPDATE OR DELETE ON inscription
FOR EACH ROW
DECLARE
  v_op  VARCHAR2(10);
  v_cle VARCHAR2(60);
  v_old VARCHAR2(4000);
  v_new VARCHAR2(4000);

  FUNCTION formater_ligne(
    p_id_ben  NUMBER,
    p_id_mis  NUMBER,
    p_id_grp  VARCHAR2,
    p_date    DATE,
    p_places  NUMBER,
    p_montant NUMBER,
    p_statut  VARCHAR2
  ) RETURN VARCHAR2 IS
  BEGIN
    RETURN 'id_benevole=' || p_id_ben
        || ';id_mission=' || p_id_mis
        || ';id_groupe=' || NVL(p_id_grp, 'NULL')
        || ';date=' || TO_CHAR(p_date, 'YYYY-MM-DD HH24:MI:SS')
        || ';nb_places=' || p_places
        || ';montant=' || TO_CHAR(p_montant, 'FM999990.00', 'NLS_NUMERIC_CHARACTERS=''.,''')
        || ';statut=' || p_statut;
  END formater_ligne;
BEGIN
  IF INSERTING THEN
    v_op  := 'INSERT';
    v_cle := TO_CHAR(:NEW.id_inscription);
    v_new := formater_ligne(:NEW.id_benevole, :NEW.id_mission, :NEW.id_groupe,
                            :NEW.date_inscription, :NEW.nb_places, :NEW.montant, :NEW.statut);
  ELSIF UPDATING THEN
    v_op  := 'UPDATE';
    v_cle := TO_CHAR(:NEW.id_inscription);
    v_old := formater_ligne(:OLD.id_benevole, :OLD.id_mission, :OLD.id_groupe,
                            :OLD.date_inscription, :OLD.nb_places, :OLD.montant, :OLD.statut);
    v_new := formater_ligne(:NEW.id_benevole, :NEW.id_mission, :NEW.id_groupe,
                            :NEW.date_inscription, :NEW.nb_places, :NEW.montant, :NEW.statut);
  ELSE
    v_op  := 'DELETE';
    v_cle := TO_CHAR(:OLD.id_inscription);
    v_old := formater_ligne(:OLD.id_benevole, :OLD.id_mission, :OLD.id_groupe,
                            :OLD.date_inscription, :OLD.nb_places, :OLD.montant, :OLD.statut);
  END IF;

  INSERT INTO journal_audit (
    id_audit, nom_table, operation, cle_ligne,
    utilisateur_oracle, utilisateur_os, machine_cliente, id_session,
    date_operation, anciennes_valeurs, nouvelles_valeurs
  ) VALUES (
    seq_audit.NEXTVAL, 'INSCRIPTION', v_op, v_cle,
    SYS_CONTEXT('USERENV', 'SESSION_USER'),
    SYS_CONTEXT('USERENV', 'OS_USER'),
    SYS_CONTEXT('USERENV', 'HOST'),
    SYS_CONTEXT('USERENV', 'SID'),
    SYSTIMESTAMP, v_old, v_new
  );
END;
/
SHOW ERRORS TRIGGER trg_audit_inscription

-- ---------------------------------------------------------------------
-- 6. Audit DML sur MISSION (suivi des changements de prix et capacite)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_audit_mission
AFTER UPDATE OF debut, capacite, prix_unitaire, id_antenne OR DELETE ON mission
FOR EACH ROW
DECLARE
  v_op  VARCHAR2(10);
  v_old VARCHAR2(4000);
  v_new VARCHAR2(4000);
BEGIN
  v_old := 'debut=' || TO_CHAR(:OLD.debut, 'YYYY-MM-DD HH24:MI:SS')
        || ';capacite=' || :OLD.capacite
        || ';prix=' || TO_CHAR(:OLD.prix_unitaire, 'FM9990.00', 'NLS_NUMERIC_CHARACTERS=''.,''')
        || ';id_antenne=' || :OLD.id_antenne;

  IF UPDATING THEN
    v_op  := 'UPDATE';
    v_new := 'debut=' || TO_CHAR(:NEW.debut, 'YYYY-MM-DD HH24:MI:SS')
          || ';capacite=' || :NEW.capacite
          || ';prix=' || TO_CHAR(:NEW.prix_unitaire, 'FM9990.00', 'NLS_NUMERIC_CHARACTERS=''.,''')
          || ';id_antenne=' || :NEW.id_antenne;
  ELSE
    v_op := 'DELETE';
  END IF;

  INSERT INTO journal_audit (
    id_audit, nom_table, operation, cle_ligne,
    utilisateur_oracle, utilisateur_os, machine_cliente, id_session,
    date_operation, anciennes_valeurs, nouvelles_valeurs
  ) VALUES (
    seq_audit.NEXTVAL, 'MISSION', v_op, TO_CHAR(:OLD.id_mission),
    SYS_CONTEXT('USERENV', 'SESSION_USER'),
    SYS_CONTEXT('USERENV', 'OS_USER'),
    SYS_CONTEXT('USERENV', 'HOST'),
    SYS_CONTEXT('USERENV', 'SID'),
    SYSTIMESTAMP, v_old, v_new
  );
END;
/
SHOW ERRORS TRIGGER trg_audit_mission

-- Verification de validite de tous les triggers
DECLARE
  v_invalid NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_invalid
  FROM user_objects
  WHERE object_name IN (
    'TRG_BENEVOLE_ROLE_SITE',
    'TRG_MISSION_ROLE_SITE',
    'TRG_MISSION_CAPACITE',
    'TRG_INSCRIPTION_REGLES',
    'TRG_AUDIT_INSCRIPTION',
    'TRG_AUDIT_MISSION'
  )
  AND status <> 'VALID';

  IF v_invalid > 0 THEN
    RAISE_APPLICATION_ERROR(-20099, v_invalid || ' trigger(s) invalide(s) dans BANQUE.');
  END IF;
END;
/

PROMPT Verification des triggers L4 :
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type = 'TRIGGER'
ORDER BY object_name;
EXIT