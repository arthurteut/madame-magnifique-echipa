// Probele motorului de mesaje (src/mesaje-motor.js), fără bază și fără browser: node tools/banc/test_mesaje.js
// Oamenii, produsele și mesajele sunt inventate.
const assert = require('assert'), { msCiteste, msProduse, msCatre, msCuvinte, msLinie } = require('../../src/mesaje-motor.js');
const D = { produse: [[1, 'Croissant cu unt'], [2, 'Croissant cu fistic'], [3, 'Daneză cu vanilie'], [4, 'Pâine cu maia'], [5, 'Tartă cu fructe'], [6, 'Pain au chocolat'], [7, 'Croissant cu cacao și vișine']].map(([id, nume]) => ({ id, nume, unitate: 'buc' })),
  oameni: [['a', 'Andrei Demo'], ['m', 'Maria Demo'], ['i', 'Ioana Unu'], ['j', 'Ioana Doi']].map(([id, nume]) => ({ id, nume })), invatate: {} };
let nr = 0; const proba = (n, f) => { try { f(); nr++; } catch (e) { console.error('PICAT:', n, '\n', e.message); process.exitCode = 1; } };
const fel = (t, d = D) => msCiteste(t, d).fel, linii = t => msCiteste(t, D).linii.map(msLinie).join(', ');
const MESAJE = { neconform: ['Am scos 3 croissante cu unt de la vânzare, erau arse', 'am aruncat doua tarte cu fructe, s-au stricat', 'Pâinea cu maia nu e coaptă, am dat jos 4 din vitrină', '2 daneze cu vanilie au căzut', 'pain au chocolat neconforme azi, 5 bucati', 'tarta are mucegai'],
  vitrina: ['Mai am nevoie de 10 croissante cu unt la vitrină', 'vitrina e goală', 'S-au terminat croissantele cu fistic, mai trimiteți 6', 'Ne trebuie 5 daneze cu vanilie', 'nu mai avem pâine cu maia'],
  necesar: ['Nu mai avem lapte', 'mai trebuie pungi mari și capace', 'De cumpărat: șervețele', 'am rămas fără detergent'], defect: ['Nu mai merge espressorul', 'Frigiderul nu răcește', 's-a oprit casa de marcat', 'pana de curent la magazin'],
  client: ['O clientă nemulțumită de tort', 'Un client a reclamat că a așteptat mult'], program: ['Întârzii 10 minute', 'mâine nu pot veni, sunt răcită', 'vreau să schimb tura cu cineva'],
  om: ['Spune-i lui Andrei că a venit coletul', 'Anunț-o pe Maria că ajung la 9', '@andrei ai lăsat cheia?', 'Mariei: cheia e la casă', 'Spune-le artizanilor că mâine e livrare mai devreme', 'transmite la laborator că vin la 7'] };
for (const [f, L] of Object.entries(MESAJE)) for (const t of L) proba(`${f}: ${t}`, () => assert.equal(fel(t), f, `${t} → ${JSON.stringify(msCiteste(t, D))}`));
proba('ce nu e clar se întreabă', () => { for (const t of ['bună dimineața', 'ok', 'a venit cineva', 'croissante', '']) assert.equal(fel(t), null, t); });
proba('cantitățile sunt cele scrise, niciodată inventate', () => {
  assert.equal(linii('Am scos 3 croissante cu unt și două tarte cu fructe'), '3 × Croissant cu unt, 2 × Tartă cu fructe'); assert.equal(linii('croissantele cu fistic s-au ars'), 'Croissant cu fistic');
  assert.equal(linii('10 croissante cu unt, 4 croissante cu fistic'), '10 × Croissant cu unt, 4 × Croissant cu fistic'); assert.equal(linii('6 croissante cu cacao si visine'), '6 × Croissant cu cacao și vișine'); assert.equal(linii('la ora 9 au ars croissantele cu unt'), 'Croissant cu unt'); assert.equal(linii('2 pain au chocolat'), '2 × Pain au chocolat');
});
proba('numele pe jumătate, bun la mai multe produse, nu se ghicește', () => { const [l] = msProduse('5 croissante arse', D.produse); assert.equal(l.id, null); assert.equal(l.cantitate, 5); assert.equal(l.variante.length, 3); });
proba('numele pe jumătate, bun la un singur produs, se recunoaște', () => assert.equal(linii('5 daneze arse'), '5 × Daneză cu vanilie'));
proba('omul: și la dativ, iar două nume la fel se aleg', () => { assert.equal(msCiteste('spune-i Mariei că vin', D).catre, 'm'); const r = msCiteste('spune-i Ioanei că vin', D); assert.equal(r.catre, null); assert.deepEqual(r.alege, ['i', 'j']); assert.equal(msCatre('spune la șofer că plecăm', D.oameni).rol, 'LOG'); });
proba('un nume pomenit nu face din mesaj un mesaj către om', () => assert.equal(fel('Andrei a scos 3 croissante cu unt, erau arse'), 'neconform'));
proba('un mesaj către om rămâne al omului, chiar dacă are produse în el', () => { const r = msCiteste('Spune-i lui Andrei să mai aducă 5 croissante cu unt', D); assert.ok(r.fel === 'om' || r.fel === null, JSON.stringify(r)); assert.equal(r.catre, 'a'); });
proba('nu se învață nume, cifre sau cuvinte de legătură', () => { const c = msCuvinte('Spune-i Mariei și lui Andrei că 0722 000 111 e la 12', D.oameni); assert.ok(!c.some(x => /mari|andre|\d/.test(x)), c.join()); });
proba('învață: după câteva corecții, același fel de mesaj merge singur unde trebuie', () => {
  const t = 'a ieșit fum de la tavă'; assert.equal(fel(t), null); const v = {}; for (const c of msCuvinte(t)) v[c] = { defect: 4 };
  assert.equal(fel(t, { ...D, invatate: v }), 'defect'); assert.equal(fel(t, { ...D, invatate: Object.fromEntries(Object.keys(v).map(c => [c, { defect: 1 }])) }), null, 'o singură dată nu ajunge');
});
proba('învățarea nu răstoarnă o regulă clară', () => assert.equal(fel('Am scos 3 croissante cu unt de la vânzare', { ...D, invatate: { croissant: { vitrina: 40 }, unt: { vitrina: 40 } } }), 'neconform'));
proba('urgent', () => { assert.equal(msCiteste('URGENT, nu merge cuptorul', D).urgent, true); assert.equal(msCiteste('nu merge cuptorul', D).urgent, false); });
if (!process.exitCode) console.log(`mesaje, motorul: ${nr} probe trecute`);
