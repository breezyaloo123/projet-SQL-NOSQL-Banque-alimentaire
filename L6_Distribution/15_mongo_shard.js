// L6 - Collection MongoDB shardée : inscriptions valides (export de 14_export_json.sql)
// Lancé par : mongosh --quiet --file 15_mongo_shard.js (sur mongos)
const fs = require('fs');
const base = db.getSiblingDB('banque');
base.inscription.drop();
base.inscription_source.drop();

// 1. Chargement dans une collection de travail non shardée (documents JSON ; les dates deviennent des dates MongoDB)
const lignes = fs.readFileSync('/tmp/inscriptions.jsonl', 'utf8').split('\n').filter(l => l.length > 0);
let lot = [];
for (const l of lignes) {
  const d = JSON.parse(l);
  d.date_inscription = new Date(d.date_inscription + 'Z');
  lot.push(d);
  if (lot.length === 5000) { base.inscription_source.insertMany(lot, { ordered: false }); lot = []; }
}
if (lot.length) base.inscription_source.insertMany(lot, { ordered: false });
print('Documents chargés : ' + base.inscription_source.countDocuments());

// 2. Répartition MESURÉE pour chaque clé candidate
function mesure(nom, cle) {
  const r = base.inscription_source.aggregate([
    { $group: { _id: cle, n: { $sum: 1 } } },
    { $group: { _id: null, valeurs: { $sum: 1 }, max: { $max: '$n' }, moy: { $avg: '$n' } } }
  ]).toArray()[0];
  print(nom.padEnd(14) + ' valeurs distinctes=' + String(r.valeurs).padStart(6) + '  max docs/valeur=' + String(r.max).padStart(6) + '  moyenne=' + r.moy.toFixed(1));
}
print('--- Clé candidate : cardinalité et plus grosse valeur');
mesure('site', '$site');
mesure('categorie', '$categorie');
mesure('id_benevole', '$id_benevole');
mesure('id_mission', '$id_mission');
print('--- Répartition par site (la clé "site" donnerait ces proportions sur 3 valeurs)');
base.inscription_source.aggregate([{ $group: { _id: '$site', n: { $sum: 1 } } }, { $sort: { n: -1 } }]).forEach(d => print(d._id.padEnd(10) + d.n + '  (' + (100 * d.n / base.inscription_source.countDocuments()).toFixed(1) + ' %)'));

// 3. Collection shardée, créée VIDE avec une clé hachée sur id_mission (6 chunks répartis d'emblée)
sh.enableSharding('banque');
sh.shardCollection('banque.inscription', { id_mission: 'hashed' }, false, { numInitialChunks: 6 });
base.inscription_source.aggregate([{ $merge: { into: 'inscription' } }]);
base.inscription_source.drop();
print('Collection banque.inscription shardée sur { id_mission: "hashed" } : ' + base.inscription.countDocuments() + ' documents');
