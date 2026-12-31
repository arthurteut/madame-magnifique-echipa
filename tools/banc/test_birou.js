// Pașii foilor de birou și conducere, fără pagină: node tools/banc/test_birou.js
const assert = require('assert'), M = require('../../src/birou-motor.js'), q = assert.deepEqual;
const C = [{ n: 'a', cere: 'Scrie a.', bun: t => t.length < 2 ? 'Prea scurt.' : '' }, { n: 'b', cere: 'Scrie b.', gol: 'Nu știu acum', daca: v => v.a !== 'nu' }, { n: 'c', plus: 'Ceva în plus' }];
// O foaie nouă: ce e obligatoriu, apoi „Mai trebuie spus ceva?”, apoi numai ce a bifat omul.
q(M.boPasi(C, { a: 'da' }), ['a', 'b', 'plus']); q(M.boPasi(C, { a: 'nu', plus: ['c'] }), ['a', 'plus', 'c']);
q(M.boLipsa(C, 'a', {}), 'Scrie a.'); q(M.boLipsa(C, 'a', { a: 'x' }), 'Prea scurt.'); q(M.boLipsa(C, 'b', {}), 'Scrie b.'); q(M.boLipsa(C, 'b', { fara: ['b'] }), '', '„Nu știu acum” este un răspuns'); q(M.boLipsa(C, 'plus', {}), '');
// La o schimbare: numai ce a ales; ce lipsește deja se cere oricum, iar pasul nu dispare cât timp omul scrie.
const v = { a: 'text', b: '', ce: ['a'] }; v.cer = M.boCer(C, v); q(v.cer, ['b']); q(M.boPasi(C, v, { ce: true }), ['ce', 'a', 'b']); v.b = 'x'; q(M.boPasi(C, v, { ce: true }), ['ce', 'a', 'b']);
q(M.boLipsa(C, 'ce', { ce: [], cer: [] }), 'Alege ce schimbi.'); q(M.boLipsa(C, 'ce', { ce: [], cer: ['b'] }), '');
// Numerele: gol nu este zero, iar ce nu e număr nu trece.
q(M.boNr('12.500,50 lei'), 12500.5); q(M.boNr('12500,5'), 12500.5); q(M.boNr('1.234'), 1234); q(M.boNr('7.5'), 7.5); q(M.boNr(''), null); q(M.boNr('0'), 0); assert.ok(Number.isNaN(M.boNr('doi'))); assert.ok(Number.isNaN(M.boNr('-3')));
q(M.boPoz(0, 100, 'x')('101'), 'x'); q(M.boPoz(0, 100, 'x')('abc'), 'x'); q(M.boIntreg(0, 9, 'x')('2,5'), 'x'); q(M.boIntreg(0, 9, 'x')('2'), '');
// Comanda B2B: ce știe fișa clientului nu se mai întreabă; locul de pregătire numai la patiserie.
const o = { magazine: true, laMagazin: 'patiserie' }, P = ['p', 'q', 'mai'], b = x => ({ fel: 'b2b', linii: [{ sectie: 'patiserie' }], ...x });
q(M.boComandaPasi(b({}), P, o), ['firma', 'zi', 'livrare', 'ora', ...P, 'pregatit', 'plus']); q(M.boComandaPasi(b({ stie: { livrare: true, ora: true, pregatit: true } }), P, o), ['firma', 'zi', ...P, 'plus']);
q(M.boComandaPasi(b({ linii: [{ sectie: 'brutarie' }], stie: { livrare: true, ora: true } }), P, o), ['firma', 'zi', ...P, 'plus']); q(M.boComandaPasi(b({ raspuns: 'nu' }), P, { ...o, wa: true, raspuns: true }), ['raspuns'], 'o propunere respinsă nu mai întreabă nimic');
// Bonusul: motivul se cere la „neîndeplinit” și când răspunsul contrazice fișele; ce nu e evaluat nu pleacă.
const K = [{ cheie: 'proceduri', nume: 'P', auto: 'proceduri', propunere: false }, { cheie: 'x', nume: 'X' }], pasi = v => M.boPasi(M.boCriterii(K), v);
q(pasi({ 'k:proceduri': '1', 'k:x': '1' }), ['k:proceduri', 'n:proceduri', 'k:x']); q(pasi({ 'k:proceduri': '0', 'k:x': '0' }), ['k:proceduri', 'n:proceduri', 'k:x', 'n:x']);
q(M.boCriteriiValori(K, { 'k:proceduri': '1', 'n:proceduri': 'verificat pe loc' }), { proceduri: { ok: true, nota: 'verificat pe loc' } });
console.log('foile de birou: toate probele de pași trecute');
