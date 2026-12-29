// Proba ecranului „Scrie un mesaj”, pe previzualizare (date inventate): node tools/banc/test_mesaje_ecran.js
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), assert = require('assert');
const H = fs.readFileSync(path.join(__dirname, '../../previzualizare/index.html'), 'utf8');
(async () => {
  const b = await chromium.launch();
  await Promise.all([[360, 640], [390, 844], [1280, 800]].map(async ([width, height]) => {
    const c = await b.newContext({ viewport: { width, height }, hasTouch: true }), err = []; await c.route('**/*', r => r.request().url() === 'http://demo.test/' ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: H }) : r.abort());
    const p = await c.newPage(); p.setDefaultTimeout(8000); p.on('pageerror', e => err.push(e.message));
    const rol = async r => { await p.selectOption('#demoRol', r); await p.waitForFunction(() => location.hash === '#/acum' && AC && AC.s && document.querySelector('#acCorp .ac-card')); }, card = () => p.innerText('#mjCard'), scrie = async t => { await p.fill('#mjText', t); await p.click('.mj-jos button'); await p.waitForSelector('#mjCard .mj-card'); };
    const pleaca = async () => { await p.waitForSelector('[data-mj=trimite]:not([disabled])'); await p.click('[data-mj=trimite]'); await p.waitForFunction(() => !document.querySelector('.mj-card')); };
    await p.goto('http://demo.test/'); await rol('V'); assert.doesNotMatch(await p.innerText('#acum'), /Sfatul zilei|Regulile noastre/); await p.click('.ac-scrie'); await p.waitForSelector('.mj-gol', { state: 'attached' });
    // Clar: fel, cantitate, destinatari, o apăsare.
    await scrie('Am scos 3 croissante cu unt de la vânzare, erau arse'); await p.waitForSelector('[data-mj=trimite]'); assert.match(await card(), /Scos de la vânzare · Centru/); assert.match(await card(), /Merge la Coordonator producție Demo și Responsabil Demo|Merge la Responsabil Demo și Coordonator producție Demo/); assert.equal(await p.inputValue('[data-mj-nr]'), '3');
    assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'fără depășire'); await pleaca(); assert.match(await p.innerText('#mjFir'), /3 × Croissant cu unt/);
    // Neclar: întreabă; produsul spus pe jumătate se alege, nu se ghicește.
    await scrie('au venit niște cutii'); assert.match(await card(), /Ce fel de mesaj e\?/); assert.equal(await p.locator('[data-mj=trimite]').count(), 0); await p.click('[data-mj=inapoi]'); assert.equal(await p.inputValue('#mjText'), 'au venit niște cutii');
    await scrie('Mai am nevoie de 5 croissante la vitrină'); await p.waitForSelector('[data-mj=prod]'); assert.equal(await p.locator('[data-mj=trimite]').count(), 0); await p.click('[data-mj=prod] >> nth=0'); await p.waitForSelector('[data-mj=trimite]');
    // Corecția: „Altundeva”, apoi un coleg.
    await p.click('[data-mj=schimba]'); await p.click('[data-mj=fel][data-v=om]'); await p.click('[data-mj=om]:has-text("Responsabil Demo")'); await p.waitForSelector('[data-mj=trimite]'); assert.match(await card(), /Merge la Responsabil Demo/); await pleaca();
    // Retragerea.
    await scrie('Nu mai merge espressorul'); await pleaca(); const n = await p.locator('.mj-m.eu').count(); await p.click('.mj-m.eu >> nth=-1 >> [data-mj=retrage]'); await p.waitForFunction(k => document.querySelectorAll('.mj-m.eu').length === k - 1, n);
    // La cine a ajuns: pe Acum, cu Done; cine a scris vede că e rezolvat.
    await rol('RL'); assert.equal(await p.evaluate(() => AC.s.mesaje.mie.length), 2); await p.evaluate(() => { location.hash = '#/scrie'; }); await p.waitForSelector('.mj-gata'); await p.click('.mj-gata >> nth=0'); await p.waitForFunction(() => document.querySelectorAll('.mj-gata').length === 1);
    await p.click('[data-mj=raspunde]'); await p.fill('#mjText', 'Vin acum'); await p.click('.mj-jos button'); await p.waitForSelector('[data-mj=trimite]'); assert.match(await card(), /Merge la Vânzare Demo/); await pleaca();
    await p.evaluate(() => { location.hash = '#/acum'; }); await rol('V'); await p.click('.ac-scrie'); await p.waitForSelector('.mj-m.lor'); assert.match(await p.innerText('#mjFir'), /Rezolvat de Responsabil/); assert.match(await p.innerText('.mj-m.lor'), /Vin acum/);
    await p.evaluate(() => { location.hash = '#/acum'; }); await rol('GD'); await p.click('.ac-scrie'); await p.waitForSelector('.mj-gol', { state: 'attached' }); assert.equal(await p.locator('.mj-m').count(), 0, 'altcineva nu vede nimic');
    assert.deepEqual(err, []); console.log(`  ${width}x${height}: bine`); await c.close();
  }));
  await b.close(); console.log('mesaje, ecranul: toate probele trecute');
})().catch(e => { console.error('PICAT:', e.message.slice(0, 600)); process.exit(1); });
