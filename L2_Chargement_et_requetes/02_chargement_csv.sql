-- ============================================================================
-- Projet Data Storage Systems (SQL & NoSQL) - Groupe 06 : Banque alimentaire
-- Livrable L2 (etape 2/2) : Chargement des CSV + traitement des defauts
-- Adapte au schema retenu par le groupe (7 tables)
-- A executer en tant que BANQUE sur FREEPDB1 (connexion banque/banque)
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 0. Nettoyage idempotent des tables externes et vidage des tables cibles
-- ----------------------------------------------------------------------------
BEGIN
    FOR t IN (
        SELECT table_name
        FROM user_tables
        WHERE table_name IN ('EXT_ANTENNE', 'EXT_BENEVOLE', 'EXT_MISSION', 'EXT_INSCRIPTION')
    ) LOOP
        EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' PURGE';
    END LOOP;
END;
/

DELETE FROM inscription_rejet;
DELETE FROM inscription;
DELETE FROM groupe_inscription;
DELETE FROM mission;
DELETE FROM benevole_doublon;
DELETE FROM benevole;
DELETE FROM antenne;
COMMIT;

-- ----------------------------------------------------------------------------
-- 1. Creation des 4 tables externes Oracle (lecture directe des CSV UTF-8)
-- ----------------------------------------------------------------------------
CREATE TABLE ext_antenne (
    id_antenne NUMBER(10),
    nom        VARCHAR2(100),
    ville      VARCHAR2(100),
    role       VARCHAR2(20)
)
ORGANIZATION EXTERNAL (
    TYPE ORACLE_LOADER
    DEFAULT DIRECTORY dir_csv_g06
    ACCESS PARAMETERS (
        RECORDS DELIMITED BY NEWLINE
        CHARACTERSET AL32UTF8
        SKIP 1
        NOBADFILE NOLOGFILE NODISCARDFILE
        FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
        MISSING FIELD VALUES ARE NULL
        (id_antenne, nom, ville, role)
    )
    LOCATION ('antennes.csv')
)
REJECT LIMIT 0;

CREATE TABLE ext_benevole (
    id_benevole      NUMBER(10),
    nom              VARCHAR2(100),
    prenom           VARCHAR2(100),
    email            VARCHAR2(255),
    telephone        VARCHAR2(20),
    ville            VARCHAR2(100),
    id_antenne       NUMBER(10),
    date_inscription VARCHAR2(20)
)
ORGANIZATION EXTERNAL (
    TYPE ORACLE_LOADER
    DEFAULT DIRECTORY dir_csv_g06
    ACCESS PARAMETERS (
        RECORDS DELIMITED BY NEWLINE
        CHARACTERSET AL32UTF8
        SKIP 1
        NOBADFILE NOLOGFILE NODISCARDFILE
        FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
        MISSING FIELD VALUES ARE NULL
        (id_benevole, nom, prenom, email, telephone, ville, id_antenne, date_inscription)
    )
    LOCATION ('benevoles.csv')
)
REJECT LIMIT 0;

CREATE TABLE ext_mission (
    id_mission    NUMBER(10),
    libelle       VARCHAR2(200),
    categorie     VARCHAR2(30),
    id_antenne    NUMBER(10),
    debut         VARCHAR2(30),
    duree_minutes NUMBER(5),
    capacite      NUMBER(5),
    prix_unitaire NUMBER(10, 2)
)
ORGANIZATION EXTERNAL (
    TYPE ORACLE_LOADER
    DEFAULT DIRECTORY dir_csv_g06
    ACCESS PARAMETERS (
        RECORDS DELIMITED BY NEWLINE
        CHARACTERSET AL32UTF8
        SKIP 1
        NOBADFILE NOLOGFILE NODISCARDFILE
        FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
        MISSING FIELD VALUES ARE NULL
        (id_mission, libelle, categorie, id_antenne, debut, duree_minutes, capacite, prix_unitaire)
    )
    LOCATION ('missions.csv')
)
REJECT LIMIT 0;

CREATE TABLE ext_inscription (
    id_inscription   NUMBER(10),
    id_benevole      NUMBER(10),
    id_mission       NUMBER(10),
    date_inscription VARCHAR2(30),
    nb_places        NUMBER(5),
    montant          NUMBER(10, 2),
    statut           VARCHAR2(20),
    id_groupe        VARCHAR2(50)
)
ORGANIZATION EXTERNAL (
    TYPE ORACLE_LOADER
    DEFAULT DIRECTORY dir_csv_g06
    ACCESS PARAMETERS (
        RECORDS DELIMITED BY NEWLINE
        CHARACTERSET AL32UTF8
        SKIP 1
        NOBADFILE NOLOGFILE NODISCARDFILE
        FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
        MISSING FIELD VALUES ARE NULL
        (id_inscription, id_benevole, id_mission, date_inscription, nb_places, montant, statut, id_groupe)
    )
    LOCATION ('inscriptions.csv')
)
REJECT LIMIT 0;

-- ----------------------------------------------------------------------------
-- 2. Chargement de ANTENNE (siege en premier pour respecter FK_ANTENNE_SIEGE)
-- ----------------------------------------------------------------------------
INSERT INTO antenne (id_antenne, nom, ville, role, id_siege)
SELECT id_antenne, TRIM(nom), TRIM(ville), 'SIEGE', NULL
FROM ext_antenne
WHERE TRIM(role) = 'siège';

INSERT INTO antenne (id_antenne, nom, ville, role, id_siege)
SELECT e.id_antenne, TRIM(e.nom), TRIM(e.ville), 'SITE',
       (SELECT id_antenne FROM antenne WHERE role = 'SIEGE')
FROM ext_antenne e
WHERE TRIM(e.role) = 'site';

-- ----------------------------------------------------------------------------
-- 3. Chargement de BENEVOLE avec deduplication par email normalise
--    + tracabilite des 70 doublons dans BENEVOLE_DOUBLON
-- ----------------------------------------------------------------------------
INSERT INTO benevole (
    id_benevole, nom, prenom, email, telephone, ville, date_inscription, id_antenne
)
WITH classe AS (
    SELECT
        e.*,
        LOWER(REPLACE(TRIM(e.email), ' ', '')) AS email_norm,
        CASE
            WHEN TRIM(e.email) IS NULL THEN 1
            ELSE ROW_NUMBER() OVER (
                PARTITION BY LOWER(REPLACE(TRIM(e.email), ' ', ''))
                ORDER BY e.id_benevole
            )
        END AS rang
    FROM ext_benevole e
)
SELECT
    id_benevole,
    TRIM(nom),
    TRIM(prenom),
    CASE WHEN TRIM(email) IS NULL THEN NULL ELSE email_norm END,
    TRIM(telephone),
    TRIM(ville),
    TO_DATE(TRIM(date_inscription), 'YYYY-MM-DD'),
    id_antenne
FROM classe
WHERE rang = 1;

INSERT INTO benevole_doublon (id_benevole_doublon, email_source, id_benevole)
WITH classe AS (
    SELECT
        e.id_benevole,
        e.email,
        ROW_NUMBER() OVER (
            PARTITION BY LOWER(REPLACE(TRIM(e.email), ' ', ''))
            ORDER BY e.id_benevole
        ) AS rang,
        MIN(e.id_benevole) OVER (
            PARTITION BY LOWER(REPLACE(TRIM(e.email), ' ', ''))
        ) AS id_principal
    FROM ext_benevole e
    WHERE TRIM(e.email) IS NOT NULL
)
SELECT id_benevole, email, id_principal
FROM classe
WHERE rang > 1;

-- ----------------------------------------------------------------------------
-- 4. Chargement de MISSION (57 143 lignes)
-- ----------------------------------------------------------------------------
INSERT INTO mission (
    id_mission, libelle, categorie, debut, duree_minutes, capacite, prix_unitaire, id_antenne
)
SELECT
    id_mission,
    TRIM(libelle),
    LOWER(TRIM(categorie)),
    TO_TIMESTAMP(TRIM(debut), 'YYYY-MM-DD HH24:MI:SS'),
    duree_minutes,
    capacite,
    prix_unitaire,
    id_antenne
FROM ext_mission;

-- ----------------------------------------------------------------------------
-- 5. Rejet trace des operations non valides dans INSCRIPTION_REJET (358 lignes)
-- ----------------------------------------------------------------------------
INSERT INTO inscription_rejet (
    id_inscription, id_benevole, id_mission, date_inscription,
    nb_places, montant, statut, id_groupe, motif
)
SELECT
    e.id_inscription,
    e.id_benevole,
    e.id_mission,
    TO_DATE(TRIM(e.date_inscription), 'YYYY-MM-DD HH24:MI:SS'),
    e.nb_places,
    e.montant,
    TRIM(e.statut),
    TRIM(e.id_groupe),
    CASE
        WHEN m.id_mission IS NULL THEN 'MISSION_INEXISTANTE'
        WHEN e.montant < 0 THEN 'MONTANT_NEGATIF'
        WHEN TO_TIMESTAMP(TRIM(e.date_inscription), 'YYYY-MM-DD HH24:MI:SS') > m.debut THEN 'DATE_APRES_DEBUT'
    END AS motif
FROM ext_inscription e
LEFT JOIN mission m ON m.id_mission = e.id_mission
WHERE m.id_mission IS NULL
   OR e.montant < 0
   OR TO_TIMESTAMP(TRIM(e.date_inscription), 'YYYY-MM-DD HH24:MI:SS') > m.debut;

-- ----------------------------------------------------------------------------
-- 6. Chargement de GROUPE_INSCRIPTION (2 360 groupes valides)
-- ----------------------------------------------------------------------------
INSERT INTO groupe_inscription (id_groupe, date_creation)
SELECT
    TRIM(e.id_groupe) AS id_groupe,
    MIN(TO_TIMESTAMP(TRIM(e.date_inscription), 'YYYY-MM-DD HH24:MI:SS')) AS date_creation
FROM ext_inscription e
JOIN mission m ON m.id_mission = e.id_mission
WHERE TRIM(e.id_groupe) IS NOT NULL
  AND e.montant >= 0
  AND TO_TIMESTAMP(TRIM(e.date_inscription), 'YYYY-MM-DD HH24:MI:SS') <= m.debut
GROUP BY TRIM(e.id_groupe);

-- ----------------------------------------------------------------------------
-- 7. Chargement de INSCRIPTION (350 872 operations valides)
--    Reattachement des operations des doublons vers benevole_doublon.id_benevole
-- ----------------------------------------------------------------------------
INSERT INTO inscription (
    id_inscription, date_inscription, nb_places, montant, statut,
    id_benevole, id_mission, id_groupe
)
SELECT
    e.id_inscription,
    TO_TIMESTAMP(TRIM(e.date_inscription), 'YYYY-MM-DD HH24:MI:SS'),
    e.nb_places,
    e.montant,
    TRIM(e.statut),
    NVL(bd.id_benevole, e.id_benevole),
    e.id_mission,
    TRIM(e.id_groupe)
FROM ext_inscription e
JOIN mission m ON m.id_mission = e.id_mission
LEFT JOIN benevole_doublon bd ON bd.id_benevole_doublon = e.id_benevole
WHERE e.montant >= 0
  AND TO_TIMESTAMP(TRIM(e.date_inscription), 'YYYY-MM-DD HH24:MI:SS') <= m.debut;

COMMIT;

-- ----------------------------------------------------------------------------
-- 8. Controle rapide des volumes charges
-- ----------------------------------------------------------------------------
SELECT 'ANTENNE'            AS table_cible, COUNT(*) AS nb_lignes FROM antenne
UNION ALL
SELECT 'BENEVOLE',          COUNT(*) FROM benevole
UNION ALL
SELECT 'BENEVOLE_DOUBLON',  COUNT(*) FROM benevole_doublon
UNION ALL
SELECT 'MISSION',           COUNT(*) FROM mission
UNION ALL
SELECT 'GROUPE_INSCRIPTION',COUNT(*) FROM groupe_inscription
UNION ALL
SELECT 'INSCRIPTION',       COUNT(*) FROM inscription
UNION ALL
SELECT 'INSCRIPTION_REJET', COUNT(*) FROM inscription_rejet;
