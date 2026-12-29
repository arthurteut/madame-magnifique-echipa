// Ecranul „Acum”, cap-coadă, pe baza locală: BANC_BAZA=ghid_c node tools/banc/test_acum.js [V PPT LOG RL CB2B NAV]
// Înainte: fixture_acum.sql. Ora din pagină e pusă de test; pontajul folosește linkul QR (camera nu există aici).
const { chromium, sqlAdmin, deschide: deschideBanc } = require('./banc.js');
const assert = require('assert'), path = require('path');
const POZE = process.env.POZE || '/tmp', parti = process.argv.slice(2).length ? process.argv.slice(2) : ['V', 'PPT', 'LOG', 'RL', 'CB2B', 'NAV'];
const ZI = sqlAdmin("select (now() at time zone 'Europe/Bucharest')::date"), la = o => new Date(sqlAdmin(`select to_char((('${ZI} ${o}')::timestamp at time zone 'Europe/Bucharest') at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')`));
const token = s => sqlAdmin(`select token from public.space_qr where space_id = '${s}'`), titlu = p => p.locator('#acCorp .ac-titlu').innerText();
const poza = (p, n) => p.screenshot({ path: path.join(POZE, n + '.png') });
// Prezentarea rolului și felicitarea de nivel apar peste orice pagină, ca înainte: testul le închide, cum ar face omul.
async function deschide(b, o) { const x = await deschideBanc(b, o); await x.p.addLocatorHandler(x.p.locator('.prez, .felicitare').first(), async l => { await l.locator('button').last().click(); }); return x; }
const ok = t => console.log('  ok', t);
async function asteapta(p, re, ce = '#acCorp .ac-card:not(.ac-iese) .ac-titlu') { try { await p.waitForFunction(([s, r]) => { const e = document.querySelector(s); return e && !AC.opt.size && new RegExp(r).test(e.textContent); }, [ce, re.source], { timeout: 12000 }); } catch (e) { throw new Error(`aștept ${re}, pe ecran: ${(await p.locator('#view').innerText()).slice(0, 300)}`); } await p.waitForTimeout(420); }
const pasi = p => p.locator('.ac-prog-t').innerText();
const apasa = (p, ce = 'da') => p.click(`#acCorp [data-ac="${ce}"]`);
const motiv = async (p, t) => { await p.fill('.qr-modal textarea', t); await p.click('.qr-modal [type=submit]'); };
const reia = p => p.evaluate(() => incarcaAcum());
async function ora(p, o) { await p.clock.setSystemTime(la(o)); await p.evaluate(() => { AC.scris = 0; AC.pus = 0; AC.tine = null; return incarcaAcum(); }); await p.waitForTimeout(300); }
async function qr(p, s, ce) { await p.evaluate(h => { location.hash = h; }, `#/pontaj?s=${s}&k=${token(s)}`); const b = p.locator('[data-pontaj]'); await Promise.race([b.waitFor().then(() => b.click(), () => 0), p.waitForFunction(() => location.hash === '#/acum')]); await p.waitForFunction(() => PT && PT.stare === 'gata'); await p.waitForFunction(() => location.hash === '#/acum');
  // Baza a pontat la ora ei adevărată; o mutăm la ora din pagină, ca tura să arate ca într-o zi reală.
  const acum = await p.evaluate(() => new Date().toISOString());
  sqlAdmin(`set session_replication_role = replica; update public.clockings set ${ce === 'intrare' ? 'clock_in' : 'clock_out'} = '${acum}' where id = (select max(id) from public.clockings where space_id = '${s}')`);
  await p.evaluate(() => { AC.scris = 0; return incarcaAcum(); }); await p.waitForSelector('#acum .ac-card'); }
const nr = q => +sqlAdmin(`select count(*) from ${q}`);
const M = (c, i) => sqlAdmin(`select m.status || '|' || m.value || '|' || m.note from public.checklist_marks m join public.checklist_runs r on r.id = m.run_id where r.cheie like '${c}' and r.space_id = 'porumbescu' and m.idx = ${i}`);
const doc = sf => 'doc:' + sqlAdmin(`select id from public.procedure_docs where source_file = 'Procedura_${sf}_Proba.pdf'`);

const T = {
  async V(b) {
    sqlAdmin(`insert into public.procedures (code, title, process_code, role_code) select 'PR-ZZ.1', 'Tăvile de probă', process_code, 'V' from public.tasks where id = 9001; insert into public.procedure_docs (procedure_code, role_code, title, module, body, source_file, position) values ('PR-ZZ.1', 'V', 'Tăvile de probă', '', E'## SCOPUL\\nTăvi destule.\\n\\n## PAS CU PAS\\n1. Ia foaia de probă.\\n2. Scrie ____ pe ea.\\n3. Numără de două ori.', 'zz1', 990); update public.tasks set procedure_code = 'PR-ZZ.1' where id = 9001`);
    const { p, err, ctx } = await deschide(b, { k: 'e2', user: 'proba.e2', ceas: la('07:20') }), D = doc('Deschidere'), I = doc('Inchidere');
    await asteapta(p, /Începe tura/); assert.equal(await p.evaluate(() => location.hash), '#/acum'); await poza(p, 'v1-incepe'); assert.equal(await p.locator('.bara-jos a').count(), 3); assert.equal(await p.locator('#acCorp .ac-btn').count(), 1);
    await qr(p, 'porumbescu', 'intrare'); await asteapta(p, /Aprinde lumina/); assert.match(await pasi(p), /Deschidere · Primul pas e făcut/i); assert.equal(nr('public.clockings where clock_out is null and space_id = $$porumbescu$$'), 1); ok('clock-in prin link QR, apoi pasul 1');
    assert.equal(nr("public.checklist_runs where space_id = 'porumbescu'"), 0); ok('fișa nu se creează la afișare'); await poza(p, 'v2-pas');
    await p.locator('#acCorp [data-ac="da"]').dblclick(); await asteapta(p, /Recepționează/); assert.equal(nr(`public.checklist_marks m join public.checklist_runs r on r.id = m.run_id where r.cheie = '${D}'`), 1); ok('dubla atingere: o singură bifă');
    assert.equal(await p.locator('#acCorp .ac-btn').innerText().then(x => x.toLowerCase()), 'done'); assert.equal(await p.locator('#acCorp .ac-card :is(button, a)').count(), 1); ok('task: doar Done'); assert.ok(await p.evaluate(() => document.activeElement.classList.contains('ac-titlu'))); ok('focusul e pe titlul nou');
    await p.click('[data-ac="inapoi"]'); await asteapta(p, /Aprinde lumina/); assert.equal(nr(`public.checklist_marks m join public.checklist_runs r on r.id = m.run_id where r.cheie = '${D}'`), 0); ok('Anulează scoate bifa'); await apasa(p); await asteapta(p, /Recepționează/);
    // rețeaua cade la salvare
    await p.evaluate(() => { const v = window.__db; window.__db = s => /checklist_marks/.test(s) && /"insert"/.test(s) ? Promise.resolve(JSON.stringify({ data: null, error: { message: 'TypeError: Failed to fetch' } })) : v(s); window.__v = v; });
    await apasa(p); await p.waitForSelector('#toast.err'); assert.match(await titlu(p), /Recepționează/); assert.ok(await p.locator('#acCorp [data-ac="da"]').isEnabled()); await p.evaluate(() => { window.__db = window.__v; }); ok('rețea căzută: pasul rămâne, butonul merge din nou');
    await ctx.setOffline(true); await p.waitForTimeout(200); assert.ok(await p.locator('#acNet').isVisible()); await apasa(p); await p.waitForTimeout(200); assert.match(await titlu(p), /Recepționează/); await poza(p, 'v3-fara-net'); await ctx.setOffline(false); await p.waitForTimeout(1500);
    // un coleg bifează același pas între timp
    sqlAdmin(`insert into public.checklist_marks (run_id, idx, status, marked_by) select id, 1, 'facut', '00000000-0000-0000-0000-0000000000e1' from public.checklist_runs where cheie = '${D}' on conflict do nothing`);
    assert.match(await titlu(p), /Recepționează/); await apasa(p); await asteapta(p, /Marfa e în regulă/); assert.equal(sqlAdmin(`select marked_by from public.checklist_marks m join public.checklist_runs r on r.id = m.run_id where cheie = '${D}' and idx = 1`).slice(-2), 'e1'); ok('bifa colegului nu e suprascrisă');
    await poza(p, 'v4-da-nu'); assert.equal(await p.locator('#acCorp [data-ac="nu"], #acCorp .ac-btn2').count(), 0); await apasa(p); await asteapta(p, /Temperatura/); assert.equal(M(D, 2), 'facut|DA|'); ok('întrebarea DA/NU: doar Done');
    await p.fill('#acVal', 'abc'); await apasa(p); await p.waitForTimeout(200); assert.match(await titlu(p), /Temperatura/); await p.fill('#acVal', '3.5'); await reia(p); assert.equal(await p.inputValue('#acVal'), '3.5'); await poza(p, 'v5-valoare');
    assert.match((await p.locator('#acCorp .ac-btn').innerText()).toLowerCase(), /^done$/); await p.press('#acVal', 'Enter'); await asteapta(p, /Lumina merge/); assert.equal(M(D, 3), 'facut|3,5|'); ok('valoare: doar numere, virgulă, nu se pierde ce scrii');
    await apasa(p); await asteapta(p, /Pune eticheta/); assert.match(await pasi(p), /Deschidere · (Ai|Împreună ați) făcut \d+/i); await apasa(p); await asteapta(p, /Ordonează raftul/);
    assert.equal(nr(`public.checklist_runs where cheie = '${D}' and finished_at is not null`), 1); ok('deschiderea se încheie în bază'); await apasa(p); await asteapta(p, /Ești la zi/); assert.match(await p.locator('#acCorp').innerText(), /Numără tăvile.*12:00/); await poza(p, 'v6-la-zi'); ok('Ești la zi, cu pasul următor');
    await ora(p, '11:46'); await asteapta(p, /Numără tăvile/); const pr = await p.locator('#acCorp .ac-proc').innerText(); assert.match(pr, /Ia foaia de probă[\s\S]*Începutul procedurii PR-ZZ\.1/); assert.doesNotMatch(pr, /__|Tăvi destule|Numără de două ori/); assert.equal(await p.locator('#acCorp .ac-card :is(button, a, summary)').count(), 1); await poza(p, 'v9-procedura'); ok('procedura sarcinii e pe card, din baza de date'); await apasa(p); await asteapta(p, /Ești la zi/); await ora(p, '18:35'); await asteapta(p, /Stinge lumina/); assert.match(await pasi(p), /Închidere · (Ai|Împreună ați) făcut \d+/i); ok('închiderea cu o oră înainte');
    await apasa(p); await asteapta(p, /Sold/); await p.fill('#acVal', '1250,40'); await apasa(p); await asteapta(p, /Ești la zi|Încheie tura/); assert.equal(M(I, 1), 'facut|1250,40|'); assert.equal(await p.locator('#acUndo .ac-undo').count(), 0); ok('fișa încheiată nu mai oferă Anulează'); await ora(p, '19:20'); await asteapta(p, /Încheie tura/); assert.match(await pasi(p), /Ultimul pas · (Ai|Împreună ați) făcut \d+/i); await poza(p, 'v7-incheie');
    await qr(p, 'porumbescu', 'iesire'); await asteapta(p, /Tura s-a încheiat|Ziua e întreagă/); assert.equal(nr("public.clockings where user_id::text like '%e2' and clock_out is not null"), 1); assert.match(await p.locator('#acCorp').innerText(), /mâine/); await poza(p, 'v8-gata'); ok('clock-out și tura următoare');
    return err.filter(e => !/Failed to fetch|Acum, salvare|ERR_INTERNET/.test(e));
  },
  async PPT(b) {
    const { p, err } = await deschide(b, { k: 'a1', user: 'proba.a1', ceas: la('05:05') }); await asteapta(p, /Începe tura/); await qr(p, 'peciu-nou', 'intrare');
    await asteapta(p, /Client de probă A/); assert.match(await pasi(p), /Comenzi · Primul pas e făcut/i); await poza(p, 'ppt1-comanda');
    await apasa(p, 'nu'); await p.waitForSelector('.ac-foaie'); await p.locator('.ac-foaie .ac-rand').nth(1).click(); await poza(p, 'ppt2-refuz'); await p.click('.ac-foaie [type=submit]'); await motiv(p, 'Nu avem unt de probă'); await p.waitForTimeout(700);
    assert.equal(sqlAdmin("select string_agg(stare, ',' order by id) from public.cmd_linii where comanda_id = 9101"), 'noua,refuzata'); await asteapta(p, /Client de probă A/); await apasa(p); await asteapta(p, /Client de probă B/); assert.match(await pasi(p), /(Primul pas e făcut|făcut \d+)/i); await reia(p); assert.match(await pasi(p), /(Primul pas e făcut|făcut \d+)/i); ok('refuz pe un produs, restul confirmat; progresul nu sare înapoi');
    await apasa(p); await asteapta(p, /Ești la zi/); assert.equal(nr("public.cmd_linii where stare = 'confirmata'"), 2); await ora(p, '12:50'); await asteapta(p, /Încheie tura/); await qr(p, 'peciu-nou', 'iesire'); await asteapta(p, /Tura s-a încheiat|Ziua e întreagă/); ok('producția, cap-coadă'); return err;
  },
  async LOG(b) {
    const { p, err } = await deschide(b, { k: 'a4', user: 'proba.a4', ceas: la('09:00') }); await asteapta(p, /Client de probă A/); await poza(p, 'log1-plec'); await apasa(p); await p.waitForTimeout(900); assert.equal(sqlAdmin('select stare from public.livrari where comanda_id = 9101'), 'pe_drum');
    assert.match((await p.locator('#acCorp .ac-btn').innerText()).toLowerCase(), /predă comanda b2b/); await apasa(p); await p.waitForSelector('.ac-foaie form'); await p.fill('[name=primit_de]', 'Recepția de probă'); await p.click('.ac-foaie [type=submit]'); await p.waitForTimeout(200); assert.equal(sqlAdmin('select stare from public.livrari where comanda_id = 9101'), 'pe_drum');
    await p.click('[data-comuta-poza]'); await p.fill('[name=fara_poza]', 'Telefon descărcat'); await poza(p, 'log2-predare'); await p.click('.ac-foaie [type=submit]'); await asteapta(p, /Ești la zi/); assert.equal(sqlAdmin("select stare || '|' || primit_de || '|' || fara_poza from public.livrari where comanda_id = 9101"), 'livrat|Recepția de probă|Telefon descărcat'); ok('predarea cere cine a primit și poză sau motiv'); return err;
  },
  async RL(b) {
    sqlAdmin(`delete from public.agenda_sarcini where titlu = 'Proba lunară'`);   // după 25 ale lunii ar fi în urmă și ar trece prima
    const { p, err } = await deschide(b, { k: 'e5', user: 'proba.e5', ceas: la('08:05') }); await asteapta(p, /Începe tura/); await qr(p, 'dumbravita', 'intrare'); await asteapta(p, /Frigiderul de probă/); await poza(p, 'rl1-semnalare'); await apasa(p, 'tarziu');
    await asteapta(p, /Proba zilnică doi/); await apasa(p); await p.waitForTimeout(900); assert.ok(nr("public.agenda_bife where space_id = 'dumbravita'") >= 1); await ora(p, '11:50'); if (await p.locator('#acCorp [data-ac="tarziu"]').count()) await apasa(p, 'tarziu'); await p.waitForTimeout(500); await asteapta(p, /Proba zilnică unu/); assert.equal(await p.locator('#acCorp .ac-card :is(button, a)').count(), 1); await poza(p, 'rl2-agenda'); await apasa(p); await p.waitForTimeout(800); assert.equal(nr("public.agenda_bife where space_id = 'dumbravita'"), 2); ok('agenda se bifează; semnalarea urgentă e prima');
    await ora(p, '16:50'); for (let i = 0; i < 4 && !/Încheie tura/.test(await titlu(p)); i++) { await p.locator('#acCorp [data-ac="tarziu"], #acCorp [data-ac="da"]').first().click(); await p.waitForTimeout(900); } await asteapta(p, /Încheie tura/); await qr(p, 'dumbravita', 'iesire'); await asteapta(p, /Tura s-a încheiat|Ziua e întreagă/); ok('responsabilul, cap-coadă'); return err;
  },
  async CB2B(b) {
    sqlAdmin("insert into public.cmd_comenzi (id, fel, client_nume, zi, livrare, created_by) overriding system value select 9103, 'b2b', 'Client de probă C', (now() at time zone 'Europe/Bucharest')::date + 1, 'Strada Probei 3', '00000000-0000-0000-0000-0000000000a3' on conflict do nothing; insert into public.cmd_linii (comanda_id, produs_nume, sectie, cantitate, stare, raspuns) select 9103, 'Tort de probă', 'cofetarie', 1, 'refuzata', 'Fără cremă' where not exists (select 1 from public.cmd_linii where comanda_id = 9103)");
    const { p, err } = await deschide(b, { k: 'a3', user: 'proba.a3', ceas: la('09:00') }); await asteapta(p, /Producția nu poate/); await poza(p, 'b2b1-refuz'); const vazute = []; let alese = 0;
    for (let i = 0; i < 12; i++) { const t = await titlu(p); vazute.push(t); if (/Ești la zi/.test(t)) break;
      if (/Alege șoferul/.test(t)) { await apasa(p); if (!alese++) await poza(p, 'b2b2-sofer'); await p.locator('.ac-foaie [data-om]').first().click(); } else await p.locator('#acCorp [data-ac="sar"], #acCorp [data-ac="tarziu"]').first().click(); await p.waitForTimeout(900); }
    assert.ok(alese >= 2, vazute.join(' / ')); assert.ok(vazute.some(x => /Niciun om/.test(x))); assert.match(vazute.pop(), /Ești la zi/); assert.equal(nr("public.livrari where sofer is null and stare = 'de_facut'"), 0); ok('B2B: refuz, șofer ales din card, eveniment fără oameni'); return err;
  },
  async NAV(b) {
    const err = [];
    for (const [k, user] of [['e2', 'proba.e2'], ['e1', 'proba.e1'], ['a4', 'proba.a4'], ['a3', 'proba.a3'], ['a1', 'proba.a1'], ['f2', 'proba.f2'], ['e7', 'proba.e7']]) {
      const x = await deschide(b, { k, user, ceas: la('10:00') }), { p } = x; await p.waitForSelector('#acum, .ac, #view > *'); await p.evaluate(() => puneDeConfirmat(3)); assert.equal(await p.locator('#maiMult .tab-nr').innerText(), '3'); assert.ok(await p.locator('#maiMult .tab-nr').isVisible()); await p.click('#maiMult'); await p.waitForSelector('.ac-foaie.toate'); await p.waitForTimeout(300); if (k === 'e2' || k === 'f2') await poza(p, 'nav-toate-' + k);
      const L = [...new Set([...await p.$$eval('.ac-foaie.toate a[href]', a => a.map(e => e.getAttribute('href'))), '#/tura', '#/tablou', '#/tablou?cifre=1', '#/calendar', '#/cursuri', '#/', '#/notificare-veche', '#/echipa', '#/acum'])];
      await p.keyboard.press('Escape'); assert.equal(await p.locator('.ac-foaie').count(), 0);
      for (const h of L) { await p.evaluate(y => { location.hash = y; }, h); await p.waitForTimeout(650); const s = await p.evaluate(() => ({ n: document.querySelector('#view').innerText.trim().length, b: document.querySelectorAll('.bara-jos a').length, l: document.documentElement.scrollWidth, t: document.querySelector('header.top .logo').offsetWidth > 60, a: location.hash }));
        if (s.n < 20) err.push(`${user} ${h}: pagină goală`); if (s.b !== 3) err.push(`${user} ${h}: bara are ${s.b}`); if (s.l > 392) err.push(`${user} ${h}: iese din ecran, ${s.l}px`); if (!s.t) err.push(`${user} ${h}: fără logo`);
        if (k === 'e2' && ['#/calendar', '#/cursuri', '#/tura', '#/mesaje'].includes(h)) await poza(p, 'nav-' + h.slice(2)); }
      console.log('  ', user, L.length, 'pagini'); err.push(...x.err.map(e => user + ' ' + e)); await x.ctx.close();
    }
    const x = await deschide(b, { k: 'e1', user: 'proba.e1', vp: { width: 1280, height: 800 }, mob: false, ceas: la('10:00') }); await x.p.waitForSelector('#acum .ac-card'); await poza(x.p, 'pc-acum'); await x.mergi('#/comenzi', '#cmdBody'); assert.ok(await x.p.locator('#meniuLat').isVisible()); await poza(x.p, 'pc-comenzi'); err.push(...x.err); return err;
  },
};
(async () => {
  const b = await chromium.launch(); let rau = 0;
  const laEroare = async n => { for (const c of b.contexts()) for (const p of c.pages()) await poza(p, 'eroare-' + n).catch(() => {}); };
  for (const n of parti) { console.log(n); try { const e = await T[n](b); const g = (e || []).filter(x => !/ERR_FAILED|ERR_TUNNEL|Failed to load resource|ERR_CERT/.test(x)); if (g.length) { rau++; console.log('  ERORI ÎN PAGINĂ:\n   ' + [...new Set(g)].slice(0, 20).join('\n   ')); } } catch (e) { rau++; await laEroare(n); console.log('  PICAT:', e.stack.split('\n').filter(x => !/visible, enabled|scrolling|retrying|waiting \d/.test(x)).slice(0, 9).join('\n   ')); } }
  for (const c of b.contexts()) await c.close(); await b.close(); console.log(rau ? `${rau} părți picate` : 'Totul a trecut.'); process.exit(rau ? 1 : 0);
})();
