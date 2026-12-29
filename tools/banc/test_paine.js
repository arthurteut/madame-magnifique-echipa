// Pâinea clienților direct la brutărie, în bază și pe pagină: BANC_BAZA=<baza> MIGRARE=<20261227192000….sql> REVENIRE=<revenire-paine-direct.sql> node tools/banc/test_paine.js [baza]
// Baza se face cu refa_baza.sh și adauga_horeca.sh. Funcțiile comenzilor folosesc ceasul bazei, deci zilele se numără de la azi.
const { execFileSync } = require('child_process'), fs = require('fs'), path = require('path'), assert = require('assert');
const BAZA = process.env.BANC_BAZA; if (!BAZA || BAZA === 'ghid') throw new Error('Dă baza ta în BANC_BAZA.');
const q = sql => execFileSync('su', ['postgres', '-c', `psql -p 54329 -d ${BAZA} -At -q -v ON_ERROR_STOP=1`], { input: 'set client_min_messages = warning;\n' + sql, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'], maxBuffer: 64e6 }).trim();
const U = k => '00000000-0000-0000-0000-0000000000' + k, lit = v => v === null ? 'null' : typeof v === 'object' ? `'${JSON.stringify(v).replace(/'/g, "''")}'::jsonb` : typeof v === 'string' ? `'${v.replace(/'/g, "''")}'` : String(v);
const ca = (k, f, a = {}) => JSON.parse(q(`begin; set local role authenticated; select set_config('request.jwt.claim.sub', '${U(k)}', true) \\g /dev/null\nselect to_jsonb(x) from (select public.${f}(${Object.entries(a).map(([n, v]) => `${n} => ${lit(v)}`).join(', ')}) as r) x; commit;`)).r;
const err = f => { try { f(); return ''; } catch (e) { return (String(e.stderr || e.message).match(/ERROR:\s+(.*)/) || [, String(e.message)])[1]; } };
const pica = (f, re) => { const m = err(f); assert.ok(m, 'trebuia refuzat: ' + re); assert.match(m, re); };
const ZI = q("select (now() at time zone 'Europe/Bucharest')::date + 3"), MAINE = q("select (now() at time zone 'Europe/Bucharest')::date + 1"), AZI = q("select (now() at time zone 'Europe/Bucharest')::date");
const comuta = x => q(`update public.cmd_setari set paine_direct = ${x} where id = 1`);
// a2 și a5 sunt cele două roluri ale brutăriei, a1 patiseria, a6 șeful de secție, a3 coordonatorul B2B, f3 asistentul executiv, f2 conducerea, e1 un magazin.
const CURAT = `set session_replication_role = replica; delete from public.livrari; delete from public.cmd_linii; delete from public.cmd_comenzi; delete from public.cmd_adrese; delete from public.cmd_clienti; delete from public.cmd_sectii_oameni; delete from public.notifications; delete from public.activitate; delete from public.notificari_trimise;
  insert into public.cmd_produse (id, nume, sectie, unitate) overriding system value values (911, 'Pâine albă de probă', 'brutarie', 'buc'), (912, 'Pâine neagră de probă', 'brutarie', 'buc'), (913, 'Ecler de probă', 'patiserie', 'buc') on conflict (id) do nothing;
  insert into public.cmd_clienti (id, nume, livrare, ora, aviz_pe, activ) overriding system value values (921, 'Restaurant de probă', 'Strada Unu 1', '08:00', 'Firma de probă', true), (922, 'Client vechi de probă', '', '', '', false);
  update public.profiles set role_code = 'BRT', active = true where user_id = '${U('a5')}'; update public.profiles set active = true; update public.cmd_setari set ora_limita = '19:00';`;
const curat = () => q(CURAT), sters = () => q('delete from public.notifications; delete from public.activitate');
const A = { produs_id: 911, cantitate: 5 }, N = { produs_id: 912, cantitate: 2 }, E = { produs_id: 913, cantitate: 3 };
const pune = (k, linii, x = {}) => ca(k, 'cmd_salveaza', { p: { fel: 'b2b', zi: ZI, client_id: 921, client_nume: 'Restaurant de probă', livrare: 'Strada Unu 1', ora: '08:00', linii, ...x } });
const anuleaza = (k, id) => ca(k, 'cmd_anuleaza', { p_id: id, p_motiv: 'nu mai trebuie' });
const linii = id => q(`select coalesce(string_agg(produs_nume || ' ' || trim_scale(cantitate) || ' ' || sectie, ', ' order by id), '') from public.cmd_linii where comanda_id = ${id}`), lid = (id, p) => +q(`select id from public.cmd_linii where comanda_id = ${id} and produs_id = ${p}`);
const mesaje = k => q(`select coalesce(string_agg(title || ' | ' || body, E'\\n' order by id), '') from public.notifications where user_id = '${U(k)}'`), cine = () => q(`select coalesce(string_agg(distinct right(user_id::text, 2), ',' order by right(user_id::text, 2)), '') from public.notifications`);
const nr = s => (s ? s.split('\n').length : 0), nota = q("select to_char(((now() at time zone 'Europe/Bucharest')::date + 3), 'DD.MM')");
let bune = 0; const T = {};

// Aceeași poveste, spusă de toți: ce răspunde baza, ce mesaje pleacă, ce rămâne scris. Fără identificatori și ore.
function poveste() {
  curat(); const r = [], fa = (t, f) => { const m = err(() => { const v = f(); r.push([t, typeof v === 'number' ? 'ok' : JSON.stringify(v)]); }); if (m) r.push([t, m]); };
  let i = 0; for (const k of ['a2', 'a5', 'a1', 'a6', 'e1', 'a3', 'f3', 'f2']) {
    fa(k + ' b2b pâine', () => pune(k, [A])); fa(k + ' b2b mixt', () => pune(k, [A, E])); fa(k + ' necesar', () => ca(k, 'cmd_salveaza', { p: { fel: 'magazin', space_id: 'porumbescu', zi: ZI, linii: [A] } }));
    const id = pune('a3', [A, N], { telefon: '0700', client_id: null, client_nume: 'Client nou ' + i++ }), l = () => [{ id: lid(id, 911), produs_id: 911, cantitate: 9 }];
    fa(k + ' schimbă', () => pune(k, l(), { id })); fa(k + ' anulează', () => anuleaza(k, id)); fa(k + ' vede', () => { const d = ca(k, 'cmd_zi', { p_zi: ZI }); return [Object.keys(d).sort(), d.comenzi.map(c => [c.client_nume, c.pot_schimba, c.a_mea, c.telefon, c.stare, c.linii.length])]; }); }
  return JSON.stringify([r, q("select right(user_id::text, 2), kind, title, body, regexp_replace(url, 'c=\\d+', 'c=') from public.notifications order by id"), q('select right(user_id::text, 2), text from public.activitate order by id'), q('select nume, livrare, ora, aviz_pe, activ from public.cmd_clienti order by nume'), q('select adresa from public.cmd_adrese order by 1'), q('select titlu, unde, stare from public.livrari order by titlu, stare')], null, 1);
}
const semnatura = () => q("select md5(string_agg(x, '|' order by x)) from (select p.oid::regprocedure::text || md5(pg_get_functiondef(p.oid)) || coalesce((select string_agg(a::text, ',' order by a::text) from unnest(p.proacl) a), '') x from pg_proc p where p.pronamespace in ('public'::regnamespace, 'horeca'::regnamespace) and p.prokind = 'f' union all select attrelid::regclass || attname || coalesce(attacl::text, '') from pg_attribute where attrelid = 'public.cmd_setari'::regclass and attnum > 0 and not attisdropped) t");

T['oprit la aplicare: aceleași răspunsuri, mesaje și scrieri ca înainte; revenirea întoarce exact funcțiile; a doua aplicare nu schimbă nimic'] = () => {
  const M = fs.readFileSync(process.env.MIGRARE, 'utf8'), R = fs.readFileSync(process.env.REVENIRE, 'utf8'); q(M); const cu = semnatura(); q(M); assert.equal(semnatura(), cu); q(R); const fara = semnatura(), inainte = poveste(); assert.notEqual(fara, cu);
  assert.match(inainte, /Comenzile B2B le pune biroul/); q(M); assert.equal(semnatura(), cu); assert.equal(q('select paine_direct from public.cmd_setari'), 'f'); assert.equal(poveste(), inainte);
  q(R); assert.equal(semnatura(), fara); q(M); comuta(true); q(M); assert.equal(q('select paine_direct from public.cmd_setari'), 't', 'a doua aplicare nu oprește'); assert.notEqual(poveste(), inainte);
};
T['o funcție schimbată între timp oprește migrarea, fără urme'] = () => {
  q(fs.readFileSync(process.env.REVENIRE, 'utf8')); const d = q("select pg_get_functiondef('public.cmd_anuleaza(bigint, text)'::regprocedure)"), s = semnatura(); q(d.replace("if c.stare = 'anulata' then return; end if;", "if c.stare = 'anulata' then null; end if;")); const altul = semnatura();
  try { pica(() => q(fs.readFileSync(process.env.MIGRARE, 'utf8')), /cmd_anuleaza.*nu mai e cea știută \(bucata 2\)/); assert.equal(semnatura(), altul); } finally { q(d); } assert.equal(semnatura(), s); q(fs.readFileSync(process.env.MIGRARE, 'utf8'));
};
T['comutatorul și funcțiile interne nu se ating din pagină'] = () => {
  assert.equal(q("select string_agg(p.proname, ',') from pg_proc p where p.proname like 'cmd\\_paine%' and (has_function_privilege('authenticated', oid, 'execute') or has_function_privilege('anon', oid, 'execute'))"), ''); assert.equal(q("select has_column_privilege('authenticated', 'public.cmd_setari', 'paine_direct', 'update') or has_column_privilege('authenticated', 'public.cmd_setari', 'paine_afla', 'update')"), 'f');
};
T['cele două roluri ale brutăriei pun pâine pentru client; ceilalți rămân cum erau'] = () => {
  curat(); comuta(true); for (const k of ['a2', 'a5']) { sters(); const id = pune(k, [A, N]); assert.equal(linii(id), 'Pâine albă de probă 5 brutarie, Pâine neagră de probă 2 brutarie'); assert.equal(q(`select titlu || ' ' || unde from public.livrari where comanda_id = ${id}`), 'Restaurant de probă Strada Unu 1');
    assert.equal(mesaje('f3'), `Pâine, comandă nouă · ${q(`select public.cmd_zi_text('${ZI}')`)} | Restaurant de probă: Pâine albă de probă 5 buc, Pâine neagră de probă 2 buc`); assert.equal(mesaje(k), '', 'nu mă anunț pe mine'); assert.equal(nr(mesaje(k === 'a2' ? 'a5' : 'a2')), 1); assert.equal(cine(), k === 'a2' ? 'a5,a6,f3' : 'a2,a6,f3', 'fără patiserie, conducere și coordonator'); }
  for (const k of ['a1', 'a6', 'e1', 'e2', 'a4']) pica(() => pune(k, [A]), /Comenzile B2B le pune biroul/);
  // rolurile vin din secție, nu din cod
  q("update public.cmd_sectii set roluri = '{BRT}' where cod = 'brutarie'"); try { pica(() => pune('a2', [A]), /le pune biroul/); pune('a5', [A]); } finally { q("update public.cmd_sectii set roluri = '{PBR,BRT}' where cod = 'brutarie'"); }
  q(`insert into public.cmd_sectii_oameni values ('${U('a2')}', 'patiserie')`); pica(() => pune('a2', [A]), /le pune biroul/); q('delete from public.cmd_sectii_oameni'); q(`update public.profiles set active = false where user_id = '${U('a2')}'`); pica(() => pune('a2', [A]), /Nu ai acces/); curat();
};
T['un produs din altă secție: refuz clar, cu omul care se ocupă, fără urme'] = () => {
  curat(); comuta(true); for (const l of [[A, E], [E], [A, { produs_nume: 'Tort scris de mână', sectie: 'cofetarie', cantitate: 1 }], [{ produs_id: 913, sectie: 'brutarie', cantitate: 1 }]]) pica(() => pune('a2', l), /Nu e la brutărie: (Ecler de probă|Tort scris de mână)\. De acestea se ocupă Proba F3\./);
  assert.equal(q('select (select count(*) from public.cmd_comenzi) + (select count(*) from public.notifications)'), '0'); const id = pune('a2', [A]); sters(); pica(() => pune('a2', [{ id: lid(id, 911), ...A }, E], { id }), /Ecler de probă/); assert.equal(linii(id), 'Pâine albă de probă 5 brutarie'); assert.equal(cine(), '');
  pica(() => ca('a2', 'cmd_salveaza', { p: { fel: 'client', client_nume: 'Cineva', space_id: 'porumbescu', zi: ZI, linii: [A] } }), /Nu lucrezi la locația asta/);
};
T['comanda biroului: brutăria schimbă și anulează numai dacă totul e pâine'] = () => {
  curat(); comuta(true); const id = pune('f3', [A], { telefon: '0700' }), mixt = pune('f3', [A, E]); sters();
  let d = ca('a2', 'cmd_zi', { p_zi: ZI }); assert.equal(d.paine, 'brutarie'); assert.deepEqual(d.comenzi.map(c => [c.id, c.pot_schimba, c.telefon]), [[id, true, ''], [mixt, false, '']]);
  pune('a2', [{ id: lid(id, 911), produs_id: 911, cantitate: 8 }, N], { id, telefon: '' }); assert.equal(linii(id), 'Pâine albă de probă 8 brutarie, Pâine neagră de probă 2 brutarie'); assert.equal(q(`select telefon || ' ' || right(created_by::text, 2) from public.cmd_comenzi where id = ${id}`), '0700 f3', 'telefonul nevăzut nu se șterge'); assert.match(mesaje('f3'), /^Pâine, comandă schimbată .*Pâine albă de probă 8 buc/); assert.equal(nr(mesaje('f3')), 1);
  // aceeași comandă, salvată fără nicio schimbare: niciun mesaj; numai ora: un mesaj
  const L = () => [{ id: lid(id, 911), produs_id: 911, cantitate: 8 }, { id: lid(id, 912), ...N }]; sters(); pune('a2', L(), { id }); assert.equal(cine(), ''); pune('a2', L(), { id, ora: '09:00' }); assert.equal(cine(), 'f3'); assert.equal(nr(mesaje('f3')), 1);
  // liniile vechi contează și când sunt scoase
  sters(); pica(() => pune('a2', [{ id: lid(mixt, 911), produs_id: 911, cantitate: 8 }], { id: mixt }), /Nu e la brutărie: Ecler de probă/); pica(() => anuleaza('a2', mixt), /Nu e la brutărie: Ecler de probă/); assert.equal(linii(mixt), 'Pâine albă de probă 5 brutarie, Ecler de probă 3 patiserie'); assert.equal(cine(), '');
  anuleaza('a2', id); assert.equal(q(`select stare from public.cmd_comenzi where id = ${id}`), 'anulata'); assert.equal(nr(mesaje('f3')), 1, 'o anulare, un mesaj'); assert.match(mesaje('f3'), /^Comandă anulată/);
  // comanda mea, în care biroul a adăugat patiserie: nu mai e numai a brutăriei
  const m = pune('a2', [A]); pune('f3', [{ id: lid(m, 911), ...A }, E], { id: m }); assert.equal(ca('a2', 'cmd_zi', { p_zi: ZI }).comenzi.find(c => c.id === m).pot_schimba, false); pica(() => anuleaza('a2', m), /Ecler de probă/);
  // restul comenzilor altora rămân închise
  const g = ca('e1', 'cmd_salveaza', { p: { fel: 'magazin', space_id: 'porumbescu', zi: ZI, linii: [A] } }); pica(() => anuleaza('a2', g), /o anulează cine a pus-o sau biroul/); pica(() => ca('a2', 'cmd_salveaza', { p: { id: g, zi: ZI, space_id: 'porumbescu', linii: [A] } }), /o schimbă cine a pus-o sau biroul/);
};
T['comandă târzie: tot un singur mesaj'] = () => {
  curat(); comuta(true); q("update public.cmd_setari set ora_limita = '00:00'"); const id = pune('a2', [A], { zi: AZI }); assert.equal(nr(mesaje('f3')), 1, mesaje('f3')); assert.match(mesaje('f3'), /^Comandă după ora-limită/); sters(); pune('a2', [{ id: lid(id, 911), produs_id: 911, cantitate: 6 }], { id, zi: AZI }); assert.equal(nr(mesaje('f3')), 1); assert.match(mesaje('f3'), /comandă schimbată/); curat();
};
T['clientul se alege din listă; lista rămâne a biroului'] = () => {
  curat(); comuta(true); const C = () => q('select id, nume, livrare, ora, aviz_pe, activ from public.cmd_clienti order by id') + q('select count(*) from public.cmd_adrese'), c = C();
  for (const x of [{ client_id: null, client_nume: 'Client nou' }, { client_id: null }, { client_id: 922 }, { client_id: 999 }]) pica(() => pune('a2', [A], x), /Alege clientul din listă/);
  const id = pune('a2', [A], { livrare: 'Altă adresă 2', ora: '11:00', aviz_pe: 'Altcineva' }); assert.equal(q(`select livrare || ora from public.cmd_comenzi where id = ${id}`), 'Altă adresă 211:00'); assert.equal(C(), c); pica(() => ca('a2', 'cmd_salveaza', { p: { fel: 'b2b' } }), /ziua livrării/);
  assert.match(err(() => q(`begin; set local role authenticated; select set_config('request.jwt.claim.sub', '${U('a2')}', true); insert into public.cmd_clienti (nume) values ('x'); commit;`)), /row-level security/);
  // clientul scos din listă după comandă: comanda lui se poate schimba
  q('update public.cmd_clienti set activ = false where id = 921'); pune('a2', [{ id: lid(id, 911), produs_id: 911, cantitate: 7 }], { id }); assert.equal(q('select activ from public.cmd_clienti where id = 921'), 'f'); pune('f3', [A], { livrare: 'Strada Trei 3' }); assert.equal(q('select livrare || activ from public.cmd_clienti where id = 921'), 'Strada Trei 3true', 'biroul, ca înainte');
};
T['biroul pune pâine și patiserie: se împarte pe secții, ca azi; nimic de aprobat'] = () => {
  const mixt = () => { curat(); const id = pune('f3', [A, E]); return [linii(id), mesaje('a2'), mesaje('a1'), cine(), JSON.stringify(ca('f3', 'cmd_zi', { p_zi: ZI }).comenzi.map(c => [c.pot_schimba, c.linii.map(l => [l.sectie, l.stare])]))].join('\n'); };
  comuta(false); const o = mixt(); comuta(true); const p = mixt(); assert.equal(p, o); assert.match(p, /Pâine albă de probă 5 brutarie, Ecler de probă 3 patiserie/); assert.equal(nr(mesaje('a2')), 1); assert.equal(nr(mesaje('a1')), 1); assert.equal(mesaje('f3'), '');
  const id = +q('select max(id) from public.cmd_comenzi'); ca('a2', 'cmd_raspunde', { p_linii: `{${lid(id, 911)}}`, p_stare: 'confirmata', p_raspuns: '' }); pica(() => ca('a2', 'cmd_raspunde', { p_linii: `{${lid(id, 913)}}`, p_stare: 'confirmata', p_raspuns: '' }), /secției tale/); assert.equal(q(`select string_agg(stare, ',' order by id) from public.cmd_linii where comanda_id = ${id}`), 'confirmata,noua');
  sters(); const b = pune('a2', [A]), v = ca('f3', 'cmd_zi', { p_zi: ZI }), a = q("select count(*) from pg_proc where proname = 'decizii_de_luat'") === '1' ? ca('f3', 'cmd_zile', { p_de: AZI, p_pana: ZI }) : null; assert.equal('paine' in v, false); assert.equal(v.comenzi.find(c => c.id === b).autor, 'Proba A2 (PBR)'); assert.equal(v.comenzi.find(c => c.id === b).pot_schimba, true); if (a) assert.equal(a[0].comenzi, 2);
  // răspunsul la propria comandă nu mai trimite nimic
  sters(); ca('a2', 'cmd_raspunde', { p_linii: `{${lid(b, 911)}}`, p_stare: 'confirmata', p_raspuns: '' }); assert.equal(cine(), '');
};
T['oprit din nou: brutăria nu mai pune; comenzile rămân'] = () => { curat(); comuta(true); const id = pune('a2', [A]); comuta(false); pica(() => pune('a2', [A]), /le pune biroul/); pica(() => pune('a2', [{ id: lid(id, 911), ...A }], { id }), /le pune biroul/); assert.equal('paine' in ca('a2', 'cmd_zi', { p_zi: ZI }), false); assert.equal(linii(id), 'Pâine albă de probă 5 brutarie'); anuleaza('a2', id); };

async function ecran() {
  process.env.BANC_TMP = process.env.BANC_TMP || fs.mkdtempSync('/tmp/paine-'); fs.chmodSync(process.env.BANC_TMP, 0o755); const { chromium, deschide } = require('./banc.js'), b = await chromium.launch(), POZE = process.env.POZE, erori = [];
  const intra = async k => { const x = await deschide(b, { k, user: 'proba.' + k, hash: '#/comenzi?zi=' + ZI }); await x.p.addLocatorHandler(x.p.locator('.prez, .felicitare').first(), async l => { await l.locator('button').last().click(); }); await x.p.waitForSelector('#cmdV'); return x; }, iese = async x => { erori.push(...x.err.filter(e => !/ERR_FAILED|Failed to load resource/.test(e))); await x.ctx.close(); };
  const poza = async (p, n) => { if (POZE) { await p.waitForTimeout(500); await p.screenshot({ path: path.join(POZE, n + '.png'), fullPage: true }); } }, trimite = p => p.click('#cmdForm [type=submit]'), mesaj = async (p, re) => p.waitForFunction(r => new RegExp(r).test((document.querySelector('#toast') || {}).textContent || ''), re.source, { timeout: 8000 });
  const chip = p => p.locator('[data-fel="b2b"]').count(), adauga = async (p, n) => { await p.fill('#cmdCauta', n); };
  curat(); comuta(false); let x = await intra('a2'), p = x.p; const buton = await p.locator('[data-cmd-nou]').count(); if (buton) { await p.click('[data-cmd-nou]'); await p.waitForTimeout(300); assert.equal(await chip(p), 0); assert.equal(await p.locator('text=Pâine pentru client').count(), 0); } await iese(x);
  comuta(true); x = await intra('a2'); p = x.p; await p.click('[data-cmd-nou]'); await p.waitForSelector('#cmdForm'); assert.equal(await p.locator('[data-fel="b2b"]').innerText(), 'Pâine pentru client'); assert.equal(await p.locator('[data-fel="b2b"]').getAttribute('aria-checked'), 'true');
  const L = await p.locator('#cmdProduse option').evaluateAll(o => o.map(i => i.value)); assert.ok(L.includes('Pâine albă de probă') && !L.includes('Ecler de probă')); await p.fill('[name=client_nume]', 'Client inventat'); await p.locator('[name=client_nume]').blur(); assert.equal(await p.locator('#cmdAdrNota').innerText(), 'Alege clientul din listă.'); await adauga(p, 'Pâine albă de probă'); await p.fill('#cmdForm .q-n', '6'); await trimite(p); await mesaj(p, /Alege clientul din listă/);
  await p.fill('[name=client_nume]', 'Restaurant de probă'); await p.locator('[name=client_nume]').blur(); assert.equal(await p.inputValue('[name=livrare]'), 'Strada Unu 1'); await p.click('[data-liber]'); assert.equal(await p.locator('[data-c="sectie"]').inputValue(), 'brutarie', 'produsul scris liber pornește de la brutărie'); await p.locator('[data-scoate="1"]').click(); await poza(p, 'paine-1-formular'); await adauga(p, 'Ecler de probă'); await p.locator('#cmdForm .q-n').nth(1).fill('1'); await trimite(p); await mesaj(p, /Nu e la brutărie: Ecler de probă. De acestea se ocupă Proba F3/); await poza(p, 'paine-2-refuz');
  await p.locator('[data-scoate="1"]').click(); await trimite(p); await p.waitForSelector('article.cmd'); assert.match((await p.locator('article.cmd').innerText()).replace(/\s+/g, ' '), /Restaurant de probă.*Pâine albă de probă/); assert.equal(await p.locator('article.cmd .q-n').inputValue(), '6'); assert.equal(await p.locator('[data-cmd-schimba]').count(), 1); await poza(p, 'paine-3-comanda'); await iese(x); console.log('  ok ecran: brutăria pune pâinea clientului, un produs străin e refuzat clar');
  const m = pune('f3', [A, E]), t = pune('f3', [N]); x = await intra('a2'); p = x.p; assert.equal(await p.locator(`#cmd-${m} [data-cmd-schimba]`).count(), 0); await p.click(`#cmd-${t} [data-cmd-schimba]`); await p.fill('#cmdForm .q-n', '4'); await trimite(p); for (let i = 0; i < 40 && linii(t) !== 'Pâine neagră de probă 4 brutarie'; i++) await p.waitForTimeout(200); assert.equal(linii(t), 'Pâine neagră de probă 4 brutarie'); await iese(x); console.log('  ok ecran: schimbă comanda de pâine a biroului, nu și pe cea mixtă');
  x = await intra('f3'); p = x.p; assert.equal(await p.locator('article.cmd').count(), 3); await p.click('[data-cmd-nou]'); await p.waitForSelector('#cmdForm'); assert.equal(await p.locator('[data-fel="b2b"]').innerText(), 'B2B și evenimente'); assert.ok((await p.locator('#cmdProduse option').evaluateAll(o => o.map(i => i.value))).includes('Ecler de probă')); await poza(p, 'paine-4-birou'); await iese(x);
  x = await intra('a1'); p = x.p; if (await p.locator('[data-cmd-nou]').count()) { await p.click('[data-cmd-nou]'); await p.waitForTimeout(300); assert.equal(await chip(p), 0); } await iese(x); console.log('  ok ecran: biroul vede toate comenzile și formularul lui de acum; patiseria nu primește nimic nou');
  await b.close(); assert.deepEqual([...new Set(erori)], []);
}
(async () => {
  for (const [n, f] of Object.entries(T)) try { f(); bune++; console.log('  ok', n); } catch (e) { process.exitCode = 1; console.log('PICAT', n, '\n   ', String(e.stderr || e.stack).slice(0, 1200)); }
  console.log(`${bune} din ${Object.keys(T).length} probe în bază.`);
  if (process.argv[2] !== 'baza') try { await ecran(); console.log('Ecranul a trecut.'); } catch (e) { process.exitCode = 1; console.log('PICAT ecran', String(e.stack).slice(0, 1200)); process.exitCode = 1; }
  curat(); comuta(false); q(`update public.profiles set role_code = 'LOG' where user_id = '${U('a5')}'; delete from public.cmd_clienti`); process.exit();
})();
