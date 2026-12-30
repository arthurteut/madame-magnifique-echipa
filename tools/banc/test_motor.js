// Probele motorului „Următorul pas” (src/acum-motor.js), fără bază și fără browser: node tools/banc/test_motor.js
// Textele fișelor sunt inventate.
const assert = require('assert'), fs = require('fs'), path = require('path');
const { facuteAzi, facuteText, acMoment, pasiiZilei, pasulCurent, acOraDin } = require('../../src/acum-motor.js');
// laOra se ia chiar din pagină, ca ora de vară și de iarnă să fie probate cu funcția adevărată.
const sablon = fs.readFileSync(path.join(__dirname, '../../src/template.html'), 'utf8'), sursa = sablon.match(/function laOra\(zi, ora\) \{[\s\S]*?\n\}/)[0];
const laOra = new Function(`const TZ = 'Europe/Bucharest'; ${sursa}; return laOra;`)();
const moment = (z, o) => Date.parse(laOra(z, o)), ZI = '2026-12-22', EU = 'eu', ALT = 'alt';
const ms = (o, z = ZI) => moment(z, o), iso = (o, z) => new Date(ms(o, z)).toISOString();
const pasi = (n, x = 'Pas') => [...Array(n).keys()].map(i => ({ t: `${x} ${i + 1}`, tip: 'pas', sec: 'Vitrină' }));
const DESCH = { cheie: 'doc:1', doc_id: 1, titlu: 'Deschidere', tip: 'deschidere', rol: '', pasi: pasi(3, 'Deschid') }, INCH = { cheie: 'doc:2', doc_id: 2, titlu: 'Închidere', tip: 'inchidere', rol: '', pasi: pasi(2, 'Închid') };
const ZILNIC = { cheie: 'taskuri:V', doc_id: null, titlu: 'Taskuri', tip: 'zilnic', rol: 'V', pasi: [{ t: 'La 10', tip: 'pas', sec: 'Ora 10:00' }, { t: 'La 12', tip: 'pas', sec: 'Ora 12:00' }, { t: 'La 18', tip: 'pas', sec: 'Ora 18:00' }, { t: 'Oricând', tip: 'pas', sec: 'Pe parcursul zilei' }] };
const tura = (a, b, o = {}) => ({ id: 1, user_id: EU, space_id: 'm', day: ZI, starts: a + ':00', ends: b + ':00', opens: false, closes: false, note: '', ...o });
const intrat = (o, x = {}) => [{ id: 9, space_id: 'm', shift_id: 1, clock_in: iso(o), clock_out: null, ...x }];
const ctx = (ora, o = {}) => ({ now: ms(ora), azi: ZI, moment, eu: { id: EU, areTura: true }, pontaj: [], ture: [], colegi: [], ore: { opens: '08:00', closes: '19:30' }, fise: [DESCH, ZILNIC, INCH], runs: [], marks: [], ...o });
const bif = (cheie, id, n, cine = EU) => [...Array(n).keys()].map(i => ({ run_id: id, idx: i, status: 'facut', marked_by: cine }));
const run = (f, id) => ({ id, cheie: f.cheie, steps: f.pasi });
let nr = 0; const proba = (n, f) => { try { f(); nr++; } catch (e) { console.error('PICAT:', n, '\n', e.message); process.exitCode = 1; } };
const deschid = { ture: [tura('07:30', '19:30', { opens: true, closes: true })], pontaj: intrat('07:25') };

proba('ce s-a făcut se spune drept: al meu, al echipei, nefăcut', () => {
  const t = o => facuteText(pasulCurent(ctx('07:40', { ...deschid, ...o })).facute), r = [run(DESCH, 5)];
  assert.equal(facuteText(pasulCurent(ctx('07:20', { ture: deschid.ture })).facute), ''); assert.equal(t({}), 'Primul pas e făcut');
  assert.equal(t({ runs: r, marks: bif('', 5, 2) }), 'Ai făcut 3'); assert.equal(t({ runs: r, marks: bif('', 5, 2, ALT) }), 'Împreună ați făcut 3');
  assert.equal(t({ runs: r, marks: [...bif('', 5, 1), { run_id: 5, idx: 1, status: 'nefacut', marked_by: EU }] }), 'Ai făcut 2');
  assert.equal(pasulCurent(ctx('07:40', { ...deschid, runs: r, marks: bif('', 5, 3) })).facute.tot, false);
  const F = [DESCH, ZILNIC, INCH].map((f, i) => run(f, 5 + i)); assert.equal(pasulCurent(ctx('19:25', { ...deschid, runs: F, marks: F.flatMap(f => bif('', f.id, f.steps.length)) })).facute.tot, true); });
proba('ziua e întreagă numai dacă fiecare pas e făcut', () => {
  const F = [DESCH, ZILNIC, INCH].map((f, i) => run(f, 5 + i)), M = F.flatMap(f => bif('', f.id, f.steps.length)), f = o => pasulCurent(ctx('19:25', { ...deschid, runs: F, marks: M, ...o })).facute;
  assert.equal(f({}).tot, true); assert.equal(f({}).total, f({}).din);
  const g = f({ marks: M.map((m, i) => i ? m : { ...m, status: 'nefacut' }) }); assert.equal(g.tot, false); assert.equal(g.total, g.din - 1);
  assert.equal(f({ marks: M.map(m => ({ ...m, status: 'nefacut' })) }).tot, false);
});
proba('tura uitată deschisă: nu se spune nimic despre pași', () => assert.equal(facuteText(pasulCurent(ctx('09:00', { pontaj: [{ id: 9, space_id: 'm', shift_id: null, clock_in: iso('09:00', '2026-12-21'), clock_out: null }] })).facute), ''));
proba('mesajele: urcă pe Acum la cine le-a primit, iar semnalarea lor nu apare a doua oară', () => {
  const m = { id: 3, fel: 'vitrina', eticheta: 'Produse pentru vitrină', scurt: '6 × Croissant', text: 'mai trimite', de_la: 'Demo', unde: '', urgent: false }, s = { id: 8, pot_decide: true, status: 'deschisa', text: 'x', space_id: 'm' };
  const P = o => pasiiZilei(ctx('10:00', { ...deschid, semnalari: [s], ...o })).filter(p => /^(msg|semn):/.test(p.id)).map(p => p.id);
  assert.deepEqual(P({}), ['semn:8']); assert.deepEqual(P({ mesaje: { mie: [m], cu_drum: [8] } }), ['msg:3']); assert.deepEqual(P({ mesaje: { mie: [], cu_drum: [8] } }), []);
  const pericol = { ...m, id: 4, fel: 'neconform', eticheta: 'Pericol în produs', scurt: '3 × Croissant', text: 'aveau cioburi' }; assert.deepEqual(P({ mesaje: { mie: [{ ...m, id: 5, urgent: true }, pericol], cu_drum: [8] } }), ['msg:4', 'msg:5'], 'pericolul în produs trece înaintea celorlalte');
  const toti = pasiiZilei(ctx('10:00', { ...deschid, mesaje: { mie: [pericol], cu_drum: [] } })); assert.ok(toti.some(p => p.rang === 1), 'există și ceva în urmă'); assert.equal(toti[0].id, 'msg:4', 'și înaintea celor în urmă');
});
proba('ora din text', () => { assert.equal(acOraDin('până la 9:30'), '09:30'); assert.equal(acOraDin('dimineața'), ''); assert.equal(acOraDin('27:80'), ''); });
proba('ora de vară și de iarnă', () => { assert.equal(laOra('2026-07-01', '08:00'), '2026-07-01T05:00:00.000Z'); assert.equal(laOra('2026-12-22', '08:00'), '2026-12-22T06:00:00.000Z'); });
proba('nepontat, tura e aproape: Începe tura', () => { const r = pasulCurent(ctx('07:20', { ture: deschid.ture })); assert.equal(r.curent.id, 'intrare'); assert.equal(r.stare, 'lucru'); });
proba('nepontat, tura e mai târziu', () => { const r = pasulCurent(ctx('07:20', { ture: [tura('13:00', '20:00')] })); assert.equal(r.curent, null); assert.equal(r.stare, 'inainte'); assert.equal(r.urmatorul.ora, '13:00'); });
proba('nepontat și în întârziere: tot Începe tura', () => assert.equal(pasulCurent(ctx('11:00', { ture: deschid.ture })).curent.id, 'intrare'));
proba('liber azi, cu tura următoare', () => { const r = pasulCurent(ctx('10:00', { ture: [tura('08:00', '14:00', { day: '2026-12-23' })] })); assert.equal(r.stare, 'liber'); assert.equal(r.tura.urmatoarea.day, '2026-12-23'); });
proba('după clock-out: încheiat, nu din nou Începe tura', () => { const r = pasulCurent(ctx('19:00', { ture: deschid.ture, pontaj: intrat('07:25', { clock_out: iso('18:50') }) })); assert.equal(r.stare, 'incheiat'); assert.ok(r.tura.reluata); });
proba('două ture într-o zi: a doua se începe', () => { const r = pasulCurent(ctx('15:30', { ture: [tura('07:00', '12:00'), tura('16:00', '20:00', { id: 2, space_id: 'n' })], pontaj: intrat('07:00', { clock_out: iso('12:00') }) })); assert.equal(r.curent.id, 'intrare'); assert.equal(r.curent.space_id, 'n'); });
proba('cine deschide primește fișa de deschidere', () => { const r = pasulCurent(ctx('07:30', deschid)); assert.equal(r.curent.id, 'f:doc:1:0'); assert.deepEqual([r.etapa, r.pas, r.total], ['Deschidere', 1, 3]); });
proba('marcajele colegilor contează la progres', () => { const r = pasulCurent(ctx('07:40', { ...deschid, runs: [run(DESCH, 5)], marks: bif('', 5, 2, ALT) })); assert.equal(r.curent.idx, 2); assert.deepEqual([r.pas, r.total], [3, 3]); });
const venit = { ture: [tura('08:00', '16:00')], pontaj: intrat('07:50'), colegi: [{ closes: true }] };
proba('cine nu deschide: o vede dacă n-a început-o nimeni', () => assert.equal(pasulCurent(ctx('07:52', { ...venit, fise: [DESCH] })).curent.id, 'f:doc:1:0'));
proba('fișă deschisă fără bife nu e începută', () => assert.equal(pasulCurent(ctx('07:52', { ...venit, fise: [DESCH], runs: [run(DESCH, 5)] })).curent.id, 'f:doc:1:0'));
proba('cine nu deschide: nu o vede dacă o face un coleg', () => assert.equal(pasulCurent(ctx('07:55', { ...venit, fise: [DESCH], runs: [run(DESCH, 5)], marks: bif('', 5, 1, ALT) })).curent, null));
proba('cine nu deschide: o vede când e în urmă', () => { const r = pasulCurent(ctx('08:05', { ...venit, fise: [DESCH], runs: [run(DESCH, 5)], marks: bif('', 5, 1, ALT) })); assert.equal(r.curent.idx, 1); assert.ok(r.curent.intarziat); });
proba('cine vine la prânz nu primește deschiderea', () => assert.ok(!pasiiZilei(ctx('13:05', { ture: [tura('13:00', '19:30')], pontaj: intrat('12:55') })).some(p => p.cheie === 'doc:1')));
const gataD = { ...deschid, runs: [run(DESCH, 5)], marks: bif('', 5, 3) };
proba('sarcina cu oră: cu 15 minute înainte, nu mai devreme', () => {
  assert.equal(pasulCurent(ctx('09:44', gataD)).curent.idx, 3);                      // până atunci, cea fără oră
  const r = pasulCurent(ctx('09:45', gataD)); assert.equal(r.curent.titlu, 'La 10'); assert.equal(r.curent.intarziat, false); });
proba('în urmă are întâietate, cea mai veche prima', () => { const r = pasulCurent(ctx('12:20', gataD)); assert.equal(r.curent.titlu, 'La 10'); assert.ok(r.curent.intarziat); });
proba('sarcinile din afara turei mele nu sunt ale mele', () => { const t = pasiiZilei(ctx('13:10', { ture: [tura('13:00', '17:00')], pontaj: intrat('12:55') })).filter(p => p.cheie === 'taskuri:V').map(p => p.titlu); assert.deepEqual(t, ['Oricând']); });
const MOM = { ...ZILNIC, pasi: ['Înainte de deschidere', 'La sosirea mărfii', 'La prânz', 'Pe parcursul zilei', 'După prânz', 'Înainte de închidere'].map(s => ({ t: s, tip: 'pas', sec: s })) }, SEARA = { ...ZILNIC, cheie: 'taskuri-seara:V', tip: 'inchidere', pasi: ['Cu 30 de minute înainte de închidere · 19:00', 'Seara, la închidere', 'După închidere'].map(s => ({ t: s, tip: 'pas', sec: s })) };
const vede = (ora, x = {}) => pasiiZilei(ctx(ora, { ...deschid, fise: [MOM, SEARA], ...x })).filter(p => p.fel === 'fisa' && p.activ).map(p => p.titlu), dorm = { ture: [tura('13:00', '19:30', { closes: true })], pontaj: intrat('12:55') };
proba('momentele: ora vine din program, și sâmbăta', () => {
  const l = { opens: '07:30', closes: '18:00' }, s = { opens: '09:00', closes: '16:00' }, T = 'Zilnic, seara, cu 30 de minute înainte de închidere';
  assert.deepEqual([acMoment(T, l).termen, acMoment(T, s).termen], ['17:30', '15:30']); assert.deepEqual([acMoment('Zilnic, după prânz', l).la, acMoment('Zilnic, după prânz', s).la], ['16:00', '15:00']);
  assert.equal(acMoment('Zilnic, înainte de deschidere', s).termen, '09:00'); assert.equal(acMoment('Zilnic, la închidere', l), null); assert.equal(acMoment('Zilnic, înainte de închidere', {}).la, ''); });
proba('momentele: fiecare sarcină apare la vremea ei', () => {
  assert.deepEqual(vede('07:40'), ['Înainte de deschidere', 'Pe parcursul zilei']); assert.deepEqual(vede('08:05'), ['Înainte de deschidere', 'La sosirea mărfii', 'Pe parcursul zilei']);
  assert.ok(!vede('10:55').includes('La prânz')); assert.ok(vede('11:00').includes('La prânz')); assert.ok(!vede('15:55').includes('După prânz')); assert.ok(vede('16:00').includes('După prânz'));
  assert.deepEqual(vede('18:35').filter(x => /închidere/.test(x)), ['Cu 30 de minute înainte de închidere · 19:00', 'Înainte de închidere', 'Seara, la închidere', 'După închidere']); });
proba('momentele: în urmă doar la deschidere și la închidere', () => { const d = o => pasiiZilei(ctx(o, { ...deschid, fise: [MOM, SEARA] })).filter(p => p.intarziat).map(p => p.titlu);
  assert.deepEqual(d('08:10'), []); assert.deepEqual(d('08:16'), ['Înainte de deschidere']); assert.deepEqual(d('18:00'), ['Înainte de deschidere']); assert.ok(!d('19:50').includes('După închidere')); assert.ok(d('19:10').includes('Cu 30 de minute înainte de închidere · 19:00')); });
proba('momentele: cine vine la prânz nu primește dimineața', () => { const t = pasiiZilei(ctx('13:10', { ...dorm, fise: [MOM, SEARA] })).filter(p => p.fel === 'fisa').map(p => p.titlu); assert.ok(!t.some(x => /deschidere|mărfii|^La prânz/.test(x)), t.join()); assert.ok(t.includes('După prânz')); });
const toateBine = { ...gataD, runs: [run(DESCH, 5), run(ZILNIC, 6)], marks: [...bif('', 5, 3), ...bif('', 6, 2), { run_id: 6, idx: 3, status: 'nefacut', marked_by: EU }] };
proba('la zi: pasul următor cu ora lui; Fac acum îl aduce', () => { const r = pasulCurent(ctx('13:00', toateBine)); assert.equal(r.curent, null); assert.equal(r.stare, 'la_zi'); assert.equal(r.urmatorul.titlu, 'La 18');
  const f = pasulCurent(ctx('13:00', { ...toateBine, fortat: r.urmatorul.id })); assert.equal(f.curent.titlu, 'La 18'); assert.deepEqual([f.pas, f.total], [4, 4]); });
proba('închiderea: cu 60 de minute înainte, la cine închide', () => { assert.equal(pasulCurent(ctx('18:20', { ...toateBine, marks: toateBine.marks.concat({ run_id: 6, idx: 2, status: 'facut', marked_by: EU }) })).curent, null);
  const r = pasulCurent(ctx('18:31', { ...toateBine, marks: toateBine.marks.concat({ run_id: 6, idx: 2, status: 'facut', marked_by: EU }) })); assert.equal(r.curent.id, 'f:doc:2:0'); assert.deepEqual([r.pas, r.total], [1, 3]); });
proba('cine nu închide nu vede închiderea; dacă nu e trecut nimeni, o vede', () => {
  const x = { ture: [tura('12:00', '19:30')], pontaj: intrat('12:00'), fise: [INCH] };
  assert.ok(!pasiiZilei(ctx('18:45', { ...x, colegi: [{ closes: true }] })).some(p => p.fel === 'fisa')); assert.ok(pasiiZilei(ctx('18:45', { ...x, colegi: [{ closes: false }] })).some(p => p.fel === 'fisa'));
  assert.ok(!pasiiZilei(ctx('13:45', { ...x, ture: [tura('08:00', '14:00')], pontaj: intrat('08:00') })).some(p => p.fel === 'fisa')); });
proba('plecarea e ultima', () => { const m = [...bif('', 5, 3), ...bif('', 6, 4)], b = { ...deschid, runs: [run(DESCH, 5), run(ZILNIC, 6), run(INCH, 7)] };
  const a = pasulCurent(ctx('19:20', { ...b, marks: m })); assert.equal(a.curent.id, 'f:doc:2:0'); assert.ok(a.poatePleca);
  const r = pasulCurent(ctx('19:20', { ...b, marks: [...m, ...bif('', 7, 2)] })); assert.equal(r.curent.id, 'iesire'); assert.deepEqual([r.pas, r.total], [3, 3]); });
proba('laborator fără program: închidere după tură', () => { const r = pasulCurent(ctx('14:30', { ore: {}, fise: [INCH], ture: [tura('07:00', '15:00', { closes: true })], pontaj: intrat('07:00') })); assert.equal(r.curent.id, 'f:doc:2:0'); });
proba('clock-out uitat de ieri', () => { const r = pasulCurent(ctx('08:00', { ...deschid, pontaj: [{ id: 1, space_id: 'm', clock_in: iso('08:00', '2026-12-21'), clock_out: null }] })); assert.equal(r.curent.id, 'iesire'); assert.ok(r.curent.uitata); });
proba('tura de noapte nu e uitată și nu cere altă intrare', () => { const t = [{ ...tura('22:00', '06:00'), day: '2026-12-21' }], c = ctx('04:00', { ture: t, fise: [], pontaj: [{ id: 1, shift_id: 1, space_id: 'm', clock_in: iso('21:55', '2026-12-21'), clock_out: null }] }); const r = pasulCurent(c); assert.equal(r.stare, 'la_zi'); assert.equal(r.urmatorul.id, 'iesire');
  assert.equal(pasulCurent({ ...c, pontaj: [] }).curent.id, 'intrare'); });
const com = (id, zi, stari, x = {}) => ({ id, zi, stare: 'trimisa', ora: '', linii: stari.map((s, i) => ({ id: id * 10 + i, sectie: 'patiserie', produs: 'Produs ' + i, stare: s, raspuns: s === 'refuzata' ? 'Motiv' : '' })), ...x });
proba('producția: comenzile secției mele, întâi azi', () => { const r = pasulCurent(ctx('09:00', { ...venit, fise: [], sectii: ['patiserie'], comenzi: [com(2, '2026-12-23', ['noua']), com(1, ZI, ['noua', 'confirmata'])] })); assert.equal(r.curent.id, 'cmd:1'); assert.equal(r.curent.linii.length, 1); assert.deepEqual([r.pas, r.total], [1, 2]);
  assert.equal(pasulCurent(ctx('09:00', { ...venit, fise: [], sectii: ['brutarie'], comenzi: [com(1, ZI, ['noua'])] })).curent, null); });
proba('artizanul: comanda clientului de azi, numai patiseria; schimbată, se întoarce', () => { const L = (sectie, stare = 'noua') => ({ id: 1, sectie, stare, produs: 'X', cantitate: 1, unitate: 'buc' }), o = (updated_at, linii, x = {}) => ({ id: 7, zi: ZI, ora: '10:00', stare: 'trimisa', client_nume: 'Client inventat', updated_at, linii, ...x });
  const r = (d, x = {}) => pasulCurent(ctx('09:00', { ...venit, fise: [], deGatit: [d], ...x })).curent; const p = r(o('a', [L('patiserie'), L('brutarie'), L('patiserie', 'refuzata')])); assert.equal(p.id, 'gatit:7:a'); assert.equal(p.linii.length, 1);
  assert.equal(r(o('a', [L('brutarie')])), null); assert.equal(r(o('a', [L('patiserie')], { stare: 'anulata' })), null); const vazut = { amanari: { 'gatit:7:a': Date.parse('2099-01-01') } }; assert.equal(r(o('a', [L('patiserie')]), vazut), null); assert.equal(r(o('b', [L('patiserie')]), vazut).id, 'gatit:7:b'); });
proba('Done pe comanda clientului se numără ca făcut de om, iar ziua rămâne întreagă', () => { const o = { id: 7, zi: ZI, ora: '10:00', stare: 'trimisa', client_nume: 'Client inventat', updated_at: 'a', linii: [{ id: 1, sectie: 'patiserie', stare: 'noua', produs: 'X', cantitate: 1, unitate: 'buc' }] };
  const f = am => pasulCurent(ctx('09:00', { ...venit, fise: [], deGatit: [o], amanari: am })).facute, inainte = f({}), dupa = f({ 'gatit:7:a': Date.parse('2099-01-01') }); assert.equal(inainte.tot, false); assert.equal(dupa.tot, true); assert.deepEqual([dupa.eu - inainte.eu, dupa.total - inainte.total, dupa.total], [1, 1, dupa.din]); });
proba('o comandă dispărută din listă rămâne numărată', () => { const r = pasulCurent(ctx('09:00', { ...venit, fise: [], sectii: ['patiserie'], comenzi: [com(2, '2026-12-23', ['noua'])], disparute: [{ id: 'cmd:1', etapa: 'Comenzi', cat: 1 }, { id: 'cmd:2', etapa: 'Comenzi', cat: 1 }] })); assert.deepEqual([r.pas, r.total], [2, 2]); });
const liv = (id, stare, x = {}) => ({ id, zi: ZI, fel: 'comanda', titlu: 'Client ' + id, stare, ora: '', sofer_id: EU, al_meu: true, ...x });
proba('șoferul: fără tură, pe drum întâi, apoi după oră, apoi cele libere', () => { const L = [liv(1, 'de_facut', { sofer_id: null, al_meu: false }), liv(2, 'de_facut', { ora: '12:00' }), liv(3, 'de_facut', { ora: '11:00' }), liv(4, 'de_facut', { sofer_id: ALT, al_meu: false })];
  const f = l => pasulCurent(ctx('09:00', { eu: { id: EU, areTura: false }, fise: [], livrari: { sofer: true, lista: l } })); assert.equal(f(L).curent.id, 'liv:3'); assert.deepEqual([f(L).pas, f(L).total], [3, 9]);
  assert.equal(f([{ ...L[0], stare: 'pe_drum', al_meu: true }, ...L.slice(1)]).curent.ce, 'predau'); assert.equal(f([]).stare, 'la_zi'); });
proba('B2B: refuzate, fără șofer, fără răspuns, eveniment fără oameni', () => { const c = ctx('09:00', { eu: { id: EU, areTura: false }, fise: [], b2b: true, comenzi: [com(1, ZI, ['noua']), com(2, ZI, ['refuzata'])], livrari: { sofer: false, birou: true, lista: [liv(1, 'de_facut', { sofer_id: null })] }, evenimente: [{ id: 5, zi: '2026-12-24', ora_start: '18:00', titlu: 'Probă', oameni: [] }] });
  assert.deepEqual(pasiiZilei(c).filter(p => p.activ).map(p => p.id), ['ref:2:20', 'sof:1', 'far:1', 'evo:5']);
  const r = pasulCurent({ ...c, amanari: { 'ref:2:20': ms('09:00') + 9e8, 'sof:1': ms('09:30') } }); assert.equal(r.curent.id, 'far:1'); assert.equal(r.pas, 2); });
proba('Done pe comanda clientului, ținut în bază: gata pentru toți, iar o linie schimbată o aduce înapoi', () => { const L = (id, gata_la) => ({ id, sectie: 'patiserie', stare: 'confirmata', produs: 'X' + id, cantitate: 1, unitate: 'buc', gata_la }), r = (...linii) => pasiiZilei(ctx('09:00', { ...venit, fise: [], deGatit: [{ id: 7, zi: ZI, ora: '10:00', stare: 'trimisa', client_nume: 'C', updated_at: 'a', linii }] })).find(p => p.fel === 'gatit');
  assert.ok(r(L(1, null)).inBaza); assert.ok(!r(L(1)).inBaza); assert.ok(r(L(1, 'x'), L(2, 'x')).gata); const p = r(L(1, 'x'), L(2, null)); assert.ok(!p.gata); assert.deepEqual(p.linii.map(l => l.id), [2]); });
proba('secția: Done numai pe ce a confirmat ea, fără ce pregătește artizanul', () => { const o = (id, x, linie = {}) => ({ id, fel: 'b2b', zi: ZI, ora: '10:00', stare: 'trimisa', client_nume: 'C', pregatit_la: null, linii: [{ id, sectie: 'patiserie', stare: 'confirmata', produs: 'X', cantitate: 1, unitate: 'buc', gata_la: null, ...linie }], ...x });
  assert.deepEqual(pasiiZilei(ctx('09:00', { ...venit, fise: [], sectii: ['patiserie'], deTerminat: [o(1), o(2, { pregatit_la: 'm' }), o(3, {}, { stare: 'noua' }), o(4, {}, { sectie: 'brutarie' }), o(5, { fel: 'magazin' }), o(6, {}, { gata_la: undefined }), o(7, {}, { gata_la: 'x' })] })).filter(p => p.fel === 'gatit').map(p => [p.id, p.gata]), [['gata:1', false], ['gata:7', true]]); });
proba('B2B pe „Acum”: pașii vin din pagina lor, fără dubluri; ce e la aprobat nu cere nimic', () => { const k = com(1, ZI, ['refuzata']), c = ctx('09:00', { eu: { id: EU, areTura: false }, fise: [], b2b: true, comenzi: [k], livrari: { sofer: false, birou: true, lista: [liv(1, 'problema')] }, cb2b: [{ id: 'alege_altceva:1:a', comanda: k, titlu: 'T', text: '', cap: 'C', rang: 1 }, { id: 'cere_pret:2:a', comanda: k, asteapta: true, titlu: 'T', rang: 5 }, { id: 'sarcina:3', fel: 'sarcina', sarcina: { id: 3 }, titlu: 'S', text: '', cap: 'Până azi', rang: 4.5 }] });
  assert.deepEqual(pasiiZilei(c).filter(p => p.activ).map(p => p.id), ['cb:alege_altceva:1:a', 'sarcina:3']); });
proba('responsabilul: agenda și semnalările', () => { const c = ctx('09:00', { ...venit, fise: [], agenda: [{ id: 1, activ: true, titlu: 'A', stare: 'azi', pot_bifa: true, ora: '09:10' }, { id: 2, activ: true, titlu: 'B', stare: 'azi', pot_bifa: true }, { id: 3, activ: true, titlu: 'C', stare: 'azi', pot_bifa: false }, { id: 4, activ: true, titlu: 'D', stare: 'gata', bifat_azi: true, pot_bifa: true }], semnalari: [{ id: 7, space_id: 'm', text: 'S', status: 'deschisa', urgent: true, pot_decide: true }, { id: 8, space_id: 'm', text: 'Z', status: 'deschisa', pot_decide: true }] });
  assert.deepEqual(pasiiZilei(c).filter(p => p.activ).map(p => p.id), ['semn:7', 'ag:1', 'ag:2', 'semn:8']); assert.deepEqual(pasulCurent({ ...c, semnalari: [] }).pas, 2); });
proba('ziua întreagă, minut cu minut: pasul nu trece de total și nu sare înapoi după o salvare', () => {
  const runs = [run(DESCH, 5), run(ZILNIC, 6), run(INCH, 7)], marks = [], ultim = {}; let facuti = 0;
  for (let m = 0; m < 730; m++) { const c = { ...ctx('07:30', { ...deschid, runs, marks }), now: ms('07:30') + m * 60000 }, r = pasulCurent(c), p = r.curent; if (!p) continue;
    assert.ok(r.pas >= 1 && r.pas <= r.total); assert.ok(r.pas >= (ultim[r.etapa] || 0), r.etapa); ultim[r.etapa] = r.pas;
    if (p.id === 'iesire') { assert.equal(facuti, 9); return; } marks.push({ run_id: p.run_id, idx: p.idx, status: 'facut', marked_by: EU }); facuti++; }
  assert.fail('nu s-a ajuns la Încheie tura'); });
const VITR = { responsabili: [EU], linii: [{ id: 1, produs: 'Produs', unitate: 'buc', cantitate: 10, ramas: null }], primit_gata: false, ramas_gata: false }, areP = (c, id) => pasiiZilei(c).some(p => p.id === id);
proba('vitrina: responsabilul scrie întâi ce a primit, apoi seara ce a rămas', () => { const z = { ture: [tura('08:00', '19:30')], pontaj: intrat('07:55'), fise: [], vitrina: VITR };
  assert.equal(pasulCurent(ctx('08:10', z)).curent.id, 'vt:primit'); const g = { ...z, vitrina: { ...VITR, primit_gata: true } }; assert.equal(pasulCurent(ctx('18:29', g)).curent, null); assert.equal(pasulCurent(ctx('18:30', g)).curent.id, 'vt:ramas');
  assert.equal(pasulCurent(ctx('19:31', g)).curent.intarziat, true); assert.equal(pasulCurent(ctx('19:31', { ...g, vitrina: { ...g.vitrina, ramas_gata: true } })).curent.id, 'iesire'); });
proba('vitrina: în ziua cu închidere mai devreme, rămasul se leagă de ora acelei zile', () => { const z = { ture: [tura('08:00', '19:30')], pontaj: intrat('07:55'), fise: [], vitrina: { ...VITR, primit_gata: true, inchide: '16:00' } };
  assert.equal(pasulCurent(ctx('14:59', z)).curent, null); assert.equal(pasulCurent(ctx('15:00', z)).curent.id, 'vt:ramas'); });
proba('vitrina: responsabilul pleacă devreme, ce a rămas scrie cine închide', () => { const resp = { user_id: ALT, starts: '08:00:00', ends: '17:00:00' }, eu = { ture: [tura('08:00', '17:00')], pontaj: intrat('07:55'), vitrina: VITR }; assert.ok(!areP(ctx('16:50', eu), 'vt:ramas'));
  const inchid = { ture: [tura('11:00', '19:30', { closes: true })], pontaj: intrat('10:55'), colegi: [resp], vitrina: { ...VITR, responsabili: [ALT] } }; assert.ok(areP(ctx('18:40', inchid), 'vt:ramas')); assert.ok(!areP(ctx('18:40', inchid), 'vt:primit'));
  assert.ok(!areP(ctx('18:40', { ...inchid, colegi: [{ ...resp, ends: '19:30:00' }] }), 'vt:ramas')); });
proba('vitrina: fără responsabil azi, ce a venit scrie cine deschide; fără date, nimic', () => { assert.ok(areP(ctx('07:40', { ...deschid, vitrina: { ...VITR, responsabili: [ALT] } }), 'vt:primit')); assert.ok(!pasiiZilei(ctx('07:40', deschid)).some(p => p.fel === 'vitrina')); });
const st = (plin, gata, schimbari = []) => ({ plin, gata, schimbari }), prP = (c, f = p => p.activ) => pasiiZilei(c).filter(p => p.fel === 'productie' && f(p)).map(p => p.id), DIF = [{ k: 'x', plus: 1 }];
proba('producția: întâi umplerea, apoi cremele; fără date, nimic', () => { const z = { ...venit, fise: [] }, cu = (umplere, urgent) => pasulCurent(ctx('08:10', { ...z, productie: { stari: { creme: st(true, false), umplere: st(true, umplere), ...(urgent && { urgent }) } } })).curent.id; assert.equal(cu(false), 'pr:umplere'); assert.equal(cu(true), 'pr:creme');
  assert.equal(cu(false, st(true, false)), 'pr:urgent'); assert.equal(cu(false, st(true, true)), 'pr:umplere'); assert.equal(cu(false, st(false, false)), 'pr:umplere');
  assert.deepEqual(prP(ctx('08:10', { ...z, productie: { stari: { creme: st(false, false) } } }), () => true), []); assert.deepEqual(prP(ctx('08:10', { ...z, pontaj: [], productie: { stari: { creme: st(true, false) } } }), () => true), []); });
proba('producția: după Done, o schimbare e un pas nou, iar cel făcut rămâne făcut', () => { const r = pasulCurent(ctx('08:10', { ...venit, fise: [], productie: { stari: { creme: st(true, true, DIF) } } })); assert.equal(r.curent.id, 'pr:creme:nou'); assert.deepEqual([r.pas, r.total], [2, 2]); });
proba('cumpărăturile: diseară în ziua listei, imediat după ea; șoferul și fără tură', () => { const l = (listaAzi, ce = 'furnizor') => ({ listaAzi, stari: { [ce]: st(true, false) } }), z = { ...venit, fise: [] }; assert.deepEqual(prP(ctx('14:59', { ...z, productie: l(true) })), []); assert.equal(pasulCurent(ctx('14:59', { ...z, productie: l(true) })).urmatorul.moment, 'diseară'); assert.deepEqual(prP(ctx('15:00', { ...z, productie: l(true) })), ['pr:furnizor']); assert.deepEqual(prP(ctx('09:00', { ...z, productie: l(false) })), ['pr:furnizor']);
  const s = { eu: { id: EU, areTura: false }, fise: [], livrari: { sofer: true, lista: [] }, productie: l(true, 'magazin') }; assert.deepEqual(prP(ctx('17:59', s)), []); assert.deepEqual(prP(ctx('18:00', s)), ['pr:magazin']); });
proba('ce se face în magazin: responsabilul sau, fără el, cine deschide', () => { const p = { responsabili: [EU], stari: { local: st(true, false) } }, alt = { ...p, responsabili: [ALT] }; assert.deepEqual(prP(ctx('08:10', { ...venit, productie: p })), ['pr:local']); assert.deepEqual(prP(ctx('08:10', { ...venit, productie: alt })), []); assert.deepEqual(prP(ctx('08:10', { ...deschid, productie: alt })), ['pr:local']); assert.deepEqual(prP(ctx('08:10', { ...deschid, colegi: [{ user_id: ALT, starts: '08:00', ends: '16:00' }], productie: alt })), []); });
proba('ce lipsește: după umplut, înainte de creme; rezolvat de altul, nu mai cere nimic', () => { const q = (x = {}) => ({ k: 'r', fel: 'reteta', nume: 'X', cui: ['artizan'], rezolvat: null, ...x }), a = probleme => ctx('08:10', { ...venit, fise: [], productie: { rol: 'artizan', probleme, stari: { umplere: st(true, false), creme: st(true, false) } } });
  assert.deepEqual(prP(a([q()])), ['pr:umplere', 'pr:lipsa:r', 'pr:creme']); assert.deepEqual(prP(a([q({ rezolvat: { de: 'Altul' } })])), ['pr:umplere', 'pr:creme']); });
proba('ce lipsește la magazin: responsabilul, îndată ce se știe', () => { const q = { k: 'n', fel: 'netrimisa', nume: 'X', cui: ['magazin'], rezolvat: null }, c = (ora, resp, fel = 'netrimisa') => prP(ctx(ora, { ...venit, fise: [], productie: { rol: 'magazin', responsabili: [resp], probleme: [{ ...q, fel }], stari: {} } })); assert.deepEqual(c('08:10', EU), ['pr:lipsa:n']); assert.deepEqual(c('15:59', EU), ['pr:lipsa:n']); assert.deepEqual(c('08:10', EU, 'crema'), ['pr:lipsa:n']); assert.deepEqual(c('15:59', ALT), []); });
proba('biroul își vede problemele și fără tură', () => assert.deepEqual(prP({ ...ctx('09:00', { eu: { id: EU, areTura: false }, fise: [], productie: { rol: 'birou', stari: {}, probleme: [{ k: 'c', fel: 'client', nume: 'X', cui: ['birou'], rezolvat: null }] } }), b2b: true }), ['pr:lipsa:c']));
console.log(`${nr} probe trecute${process.exitCode ? ', unele au picat' : ''}.`);
