// Turele echipei în previzualizare: livratorul pune și scoate ture, pas cu pas; ceilalți nu văd ecranul. node tools/banc/test_turele_echipei.js (POZE=folder pentru capturi)
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), assert = require('assert');
const H = fs.readFileSync(path.resolve(__dirname, '../../previzualizare/index.html'), 'utf8'), POZE = process.env.POZE;
(async () => {
  const b = await chromium.launch();
  try { for (const [w, h] of [[360, 740], [1280, 860]]) {
    const c = await b.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: POZE ? 2 : 1, isMobile: w < 900, hasTouch: w < 900, locale: 'ro-RO' }), p = await c.newPage(), err = []; p.setDefaultTimeout(6000); p.on('pageerror', e => err.push(String(e.stack).slice(0, 300)));
    await c.route('**/*', r => r.request().url() === 'http://demo.test/' ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: H }) : r.abort()); await p.goto('http://demo.test/'); await p.waitForFunction(() => typeof ME !== 'undefined' && !!ME && !!document.querySelector('#view > *'));
    const dus = h => p.evaluate(h => { location.hash = h; }, h), rolul = async r => { await p.selectOption('#demoRol', r); await p.waitForFunction(r => ME.role_code === r, r); await p.waitForTimeout(700); }, poza = async n => { if (POZE) { await p.waitForTimeout(450); await p.screenshot({ path: `${POZE}/t${w}-${n}.png` }); } };
    const bine = async () => { assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'iese în lateral'); assert.deepEqual(await p.evaluate(() => [...document.querySelectorAll('#te :is(a, button, .field)')].filter(x => x.offsetParent && x.getBoundingClientRect().height < 47.5).map(x => x.outerHTML.slice(0, 90))), [], 'prea mic de atins'); };
    const pas = t => p.waitForFunction(t => (document.querySelector('#psTitlu') || {}).textContent === t, t), done = () => p.click('#psForm .ac-btn'), er = () => p.locator('#psForm .kt-err').innerText(), sus = () => p.locator('#psSus').innerText();
    for (const r of ['V', 'RL', 'GM']) { if (r !== 'V') await rolul(r); await dus('#/turele-echipei'); await p.waitForTimeout(150); assert.equal(await p.locator('#te').count(), 0, r); assert.equal(await p.locator('a[href="#/turele-echipei"]').count(), 0, r); }
    await rolul('LOG'); await dus(w < 900 ? '#/acum' : '#/comenzi'); await p.waitForTimeout(300);
    if (w < 900) await p.click('#maiMult'); const leg = p.locator('a[href="#/turele-echipei"]:visible').first(); await leg.click(); await p.click('[data-te=pune]');
    await pas('Pentru cine?'); assert.match(await sus(), /pasul 1 din 5/); await done(); assert.match(await er(), /Alege omul/); await p.click('[data-v=sofer2]'); await bine(); await poza('1-cine'); await done();
    await pas('În ce zile?'); assert.match(await sus(), /Șofer Doi Demo · pasul 2 din 5/); await done(); assert.match(await er(), /Alege ziua/); for (const k of [3, 4, 5]) await p.click(`#psForm [data-ps=alege] >> nth=${k}`); await bine(); await poza('2-zile'); await done();
    await pas('La ce oră începe?'); await done(); assert.match(await er(), /Scrie ora/); await p.fill('#psOra', '06:00'); await bine(); await poza('3-ora'); await done();
    await pas('La ce oră termină?'); assert.equal(await p.inputValue('#psOra'), '', 'ora de început nu trece la sfârșit'); await p.fill('#psOra', '05:00'); await done(); assert.match(await er(), /după cea de început/); await p.fill('#psOra', '14:00'); await done();
    await pas('De unde pleacă?'); await p.click('[data-ps=inapoi]'); await pas('La ce oră termină?'); assert.equal(await p.inputValue('#psOra'), '14:00'); await done(); await pas('De unde pleacă?'); await p.click('#psForm [data-ps=alege] >> nth=0'); await bine();
    await p.evaluate(() => { window.__c = SB.rpc; SB.rpc = (n, a) => n === 'orar_echipa_pune' ? Promise.resolve({ data: null, error: { message: 'Failed to fetch' } }) : window.__c.call(SB, n, a); }); await done(); await p.waitForFunction(() => /semnal/.test((document.querySelector('#psForm .kt-err') || {}).textContent || '')); await p.evaluate(() => { SB.rpc = window.__c; }); await done();
    await p.waitForSelector('[data-te=scoate]'); assert.equal(await p.locator('[data-te=scoate]').count(), 3); assert.match(await p.locator('#te').innerText(), /Șofer Doi Demo\s*.+ · 06:00–14:00/); await bine(); await poza('4-lista');
    const s = p.locator('[data-te=scoate]').first(); await s.click(); assert.equal(await p.locator('[data-te=scoate]').count(), 3); await s.click(); await p.waitForFunction(() => document.querySelectorAll('[data-te=scoate]').length === 2);
    assert.deepEqual(err, []); await c.close(); console.log(w, 'ok');
  } } finally { await b.close(); }
})().catch(e => { console.error(e); process.exit(1); });
