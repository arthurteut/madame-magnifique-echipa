// Avansul la comanda clientului din magazin: node tools/banc/test_avans.js
const assert = require('assert'), { avMinim, avGresit } = require('../../src/avans-motor.js'); let nr = 0;
const proba = (n, f) => { try { f(); nr++; } catch (e) { process.exitCode = 1; console.log('PICAT', n, '\n', e.message); } };
proba('minimul: 20%, rotunjit în sus la ban, fără erori de virgulă', () => { assert.equal(avMinim(200, 20), 40); assert.equal(avMinim(99.99, 20), 20); assert.equal(avMinim(0.35, 20), 0.07); assert.equal(avMinim(577.2, 20), 115.44); for (let i = 1; i < 30000; i++) { const m = Math.round(avMinim(i / 100, 20) * 100); assert.ok(m * 5 >= i && (m - 1) * 5 < i, 'la ' + i); } });
proba('fără total se cere totalul; fără avans se spune minimul', () => { assert.equal(avGresit(null, 50, 20).camp, 'total'); assert.equal(avGresit(0, 0, 20).camp, 'total'); assert.match(avGresit(200, null, 20).text, /minim 40,00 lei/); });
proba('exact minimul trece, un ban mai puțin nu', () => { assert.equal(avGresit(200, 40, 20), null); assert.match(avGresit(200, 39.99, 20).text, /Mai trebuie 0,01 lei/); });
proba('totalul crește: se cere diferența', () => assert.match(avGresit(300, 40, 20).text, /minim este 60,00 lei. Mai trebuie 20,00 lei/));
proba('avans peste total: greșeală de scris', () => { assert.equal(avGresit(200, 2000, 20).camp, 'avans'); assert.equal(avGresit(200, 200, 20), null); });
proba('fără procent din bază nu se cere nimic', () => assert.equal(avGresit(null, null, undefined), null));
console.log(`avansul la magazin: ${nr} probe trecute${process.exitCode ? ', unele au picat' : ''}.`);
