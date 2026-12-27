-- ============================================================================
-- Projet Data Storage Systems (SQL & NoSQL) - Groupe 06 : Banque alimentaire
-- Livrable L2 (etape 1/2) : Creation du repertoire Oracle pour les CSV
-- A executer en tant que SYSTEM sur FREEPDB1 (connexion BDD-system)
-- Prealable : copier les 4 fichiers CSV dans /tmp/csv du conteneur oracle-bdd
-- ============================================================================

CREATE OR REPLACE DIRECTORY dir_csv_g06 AS '/tmp/csv';
GRANT READ, WRITE ON DIRECTORY dir_csv_g06 TO banque;
