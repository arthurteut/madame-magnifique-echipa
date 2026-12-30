// Comanda clientului din magazin, în previzualizare: node tools/banc/test_avans_ecran.js (POZE=folder pentru capturi)
const { chromium } = require('/opt/node22/lib/node_modules/playwright'), fs = require('fs'), path = require('path'), assert = require('assert');
const H = fs.readFileSync(path.resolve(__dirname, '../../previzualizare/index.html'), 'utf8'), POZE = process.env.POZE;
(async () => {
  const b = await chromium.launch();
  await Promise.all([[1280, 860], [360, 740]].map(async ([w, h]) => {
    const c = await b.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 2, isMobile: w < 900, hasTouch: w < 900, locale: 'ro-RO' }), p = await c.newPage(), err = []; p.setDefaultTimeout(8000); p.on('pageerror', e => err.push(String(e.stack).slice(0, 300)));
    await c.route('**/*', r => r.request().url() === 'http://demo.test/' ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: H }) : r.abort()); await p.goto('http://demo.test/'); await p.waitForSelector('#demoRol');
    await p.selectOption('#demoRol', 'GM'); await p.waitForTimeout(600); await p.evaluate(() => { location.hash = '#/comenzi'; }); await p.waitForSelector('[data-cmd-nou]'); await p.click('[data-cmd-nou]');
    const intrebarea = p.locator('.cmd-avans'), motiv = p.locator('[name=avans_motiv]'), alege = v => p.locator(`.cmd-avans label:has([value=${v}])`).click();
    assert.ok(!(await intrebarea.isVisible()), 'la B2B nu apare întrebarea'); await p.click('[data-fel=client]'); await p.fill('[name=client_nume]', 'Om Exemplu'); await p.fill('#cmdCauta', 'Croissant cu unt'); await p.waitForTimeout(150); await p.locator('.cmd-rand [data-c=cantitate]').last().fill('10');
    const salveaza = () => p.click('#cmdForm [type=submit]'), activ = () => p.evaluate(() => document.activeElement.name), zic = t => p.waitForFunction(t => new RegExp(t).test(document.body.innerText), t), card = p.locator('.cmd.acum');
    assert.equal(await p.locator('[name=total], [name=avans]').count(), 0, 'fără total și fără sumă'); assert.ok(!(await motiv.isVisible()), 'motivul apare numai la Nu');
    await salveaza(); await zic('Spune dacă ai luat avans'); assert.equal(await activ(), 'avans_luat');
    await alege('nu'); assert.ok(await motiv.isVisible()); await salveaza(); await zic('Scrie de ce nu ai luat avans'); assert.equal(await activ(), 'avans_motiv');
    await motiv.fill('Client vechi, plătește la ridicare'); assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'pagina iese în lateral'); if (POZE) await p.locator('#cmdForm').screenshot({ path: `${POZE}/avans${w}.png` });
    await salveaza(); await card.waitFor(); assert.match(await card.innerText(), /fără avans: Client vechi, plătește la ridicare \(/); assert.ok(await card.locator('.q-n').count(), 'cantitatea se schimbă de pe card'); if (POZE) await card.screenshot({ path: `${POZE}/avans-card${w}.png` });
    // Schimbarea păstrează răspunsul; repetată pe altă zi, întreabă din nou.
    await card.locator('[data-cmd-schimba]').click(); assert.ok(await p.isChecked('[name=avans_luat][value=nu]')); assert.equal(await motiv.inputValue(), 'Client vechi, plătește la ridicare'); await alege('da'); assert.ok(!(await motiv.isVisible())); await salveaza(); await p.waitForFunction(() => /avans luat \(/.test((document.querySelector('.cmd.acum') || {}).innerText || ''));
    await card.locator('[data-cmd-copiaza]').click(); await p.waitForSelector('#cmdForm'); assert.equal(await p.locator('[name=avans_luat]:checked').count(), 0);
    assert.deepEqual(err, []); console.log(`  ${w}x${h}: bine`); await c.close();
  }));
  await b.close(); console.log('avansul la magazin: toate probele de ecran trecute');
})().catch(e => { console.error(e); process.exit(1); });
