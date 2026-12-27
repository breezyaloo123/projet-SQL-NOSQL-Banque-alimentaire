#!/bin/bash
# L4 - anomalie de concurrence a deux sessions, puis correction.
# Prerequis : schema BANQUE charge (L1, L2), scripts 05 a 07 executes, conteneur oracle-bdd demarre.
# Usage : bash 09c_l4_concurrence_demo.sh [utilisateur/mot_de_passe]   (defaut : banque/banque)
export MSYS_NO_PATHCONV=1
CNX="${1:-banque/banque}@localhost/FREEPDB1"
HERE="$(cd "$(dirname "$0")" && pwd)"
sql() { docker exec -i oracle-bdd sqlplus -s "$CNX"; }
docker exec oracle-bdd true >/dev/null 2>&1 || { echo "ERREUR : le conteneur oracle-bdd ne tourne pas." >&2; exit 1; }

# La mission 990010 n'a qu'une place. Deux sessions veulent chacune la reserver (benevoles 1 et 2).
session() {  # $1 = id_benevole, $2 = pause avant validation (secondes)
sql <<SQL
SET FEEDBACK OFF SERVEROUTPUT ON
WHENEVER SQLERROR CONTINUE
BEGIN
  INSERT INTO inscription (id_inscription, date_inscription, nb_places, montant, statut, id_benevole, id_mission)
  VALUES (seq_inscription.NEXTVAL, SYSDATE, 1, 10, 'CONFIRMEE', $1, 990010);
  DBMS_OUTPUT.PUT_LINE('session benevole $1 : insertion acceptee');
  DBMS_SESSION.SLEEP($2);
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('session benevole $1 : COMMIT');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('session benevole $1 : refusee -> ' || SUBSTR(SQLERRM, 1, 110));
END;
/
EXIT
SQL
}
places() { echo "SELECT 'places confirmees sur la mission 990010 : ' || NVL(SUM(nb_places),0) || ' pour une capacite de 1' FROM inscription WHERE id_mission = 990010 AND statut = 'CONFIRMEE';" | sql | grep -v '^$' | grep -v "^---\|^'PLACES\|^'places.*'$" ; }
deux_sessions() { session 1 8 & sleep 3; session 2 0 & wait; }

echo "=== Preparation : mission 990010 (capacite 1)"
sql < "$HERE/09a_l4_concurrence_setup.sql" | grep -v '^$' | tail -1

echo; echo "=== 1. ANOMALIE : sans controle (trigger desactive), les deux sessions reussissent"
echo "ALTER TRIGGER trg_inscription_regles DISABLE;" | sql | grep -v '^$'
deux_sessions
places

echo; echo "=== 2. CORRECTION : trigger actif (verrou sur la mission, controle apres verrouillage)"
printf "ALTER TRIGGER trg_inscription_regles ENABLE;\nDELETE FROM inscription WHERE id_mission = 990010;\nCOMMIT;\n" | sql | grep -v '^$'
deux_sessions
places

echo; echo "=== Nettoyage"
sql < "$HERE/09b_l4_concurrence_cleanup.sql" | grep -v '^$' | tail -2
