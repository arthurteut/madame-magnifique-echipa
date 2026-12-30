// Comanda clientului din magazin, în previzualizare: node tools/banc/test_avans_ecran.js (POZE=folder pentru capturi)
const { chromium } = require('/opt/node22/lib/node_modules/playwright'), fs = require('fs'), path = require('path'), assert = require('assert');
const H = fs.readFileSync(path.resolve(__dirname, '../../previzualizare/index.html'), 'utf8'), POZE = process.env.POZE;
(async () => {
  const b = await chromium.launch();
  await Promise.all([[1280, 860], [360, 740]].map(async ([w, h]) => {
    const c = await b.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 2, isMobile: w < 900, hasTouch: w < 900, locale: 'ro-RO' }), p = await c.newPage(), err = []; p.setDefaultTimeout(8000); p.on('pageerror', e => err.push(String(e.stack).slice(0, 300)));
    await c.route('**/*', r => r.request().url() === 'http://demo.test/' ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: H }) : r.abort()); await p.goto('http://demo.test/'); await p.waitForSelector('#demoRol');
    await p.selectOption('#demoRol', 'GM'); await p.waitForTimeout(600); await p.evaluate(() => { location.hash = '#/comenzi'; }); await p.waitForSelector('[data-cmd-nou]'); await p.click('[data-cmd-nou]');
    assert.ok(!(await p.isVisible('[name=total]')), 'la B2B nu apare totalul'); await p.click('[data-fel=client]'); await p.fill('[name=client_nume]', 'Om Exemplu'); await p.fill('#cmdCauta', 'Croissant cu unt'); await p.waitForTimeout(150); await p.locator('.cmd-rand [data-c=cantitate]').last().fill('10');
    const salveaza = () => p.click('#cmdForm [type=submit]'), activ = () => p.evaluate(() => document.activeElement.name), zic = t => p.waitForFunction(t => new RegExp(t).test(document.body.innerText), t);
    await salveaza(); await zic('Scrie totalul spus clientului'); assert.equal(await activ(), 'total'); await p.fill('[name=total]', '200'); assert.equal(await p.innerText('#cmdAvansMin'), 'minim 40,00 lei');
    await salveaza(); await zic('minim 40,00 lei'); assert.equal(await activ(), 'avans'); await p.fill('[name=avans]', '39,99'); await salveaza(); await zic('Mai trebuie 0,01 lei');
    assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'pagina iese în lateral'); if (POZE) await p.locator('#cmdForm').screenshot({ path: `${POZE}/avans${w}.png` });
    await p.fill('[name=avans]', '40'); await salveaza(); await p.waitForSelector('.cmd.acum'); const card = p.locator('.cmd.acum'); assert.match(await card.innerText(), /total 200,00 lei · avans 40,00 lei, scris de/); assert.equal(await card.locator('.q-n').count(), 0, 'cantitatea se schimbă numai cu totalul la vedere'); if (POZE) await card.screenshot({ path: `${POZE}/avans-card${w}.png` });
    // Schimbarea: produse schimbate cu același total se întreabă o dată; totalul mai mare cere diferența.
    await card.locator('[data-cmd-schimba]').click(); assert.equal(await p.inputValue('[name=avans]'), '40'); await p.locator('.cmd-rand [data-c=cantitate]').last().fill('15'); await salveaza(); await zic('Verifică totalul'); await p.fill('[name=total]', '300'); await salveaza(); await zic('minim este 60,00 lei. Mai trebuie 20,00 lei'); await p.fill('[name=avans]', '60'); await salveaza(); await p.waitForFunction(() => /avans 60,00 lei/.test((document.querySelector('.cmd.acum') || {}).innerText || ''));
    // Repetată pe altă zi: avansul vechi nu trece la comanda nouă.
    await p.locator('.cmd.acum [data-cmd-copiaza]').click(); await p.waitForSelector('#cmdForm'); assert.equal(await p.inputValue('[name=avans]'), ''); assert.equal(await p.inputValue('[name=total]'), '300');
    assert.deepEqual(err, []); console.log(`  ${w}x${h}: bine`); await c.close();
  }));
  await b.close(); console.log('avansul la magazin: toate probele de ecran trecute');
})().catch(e => { console.error(e); process.exit(1); });
