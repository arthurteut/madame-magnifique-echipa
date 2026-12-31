// Comanda magazinului în previzualizare: node tools/banc/test_recom_ecran.js (POZE=folder pentru capturi)
const { chromium } = require('/opt/node22/lib/node_modules/playwright'), fs = require('fs'), path = require('path'), assert = require('assert');
const H = fs.readFileSync(path.resolve(__dirname, '../../previzualizare/index.html'), 'utf8'), POZE = process.env.POZE;
(async () => {
  const b = await chromium.launch();
  await Promise.all([[1280, 860], [390, 844], [320, 568]].map(async ([w, h]) => {
    const c = await b.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 2, isMobile: w < 900, hasTouch: w < 900, locale: 'ro-RO' }), p = await c.newPage(), err = []; p.setDefaultTimeout(6000);
    p.on('pageerror', e => err.push(String(e.stack).slice(0, 300))); p.on('console', m => { if (m.type() === 'error' && !/Comanda magazinului:/.test(m.text())) err.push(m.text().slice(0, 300)); });
    await c.route('**/*', r => r.request().url() === 'http://demo.test/' ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: H }) : r.abort()); await p.goto('http://demo.test/');
    const poza = async n => { if (POZE) { await p.waitForTimeout(350); await p.screenshot({ path: `${POZE}/c${w}-${n}.png`, fullPage: true }); } }, dus = h => p.evaluate(h => { location.hash = h; }, h), corp = () => p.locator('#rcCorp').innerText(), rand = id => p.locator(`details[data-rc="${id}"]`), are = t => p.waitForFunction(t => new RegExp(t).test(document.querySelector('#rcCorp').innerText), t);
    const bine = async () => { assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'pagina iese în lateral'); assert.deepEqual(await p.evaluate(() => [...document.querySelectorAll('.rc summary, .rc a, .rc button, .rc input:not([type=radio]), .rc select')].filter(x => x.offsetParent && x.getBoundingClientRect().height < 47.5).map(x => x.outerHTML.slice(0, 60))), [], 'zone de atins prea mici'); assert.doesNotMatch(await p.locator('#rc').innerText(), /undefined|null|NaN|de_stabilit/); assert.ok(await p.locator('#rc .ac-btn:visible').count() <= 2); };
    const forma = async (id, ce, v) => { if (!await rand(id).evaluate(x => x.open)) await rand(id).locator('summary').first().click(); await rand(id).locator(`[data-rc-ce=${ce}]`).click(); for (const k in v) await p.fill(`[data-rc-forma] [name=${k}]`, v[k]); };
    await p.waitForFunction(() => /Începe tura/.test((document.querySelector('#acCorp') || {}).textContent || '')); await dus('#/recomandari'); await p.waitForTimeout(250); assert.equal(await p.locator('#rc').count(), 0, 'V nu are ecranul');
    // Din Agendă: secțiile pornite, iar sarcina „Comanda de prăjituri” duce aici.
    await dus('#/acum'); await p.selectOption('#demoRol', 'RL'); await p.waitForFunction(() => AGENDA_AM && rcVede()); await p.waitForTimeout(400); await dus('#/agenda'); await p.waitForSelector('.rc-duce'); await poza('0-agenda'); assert.match(await p.evaluate(() => rcSarcina({ fel: 'comanda_prajituri' }, 'centru')), /sectie=cofetarie/); await p.click('.rc-duce');
    // Întâi stocul. Nimic scris nu se salvează, iar o literă nu devine 0.
    await p.waitForSelector('[data-rc-stoc]'); await bine(); await poza('1-stoc'); await p.click('[data-rc-salveaza-stoc]'); assert.match(await corp(), /Scrie stocul măcar la un produs/); await p.fill('[data-st="901"]', 'x'); await p.click('[data-rc-salveaza-stoc]'); assert.match(await corp(), /scrie numai cifre/);
    for (const [id, s] of [[901, '2'], [902, '0'], [904, '1']]) { await p.fill(`[data-st="${id}"]`, s); await p.fill(`[data-tr="${id}"]`, '0'); }
    // Semnal slab: ce a scris omul rămâne.
    await p.evaluate(() => { window.__c = SB.rpc; SB.rpc = (n, a) => n === 'recomandari_completeaza' ? Promise.resolve({ data: null, error: { message: 'Failed to fetch' } }) : window.__c.call(SB, n, a); }); await p.click('[data-rc-salveaza-stoc]'); await are('semnalul e slab'); assert.equal(await p.inputValue('[data-st="901"]'), '2'); await p.evaluate(() => { SB.rpc = window.__c; });
    await p.click('[data-rc-salveaza-stoc]'); await p.waitForSelector('[data-rc-toate]'); assert.match(await corp(), /Aprobă 2 produse/); assert.match(await corp(), /Scrie stocul la un produs/); assert.match(await rand(901).innerText(), /minim în vitrină 12\s*\n?\s*10/); assert.match(await rand(903).innerText(), /de stabilit/); await bine(); await poza('2-hotaraste');
    // Buffer cu motiv; fără motiv nu pleacă.
    await forma(902, 'buffer', { cantitate: '3' }); await p.click('.rc-fel label:nth-child(2)'); await p.click('[data-rc-trimite]'); assert.match(await rand(902).innerText(), /Scrie motivul/); assert.equal(await p.inputValue('[data-rc-forma] [name=cantitate]'), '3'); await poza('3-buffer'); await p.fill('[name=motiv]', 'eveniment <img src=x onerror="window.__rau=1">'); await p.click('[data-rc-trimite]'); await p.waitForFunction(() => /buffer 3/.test(document.querySelector('details[data-rc="902"]').innerText)); assert.match(await rand(902).locator('.rc-nr').innerText(), /^9$/); await bine();
    // Produs fără prognoză: numai cantitatea scrisă de RL.
    await forma(904, 'modificat', { cantitate: '6', motiv: 'produs nou' }); await p.click('[data-rc-trimite]'); await p.waitForFunction(() => /6/.test(document.querySelector('details[data-rc="904"] .rc-nr').innerText));
    await p.click('[data-rc-toate]'); await p.waitForFunction(() => !document.querySelector('[data-rc-toate]')); assert.match(await rand(901).locator('.rc-nr').innerText(), /10/);
    // Ultimul: stocul, apoi respins cu motiv. Comanda e gata.
    await p.click('[data-rc-stoc-scrie]'); await p.fill('[data-st="903"]', '30'); await p.fill('[data-tr="903"]', '0'); await p.click('[data-rc-salveaza-stoc]'); await p.waitForSelector('[data-rc-toate]'); await forma(903, 'respins', { motiv: 'avem destule' }); await p.click('[data-rc-trimite]'); await are('Comanda este la Cofetărie'); await bine(); await poza('4-gata');
    // Secția refuză: produsul cere altă hotărâre. Adăugarea unui produs din catalog.
    await p.evaluate(() => { RC.d.linii[0].in_plan.stare = 'refuzata'; RC.d.linii[0].in_plan.raspuns = 'lipsă zmeură'; rcDeseneaza(); }); assert.match(await rand(901).innerText(), /Secția nu poate: lipsă zmeură/);
    await p.fill('.rc-nou [name=minim]', '4'); await p.click('[data-rc-adauga]'); await are('Choux cu vanilie');
    // Cifra s-a schimbat între timp.
    await p.evaluate(() => { SB.rpc = (n, a) => n === 'recomandari_decide' ? Promise.resolve({ data: null, error: { code: 'PN001', message: 'Recomandarea s-a schimbat.' } }) : window.__c.call(SB, n, a); }); await forma(902, 'respins', { motiv: 'proba' }); await p.click('[data-rc-trimite]'); await are('s-a schimbat'); await p.evaluate(() => { SB.rpc = window.__c; });
    // Secția fără grafic: RL alege livrarea următoare.
    await p.click('.rc-sectii a:nth-child(2)'); await p.waitForSelector('#rcPana'); await bine(); await poza('5-livrare'); await p.selectOption('#rcPana', { index: 2 }); await p.waitForSelector('[data-st="911"]'); await bine();
    // Conducerea vede aceleași cifre, fără niciun buton.
    await dus('#/acum'); await p.selectOption('#demoRol', 'GM'); await p.waitForFunction(() => ME.role_code === 'GM' && rcVede()); await p.waitForTimeout(400); await dus('#/recomandari?s=centru&sectie=cofetarie'); await p.waitForSelector('details[data-rc="901"]'); await rand(901).locator('summary').first().click(); assert.equal(await p.locator('#rcCorp button, #rcCorp input').count(), 0); await bine(); await poza('6-gm'); await p.selectOption('#rcLoc', 'parc'); await are('nu este pornită|Niciun produs');
    assert.equal(await p.evaluate(() => window.__rau), undefined); assert.deepEqual(err, []); console.log(`  ${w}x${h}: bine`); await c.close();
  }));
  await b.close(); console.log('comanda magazinului: toate probele de ecran trecute');
})().catch(e => { console.error(e); process.exit(1); });
