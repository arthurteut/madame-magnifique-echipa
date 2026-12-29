// Comanda B2B cu locul ei de pregătire, în bază și pe pagină: BANC_BAZA=<baza> MIGRARE=<20261229230000….sql> [POZE=<folder>] node tools/banc/test_loc.js [baza|pagina]
// Baza se face cu refa_baza.sh și adauga_horeca.sh. Numele și comenzile sunt inventate; zilele se numără de la azi.
const { chromium, deschide } = require('./banc.js'), { execFileSync } = require('child_process'), fs = require('fs'), path = require('path'), assert = require('assert');
const BAZA = process.env.BANC_BAZA; if (!BAZA || BAZA === 'ghid') throw new Error('Dă baza ta în BANC_BAZA.');
const q = sql => execFileSync('su', ['postgres', '-c', `psql -p 54329 -d ${BAZA} -At -q -v ON_ERROR_STOP=1`], { input: 'set client_min_messages = warning;\n' + sql, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'], maxBuffer: 64e6 }).trim();
const U = k => '00000000-0000-0000-0000-0000000000' + k, lit = v => v === null ? 'null' : typeof v === 'object' ? `'${JSON.stringify(v).replace(/'/g, "''")}'::jsonb` : typeof v === 'string' ? `'${v.replace(/'/g, "''")}'` : String(v);
const ca = (k, f, a = {}) => JSON.parse(q(`begin; set local role authenticated; select set_config('request.jwt.claim.sub', '${U(k)}', true) \\g /dev/null\nselect to_jsonb(x) from (select public.${f}(${Object.entries(a).map(([n, v]) => `${n} => ${lit(v)}`).join(', ')}) as r) x; commit;`)).r;
const err = f => { try { f(); return ''; } catch (e) { return (String(e.stderr || e.message).match(/ERROR:\s+(.*)/) || [, String(e.message)])[1]; } };
const zi = n => q(`select (now() at time zone 'Europe/Bucharest')::date + ${n}`), AZI = zi(0), ZI = zi(3), ALTA = zi(4);
// a3 coordonatorul B2B, a1 patiseria (laborator), a2 brutăria, e3 și e4 artizani, e1 / e6 / e5 responsabilii Porumbescu / Fructus / Dumbrăvița, e2 vânzare la Porumbescu, a4 șofer.
const curat = () => q(`set session_replication_role = replica; delete from public.livrari; delete from public.cmd_linii; delete from public.cmd_comenzi; delete from public.cmd_adrese; delete from public.cmd_clienti; delete from public.notifications; delete from public.shifts; delete from public.clockings; delete from public.activitate;
  update public.profiles set role_code = 'PP + B' where user_id = '${U('e4')}'; update public.profiles set active = true; delete from public.profile_spaces where user_id in ('${U('e3')}', '${U('e4')}'); update public.cmd_setari set paine_direct = false;
  insert into public.cmd_produse (id, nume, sectie, unitate) overriding system value values (911, 'Pâine albă de probă', 'brutarie', 'buc'), (913, 'Ecler de probă', 'patiserie', 'buc'), (914, 'Daneză de probă', 'patiserie', 'buc') on conflict (id) do nothing;
  insert into public.cmd_clienti (id, nume, livrare, ora, pregatit_la) overriding system value values (921, 'Cafenea de probă', 'Strada Unu 1', '08:00', 'porumbescu'), (922, 'Hotel de probă', 'Strada Doi 2', '07:30', null);
  set session_replication_role = default;`);
const tura = (k, s, z, x = false) => q(`set session_replication_role = replica; insert into public.shifts (user_id, space_id, day, starts, ends, fara_pontaj) values ('${U(k)}', '${s}', '${z}', '05:30', '13:30', ${x})`);
const E = { produs_id: 913, cantitate: 3 }, D = { produs_id: 914, cantitate: 5, detalii: 'fără glazură' }, P = { produs_id: 911, cantitate: 4 };
const pune = (linii, x = {}, k = 'a3') => ca(k, 'cmd_salveaza', { p: { fel: 'b2b', zi: ZI, client_id: 921, client_nume: 'Cafenea de probă', livrare: 'Strada Unu 1', ora: '08:00', linii, ...x } });
const sters = () => q('delete from public.notifications'), loc = id => q(`select coalesce(pregatit_la, '') from public.cmd_comenzi where id = ${id}`), dela = id => q(`select de_unde from public.livrari where comanda_id = ${id}`);
const cine = (t = '') => q(`select coalesce(string_agg(distinct right(user_id::text, 2), ',' order by right(user_id::text, 2)), '') from public.notifications where url like '%&c=%' and title like '${t}%'`);
const text = k => q(`select coalesce(string_agg(title || ' | ' || body, E'\\n' order by id), '') from public.notifications where user_id = '${U(k)}'`), fisa = (c = 921) => q(`select coalesce(pregatit_la, '') from public.cmd_clienti where id = ${c}`);
const linii = id => JSON.parse(q(`select json_agg(json_build_object('id', id, 'produs_id', produs_id, 'cantitate', cantitate, 'detalii', detalii) order by id) from public.cmd_linii where comanda_id = ${id}`));
let bune = 0; const B = {}, G = {};

B['migrarea: a doua aplicare nu schimbă nimic; funcțiile interne nu se pot chema din pagină'] = () => {
  const M = fs.readFileSync(process.env.MIGRARE, 'utf8'), semn = () => q("select md5(string_agg(pg_get_functiondef(oid) || coalesce(proacl::text, ''), '' order by oid::regprocedure::text)) from pg_proc where pronamespace = 'public'::regnamespace and prokind = 'f'");
  q(M); const a = semn(); q(M); assert.equal(semn(), a);
  assert.equal(q("select count(*) from pg_proc where proname in ('cmd_client_loc', 'cmd_oamenii_locului', 'cmd_locul', 'cmd_locul_afla') and has_function_privilege('authenticated', oid, 'execute')"), '0');
};
B['locul vine singur din fișa clientului; află artizanul de tură și responsabilul de acolo, nimeni din alt magazin'] = () => {
  tura('e3', 'porumbescu', ZI); tura('e4', 'fructus', ZI); const id = pune([E, D]);
  assert.equal(loc(id), 'porumbescu'); assert.equal(cine(), 'e1,e3'); assert.equal(text('e4') + text('e6') + text('e5') + text('e2'), '');
  assert.match(text('e3'), /^Comandă nouă · .* \| Cafenea de probă · Porumbescu · 08:00: 3 Ecler de probă, 5 Daneză de probă \(fără glazură\)$/); assert.match(text('a1'), /2 linii de confirmat/, 'laboratorul află ca înainte'); assert.equal(dela(id), 'Porumbescu');
};
B['excepția: alt magazin pentru o zi, fără să se schimbe fișa clientului'] = () => {
  tura('e3', 'porumbescu', ZI); tura('e4', 'fructus', ZI); const id = pune([E], { pregatit_la: 'fructus' });
  assert.equal(loc(id), 'fructus'); assert.equal(cine(), 'e4,e6'); assert.equal(dela(id), 'Fructus'); assert.equal(fisa(), 'porumbescu'); assert.equal(loc(pune([E], { zi: ALTA })), 'porumbescu');
};
B['fișa se mută după patru comenzi din ultimele cinci în alt magazin, nu după trei'] = () => {
  for (let i = 1; i <= 3; i++) pune([E], { zi: zi(i), pregatit_la: 'fructus' }); assert.equal(fisa(), 'porumbescu'); pune([E], { zi: zi(4), pregatit_la: 'fructus' }); assert.equal(fisa(), 'fructus');
};
B['aceeași comandă salvată de mai multe ori nu mută fișa'] = () => { const id = pune([E], { pregatit_la: 'fructus' }); for (let i = 0; i < 5; i++) pune(linii(id), { id, pregatit_la: 'fructus' }); assert.equal(fisa(), 'porumbescu'); };
B['clientul fără loc: comanda merge și fără, iar primul loc ales rămâne în fișă; clientul nou, la fel'] = () => {
  const h = { client_id: 922, client_nume: 'Hotel de probă' }, id = pune([E], h); assert.equal(loc(id), ''); assert.equal(cine(), ''); assert.equal(dela(id), '');
  pune([E], { ...h, pregatit_la: 'dumbravita' }); assert.equal(fisa(922), 'dumbravita'); assert.equal(loc(pune([E], h)), 'dumbravita');
  pune([E], { client_id: null, client_nume: 'Client nou de probă', pregatit_la: 'fructus' }); assert.equal(q("select pregatit_la from public.cmd_clienti where nume = 'Client nou de probă'"), 'fructus');
  assert.equal(loc(pune([E], { client_id: null, client_nume: 'cafenea de probă' })), 'porumbescu', 'numele scris de mână găsește fișa');
};
B['numai pâine: fără loc, nimeni din magazine nu e deranjat; pâine și patiserie: șoferul știe că numai patiseria e acolo'] = () => {
  const a = pune([P]); assert.equal(loc(a), ''); assert.equal(cine(), ''); assert.equal(dela(a), ''); const b = pune([P, E]); assert.equal(loc(b), 'porumbescu'); assert.equal(dela(b), 'Porumbescu (patiseria)'); assert.doesNotMatch(text('e1'), /Pâine/);
};
B['pagina veche și cantitatea schimbată direct pe comandă nu trimit locul: rămâne cel ales'] = () => {
  tura('e4', 'fructus', ZI); const id = pune([E], { pregatit_la: 'fructus' }); sters(); pune(linii(id).map(l => ({ ...l, cantitate: 9 })), { id, space_id: null });
  assert.equal(loc(id), 'fructus'); assert.equal(cine(), 'e4,e6'); assert.match(text('e4'), /^Comandă schimbată · .*: 9 Ecler de probă$/);
};
B['mutată la alt magazin: cei noi primesc comanda întreagă, cei vechi află că nu mai e la ei, șoferul află noul loc'] = () => {
  tura('e3', 'porumbescu', ZI); tura('e4', 'fructus', ZI); const id = pune([E]); q(`update public.livrari set sofer = '${U('a4')}' where comanda_id = ${id}`); sters(); pune(linii(id), { id, pregatit_la: 'fructus' });
  assert.match(text('e4'), /^Comandă nouă · .*Fructus · 08:00: 3 Ecler/); assert.match(text('e3'), /^Nu mai e la voi · .* \| Cafenea de probă: se pregătește la Fructus$/); assert.equal(text('e1'), text('e3')); assert.match(text('a4'), /^Alt loc de ridicare · .* \| Cafenea de probă: din Fructus$/); assert.equal(dela(id), 'Fructus'); assert.equal(text('a1'), '', 'laboratorul nu are nimic nou de făcut');
};
B['mutată pe altă zi: cine era de tură numai în ziua veche află, cine e în ziua nouă o primește'] = () => {
  tura('e3', 'porumbescu', ZI); tura('e4', 'porumbescu', ALTA); const id = pune([E]); sters(); pune(linii(id), { id, zi: ALTA });
  assert.match(text('e3'), /^Nu mai e la voi · .*se pregătește la Porumbescu, /); assert.match(text('e4'), /^Comandă schimbată · /); assert.equal(text('e1').split('\n').length, 1, 'responsabilul află o dată');
};
B['nimic schimbat: niciun mesaj; numai avizul schimbat: niciun mesaj pentru artizani'] = () => { const id = pune([E]); sters(); pune(linii(id), { id }); pune(linii(id), { id, aviz_pe: 'Altă firmă' }); assert.equal(q('select count(*) from public.notifications'), '0'); };
B['anulată: află aceiași oameni; patiseria scoasă din comandă: la fel'] = () => {
  tura('e3', 'porumbescu', ZI); const id = pune([E]); sters(); ca('a3', 'cmd_anuleaza', { p_id: id, p_motiv: 'client închis' }); assert.equal(cine('Comandă anulată'), 'e1,e3'); assert.match(text('e3'), /Cafenea de probă: client închis/);
  const b = pune([E, P]); sters(); pune(linii(b).filter(l => l.produs_id === 911), { id: b }); assert.equal(loc(b), ''); assert.match(text('e3'), /nu mai are patiserie/); assert.equal(dela(b), '');
};
B['fără tură în Orar: artizanul care a lucrat ultima dată acolo; trainingul nu se socotește; fără nimic, toți artizanii'] = () => {
  pune([E]); assert.equal(cine(), 'e1,e3,e4'); sters(); tura('e3', 'porumbescu', zi(-2)); tura('e4', 'porumbescu', zi(-5)); tura('e4', 'fructus', zi(-1)); tura('e4', 'porumbescu', ZI, true); pune([E]); assert.equal(cine(), 'e1,e3');
};
B['înlocuitorul: legat în profil de alt magazin, dar de tură aici, află și vede; în altă zi, nu'] = () => {
  q(`insert into public.profile_spaces (user_id, space_id) values ('${U('e3')}', 'porumbescu'), ('${U('e4')}', 'fructus')`); tura('e3', 'fructus', ZI); const v = z => ca('e3', 'cmd_zi', { p_zi: z }).comenzi.length;
  pune([E], { pregatit_la: 'fructus' }); assert.equal(cine(), 'e3,e6'); assert.equal(v(ZI), 1); pune([E], { zi: ALTA, pregatit_la: 'fructus' }); assert.equal(v(ALTA), 0);
};
B['laboratorul refuză: află o dată cei din magazin și cine a pus comanda; pâinea refuzată nu îi privește'] = () => {
  tura('e3', 'porumbescu', ZI); const id = pune([E, D, P]), nr = s => JSON.parse(q(`select json_agg(id order by id) from public.cmd_linii where comanda_id = ${id} and sectie = '${s}'`)); sters();
  const zi_ = (k, l, st, r = '') => q(`begin; set local role authenticated; select set_config('request.jwt.claim.sub', '${U(k)}', true) \\g /dev/null\nselect public.cmd_raspunde(array[${l}]::bigint[], '${st}', '${r}'); commit;`);
  zi_('a2', nr('brutarie'), 'refuzata', 'cuptor oprit'); assert.equal(cine(), 'a3'); sters(); zi_('a1', nr('patiserie'), 'confirmata'); assert.equal(cine(), 'a3'); sters();
  zi_('a1', nr('patiserie'), 'refuzata', 'nu avem unt'); assert.equal(cine(), 'a3,e1,e3'); assert.match(text('e3'), /^Producția nu poate · .* \| Cafenea de probă: Ecler de probă, Daneză de probă · nu avem unt$/);
};
B['livrarea cu problemă primește și ea noul loc de ridicare'] = () => { const id = pune([E]); q(`set session_replication_role = replica; update public.livrari set stare = 'problema' where comanda_id = ${id}`); pune(linii(id), { id, pregatit_la: 'fructus' }); assert.equal(dela(id), 'Fructus'); };
B['cine pune comanda nu își scrie singur; omul inactiv nu primește nimic'] = () => { q(`update public.profiles set active = false where user_id = '${U('e3')}'`); tura('e3', 'porumbescu', ZI); tura('e4', 'porumbescu', ZI); pune([E]); assert.equal(cine(), 'e1,e4'); assert.equal(text('a3'), ''); };
B['cine vede: artizanul și responsabilul de acolo, fără telefon; vânzarea și celălalt responsabil, nu; tabloul de bord și activitatea rămân ca înainte'] = () => {
  const id = pune([E], { telefon: '0700000000' }), v = k => ca(k, 'cmd_zi', { p_zi: ZI }).comenzi;
  assert.equal(v('e1')[0].pregatit_loc, 'Porumbescu'); assert.equal(v('e1')[0].telefon, ''); assert.equal(v('e3')[0].telefon, ''); assert.equal(v('e1')[0].pot_schimba, false); assert.equal(v('e6').length, 0); assert.equal(v('e2').length, 0); assert.equal(v('a3')[0].telefon, '0700000000');
  assert.equal(q(`select coalesce(space_id, '-') from public.cmd_comenzi where id = ${id}`), '-'); assert.equal(q("select count(*) from public.activitate where space_id = 'porumbescu'"), '0');
  assert.deepEqual(ca('a3', 'cmd_zi', { p_zi: ZI }).magazine.map(m => m.id).sort(), ['dumbravita', 'fructus', 'porumbescu']); assert.deepEqual(ca('e1', 'cmd_zi', { p_zi: ZI }).magazine, []);
};
B['refuzate: un laborator ca magazin, un loc inventat, un responsabil care pune B2B'] = () => {
  for (const s of ['peciu-nou', 'nu-exista']) assert.match(err(() => pune([E], { pregatit_la: s })), /Alege magazinul în care/); assert.match(err(() => q("update public.cmd_clienti set pregatit_la = 'birou' where id = 921")), /într-un magazin/); assert.match(err(() => pune([E], {}, 'e1')), /le pune biroul/);
};
B['necesarul magazinului și comanda de la pult merg ca înainte'] = () => {
  for (const fel of ['magazin', 'client']) { const id = ca('e1', 'cmd_salveaza', { p: { fel, space_id: 'porumbescu', zi: ZI, client_nume: fel === 'client' ? 'Om de probă' : '', pregatit_la: 'fructus', linii: [E] } }); assert.equal(loc(id), ''); } assert.equal(cine(), '');
};
B['pâinea pusă de brutărie, cu comutatorul pornit, nu primește loc și nu atinge fișa'] = () => { q('update public.cmd_setari set paine_direct = true'); const id = pune([P], {}, 'a2'); assert.equal(loc(id), ''); assert.equal(fisa(), 'porumbescu'); };

const poza = (p, n) => process.env.POZE ? p.screenshot({ path: path.join(process.env.POZE, n + '.png') }) : null;
const inchide = async x => { await x.p.addLocatorHandler(x.p.locator('.prez, .felicitare').first(), async l => { await l.locator('button').last().click(); }); return x; };
const curata = e => assert.deepEqual(e.filter(x => !/Failed to load resource: net::/.test(x)), []);     // biblioteca de scanare vine din afară și aici nu se încarcă
const produs = (p, n) => p.fill('#cmdCauta', n), pregatit = p => p.locator('#cmdPregatit');
G['coordonatorul B2B: locul apare odată cu patiseria, e completat din fișă și ajunge pe comandă'] = async b => {
  const { p, err, ctx } = await inchide(await deschide(b, { k: 'a3', user: 'proba.a3', hash: '#/comenzi?zi=' + ZI }));
  await p.click('[data-cmd-nou]'); await p.fill('[name=client_nume]', 'Cafenea de probă'); await p.locator('[name=client_nume]').blur(); assert.equal(await pregatit(p).isVisible(), false);
  await produs(p, 'Pâine albă de probă'); assert.equal(await pregatit(p).isVisible(), false); await produs(p, 'Ecler de probă'); assert.equal(await pregatit(p).isVisible(), true); assert.equal(await p.inputValue('[name=pregatit_la]'), 'porumbescu');
  await p.locator('[data-rand="0"] .q-n').fill('4'); await p.locator('[data-rand="1"] .q-n').fill('6'); await poza(p, 'loc-formular'); await p.click('#cmdForm [type=submit]'); await p.waitForSelector('.cmd-det'); assert.match(await p.locator('.cmd-det').innerText(), /se pregătește la Porumbescu/); await poza(p, 'loc-comanda');
  const id = +q('select max(id) from public.cmd_comenzi'); assert.equal(loc(id), 'porumbescu');
  // cantitatea schimbată pe comandă, apoi excepția din „Schimbă”
  await p.click(`[data-cmd-schimba="${id}"]`); assert.equal(await p.inputValue('[name=pregatit_la]'), 'porumbescu'); await p.selectOption('[name=pregatit_la]', 'fructus'); await p.click('#cmdForm [type=submit]'); await p.waitForFunction(() => /Fructus/.test((document.querySelector('.cmd-det') || {}).textContent || ''));
  assert.equal(loc(id), 'fructus'); assert.equal(fisa(), 'porumbescu'); await p.click(`[data-cmd-schimba="${id}"]`); assert.equal(await p.inputValue('[name=pregatit_la]'), 'fructus', 'la schimbare rămâne excepția'); await p.click('[data-renunt]');
  await p.click(`[data-cmd-copiaza="${id}"]`); assert.equal(await p.inputValue('[name=pregatit_la]'), 'porumbescu', 'la repetare se întoarce locul clientului'); curata(err); await ctx.close();
};
G['clientul fără loc: comanda nu pleacă până nu se alege magazinul; a doua oară e completat'] = async b => {
  const { p, err, ctx } = await inchide(await deschide(b, { k: 'a3', user: 'proba.a3', hash: '#/comenzi?zi=' + ZI })), n = () => q('select count(*) from public.cmd_comenzi');
  const scrie = async () => { await p.click('[data-cmd-nou]'); await p.fill('[name=client_nume]', 'Hotel de probă'); await p.locator('[name=client_nume]').blur(); await produs(p, 'Ecler de probă'); await p.locator('[data-rand="0"] .q-n').fill('4'); };
  await scrie(); await p.click('#cmdForm [type=submit]'); await p.waitForTimeout(500); assert.equal(n(), '0'); await p.selectOption('[name=pregatit_la]', 'dumbravita'); await p.click('#cmdForm [type=submit]'); await p.waitForSelector('.cmd-det'); assert.equal(n(), '1');
  await scrie(); assert.equal(await p.inputValue('[name=pregatit_la]'), 'dumbravita'); curata(err); await ctx.close();
};
G['alt client pe comandă: locul se ia din fișa lui, și la schimbare, și după o alegere făcută de mână'] = async b => {
  q("set session_replication_role = replica; update public.cmd_clienti set pregatit_la = 'fructus' where id = 922"); const id = pune([E]), { p, err, ctx } = await inchide(await deschide(b, { k: 'a3', user: 'proba.a3', hash: `#/comenzi?zi=${ZI}&c=${id}` })), val = () => p.inputValue('[name=pregatit_la]');
  const client = async n => { await p.fill('[name=client_nume]', n); await p.locator('[name=client_nume]').blur(); }; await p.click(`[data-cmd-schimba="${id}"]`); assert.equal(await val(), 'porumbescu');
  await client('Hotel de probă'); assert.equal(await val(), 'fructus'); await client('Client fără fișă'); assert.equal(await val(), ''); await client('Cafenea de probă'); assert.equal(await val(), 'porumbescu');
  await p.selectOption('[name=pregatit_la]', 'dumbravita'); await client('Hotel de probă'); assert.equal(await val(), 'fructus'); await p.click('#cmdForm [type=submit]'); await p.waitForFunction(() => /Hotel de probă[\s\S]*la Fructus/.test((document.querySelector('.cmd-det') || {}).closest ? document.body.innerText : ''));
  assert.equal(loc(id), 'fructus'); assert.equal(dela(id), 'Fructus'); curata(err); await ctx.close();
};
G['numai pâine: câmpul nu apare și comanda pleacă'] = async b => {
  const { p, err, ctx } = await inchide(await deschide(b, { k: 'a3', user: 'proba.a3', hash: '#/comenzi?zi=' + ZI })); await p.click('[data-cmd-nou]'); await p.fill('[name=client_nume]', 'Hotel de probă'); await produs(p, 'Pâine albă de probă'); await p.locator('[data-rand="0"] .q-n').fill('4');
  assert.equal(await pregatit(p).isVisible(), false); await p.click('#cmdForm [type=submit]'); await p.waitForSelector('.cmd-det'); curata(err); await ctx.close();
};
G['artizanul pontat vede pe „Acum” comanda clientului, apasă Done, iar o schimbare o aduce înapoi; în alt magazin nu o vede'] = async b => {
  q(`insert into public.shifts (user_id, space_id, day, starts, ends) values ('${U('e3')}', 'porumbescu', '${AZI}', '00:00', '23:59'), ('${U('e4')}', 'fructus', '${AZI}', '00:00', '23:59'); set session_replication_role = replica; insert into public.clockings (user_id, space_id, clock_in) values ('${U('e3')}', 'porumbescu', now() - interval '5 minutes'), ('${U('e4')}', 'fructus', now() - interval '5 minutes')`);
  const id = pune([E, D, P], { zi: AZI, nota: 'cutii separate' }), rand = (p, ce = 'gatit:') => p.evaluate(c => pasiiZilei(acCtx(AC.s)).filter(x => x.id.startsWith(c)).map(x => ({ titlu: x.titlu, linii: x.linii.map(l => l.produs), activ: x.activ })), ce);
  const { p, err, ctx } = await inchide(await deschide(b, { k: 'e3', user: 'proba.e3', hash: '#/acum' })); await p.waitForSelector('#acCorp .ac-card'); assert.deepEqual(await rand(p), [{ titlu: 'Cafenea de probă', linii: ['Ecler de probă', 'Daneză de probă'], activ: true }]);
  await p.evaluate(() => { AC.fortat = pasiiZilei(acCtx(AC.s)).find(x => x.id.startsWith('gatit:')).id; acDeseneaza(true); }); await p.waitForSelector('[data-pas^="gatit:"]'); await p.waitForTimeout(600); assert.match(await p.locator('[data-pas^="gatit:"]').innerText(), /08:00[\s\S]*Cafenea de probă[\s\S]*cutii separate[\s\S]*3 buc Ecler de probă[\s\S]*Done/i); await poza(p, 'loc-artizan');
  await p.click('[data-pas^="gatit:"] [data-ac="da"]'); await p.waitForFunction(() => !document.querySelector('[data-pas^="gatit:"]')); assert.equal((await rand(p))[0].activ, false); curata(err);
  pune(linii(id).map(l => ({ ...l, cantitate: 7 })), { id, zi: AZI }); await p.evaluate(() => { AC.scris = 0; return incarcaAcum(); }); assert.equal((await rand(p))[0].activ, true); await ctx.close();
  const f = await inchide(await deschide(b, { k: 'e4', user: 'proba.e4', hash: '#/acum' })); await f.p.waitForSelector('#acCorp .ac-card'); assert.deepEqual(await rand(f.p), []); curata(f.err); await f.ctx.close();
};
G['șoferul vede de unde ridică; catalogul primește locul clientului nou'] = async b => {
  const id = pune([E], { zi: AZI, pregatit_la: 'fructus' }); q(`update public.livrari set sofer = '${U('a4')}' where comanda_id = ${id}`);
  const { p, err, ctx } = await inchide(await deschide(b, { k: 'a4', user: 'proba.a4', hash: '#/livrari?zi=' + AZI })); await p.waitForFunction(() => /de ridicat din\s*Fructus/i.test(document.body.innerText)); await poza(p, 'loc-sofer'); curata(err); await ctx.close();
  const c = await inchide(await deschide(b, { k: 'a3', user: 'proba.a3', hash: `#/comenzi?zi=${ZI}&v=catalog` })), F = c.p.locator('[data-cat="client"]'); await F.locator('[name=nume]').fill('Bistro de probă'); await F.locator('[name=pregatit_la]').selectOption('fructus'); await F.locator('[type=submit]').click(); await c.p.waitForFunction(() => /Bistro de probă la Fructus/.test(document.body.innerText)); curata(c.err); await c.ctx.close();
};

(async () => {
  const parte = process.argv[2]; q(fs.readFileSync(process.env.MIGRARE, 'utf8'));
  const ruleaza = async (T, b) => { for (const [n, f] of Object.entries(T)) { curat(); try { await f(b); bune++; console.log('  ok', n); } catch (e) { process.exitCode = 1; console.log('  PICAT', n, '\n', String(e.stderr || e.stack || e).slice(0, 1200)); } } };
  if (parte !== 'pagina') await ruleaza(B);
  if (parte !== 'baza') { const b = await chromium.launch(); await ruleaza(G, b); await b.close(); }
  console.log(bune + ' probe bune');
})();
