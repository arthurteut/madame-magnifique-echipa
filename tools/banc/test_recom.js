// Comanda magazinului, partea fără pagină: node tools/banc/test_recom.js
const assert = require('assert'), M = require('../../src/recom-motor.js'); let n = 0; const e = (a, b, m) => { assert.deepStrictEqual(a, b, m); n++; };
const l = x => ({ id: 1, unitate: 'buc', prognoza: 15.73, cantitate_baza: 15.73, buffer: 0, stoc: 4, tranzit: 0, recomandat: 12, minim_vitrina: null, necesar_vitrina: null, decizie: null, in_plan: null, ...x }), d = (L, x) => ({ rol: 'rl', deschis: true, pana_la: '2027-01-13', linii: L, ...x });
// Ce lipsește rămâne „de stabilit”, niciodată 0, și nu se aprobă.
const gol = l({ stoc: null, recomandat: null }); e(M.rcStare(gol), 'stoc'); e(M.rcCifra(gol), 'de stabilit'); e(M.rcDeAprobat(d([gol, l({ id: 2 }), l({ id: 3, prognoza: null, recomandat: null })])), [{ id: 2, ce: 'aprobat', recomandat: 12 }]); e(M.rcSub(gol), 'prognoză 15,73 · stoc nescris');
e(M.rcStare(l({ stoc: 0 })), 'aproba'); e(M.rcCifra(l({ recomandat: 0 })), '0'); e(M.rcCit(''), null); e(M.rcCit('0'), 0); e(M.rcCit('2,5'), 2.5); for (const x of ['x', '-1', '1.2.3']) assert.ok(Number.isNaN(M.rcCit(x)));
// Pașii.
e([d([l()], { pana_la: null }), d([]), d([gol]), d([gol, l()]), d([l({ decizie: { ce: 'aprobat', cantitate: 12, motiv: '' } })]), d([l()], { rol: 'gm' }), d([l()], { deschis: false })].map(M.rcPas), ['livrare', 'gol', 'stoc', 'hotaraste', 'gata', 'vede', 'vede']);
const nu = l({ decizie: { ce: 'aprobat', cantitate: 12, motiv: '' }, in_plan: { stare: 'refuzata', raspuns: 'lipsă unt' } }); e(M.rcPas(d([nu])), 'hotaraste'); e(M.rcSub(nu), 'Secția nu poate: lipsă unt');
// Minimul se spune numai când el dă cantitatea.
assert.match(M.rcSub(l({ minim_vitrina: 20, necesar_vitrina: 16, recomandat: 16 })), /minim în vitrină 20/); assert.doesNotMatch(M.rcSub(l({ minim_vitrina: 6, necesar_vitrina: 2 })), /minim/);
// Formularele: motivul este obligatoriu, bucățile sunt întregi.
e(M.rcForma(l(), 'respins', { motiv: ' ' }), { eroare: 'Scrie motivul.' }); e(M.rcForma(l(), 'modificat', { cantitate: '2,5', motiv: 'abc' }).eroare, 'Scrie cantitatea în cifre.'); e(M.rcForma(l(), 'modificat', { cantitate: '0', motiv: 'abc' }).linie.cantitate, 0);
e(M.rcForma(l(), 'buffer', { fel: 'procent', cantitate: '12,5', motiv: 'eveniment' }).linie, { id: 1, activ: true, fel: 'procent', valoare: 12.5, motiv: 'eveniment' }); assert.ok(M.rcForma(l(), 'buffer', { fel: 'cantitate', cantitate: '', motiv: 'abc' }).eroare); e(M.rcForma(l(), 'minim', { cantitate: '' }).linie, { id: 1, minim: null });
// Stocul, câte un produs: ce e pe drum se întreabă numai dacă nu se știe; „nu știu” e un răspuns, dar nu devine 0.
const S = d([l({ id: 1, stoc: null, tranzit: null }), l({ id: 2, stoc: null, tranzit: 0, tranzit_din: 'portal' }), l({ id: 3, decizie: { ce: 'aprobat' } })]); e(M.rcStocPasi(S).map(p => p.k), ['st-1', 'tr-1', 'st-2']); e(M.rcStocStart(S), {});
e(M.rcStocUrm(S, { 'st-1': '2' }, 'st-1'), 'tr-1'); e(M.rcStocUrm(S, { 'st-1': '2', 'st-2': '' }, 'st-2'), 'tr-1'); e(M.rcStocUrm(S, { 'st-1': '2', 'tr-1': '', 'st-2': '0' }, 'st-2'), null); e(M.rcStocLinii(S, { 'st-1': '', 'tr-1': '', 'st-2': '0' }), [{ id: 2, stoc: 0, tranzit: null }]);
e([M.rcStocLipsa('0'), M.rcStocLipsa('2,5'), M.rcStocLipsa('x')], ['', '', 'Scrie numai cifre.']); assert.match(M.rcStocLipsa(''), /Nu am/);
// Formularul, câte un răspuns pe ecran.
e(M.RC_FORMA.buffer, ['fel', 'cantitate', 'motiv']); e(M.rcFormaLipsa(l(), 'buffer', 'fel', {}), ''); e(M.rcFormaLipsa(l(), 'buffer', 'cantitate', { fel: 'cantitate', cantitate: '2,5' }), 'Scrie cât adaugi, în cifre.'); e(M.rcFormaLipsa(l(), 'buffer', 'cantitate', { fel: 'procent', cantitate: '2,5' }), ''); e(M.rcFormaLipsa(l(), 'modificat', 'motiv', { cantitate: '3', motiv: 'a' }), 'Scrie motivul.'); e(M.rcFormaLipsa(l(), 'modificat', 'cantitate', { cantitate: '3' }), '');
console.log(`comanda magazinului: ${n} probe trecute`);
