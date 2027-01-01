// Ecranul fabricii în previzualizare, pe telefon, tabletă și calculator: node tools/banc/test_fabrica_ecran.js (POZE=folder pentru capturi)
const { chromium } = require('/opt/node22/lib/node_modules/playwright'), fs = require('fs'), path = require('path'), assert = require('assert');
const H = fs.readFileSync(path.resolve(__dirname, '../../previzualizare/index.html'), 'utf8'), POZE = process.env.POZE;
(async () => {
  const b = await chromium.launch(), rez = await Promise.allSettled([[360, 740], [375, 667], [390, 844], [820, 1180], [1360, 900]].map(async ([w, h]) => {
    const c = await b.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: POZE ? 2 : 1, isMobile: w < 1000, hasTouch: w < 1000, locale: 'ro-RO' }), p = await c.newPage(), err = []; p.setDefaultTimeout(6000);
    p.on('pageerror', e => err.push(String(e.stack).slice(0, 300))); p.on('console', m => { if (m.type() === 'error' && !/Fabrica, salvare/.test(m.text())) err.push(m.text().slice(0, 300)); });
    await c.route('**/*', r => r.request().url() === 'http://demo.test/' ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: H }) : r.abort()); await p.goto('http://demo.test/');
    const corp = () => p.locator('#fbCorp').innerText(), poza = async n => { if (POZE) { await p.waitForTimeout(500); await p.screenshot({ path: `${POZE}/f${w}-${n}.png`, fullPage: true }); } };
    const vede = (re, da = true) => p.waitForFunction(([s, d]) => new RegExp(s).test((document.querySelector('#fbCorp') || {}).innerText || '') === d, [re, da]), linistit = () => p.waitForFunction(() => FB && FB.d && !FB.coada.length && !FB.merge);
    const bine = async () => { assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'pagina iese în lateral'); assert.deepEqual(await p.evaluate(() => [...document.querySelectorAll('#fb button, #fb input:not([type=checkbox]), #fb select, #fb a')].filter(x => x.offsetHeight && x.offsetHeight < 48).map(x => x.outerHTML.slice(0, 90))), [], 'zone prea mici'); };
    const rol = async (r, ok = true) => { await p.selectOption('#demoRol', r); await p.waitForFunction(ok => !!ME && !!FB_AM === ok, ok); await p.waitForTimeout(300); }, tab = async t => { if (await p.locator('.fb-taburi').count()) await p.click(`.fb-taburi [data-v=${t}]`); }, rand = t => p.locator('.fb-r', { hasText: new RegExp(t) }).first(), deschide = async t => { const r = rand(t); if (!/\bon\b/.test(await r.getAttribute('class'))) await r.locator('[data-fb-r]').click(); await p.waitForTimeout(80); };
    const du = async () => { await p.evaluate(() => { location.hash = '#/fabrica'; }); await p.waitForSelector('#fbCorp .fb-bloc'); };
    // Cine nu are drept nu vede nici legătura, nici pagina.
    await p.waitForFunction(() => typeof ME !== 'undefined' && !!ME); await rol('RL', false); await p.evaluate(() => { location.hash = '#/fabrica'; }); await p.waitForTimeout(250); assert.equal(await p.locator('#fbCorp').count(), 0);
    // Șeful secției. Pe „Acum”, fișa lui are întâietate, iar secția e un rând în aceeași căsuță; pasul spre secție se probează în test_fabrica.js.
    await rol('SP'); await p.evaluate(() => { location.hash = '#/acum'; }); await p.waitForSelector('#acFab a'); await poza('0-acum');
    // Când nu mai e nimic înainte, secția e chiar cardul: se deschide, nu lasă „Acum” pe „Se încarcă…”.
    await p.evaluate(() => { AC.fortat = pasiiZilei(acCtx(AC.s)).find(x => x.id.startsWith('fab:')).id; acDeseneaza(); }); assert.match(await p.locator('#acCorp').innerText(), /Brutărie[\s\S]*Deschide/); assert.equal(await p.getAttribute('#acCorp a.ac-btn', 'href'), '#/fabrica'); await poza('0-acum-card');
    const lat = w >= 1100; await p.click('#acCorp a.ac-btn'); await p.waitForSelector('#fbCorp .fb-bloc'); await bine(); await poza('1-azi');
    assert.equal(await p.locator('.fb-taburi').count(), lat ? 0 : 1); assert.equal(await p.locator('#fbCorp [data-fb=done]').count(), 1, 'un singur Done');
    assert.doesNotMatch(await p.locator('#fb').innerText(), /\blei\b|marj|salar|profit/i);
    // O apăsare: gata; „Anulează” o aduce înapoi.
    assert.match(await p.locator('.fb-r.on').innerText(), /Cuptor/); await p.click('.fb-r.on [data-fb=done]'); await p.waitForFunction(() => /Pâine cu maia/.test((document.querySelector('.fb-r.on') || {}).innerText || '')); assert.match(await rand('Cuptor').innerText(), /Șef brutărie Demo, 04:2/); await linistit();
    await p.click('#toast button:has-text("Anulează")'); await p.waitForFunction(() => /Cuptor/.test((document.querySelector('.fb-r.on') || {}).innerText || '')); await linistit();
    // Bifa colegului se vede cu numele lui.
    assert.match(await rand('Aluaturi').innerText(), /Brutar Demo, 01:50/);
    // Stocul: sub minim, apoi peste.
    await tab('stoc'); assert.match(await corp(), /sub minimul de 8 kg/); assert.match(await corp(), /minim de stabilit/); await deschide('Aluat de baghetă'); await vede('Se ține cel mult o zi.'); await bine(); await poza('2-stoc'); await p.fill('.fb-r.on [name=cat]', '9,5'); await p.click('.fb-r.on [data-fb=done]'); await vede('9,5 kg'); await vede('sub minimul de 8', false); await linistit();
    // Planul: propune restul, se adună, se scoate.
    await tab('plan'); await deschide('Baghetă'); assert.equal(await p.inputValue('.fb-r.on [name=cat]'), '14'); await bine(); await poza('3-plan'); await p.fill('.fb-r.on [name=cat]', '4'); await p.click('.fb-r.on [data-fb=done]'); await vede('14 din 24'); await linistit(); await p.click('#toast button:has-text("Anulează")'); await vede('10 din 24'); await linistit();
    // Rebutul: motivul trimite.
    await tab('rebut'); if (!lat) { await deschide('Chiflă'); await bine(); await p.click('.fb-r.on [data-fb=mai]'); await p.waitForSelector('.fb-r.on [data-v=ars]'); assert.equal(await p.locator('.fb-r.on [name=cat]').count(), 0, 'un singur lucru pe ecran'); await bine(); await poza('4-rebut'); await p.click('.fb-r.on [data-fb=inapoi]'); await p.waitForSelector('.fb-r.on [name=cat]'); await p.click('.fb-r.on [data-fb=mai]'); await p.click('.fb-r.on [data-v=ars]'); await vede('azi 1 buc ars'); await linistit(); await deschide('Chiflă'); await p.click('.fb-r.on [data-fb=rebut_inapoi]'); await vede('azi 1 buc ars', false); await linistit(); }
    // Predarea: fără bon nu pleacă; un bon folosit revine cu motivul.
    await tab('predare'); await deschide('Magazin Centru'); await p.click('.fb-r.on [data-fb=done]'); assert.match(await p.locator('#toast').innerText(), /Fără bon/); await bine(); await p.fill('.fb-r.on [name=bon]', '4123'); await poza('5-predare'); await p.click('.fb-r.on [data-fb=done]'); await vede('bon 4123, așteaptă șoferul'); await linistit();
    await deschide('Un client'); await p.click('.fb-r.on [data-fb=mai]'); assert.match(await p.locator('#toast').innerText(), /numele de pe bon/); await p.fill('.fb-r.on [name=dest]', 'Client Demo'); await p.click('.fb-r.on [data-fb=mai]'); await p.waitForSelector('.fb-r.on [name=bon]'); assert.equal(await p.locator('.fb-r.on [name=dest]').count(), 0); await bine(); await p.fill('.fb-r.on [name=bon]', '4123'); await p.click('.fb-r.on [data-fb=done]'); await p.waitForFunction(() => /deja predat/.test(document.querySelector('#toast').innerText)); await vede('Client Demo', false); await linistit();
    // Semnal slab: rândul revine și se poate relua.
    await p.selectOption('#demoRol', 'slab'); await tab('azi'); await p.waitForTimeout(400); await p.click('.fb-r.on [data-fb=done]'); await p.waitForFunction(() => FB.coada.length === 1); await p.waitForFunction(() => /Reîncearcă/.test(document.querySelector('#toast').innerText)); await p.waitForFunction(() => /Cuptor/.test((document.querySelector('.fb-r.on') || {}).innerText || ''));
    await p.click('#toast button:has-text("Reîncearcă")'); await p.waitForFunction(() => FB.coada.length === 1); await p.waitForFunction(() => !FB.coada.length && /Reîncearcă/.test(document.querySelector('#toast').innerText)); await p.selectOption('#demoRol', 'slab'); await p.waitForTimeout(600); await p.click('.fb-r.on [data-fb=done]'); await p.waitForFunction(() => FB.d.sarcini.find(s => s.titlu === 'Cuptor').gata_la); await linistit(); await vede('Cuptor\\s+Șef brutărie Demo, 04:'); await bine();
    // Tableta comună: Done cu numele omului.
    if (w === 820) { await p.check('[data-fb-tableta]'); await p.waitForSelector('text=Done, Ajutor'); assert.equal(await p.locator('.fb-r.on [data-fb=done]').count(), 3); await bine(); await poza('6-tableta'); await p.click('text=Done, Ajutor'); await p.waitForFunction(() => /Ajutor Demo, 04:2/.test(document.querySelector('#fbCorp').innerText)); await linistit(); await tab('rebut'); await deschide('Chiflă'); await p.click('.fb-r.on [data-fb=mai]'); await p.click('.fb-r.on [data-v=rupt]'); await p.click('.fb-r.on >> text=Done, Brutar'); await vede('azi 1 buc rupt'); await linistit(); }
    // Șeful vede numai secția lui: fără comutator, iar o adresă scrisă de mână nu o deschide pe cealaltă.
    assert.equal(await p.locator('#fbSus [data-fb=sectie]').count(), 0);
    // Conducerea vede, nu apasă.
    await rol('GM'); await du(); await p.waitForFunction(() => /Aluaturi/.test(document.querySelector('#fbCorp').innerText)); assert.equal(await p.locator('#fbCorp [data-fb=done]').count(), 0); await bine(); await poza('8-conducere');
    // A doua secție, la conducere: programul spune ce nu se potrivește cu orarul.
    await p.click('#fbSus [data-v=patiserie]'); await p.waitForFunction(() => FB && FB.d && FB.sectie === 'patiserie' && /Babka/.test(document.querySelector('#fbCorp').innerText)); await bine(); if (lat) { assert.match(await corp(), /în orar 10:00–18:00/); await poza('7-patiserie'); }
    assert.deepEqual(err, []); await c.close(); return w;
  }));
  await b.close(); rez.forEach((r, i) => { if (r.status === 'rejected') { process.exitCode = 1; console.error('PICAT', [360, 375, 390, 820, 1360][i], String(r.reason.stack).slice(0, 900)); } }); console.log(`Ecranul fabricii: ${rez.filter(r => r.status === 'fulfilled').length} din ${rez.length} ecrane trecute.`);
})();
