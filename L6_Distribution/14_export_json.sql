-- L6/L7 - Export des inscriptions valides en JSON (une ligne par document) pour MongoDB
SET PAGESIZE 0 LINESIZE 1000 TRIMSPOOL ON FEEDBACK OFF HEADING OFF TERMOUT OFF
SPOOL /tmp/projet/resultats/inscriptions.jsonl
SELECT JSON_OBJECT('_id' VALUE i.id_inscription, 'id_benevole' VALUE i.id_benevole, 'id_mission' VALUE i.id_mission,
       'site' VALUE a.ville, 'categorie' VALUE m.categorie,
       'date_inscription' VALUE TO_CHAR(i.date_inscription, 'YYYY-MM-DD"T"HH24:MI:SS'),
       'nb_places' VALUE i.nb_places, 'montant' VALUE i.montant, 'statut' VALUE i.statut,
       'id_groupe' VALUE i.id_groupe ABSENT ON NULL)
FROM inscription i JOIN mission m ON m.id_mission = i.id_mission JOIN antenne a ON a.id_antenne = m.id_antenne;
SPOOL OFF
EXIT
