// Comanda magazinelor în baza de date: BANC_BAZA=<baza> MIGRARE=<fișierul .sql> node tools/banc/test_vitrina.js [parte din numele probei]
// Baza se face cu refa_baza.sh și adauga_horeca.sh. Ceasul este al probei (proba.ceas), nu al calculatorului.
const { execFileSync } = require('child_process'), fs = require('fs'), path = require('path'), assert = require('assert');
const BAZA = process.env.BANC_BAZA; if (!BAZA || BAZA === 'ghid') throw new Error('Dă baza ta în BANC_BAZA.');
const psql = sql => execFileSync('su', ['postgres', '-c', `psql -p 54329 -d ${BAZA} -At -q -v ON_ERROR_STOP=1`], { input: sql, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'], maxBuffer: 64e6 }).trim();
const q = sql => psql(sql), nr = t => +q(`select count(*) from ${t}`), U = k => '00000000-0000-0000-0000-0000000000' + k, lit = v => v === null ? 'null' : typeof v === 'object' ? `'${JSON.stringify(v).replace(/'/g, "''")}'::jsonb` : typeof v === 'string' ? `'${v.replace(/'/g, "''")}'` : String(v);
const ca = (k, f, a = {}, rol = 'authenticated') => { const o = psql(`begin; set local role ${rol}; select set_config('request.jwt.claim.sub', '${k ? U(k) : ''}', true) \\g /dev/null\nselect to_jsonb(x) from (select public.${f}(${Object.entries(a).map(([n, v]) => `${n} => ${lit(v)}`).join(', ')}) as r) x; commit;`); return JSON.parse(o).r; };
const pica = (f, re) => { let m = null; try { f(); } catch (e) { m = String(e.stderr || e.message); } assert.ok(m !== null, 'trebuia refuzat: ' + re); assert.match(m, re); };
const FIX = fs.readFileSync(path.join(__dirname, 'fixture_vitrina.sql'), 'utf8');
const ceas = t => q(`delete from proba.ceas; insert into proba.ceas values ('${t}'::timestamp at time zone 'Europe/Bucharest')`), cron = t => { if (t) ceas(t); psql('select public.cmag_la_ora()'); };
const MESAJE = () => q(`select string_agg(right(user_id::text, 2) || ' | ' || title || ' | ' || body, E'\\n' order by id) from public.notifications`), cui = () => q(`select coalesce(string_agg(distinct right(user_id::text, 2), ','), '') from public.notifications`);
const linii = (zi, s) => q(`select string_agg(l.produs_nume || ' ' || trim_scale(l.cantitate) || ' ' || l.sectie, ', ' order by l.id) from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id where c.zi = '${zi}' and c.space_id = '${s}' and c.stare = 'trimisa'`);
const FIXA = 'Croissant de probă 20 patiserie, Melc de probă 5 patiserie, Pâine de probă 10 brutarie, Focaccia de probă 1.2 brutarie', TREI = ['porumbescu', 'dumbravita', 'fructus'];
const curat = () => psql(FIX), curata = () => q('delete from public.notifications; delete from public.activitate; delete from public.notificari_trimise');
// Pornit, cu tot ce trebuie, din ziua dată; f3 conduce agentul, f2 aprobă.
function pornit(prima = '2027-01-07', la = '2027-01-05 12:00') { curat(); ceas(la); q(`select public.cmag_pune_om('proba.f3', 'agent'), public.cmag_pune_om('proba.f2', 'aproba'); update public.cmag_setari set prima_zi = '${prima}'`);
  ca('f3', 'comanda_agent_porneste', { p_pornit: true, p_motiv: 'probă' }); ca('f3', 'comanda_agent_mod', { p_mod: 'pornit', p_motiv: 'probă' }); curata(); }
// Limitele și o zi trecută, pentru joi 7 ianuarie.
function date({ s = 'porumbescu', cro = { vandut: 12, ramas: 8 }, melc = { vandut: 5, ramas: 0, ultima_vanzare: '13:10' }, paine = { vandut: 8, ramas: 2 }, sapt = 1, zi = '2026-12-31', plina = 20 } = {}) {
  ca('f3', 'comanda_agent_limite', { p_limite: { saptamani: sapt, la_inchidere: [901, 902, 903].map(id => ({ id, bucati: 2 })), vitrina: TREI.map(id => ({ id, bucati: plina })) }, p_motiv: 'probă' });
  const r = (produs_id, primit, x) => ({ produs_id, primit, transferat: 0, ultima_vanzare: '15:30', vandut_inainte: Math.min(x.vandut, 6), ...x });
  return ca(null, 'cmag_date_zi', { p_zi: zi, p_space: s, p: [r(901, 20, cro), r(902, 5, melc), r(903, 10, paine)] }, 'service_role'); }
const card = k => ca(k, 'decizii_de_luat').filter(x => x.sursa === 'comanda')[0], done = (k, c, date = null) => ca(k, 'decizie_ia', { p_org: c.org, p_sursa: 'comanda', p_id: c.id, p_decizie: 'aproba', p_nota: '', p_date: date });
const lin = (s, p, zi = '2027-01-07') => +q(`select id from public.cmag_linii where zi = '${zi}' and space_id = '${s}' and produs_nume like '${p}%'`);
const ponteaza = (k, t) => q(`set session_replication_role = replica; insert into public.clockings (user_id, space_id, clock_in) values ('${U(k)}', 'porumbescu', '${t}+02')`);
let bune = 0; const doar = process.argv.slice(2), T = {};

T['oprit: zero urme, oricât rulează'] = () => {
  curat(); for (const t of ['2027-01-06 09:00', '2027-01-06 18:55', '2027-01-06 19:00', '2027-01-06 23:00', '2027-01-07 08:00', '2027-01-07 19:05']) cron(t);
  for (const t of ['public.notifications', 'public.cmd_comenzi', 'public.activitate', 'public.cmag_zile', 'public.cmag_istoric', 'public.notificari_trimise']) assert.equal(nr(t), 0, t);
  ceas('2027-01-07 10:00'); for (const k of ['e1', 'e2', 'e3', 'e4', 'e5', 'a1', 'a2', 'a3', 'a4', 'f2', 'f3']) { assert.equal(ca(k, 'vitrina_rol'), null, k); assert.equal(ca(k, 'vitrina_zi', { p_space: 'porumbescu' }), null, k); }
  for (const k of ['f2', 'f3']) assert.equal(card(k), undefined); pica(() => ca('f2', 'comanda_agent'), /Nu ai acces/);
};
T['tabelele și funcțiile interne nu se ating din pagină'] = () => {
  curat(); assert.equal(q(`select string_agg(c.relname, ',') from pg_class c where c.relname like 'cmag\\_%' and c.relkind = 'r' and (not relrowsecurity or has_table_privilege('authenticated', c.oid, 'select') or has_table_privilege('anon', c.oid, 'select') or has_table_privilege('authenticated', c.oid, 'insert'))`), '');
  assert.equal(q(`select string_agg(p.proname, ',' order by 1) from pg_proc p where pronamespace = 'public'::regnamespace and (proname like 'cmag\\_%' or proname = 'vitrina_fixe') and (has_function_privilege('authenticated', oid, 'execute') or has_function_privilege('anon', oid, 'execute'))`), '');
  assert.equal(q(`select string_agg(p.proname, ',') from pg_proc p where (proname like 'comanda\\_agent%' or proname in ('vitrina_rol','vitrina_zi','vitrina_salveaza','vitrina_anuleaza','decizii_de_luat','decizie_ia','decizii_de_luat_baza','decizie_ia_baza')) and has_function_privilege('anon', oid, 'execute')`), '');
  assert.equal(q(`select string_agg(p.proname, ',') from pg_proc p where (proname like 'cmag\\_%' or proname like 'comanda\\_agent%' or proname like 'vitrina\\_%') and pronamespace = 'public'::regnamespace and prosecdef and not coalesce(proconfig::text, '') like '%search_path=%'`), '');
  pica(() => ca('e1', 'cmag_trimite', { p_zi: '2027-01-07' }), /permission denied/); pica(() => psql(`set role authenticated; select horeca.decizii_de_luat_baza()`), /permission denied/);
};
T['umbra: calculează și salvează, zero mesaje, zero comenzi'] = () => {
  curat(); ceas('2027-01-05 12:00'); q(`select public.cmag_pune_om('proba.f3', 'agent')`); ca('f3', 'comanda_agent_mod', { p_mod: 'umbra', p_motiv: 'probă' }); date();
  cron('2027-01-06 10:00'); cron('2027-01-06 19:00'); cron('2027-01-07 09:30');
  assert.equal(q(`select propus from public.cmag_linii where zi = '2027-01-07' and space_id = 'porumbescu' and produs_id = 901`), '16'); assert.equal(nr('public.cmag_zile where trimis_la is not null'), 0);
  for (const t of ['public.notifications', 'public.cmd_comenzi', 'public.activitate']) assert.equal(nr(t), 0, t);
  ceas('2027-01-07 10:00'); for (const k of ['e1', 'e2', 'e5', 'a1', 'f2']) { assert.equal(ca(k, 'vitrina_rol'), null); assert.equal(ca(k, 'vitrina_zi', { p_space: 'porumbescu' }), null); } assert.equal(card('f2'), undefined); assert.equal(ca('f3', 'vitrina_rol'), 'agent');
};
T['pornirea cere tot ce trebuie'] = () => {
  curat(); ceas('2027-01-05 12:00'); q(`select public.cmag_pune_om('proba.f3', 'agent')`); pica(() => ca('f3', 'comanda_agent_mod', { p_mod: 'pornit', p_motiv: 'probă' }), /Nu e stabilită prima zi.*Nimeni nu este trecut să aprobe/);
  q(`select public.cmag_pune_om('proba.f2', 'aproba'); update public.cmag_setari set prima_zi = '2027-01-06'`); pica(() => ca('f3', 'comanda_agent_mod', { p_mod: 'pornit', p_motiv: 'probă' }), /e trecută ca închisă/);
  pica(() => ca('f3', 'comanda_agent_mod', { p_mod: 'umbra', p_motiv: ' ' }), /Scrie motivul/); pica(() => ca('f2', 'comanda_agent_mod', { p_mod: 'umbra', p_motiv: 'probă' }), /Nu ai acces/); pica(() => q(`select public.cmag_pune_om('proba.e1', 'aproba')`), /nu vede ecranele/);
};
T['fiecare rol vede numai ce îi trebuie'] = () => {
  pornit(); assert.equal(ca('e1', 'vitrina_rol'), null, 'înainte de prima zi'); cron('2027-01-06 19:00'); ceas('2027-01-07 09:00');
  assert.deepEqual(Object.fromEntries(['e1', 'e2', 'e3', 'e5', 'a1', 'a2', 'a3', 'a4', 'f2', 'f3'].map(k => [k, ca(k, 'vitrina_rol')])), { e1: 'magazin', e2: 'magazin', e3: null, e5: 'magazin', a1: null, a2: null, a3: null, a4: null, f2: 'aproba', f3: 'agent' });
  assert.equal(ca('e1', 'vitrina_zi', { p_space: 'porumbescu' }).linii.length, 4); assert.equal(ca('e1', 'vitrina_zi', { p_space: 'fructus' }), null); assert.equal(ca('e5', 'vitrina_zi', { p_space: 'porumbescu' }), null); assert.equal(ca('a1', 'vitrina_zi', { p_space: 'porumbescu' }), null); assert.equal(ca('f2', 'vitrina_zi', { p_space: 'porumbescu' }), null);
  for (const k of ['e1', 'a1', 'f2']) for (const [f, a] of [['comanda_agent', {}], ['comanda_agent_porneste', { p_pornit: false, p_motiv: 'probă' }], ['comanda_agent_limite', { p_limite: {}, p_motiv: 'probă' }], ['comanda_agent_schimba', { p_space: 'porumbescu', p_produs: 1, p_cantitate: 1, p_motiv: 'probă' }], ['comanda_agent_opreste', { p_space: 'porumbescu', p_opreste: true, p_motiv: 'probă' }]]) pica(() => ca(k, f, a), /Nu ai acces/);
};
T['19:00 fără aprobare: pleacă fixa, o singură dată, la secția corectă'] = () => {
  pornit(); date(); cron('2027-01-06 10:00'); assert.equal(q(`select string_agg(title, ',') from public.notifications where user_id = '${U('f2')}'`), 'Comanda de mâine: 2 schimbări'); curata();
  cron('2027-01-06 18:55'); assert.equal(nr('public.cmd_comenzi'), 0); curata(); cron('2027-01-06 19:00'); cron('2027-01-06 19:05'); cron('2027-01-06 22:00');
  for (const s of TREI) assert.equal(linii('2027-01-07', s), FIXA, s); assert.equal(nr('public.cmd_comenzi'), 3); assert.equal(nr("public.livrari where fel = 'magazin' and zi = '2027-01-07'"), 3);
  assert.equal(nr('public.cmd_linii where tarzie'), 0); assert.equal(q(`select string_agg(right(user_id::text, 2) || ' ' || title, ',' order by user_id) from public.notifications where title like 'Comanda magazinelor%'`), 'a1 Comanda magazinelor · joi 07.01,a2 Comanda magazinelor · joi 07.01,a6 Comanda magazinelor · joi 07.01', 'secțiile și șeful de producție, câte unul'); assert.ok(!/f2/.test(cui()), MESAJE()); assert.equal(nr('public.activitate'), 1); assert.match(q('select text from public.activitate'), /a plecat automat, fără schimbări/);
  assert.equal(card('f2'), undefined);
};
T['aprobare: un Done pentru toate, apoi pleacă exact ce s-a aprobat'] = () => {
  pornit(); date(); date({ s: 'fructus', melc: { vandut: 3, ramas: 2 } }); cron('2027-01-06 10:00'); curata(); const c = card('f2');
  assert.equal(c.eticheta, 'Comanda de mâine'); assert.deepEqual(c.magazine.map(m => m.linii.map(l => `${l.produs} ${l.fix}>${l.propus}`)), [['Croissant de probă 20>16', 'Melc de probă 5>7'], ['Croissant de probă 20>16']]); assert.match(JSON.stringify(c.magazine), /S-a terminat la 13:10/); assert.equal('productie' in c, false); assert.equal(card('f3'), undefined, 'administratorul nu aprobă');
  pica(() => done('f3', c), /numai cine este trecut/); pica(() => ca('f2', 'decizie_ia', { p_org: c.org, p_sursa: 'comanda', p_id: c.id, p_decizie: 'respinge', p_nota: '', p_date: null }), /un singur răspuns/);
  assert.equal(done('f2', c).stare, 'salvat'); assert.equal(nr('public.notifications'), 0); assert.deepEqual(done('f2', c), { stare: 'deja', decizie: 'aproba', de: q(`select full_name from profiles where user_id = '${U('f2')}'`), eu: true }); assert.equal(card('f2'), undefined); assert.equal(nr('public.activitate'), 1);
  cron('2027-01-06 19:00'); assert.match(linii('2027-01-07', 'porumbescu'), /Croissant de probă 16 .*Melc de probă 7 /); assert.match(linii('2027-01-07', 'fructus'), /Croissant de probă 16 .*Melc de probă 5 /); assert.equal(linii('2027-01-07', 'dumbravita'), FIXA);
  assert.equal(nr(`public.notifications where user_id = '${U('e1')}' and title like 'Comanda ta%'`), 1); assert.equal(nr(`public.notifications where user_id = '${U('e5')}' and title like 'Comanda ta%'`), 0); assert.deepEqual(q(`select fix || '|' || propus || '|' || aprobat || '|' || motiv || '|' || (date_folosite->'zile'->0->>'vandut') from public.cmag_linii where id = ${lin('porumbescu', 'Croissant')}`).split('|'), ['20', '16', '16', 'Săptămâna trecută s-au vândut 12 din 20', '12']);
};
T['aprobare parțială: ce a hotărât administratorul nu se mai aprobă; cardul vechi e refuzat'] = () => {
  pornit(); date(); cron('2027-01-06 10:00'); const vechi = card('f2'); ca('f3', 'comanda_agent_schimba', { p_space: 'porumbescu', p_produs: lin('porumbescu', 'Croissant'), p_cantitate: 25, p_motiv: 'grup anunțat' });
  pica(() => done('f2', vechi), /s-a schimbat între timp/); const c = card('f2'); assert.deepEqual(c.magazine[0].linii.map(l => l.produs), ['Melc de probă']); assert.equal(c.titlu, 'O schimbare față de comanda fixă'); done('f2', c);
  cron('2027-01-06 19:00'); assert.match(linii('2027-01-07', 'porumbescu'), /Croissant de probă 25 .*Melc de probă 7 /);
};
T['aprobare după ora-limită: refuzată, rămâne fixa'] = () => {
  pornit(); date(); cron('2027-01-06 10:00'); const c = card('f2'); ceas('2027-01-06 19:00'); assert.equal(card('f2'), undefined); pica(() => done('f2', c), /Ora-limită a trecut/); cron(); assert.equal(linii('2027-01-07', 'porumbescu'), FIXA); ceas('2027-01-07 09:00'); pica(() => done('f2', c), /din altă zi/);
};
T['zile închise: 1–6 ianuarie nicio comandă; comanda de joi 7 se dă miercuri 6, cu magazinul închis'] = () => {
  pornit('2026-12-30', '2026-12-29 12:00'); for (const z of ['2026-12-29', '2026-12-30', '2026-12-31', '2027-01-01', '2027-01-02', '2027-01-03', '2027-01-04', '2027-01-05']) { cron(z + ' 10:00'); cron(z + ' 19:00'); }
  assert.equal(q(`select string_agg(distinct zi::text, ',' order by zi::text) from public.cmd_comenzi`), '2026-12-30,2026-12-31'); assert.equal(ca('f3', 'comanda_agent').zi, '2027-01-07'); cron('2027-01-06 19:00'); assert.equal(nr("public.cmd_comenzi where zi = '2027-01-07'"), 3); assert.equal(nr("public.cmd_comenzi where zi between '2027-01-01' and '2027-01-06'"), 0);
};
T['un singur magazin închis; ziua închisă a magazinului nu e a producției'] = () => {
  pornit(); q(`select horeca.zi_program('2027-01-07', 'inchis', 'DUMBRAVITA', 'probă')`); cron('2027-01-06 19:00'); assert.equal(linii('2027-01-07', 'dumbravita'), ''); assert.equal(linii('2027-01-07', 'fructus'), FIXA);
  assert.equal(nr("horeca.zile_program where stare = 'inchis' and (locatie_id is null or locatie_id like 'LAB-%' or locatie_id = 'B2B')"), 0); q(`insert into public.cmd_comenzi (fel, client_nume, zi, created_by) values ('b2b', 'Client de probă', '2027-01-04', '${U('a3')}')`); assert.equal(nr("public.cmd_comenzi where zi = '2027-01-04'"), 1);
  const f = JSON.parse(q(`select public.vitrina_fixe('2027-01-03', '2027-01-07')`)); assert.deepEqual(f.map(x => x.zi + x.space_id), ['2027-01-07porumbescu', '2027-01-07fructus']); assert.deepEqual(f[0].linii[3], { produs_id: null, produs: 'Focaccia de probă', cantitate: 1.2, unitate: 'kg', sectie: 'brutarie' });
};
T['sărbătoare fără răspuns: nu pleacă, întreabă administratorul o dată'] = () => {
  pornit(); q(`delete from horeca.zile_program where zi = '2027-01-07' and locatie_id is not null; delete from public.shifts where day = '2027-01-07'`); curata(); cron('2027-01-06 10:00'); cron('2027-01-06 19:00'); assert.equal(nr('public.cmd_comenzi'), 0); assert.equal(MESAJE().split('\n').length, 1, MESAJE()); assert.match(MESAJE(), /^f3 \| Mâine e deschis sau închis/);
};
T['31 decembrie: rămasul se leagă de 16:00, nu de ora obișnuită'] = () => {
  pornit('2026-12-31', '2026-12-30 12:00'); cron('2026-12-30 19:00'); ceas('2026-12-31 09:00'); assert.equal(ca('e1', 'vitrina_zi', { p_space: 'porumbescu' }).inchide, '16:00'); assert.equal(q(`select inchide from public.cmag_program('porumbescu', '2027-01-07')`), '18:00:00'); assert.equal(q(`select deschis from public.cmag_program('porumbescu', '2027-01-06')`), 'f');
  // terminat la 14:00, cu 2 ore înainte de închiderea de la 16:00: devreme, deci cererea a fost mai mare. La 15:00 nu mai e devreme.
  const p = o => { pornit(); date({ melc: { vandut: 5, ramas: 0, ultima_vanzare: o } }); q(`select public.cmag_calculeaza('2027-01-07')`); return q(`select propus || ' ' || motiv from public.cmag_linii where id = ${lin('porumbescu', 'Melc')}`); }; assert.match(p('14:00'), /^7 S-a terminat la 14:00/); assert.match(p('15:00'), /^7 Săptămâna trecută/);
};
T['produs fără cod: pleacă fix, agentul nu îl atinge'] = () => {
  pornit(); date(); cron('2027-01-06 10:00'); assert.equal(q(`select fix || '|' || propus || '|' || pastrat from public.cmag_linii where id = ${lin('porumbescu', 'Focaccia')}`), '1.2|1.2|Nu e în catalog'); cron('2027-01-06 19:00'); assert.equal(q(`select count(*) || ' ' || min(sectie) || ' ' || min(unitate) from public.cmd_linii where produs_id is null`), '3 brutarie kg');
};
T['limite nestabilite: agentul păstrează fixa și scrie de ce'] = () => {
  pornit(); cron('2027-01-06 10:00'); assert.deepEqual(q(`select distinct pastrat from public.cmag_linii where zi = '2027-01-07'`).split('\n').sort(), ['Nu e stabilit câte săptămâni se compară', 'Nu e în catalog']); assert.equal(card('f2'), undefined); assert.ok(!/f2/.test(cui())); assert.equal(ca('f3', 'comanda_agent').lipsuri.length, 6);
  pornit(); date(); ca('f3', 'comanda_agent_limite', { p_limite: { la_inchidere: [{ id: 901, bucati: null }], vitrina: [{ id: 'porumbescu', bucati: null }] }, p_motiv: 'probă' }); cron('2027-01-06 10:00');
  assert.equal(q(`select string_agg(propus || ' ' || pastrat, '|' order by position) from public.cmag_linii where zi = '2027-01-07' and space_id = 'porumbescu'`), '20 Minimul de vitrină nu e stabilit|7 |10 |1.2 Nu e în catalog');
};
T['limita: 20% sau 2 bucăți, oricare e mai mare; minimul; vitrina sub jumătate'] = () => {
  const p = (o, l) => { pornit(); date(o); if (l) ca('f3', 'comanda_agent_limite', { p_limite: l, p_motiv: 'probă' }); q(`select public.cmag_calculeaza('2027-01-07')`); return q(`select string_agg(propus::text, ',' order by position) from public.cmag_linii where zi = '2027-01-07' and space_id = 'porumbescu' and produs_id is not null`); };
  assert.equal(p({ cro: { vandut: 1, ramas: 19 }, melc: { vandut: 0, ramas: 5 }, paine: { vandut: 0, ramas: 10 }, plina: 10 }), '16,3,8'); assert.equal(p({ cro: { vandut: 20, ramas: 0, ultima_vanzare: '15:50' }, melc: { vandut: 4, ramas: 1 }, paine: { vandut: 10, ramas: 0, ultima_vanzare: '09:00' } }), '22,6,12');
  assert.equal(p({ cro: { vandut: 1, ramas: 19 }, melc: { vandut: 1, ramas: 4 } }, { la_inchidere: [{ id: 902, bucati: 4 }] }), '16,5,10', 'nu coboară sub minim'); assert.equal(p({ cro: { vandut: 1, ramas: 19 }, plina: 60 }), '20,7,10', 'vitrina ar coborî sub jumătate');
};
T['mai multe săptămâni: zilele închise nu intră în medie; o zi fără date păstrează fixa'] = () => {
  pornit(); date(); date({ zi: '2026-12-24', cro: { vandut: 16, ramas: 4 }, sapt: 2 }); q(`select public.cmag_calculeaza('2027-01-07')`); const r = () => q(`select propus || ' ' || motiv || pastrat from public.cmag_linii where id = ${lin('porumbescu', 'Croissant')}`); assert.equal(r(), '16 În 2 săptămâni s-au vândut în medie 14 din 20');
  ca('f3', 'comanda_agent_limite', { p_limite: { saptamani: 3 }, p_motiv: 'probă' }); q(`select public.cmag_calculeaza('2027-01-07')`); assert.match(r(), /^20 Lipsesc date din/); q(`select horeca.zi_program('2026-12-17', 'inchis', 'PORUMBESCU', 'probă'); select public.cmag_calculeaza('2027-01-07')`); assert.match(r(), /^16 În 2 săptămâni/);
};
T['marfa nu se închide: rămâne fixa, află numai responsabilul magazinului'] = () => {
  pornit('2026-12-31', '2026-12-30 12:00'); cron('2026-12-30 19:00'); ceas('2026-12-31 08:00'); const v = ca('e1', 'vitrina_zi', { p_space: 'porumbescu' }).linii; ca('e1', 'vitrina_salveaza', { p_space: 'porumbescu', p_ce: 'primit', p_linii: v.map(l => ({ id: l.id, cantitate: l.cantitate })) });
  ceas('2026-12-31 15:30'); ca('e1', 'vitrina_salveaza', { p_space: 'porumbescu', p_ce: 'ramas', p_linii: v.map(l => ({ id: l.id, cantitate: l.produs.startsWith('Focaccia') ? 0 : 2 })) }); for (const s of ['dumbravita', 'fructus']) q(`update public.cmag_comenzi set primit_la = now(), ramas_la = now(), primit_anuntat = true where space_id = '${s}'; update public.cmag_linii set primit = fix, ramas = 0, vandut = fix, transferat = 0 where space_id = '${s}'`);
  ceas('2027-01-05 12:00'); date({ cro: { vandut: 15, ramas: 99 }, melc: { vandut: 3, ramas: 2 }, paine: { vandut: 8, ramas: 2 } }); assert.equal(q(`select ramas from public.cmag_linii where id = ${lin('porumbescu', 'Croissant', '2026-12-31')}`), '2', 'numărătoarea omului rămâne'); curata();
  cron('2027-01-06 10:00'); cron('2027-01-06 11:00'); assert.equal(q(`select propus || ' ' || pastrat from public.cmag_linii where id = ${lin('porumbescu', 'Croissant')}`), '20 Marfa nu se închide din ' + q("select public.cmd_zi_text('2026-12-31')")); const m = q(`select string_agg(right(user_id::text, 2) || ' ' || kind || ' ' || body, E'\\n') from public.notifications where title like 'Marfa%'`); assert.match(m, /^e1 problema Croissant de probă: primit 20, vândut 15, rămas 2/); assert.equal(m.split('\n').length, 1);
};
T['fără numărătoare: fixă și semnal la magazin; fără responsabil, la administrator, niciodată la proprietar'] = () => {
  pornit('2026-12-31', '2026-12-30 12:00'); cron('2026-12-30 19:00'); curata(); q(`update public.profiles set active = false where user_id = '${U('e1')}'`); cron('2027-01-05 10:00'); const m = MESAJE(); assert.match(m, /^f3 \| Marfa nu se închide/m); assert.match(m, /^e5 \| Marfa nu se închide .*Nu s-a confirmat ce a venit/m); assert.doesNotMatch(m, /^f2/m); cron('2027-01-06 19:00'); assert.equal(linii('2027-01-07', 'porumbescu'), FIXA);
};
T['responsabil lipsă: confirmă cine deschide și cine închide, numai în tură'] = () => {
  pornit(); cron('2027-01-06 19:00'); ceas('2027-01-07 08:00'); q(`update public.profiles set active = false where user_id = '${U('e1')}'`); assert.equal(ca('e2', 'vitrina_zi', { p_space: 'porumbescu' }), null, 'nepontat'); ponteaza('e2', '2027-01-07 07:30');
  const v = ca('e2', 'vitrina_zi', { p_space: 'porumbescu' }); assert.deepEqual(v.responsabili, []); const L = v.linii.map((l, i) => ({ id: l.id, cantitate: i ? l.cantitate : 18 })); ca('e2', 'vitrina_salveaza', { p_space: 'porumbescu', p_ce: 'primit', p_linii: L });
  curata(); cron('2027-01-07 08:00'); assert.equal(nr("public.notifications where title like '%altfel%'"), 0, 'cât se mai poate anula'); cron('2027-01-07 08:05'); cron('2027-01-07 08:10'); assert.equal(q(`select string_agg(right(user_id::text, 2) || ' ' || body, ',') from public.notifications where title like '%altfel%'`), 'a1 Croissant de probă: 18 din 20,a6 Croissant de probă: 18 din 20');
  q(`update public.shifts set closes = false where user_id = '${U('e2')}'`); pica(() => ca('e2', 'vitrina_salveaza', { p_space: 'porumbescu', p_ce: 'ramas', p_linii: L }), /cine închide azi/);
};
T['Done la magazin: colegul nu suprascrie, Anulează dă înapoi, lista schimbată e refuzată'] = () => {
  pornit(); cron('2027-01-06 19:00'); ceas('2027-01-07 08:00'); ponteaza('e2', '2027-01-07 07:30'); const L = ca('e1', 'vitrina_zi', { p_space: 'porumbescu' }).linii.map(l => ({ id: l.id, cantitate: l.cantitate })), f = (k, ce, l = L) => ca(k, 'vitrina_salveaza', { p_space: 'porumbescu', p_ce: ce, p_linii: l });
  pica(() => f('e1', 'primit', L.slice(1)), /Lista s-a schimbat/); pica(() => f('e1', 'primit', [{ id: 1e9, cantitate: 1 }]), /Lista s-a schimbat/); pica(() => f('e1', 'primit', L.map(l => ({ ...l, cantitate: -1 }))), /Lista s-a schimbat/); f('e1', 'primit'); f('e1', 'primit'); pica(() => f('e2', 'primit'), /A confirmat deja/); pica(() => ca('e2', 'vitrina_anuleaza', { p_space: 'porumbescu', p_ce: 'primit' }), /numai cine a confirmat/);
  ca('e1', 'vitrina_anuleaza', { p_space: 'porumbescu', p_ce: 'primit' }); assert.equal(ca('e1', 'vitrina_zi', { p_space: 'porumbescu' }).primit_gata, false); f('e2', 'primit'); assert.ok(nr("public.activitate where text like 'a confirmat marfa%'") >= 2);
};
T['comanda de mână: produsul nu pleacă de două ori'] = () => {
  pornit(); q(`insert into public.cmd_comenzi (id, fel, space_id, zi, created_by) overriding system value values (9301, 'magazin', 'porumbescu', '2027-01-07', '${U('e1')}'); insert into public.cmd_linii (comanda_id, produs_id, produs_nume, sectie, cantitate, unitate) values (9301, 901, 'Croissant de probă', 'patiserie', 30, 'buc'), (9301, null, 'Tort de probă', 'cofetarie', 1, 'buc')`); curata();
  cron('2027-01-06 19:00'); assert.equal(q(`select sum(cantitate) from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id where space_id = 'porumbescu' and produs_id = 901`), '30'); assert.match(q(`select body from public.notifications where user_id = '${U('e1')}'`), /Comandat de tine, nu și din comanda fixă: Croissant de probă 30/); cron('2027-01-07 08:00'); assert.deepEqual(ca('e1', 'vitrina_zi', { p_space: 'porumbescu' }).linii.map(l => l.produs + l.comandat), ['Croissant de probă30', 'Melc de probă5', 'Pâine de probă10', 'Focaccia de probă1.2', 'Tort de probă1']);
};
T['comandă târzie: administratorul schimbă după plecare, află secția și magazinul'] = () => {
  pornit(); cron('2027-01-06 19:00'); curata(); ceas('2027-01-06 20:30'); const s = (n, p = 'Pâine') => ca('f3', 'comanda_agent_schimba', { p_space: 'fructus', p_produs: lin('fructus', p), p_cantitate: n, p_motiv: 'grup anunțat' });
  s(14); assert.equal(q(`select cantitate || '|' || l.stare || '|' || tarzie || '|' || modificata from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id where space_id = 'fructus' and produs_id = 903`), '14|noua|true|true'); assert.match(cui(), /a2.*e6/, MESAJE()); assert.ok(!/a1/.test(cui())); assert.equal(nr('public.cmd_comenzi'), 3);
  s(0); assert.doesNotMatch(linii('2027-01-07', 'fructus'), /Pâine/); s(9); assert.match(linii('2027-01-07', 'fructus'), /Pâine de probă 9 brutarie/); cron('2027-01-06 21:00'); assert.equal(nr('public.cmd_comenzi'), 3); ceas('2027-01-07 09:00'); pica(() => s(3), /nu mai poate fi schimbată/);
};
T['oprirea de către administrator, înainte și după plecare; pornirea la loc'] = () => {
  const o = (s, x) => ca('f3', 'comanda_agent_opreste', { p_space: s, p_opreste: x, p_motiv: 'inventar' }); pornit(); date(); cron('2027-01-06 10:00'); const vechi = card('f2'); curata(); ceas('2027-01-06 11:00'); o('porumbescu', true); assert.equal(card('f2'), undefined); pica(() => done('f2', vechi), /nicio schimbare/); assert.match(q(`select title from public.notifications where user_id = '${U('e1')}'`), /e oprită/);
  assert.deepEqual(JSON.parse(q(`select public.vitrina_fixe('2027-01-07', '2027-01-07')`)).map(x => x.space_id), ['dumbravita', 'fructus']); cron('2027-01-06 19:00'); assert.equal(linii('2027-01-07', 'porumbescu'), ''); assert.equal(nr('public.cmd_comenzi'), 2);
  ceas('2027-01-06 19:30'); o('porumbescu', false); assert.equal(linii('2027-01-07', 'porumbescu'), FIXA); o('fructus', true); assert.equal(q("select stare || motiv from public.cmd_comenzi where space_id = 'fructus'"), 'anulatainventar'); o('fructus', false); assert.equal(linii('2027-01-07', 'fructus'), FIXA); cron('2027-01-06 20:00'); assert.equal(nr('public.cmd_comenzi'), 3);
};
T['agentul oprit: numai comanda fixă, chiar dacă s-a aprobat; tot oprit: nimic'] = () => {
  pornit(); date(); cron('2027-01-06 10:00'); done('f2', card('f2')); ca('f3', 'comanda_agent_porneste', { p_pornit: false, p_motiv: 'probă' }); cron('2027-01-06 19:00'); assert.equal(linii('2027-01-07', 'porumbescu'), FIXA);
  pornit(); date(); cron('2027-01-06 10:00'); ca('f3', 'comanda_agent_mod', { p_mod: 'oprit', p_motiv: 'probă' }); curata(); cron('2027-01-06 19:00'); assert.equal(nr('public.cmd_comenzi'), 0); assert.equal(nr('public.notifications'), 0);
};
// O comandă pusă de magazin, cu funcția portalului. Aceasta citește ceasul bazei, deci ziua livrării e în viitor față de el.
const deMana = (linii, k = 'e1', s = 'porumbescu') => ca(k, 'cmd_salveaza', { p: { fel: 'magazin', space_id: s, zi: '2027-01-07', linii } });
const total = (id, s = 'porumbescu') => q(`select coalesce(trim_scale(sum(l.cantitate)), 0) from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id where c.zi = '2027-01-07' and c.space_id = '${s}' and c.stare = 'trimisa' and l.stare <> 'refuzata' and l.produs_id = ${id}`);
const schimba = (s, p, n) => ca('f3', 'comanda_agent_schimba', { p_space: s, p_produs: lin(s, p), p_cantitate: n, p_motiv: 'grup anunțat' }), ultimul = () => q(`select ce from public.cmag_istoric order by id desc limit 1`);
const vede = (s, p) => ca('f3', 'comanda_agent').magazine.find(m => m.space_id === s).linii.find(l => l.produs.startsWith(p)).trimis;
T['G043: produs redenumit în catalog, comandat de mână: nu pleacă de două ori'] = () => {
  const cu = f => { q(`update public.cmd_produse set nume = 'Croissant nou de probă' where id = 901`); try { f(); } finally { q(`update public.cmd_produse set nume = 'Croissant de probă' where id = 901`); } };
  cu(() => { pornit(); deMana([{ produs_id: 901, cantitate: 8 }]); curata(); cron('2027-01-06 19:00'); assert.equal(total(901), '8'); assert.match(q(`select body from public.notifications where user_id = '${U('e1')}'`), /Comandat de tine, nu și din comanda fixă: Croissant de probă 8/);
    for (const t of ['2027-01-07 08:00', '2027-01-07 08:05']) cron(t); assert.deepEqual(ca('e1', 'vitrina_zi', { p_space: 'porumbescu' }).linii.map(l => l.produs + ' ' + l.comandat), ['Croissant de probă 8', 'Melc de probă 5', 'Pâine de probă 10', 'Focaccia de probă 1.2'], 'un singur rând pe lista de primit'); });
  // fără id, se potrivește numele: produs scris de mână, comanda fixă fără produs din catalog
  pornit(); deMana([{ produs_nume: 'Focaccia de probă', sectie: 'brutarie', unitate: 'kg', cantitate: 2 }, { produs_nume: 'Melc de probă', sectie: 'patiserie', cantitate: 9 }]); cron('2027-01-06 19:00'); assert.equal(linii('2027-01-07', 'porumbescu'), 'Focaccia de probă 2 brutarie, Melc de probă 9 patiserie, Croissant de probă 20 patiserie, Pâine de probă 10 brutarie');
};
T['G043: magazin oprit, comandă de mână, pornit la loc după plecare: tot o singură dată'] = () => {
  const o = x => ca('f3', 'comanda_agent_opreste', { p_space: 'porumbescu', p_opreste: x, p_motiv: 'inventar' }); pornit(); deMana([{ produs_id: 901, cantitate: 8 }]); ceas('2027-01-06 12:00'); o(true); assert.match(ultimul(), /oprită.*de mână rămâne/); cron('2027-01-06 19:00'); assert.equal(total(901), '8'); assert.equal(total(902), '0'); o(false); assert.equal(total(901), '8'); assert.equal(total(902), '5');
  o(true); o(false); assert.equal(total(901), '8'); assert.equal(total(902), '5'); assert.equal(q(`select trimis from public.cmag_linii where id = ${lin('porumbescu', 'Croissant')}`), '0');
  // totul de mână: pornirea la loc nu lasă o comandă goală
  pornit(); deMana([...[901, 902, 903].map(id => ({ produs_id: id, cantitate: 3 })), { produs_nume: 'Focaccia de probă', sectie: 'brutarie', unitate: 'kg', cantitate: 1 }]); ceas('2027-01-06 12:00'); o(true); cron('2027-01-06 19:00'); o(false); assert.equal(nr("public.cmd_comenzi where space_id = 'porumbescu'"), 1);
};
T['G044: după plecare, cât scrie administratorul este totalul care ajunge în producție'] = () => {
  pornit(); deMana([{ produs_id: 901, cantitate: 8 }]); cron('2027-01-06 19:00'); curata(); assert.equal(vede('porumbescu', 'Croissant'), 8, 'pagina arată ce ajunge, nu 0'); schimba('porumbescu', 'Croissant', 10); assert.equal(total(901), '10'); assert.equal(ultimul(), 'Porumbescu, Croissant de probă: 8 → 10'); assert.equal(vede('porumbescu', 'Croissant'), 10);
  assert.match(MESAJE(), /a1 \| Comandă schimbată .*Croissant de probă: 8 → 10/); assert.match(q('select string_agg(text, chr(10)) from public.activitate'), /8 → 10/); schimba('porumbescu', 'Croissant', 12); assert.equal(total(901), '12'); schimba('porumbescu', 'Croissant', 8); assert.equal(total(901), '8'); assert.equal(q(`select count(*) from public.cmd_linii where produs_id = 901 and comanda_id in (select id from public.cmd_comenzi where space_id = 'porumbescu')`), '1');
  // magazinul mai cere de mână, după plecare, și un produs plecat deja din comanda fixă
  deMana([{ produs_id: 902, cantitate: 3 }]); assert.equal(total(902), '8'); schimba('porumbescu', 'Melc', 6); assert.equal(total(902), '6');
  // sub ce a comandat magazinul: refuz clar, fără urme
  const urme = () => q(`select (select count(*) from public.cmag_istoric) || '|' || (select count(*) from public.activitate) || '|' || (select count(*) from public.notifications) || '|' || (select schimbat from public.cmag_linii where id = ${lin('porumbescu', 'Croissant')})`), a = urme(); pica(() => schimba('porumbescu', 'Croissant', 5), /Magazinul a comandat de mână 8 buc\..*din Comenzi/); assert.equal(urme(), a); assert.equal(total(901), '8');
  // administratorul chiar poate schimba comanda magazinului din Comenzi
  const [cid, lid] = q(`select c.id || ',' || l.id from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id where c.created_by = '${U('e1')}' and produs_id = 901`).split(','); ca('f3', 'cmd_salveaza', { p: { id: +cid, fel: 'magazin', space_id: 'porumbescu', zi: '2027-01-07', linii: [{ id: +lid, produs_id: 901, cantitate: 5 }] } }); assert.equal(total(901), '5');
  // aceeași cantitate: nu s-a întâmplat nimic, nu se scrie nimic
  const b = urme(); schimba('porumbescu', 'Croissant', 5); assert.equal(urme(), b);
};
T['G044: magazin numai cu comandă de mână: schimbarea ajunge în producție'] = () => {
  pornit(); deMana([...[901, 902, 903].map(id => ({ produs_id: id, cantitate: 8 })), { produs_nume: 'Focaccia de probă', sectie: 'brutarie', unitate: 'kg', cantitate: 2 }]); curata(); cron('2027-01-06 19:00'); assert.equal(nr("public.cmd_comenzi where space_id = 'porumbescu'"), 1); assert.doesNotMatch(MESAJE(), /nu a plecat/); curata();
  schimba('porumbescu', 'Melc', 12); assert.equal(total(902), '12'); assert.equal(ultimul(), 'Porumbescu, Melc de probă: 8 → 12'); assert.match(cui(), /a1.*e1/); schimba('porumbescu', 'Melc', 15); assert.equal(total(902), '15'); assert.equal(nr("public.cmd_comenzi where space_id = 'porumbescu'"), 2); pica(() => schimba('porumbescu', 'Melc', 3), /comandat de mână 8 buc/); assert.equal(total(902), '15');
};
T['G044: înainte de plecare, cu produs comandat de mână: totalul e cel scris'] = () => {
  pornit(); deMana([{ produs_id: 901, cantitate: 8 }]); cron('2027-01-06 10:00'); pica(() => schimba('porumbescu', 'Croissant', 5), /comandat de mână 8 buc/); schimba('porumbescu', 'Croissant', 10); assert.equal(ultimul(), 'Porumbescu, Croissant de probă: 8 → 10'); curata(); cron('2027-01-06 19:00'); assert.equal(total(901), '10'); const m = q(`select body from public.notifications where user_id = '${U('e1')}'`); assert.match(m, /Schimbat: Croissant de probă 20 → 10/); assert.doesNotMatch(m, /nu și din comanda fixă/);
};
T['schimbarea după un refuz al producției cere din nou; comanda anulată nu se schimbă și nu anunță'] = () => {
  pornit(); cron('2027-01-06 19:00'); const l = q(`select l.id from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id where space_id = 'fructus' and produs_id = 902`); ca('a1', 'cmd_raspunde', { p_linii: `{${l}}`, p_stare: 'refuzata', p_raspuns: 'fără unt' }); assert.equal(total(902, 'fructus'), '0'); schimba('fructus', 'Melc', 5); assert.equal(total(902, 'fructus'), '5'); assert.equal(ultimul(), 'Fructus, Melc de probă: 0 → 5');
  ca('f2', 'cmd_anuleaza', { p_id: +q("select comanda_id from public.cmag_comenzi where zi = '2027-01-07' and space_id = 'fructus'"), p_motiv: 'nu mai trebuie' }); curata(); const i = nr('public.cmag_istoric'); pica(() => schimba('fructus', 'Pâine', 12), /anulată.*din Comenzi/); assert.equal(nr('public.notifications') + nr('public.activitate'), 0); assert.equal(nr('public.cmag_istoric'), i);
};
T['Oprește tot: află magazinele cu comandă plecată; comanda lor rămâne'] = () => {
  pornit(); cron('2027-01-06 19:00'); ca('f2', 'cmd_anuleaza', { p_id: +q("select comanda_id from public.cmag_comenzi where zi = '2027-01-07' and space_id = 'fructus'"), p_motiv: 'nu mai trebuie' }); curata(); ca('f3', 'comanda_agent_mod', { p_mod: 'oprit', p_motiv: 'probă' });
  assert.equal(q(`select string_agg(right(user_id::text, 2), ',' order by user_id) from public.notifications where body like '%rămâne%de mână%'`), 'e1,e5', MESAJE()); assert.equal(linii('2027-01-07', 'porumbescu'), FIXA); curata(); ca('f3', 'comanda_agent_mod', { p_mod: 'umbra', p_motiv: 'probă' }); assert.equal(nr('public.notifications'), 0);
};
T['zi închisă după plecare: află o dată cine conduce agentul'] = () => {
  pornit(); cron('2027-01-06 19:00'); curata(); cron('2027-01-06 19:05'); assert.equal(nr('public.notifications'), 0); q(`select horeca.zi_program('2027-01-07', 'inchis', 'DUMBRAVITA', 'probă')`); cron('2027-01-06 19:10'); cron('2027-01-06 19:15'); assert.equal(MESAJE().split('\n').length, 1, MESAJE()); assert.match(MESAJE(), /^f3 \| Zi închisă, comandă plecată · Dumbrăvița \| .*Comenzi/);
  // toate închise: ziua dispare de pe pagina administratorului, dar mesajul vine
  curata(); q(`delete from public.notificari_trimise; select horeca.zi_program('2027-01-07', 'inchis', l, 'probă') from unnest(array['PORUMBESCU', 'FRUCTUS']) l`); cron('2027-01-06 19:20'); assert.equal(nr('public.notifications'), 3); assert.equal(cui(), 'f3');
};
T['jurnalul nu adună bucăți cu kilograme'] = () => {
  pornit(); cron('2027-01-06 19:00'); ceas('2027-01-07 08:00'); const v = ca('e1', 'vitrina_zi', { p_space: 'porumbescu' }).linii, f = (ce, n) => { ca('e1', 'vitrina_salveaza', { p_space: 'porumbescu', p_ce: ce, p_linii: v.map((l, i) => ({ id: l.id, cantitate: n[i] })) }); return ultimul(); };
  assert.equal(f('primit', [18, 5, 10, 1]), 'Porumbescu: primit 33 din 35 buc, 1 din 1,2 kg'); assert.equal(f('ramas', [2, 0, 1, 0.5]), 'Porumbescu: rămas 3 din 33 buc, 0,5 din 1 kg'); assert.match(q('select string_agg(text, chr(10)) from public.activitate'), /primit 33 din 35 buc, 1 din 1,2 kg/);
};
T['producția refuză: află magazinul, un singur mesaj'] = () => {
  pornit(); cron('2027-01-06 19:00'); curata(); const ids = q(`select string_agg(l.id::text, ',') from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id where space_id = 'porumbescu' and sectie = 'patiserie'`).split(',').map(Number); psql(`begin; set local role authenticated; select set_config('request.jwt.claim.sub', '${U('a1')}', true) \\g /dev/null\nselect public.cmd_raspunde('{${ids}}', 'refuzata', 'fără unt'); commit;`);
  assert.equal(q(`select string_agg(body, '/') from public.notifications where user_id = '${U('e1')}'`), 'Croissant de probă, Melc de probă · fără unt');
};
T['baza a stat oprită la 19:00: pleacă la următoarea rulare; după miezul nopții, doar anunță'] = () => {
  pornit(); cron('2027-01-06 23:50'); assert.equal(nr('public.cmd_comenzi'), 3); pornit(); cron('2027-01-07 00:05'); cron('2027-01-07 00:10'); assert.equal(nr("public.cmd_comenzi where zi = '2027-01-07'"), 0); assert.equal(q(`select string_agg(right(user_id::text, 2) || title, ',') from public.notifications`), 'f3Pentru azi nu a plecat nicio comandă');
};
T['două rulări în același timp: o singură comandă'] = () => {
  pornit(); ceas('2027-01-06 19:00'); const c = `su postgres -c "psql -p 54329 -d ${BAZA} -q -c 'select public.cmag_la_ora()'" >/dev/null 2>&1 & `; execFileSync('bash', ['-c', c.repeat(6) + 'wait']); assert.equal(nr('public.cmd_comenzi'), 3); assert.equal(nr("public.notifications where title like 'Comanda magazinelor%'"), 3);
};
T['lanțul producției: chemat numai dacă există; cardul lui arată ce se aprobă'] = () => {
  const jos = 'drop function if exists public.prod_decizie(); drop function if exists public.prod_aproba(date, jsonb)'; q(jos); try {
    pornit(); date(); q(`create function public.prod_decizie() returns jsonb language sql stable as $$ select case when (select pornita from proba.prod) then jsonb_build_object('azi', public.cmag_azi(), 'zi', public.cmag_azi() + 1, 'intrare', jsonb_build_object('fixe', public.vitrina_fixe(public.cmag_azi(), public.cmag_azi() + 1), 'comenzi', '[]'::jsonb), 'vazut', (select vazut from proba.prod), 'gata', '{}'::jsonb) end $$; create function public.prod_aproba(p_zi date, p_vazut jsonb) returns void language sql as $$ update proba.prod set vazut = p_vazut $$; insert into proba.prod values (null, false)`);
    cron('2027-01-06 10:00'); assert.equal('productie' in card('f2'), false, 'producția oprită'); q('update proba.prod set pornita = true'); const c = card('f2'), f = x => x.productie.intrare.fixe.find(y => y.space_id === 'porumbescu').linii.map(l => l.cantitate); assert.deepEqual(f(c), [16, 7, 10, 1.2]); assert.deepEqual(Object.keys(c.productie).sort(), ['azi', 'gata', 'intrare', 'vazut', 'zi']);
    assert.equal(done('f2', c, { productie: [{ k: 'x', n: 1 }] }).stare, 'salvat'); assert.equal(q('select vazut from proba.prod'), '[{"k": "x", "n": 1}]'); const d = card('f2'); assert.deepEqual(d.magazine, []); assert.deepEqual(f(d), [16, 7, 10, 1.2], 'după Done, aceleași cantități'); assert.equal(done('f2', d, { productie: [] }).stare, 'salvat');
    pornit(); date(); cron('2027-01-06 10:00'); q('insert into proba.prod values (null, true)'); const e = card('f2'); ceas('2027-01-06 19:00'); pica(() => done('f2', e, { productie: [] }), /Ora-limită a trecut/); const g = card('f2'); assert.deepEqual(g.magazine, []); assert.equal(done('f2', g, { productie: [] }).stare, 'salvat', 'numai producția');
    pornit(); date(); q('insert into proba.prod values (null, false)'); cron('2027-01-06 10:00'); const h = card('f2'); assert.equal(done('f2', h).stare, 'salvat'); assert.equal(done('f2', h).stare, 'deja', 'producția oprită nu schimbă răspunsul');
    q(`create or replace function public.prod_decizie() returns jsonb language plpgsql stable as $$ begin raise exception 'stricat'; end $$`); pornit(); date(); cron('2027-01-06 10:00'); assert.equal(card('f2').magazine.length, 1, 'producția stricată nu ține comanda pe loc');
  } finally { q(jos); }
};
T['celelalte decizii merg ca înainte'] = () => { pornit(); assert.deepEqual(ca('f2', 'decizii_de_luat'), JSON.parse(psql(`select set_config('request.jwt.claim.sub', '${U('f2')}', false) \\g /dev/null\nselect horeca.decizii_de_luat_baza()`))); pica(() => ca('f2', 'decizie_ia', { p_org: U('f2'), p_sursa: 'raport', p_id: '1', p_decizie: 'aproba', p_nota: '', p_date: null }), /ERROR/); pica(() => ca('e1', 'decizii_de_luat'), /ERROR/); };
T['migrarea rulată din nou nu pierde nimic și nu schimbă modul'] = () => {
  pornit(); date(); cron('2027-01-06 10:00'); const foto = () => q(`select md5(string_agg(x::text, '' order by x::text)) from (select to_jsonb(l) x from public.cmag_linii l union all select to_jsonb(s) from public.cmag_setari s union all select to_jsonb(f) from public.cmag_fixa f) t`), a = foto(); psql(fs.readFileSync(process.env.MIGRARE, 'utf8')); assert.equal(foto(), a); assert.equal(q('select mod from public.cmag_setari'), 'pornit'); assert.equal(nr("pg_proc where proname in ('decizii_de_luat', 'decizii_de_luat_baza')"), 2); psql(FIX);
};
// Calendarul adevărat, dacă e dat: CALENDAR=<fișiere .sql, despărțite prin virgulă>. Peste el, rândurile generale „propus” ale sărbătorilor, ca în producție.
if (process.env.CALENDAR) T['calendarul din fișiere: 31.12 până la 16:00, 1–6.01 închis, comanda pentru 7 pleacă pe 6 la 19:00'] = () => {
  const cal = () => { q('delete from horeca.zile_program where locatie_id is not null'); const org = q('select public.cmag_org()'); for (const f of process.env.CALENDAR.split(',')) psql(fs.readFileSync(f, 'utf8').replace(/'[0-9a-f]{8}-[0-9a-f-]{27}'/g, `'${org}'`)); };
  pornit('2026-12-30', '2026-12-29 12:00'); assert.equal(q("select stare from horeca.zile_program where zi = '2027-01-07' and locatie_id is null"), 'propus'); cal(); cal(); q("delete from public.shifts where day = '2027-01-07'");
  const zi = (d, s = 'porumbescu') => q(`select deschis || ' ' || coalesce(to_char(inchide, 'HH24:MI'), '-') from public.cmag_program('${s}', '${d}')`);
  for (const s of TREI) { assert.equal(zi('2026-12-31', s), 'true 16:00'); assert.equal(zi('2027-01-07', s), 'true 18:00'); for (const d of ['2026-12-25', '2026-12-26', '2026-12-27', '2027-01-01', '2027-01-02', '2027-01-03', '2027-01-04', '2027-01-05', '2027-01-06']) assert.equal(zi(d, s), 'false -', s + d); } assert.equal(zi('2027-01-10', 'fructus'), 'false -'); assert.equal(zi('2027-01-10'), 'true 18:00');
  for (let d = 29; d <= 36; d++) { const z = d > 31 ? `2027-01-0${d - 31}` : `2026-12-${d}`; cron(z + ' 10:00'); cron(z + ' 19:00'); } assert.equal(q("select string_agg(distinct zi::text, ',' order by zi::text) from public.cmd_comenzi"), '2026-12-30,2026-12-31');
  ceas('2027-01-06 18:59'); cron(); assert.equal(nr("public.cmd_comenzi where zi = '2027-01-07'"), 0); cron('2027-01-06 19:00'); assert.equal(nr("public.cmd_comenzi where zi = '2027-01-07'"), 3); cron('2027-01-09 19:00'); assert.equal(q("select string_agg(space_id, ',' order by space_id) from public.cmd_comenzi where zi = '2027-01-10'"), 'dumbravita,porumbescu');
};
for (const [n, f] of Object.entries(T)) { if (doar.length && !doar.some(d => n.includes(d))) continue; try { f(); bune++; console.log('  ok', n); } catch (e) { process.exitCode = 1; console.log('PICAT', n, '\n   ', String(e.stderr || e.message).slice(0, 900)); } }
console.log(`${bune} din ${doar.length ? 'cele alese' : Object.keys(T).length} probe trecute.`);
