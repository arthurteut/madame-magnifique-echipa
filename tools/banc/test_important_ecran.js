// Mesajul important, în previzualizare: node tools/banc/test_important_ecran.js (POZE=folder pentru capturi)
const { chromium } = require('/opt/node22/lib/node_modules/playwright'), fs = require('fs'), path = require('path'), assert = require('assert');
const H = fs.readFileSync(process.env.HTML || path.resolve(__dirname, '../../previzualizare/index.html'), 'utf8'), POZE = process.env.POZE, U = 'https://demo.test/';
(async () => {
  const b = await chromium.launch();
  await Promise.all([[1280, 860], [390, 844], [320, 568]].map(async ([w, h]) => {
    const c = await b.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 2, isMobile: w < 900, hasTouch: w < 900, locale: 'ro-RO' }), p = await c.newPage(), err = []; p.setDefaultTimeout(6000);
    p.on('pageerror', e => err.push(String(e.stack).slice(0, 300))); p.on('console', m => { if (m.type() === 'error' && !/Mesajul important:/.test(m.text())) err.push(m.text().slice(0, 300)); }); p.on('dialog', d => d.accept());
    await c.route('**/*', r => r.request().url() === U ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: H }) : r.abort()); await p.goto(U);
    const poza = async (n, full) => { if (POZE) { await p.evaluate(() => scrollTo(0, 0)); await p.waitForTimeout(300); await p.screenshot({ path: `${POZE}/mi${w}-${n}.png`, fullPage: !!full }); } }, card = p.locator('#miAcum .mi-card');
    const rol = async r => { await p.selectOption('#demoRol', r); await p.waitForFunction(r => ME.role_code === r, r); await p.waitForTimeout(700); }, mergi = async h => { await p.evaluate(h => { location.hash = h; }, h); await p.waitForTimeout(400); };
    const bine = async () => { assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'iese în lateral'); assert.deepEqual(await p.evaluate(() => [...document.querySelectorAll('#miAcum :is(button, summary), .frm .mi-bifa, #miAlesi label')].filter(x => x.offsetParent && x.getBoundingClientRect().height < 47.5).map(x => x.outerHTML.slice(0, 80))), [], 'zone sub 48'); };
    // Roșu și primul pe pagină; pașii la o apăsare; rămâne la schimbarea paginii.
    await card.waitFor(); await bine(); await poza('1-vanzator'); assert.equal(await card.evaluate(x => getComputedStyle(x).backgroundColor), 'rgb(179, 38, 30)'); assert.ok(await p.evaluate(() => document.querySelector('#miAcum').getBoundingClientRect().bottom <= document.querySelector('#acum .ac').getBoundingClientRect().bottom && document.querySelector('.mi-card').getBoundingClientRect().top < document.querySelector('.ac-card').getBoundingClientRect().top), 'deasupra pasului');
    assert.equal(await card.locator('details div').isVisible(), false); await card.locator('summary').click(); assert.ok(await card.locator('details div').isVisible()); await p.evaluate(() => miIncarca()); await p.waitForTimeout(300); assert.ok(await card.locator('details div').isVisible(), 'pașii rămân deschiși la reîncărcare'); await bine(); await poza('2-pasi', true);
    await mergi('#/calendar'); assert.equal(await card.count(), 0); await mergi('#/acum'); await card.waitFor();
    // Semnal slab: revine, cu motivul. Apoi se salvează și nu mai apare.
    await p.selectOption('#demoRol', 'slab'); await card.locator('button').click(); assert.equal(await card.count(), 0, 'dispare pe loc'); await p.waitForFunction(() => /Încă nu s-a salvat/.test((document.querySelector('.mi-card') || {}).innerText || '')); await bine(); await p.selectOption('#demoRol', 'slab');
    await card.locator('button').click(); await p.waitForTimeout(500); assert.equal(await card.count(), 0); await mergi('#/calendar'); await mergi('#/acum'); await p.waitForTimeout(400); assert.equal(await card.count(), 0, 'nu revine după confirmare');
    // Cine nu îl primește nu vede nimic; responsabilul îl are pe al lui.
    for (const r of ['AE', 'EC', 'LOG', 'PPT']) { await rol(r); assert.equal(await p.locator('#miAcum').innerText().catch(() => ''), '', r); } await rol('RL'); await card.waitFor(); await poza('3-responsabil');
    // Conducerea: cine a confirmat și cine nu; trimite unul nou, la oameni și roluri alese.
    await rol('GM'); await p.locator('.mi-cine').waitFor(); assert.match(await p.locator('.mi-cine summary').innerText(), /au confirmat 2 din 3/); await p.locator('.mi-cine summary').click(); assert.match(await p.locator('.mi-cine').innerText(), /Încă nu:\s+Responsabil Demo[\s\S]*Au confirmat:[\s\S]*Vânzare Demo/); await bine(); await poza('4-conducere');
    await mergi('#/mesaje'); await p.click('[data-form=anunt]'); await p.selectOption('[name=space_id]', 'alesi'); await p.locator('[name=mi_om]').first().waitFor(); await p.check('[name=mi_rol][value=LOG]'); await p.check('[name=mi_om][value$="00001"]'); await p.check('[name=important]'); assert.match(await p.locator('#miCati').innerText(), /Îl primesc: .*(Vânzare Demo|Șofer Demo).*(Vânzare Demo|Șofer Demo)/); await bine(); await poza('5-formular', true);
    await p.fill('[name=title]', 'Mâine deschidem la opt'); await p.fill('[name=pasi]', '1. Un pas'); await p.click('[data-trimite=anunt] [type=submit]'); await p.waitForFunction(() => /Mâine deschidem la opt/.test(document.querySelector('#mesajeBody').innerText)); await bine(); await poza('6-mesaje', true);
    await mergi('#/acum'); await rol('LOG'); await card.waitFor(); assert.match(await card.innerText(), /Mâine deschidem/); await bine(); await poza('7-sofer'); await rol('PPT'); assert.equal(await card.count(), 0); await rol('V'); await card.waitFor(); await card.locator('button').click(); await p.waitForTimeout(400);
    await rol('GM'); await p.waitForTimeout(300); assert.match(await p.locator('.mi-cine summary').first().innerText(), /Mâine[\s\S]*1 din 2/);
    assert.deepEqual(err, []); console.log(`  ${w}x${h}: bine`); await c.close();
  }));
  await b.close(); console.log('mesajul important: toate probele trecute');
})().catch(e => { console.error(e); process.exit(1); });
