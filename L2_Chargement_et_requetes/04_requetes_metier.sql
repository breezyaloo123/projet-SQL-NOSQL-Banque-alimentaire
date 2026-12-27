-- ============================================================================
-- Projet Data Storage Systems (SQL & NoSQL) - Groupe 06 : Banque alimentaire
-- Livrable L2 : 10 requetes metier (incluant LEFT JOIN, HAVING, sous-requete
--               correllee, division relationnelle et fonction de fenetrage)
-- A executer en tant que BANQUE sur FREEPDB1 (connexion banque/banque)
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Q1 [JOINTURE EXTERNE - LEFT JOIN]
-- Enonce : Pour chaque site regional, afficher le nombre total de missions
--          planifiees, le nombre de missions sans aucune inscription confirmee,
--          et le taux de remplissage moyen (y compris les missions vides).
-- ----------------------------------------------------------------------------
SELECT
    a.nom AS site,
    COUNT(m.id_mission) AS nb_missions,
    SUM(CASE WHEN NVL(occ.places_confirmees, 0) = 0 THEN 1 ELSE 0 END) AS missions_sans_inscrit,
    ROUND(AVG(NVL(occ.places_confirmees, 0) / m.capacite) * 100, 2) AS taux_remplissage_moy_pct
FROM antenne a
JOIN mission m ON m.id_antenne = a.id_antenne
LEFT JOIN (
    SELECT id_mission, SUM(nb_places) AS places_confirmees
    FROM inscription
    WHERE statut = 'CONFIRMEE'
    GROUP BY id_mission
) occ ON occ.id_mission = m.id_mission
WHERE a.role = 'SITE'
GROUP BY a.nom
ORDER BY a.nom;

-- ----------------------------------------------------------------------------
-- Q2 [HAVING]
-- Enonce : Lister les 10 missions les plus fortement en sur-reservation
--          (places confirmees strictement superieures a la capacite), avec
--          le site, la categorie, la capacite, les places confirmees et l'ecart.
-- ----------------------------------------------------------------------------
SELECT
    m.id_mission,
    a.nom AS site,
    m.categorie,
    m.capacite,
    SUM(i.nb_places) AS places_confirmees,
    SUM(i.nb_places) - m.capacite AS depassement
FROM mission m
JOIN antenne a ON a.id_antenne = m.id_antenne
JOIN inscription i ON i.id_mission = m.id_mission
WHERE i.statut = 'CONFIRMEE'
GROUP BY m.id_mission, a.nom, m.categorie, m.capacite
HAVING SUM(i.nb_places) > m.capacite
ORDER BY depassement DESC, m.id_mission
FETCH FIRST 10 ROWS ONLY;

-- ----------------------------------------------------------------------------
-- Q3 [SOUS-REQUETE CORRELLEE]
-- Enonce : Compter, par antenne de rattachement, le nombre de benevoles dont
--          le total d'inscriptions confirmees est strictement superieur a la
--          moyenne des benevoles de leur propre antenne.
-- ----------------------------------------------------------------------------
WITH stats_benevole AS (
    SELECT
        b.id_benevole,
        b.id_antenne,
        COUNT(i.id_inscription) AS nb_confirmees
    FROM benevole b
    LEFT JOIN inscription i
        ON i.id_benevole = b.id_benevole
       AND i.statut = 'CONFIRMEE'
    GROUP BY b.id_benevole, b.id_antenne
)
SELECT
    a.nom AS antenne_rattachement,
    COUNT(*) AS nb_benevoles_au_dessus_moyenne,
    ROUND(AVG(sb.nb_confirmees), 2) AS moyenne_groupe_actif
FROM stats_benevole sb
JOIN antenne a ON a.id_antenne = sb.id_antenne
WHERE sb.nb_confirmees > (
    SELECT AVG(sb2.nb_confirmees)
    FROM stats_benevole sb2
    WHERE sb2.id_antenne = sb.id_antenne
)
GROUP BY a.nom
ORDER BY a.nom;

-- ----------------------------------------------------------------------------
-- Q4 [DIVISION RELATIONNELLE]
-- Enonce : Trouver les benevoles polyvalents ayant au moins une inscription
--          confirmee dans TOUTES les categories de missions (collecte, tri,
--          distribution, transport) ; afficher le total.
-- ----------------------------------------------------------------------------
SELECT COUNT(*) AS nb_benevoles_toutes_categories
FROM (
    SELECT i.id_benevole
    FROM inscription i
    JOIN mission m ON m.id_mission = i.id_mission
    WHERE i.statut = 'CONFIRMEE'
    GROUP BY i.id_benevole
    HAVING COUNT(DISTINCT m.categorie) = (
        SELECT COUNT(DISTINCT categorie) FROM mission
    )
);

-- ----------------------------------------------------------------------------
-- Q5 [FONCTION DE FENETRAGE - DENSE_RANK OVER PARTITION BY]
-- Enonce : Identifier le Top 3 des benevoles les plus actifs (en nombre
--          d'inscriptions confirmees) pour chaque antenne de rattachement.
-- ----------------------------------------------------------------------------
WITH classement AS (
    SELECT
        a.nom AS antenne,
        b.id_benevole,
        b.nom || ' ' || b.prenom AS benevole,
        COUNT(i.id_inscription) AS nb_confirmees,
        DENSE_RANK() OVER (
            PARTITION BY a.nom
            ORDER BY COUNT(i.id_inscription) DESC, b.id_benevole ASC
        ) AS rang_antenne
    FROM benevole b
    JOIN antenne a ON a.id_antenne = b.id_antenne
    JOIN inscription i ON i.id_benevole = b.id_benevole
    WHERE i.statut = 'CONFIRMEE'
    GROUP BY a.nom, b.id_benevole, b.nom, b.prenom
)
SELECT antenne, rang_antenne, id_benevole, benevole, nb_confirmees
FROM classement
WHERE rang_antenne <= 3
ORDER BY antenne, rang_antenne, id_benevole;

-- ----------------------------------------------------------------------------
-- Q6 [ANALYSE DU PIC DE TRAFIC - Collecte nationale annuelle]
-- Enonce : Comparer le volume d'inscriptions valides et le CA du jour de pic
--          (2026-11-15) a la moyenne journaliere des autres jours.
-- ----------------------------------------------------------------------------
WITH par_jour AS (
    SELECT
        TRUNC(date_inscription) AS jour,
        COUNT(*) AS nb_ops,
        SUM(CASE WHEN statut = 'CONFIRMEE' THEN montant ELSE 0 END) AS ca_jour
    FROM inscription
    GROUP BY TRUNC(date_inscription)
)
SELECT
    CASE WHEN jour = DATE '2026-11-15' THEN 'Pic (2026-11-15)' ELSE 'Autres jours (moyenne)' END AS periode,
    COUNT(*) AS nb_jours,
    ROUND(AVG(nb_ops), 2) AS ops_par_jour,
    ROUND(AVG(ca_jour), 2) AS ca_par_jour
FROM par_jour
GROUP BY CASE WHEN jour = DATE '2026-11-15' THEN 'Pic (2026-11-15)' ELSE 'Autres jours (moyenne)' END;

-- ----------------------------------------------------------------------------
-- Q7 [TAUX D'ANNULATION PAR SITE ET CATEGORIE]
-- Enonce : Calculer le nombre d'inscriptions confirmees, annulees et le taux
--          d'annulation (%) pour chaque couple (site, categorie de mission).
-- ----------------------------------------------------------------------------
SELECT
    a.nom AS site,
    m.categorie,
    SUM(CASE WHEN i.statut = 'CONFIRMEE' THEN 1 ELSE 0 END) AS nb_confirmees,
    SUM(CASE WHEN i.statut = 'ANNULEE'   THEN 1 ELSE 0 END) AS nb_annulees,
    ROUND(
        SUM(CASE WHEN i.statut = 'ANNULEE' THEN 1 ELSE 0 END) * 100 / COUNT(*),
        2
    ) AS taux_annulation_pct
FROM inscription i
JOIN mission m ON m.id_mission = i.id_mission
JOIN antenne a ON a.id_antenne = m.id_antenne
GROUP BY a.nom, m.categorie
ORDER BY a.nom, taux_annulation_pct DESC;

-- ----------------------------------------------------------------------------
-- Q8 [MOBILITE INTER-ANTENNES DES BENEVOLES]
-- Enonce : Mesurer la part des inscriptions confirmees realisees sur un site
--          different de l'antenne de rattachement du benevole.
-- ----------------------------------------------------------------------------
SELECT
    a_ratt.nom AS antenne_rattachement,
    COUNT(*) AS total_confirmees,
    SUM(CASE WHEN m.id_antenne <> b.id_antenne THEN 1 ELSE 0 END) AS hors_antenne,
    ROUND(
        SUM(CASE WHEN m.id_antenne <> b.id_antenne THEN 1 ELSE 0 END) * 100 / COUNT(*),
        2
    ) AS part_mobilite_pct
FROM inscription i
JOIN benevole b ON b.id_benevole = i.id_benevole
JOIN mission m  ON m.id_mission  = i.id_mission
JOIN antenne a_ratt ON a_ratt.id_antenne = b.id_antenne
WHERE i.statut = 'CONFIRMEE'
GROUP BY a_ratt.nom
ORDER BY part_mobilite_pct DESC;

-- ----------------------------------------------------------------------------
-- Q9 [ANALYSE DES OPERATIONS GROUPEES MULTI-SITES]
-- Enonce : Repartir les operations groupees valides selon le nombre de sites
--          distincts engages (1, 2 ou 3 sites) avec leur nombre moyen de
--          missions et leur montant confirme moyen.
-- ----------------------------------------------------------------------------
WITH stats_groupe AS (
    SELECT
        i.id_groupe,
        COUNT(DISTINCT m.id_antenne) AS nb_sites,
        COUNT(*) AS nb_missions,
        SUM(CASE WHEN i.statut = 'CONFIRMEE' THEN i.montant ELSE 0 END) AS montant_confirme
    FROM inscription i
    JOIN mission m ON m.id_mission = i.id_mission
    WHERE i.id_groupe IS NOT NULL
    GROUP BY i.id_groupe
)
SELECT
    nb_sites,
    COUNT(*) AS nb_groupes,
    ROUND(AVG(nb_missions), 2) AS moy_missions_par_groupe,
    ROUND(AVG(montant_confirme), 2) AS moy_montant_confirme
FROM stats_groupe
GROUP BY nb_sites
ORDER BY nb_sites;

-- ----------------------------------------------------------------------------
-- Q10 [EVOLUTION TRIMESTRIELLE CUMULEE DU CA PAR SITE - SUM OVER]
-- Enonce : Afficher le chiffre d'affaires trimestriel confirme de chaque site
--          et son cumul progressif dans le temps (fonction de fenetrage).
-- ----------------------------------------------------------------------------
WITH ca_trim AS (
    SELECT
        a.nom AS site,
        TO_CHAR(i.date_inscription, 'YYYY-"T"Q') AS trimestre,
        SUM(i.montant) AS ca_trimestriel
    FROM inscription i
    JOIN mission m ON m.id_mission = i.id_mission
    JOIN antenne a ON a.id_antenne = m.id_antenne
    WHERE i.statut = 'CONFIRMEE'
    GROUP BY a.nom, TO_CHAR(i.date_inscription, 'YYYY-"T"Q')
)
SELECT
    site,
    trimestre,
    ca_trimestriel,
    SUM(ca_trimestriel) OVER (
        PARTITION BY site
        ORDER BY trimestre
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS ca_cumule
FROM ca_trim
ORDER BY site, trimestre;
