// Bonurile de corecție în previzualizare: node tools/banc/test_validare_ecran.js (POZE=folder pentru capturi)
const { chromium } = require('/opt/node22/lib/node_modules/playwright'), fs = require('fs'), path = require('path'), assert = require('assert');
const H = fs.readFileSync(path.resolve(__dirname, '../../previzualizare/index.html'), 'utf8'), POZE = process.env.POZE, U = 'https://demo.test/';
(async () => {
  const b = await chromium.launch();
  await Promise.all([[1280, 860], [390, 844]].map(async ([w, h]) => {
    const c = await b.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 2, isMobile: w < 900, hasTouch: w < 900, locale: 'ro-RO' }), p = await c.newPage(), err = []; p.setDefaultTimeout(6000);
    p.on('pageerror', e => err.push(String(e.stack).slice(0, 300))); await c.route('**/*', r => r.request().url() === U ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: H }) : r.abort()); await p.goto(U);
    const poza = async n => { if (POZE) { await p.waitForTimeout(300); await p.screenshot({ path: `${POZE}/v${w}-${n}.png`, fullPage: true }); } }, corp = () => p.locator('#vlCorp').innerText(), are = r => p.waitForFunction(r => new RegExp(r).test((document.querySelector('#vlCorp') || {}).innerText || ''), r);
    const rol = async r => { await p.selectOption('#demoRol', r); await p.waitForFunction(r => ME.role_code === r, r); await p.waitForTimeout(500); }, dus = async h => { await p.evaluate(h => { location.hash = h; }, h); await p.waitForTimeout(400); };
    const bine = async () => { assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'iese în lateral'); assert.deepEqual(await p.evaluate(() => [...document.querySelectorAll('#vl :is(a, button, summary)')].filter(x => x.offsetParent && x.getBoundingClientRect().height < 47.5).map(x => x.textContent)), []); assert.doesNotMatch(await corp(), /undefined|null|NaN|\[object|\blei\b|marj|profit/i); };
    await p.waitForFunction(() => /Începe tura/.test((document.querySelector('#acCorp') || {}).textContent || ''));
    // Cine nu are drept nu vede pagina și nu primește date.
    for (const r of ['V', 'ADM', 'AE', 'RL', 'GD']) { if (r !== 'V') await rol(r); assert.equal(await p.evaluate(() => VL_ROL), null, r); await dus('#/validare'); assert.equal(await p.locator('#vl').count(), 0, r); assert.ok(await p.evaluate(async () => !!(await SB.rpc('verif_ecran', {})).error), r); await dus('#/acum'); }
    // Conducerea citește, fără butoane.
    await rol('GM'); await dus('#/validare'); await are('Transferuri'); assert.equal(await p.locator('#vl button').count(), 0); await bine();
    // Contabilitatea: din „Azi” se ajunge aici; un singur Done pe card.
    await rol('EC'); await dus('#/contabilitate?t=azi'); await p.click('#ct a[href="#/validare"]'); await are('Transferuri'); await bine(); await poza('1-lista');
    const card = id => p.locator(`[data-vl-bon="${id}"]`); assert.equal(await card(71).locator('.ac-btn').count(), 1); assert.match(await card(72).innerText(), /termen depășit/); assert.equal(await p.locator('[data-vl-bon]').first().getAttribute('data-vl-bon'), '72'); assert.equal(await card(73).locator('[data-vl=ramane]').count(), 0);
    await card(71).locator('[data-vl=gata]').click(); await are('Sursa arată încă la fel'); await bine(); await card(71).locator('[data-vl=gata]').click(); await p.waitForFunction(() => !document.querySelector('[data-vl-bon="71"]'));
    // „Diferența rămâne” cere motiv.
    await card(72).locator('[data-vl=ramane]').click(); const f = p.locator('.kt-cu .field').last(), s = p.getByRole('button', { name: 'Salvează' }); await s.click(); await p.waitForFunction(() => /Scrie de ce/.test(document.body.innerText)); await poza('2-motiv'); await f.fill('pierdere reală la numărat'); await s.click(); await p.waitForFunction(() => !document.querySelector('[data-vl-bon="72"]'));
    await p.click('[data-vl=platita]'); await p.getByRole('button', { name: 'Salvează' }).click(); await p.waitForFunction(() => !/F-222/.test(document.querySelector('#vlCorp').innerText));
    await p.click('[data-vl-d=su] summary'); await are('Statul de plată din SoftPro nu ajunge'); await p.click('[data-vl-d=st] summary'); await are('nu are centru de cost'); await bine(); await poza('3-surse');
    assert.deepEqual(err, []); await c.close();
  }));
  await b.close(); console.log('Bonurile de corecție, pe ecran: toate probele au trecut.');
})().catch(e => { console.error(e); process.exit(1); });
