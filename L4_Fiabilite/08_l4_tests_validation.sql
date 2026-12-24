-- =====================================================================
-- 08_l4_tests_validation.sql  (utilisateur BANQUE)        Livrable L4
-- Suite de tests automatises des triggers, de PKG_INSCRIPTION et de
-- JOURNAL_AUDIT. Nettoie les lignes metier de test en fin d'execution.
-- Capturer la sortie complete pour l'annexe du rapport.
-- =====================================================================
SET ECHO OFF FEEDBACK OFF SERVEROUTPUT ON SIZE UNLIMITED
ALTER SESSION SET NLS_DATE_FORMAT = 'YYYY-MM-DD HH24:MI:SS';

DECLARE
  v_ben1          benevole.id_benevole%TYPE;
  v_ben_doublon   benevole_doublon.id_benevole_doublon%TYPE;
  v_debut_1549    mission.debut%TYPE;
  v_prix_1549     mission.prix_unitaire%TYPE;
  v_insc_1549     inscription.id_inscription%TYPE;
  v_id_grp_ok     groupe_inscription.id_groupe%TYPE;
  v_id_grp_ko     groupe_inscription.id_groupe%TYPE;
  v_id_grp_rep    groupe_inscription.id_groupe%TYPE;
  v_montant_tot   NUMBER;
  v_nb_sites      NUMBER;
  v_nb_annul      NUMBER;
  v_audit_avant   NUMBER;
  v_audit_apres   NUMBER;
  v_cnt           NUMBER;
  v_montant_hist  NUMBER;
  v_date_grp      DATE;
  v_demandes      pkg_inscription.t_tab_demandes;

  PROCEDURE afficher_rejet(p_test IN VARCHAR2, p_sqlcode IN NUMBER, p_sqlerrm IN VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('[OK - REJET ATTENDU] ' || p_test || ' -> ' || p_sqlerrm);
  END;
BEGIN
  -- Recuperation dynamique d'identifiants reels (zero valeur figee fragile)
  SELECT MIN(id_benevole) INTO v_ben1 FROM benevole;
  SELECT id_benevole_doublon INTO v_ben_doublon
  FROM benevole_doublon
  FETCH FIRST 1 ROW ONLY;

  SELECT debut, prix_unitaire INTO v_debut_1549, v_prix_1549
  FROM mission WHERE id_mission = 1549;

  -- Jeu de 3 missions de test (1 par site regional, debut = SYSDATE + 30)
  DELETE FROM inscription WHERE id_mission IN (990001, 990002, 990003);
  DELETE FROM mission WHERE id_mission IN (990001, 990002, 990003);

  INSERT INTO mission VALUES (990001, 'TEST L4 Marseille', 'collecte',     TRUNC(SYSDATE) + 30, 60, 5, 10.00, 2);
  INSERT INTO mission VALUES (990002, 'TEST L4 Toulon',    'distribution', TRUNC(SYSDATE) + 30, 60, 5, 15.00, 3);
  INSERT INTO mission VALUES (990003, 'TEST L4 Avignon',   'tri',          TRUNC(SYSDATE) + 30, 60, 1, 20.00, 4);
  COMMIT;

  DBMS_OUTPUT.PUT_LINE('=== DEBUT DES TESTS L4 ===');

  -- T1 : RG-02 (benevole rattache au siege id_antenne = 1)
  BEGIN
    INSERT INTO benevole VALUES (999999, 'TEST', 'Siege', 'test.siege@example.com', '0600000000', 'Paris', TRUNC(SYSDATE), 1);
    DBMS_OUTPUT.PUT_LINE('[ECHEC] T1 RG-02 aurait du bloquer.');
  EXCEPTION WHEN OTHERS THEN afficher_rejet('T1 RG-02 (benevole sur siege)', SQLCODE, SQLERRM);
  END;

  -- T2 : RG-03 (mission rattachee au siege id_antenne = 1)
  BEGIN
    INSERT INTO mission VALUES (990099, 'TEST Siege', 'tri', TRUNC(SYSDATE) + 30, 60, 5, 10.00, 1);
    DBMS_OUTPUT.PUT_LINE('[ECHEC] T2 RG-03 aurait du bloquer.');
  EXCEPTION WHEN OTHERS THEN afficher_rejet('T2 RG-03 (mission sur siege)', SQLCODE, SQLERRM);
  END;

  -- T3 : RG-10 (montant incoherent)
  BEGIN
    INSERT INTO inscription VALUES (seq_inscription.NEXTVAL, v_ben1, 990001, NULL, TRUNC(SYSDATE), 2, 99.00, 'CONFIRMEE');
    DBMS_OUTPUT.PUT_LINE('[ECHEC] T3 RG-10 aurait du bloquer.');
  EXCEPTION WHEN OTHERS THEN afficher_rejet('T3 RG-10 (montant 99 vs 20)', SQLCODE, SQLERRM);
  END;

  -- T4 : RG-11 (date_inscription posterieure au debut)
  BEGIN
    INSERT INTO inscription VALUES (seq_inscription.NEXTVAL, v_ben1, 990001, NULL, TRUNC(SYSDATE) + 31, 1, 10.00, 'CONFIRMEE');
    DBMS_OUTPUT.PUT_LINE('[ECHEC] T4 RG-11 aurait du bloquer.');
  EXCEPTION WHEN OTHERS THEN afficher_rejet('T4 RG-11 (date > debut)', SQLCODE, SQLERRM);
  END;

  -- T5 : RG-13 sur mission historique deja sur-reservee (1549 : 18/15)
  DBMS_OUTPUT.PUT_LINE('T5 info : places_restantes(1549) = ' || pkg_inscription.places_restantes(1549));
  BEGIN
    INSERT INTO inscription VALUES (seq_inscription.NEXTVAL, v_ben1, 1549, NULL, v_debut_1549 - 1, 1, v_prix_1549, 'CONFIRMEE');
    DBMS_OUTPUT.PUT_LINE('[ECHEC] T5 RG-13 sur 1549 aurait du bloquer.');
  EXCEPTION WHEN OTHERS THEN afficher_rejet('T5 RG-13 (ajout sur 1549 deja 18/15)', SQLCODE, SQLERRM);
  END;

  -- T6 : RG-13 exception historique (annuler une ligne de 1549 DOIT reussir)
  SAVEPOINT sp_t6;
  SELECT id_inscription INTO v_insc_1549
  FROM inscription WHERE id_mission = 1549 AND statut = 'CONFIRMEE'
  FETCH FIRST 1 ROW ONLY;
  UPDATE inscription SET statut = 'ANNULEE' WHERE id_inscription = v_insc_1549;
  DBMS_OUTPUT.PUT_LINE('[OK] T6 annulation autorisee sur 1549 -> places_restantes = '
                       || pkg_inscription.places_restantes(1549));
  ROLLBACK TO sp_t6;

  -- T7 : RG-13 baisse de capacite sous les places confirmees
  BEGIN
    UPDATE mission SET capacite = 14 WHERE id_mission = 1549;
    DBMS_OUTPUT.PUT_LINE('[ECHEC] T7 RG-13 baisse capacite aurait du bloquer.');
  EXCEPTION WHEN OTHERS THEN afficher_rejet('T7 RG-13 (baisse capacite 1549 a 14)', SQLCODE, SQLERRM);
  END;

  -- T8 : Package - groupe valide sur 3 sites (Marseille, Toulon, Avignon) + RG-17
  v_demandes := pkg_inscription.t_tab_demandes(
    pkg_inscription.t_ligne_demande(990003, 1, TRUNC(SYSDATE) + 2),
    pkg_inscription.t_ligne_demande(990001, 1, TRUNC(SYSDATE) + 1),
    pkg_inscription.t_ligne_demande(990002, 2, TRUNC(SYSDATE) + 3)
  );
  pkg_inscription.inscrire_groupe(v_ben1, v_demandes, v_id_grp_ok, v_montant_tot, v_nb_sites, TRUE);
  SELECT date_creation INTO v_date_grp FROM groupe_inscription WHERE id_groupe = v_id_grp_ok;
  DBMS_OUTPUT.PUT_LINE('[OK] T8 groupe valide cree : ' || v_id_grp_ok
                       || ' | nb_sites = ' || v_nb_sites
                       || ' | montant_total = ' || v_montant_tot
                       || ' EUR | date_creation (RG-17) = ' || v_date_grp);
  COMMIT;

  -- T9 : Package - atomicite tout ou rien (990003 est desormais pleine : 1/1)
  SELECT COUNT(*) INTO v_audit_avant FROM journal_audit;
  v_demandes := pkg_inscription.t_tab_demandes(
    pkg_inscription.t_ligne_demande(990001, 1, TRUNC(SYSDATE)),
    pkg_inscription.t_ligne_demande(990002, 1, TRUNC(SYSDATE)),
    pkg_inscription.t_ligne_demande(990003, 1, TRUNC(SYSDATE))
  );
  BEGIN
    pkg_inscription.inscrire_groupe(v_ben1, v_demandes, v_id_grp_ko, v_montant_tot, v_nb_sites, TRUE);
    DBMS_OUTPUT.PUT_LINE('[ECHEC] T9 atomicite aurait du bloquer.');
  EXCEPTION WHEN OTHERS THEN afficher_rejet('T9 tout ou rien (990003 pleine)', SQLCODE, SQLERRM);
  END;
  SELECT COUNT(*) INTO v_audit_apres FROM journal_audit;
  SELECT COUNT(*) INTO v_cnt FROM inscription WHERE id_mission = 990001;
  DBMS_OUTPUT.PUT_LINE('[OK] T9 verification rollback : lignes 990001 = ' || v_cnt
                       || ' (attendu 1) | entrees audit ajoutees = '
                       || (v_audit_apres - v_audit_avant) || ' (attendu 0)');

  -- T10 : Package - doublon de mission dans un groupe (RG-18)
  v_demandes := pkg_inscription.t_tab_demandes(
    pkg_inscription.t_ligne_demande(990001, 1, TRUNC(SYSDATE)),
    pkg_inscription.t_ligne_demande(990001, 1, TRUNC(SYSDATE))
  );
  BEGIN
    pkg_inscription.inscrire_groupe(v_ben1, v_demandes, v_id_grp_ko, v_montant_tot, v_nb_sites);
    DBMS_OUTPUT.PUT_LINE('[ECHEC] T10 RG-18 aurait du bloquer.');
  EXCEPTION WHEN OTHERS THEN afficher_rejet('T10 RG-18 (doublon mission)', SQLCODE, SQLERRM);
  END;

  -- T11 : Package - benevole doublon fusionne (RG-07)
  v_demandes := pkg_inscription.t_tab_demandes(
    pkg_inscription.t_ligne_demande(990001, 1, TRUNC(SYSDATE)),
    pkg_inscription.t_ligne_demande(990002, 1, TRUNC(SYSDATE))
  );
  BEGIN
    pkg_inscription.inscrire_groupe(v_ben_doublon, v_demandes, v_id_grp_ko, v_montant_tot, v_nb_sites);
    DBMS_OUTPUT.PUT_LINE('[ECHEC] T11 RG-07 aurait du bloquer.');
  EXCEPTION WHEN OTHERS THEN afficher_rejet('T11 RG-07 (id doublon ' || v_ben_doublon || ')', SQLCODE, SQLERRM);
  END;

  -- T12 : Package - reinscription autorisee dans un autre groupe (RG-19)
  pkg_inscription.inscrire_groupe(v_ben1, v_demandes, v_id_grp_rep, v_montant_tot, v_nb_sites);
  DBMS_OUTPUT.PUT_LINE('[OK] T12 RG-19 reinscription autorisee dans nouveau groupe : ' || v_id_grp_rep);

  -- T13 : Changement de prix sur 990001 puis annulation du groupe T8 (montant historique preserve)
  UPDATE mission SET prix_unitaire = 25.00 WHERE id_mission = 990001;
  pkg_inscription.annuler_groupe(v_id_grp_ok, v_nb_annul);
  SELECT montant INTO v_montant_hist
  FROM inscription WHERE id_groupe = v_id_grp_ok AND id_mission = 990001;
  DBMS_OUTPUT.PUT_LINE('[OK] T13 annuler_groupe(' || v_id_grp_ok || ') : ' || v_nb_annul
                       || ' lignes annulees | montant historique 990001 = '
                       || v_montant_hist || ' EUR (attendu 10)');

  -- T14 : Suppression des inscriptions de test (trace DELETE dans JOURNAL_AUDIT)
  DELETE FROM inscription WHERE id_mission IN (990001, 990002, 990003);
  DELETE FROM groupe_inscription WHERE id_groupe IN (v_id_grp_ok, v_id_grp_rep);
  DELETE FROM mission WHERE id_mission IN (990001, 990002, 990003);
  COMMIT;

  DBMS_OUTPUT.PUT_LINE('=== FIN DES TESTS L4 (donnees metier nettoyees) ===');
END;
/

PROMPT Extrait de JOURNAL_AUDIT (preuves INSERT, UPDATE, DELETE sur INSCRIPTION et MISSION) :
COL nom_table          FORMAT A12
COL operation          FORMAT A8
COL cle_ligne          FORMAT A10
COL utilisateur_oracle FORMAT A10
COL anciennes_valeurs  FORMAT A45
COL nouvelles_valeurs  FORMAT A45
SELECT id_audit, nom_table, operation, cle_ligne, utilisateur_oracle,
       anciennes_valeurs, nouvelles_valeurs
FROM journal_audit
ORDER BY id_audit;