// Ecranul responsabilului, partea fără pagină: node tools/banc/test_rl.js
const assert = require('assert'), M = require('../../src/rl-motor.js'); let n = 0; const e = (a, b, m) => { assert.deepStrictEqual(a, b, m); n++; };
const t = (id, x = {}) => ({ id, titlu: 't' + id, ritm: 'zilnic', tinta: 1, tinta_max: null, la_cerere: false, auto: null, ora: null, de_la: null, suna: false, fel: null, dovada: null, facute: 0, bifat_azi: false, stare: 'azi', termen: null, date: [], plan: null, unde: '', ...x }), sap = (id, x) => t(id, { ritm: 'saptamanal', stare: 'in_curs', ...x });
const lista = (...L) => { const z = M.rlAziLista({ tab_azi: L }); return [z.acum && z.acum.id, z.alarma, z.apoi.map(x => x.id), z.facute.map(x => x.id)]; }, vitrina = x => t(5, { ora: '17:00', de_la: '16:00', dovada: { stare: 'de_stabilit', text: 'x' }, ...x });
// Ordinea: vitrina la ora ei trece în față; altfel restanța, ce a sunat, ce n-are oră; ce vine mai târziu nu e lucrul de acum.
e(lista(t(1), t(2, { ora: '10:00', suna: true }), t(3, { stare: 'intarziata' }), vitrina({ suna: true })), [5, true, [3, 2, 1], []]); e(lista(t(1), vitrina()), [1, false, [5], []]);
e(lista(vitrina(), t(6, { ora: '12:00' })), [null, false, [6, 5], []]); e(lista(t(1, { stare: 'gata', bifat_azi: true })), [null, false, [], [1]]); e(lista(), [null, false, [], []]); e(M.rlAziLista({}).acum, null);
// O sarcină săptămânală făcută azi stă la „Făcute azi”, nu la restanțe.
e(lista(sap(7, { bifat_azi: true })), [null, false, [], [7]]);
// Când se face
const azi = '2027-01-12'; e(M.rlCand(t(1, { ora: '17:00' }), azi), 'la 17:00'); e(M.rlCand(sap(1, { tinta: 3, tinta_max: 4 }), azi), '3-4 ori pe săptămână'); e(M.rlCand(sap(1, { tinta_max: 2, la_cerere: true }), azi), 'după cerere, 1-2 ori pe săptămână'); e(M.rlCand(sap(1), azi), 'o dată pe săptămână');
e(M.rlCand(sap(1, { termen: '2027-01-17' }), azi), 'duminică, 17 ianuarie'); e(M.rlCand(sap(1, { date: [{ zi: '2027-01-11' }, { zi: azi, ora: '18:15' }] }), azi), 'azi, 18:15'); e(M.rlCand(sap(1, { plan: { zile: [1, 4] } }), azi), 'luni, joi'); e(M.rlCand(t(1, { ritm: 'la_nevoie' }), azi), 'când se schimbă ceva');
// Semnul: „după cerere” și „mai e timp” nu cer nimic.
e(M.rlSemn(sap(1, { tinta: 3, facute: 1 })), ['1 din 3', '']); e(M.rlSemn(sap(1, { la_cerere: true })), ['', '']); e(M.rlSemn(sap(1, { stare: 'intarziata' })), ['în urmă', 'rau']); e(M.rlSemn(t(1, { stare: 'gata' })), ['gata', 'gata']); e(M.rlSemn(sap(1, { tinta: 3, facute: 5 })), ['3 din 3', '']);
// Butonul
e(M.rlApasa(vitrina(), '15:59'), { fel: 'nu', text: 'Se verifică de la 16:00.' }); e(M.rlApasa(vitrina(), '16:00'), { fel: 'done' }); e(M.rlApasa(t(1, { auto: 'nota' }), '10:00').fel, 'leg'); e(M.rlApasa(t(1, { bifat_azi: true, stare: 'gata' }), '10:00').fel, 'facut'); e(M.rlApasa(sap(1, { stare: 'gata', tinta_max: 4 }), '10:00').fel, 'done'); e(M.rlApasa(t(1, { ritm: 'lunar', stare: 'gata' }), '10:00').fel, 'facut');
// Dovada: lipsa rămâne scrisă, nu devine zero.
e(M.rlDovada(t(1)), null); e(M.rlDovada(t(1, { dovada: { stare: 'de_stabilit', text: 'Portalul nu poate verifica încă.' } })), { text: 'Portalul nu poate verifica încă.', stare: 'de_stabilit', lista: [] });
e(M.rlDovada(t(1, { dovada: { stare: 'de_vazut', text: 'x', lista: [{ ce: 'Tartă', cat: 1.5, um: 'kg' }, { ce: 'Ecler', cat: 0, um: 'buc' }] } })).lista, [{ ce: 'Tartă', val: '1,5 kg', rau: false }, { ce: 'Ecler', val: '0 buc', rau: true }]); e(M.rlDovada(t(1, { dovada: { stare: 'de_vazut', text: 'x', lista: [{ numar: '', catre: 'Parc', linii: 1 }] } })).lista, [{ ce: 'fără număr, Parc', val: '1 produs' }]);
// Grupele săptămânii
const S = M.rlSaptamana({ tab_saptamana: [sap(1, { fel: 'comanda_paine' }), sap(2, { fel: 'pontaj' }), sap(3, { fel: 'program' }), t(4, { ritm: 'la_nevoie', unde: '#/comenzi' }), t(5, { ritm: 'la_nevoie' })] }); e(S.map(g => g[1].map(x => x.id)), [[1, 4], [2, 5], [3]]); e(M.rlSaptamana({}), []);
console.log(`ecranul responsabilului: ${n} probe trecute`);
