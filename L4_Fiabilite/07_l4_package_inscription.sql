-- =====================================================================
-- 07_l4_package_inscription.sql  (utilisateur BANQUE)       Livrable L4
-- Package PKG_INSCRIPTION : operation groupee multi-sites tout ou rien,
-- anti sur-reservation, verrouillage ordonne anti-deadlock, annulation.
-- Note : retirez EXIT en fin de fichier si execute depuis un IDE.
-- =====================================================================
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
SET ECHO OFF FEEDBACK ON SERVEROUTPUT ON

CREATE OR REPLACE PACKAGE pkg_inscription AS

  -- Description d'une ligne d'inscription demandee dans un groupe
  TYPE t_ligne_demande IS RECORD (
    id_mission       mission.id_mission%TYPE,
    nb_places        inscription.nb_places%TYPE,
    date_inscription inscription.date_inscription%TYPE
  );

  TYPE t_tab_demandes IS TABLE OF t_ligne_demande;

  -- Retourne capacite - places CONFIRMEE (valeur negative pour les missions C7 = 40)
  FUNCTION places_restantes (
    p_id_mission IN mission.id_mission%TYPE
  ) RETURN NUMBER;

  -- Cree un groupe (2 a 4 missions distinctes, un ou plusieurs sites) en tout ou rien.
  -- Ne fait pas de COMMIT : l'appelant valide (COMMIT) ou annule (ROLLBACK).
  -- Si p_exiger_multi_sites = TRUE, exige au moins 2 antennes distinctes.
  PROCEDURE inscrire_groupe (
    p_id_benevole        IN  benevole.id_benevole%TYPE,
    p_demandes           IN  t_tab_demandes,
    p_id_groupe          OUT groupe_inscription.id_groupe%TYPE,
    p_montant_total      OUT NUMBER,
    p_nb_sites           OUT NUMBER,
    p_exiger_multi_sites IN  BOOLEAN DEFAULT FALSE
  );

  -- Passe toutes les inscriptions CONFIRMEE d'un groupe au statut ANNULEE
  PROCEDURE annuler_groupe (
    p_id_groupe IN  groupe_inscription.id_groupe%TYPE,
    p_nb_lignes OUT NUMBER
  );

END pkg_inscription;
/
SHOW ERRORS PACKAGE pkg_inscription

CREATE OR REPLACE PACKAGE BODY pkg_inscription AS

  -- -------------------------------------------------------------------
  -- places_restantes
  -- -------------------------------------------------------------------
  FUNCTION places_restantes (
    p_id_mission IN mission.id_mission%TYPE
  ) RETURN NUMBER IS
    v_capacite  mission.capacite%TYPE;
    v_confirmee NUMBER;
  BEGIN
    SELECT capacite INTO v_capacite
    FROM mission
    WHERE id_mission = p_id_mission;

    SELECT NVL(SUM(nb_places), 0) INTO v_confirmee
    FROM inscription
    WHERE id_mission = p_id_mission
      AND statut = 'CONFIRMEE';

    RETURN v_capacite - v_confirmee;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(
        -20013,
        'Mission inexistante : ' || p_id_mission || '.'
      );
  END places_restantes;

  -- -------------------------------------------------------------------
  -- inscrire_groupe
  -- -------------------------------------------------------------------
  PROCEDURE inscrire_groupe (
    p_id_benevole        IN  benevole.id_benevole%TYPE,
    p_demandes           IN  t_tab_demandes,
    p_id_groupe          OUT groupe_inscription.id_groupe%TYPE,
    p_montant_total      OUT NUMBER,
    p_nb_sites           OUT NUMBER,
    p_exiger_multi_sites IN  BOOLEAN DEFAULT FALSE
  ) IS
    TYPE t_demande_prep IS RECORD (
      nb_places        inscription.nb_places%TYPE,
      date_inscription inscription.date_inscription%TYPE,
      montant          inscription.montant%TYPE
    );
    TYPE t_map_demandes IS TABLE OF t_demande_prep INDEX BY PLS_INTEGER;
    TYPE t_set_sites    IS TABLE OF PLS_INTEGER    INDEX BY PLS_INTEGER;

    v_map_demandes  t_map_demandes;
    v_sites_vus     t_set_sites;

    v_idx           PLS_INTEGER;
    v_id_mission    PLS_INTEGER;
    v_dummy         NUMBER;
    v_id_ref        benevole_doublon.id_benevole%TYPE;
    v_debut         mission.debut%TYPE;
    v_capacite      mission.capacite%TYPE;
    v_prix          mission.prix_unitaire%TYPE;
    v_id_antenne    mission.id_antenne%TYPE;
    v_confirmee     NUMBER;
    v_date_ligne    DATE;
    v_date_min      DATE := NULL;
    v_total         NUMBER := 0;
    v_num_groupe    NUMBER;
  BEGIN
    SAVEPOINT sp_avant_groupe;

    p_id_groupe     := NULL;
    p_montant_total := 0;
    p_nb_sites      := 0;

    -- 1. Validation de la cardinalite du groupe (RG-15 : 2 a 4 missions)
    IF p_demandes IS NULL OR p_demandes.COUNT < 2 OR p_demandes.COUNT > 4 THEN
      RAISE_APPLICATION_ERROR(
        -20010,
        'RG-15 violee : une operation groupee doit comporter entre 2 et 4 missions.'
      );
    END IF;

    -- 2. Verification du benevole (RG-07, RG-16)
    BEGIN
      SELECT id_benevole INTO v_dummy
      FROM benevole
      WHERE id_benevole = p_id_benevole;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        BEGIN
          SELECT id_benevole INTO v_id_ref
          FROM benevole_doublon
          WHERE id_benevole_doublon = p_id_benevole;

          RAISE_APPLICATION_ERROR(
            -20011,
            'Benevole ' || p_id_benevole || ' fusionne comme doublon (RG-07) : '
            || 'utiliser la fiche de reference ' || v_id_ref || '.'
          );
        EXCEPTION
          WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(
              -20011,
              'Benevole inexistant : ' || p_id_benevole || '.'
            );
        END;
    END;

    -- 3. Normalisation des demandes + controle doublons de mission (RG-18)
    --    L'indexation par id_mission (PLS_INTEGER) trie automatiquement les cles.
    v_idx := p_demandes.FIRST;
    WHILE v_idx IS NOT NULL LOOP
      IF p_demandes(v_idx).id_mission IS NULL THEN
        RAISE_APPLICATION_ERROR(-20013, 'RG-11 violee : id_mission NULL dans le groupe.');
      END IF;

      IF NVL(p_demandes(v_idx).nb_places, 0) <= 0 THEN
        RAISE_APPLICATION_ERROR(
          -20015,
          'RG-10 violee : nb_places doit etre strictement positif (mission '
          || p_demandes(v_idx).id_mission || ').'
        );
      END IF;

      v_id_mission := p_demandes(v_idx).id_mission;

      IF v_map_demandes.EXISTS(v_id_mission) THEN
        RAISE_APPLICATION_ERROR(
          -20012,
          'RG-18 violee : la mission ' || v_id_mission
          || ' apparait plus d''une fois dans le groupe.'
        );
      END IF;

      v_date_ligne := NVL(p_demandes(v_idx).date_inscription, SYSDATE);
      v_map_demandes(v_id_mission).nb_places        := p_demandes(v_idx).nb_places;
      v_map_demandes(v_id_mission).date_inscription := v_date_ligne;
      v_map_demandes(v_id_mission).montant          := NULL;

      IF v_date_min IS NULL OR v_date_ligne < v_date_min THEN
        v_date_min := v_date_ligne;
      END IF;

      v_idx := p_demandes.NEXT(v_idx);
    END LOOP;

    -- 4. Verrouillage des missions par id_mission CROISSANT (anti-deadlock)
    --    + controle existence, RG-11, RG-13, calcul montant et comptage sites
    v_id_mission := v_map_demandes.FIRST;
    WHILE v_id_mission IS NOT NULL LOOP
      BEGIN
        SELECT debut, capacite, prix_unitaire, id_antenne
        INTO v_debut, v_capacite, v_prix, v_id_antenne
        FROM mission
        WHERE id_mission = v_id_mission
        FOR UPDATE;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          RAISE_APPLICATION_ERROR(
            -20013,
            'RG-11 violee : mission inexistante (' || v_id_mission || ').'
          );
      END;

      IF v_map_demandes(v_id_mission).date_inscription > v_debut THEN
        RAISE_APPLICATION_ERROR(
          -20004,
          'RG-11 violee : date_inscription posterieure au debut de la mission '
          || v_id_mission || ' (' || TO_CHAR(v_debut, 'YYYY-MM-DD HH24:MI:SS') || ').'
        );
      END IF;

      SELECT NVL(SUM(nb_places), 0)
      INTO v_confirmee
      FROM inscription
      WHERE id_mission = v_id_mission
        AND statut = 'CONFIRMEE';

      IF v_confirmee + v_map_demandes(v_id_mission).nb_places > v_capacite THEN
        RAISE_APPLICATION_ERROR(
          -20005,
          'RG-13 violee : sur-reservation refusee sur la mission ' || v_id_mission
          || ' (' || v_confirmee || ' places deja confirmees + '
          || v_map_demandes(v_id_mission).nb_places
          || ' demandees > capacite ' || v_capacite || ').'
        );
      END IF;

      v_map_demandes(v_id_mission).montant :=
        ROUND(v_map_demandes(v_id_mission).nb_places * v_prix, 2);
      v_total := v_total + v_map_demandes(v_id_mission).montant;
      v_sites_vus(v_id_antenne) := 1;

      v_id_mission := v_map_demandes.NEXT(v_id_mission);
    END LOOP;

    p_nb_sites := v_sites_vus.COUNT;

    IF p_exiger_multi_sites AND p_nb_sites < 2 THEN
      RAISE_APPLICATION_ERROR(
        -20016,
        'Operation refusee : ce groupe n''engage que ' || p_nb_sites
        || ' site(s), au moins 2 sites sont requis.'
      );
    END IF;

    -- 5. Creation de l'en-tete GROUPE_INSCRIPTION (RG-15, RG-17)
    v_num_groupe := seq_groupe.NEXTVAL;
    IF v_num_groupe > 99999 THEN
      RAISE_APPLICATION_ERROR(-20014, 'Plage G00001..G99999 saturee.');
    END IF;
    p_id_groupe := 'G' || LPAD(TO_CHAR(v_num_groupe), 5, '0');

    INSERT INTO groupe_inscription (id_groupe, date_creation)
    VALUES (p_id_groupe, v_date_min);

    -- 6. Insertion de toutes les lignes (declenche triggers metier + audit)
    v_id_mission := v_map_demandes.FIRST;
    WHILE v_id_mission IS NOT NULL LOOP
      INSERT INTO inscription (
        id_inscription, id_benevole, id_mission, id_groupe,
        date_inscription, nb_places, montant, statut
      ) VALUES (
        seq_inscription.NEXTVAL,
        p_id_benevole,
        v_id_mission,
        p_id_groupe,
        v_map_demandes(v_id_mission).date_inscription,
        v_map_demandes(v_id_mission).nb_places,
        v_map_demandes(v_id_mission).montant,
        'CONFIRMEE'
      );
      v_id_mission := v_map_demandes.NEXT(v_id_mission);
    END LOOP;

    p_montant_total := v_total;

  EXCEPTION
    WHEN OTHERS THEN
      -- Annule toutes les insertions partielles du groupe (et leurs traces d'audit)
      ROLLBACK TO sp_avant_groupe;
      p_id_groupe     := NULL;
      p_montant_total := 0;
      p_nb_sites      := 0;
      RAISE;
  END inscrire_groupe;

  -- -------------------------------------------------------------------
  -- annuler_groupe
  -- -------------------------------------------------------------------
  PROCEDURE annuler_groupe (
    p_id_groupe IN  groupe_inscription.id_groupe%TYPE,
    p_nb_lignes OUT NUMBER
  ) IS
    v_dummy NUMBER;
  BEGIN
    SAVEPOINT sp_avant_annulation;

    SELECT 1 INTO v_dummy
    FROM groupe_inscription
    WHERE id_groupe = p_id_groupe;

    UPDATE inscription
    SET statut = 'ANNULEE'
    WHERE id_groupe = p_id_groupe
      AND statut = 'CONFIRMEE';

    p_nb_lignes := SQL%ROWCOUNT;

  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20014, 'Groupe inexistant : ' || p_id_groupe || '.');
    WHEN OTHERS THEN
      ROLLBACK TO sp_avant_annulation;
      p_nb_lignes := 0;
      RAISE;
  END annuler_groupe;

END pkg_inscription;
/
SHOW ERRORS PACKAGE BODY pkg_inscription

-- Verification de validite du package
DECLARE
  v_invalid NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_invalid
  FROM user_objects
  WHERE object_name = 'PKG_INSCRIPTION'
    AND status <> 'VALID';

  IF v_invalid > 0 THEN
    RAISE_APPLICATION_ERROR(-20099, 'PKG_INSCRIPTION invalide dans BANQUE.');
  END IF;
END;
/

PROMPT Package PKG_INSCRIPTION compile et valide.
EXIT