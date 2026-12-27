#!/bin/sh
# L7 - Redis : réserver une place pendant le pic. Exécuté DANS le conteneur redis.
LUA="local r = tonumber(redis.call('GET', KEYS[1])); if r >= tonumber(ARGV[1]) then return redis.call('DECRBY', KEYS[1], ARGV[1]) else return -1 end"
echo "=== 1. Version non atomique (GET puis DECR) : 100 clients, 5 places"
redis-cli SET places:test 5 >/dev/null
for i in $(seq 1 100); do ( v=$(redis-cli GET places:test); if [ "$v" -gt 0 ]; then sleep 0.05; redis-cli DECR places:test >/dev/null; echo OK; fi ) & done | sort | uniq -c
wait; sleep 1; echo "places restantes : $(redis-cli GET places:test)  (négatif = sur-réservation)"
echo "=== 2. Version atomique (script Lua) : 100 clients, 5 places"
redis-cli SET places:test 5 >/dev/null
for i in $(seq 1 100); do ( r=$(redis-cli EVAL "$LUA" 1 places:test 1); if [ "$r" -ge 0 ]; then echo OK; fi ) & done | sort | uniq -c
wait; sleep 1; echo "places restantes : $(redis-cli GET places:test)"
echo "=== 3. Débit du script atomique (100 000 réservations, 50 clients, sur une mission à 1 000 000 de places)"
redis-cli SET places:debit 1000000 >/dev/null
redis-benchmark -q -n 100000 -c 50 EVAL "$LUA" 1 places:debit 1
echo "places restantes : $(redis-cli GET places:debit)"
echo "=== 4. Lecture des places d'une mission réelle (GET)"
redis-benchmark -q -n 100000 -c 50 GET places:127
redis-cli DEL places:test places:debit >/dev/null
