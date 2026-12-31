// Comanda clientului din magazin, în previzualizare: node tools/banc/test_avans_ecran.js (POZE=folder pentru capturi)
const { chromium } = require('/opt/node22/lib/node_modules/playwright'), fs = require('fs'), path = require('path'), assert = require('assert');
const H = fs.readFileSync(path.resolve(__dirname, '../../previzualizare/index.html'), 'utf8'), POZE = process.env.POZE;
(async () => {
  const b = await chromium.launch();
  await Promise.all([[1280, 860], [360, 740]].map(async ([w, h]) => {
    const c = await b.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 2, isMobile: w < 900, hasTouch: w < 900, locale: 'ro-RO' }), p = await c.newPage(), err = []; p.setDefaultTimeout(8000); p.on('pageerror', e => err.push(String(e.stack).slice(0, 300)));
    await c.route('**/*', r => r.request().url() === 'http://demo.test/' ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: H }) : r.abort()); await p.goto('http://demo.test/'); await p.waitForSelector('#demoRol');
    await p.selectOption('#demoRol', 'GM'); await p.waitForTimeout(600); await p.evaluate(() => { location.hash = '#/comenzi'; }); await p.waitForSelector('[data-cmd-nou]'); await p.click('[data-cmd-nou]');
    const pas = k => p.waitForSelector(`#drForm[data-pas="${k}"]`), done = () => p.click('.ac-foaie [type=submit]'), alege = x => p.locator('.ac-foaie :is(.lg-alege, .ac-lista) label', { hasText: x }).first().click(), scrie = (n, v) => p.fill(`.ac-foaie [name=${n}]`, v), grs = t => p.waitForFunction(t => new RegExp(t).test((document.querySelector('#drForm .kt-err') || {}).textContent), t), inchis = () => p.waitForSelector('.ac-voal', { state: 'detached' }), card = p.locator('.cmd.acum');
    await pas('fel'); await alege('Un client'); await done(); await pas('loc'); await alege('Centru'); await done(); await pas('client'); await scrie('client_nume', 'Om Exemplu'); await done(); await pas('zi'); await done(); await pas('ora'); await p.click('[data-dr=nustiu]'); await pas('telefon'); await p.click('[data-dr=nustiu]'); await pas('p'); await scrie('caut', 'Croissant cu unt'); await done(); await pas('q'); await scrie('cat', '10'); await done(); await pas('mai'); await done();
    // Întrebarea are numai Da și Nu; motivul se cere numai la Nu. Fără total și fără sumă.
    await pas('avans'); assert.equal(await p.locator('#drForm input[type=text], #drForm [name=total]').count(), 0); await done(); await grs('avans'); await alege('Nu'); await done(); await pas('motiv'); await done(); await grs('de ce nu ai luat avans'); await scrie('motiv', 'Client vechi, plătește la ridicare'); assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'pagina iese în lateral'); if (POZE) await p.screenshot({ path: `${POZE}/avans${w}.png` });
    await done(); await pas('plus'); await done(); await inchis(); await card.waitFor(); assert.match(await card.innerText(), /fără avans: Client vechi, plătește la ridicare \(/); assert.ok(await card.locator('.q-n').count(), 'cantitatea se schimbă de pe card'); if (POZE) await card.screenshot({ path: `${POZE}/avans-card${w}.png` });
    // Schimbarea păstrează răspunsul; repetată pe altă zi, întreabă din nou.
    await card.locator('[data-cmd-schimba]').click(); await pas('ce'); assert.match(await p.innerText('.ac-foaie'), /Avansul/); await alege('Avansul'); await done(); await pas('avans'); assert.ok(await p.isChecked('[name=avans][value=nu]')); await alege('Da'); await done(); await inchis(); await p.waitForFunction(() => /avans luat \(/.test((document.querySelector('.cmd.acum') || {}).innerText || ''));
    await card.locator('[data-cmd-copiaza]').click(); await p.waitForSelector('#drForm'); const lb = () => p.getAttribute('#drForm', 'data-pas'); for (let i = 0; i < 9 && await lb() !== 'avans'; i++) { await done(); await p.waitForTimeout(350); } assert.equal(await lb(), 'avans'); assert.equal(await p.locator('[name=avans]:checked').count(), 0);
    assert.deepEqual(err, []); console.log(`  ${w}x${h}: bine`); await c.close();
  }));
  await b.close(); console.log('avansul la magazin: toate probele de ecran trecute');
})().catch(e => { console.error(e); process.exit(1); });
