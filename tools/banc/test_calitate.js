// Controlul calității, fără pagină: node tools/banc/test_calitate.js
const a = require('assert'), M = require('../../src/calitate-motor.js');
const p = (id, fel, x = {}) => ({ id, cod: 'c' + id, titlu: 'P' + id, fel, critic: false, pana_la: null, scrise: [], ...x }), d = x => ({ puncte: [], aparate: [], limite: {}, proceduri: [], stare: { nestiut: [] }, stoc: [], rebut_neoperat: 0, ...x });
// Frigiderele, câte unul; fără listă, rândul rămâne și nu e pasul nimănui.
let R = M.qcRanduri(d({ puncte: [p(1, 'bifa'), p(2, 'aparate', { scrise: [{ id: 5, aparat: 8, valoare: -18 }] })], aparate: [{ id: 7, nume: 'A', limita: null }, { id: 8, nume: 'B', limita: null }] }));
a.deepEqual(R.map(r => [r.cheie, r.gata]), [['1', false], ['2:7', false], ['2:8', true]]); a.equal(M.qcMic(R[2]), '−18 °C');
R = M.qcRanduri(d({ puncte: [p(2, 'aparate')] })); a.equal(R[0].blocat, true); a.equal(R[0].gata, false); a.equal(M.qcUrm(R), null);
// Pasul critic cu oră trece în față.
a.equal(M.qcUrm(M.qcRanduri(d({ puncte: [p(1, 'bifa'), p(2, 'ora', { critic: true }), p(3, 'ora', { critic: true, pana_la: '06:00' })] }))).p.id, 3); a.equal(M.qcUrm(M.qcRanduri(d({ puncte: [p(1, 'bifa'), p(2, 'ora', { critic: true })] }))).p.id, 1);
// Limita lipsă nu e zero; zero e limită.
a.equal(M.qcLim(null, '°C'), 'limita este de stabilit'); a.equal(M.qcLim({ min: null, max: null }, '°C'), 'limita este de stabilit'); a.equal(M.qcLim({ min: 0, max: 4 }, '°C'), 'între 0 și 4 °C'); a.equal(M.qcLim({ max: 0 }, '°C'), 'cel mult 0 °C');
// Verde numai când spune baza.
a.deepEqual(M.qcStare({ stare: 'verde' }), ['verde', 'Verde']); a.equal(M.qcStare({ stare: 'altceva' })[0], 'galben'); a.equal(M.qcStare({ stare: 'abateri', abateri: 2 })[1], '2 abateri de lămurit');
// Batch-ul: maiaua și motivul numai când e nevoie; ce s-a sărit nu se mai cere pe loc, dar rămâne nescris.
a.equal(M.qcBatchUrm({}), 'maia'); a.ok(!M.qcCampuri({ maia: 'nu' }).includes('maiaTemp')); a.ok(M.qcCampuri({ maia: 'da' }).includes('maiaOra')); a.ok(!M.qcCampuri({ rebutFormare: '0' }).includes('rebutMotiv')); a.ok(M.qcCampuri({ rebutFormare: '3' }).includes('rebutMotiv'));
a.equal(M.qcBatchUrm({ maia: 'nu' }, ['framantareOra']), 'tempAluat'); a.equal(M.qcCampText({}, 'bucati'), 'nescris'); a.equal(M.qcCampText({ rebutFormare: '0' }, 'rebutFormare'), '0 buc'); a.equal(M.qcCampText({ tempAluat: '25,5' }, 'tempAluat'), '25,5 °C');
a.equal(M.qcLipsa('grade', 0), ''); a.equal(M.qcLipsa('grade', null), 'Scrie temperatura.'); a.equal(M.qcLipsa('grade', 900), 'Verifică temperatura.'); a.equal(M.qcLipsa('numar', 0), ''); a.equal(M.qcLipsa('numar', null), 'Scrie câte.');
a.equal(M.qcReguli(d({ aparate: [{ id: 1, nume: 'A', limita: null }], puncte: [p(4, 'miez')], proceduri: [{ id: 2, nume: 'X', limite: {} }] })).length, 6); a.equal(M.qcAuto(d({ stoc: ['X'], rebut_neoperat: 2, stare: { nestiut: ['y'] } })).length, 3);
console.log('test_calitate: ok');
