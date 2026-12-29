// Probele motorului de mesaje (src/mesaje-motor.js), fără bază și fără browser: node tools/banc/test_mesaje.js
// Oamenii, produsele și mesajele sunt inventate.
const assert = require('assert'), { msCiteste, msProduse, msCatre, msCuvinte, msLinie, msGestiune, msScoase, msCat, msMotiv } = require('../../src/mesaje-motor.js');
const D = { produse: [[1, 'Croissant cu unt'], [2, 'Croissant cu fistic'], [3, 'Daneză cu vanilie'], [4, 'Pâine cu maia'], [5, 'Tartă cu fructe'], [6, 'Pain au chocolat'], [7, 'Croissant cu cacao și vișine']].map(([id, nume]) => ({ id, nume, unitate: 'buc' })),
  oameni: [['a', 'Andrei Demo'], ['m', 'Maria Demo'], ['i', 'Ioana Unu'], ['j', 'Ioana Doi']].map(([id, nume]) => ({ id, nume })), invatate: {},
  // în ordinea vândute → mai puțin vândute, cum vin din gestiune
  gestiune: msGestiune([['901', 'CROISSANT UNT 65gr'], ['902', 'PAINE ALBA CU MAIA 100', 'kg'], ['903', 'CROISSANT CU CIOCOLATA SI VISINE 110gr'], ['904', 'Pain choco chocolat'], ['905', 'Mini Joffre cu ciocolata'], ['906', 'ESPRESSO'], ['907', 'ESPRESSO DUBLU'], ['908', 'Focaccine 90'], ['909', 'Focaccine 110'], ['910', 'SARATELE PARMEZAN', 'kg'],
    ['911', 'Pain au chocolat'], ['912', 'PAINE ALBA CU NUCA MAIA 100', 'kg'], ['913', 'Tort Joffre', 'kg'], ['914', 'Daneza vanilie si afine'], ['915', 'MINI BABKA CU MERE SI SCORTISOARA'], ['916', 'CROISSANT FISTIC REV3'], ['917', 'Le CLUB'], ['918', 'Pate cu branza'], ['919', 'Pate cu spanac si feta']].map(([cod, nume, unitate]) => ({ cod, nume, unitate: unitate || 'buc' }))) };
let nr = 0; const proba = (n, f) => { try { f(); nr++; } catch (e) { console.error('PICAT:', n, '\n', e.message); process.exitCode = 1; } };
const fel = (t, d = D) => msCiteste(t, d).fel, linii = t => msCiteste(t, D).linii.map(msLinie).join(', ');
const MESAJE = { neconform: ['Am scos 3 croissante cu unt de la vânzare, erau arse', 'am aruncat doua tarte cu fructe, s-au stricat', 'Pâinea cu maia nu e coaptă, am dat jos 4 din vitrină', '2 daneze cu vanilie au căzut', 'pain au chocolat neconforme azi, 5 bucati', 'tarta are mucegai', 'perisat azi: 4 croissante cu unt', 'rebut 2 daneze'],
  vitrina: ['Mai am nevoie de 10 croissante cu unt la vitrină', 'vitrina e goală', 'S-au terminat croissantele cu fistic, mai trimiteți 6', 'Ne trebuie 5 daneze cu vanilie', 'nu mai avem pâine cu maia', '2 daneze cu vanilie și 3 pain au chocolat la vitrină'],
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
// ----- Scos de la vânzare: codul, unitatea și cantitatea din gestiune -----
const sc = t => msScoase(t, D.gestiune).map(l => (l.variante ? '?' + l.variante.map(v => v.cod).join('/') : l.cod) + ':' + (l.cantitate === null ? '-' : l.cantitate + l.unitate)).join(' ');
for (const [t, asteptat] of [['Am scos 3 croissante cu unt, erau arse', '901:3buc'], ['am scos 3 croissante cu unt și 2 cu ciocolată, sunt arse', '901:3buc 903:2buc'], ['trei croissante cu fistic și o daneză cu vanilie', '916:3buc 914:1buc'], ['1,5 kg pâine albă cu maia expirată', '902:1.5kg'], ['300 g sărățele rupte', '910:0.3kg'], ['300g saratele', '910:0.3kg'],
  ['2 pâini albe cu maia', '902:-'], ['2 kg croissante cu unt', '901:-'], ['2 tăvi de croissante cu unt', '901:-'], ['am 1000000 croissante cu unt de scos', '901:-'], ['croissante cu unt stricate, 5 bucăți', '901:5buc'], ['la ora 9 au ars croissantele cu unt', '901:-'],
  ['5 croissante arse', '?901/903/916:-'], ['pâine albă', '?902/912:-'], ['2 pain au chocolat', '?904/911:-'], ['2 espresso', '906:2buc'], ['1 espresso dublu', '907:1buc'], ['3 focaccine', '?908/909:-'], ['babkele cu mere au căzut', '915:-'], ['2 joffre', '?905/913:-'], ['3 le club expirate', '917:3buc'], ['2 pate cu brânză și unul cu spanac', '918:2buc 919:1buc'], ['s-a vărsat laptele', ''], ['au ars cele cu ciocolată', '']])
  proba('scoase: ' + t, () => assert.equal(sc(t), asteptat));
proba('două produse care ar arăta la fel își păstrează gramajul', () => assert.deepEqual(D.gestiune.filter(p => /^Focaccine/.test(p.nume)).map(p => p.nume), ['Focaccine 90', 'Focaccine 110']));
proba('cantitatea se pune după ce se alege produsul', () => { const [l] = msScoase('5 croissante arse', D.gestiune); assert.equal(msCat(l.q, 'buc'), 5); assert.equal(msCat(l.q, 'kg'), null); });
proba('motivul e numai cel scris', () => { assert.equal(msMotiv('erau arse'), 'ars'); assert.equal(msMotiv('a trecut termenul'), 'expirat'); assert.equal(msMotiv('am scos 3'), ''); });
proba('de cumpărat, chiar dacă ingredientul e în catalog', () => { const d = { ...D, produse: [...D.produse, { id: 9, nume: 'Lapte', unitate: 'buc' }] }; assert.equal(fel('am nevoie de lapte', d), 'necesar'); assert.equal(fel('mai trebuie 3 kg de lapte', d), 'necesar'); assert.equal(fel('am nevoie de 10 croissante cu unt', d), 'vitrina'); });
if (!process.exitCode) console.log(`mesaje, motorul: ${nr} probe trecute`);
