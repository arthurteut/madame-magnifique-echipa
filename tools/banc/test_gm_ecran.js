// „Firma azi” în previzualizare: node tools/banc/test_gm_ecran.js (POZE=folder pentru capturi)
const { chromium } = require('/opt/node22/lib/node_modules/playwright'), fs = require('fs'), path = require('path'), assert = require('assert');
const H = fs.readFileSync(path.resolve(__dirname, '../../previzualizare/index.html'), 'utf8'), POZE = process.env.POZE;
(async () => {
  const b = await chromium.launch();
  await Promise.all([[1280, 860], [390, 844], [320, 568]].map(async ([w, h]) => {
    const c = await b.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 2, isMobile: w < 900, hasTouch: w < 900, locale: 'ro-RO' }), p = await c.newPage(), err = []; p.setDefaultTimeout(6000);
    p.on('pageerror', e => err.push(String(e.stack).slice(0, 300))); p.on('console', m => { if (m.type() === 'error' && !/Firma azi:/.test(m.text())) err.push(m.text().slice(0, 300)); });
    await c.route('**/*', r => r.request().url() === 'http://demo.test/' ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: H }) : r.abort()); await p.goto('http://demo.test/');
    const poza = async n => { if (POZE) { await p.waitForTimeout(350); await p.screenshot({ path: `${POZE}/g${w}-${n}.png`, fullPage: true }); } }, text = () => p.locator('#gm').innerText(), dus = h => p.evaluate(h => { location.hash = h; }, h);
    const bine = async () => { assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'pagina iese în lateral'); assert.deepEqual(await p.evaluate(() => [...document.querySelectorAll('.gm summary, .gm a, .gm button')].filter(x => x.offsetParent && x.getBoundingClientRect().height < 47.5).map(x => x.textContent.slice(0, 40))), [], 'zone de atins prea mici'); };
    // Numai conducerea are pagina și legătura.
    await p.waitForFunction(() => /Începe tura/.test((document.querySelector('#acCorp') || {}).textContent || ''));
    for (const r of ['V', 'AE', 'EC', 'DP', 'RL']) { if (r !== 'V') { await p.selectOption('#demoRol', r); await p.waitForTimeout(500); } await dus('#/firma'); await p.waitForTimeout(250); assert.equal(await p.locator('#gm').count(), 0, r + ' nu are pagina'); assert.equal(await p.locator('a[href="#/firma"]').count(), 0, r + ' nu are legătura'); assert.ok(await p.evaluate(async () => !!(await SB.rpc('gm_azi', {})).error), r + ' nu primește date'); await dus('#/acum'); }
    await p.selectOption('#demoRol', 'GM'); await p.waitForFunction(() => CF_DREPT === 'complet'); await p.waitForTimeout(400); await dus('#/firma'); await p.waitForSelector('.gm-bloc');
    assert.match(await text(), /2 lucruri cer atenția/); assert.match(await text(), /10\.000 lei cu TVA, cu 4,2% peste medie/); assert.match(await text(), /Alertele critice nu pot suna/); assert.doesNotMatch(await text(), /undefined|null|NaN|\b0 lei/); assert.equal(await p.locator('.gm-bloc').count(), 4); await bine(); await poza('1-inchis');
    // O apăsare: cine, unde, de ce. Rămâne deschis și cu focul pe el după reîmprospătare.
    await p.locator('.gm-exc summary').first().click(); assert.match(await p.locator('.gm-exc').first().innerText(), /Cine\s+Vânzare Doi Demo \(09:00\)\s+Unde\s+Magazin Centru\s+De ce/); await p.evaluate(() => gmIncarca()); assert.ok(await p.locator('.gm-exc').first().evaluate(x => x.open && x.contains(document.activeElement)), 'rândul deschis se închide singur');
    await p.evaluate(() => document.querySelectorAll('.gm details').forEach(x => { x.open = true; })); await bine(); await poza('2-deschis'); if (w === 1280) assert.ok(await p.locator('.meniu-lat a[href="#/firma"]').count(), 'legătura din meniu');
    // Fără răspuns, cu date vechi: datele rămân și spune de când sunt. Fără date deloc: mesaj și reluare.
    await p.evaluate(() => { window.__c = SB.rpc; SB.rpc = (n, a) => n === 'gm_azi' ? Promise.resolve({ data: null, error: { message: 'proba' } }) : window.__c.call(SB, n, a); return gmIncarca(); }); assert.match(await text(), /Fără legătură; datele sunt de la 09:3/); assert.equal(await p.locator('.gm-bloc').count(), 4);
    await p.evaluate(() => { GMD = null; return gmIncarca(); }); assert.match(await text(), /Datele nu s-au putut încărca/); await bine(); await p.evaluate(() => { SB.rpc = window.__c; }); await p.click('[data-gm-reia]'); await p.waitForSelector('.gm-exc');
    // Nimic de rezolvat: nu scrie „Totul e în regulă” cât timp sunt lucruri necunoscute. Text străin: nu devine cod.
    await p.evaluate(() => { SB.rpc = async (n, a) => { const r = await window.__c.call(SB, n, a); if (n === 'gm_azi') { const d = r.data; d.prezenta[0].lipsesc = []; d.prezenta[0].stare = 'verde'; d.livrari.vechi = []; d.calendar[0].titlu = '<img src=x onerror="window.__rau=1">'; } return r; }; return gmIncarca(); }); assert.match(await text(), /Nimic de rezolvat acum/); assert.doesNotMatch(await text(), /Totul e în regulă/); assert.equal(await p.evaluate(() => window.__rau), undefined); await poza('3-nimic');
    // Alt om pe același telefon nu vede datele rămase.
    await p.selectOption('#demoRol', 'V'); await p.waitForTimeout(500); await dus('#/firma'); await p.waitForTimeout(250); assert.equal(await p.locator('#gm').count(), 0);
    assert.deepEqual(err, []); console.log(`  ${w}x${h}: bine`); await c.close();
  }));
  await b.close(); console.log('firma azi: toate probele de ecran trecute');
})().catch(e => { console.error(e); process.exit(1); });
