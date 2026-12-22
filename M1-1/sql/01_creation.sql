-- =====================================================================
-- 01_creation.sql  (utilisateur BANQUE)           Livrable L1
-- Tables du schéma relationnel, avec contraintes NOMMÉES :
--   pk_ clé primaire, fk_ clé étrangère, uk_ unicité,
--   ck_ contrainte de valeur, nn_ NOT NULL.
-- Les tables stg_* sont des tables de passage (chargement brut des CSV).
-- Aucun index supplémentaire n'est créé ici : ils viendront en L5, pour
-- pouvoir mesurer les plans avant et après optimisation.
-- =====================================================================
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
SET ECHO OFF FEEDBACK ON

-- ---------- Remise à zéro (rend le script rejouable) ------------------
DROP TABLE IF EXISTS inscription_rejet    CASCADE CONSTRAINTS PURGE;
DROP TABLE IF EXISTS inscription          CASCADE CONSTRAINTS PURGE;
DROP TABLE IF EXISTS groupe_inscription   CASCADE CONSTRAINTS PURGE;
DROP TABLE IF EXISTS mission              CASCADE CONSTRAINTS PURGE;
DROP TABLE IF EXISTS benevole_doublon     CASCADE CONSTRAINTS PURGE;
DROP TABLE IF EXISTS benevole             CASCADE CONSTRAINTS PURGE;
DROP TABLE IF EXISTS antenne              CASCADE CONSTRAINTS PURGE;
DROP TABLE IF EXISTS stg_inscriptions     PURGE;
DROP TABLE IF EXISTS stg_missions         PURGE;
DROP TABLE IF EXISTS stg_benevoles        PURGE;
DROP TABLE IF EXISTS stg_antennes         PURGE;

-- ---------- Tables de passage : le contenu brut des CSV ----------------
CREATE TABLE stg_antennes (
  id_antenne VARCHAR2(20), nom VARCHAR2(100), ville VARCHAR2(100), role VARCHAR2(20));
CREATE TABLE stg_benevoles (
  id_benevole VARCHAR2(20), nom VARCHAR2(100), prenom VARCHAR2(100), email VARCHAR2(200),
  telephone VARCHAR2(30), ville VARCHAR2(100), id_antenne VARCHAR2(20), date_inscription VARCHAR2(30));
CREATE TABLE stg_missions (
  id_mission VARCHAR2(20), libelle VARCHAR2(200), categorie VARCHAR2(50), id_antenne VARCHAR2(20),
  debut VARCHAR2(30), duree_minutes VARCHAR2(20), capacite VARCHAR2(20), prix_unitaire VARCHAR2(20));
CREATE TABLE stg_inscriptions (
  id_inscription VARCHAR2(20), id_benevole VARCHAR2(20), id_mission VARCHAR2(20),
  date_inscription VARCHAR2(30), nb_places VARCHAR2(20), montant VARCHAR2(30),
  statut VARCHAR2(20), id_groupe VARCHAR2(20));

-- ---------- ANTENNE (RG-01) --------------------------------------------
-- role : 'SIEGE' ou 'SITE' (valeurs sans accent ; le CSV donne « siège » / « site »).
CREATE TABLE antenne (
  id_antenne NUMBER(2)    CONSTRAINT pk_antenne PRIMARY KEY,
  nom        VARCHAR2(50) CONSTRAINT nn_antenne_nom   NOT NULL,
  ville      VARCHAR2(40) CONSTRAINT nn_antenne_ville NOT NULL,
  role       VARCHAR2(5)  CONSTRAINT nn_antenne_role  NOT NULL,
  id_siege   NUMBER(2),
  CONSTRAINT ck_antenne_role  CHECK (role IN ('SIEGE', 'SITE')),
  CONSTRAINT fk_antenne_siege FOREIGN KEY (id_siege) REFERENCES antenne (id_antenne),
  -- le siège n'a pas de parent ; un site a un siège pour parent
  CONSTRAINT ck_antenne_hierarchie CHECK (
        (role = 'SIEGE' AND id_siege IS NULL)
     OR (role = 'SITE'  AND id_siege IS NOT NULL))
);

-- ---------- BENEVOLE (RG-02, RG-05, RG-06, RG-08) ----------------------
CREATE TABLE benevole (
  id_benevole      NUMBER(6)     CONSTRAINT pk_benevole PRIMARY KEY,
  nom              VARCHAR2(60)  CONSTRAINT nn_benevole_nom       NOT NULL,
  prenom           VARCHAR2(60)  CONSTRAINT nn_benevole_prenom    NOT NULL,
  email            VARCHAR2(120),
  telephone        VARCHAR2(10)  CONSTRAINT nn_benevole_tel       NOT NULL,
  ville            VARCHAR2(40)  CONSTRAINT nn_benevole_ville     NOT NULL,
  date_inscription DATE          CONSTRAINT nn_benevole_date      NOT NULL,
  id_antenne       NUMBER(2)     CONSTRAINT nn_benevole_antenne   NOT NULL,
  CONSTRAINT fk_benevole_antenne FOREIGN KEY (id_antenne) REFERENCES antenne (id_antenne),
  CONSTRAINT ck_benevole_tel     CHECK (REGEXP_LIKE(telephone, '^[0-9]{10}$'))
);
-- Une personne = un e-mail normalisé (RG-05). Les lignes sans e-mail (NULL) sont admises.
CREATE UNIQUE INDEX uk_benevole_email ON benevole (LOWER(TRIM(email)));

-- ---------- BENEVOLE_DOUBLON (RG-07) -----------------------------------
CREATE TABLE benevole_doublon (
  id_benevole_doublon NUMBER(6)    CONSTRAINT pk_benevole_doublon PRIMARY KEY,
  id_benevole         NUMBER(6)    CONSTRAINT nn_doublon_benevole NOT NULL,
  email_source        VARCHAR2(120),
  CONSTRAINT fk_doublon_benevole FOREIGN KEY (id_benevole) REFERENCES benevole (id_benevole)
);

-- ---------- MISSION (RG-03, RG-09) -------------------------------------
CREATE TABLE mission (
  id_mission    NUMBER(6)    CONSTRAINT pk_mission PRIMARY KEY,
  libelle       VARCHAR2(80) CONSTRAINT nn_mission_libelle  NOT NULL,
  categorie     VARCHAR2(15) CONSTRAINT nn_mission_categ    NOT NULL,
  debut         DATE         CONSTRAINT nn_mission_debut    NOT NULL,
  duree_minutes NUMBER(4)    CONSTRAINT nn_mission_duree    NOT NULL,
  capacite      NUMBER(3)    CONSTRAINT nn_mission_capacite NOT NULL,
  prix_unitaire NUMBER(6,2)  CONSTRAINT nn_mission_prix     NOT NULL,
  id_antenne    NUMBER(2)    CONSTRAINT nn_mission_antenne  NOT NULL,
  CONSTRAINT fk_mission_antenne  FOREIGN KEY (id_antenne) REFERENCES antenne (id_antenne),
  CONSTRAINT ck_mission_categ    CHECK (categorie IN ('collecte', 'distribution', 'transport', 'tri')),
  CONSTRAINT ck_mission_duree    CHECK (duree_minutes > 0),
  CONSTRAINT ck_mission_capacite CHECK (capacite > 0),
  CONSTRAINT ck_mission_prix     CHECK (prix_unitaire >= 0)
);

-- ---------- GROUPE_INSCRIPTION (RG-14 à RG-17) -------------------------
CREATE TABLE groupe_inscription (
  id_groupe     VARCHAR2(6) CONSTRAINT pk_groupe PRIMARY KEY,
  date_creation DATE        CONSTRAINT nn_groupe_date NOT NULL,
  CONSTRAINT ck_groupe_format CHECK (REGEXP_LIKE(id_groupe, '^G[0-9]{5}$'))
);

-- ---------- INSCRIPTION (association porteuse S'INSCRIRE) --------------
-- Pas de UNIQUE (id_benevole, id_mission) : RG-19.
CREATE TABLE inscription (
  id_inscription   NUMBER(7)    CONSTRAINT pk_inscription PRIMARY KEY,
  id_benevole      NUMBER(6)    CONSTRAINT nn_insc_benevole NOT NULL,
  id_mission       NUMBER(6)    CONSTRAINT nn_insc_mission  NOT NULL,
  id_groupe        VARCHAR2(6),
  date_inscription DATE         CONSTRAINT nn_insc_date     NOT NULL,
  nb_places        NUMBER(2)    CONSTRAINT nn_insc_places   NOT NULL,
  montant          NUMBER(8,2)  CONSTRAINT nn_insc_montant  NOT NULL,
  statut           VARCHAR2(10) CONSTRAINT nn_insc_statut   NOT NULL,
  CONSTRAINT fk_insc_benevole FOREIGN KEY (id_benevole) REFERENCES benevole (id_benevole),
  CONSTRAINT fk_insc_mission  FOREIGN KEY (id_mission)  REFERENCES mission (id_mission),
  CONSTRAINT fk_insc_groupe   FOREIGN KEY (id_groupe)   REFERENCES groupe_inscription (id_groupe),
  CONSTRAINT ck_insc_statut   CHECK (statut IN ('CONFIRMEE', 'ANNULEE')),
  CONSTRAINT ck_insc_places   CHECK (nb_places > 0),
  CONSTRAINT ck_insc_montant  CHECK (montant >= 0)
);

-- ---------- INSCRIPTION_REJET (RG-10, RG-11) ---------------------------
-- Pas de clé étrangère : on garde des lignes à mission inexistante ou montant négatif.
CREATE TABLE inscription_rejet (
  id_inscription   NUMBER(7)    CONSTRAINT pk_insc_rejet PRIMARY KEY,
  id_benevole      NUMBER(6),
  id_mission       NUMBER(6),
  id_groupe        VARCHAR2(6),
  date_inscription DATE,
  nb_places        NUMBER(2),
  montant          NUMBER(8,2),
  statut           VARCHAR2(10),
  motif            VARCHAR2(20) CONSTRAINT nn_rejet_motif NOT NULL,
  CONSTRAINT ck_rejet_motif CHECK (motif IN ('MISSION_INEXISTANTE', 'MONTANT_NEGATIF', 'DATE_APRES_DEBUT'))
);

PROMPT Tables créées.
SELECT table_name FROM user_tables ORDER BY table_name;
EXIT
