// Probele comenzilor clienților (src/clienti-motor.js), fără bază și fără browser: node tools/banc/test_clienti.js
// Clienții, produsele și cifrele sunt inventate. Z1 e o miercuri.
const assert = require('assert'), M = require('../../src/clienti-motor.js'), { clAplica, clObisnuit, clRand, clZi, clHotarari, clTotal, clSume, clTarzie, clCantitate } = M;
let nr = 0; const proba = (n, f) => { try { f(); nr++; } catch (e) { console.error('PICAT:', n, '\n', e.message); process.exitCode = 1; } };
const Z = n => '2027-03-' + String(2 + n).padStart(2, '0'), l = (produs_id, cantitate, x = {}) => ({ produs_id, produs: 'P' + produs_id, sectie: produs_id < 5 ? 'p' : 'b', cantitate, unitate: 'buc', detalii: '', ...x });
const moment = (zi, ora) => Date.parse(`${zi}T${ora}:00Z`), t = ora => ({ now: moment(Z(0), ora), moment }), q = L => L && L.map(x => `${x.produs_id}:${x.cantitate}`).join(' ');
const c = (id, fel, obisnuit, x = {}) => ({ id, nume: 'C' + id, ora: '08:00', livrare: '', fel, obisnuit, pe_zi: {}, inchis: [], ...x }), com = (client_id, zi, linii, x = {}) => ({ id: client_id * 10, client_id, zi, stare: 'trimisa', linii: linii.map(y => ({ stare: 'noua', ...y })), ...x });
const msg = (id, client_id, zi, fel, x = {}) => ({ id, client_id, zi, la: Z(0) + 'T10:00:00Z', text: 't', fel, rezolvat: null, variante: [], ...x }), d = x => ({ azi: Z(0), termen: '17:00', clienti: [], comenzi: [], mesaje: [], ...x });
const B = [l(1, 30), l(2, 12)];

proba('aduna: încă 10 la cele 30', () => assert.equal(q(clAplica(B, { fa: 'aduna', linii: [l(1, 10)] })), '1:40 2:12'));
proba('aduna: 5 mai puțin', () => assert.equal(q(clAplica(B, { fa: 'aduna', linii: [l(1, -5)] })), '1:25 2:12'));
proba('aduna: produs nou', () => assert.equal(q(clAplica(B, { fa: 'aduna', linii: [l(3, 4)] })), '1:30 2:12 3:4'));
proba('aduna: scade până la zero și produsul iese', () => assert.equal(q(clAplica(B, { fa: 'aduna', linii: [l(2, -12)] })), '1:30'));
proba('aduna: sub zero nu se ghicește', () => assert.equal(clAplica(B, { fa: 'aduna', linii: [l(2, -13)] }), null));
proba('aduna fără comandă de bază nu se socotește', () => { for (const b of [null, [], undefined]) assert.equal(clAplica(b, { fa: 'aduna', linii: [l(1, 10)] }), null); });
proba('inlocuieste: numai ce scrie', () => assert.equal(q(clAplica(B, { fa: 'inlocuieste', linii: [l(1, 10)] })), '1:10'));
proba('schimba: la fel, dar 8', () => assert.equal(q(clAplica(B, { fa: 'schimba', linii: [l(1, 8)] })), '1:8 2:12'));
proba('schimba: la fel, fără schimbări', () => assert.equal(q(clAplica(B, { fa: 'schimba', linii: [] })), '1:30 2:12'));
proba('schimba: 0 scoate produsul', () => assert.equal(q(clAplica(B, { fa: 'schimba', linii: [l(1, 0)] })), '2:12'));
proba('nimic', () => assert.deepEqual(clAplica(B, { fa: 'nimic' }), []));
proba('fără produs, fără număr, dublură sau cerere necunoscută: null', () => { for (const r of [{ fa: 'inlocuieste', linii: [l(null, 5)] }, { fa: 'inlocuieste', linii: [l(1, '5')] }, { fa: 'inlocuieste', linii: [l(1, NaN)] }, { fa: 'inlocuieste', linii: [l(1, 0)] }, { fa: 'inlocuieste', linii: [] }, { fa: 'inlocuieste', linii: [l(1, 5), l(1, 6)] }, { fa: 'altceva', linii: [l(1, 5)] }]) assert.equal(clAplica(B, r), null); });
proba('detaliile fac alt produs', () => assert.equal(clAplica([l(1, 5)], { fa: 'aduna', linii: [l(1, 2, { detalii: 'fără zahăr' })] }).length, 2));
proba('zecimalele nu se strică', () => assert.equal(clAplica([l(1, 0.1)], { fa: 'aduna', linii: [l(1, 0.2)] })[0].cantitate, 0.3));
proba('comanda de bază nu se modifică', () => { const b = [l(1, 5)]; clAplica(b, { fa: 'aduna', linii: [l(1, 5)] }); assert.equal(b[0].cantitate, 5); });

const F = c(1, 'fixa', B, { pe_zi: { 6: [l(1, 90)], 7: null } });
proba('comanda obișnuită: altă cantitate sâmbăta, nimic duminica', () => { assert.equal(q(clObisnuit(F, Z(1))), '1:30 2:12'); assert.equal(q(clObisnuit(F, Z(4))), '1:90'); assert.equal(clObisnuit(F, Z(5)), null); });
const st = (x, cl, zi, ora = '12:00') => clRand(d({ clienti: [cl], ...x }), cl, zi, t(ora));
proba('fixa nescrisă încă în bază se vede, dar nu se numără ca produsă', () => { const r = st({}, F, Z(1)); assert.equal(r.stare, 'fixa'); assert.deepEqual(r.linii, []); assert.equal(q(r.propus), '1:30 2:12'); assert.equal(st({}, F, Z(5)).stare, 'fara'); });
const P = c(2, 'propusa', B);
proba('propusa nu intră niciodată singură', () => { for (const [zi, ora, s] of [[Z(1), '16:59', 'asteapta'], [Z(1), '17:00', 'tacut'], [Z(2), '17:30', 'urmeaza'], [Z(0), '12:00', 'fara']]) { const r = st({}, P, zi, ora); assert.equal(r.stare, s); assert.deepEqual(r.linii, []); } });
proba('comanda dată e cea care contează, nu obișnuita', () => { const r = st({ comenzi: [com(2, Z(1), [l(1, 7)])] }, P, Z(1)); assert.equal(r.stare, 'comanda'); assert.equal(q(r.linii), '1:7'); assert.equal(st({ comenzi: [com(1, Z(1), [l(1, 7)])] }, F, Z(1)).linii.length, 1); });
proba('anulată sau refuzată: nu se produce', () => { assert.equal(st({ comenzi: [com(2, Z(1), [l(1, 7)], { stare: 'anulata' })] }, P, Z(1)).stare, 'anulata'); assert.deepEqual(st({ comenzi: [com(2, Z(1), [l(1, 7, { stare: 'refuzata' })])] }, P, Z(1)).linii, []); });
proba('„nu” oprește întrebarea și comanda fixă', () => { for (const x of [P, F]) { const r = st({ mesaje: [msg(1, x.id, Z(1), 'nimic')] }, x, Z(1), '18:00'); assert.equal(r.stare, 'nimic'); assert.deepEqual(r.linii, []); } });
proba('închis: nici fixa nu intră', () => { const x = { ...F, inchis: [{ de: Z(1), pana: Z(2) }] }; assert.equal(st({}, x, Z(1)).stare, 'inchis'); assert.equal(st({}, x, Z(2)).stare, 'inchis'); assert.equal(st({}, x, Z(3)).stare, 'fixa'); });
proba('neclar trece înaintea tuturor, dar comanda deja dată rămâne', () => { const r = st({ mesaje: [msg(1, 2, Z(1), 'neclar')], comenzi: [com(2, Z(1), [l(1, 7)])] }, P, Z(1)); assert.equal(r.stare, 'neclar'); assert.equal(q(r.linii), '1:7'); });
proba('mesaj neclar la comanda fixă: nu intră până nu se lămurește', () => { const r = st({ mesaje: [msg(1, 1, Z(1), 'neclar')] }, F, Z(1)); assert.equal(r.stare, 'neclar'); assert.deepEqual(r.linii, []); });

const N = msg(4, 2, Z(1), 'neclar', { variante: [{ et: 'a', fa: 'aduna', baza: 'obisnuit', linii: [l(1, 10)] }, { et: 'b', fa: 'inlocuieste', linii: [l(1, 10)] }, { et: 'c', fa: 'aduna', linii: [l(1, 10)] }] });
proba('variantele sunt comenzi întregi; cea care nu se poate socoti dispare', () => { const h = clHotarari(d({ clienti: [P], mesaje: [N] }), t('12:00')); assert.equal(h.length, 1); assert.deepEqual(h[0].variante.map(v => q(v.linii)), ['1:40 2:12', '1:10']); });
proba('varianta fără bază numită pleacă de la comanda dată', () => { const h = clHotarari(d({ clienti: [P], mesaje: [N], comenzi: [com(2, Z(1), [l(1, 7)])] }), t('12:00')); assert.equal(q(h[0].variante[2].linii), '1:17'); });
proba('fără răspuns: cardul are ora-limită și cele două variante', () => { const h = clHotarari(d({ clienti: [P, F, c(3, 'cere', [])] }), t('12:00')); assert.deepEqual(h.map(x => [x.ce, x.client.id, x.deLa]), [['tacut', 2, moment(Z(0), '17:00')]]); assert.deepEqual(h[0].variante.map(v => q(v.linii)), ['1:30 2:12', '']); });
proba('rezolvat sau trecut: fără card', () => assert.equal(clHotarari(d({ clienti: [F], mesaje: [msg(1, 1, Z(1), 'neclar', { rezolvat: { de: 'x' } }), msg(2, 1, Z(-1), 'neclar')] }), t('12:00')).length, 0));

proba('„nu” după comanda dată: card, nu tăcere; mai vechi decât comanda: fără card', () => { const o = com(1, Z(1), B, { updated_at: Z(0) + 'T09:00:00Z' }), D = d({ clienti: [F], comenzi: [o], mesaje: [msg(1, 1, Z(1), 'nimic')] }); assert.equal(clRand(D, F, Z(1), t('12:00')).stare, 'renunta'); const h = clHotarari(D, t('12:00')); assert.deepEqual(h.map(x => [x.ce, x.variante.map(v => q(v.linii))]), [['renunta', ['', '1:30 2:12']]]); o.updated_at = Z(0) + 'T11:00:00Z'; assert.equal(clHotarari(D, t('12:00')).length, 0); assert.equal(clRand(D, F, Z(1), t('12:00')).stare, 'comanda'); });
proba('anulată e răspuns complet, și la comanda fixă', () => { const r = st({ comenzi: [com(1, Z(1), B, { stare: 'anulata' })] }, F, Z(1)); assert.equal(r.stare, 'anulata'); assert.deepEqual(r.linii, []); });
proba('un „mersi” după mesajul neclar nu îl ascunde', () => { const r = st({ mesaje: [msg(1, 2, Z(1), 'neclar'), msg(2, 2, Z(1), 'comanda', { la: Z(0) + 'T10:05:00Z' })] }, P, Z(1)); assert.equal(r.stare, 'neclar'); assert.deepEqual(r.mesaje.map(m => m.id), [1]); });
proba('două comenzi în aceeași zi și un client nou se numără', () => { const D = d({ clienti: [P], comenzi: [com(2, Z(1), [l(1, 7)]), { ...com(2, Z(1), [l(1, 5)]), id: 21 }, { ...com(null, Z(1), [l(2, 9)]), id: 22, client_nume: 'Nou' }] }), R = clZi(D, Z(1), t('12:00')); assert.equal(R.length, 2); assert.equal(R[0].comanda, null); assert.deepEqual(clTotal(R)[0].produse.map(p => p.n), [12, 9]); });
proba('același produs pe două rânduri', () => { assert.equal(q(clAplica([l(1, 20), l(1, 10)], { fa: 'schimba', linii: [l(1, 8)] })), '1:8'); assert.equal(q(clAplica([l(1, 20), l(1, 10)], { fa: 'aduna', linii: [l(1, 5)] })), '1:35'); });
proba('la client fix, „încă 10” pleacă de la comanda fixă', () => { const h = clHotarari(d({ clienti: [F], mesaje: [msg(1, 1, Z(1), 'neclar', { variante: [{ et: 'a', fa: 'aduna', linii: [l(1, 10)] }] })] }), t('12:00')); assert.equal(q(h[0].variante[0].linii), '1:40 2:12'); });
proba('varianta care nu se poate socoti e anunțată', () => assert.equal(clHotarari(d({ clienti: [P], mesaje: [N] }), t('12:00'))[0].lipsa, 1));
proba('listă goală pe zi: nu ia nimic', () => assert.equal(clObisnuit({ ...F, pe_zi: { 3: [] } }, Z(1)), null));
proba('cantitatea scrisă de mână', () => { for (const [x, u, n] of [['10', 'buc', 10], ['1.500', 'buc', 1500], ['1500', 'buc', 1500], ['2,5', 'buc', null], ['2.5', 'buc', null], ['10 buc', 'buc', null], ['-3', 'buc', null], ['0', 'buc', null], ['', 'buc', null], ['1,5', 'kg', 1.5], ['1.5', 'kg', 1.5], ['1.500', 'kg', null], ['0,125', 'kg', 0.125]]) assert.equal(clCantitate(x, u), n, x + ' ' + u); });
proba('totalul: numai ce e sigur, pe secții și pe unități', () => { const D = d({ clienti: [F, P, c(3, 'fixa', [l(1, 1)])], comenzi: [com(1, Z(1), B), com(3, Z(1), [l(1, 5), l(9, 2, { unitate: 'kg' })])] }), T = clTotal(clZi(D, Z(1), t('12:00'))); assert.deepEqual(T.map(s => [s.sectie, s.produse.map(p => [p.produs, p.n, p.unitate, p.clienti])]), [['b', [['P9', 2, 'kg', 1]]], ['p', [['P1', 35, 'buc', 2], ['P2', 12, 'buc', 1]]]]); });
proba('bucățile nu se adună cu kilogramele', () => assert.deepEqual(clSume([l(1, 5), l(2, 7), l(9, 0.5, { unitate: 'kg' })]), [{ unitate: 'buc', n: 12 }, { unitate: 'kg', n: 0.5 }]));
proba('târzie: după ora-limită din ziua dinainte', () => { assert.equal(clTarzie(d(), Z(1), moment(Z(0), '17:01'), t('12:00')), true); assert.equal(clTarzie(d(), Z(1), moment(Z(0), '17:00'), t('12:00')), false); assert.equal(clTarzie(d(), Z(2), moment(Z(0), '20:00'), t('12:00')), false); });
console.log(`clienti-motor: ${nr} probe trecute${process.exitCode ? ', unele picate' : ''}.`);
