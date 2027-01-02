// Validarea datelor, partea fără pagină: node tools/banc/test_validare.js
const assert = require('assert'), M = require('../../src/validare-motor.js');
const acum = Date.parse('2026-12-31T10:00:00Z'), bon = x => ({ id: 1, fel: 'transfer', ce: 'Transferuri', unitate: 'Magazin A', de_la: '2026-12-30', pana_la: '2026-12-30', randuri: ['a'], inca: 0, din_validare: true, termen: '2027-01-01T10:00:00Z', ...x }), d = (b, x) => ({ drept: 'EC', citit_la: 'x', bonuri: b, ...x });
// Ordinea: termen depășit, apoi de corectat, apoi deja semnalat.
assert.deepEqual(M.vlBonuri(d([bon({ id: 1, semnalat_la: 'x' }), bon({ id: 2 }), bon({ id: 3, termen: '2026-12-31T09:00:00Z' }), bon({ id: 4 })]), acum).map(b => b.id), [3, 2, 4, 1]);
// Fără termen stabilit, nimic nu e „depășit”.
for (const t of [null, undefined, 'de_stabilit']) assert.equal(M.vlBon(bon({ termen: t }), d([]), acum).tarziu, false);
// Conducerea numai citește; plata din casă fără poză și fișierele nu se pot accepta.
let b = M.vlBon(bon(), d([], { drept: 'GM' }), acum); assert.ok(!b.done && !b.ramane); b = M.vlBon(bon(), d([]), acum); assert.ok(b.done && b.ramane);
assert.equal(M.vlBon(bon({ fel: 'plata_casa' }), d([]), acum).ramane, false); assert.equal(M.vlBon(bon({ din_validare: false }), d([]), acum).ramane, false);
// Cel mult trei rânduri, restul se spune; bonul din fișier fără magazin nu scrie „null”.
b = M.vlBon(bon({ randuri: ['a', 'b', 'c', 'd'], inca: 2, unitate: null }), d([]), acum); assert.equal(b.randuri.length, 3); assert.equal(b.titlu, 'Transferuri'); assert.match(b.inca, /Mai sunt 2/);
assert.equal(M.vlPerioada({ de_la: '2026-12-01', pana_la: '2026-12-31' }), '1 dec – 31 dec'); assert.equal(M.vlPerioada({}), '');
// Ce nu s-a verificat nu devine „nimic de corectat”.
assert.equal(M.vlGol({ citit_la: null }), 'Verificarea nu a pornit încă'); assert.equal(M.vlGol({ citit_la: 'x', surse: [{ stare: 'eroare' }] }), 'O verificare nu a mers'); assert.equal(M.vlGol({ citit_la: 'x', surse: [{ stare: 'merge' }] }), 'Nimic de corectat');
const S = M.vlSurse({ surse: [{ ce: 'A', stare: 'merge', pana_la: '2026-12-30' }, { ce: 'B', stare: 'lipseste', text: 'nu ajunge' }, { ce: 'C', stare: 'eroare', text: 'nu a mers' }] }); assert.deepEqual(S.map(s => s.semn), ['gata', 'gol', 'inceput']); assert.equal(S[0].text, 'până pe 30 dec'); assert.ok(S[2].rau);
console.log('Validarea datelor: toate probele au trecut.');
