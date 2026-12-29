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
    await scrie('Am scos 3 croissante cu unt de la vânzare, erau arse'); await p.waitForSelector('[data-mj=trimite]'); assert.match(await card(), /Scos de la vânzare · Centru/); assert.doesNotMatch(await card(), /Merge la/, 'rebutul nu merge la oameni'); assert.equal(await p.inputValue('[data-mj-nr]'), '3');
    assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'fără depășire'); await pleaca(); assert.match(await p.innerText('#mjFir'), /3 × Croissant unt/); assert.match(await p.innerText('#mjFir'), /În anexa la bonul de consum/);
    // La kilogram se întreabă greutatea; două produse, două rânduri; un rând se scoate; un produs fără cod se scrie de mână.
    await scrie('am scos 2 pâini albe și 3 croissante cu unt și 2 cu ciocolată, expirate'); assert.equal(await p.locator('.mj-l').count(), 3); assert.ok(await p.isDisabled('[data-mj=trimite]')); await p.fill('[data-mj-nr="0"]', '1,8'); assert.ok(await p.isEnabled('[data-mj=trimite]')); await p.click('[data-mj=scoate][data-v="2"]'); assert.equal(await p.locator('.mj-l').count(), 2);
    await p.click('[data-mj=plus]'); await p.fill('#mjProd', 'lapte'); await p.click('[data-mj=adauga]'); assert.ok(await p.isDisabled('[data-mj=trimite]')); await p.click('[data-mj=um]'); await p.fill('[data-mj-nr="2"]', '0,5'); assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'fără depășire'); await pleaca(); assert.match(await p.innerText('#mjFir'), /1,8 kg × Paine alba cu maia, 3 × Croissant unt, 0,5 kg × Lapte/);
    await scrie('am scos marfă expirată'); await p.fill('#mjProd', 'dan'); await p.click('[data-mj=adauga] >> nth=0'); await p.fill('[data-mj-nr="0"]', '1'); await pleaca(); let k = await p.locator('.mj-m.eu').count(); await p.click('.mj-m.eu >> nth=-1 >> [data-mj=retrage]'); await p.waitForFunction(k => document.querySelectorAll('.mj-m.eu').length === k - 1, k);
    // Neclar: întreabă; produsul spus pe jumătate se alege, nu se ghicește.
    await scrie('au venit niște cutii'); assert.match(await card(), /Ce fel de mesaj e\?/); assert.equal(await p.locator('[data-mj=trimite]').count(), 0); await p.click('[data-mj=inapoi]'); assert.equal(await p.inputValue('#mjText'), 'au venit niște cutii');
    await scrie('Mai am nevoie de 5 croissante la vitrină'); await p.waitForSelector('[data-mj=prod]'); assert.equal(await p.locator('[data-mj=trimite]').count(), 0); await p.click('[data-mj=prod] >> nth=0'); await p.waitForSelector('[data-mj=trimite]');
    // Corecția: „Altundeva”, apoi un coleg.
    await p.click('[data-mj=schimba]'); await p.click('[data-mj=fel][data-v=om]'); await p.click('[data-mj=om]:has-text("Responsabil Demo")'); await p.waitForSelector('[data-mj=trimite]'); assert.match(await card(), /Merge la Responsabil Demo/); await pleaca();
    // Retragerea.
    await scrie('Nu mai merge espressorul'); await pleaca(); const n = await p.locator('.mj-m.eu').count(); await p.click('.mj-m.eu >> nth=-1 >> [data-mj=retrage]'); await p.waitForFunction(k => document.querySelectorAll('.mj-m.eu').length === k - 1, n);
    // La cine a ajuns: pe Acum, cu Done; cine a scris vede că e rezolvat.
    await rol('RL'); assert.equal(await p.evaluate(() => AC.s.mesaje.mie.length), 1); await p.evaluate(() => { location.hash = '#/scrie'; }); await p.waitForSelector('.mj-gata'); await p.click('[data-mj=raspunde]'); await p.fill('#mjText', 'Vin acum'); await p.click('.mj-jos button'); await p.waitForSelector('[data-mj=trimite]'); assert.match(await card(), /Merge la Vânzare Demo/); await pleaca(); await p.click('.mj-gata >> nth=0'); await p.waitForFunction(() => !document.querySelector('.mj-gata'));
    await p.evaluate(() => { location.hash = '#/acum'; }); await rol('V'); await p.click('.ac-scrie'); await p.waitForSelector('.mj-m.lor'); assert.match(await p.innerText('#mjFir'), /Citit/); assert.match(await p.innerText('.mj-m.lor'), /Vin acum/);
    await p.evaluate(() => { location.hash = '#/acum'; }); await rol('GD'); await p.click('.ac-scrie'); await p.waitForSelector('.mj-gol', { state: 'attached' }); assert.equal(await p.locator('.mj-m').count(), 0, 'altcineva nu vede nimic');
    // Anexa: toate rândurile pe loc, total pe produs, pe bon cu un număr; se dă înapoi.
    await p.evaluate(() => { location.hash = '#/rebut'; }); await p.waitForSelector('.rb-p'); assert.match(await p.innerText('.rb-p:has-text("Croissant unt")'), /901[\s\S]*6 buc/); assert.match(await p.innerText('.rb-p:has-text("Lapte")'), /fără cod[\s\S]*0,5 kg/); assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'fără depășire');
    await p.evaluate(() => { window.print = () => { window.TIP = document.getElementById('rbTipar').innerText; }; }); await p.click('[data-rb=tipar]'); assert.match(await p.evaluate(() => window.TIP), /Anexă la bonul de consum[\s\S]*Total CROISSANT UNT 65gr/); await p.waitForFunction(() => !document.body.classList.contains('rb-tipar'));
    await p.fill('.rb-bon input', '5002'); await p.click('.rb-bon button'); await p.waitForSelector('.rb-vechi'); assert.equal(await p.locator('.rb-bon').count(), 0); await p.click('.rb-vechi > summary'); await p.click('[data-rb=inapoi]'); await p.waitForSelector('.rb-bon');
    assert.deepEqual(err, []); console.log(`  ${width}x${height}: bine`); await c.close();
  }));
  await b.close(); console.log('mesaje, ecranul: toate probele trecute');
})().catch(e => { console.error('PICAT:', e.message.slice(0, 600)); process.exit(1); });
