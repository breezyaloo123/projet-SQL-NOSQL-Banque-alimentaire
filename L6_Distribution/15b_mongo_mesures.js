// L6 - Mesures sur la collection shardée : répartition, requête ciblée / diffusée, panne d'un shard
const b = db.getSiblingDB('banque');
try { b.inscription.dropIndex({ id_benevole: 1 }); } catch (e) {}
print('--- Répartition par shard');
b.inscription.aggregate([{ $collStats: { storageStats: {} } }]).forEach(d => print(d.shard.padEnd(10) + ' documents=' + String(d.storageStats.count).padStart(7) + ' (' + (100 * d.storageStats.count / b.inscription.countDocuments()).toFixed(1) + ' %)  taille=' + (d.storageStats.size / 1048576).toFixed(1) + ' Mo'));
const ch = db.getSiblingDB('config').collections.findOne({ _id: 'banque.inscription' });
db.getSiblingDB('config').chunks.aggregate([{ $match: { uuid: ch.uuid } }, { $group: { _id: '$shard', chunks: { $sum: 1 } } }, { $sort: { _id: 1 } }]).forEach(d => print(d._id + ' chunks=' + d.chunks));
print('--- Requête sur la clé (id_mission) : ciblée sur un seul shard ?');
const e1 = b.inscription.find({ id_mission: 127 }).explain('executionStats');
print('stage = ' + e1.queryPlanner.winningPlan.stage + ' ; shards interrogés = ' + (e1.queryPlanner.winningPlan.shards || []).length + ' ; docs examinés = ' + e1.executionStats.totalDocsExamined + ' ; ms = ' + e1.executionStats.executionTimeMillis);
print('--- Requête hors clé (id_benevole) : diffusée à tous les shards ?');
const e2 = b.inscription.find({ id_benevole: 5094 }).explain('executionStats');
print('stage = ' + e2.queryPlanner.winningPlan.stage + ' ; shards interrogés = ' + (e2.queryPlanner.winningPlan.shards || []).length + ' ; docs examinés = ' + e2.executionStats.totalDocsExamined + ' ; ms = ' + e2.executionStats.executionTimeMillis);
print('--- Même requête hors clé, avec un index sur id_benevole');
b.inscription.createIndex({ id_benevole: 1 });
const e3 = b.inscription.find({ id_benevole: 5094 }).explain('executionStats');
print('stage = ' + e3.queryPlanner.winningPlan.stage + ' ; shards interrogés = ' + (e3.queryPlanner.winningPlan.shards || []).length + ' ; docs examinés = ' + e3.executionStats.totalDocsExamined + ' ; ms = ' + e3.executionStats.executionTimeMillis);
print('--- Chiffre d\'affaires par site (confirmées) : doit retrouver C5');
b.inscription.aggregate([{ $match: { statut: 'CONFIRMEE' } }, { $group: { _id: '$site', ca: { $sum: '$montant' } } }, { $sort: { _id: 1 } }]).forEach(d => print(d._id + ' ' + d.ca));
