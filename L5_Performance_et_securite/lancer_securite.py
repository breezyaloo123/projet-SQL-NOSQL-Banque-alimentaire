"""Execute 06_l5_securite.sql bloc par bloc, avec la connexion indiquee dans chaque bloc.

Usage : python lancer_securite.py [conteneur] [sortie.txt]
Prerequis : conteneur Oracle demarre, schema BANQUE charge (L1, L2), L4 et 05_l5_performance.sql executes.
"""
import re, subprocess, sys

conteneur = sys.argv[1] if len(sys.argv) > 1 else "oracle-bdd"
sortie = sys.argv[2] if len(sys.argv) > 2 else "resultats_l5_securite.txt"
texte = open("06_l5_securite.sql", encoding="utf-8").read()
blocs = re.split(r"(?m)^-- (?=@[SP]\d)", texte)[1:]
total_erreurs = 0
with open(sortie, "w", encoding="utf-8") as out:
    for bloc in blocs:
        nom = bloc.split()[0]
        bloc = "PROMPT " + bloc.split("\n", 1)[0] + "\n" + bloc.split("\n", 1)[1]
        m = re.search(r"connexion:\s*(\S+)", bloc)
        cnx = m.group(1)
        bloc = re.sub(r"(?m);[ \t]*--.*$", ";", bloc)
        commande = ["docker", "exec", "-i", conteneur, "sqlplus", "-s", cnx + "@localhost/FREEPDB1"]
        script = "SET ECHO OFF FEEDBACK ON SERVEROUTPUT ON LINESIZE 200 PAGESIZE 100\n" + bloc + "\nEXIT\n"
        r = subprocess.run(
            commande,
            input=script, capture_output=True, text=True, encoding="utf-8", errors="replace")
        erreurs = len(re.findall(r"ORA-|SP2-|PLS-", r.stdout + r.stderr))
        total_erreurs += erreurs
        out.write("=== %s (%s) : %d erreur(s)\n%s\n" % (nom, cnx, erreurs, r.stdout))
        print("%s %-22s %d erreur(s)" % (nom, cnx, erreurs))
print("Termine :", total_erreurs, "erreur(s) au total ; sortie dans", sortie)
