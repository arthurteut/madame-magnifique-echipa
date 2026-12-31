// Rezultatele, contabila, laboratorul și regulile din teren, în previzualizare: node tools/banc/test_cifre_ecran.js (POZE=folder pentru capturi)
const { chromium } = require('/opt/node22/lib/node_modules/playwright'), fs = require('fs'), path = require('path'), assert = require('assert');
const H = fs.readFileSync(path.resolve(__dirname, '../../previzualizare/index.html'), 'utf8'), POZE = process.env.POZE;
(async () => {
  const b = await chromium.launch();
  await Promise.all([[1280, 860], [390, 844], [320, 568]].map(async ([w, h]) => {
    const c = await b.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 2, isMobile: w < 900, hasTouch: w < 900, locale: 'ro-RO' }), p = await c.newPage(), err = []; p.setDefaultTimeout(6000);
    p.on('pageerror', e => err.push(String(e.stack).slice(0, 300))); p.on('console', m => { if (m.type() === 'error' && !/Rezultatele:/.test(m.text())) err.push(m.text().slice(0, 300)); });
    await c.route('**/*', r => r.request().url() === 'http://demo.test/' ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: H }) : r.abort()); await p.goto('http://demo.test/');
    const poza = async n => { if (POZE) { await p.waitForTimeout(350); await p.screenshot({ path: `${POZE}/c${w}-${n}.png`, fullPage: true }); } }, corp = () => p.locator('#cfCorp').innerText();
    const bine = async () => { assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'pagina iese în lateral'); assert.deepEqual(await p.evaluate(() => [...document.querySelectorAll('.rt button, #cfCorp button')].filter(x => x.offsetHeight < 44).map(x => x.innerText)), []); };
    const cifre = async d => { await p.waitForFunction(d => CF_DREPT === d, d); await p.waitForTimeout(400); await p.evaluate(() => { location.hash = '#/cifre'; }); await p.waitForFunction(d => CF && CF.drept === d && document.querySelector('#cfCorp .ac-card'), d); };
    // Cine nu are drept nu vede nici legătura, nici pagina.
    await p.waitForFunction(() => /Începe tura/.test((document.querySelector('#acCorp') || {}).textContent || ''));
    for (const r of ['V', 'AE', 'RL']) { if (r !== 'V') { await p.selectOption('#demoRol', r); await p.waitForTimeout(500); } assert.equal(await p.evaluate(() => CF_DREPT), null, r); await p.evaluate(() => { location.hash = '#/cifre'; }); await p.waitForTimeout(250); assert.equal(await p.locator('#cfCorp').count(), 0, r); await p.evaluate(() => { location.hash = '#/acum'; }); }
    // Conducerea.
    await p.selectOption('#demoRol', 'GM'); await cifre('complet'); assert.match(await corp(), /Câștig\s+6\.000 lei/i); assert.match(await corp(), /Magazin Gară[\s\S]*−2\.000 lei/); assert.match(await corp(), /neverificat/); await bine(); await poza('1-firma');
    await p.click('text=Magazin Centru'); await p.waitForFunction(() => /Bonul mediu/.test(document.querySelector('#cfCorp').innerText)); assert.match(await corp(), /14 luni/); await bine(); await poza('2-magazin');
    // O lună cerută fără răspuns: mesaj și reluare, nu „Se încarcă…” la nesfârșit.
    await p.evaluate(() => { window.__c = SB.rpc; SB.rpc = (n, a) => n === 'cifre_date' ? Promise.resolve({ data: null, error: { message: 'proba' } }) : window.__c.call(SB, n, a); location.hash = '#/cifre?l=2026-01-01'; }); await p.waitForSelector('[data-cf=reia]'); assert.match(await corp(), /nu s-au putut încărca/); assert.equal(await p.locator('#cfAlege').count(), 1); await bine();
    await p.evaluate(() => { SB.rpc = window.__c; }); await p.click('[data-cf=reia]'); await p.waitForFunction(() => /6\.000 lei/.test(document.querySelector('#cfCorp').innerText));
    // Balanța oprită: firma nu are cifre întregi, chiar dacă magazinele au venituri confirmate și nu există vânzări la zi.
    for (const [ven, titlu, text, fara] of [[null, /De stabilit/, /Luna nu are încă cifre întregi/, /120\.300|Rezultatul operațional/], [200500, /200\.500 lei/, /Rezultatul operațional: de stabilit/, /al firmei/]]) {
      await p.evaluate(v => { SB.rpc = async (n, a) => { const r = await window.__c.call(SB, n, a); if (n !== 'cifre_date') return r; const d = JSON.parse(JSON.stringify(r.data)); d.unitati.forEach(u => { u.vandut = null; }); const f = d.unitati.find(u => u.nivel === 'consolidat'); Object.assign(f.pl.scurt, { ebitda: null, venituri_nete: v, venituri_nete_confirmate: v ?? 120300 }); return { ...r, data: d }; }; CF = null; location.hash = '#/cifre?l=' + (v ? '2026-03-01' : '2026-02-01'); }, ven);
      await p.waitForFunction(() => CF && document.querySelector('#cfCorp .ac-card .cf-mare')); await p.waitForFunction(t => new RegExp(t).test(document.querySelector('#cfCorp .ac-card').innerText), text.source); const card = await p.evaluate(() => { const c = document.querySelector('#cfCorp .ac-card'); return [c.querySelector('.ac-et').innerText, c.querySelector('.cf-mare').innerText, c.querySelector('.ac-text').innerText].join(' / '); });
      assert.match(card, titlu); assert.match(card, text); assert.doesNotMatch(card, fara); await bine(); await poza(ven ? '1c-firma-fara-rezultat' : '1b-firma-balanta-oprita');
    }
    await p.evaluate(() => { SB.rpc = window.__c; });
    // Contabila: bonuri și linii, nicio valoare.
    await p.selectOption('#demoRol', 'EC'); await cifre('control'); assert.match(await corp(), /Un bon de corecție/); assert.match(await corp(), /Rândul 14/); assert.doesNotMatch(await corp(), /\blei\b|EBITDA|Venituri|prag/i); await bine(); await poza('3-contabila');
    // Laboratorul: cantități, fără lei.
    await p.selectOption('#demoRol', 'DP'); await cifre('productie'); assert.match(await corp(), /Smântână\s+Stoc 0/); assert.match(await corp(), /De stabilit: rebutul/); assert.match(await corp(), /Magazin Parc[\s\S]*12 produse/); assert.doesNotMatch(await corp(), /\blei\b|%/); await bine(); await poza('4-laborator');
    // Regulile din teren nu stau pe „Acum”: le vede numai șeful de tură, la închidere, când le bifează. Mesajul e la un singur rând distanță.
    const teren = () => p.evaluate(() => { AC.s.loc = AC.s.loc || 'centru'; return SB.rpc('reguli_teren', { p_space: 'centru' }).then(r => { AC.s.teren = r.data; acDeseneaza(true); return (document.querySelector('.rt') || { innerText: '' }).innerText; }); });
    await p.selectOption('#demoRol', 'V'); await p.waitForFunction(() => AC && AC.s && document.querySelector('#acCorp .ac-card')); assert.equal(await teren(), ''); assert.equal(await p.locator('.ac-scrie[href="#/scrie"]').count(), 1); await bine(); await poza('5-reguli-vanzare');
    await p.selectOption('#demoRol', 'RL'); await p.waitForFunction(() => AC && AC.s && document.querySelector('#acCorp .ac-card')); await p.evaluate(() => SB.rpc('reguli_teren_bifa', { p_space: 'centru', p_regula: 1, p_stare: 'facut' })); assert.match(await teren(), /bon de transfer[\s\S]*pe loc[\s\S]*finalul sarcinii/);
    assert.equal(await p.locator('.rt button').count(), 6); await p.click('[data-rt="2"][data-stare=lipsa]'); await p.waitForFunction(() => document.querySelector('[data-rt="2"][data-stare=lipsa]').getAttribute('aria-pressed') === 'true'); assert.equal(await p.locator('.rt [aria-pressed=true]').count(), 2); await bine(); await poza('6-reguli-sef');
    assert.deepEqual(err, []); console.log(`  ${w}x${h}: bine`); await c.close();
  }));
  await b.close(); console.log('rezultatele și regulile: toate probele trecute');
})().catch(e => { console.error(e); process.exit(1); });
