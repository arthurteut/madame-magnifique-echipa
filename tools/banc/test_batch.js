// Pașii batch-ului de croissant, fără pagină: node tools/banc/test_batch.js
const assert = require('assert'), M = require('../../src/batch-motor.js'), q = assert.deepEqual;
const nou = { name: '', day: '2027-01-08', score: '' };
// Un câmp = un pas; cheile rămân cele din bază, fiecare o singură dată.
q(new Set(M.JC_TOATE.map(c => c.k)).size, M.JC_TOATE.length); q(M.JC.length, 8);
q(M.jcPasi('reteta', nou, nou)[0], 'name'); assert.ok(!M.jcPasi('reteta', nou, nou).includes('day'), 'data de azi nu se întreabă'); q(M.jcUrmeaza(nou), 'reteta'); q(M.jcStare('reteta', nou), 'nou');
// Ce depinde de alt răspuns apare numai atunci.
const P = (e, v) => M.jcPasi(e, { ...nou }, { ...nou, ...v });
assert.ok(!P('reteta', {}).includes('yeastType')); assert.ok(P('reteta', { yeastWeight: '40' }).includes('yeastType')); assert.ok(!P('reteta', { yeastWeight: '0' }).includes('yeastType'));
assert.ok(P('coacere', { coacereAbur: 'da' }).includes('coacereDurataAbur')); assert.ok(!P('coacere', { coacereAbur: 'nu' }).includes('coacereDurataAbur'));
assert.ok(P('tourage', { tourageNrTururi: '3 simple' }).includes('tourageTur3Timp')); assert.ok(!P('tourage', { tourageNrTururi: '2 duble' }).includes('tourageTur3Timp'));
// Reluarea: de la primul lucru nescris; ce e scris înainte rămâne la „Înapoi”, ce e scris după nu se mai cere.
const mij = { ...nou, name: 'x', tempAmbient: '21', umiditateMediu: '', flourType: 'T65' }, L = M.jcPasi('reteta', mij, mij); q(L.slice(0, 4), ['name', 'day', 'tempAmbient', 'umiditateMediu']); assert.ok(!L.includes('flourType')); q(M.jcStare('reteta', mij), 'inceputa');
q(M.jcPasi('reteta', mij, { ...mij, umiditateMediu: '55' }).length, L.length, 'pasul nu dispare cât scrii');
q(M.jcPasiUnul('coacereAbur', { ...nou, coacereAbur: 'nu' }, { ...nou, coacereAbur: 'da' }), ['coacereAbur', 'coacereDurataAbur']); q(M.jcPasiUnul('flourWeight', nou, nou), ['flourWeight']);
// Numerele: lipsa nu e zero, 1.000 e o mie, numai temperatura coboară sub zero.
q(M.jcNumar(''), null); q(M.jcNumar('1.000'), 1000); q(M.jcNumar('7,5'), 7.5); q(M.jcNumar('7.5'), 7.5); q(M.jcNumar('-2', true), -2); assert.ok(Number.isNaN(M.jcNumar('-2'))); assert.ok(Number.isNaN(M.jcNumar('doi')));
assert.match(M.jcLipsa('eggWeight', {}), /Nu știu acum/); q(M.jcLipsa('eggWeight', { eggWeight: '0' }), ''); q(M.jcLipsa('eggWeight', { sarite: ['eggWeight'] }), ''); assert.match(M.jcLipsa('flourWeight', { flourWeight: 'un kil' }), /număr/); assert.match(M.jcLipsa('umiditateMediu', { umiditateMediu: '120' }), /100/); assert.match(M.jcLipsa('name', {}), /Fără nume/);
// Procentele: o greutate nescrisă nu intră ca zero.
const r = v => M.jcRapoarte(v).map(x => x[0]); q(r({ flourWeight: '1000', milkWeight: '300' }), []); q(M.jcViu('waterWeight', { flourWeight: '1000', milkWeight: '300', waterWeight: '200' }), ''); q(M.jcViu('eggWeight', { flourWeight: '1.000', milkWeight: '300', waterWeight: '200', eggWeight: '0' }), 'Hidratare (lichide / făină): 50%');
// În bază și înapoi: cheile și formele dinainte; o jumătate de număr nu pleacă.
const b = { name: 'B', day: '2027-01-08', score: 8, data: { flourWeight: '1000', coacereAbur: false, notes: 'a' } }; q(M.jcSchimbat(M.jcIes(M.jcIntra(b)), M.jcIes(M.jcIntra(b))), {}); q(M.jcIntra(b).coacereAbur, 'nu');
q(M.jcRand(b, M.jcSchimbat(M.jcIes(M.jcIntra(b)), M.jcIes({ ...M.jcIntra(b), flourWeight: '1.200', score: '9', notes: '' }))), { name: 'B', day: '2027-01-08', score: 9, data: { flourWeight: '1200', coacereAbur: false } });
assert.ok(!('flourWeight' in M.jcIes({ flourWeight: '12,' })));
// Pornit de la altul: rețeta rămâne, temperaturile se confirmă, rezultatul și observațiile nu trec.
const d = M.jcDin({ flourWeight: '1000', tempAmbient: '21', detrempeTempFinala: '24', tourageTur1Timp: '10:05', rezultatVolum: 'bun', notes: 'x', detrempeMethod: 'spirală' }, '2027-01-09'); q(d.flourWeight, '1000'); q(d.copiate, { tempAmbient: '21', detrempeMethod: 'spirală', detrempeTempFinala: '24' }); q(d.tempAmbient, undefined); q(d.notes, undefined); assert.match(M.jcArata(M.jcCamp('tempAmbient'), d), /21 °C, de confirmat/); q(M.jcStare('detrempe', d), 'nou');
q(M.jcIes({ ...d, tempAmbient: '22' }).copiate, { detrempeMethod: 'spirală', detrempeTempFinala: '24' });
// Cu fișă de lucru: se alege mărimea, cantitățile intră dintr-un singur răspuns, iar ce e în afara fișei se spune.
M.jcPuneFise([{ id: 'f', nume: 'F', activa: true, termene: { scosZi: 4 }, data: { marimi: [{ id: 'S', nume: 'Batch S', cantitati: { flourWeight: '1000', levainWeight: '100', eggWeight: '50' } }, { id: 'M', nume: 'Batch M', cantitati: { flourWeight: '2000', levainWeight: '200', eggWeight: '100' } }], repere: { detrempeTempFinala: { t: 'x', max: 25 }, dospireDurata: { min: 120, max: 150 }, scosZi: { semi: 's' } }, fara: ['tourageMethod'] } }]);
const face = (v, k, x) => { v[k] = x; M.jcAplica(k, v); return v; }; let w = { ...nou }; q(M.jcPasi('reteta', nou, w)[0], 'fisa'); face(w, 'fisa', 'f:S'); q(w.name, 'Batch S'); q(M.jcPasi('reteta', nou, w), ['fisa', 'tempAmbient', 'umiditateMediu', 'cantitati']);
face(w, 'cantitati', 'da'); q([w.flourWeight, w.eggWeight], ['1000', '50']); q(M.jcPasi('reteta', nou, w), ['fisa', 'tempAmbient', 'umiditateMediu', 'cantitati', 'maiaHranita']);
face(w, 'cantitati', 'nu'); face(w, 'schimbate', ['eggWeight']); q(w.eggWeight, ''); q(M.jcPasi('reteta', nou, w), ['fisa', 'tempAmbient', 'umiditateMediu', 'cantitati', 'schimbate', 'eggWeight', 'maiaHranita']); w.eggWeight = '60'; M.jcAplica('schimbate', w); q(w.eggWeight, '60');
q(M.jcPasiUnul('cantitati', { ...w, cantitati: 'da', schimbate: [] }, w), ['cantitati', 'schimbate', 'eggWeight']);
face(w, 'fisa', 'f:M'); q([w.flourWeight, w.cantitati, w.name], ['', '', 'Batch M'], 'altă mărime, alte cantități'); assert.ok(!M.jcVede('tourage', w).some(c => c.k === 'tourageMethod'));
q(M.jcPeste('detrempeTempFinala', { fisa: 'f:S', detrempeTempFinala: '26,5' }), 'Peste fișă: cel mult 25°C.'); q(M.jcPeste('detrempeTempFinala', { fisa: 'f:S', detrempeTempFinala: '25' }), ''); q(M.jcPeste('dospireDurata', { fisa: 'f:S', dospireDurata: '90' }), 'Sub fișă: cel puțin 120 min.'); q(M.jcPeste('detrempeTempFinala', { fisa: 'alta', detrempeTempFinala: '40' }), '');
q(M.jcPeste('scosZi', { fisa: 'f:S', congelatZi: '2027-01-08', scosZi: '2027-01-12' }), ''); assert.match(M.jcPeste('scosZi', { fisa: 'f:S', congelatZi: '2027-01-08', scosZi: '2027-01-13' }), /5 zile/);
const a = face({ ...nou }, 'fisa', 'alta'); assert.ok(M.jcPasi('reteta', nou, a).includes('flourWeight')); assert.ok(!M.jcPasi('reteta', nou, a).includes('cantitati'));
// Formarea: rebutul e cantitate și motiv, iar ora congelatorului se cere numai dacă merg la congelator.
const Z = v => M.jcVede('modelare', { ...nou, ...v }).map(c => c.k); assert.ok(Z({ rebutFormare: '200' }).includes('rebutMotiv')); assert.ok(!Z({ rebutFormare: '0' }).includes('rebutMotiv')); assert.ok(Z({ congelat: 'da' }).includes('congelatOra')); assert.ok(!Z({ congelat: 'nu' }).includes('congelatOra')); assert.match(M.jcLipsa('pozaCuptor', nou), /Fă poza sau apasă „Nu am poza”/); q(M.jcLipsa('pozaCuptor', { ...nou, pozaCuptor: 'batch/a.jpg' }), ''); assert.ok(!('pozaCuptor' in M.jcDin({ pozaCuptor: 'batch/a.jpg' }, '2027-01-09').copiate)); assert.ok(!('nrBucati' in M.jcDin({ nrBucati: '28' }, '2027-01-09').copiate));
console.log('batch-ul de croissant: toate probele de pași trecute');
