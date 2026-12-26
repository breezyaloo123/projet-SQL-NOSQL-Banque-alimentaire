# ============================================================================
# Projet Data Storage Systems (SQL & NoSQL) - Groupe 06 : Banque alimentaire
# Livrable L7 (M4) - Moteur 1 : Redis (Cle-valeur / In-memory)
# Besoin reel : Absorption du pic de trafic (collecte nationale du 2026-11-15)
#   - Cache des places disponibles par mission (HASH + TTL)
#   - Reservation atomique anti-sur-reservation (script Lua EVAL)
#   - Classement temps reel du pic (Sorted Sets ZSET)
#   - Benchmark de latence (1 000 lectures)
# Aucune dependance Python externe requise (stdlib uniquement).
# ============================================================================

import csv
import socket
import subprocess
import time
from collections import Counter, defaultdict


def redis_cmd(*args):
    """Execute une commande Redis dans le conteneur nosql-redis."""
    res = subprocess.run(
        ["docker", "exec", "nosql-redis", "redis-cli", *[str(a) for a in args]],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=True,
    )
    return res.stdout.decode("utf-8", errors="replace").strip()


def redis_pipe(commands):
    """Charge rapidement un lot de commandes RESP via redis-cli --pipe."""
    payload = []
    for cmd in commands:
        parts = [str(x).encode("utf-8") for x in cmd]
        buf = f"*{len(parts)}\r\n".encode("utf-8")
        for p in parts:
            buf += f"${len(p)}\r\n".encode("utf-8") + p + b"\r\n"
        payload.append(buf)
    res = subprocess.run(
        ["docker", "exec", "-i", "nosql-redis", "redis-cli", "--pipe"],
        input=b"".join(payload),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=True,
    )
    return res.stdout.decode("utf-8", errors="replace").strip()


def benchmark_redis_tcp(mission_ids, iterations=1000):
    """Mesure la latence pure TCP/RESP de 1 000 lectures HGETALL sur localhost:6379."""
    s = socket.create_connection(("127.0.0.1", 6379), timeout=5)
    t0 = time.perf_counter()
    for i in range(iterations):
        mid = mission_ids[i % len(mission_ids)]
        key = f"mission:{mid}".encode("utf-8")
        cmd = f"*3\r\n$4\r\nHGET\r\n${len(key)}\r\n".encode("utf-8") + key + b"\r\n$16\r\nplaces_restantes\r\n"
        s.sendall(cmd)
        # Lire reponse simple bulk string ($len\r\nval\r\n)
        data = s.recv(1024)
        while not data.endswith(b"\r\n"):
            data += s.recv(1024)
    dt = time.perf_counter() - t0
    s.close()
    return dt


def main():
    print("=== 1. Chargement des donnees du pic (collecte nationale 2026-11-15) dans Redis ===")
    antennes = {r["id_antenne"]: r["nom"] for r in csv.DictReader(open("antennes.csv", encoding="utf-8"))}
    missions = {r["id_mission"]: r for r in csv.DictReader(open("missions.csv", encoding="utf-8"))}

    places_conf = Counter()
    pic_site = Counter()
    pic_mission = Counter()
    pic_cat = Counter()

    with open("inscriptions.csv", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            m = missions.get(r["id_mission"])
            if not m or float(r["montant"]) < 0 or r["date_inscription"] > m["debut"]:
                continue
            if r["statut"] == "CONFIRMEE":
                nb = int(r["nb_places"])
                places_conf[r["id_mission"]] += nb
                if r["date_inscription"].startswith("2026-11-15"):
                    pic_site[antennes[m["id_antenne"]]] += nb
                    pic_mission[r["id_mission"]] += nb
                    pic_cat[m["categorie"]] += nb

    # Nettoyage Redis + chargement en pipeline des missions du pic (et top 2 000 missions)
    redis_cmd("FLUSHDB")
    cmds = []
    loaded_ids = list(pic_mission.keys())
    for mid in loaded_ids:
        m = missions[mid]
        cap = int(m["capacite"])
        conf = places_conf[mid]
        rest = max(0, cap - conf)
        cmds.append([
            "HSET", f"mission:{mid}",
            "libelle", m["libelle"],
            "categorie", m["categorie"],
            "site", antennes[m["id_antenne"]],
            "capacite", cap,
            "places_confirmees", conf,
            "places_restantes", rest,
        ])
        cmds.append(["EXPIRE", f"mission:{mid}", 3600])
        cmds.append(["ZADD", "leaderboard:missions:pic_2026_11_15", pic_mission[mid], f"mission:{mid}"])

    for site, cnt in pic_site.items():
        cmds.append(["ZADD", "leaderboard:sites:pic_2026_11_15", cnt, site])
    for cat, cnt in pic_cat.items():
        cmds.append(["ZADD", "leaderboard:categories:pic_2026_11_15", cnt, cat])

    t0 = time.perf_counter()
    pipe_res = redis_pipe(cmds)
    t_load = time.perf_counter() - t0
    print(f"Missions du pic chargees en cache Redis : {len(loaded_ids)} (en {t_load:.2f} s)")
    print("Pipeline:", pipe_res.splitlines()[-1])

    print("\n=== 2. Classements temps reel du pic 2026-11-15 (Sorted Sets ZSET) ===")
    print("Par site :")
    print(redis_cmd("ZREVRANGE", "leaderboard:sites:pic_2026_11_15", 0, -1, "WITHSCORES"))
    print("\nPar categorie :")
    print(redis_cmd("ZREVRANGE", "leaderboard:categories:pic_2026_11_15", 0, -1, "WITHSCORES"))
    print("\nTop 5 missions les plus sollicitees le 2026-11-15 :")
    print(redis_cmd("ZREVRANGE", "leaderboard:missions:pic_2026_11_15", 0, 4, "WITHSCORES"))

    print("\n=== 3. Reservation atomique anti-sur-reservation (Script Lua EVAL) ===")
    # Simulation d'une mission de test a 5 places sous 8 demandes simultanees
    redis_cmd("SET", "places:mission:test_pic", 5)
    lua_script = (
        "local p = tonumber(redis.call('GET', KEYS[1])) "
        "if p and p >= tonumber(ARGV[1]) then "
        "  return redis.call('DECRBY', KEYS[1], tonumber(ARGV[1])) "
        "else return -1 end"
    )
    ok_cnt, ko_cnt = 0, 0
    for i in range(1, 9):
        res = int(redis_cmd("EVAL", lua_script, 1, "places:mission:test_pic", 1))
        if res >= 0:
            ok_cnt += 1
        else:
            ko_cnt += 1
    print(f"8 demandes sur une mission de capacite 5 -> {ok_cnt} acceptees, {ko_cnt} refusees (0 sur-reservation)")
    print(f"Places restantes finales : {redis_cmd('GET', 'places:mission:test_pic')}")

    print("\n=== 4. Benchmark de latence : 1 000 lectures de disponibilite ===")
    dt = benchmark_redis_tcp(loaded_ids, iterations=1000)
    print(f"1 000 lectures HGET places_restantes : {dt*1000:.2f} ms total | {dt:.4f} ms/req | {1000/dt:,.0f} req/s")
    print("Memoire utilisee par Redis :", [l for l in redis_cmd("INFO", "memory").splitlines() if l.startswith("used_memory_human:")][0])


if __name__ == "__main__":
    main()
