-- ============================================================================
-- Projet Data Storage Systems (SQL & NoSQL) - Groupe 06 : Banque alimentaire
-- Livrable L2 : Les 9 requetes de controle (C1 a C9)
-- A executer en tant que BANQUE sur FREEPDB1 (connexion banque/banque)
-- ============================================================================

-- C1 : Nombre de personnes distinctes (attendu : 21 263)
SELECT COUNT(*) AS c1_personnes_distinctes
FROM benevole;

-- C2 : Nombre d'operations non valides et repartition par motif (attendu : 358)
SELECT
    CASE WHEN GROUPING(motif) = 1 THEN 'TOTAL' ELSE motif END AS motif_rejet,
    COUNT(*) AS c2_nb_invalides
FROM inscription_rejet
GROUP BY ROLLUP(motif)
ORDER BY GROUPING(motif), c2_nb_invalides DESC;

-- C3 : Nombre d'operations valides confirmees (attendu : 323 496)
SELECT COUNT(*) AS c3_valides_confirmees
FROM inscription
WHERE statut = 'CONFIRMEE';

-- C4 : Jour avec le plus d'operations valides et leur nombre (attendu : 2026-11-15 / 7 956)
SELECT
    TO_CHAR(TRUNC(date_inscription), 'YYYY-MM-DD') AS c4_jour_pic,
    COUNT(*)                                       AS c4_nb_operations_valides
FROM inscription
GROUP BY TRUNC(date_inscription)
ORDER BY c4_nb_operations_valides DESC
FETCH FIRST 1 ROW ONLY;

-- C5 : Chiffre d'affaires de chaque site (valides confirmees)
SELECT
    a.id_antenne,
    a.nom          AS site,
    SUM(i.montant) AS c5_chiffre_affaires
FROM inscription i
JOIN mission m ON m.id_mission = i.id_mission
JOIN antenne a ON a.id_antenne = m.id_antenne
WHERE i.statut = 'CONFIRMEE'
GROUP BY a.id_antenne, a.nom
ORDER BY a.id_antenne;

-- C6 : Nombre de personnes ayant des operations valides sur >= 2 sites (attendu : 12 183)
SELECT COUNT(*) AS c6_personnes_multi_sites
FROM (
    SELECT i.id_benevole
    FROM inscription i
    JOIN mission m ON m.id_mission = i.id_mission
    GROUP BY i.id_benevole
    HAVING COUNT(DISTINCT m.id_antenne) >= 2
);

-- C7 : Nombre de missions en sur-reservation (attendu : 40)
SELECT COUNT(*) AS c7_missions_sur_reservation
FROM (
    SELECT m.id_mission, m.capacite, SUM(i.nb_places) AS places_confirmees
    FROM mission m
    JOIN inscription i ON i.id_mission = m.id_mission
    WHERE i.statut = 'CONFIRMEE'
    GROUP BY m.id_mission, m.capacite
    HAVING SUM(i.nb_places) > m.capacite
);

-- C8 : Nombre d'operations groupees engageant >= 2 sites (attendu : 1 631)
SELECT COUNT(*) AS c8_groupes_multi_sites
FROM (
    SELECT i.id_groupe
    FROM inscription i
    JOIN mission m ON m.id_mission = i.id_mission
    WHERE i.id_groupe IS NOT NULL
    GROUP BY i.id_groupe
    HAVING COUNT(DISTINCT m.id_antenne) >= 2
);

-- C9 : Nombre de places confirmees par categorie de mission
SELECT
    m.categorie      AS categorie,
    SUM(i.nb_places) AS c9_places_confirmees
FROM inscription i
JOIN mission m ON m.id_mission = i.id_mission
WHERE i.statut = 'CONFIRMEE'
GROUP BY m.categorie
ORDER BY c9_places_confirmees DESC;
