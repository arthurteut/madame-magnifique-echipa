// Pasul următor, cuvintele și câmpurile procedurii: node tools/banc/test_plan_lab.js
const a = require('assert'), M = require('../../src/plan-lab-motor.js');
const s = (cheie, clasa, conflict = null, raspuns = null, x = {}) => ({ cheie, produs: cheie, unitate: 'buc', cantitate: 10, clasa, conflict, motiv: conflict && 'motiv', raspuns, b2b: false, ...x }), P = (sarje, x = {}) => ({ sarje, capacitate: [], accept: null, comenzi_neverificate: false, ...x });
// Pașii: întâi ce nu ajunge, apoi raftul, apoi capacitatea, apoi planul.
const cap = { unitate: 'buc', cerut: 30, maxim: 20, peste: 10, lasat: false, propunere: null }, L = () => [s('A', 1, 'necunoscut'), s('B', 2, 'lipsa'), s('C', 4, 'necunoscut')];
let p = P(L(), { capacitate: [cap] }), q = M.lpPasi(p); a.equal(q.fel, 'unul'); a.equal(q.x.cheie, 'B'); a.deepEqual([q.nr, q.din], [1, 4]);
p.sarje[1].raspuns = 'false'; q = M.lpPasi(p); a.equal(q.fel, 'raft'); a.deepEqual(q.L.map(x => x.cheie), ['A', 'C']); a.deepEqual([q.nr, q.din], [2, 4]);
p.sarje[0].raspuns = p.sarje[2].raspuns = 'true'; q = M.lpPasi(p); a.equal(q.fel, 'peste'); a.equal(q.nr, 3); p.capacitate[0] = { ...cap, lasat: true }; q = M.lpPasi(p); a.equal(q.fel, 'accept'); a.deepEqual([q.nr, q.din], [4, 4]);
p.accept = { bun: true }; a.equal(M.lpPasi(p).fel, 'acceptat'); p.accept = { bun: false }; a.equal(M.lpPasi(p).fel, 'accept', 'comenzi schimbate: se acceptă din nou');
a.equal(M.lpPasi(P([])).fel, 'gol'); a.equal(M.lpPasi(P([s('A', 1, 'tarzie')])).fel, 'nimic'); a.equal(M.lpPasi(P([s('A', 1, 'tarzie'), s('B', 1)])).fel, 'accept', 'comanda târzie nu ține planul');
a.equal(M.lpPasi(P([s('A', 1)], { capacitate: [{ ...cap, maxim: null, peste: null }] })).fel, 'accept', 'capacitate de stabilit: nu e depășire');
// Ce nu se știe rămâne spus, niciodată zero.
const d = (plan, x = {}) => ({ plan, proceduri: [], fara_minim: 0, ...x }), k = x => M.lpNestiut(x).map(r => r.k);
a.deepEqual(k(d(P(L(), { capacitate: [{ ...cap, maxim: null, peste: null }], comenzi_neverificate: true }), { fara_minim: 2 })), ['capacitate', 'stoc', 'plata', 'minim', 'proceduri']);
a.match(M.lpNestiut(d(P([s('A', 1)], { capacitate: [{ ...cap, maxim: null }] })))[0].s, /nu știu dacă încape/); a.equal(M.lpObservat(null, 'buc'), ''); a.equal(M.lpCat(1.25, 'kg'), '1,25 kg');
const gol = { id: 1, nume: 'X', declansator: 'luni', pasi: null, criteriu: null, minute: null, statie: null, oameni: null, echipament: null, exceptie: null, dependente: null, produse: [] }, plin = { ...gol, pasi: ['a'], criteriu: 'c', minute: 5, statie: 's', oameni: 1, echipament: 'e', exceptie: {}, dependente: [], produse: [1] };
a.equal(M.lpProcLipsa(gol).length, 9); a.deepEqual(M.lpProcLipsa(plin), []); a.equal(M.lpValoare(gol, 'minute', [], []), 'de stabilit'); a.equal(M.lpValoare(plin, 'dependente', [], []), 'nimic'); a.equal(M.lpValoare(plin, 'exceptie', [], []), 'fără'); a.equal(M.lpValoare({ ...plin, exceptie: { peste: 3, unitate: 'kg', echipament: 'Robot' } }, 'exceptie', [], []), 'peste 3 kg: Robot');
// Zilele de mutare: clientul numai mai devreme, magazinul fără minim la fel.
const plus = (z, n) => { const x = new Date(z + 'T12:00:00Z'); x.setUTCDate(x.getUTCDate() + n); return x.toISOString().slice(0, 10); }, Z = l => M.lpZileMutare(l, '2027-01-12', '2027-01-11', plus);
a.deepEqual(Z({ magazin: false, mutabil: null }), ['2027-01-11']); a.deepEqual(Z({ magazin: true, mutabil: null }), ['2027-01-11']); a.equal(Z({ magazin: true, mutabil: 5 }).length, 8); a.equal(M.lpMaxim({ cantitate: 9, mutabil: 5 }, '2027-01-12', '2027-01-13'), 5); a.equal(M.lpMaxim({ cantitate: 9, mutabil: 5 }, '2027-01-12', '2027-01-11'), 9);
console.log('test_plan_lab: ok');
