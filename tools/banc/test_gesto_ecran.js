// „Cifre” din Gesto, notele zilei și Academia, la conducere, în previzualizare: node tools/banc/test_gesto_ecran.js (POZE=folder)
const { chromium } = require('/opt/node22/lib/node_modules/playwright'), fs = require('fs'), path = require('path'), assert = require('assert');
const H = fs.readFileSync(path.resolve(__dirname, '../../previzualizare/index.html'), 'utf8'), POZE = process.env.POZE;
(async () => {
  const b = await chromium.launch();
  await Promise.all([[1280, 860], [390, 844], [360, 640]].map(async ([w, h]) => {
    const c = await b.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 2, isMobile: w < 900, hasTouch: w < 900, locale: 'ro-RO' }), p = await c.newPage(), err = []; p.setDefaultTimeout(6000);
    p.on('pageerror', e => err.push(String(e.stack).slice(0, 300))); p.on('console', m => { if (m.type() === 'error' && !/proba/.test(m.text())) err.push(m.text().slice(0, 300)); });
    await c.route('**/*', r => r.request().url() === 'http://demo.test/' ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: H }) : r.abort()); await p.goto('http://demo.test/');
    const poza = async n => { if (POZE) { await p.waitForTimeout(350); await p.screenshot({ path: `${POZE}/c${w}-${n}.png`, fullPage: true }); } }, dus = h => p.evaluate(h => { location.hash = h; }, h), text = s => p.locator(s).innerText();
    const bine = async s => { assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'pagina iese în lateral'); assert.deepEqual(await p.evaluate(s => [...document.querySelectorAll(`${s} :is(button:not(.gs-b), a, select, summary)`)].filter(x => x.offsetParent && x.getBoundingClientRect().height < 47).map(x => x.outerHTML.slice(0, 80)), s), [], 'zone de atins mici'); assert.doesNotMatch(await text(s), /undefined|null|NaN/); };
    // Ceilalți nu au paginile; intrarea vânzătorului în Academie se scrie o singură dată, fără nimic pe ecran.
    await p.waitForFunction(() => /Începe tura/.test((document.querySelector('#acCorp') || {}).textContent || ''));
    await dus('#/cursuri'); await p.waitForFunction(() => (window.__academie || []).length === 1); await dus('#/acum'); await dus('#/cursuri'); await p.waitForTimeout(200); assert.deepEqual(await p.evaluate(() => window.__academie), [null]);
    for (const r of ['AE', 'RL', 'EC']) { await p.selectOption('#demoRol', r); await p.waitForTimeout(500); for (const x of ['#/note', '#/academia-azi', '#/tablou?cifre=1']) { await dus(x); await p.waitForTimeout(120); assert.equal(await p.locator('#gsCorp, #ntLista, #azLista').count(), 0, `${r} nu are ${x}`); } }
    // „Acum”: o notă necitită, întreagă, un buton; apoi următoarea.
    await p.selectOption('#demoRol', 'GM'); await p.waitForFunction(() => CF_DREPT === 'complet'); await p.waitForTimeout(300); await dus('#/acum'); await p.waitForSelector('.nt-card');
    assert.match(await text('.nt-card'), /Magazin Centru/); assert.match(await text('#ntAcum'), /Încă 2 note necitite/); assert.match(await text('#azAcum'), /2 oameni, 1 lecție terminată, 1 test/); await bine('.ac.cd'); await poza('1-acum');
    await p.evaluate(() => { window.__c = SB.rpc; SB.rpc = (n, a) => n === 'nota_citita' ? Promise.resolve({ data: null, error: { message: 'proba' } }) : window.__c.call(SB, n, a); }); await p.click('[data-nt-citit]'); await p.waitForSelector('.nt-card .ac-atent'); assert.match(await text('.nt-card'), /Magazin Centru[\s\S]*Încă nu s-a salvat/); await p.evaluate(() => { SB.rpc = window.__c; });
    await p.waitForTimeout(550); await p.click('[data-nt-citit]'); await p.click('[data-nt-citit]'); await p.waitForTimeout(100); assert.match(await text('.nt-card'), /Magazin Parc/); assert.match(await text('#ntAcum'), /Încă o notă necitită/);
    await dus('#/note'); await p.waitForSelector('.nt-rand'); assert.equal(await p.locator('.nt-rand').count(), 4); assert.equal(await p.locator('[data-nt-k]').count(), 2); await bine('#ntLista'); await poza('2-note'); await p.locator('[data-nt-k]').first().click(); assert.equal(await p.locator('[data-nt-k]').count(), 1);
    // Academia: 7 zile; ce nu se înregistra se spune.
    await dus('#/academia-azi'); await p.waitForSelector('.az-zi'); const az = await text('#azLista'); assert.match(az, /9 din 10, trecut/); assert.match(az, /6 din 10, de reluat/); assert.match(az, /se înregistrează din/); assert.equal(await p.locator('.az-zi').count(), 4); await bine('#azLista'); await poza('3-academia');
    // „Cifre”.
    await dus('#/tablou?cifre=1'); await p.waitForSelector('.gs-zi'); const t = await text('#gsCorp');
    assert.match(t, /3\.638 lei/); assert.match(t, /Citit la 12:45 · 2 din 3 magazine/); assert.match(t, /Magazin Gară\s+nu știm/); assert.match(t, /Cel mai mult se vinde între 10 și 13\./); assert.match(t, /Croissant cu unt/); assert.doesNotMatch(t, /\b0 lei|În tură|Lipsesc|Semnal/); await bine('#gsCorp'); await poza('4-cifre');
    await p.click('[data-gs-ore=perioada]'); assert.match(await text('#gsCorp'), /între 10 și 12 și între 16 și 17/); await p.locator('.gs-bare.ore .gs-b').nth(2).click(); assert.match(await text('.gs-card:has(.gs-fel)'), /10–11: 33\.880 lei/); await p.locator('.gs-dif summary').click(); assert.match(await text('.gs-dif'), /scris 3\.280 lei, 62 bonuri/);
    await p.click('[data-gs-loc=gara]'); assert.match(await text('.gs-azi'), /Nu știm încă/); await p.click('[data-gs-ore=azi]'); assert.match(await text('.gs-card:has(.gs-fel)'), /Nu știm încă/); await p.selectOption('#gsLoc', 'parc'); assert.match(await text('#gsCorp'), /închis/); await bine('#gsCorp'); await poza('5-magazin');
    await p.evaluate(() => { SB.rpc = (n, a) => n === 'cifre_gesto' ? Promise.resolve({ data: null, error: { message: 'proba' } }) : window.__c.call(SB, n, a); return gsIncarca(); }); assert.match(await text('#gsCorp'), /Fără legătură acum/); await p.evaluate(() => { GS = null; return gsIncarca(); }); assert.match(await text('#gsCorp'), /nu s-au putut încărca/); await p.evaluate(() => { SB.rpc = window.__c; }); await p.click('[data-gs-reia]'); await p.waitForSelector('.gs-zi');
    assert.deepEqual(err, []); console.log(`  ${w}x${h}: bine`); await c.close();
  }));
  await b.close(); console.log('cifre, note, academie: toate probele de ecran trecute');
})().catch(e => { console.error(e); process.exit(1); });
