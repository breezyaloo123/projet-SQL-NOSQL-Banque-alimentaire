-- L6 - Fragment d'un site. Lancé EN TANT QUE le schéma du site, avec le numéro d'antenne en paramètre :
--   sqlplus site_marseille/site_marseille@... @11_fragment_site.sql 2
-- Fragmentation horizontale : le site d'une inscription est celui de sa mission (règle RG-03).
SET FEEDBACK ON SERVEROUTPUT ON
DEFINE antenne = &1
DROP TABLE IF EXISTS inscription PURGE;
DROP TABLE IF EXISTS mission PURGE;

CREATE TABLE mission (
  id_mission    NUMBER(6)    CONSTRAINT pk_f_mission PRIMARY KEY,
  libelle       VARCHAR2(80) NOT NULL,
  categorie     VARCHAR2(15) NOT NULL,
  debut         DATE         NOT NULL,
  duree_minutes NUMBER(4)    NOT NULL,
  capacite      NUMBER(3)    NOT NULL,
  prix_unitaire NUMBER(6,2)  NOT NULL,
  id_antenne    NUMBER(2)    NOT NULL,
  -- le fragment n'accepte que les missions de son site
  CONSTRAINT ck_f_mission_site CHECK (id_antenne = &antenne)
);
-- id_benevole et id_groupe référencent des tables du siège : pas de clé étrangère possible entre schémas
CREATE TABLE inscription (
  id_inscription   NUMBER(7)    CONSTRAINT pk_f_inscription PRIMARY KEY,
  id_benevole      NUMBER(6)    NOT NULL,
  id_mission       NUMBER(6)    NOT NULL,
  id_groupe        VARCHAR2(6),
  date_inscription DATE         NOT NULL,
  nb_places        NUMBER(2)    NOT NULL,
  montant          NUMBER(8,2)  NOT NULL,
  statut           VARCHAR2(10) NOT NULL,
  CONSTRAINT fk_f_insc_mission FOREIGN KEY (id_mission) REFERENCES mission (id_mission),
  CONSTRAINT ck_f_insc_statut  CHECK (statut IN ('CONFIRMEE', 'ANNULEE'))
);

INSERT INTO mission SELECT * FROM banque.mission WHERE id_antenne = &antenne;
INSERT INTO inscription
SELECT i.* FROM banque.inscription i WHERE i.id_mission IN (SELECT id_mission FROM banque.mission WHERE id_antenne = &antenne);
COMMIT;
CREATE INDEX idx_f_insc_mission ON inscription (id_mission);
SELECT (SELECT COUNT(*) FROM mission) AS missions, (SELECT COUNT(*) FROM inscription) AS inscriptions FROM dual;
EXIT
