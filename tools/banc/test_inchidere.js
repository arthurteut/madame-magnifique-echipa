// Închiderea zilei, partea fără pagină: node tools/banc/test_inchidere.js
const M = require('../../src/inchidere-motor.js'), a = require('assert'), e = a.deepStrictEqual;
// Sumele: gol nu e zero, iar ce nu se înțelege se spune.
e(['', '  ', '0', '80', '1234,5', '1.234,50', '1234.50', '1.234', '12 000', '80 lei'].map(M.izSuma), [null, null, 0, 8000, 123450, 123450, 123450, 123400, 1200000, 8000]);
for (const [t, b] of [['1250,50', 125050], ['1250.50', 125050], ['1.250,50', 125050], ['1,250.50', 125050], ['1250,5', 125050], ['1250.5', 125050], ['1250,', 125000], ['1250.', 125000], ['0,01', 1], ['0.01', 1], ['0', 0]]) a.equal(M.izSuma(t), b, t);
for (const x of ['-5', 'abc', '1,234,5', '12.34.5', '1,234', '5..2']) a.ok(Number.isNaN(M.izSuma(x)), x);
e([M.izLei(null), M.izLei(0), M.izLei(123450), M.izLei(-5), M.izLei(100000000)], ['de stabilit', '0 lei', '1.234,50 lei', '−0,05 lei', '1.000.000 lei']);
e([500, 1, 0.5, 0.01].map(M.izCupiura), ['500 lei', '1 leu', '50 bani', '1 ban']); e(M.izSuma(M.izCamp(1234.5)), 123450);
// Numărătoarea: fără erori de virgulă, iar o cupiură goală lasă totalul nedat.
const C = [500, 200, 100, 50, 20, 10, 5, 1, 0.5, 0.1, 0.05, 0.01]; const zero = Object.fromEntries(C.map(c => [c, '0']));
e(M.izNumara(C, { ...zero, 200: '3', 20: '1', 0.1: '3', 0.05: '1', 0.01: '7' }), { total: 62042, lipsa: [], rau: [], gata: true });
e(M.izNumara([200, 0.5], { 200: '3' }), { total: 60000, lipsa: [0.5], rau: [], gata: false }); e(M.izNumara([200], { 200: '1,5' }).rau, [200]);
// Pasul curent.
const gol = { pv: [] }, plin = { card_vectron: 100, card_pos: 100, numerar_z: 50, z_scos: true, poza_z: 'x', numerar_gasit: 350, pv: [] };
const U = (z, x = []) => M.izUrmator(z, x, C); e([U(gol), U(gol, ['vectron']), U({ ...gol, card_vectron: 0 }), U({ ...gol, card_vectron: 0, card_pos: 0 })], ['vectron', 'pos', 'pos', 'numerar'], 'zero scris e o sumă');
e([U({ ...plin, poza_z: null }), U({ ...plin, z_scos: false }), U(plin)], ['poza', 'poza', 'gata']); const nb = { ...plin, card_pos: 90, dif_card: -10, pv: [{ stare: 'deschis', completat_de: null, motive: [] }] }; e([U({ ...nb, z_scos: false }), U(nb)], ['poza', 'pv'], 'cardul nu bate: Z-ul se scoate oricum, apoi motivul');
const ban = Object.fromEntries(C.filter(c => c >= 1).map(c => [c, 0])); e([U({ ...plin, numerar_gasit: null }), U({ ...plin, numerar_gasit: null, cupiuri: ban }), M.izLipsa({ lipsa: ['monetar'], cupiuri: ban }, C)[0].pas, M.izLipsa({ lipsa: ['monetar'] }, C)[0].pas], ['bancnote', 'monede', 'monede', 'bancnote'], 'bancnotele, apoi monedele');
e(M.izDrum(plin, C).map(p => p.pas), ['vectron', 'pos', 'numerar', 'poza', 'bancnote', 'monede', 'gata']); e(M.izDrum(nb, [5, 1]).map(p => p.pas), ['vectron', 'pos', 'numerar', 'poza', 'bancnote', 'pv', 'gata'], 'fără monede de numărat, pasul lor nu apare');
// Procesul-verbal: un motiv odată. Motivul bifat își cere suma, apoi propoziția sau poza; la final se ajunge singur când nu mai rămâne nimic neexplicat.
const PV = { tip: 'numerar' }, mp = { cod: 'plata_casa', cere_poza: true, sens: 'minus', da: true }, ma = { cod: 'alt', cere_text: true, sens: 'ales', da: true }, u = (B, o, pv = PV) => M.izPvUnde(pv, B, o).fel;
e([M.izMotPasi(mp, PV), M.izMotPasi(ma, PV), M.izMotPasi(ma, { tip: 'inversiune' })], [['suma', 'poza'], ['suma', 'text'], ['text']]);
e([u([mp], { ales: 'plata_casa' }), u([mp], { ales: 'plata_casa', pas: 1 }), u([{ ...mp, da: false }], { ales: 'plata_casa' }), u([mp], { rest0: true }), u([{ ...mp, poza: 'x' }], { rest0: true }), u([{ ...mp, poza: 'x' }], { rest0: true, gata: '0' }), u([{ ...mp, poza: 'x' }], {}), u([{ ...mp, poza: 'x' }], { gata: '1' }), u([], { rest0: true, gata: '1' })], ['suma', 'poza', 'motive', 'motive', 'final', 'motive', 'motive', 'final', 'motive'], 'fără poza bonului nu se ajunge la final');
e([M.izMotLipsa(mp), M.izMotLipsa({ ...mp, poza: 'x' }), M.izMotLipsa(ma)], ['poza', '', 'text']);
// Cupiură cu cupiură: prima nenumărată, apoi totalul la capătul monedelor; cea aleasă de om are întâietate.
const K = (pas, s, ales, t, c = C) => M.izCupAcum(pas, c, s, ales, t); e([K('bancnote', {}), K('bancnote', { 500: '0', 200: '3' }), K('bancnote', zero), K('monede', zero), K('monede', { ...zero, 0.1: '' }), K('bancnote', zero, '20'), K('bancnote', zero, 'total'), K('bancnote', zero, '', true), K('bancnote', zero, '', false, [5, 1])], [500, 100, 1, 'total', 0.1, '20', 'total', 'total', 'total']);
e([M.izAlCatelea('bancnote', C, '100'), M.izAlCatelea('monede', C, 0.5), M.izAlCatelea('monede', C, 'total')], ['bancnota 3 din 8', 'moneda 1 din 4', '']);
// Motivele: numai ale diferenței, inversiunea numai pe direcția semnului.
const L = [['cash_nu_card', ['inversiune'], 'inversiune'], ['card_nu_cash', ['inversiune'], 'inversiune'], ['plata_casa', ['numerar'], 'minus'], ['rest', ['numerar'], 'ales'], ['bon_dublu', ['card'], 'minus'], ['alt', ['card', 'numerar', 'inversiune'], 'ales']].map(([cod, tipuri, sens]) => ({ cod, tipuri, sens })), cod = (p, z = { pv: [p] }) => M.izMotive(L, p, z).map(m => m.cod);
const pc = { tip: 'card', dif_card: 60, stare: 'deschis', motive: [] }, pn = { tip: 'numerar', dif_numerar: -100, stare: 'deschis', motive: [] }, pi = { tip: 'inversiune', dif_card: -50, dif_numerar: 50, stare: 'deschis', motive: [] };
e(cod(pc), ['bon_dublu', 'alt']); e(cod(pn), ['plata_casa', 'rest', 'alt']); e(cod(pi), ['card_nu_cash', 'alt']); e(cod(pc, { pv: [pc, pn] }), ['bon_dublu', 'alt', 'cash_nu_card']); e(cod(pc, { pv: [pc, { ...pn, dif_numerar: 100 }] }), ['bon_dublu', 'alt']);
// Restul neexplicat, la fel ca în bază (supabase/tests/34).
const r = (p, l, z = { pv: [p] }) => M.izRest(p, l, z);
e(r(pn, [{ cod: 'plata_casa', sens: 'minus', suma: 6250 }]), { card: null, numerar: -3750, fara: 0 });
e(r(pn, [{ cod: 'plata_casa', sens: 'minus', suma: 6250 }, { cod: 'rest', sens: 'ales', semn: 'minus', suma: 4750 }, { cod: 'numarat_gresit', sens: 'ales', semn: 'plus', suma: 1000 }]).numerar, 0);
e(r(pn, [{ cod: 'rest', sens: 'ales', semn: 'minus', suma: null }]), { card: null, numerar: -10000, fara: 1 });
e(r(pi, [{ cod: 'card_nu_cash', sens: 'inversiune', suma: 5000 }]), { card: 0, numerar: 0, fara: 0 });
e(r(pn, [{ cod: 'rest', sens: 'ales', semn: 'minus', suma: 4000 }], { pv: [{ ...pc, motive: [{ cod: 'cash_nu_card', suma: 60 }] }, pn] }).numerar, 0, 'inversiunea de la card explică și numerarul');
e(M.izRestText({ card: null, numerar: -3750 }), 'Rămân neexplicați: 37,50 lei în minus'); e(M.izRestText({ card: 0, numerar: 1 }), 'Rămân neexplicați: 0,01 lei în plus în numerar'); e(M.izRestText({ card: 0, numerar: 0 }), 'Diferența e explicată toată');
// Contabilitatea: fără motiv, mingea e la magazin.
const g = M.izGrupe([{ zi: 1, stare: 'galben', trimisa_la: 'x', pv: [{ stare: 'deschis', motive: [1] }] }, { zi: 2, stare: 'galben', trimisa_la: 'x', pv: [{ stare: 'deschis', motive: [] }] }, { zi: 3, stare: 'verde', trimisa_la: 'x', pv: [] }, { zi: 4, stare: 'neinchisa' }]);
e([g.lamurit, g.magazin, g.gata].map(x => x.map(y => y.zi)), [[1], [2, 4], [3]]);
// Done apare numai când nu lipsește nimic; „Cum se face” vine din procedură, fără rândurile de completat.
const zi = { lipsa: ['predare'], trimisa_la: null }; e([M.izButonul(zi, true), M.izButonul(zi, false), M.izButonul({ ...zi, lipsa: ['predare', 'poza_z'] }, true), M.izButonul({ lipsa: ['z_nescos'], trimisa_la: 'x' }, true)], ['Confirmă și închide ziua', 'Trimite, completez mai târziu', 'Trimite, completez mai târziu', 'Salvează']); e(M.izButonul({ ...zi, pv: [{ stare: 'deschis' }] }, true), 'Done', 'verdele e numai pentru ziua care bate');
const pr = '## Verificare card: POS\n4. Compară.\nCard: ____ lei\n## Închiderea de zi — Raportul Z\n5. Scoate Z-ul.\n\nDocument intern X\n## Dosarul zilei\n7. Capsează: ☐ bonuri ☐ Z\n- la urmă <b>'; e(M.izCum(pr, 'vectron'), ['Compară.']); e(M.izCum(pr, 'poza'), ['Scoate Z-ul.']); e(M.izCum(pr, 'gata', {}), ['Capsează:', 'bonuri', 'Z', 'la urmă <b>']); e(M.izCum(pr, 'pv', {}), []); e(M.izCum(null, 'pos'), []);
console.log('închiderea zilei: toate probele au trecut');
