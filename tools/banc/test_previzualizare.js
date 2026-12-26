// Previzualizarea, cap-coadă, pentru toate rolurile, într-un iframe izolat și fără rețea: node tools/banc/test_previzualizare.js
// Cu POZE=folder face și cele șase capturi de prezentare (pagina deschisă direct, 390x844).
const { chromium } = require('/opt/node22/lib/node_modules/playwright'), fs = require('fs'), path = require('path'), assert = require('assert');
const H = fs.readFileSync(path.resolve(__dirname, '../../previzualizare/index.html'), 'utf8'), POZE = process.env.POZE;
const CSP = "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data: blob:; font-src data:";
(async () => {
  const b = await chromium.launch(), cereri = [], err = [];
  async function deschide(iframe) {
    const c = await b.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true, locale: 'ro-RO' });
    await c.route('**/*', r => { const u = r.request().url(); if (u === 'http://demo.test/') return r.fulfill({ contentType: 'text/html; charset=utf-8', headers: iframe ? {} : { 'content-security-policy': CSP }, body: iframe ? '<body style="margin:0"><iframe sandbox="allow-scripts" style="border:0;width:390px;height:844px" srcdoc="' + H.replace(/&/g, '&amp;').replace(/"/g, '&quot;') + '"></iframe>' : H }); if (!/^(data|blob):/.test(u)) cereri.push(u); return r.abort(); });
    const p = await c.newPage(); p.on('pageerror', e => err.push(String(e.stack).slice(0, 300))); p.on('console', m => { if (m.type() === 'error') err.push(m.text().slice(0, 300)); });
    await p.goto('http://demo.test/'); return { c, p, f: iframe ? p.frames()[1] || await (await p.waitForSelector('iframe')).contentFrame() : p };
  }
  async function zile({ p, f }, poze) {
    const titlu = () => f.locator('#acCorp .ac-card:not(.ac-iese) .ac-titlu').innerText(), pauza = t => p.waitForTimeout(t), poza = async n => { if (poze) { await f.waitForFunction(() => { const t = document.getElementById('toast'); return !t || t.hidden; }, null, { timeout: 6000 }); await pauza(250); await p.screenshot({ path: path.join(poze, n + '.png') }); } };
    const rol = async v => { await f.selectOption('#demoRol', v); await f.waitForFunction(x => document.querySelector('.ac .ac-card') && document.getElementById('demoRol').value === x && ME.role_code === x, v); await pauza(1700); };
    const rol2 = async v => { await f.selectOption('#demoRol', v); await f.waitForSelector('.vt-stare'); await pauza(500); };
    const scan = async () => { await f.click('[data-demo-qr]'); await pauza(1300); };
    // Un pas, ce ar face omul: butonul principal; valorile se scriu; ceasul sare când nu e nimic de făcut.
    async function ziua(gata, max = 40) {
      const vazute = [];
      for (let i = 0; i < max; i++) {
        const t = await titlu(); if (vazute[vazute.length - 1] !== t) vazute.push(t);
        if (gata.test(t)) return vazute;
        if (/Temperatura vitrinei/.test(t)) await poza('02-temperatura'); if (/Recepționează/.test(t)) await poza('03-receptie');
        if (await f.locator('#acVal').count()) await f.fill('#acVal', '3,5');
        for (const i of await f.locator('#acCorp .vt-nr').all()) if (!await i.inputValue()) await i.fill('2');
        if (await f.locator('#acCorp button.ac-btn').count()) {
          assert.ok(await f.locator('#acCorp .ac-btn:not(.ac-nu)').count() === 1, 'un singur buton principal: ' + t);
          await f.locator('#acCorp button.ac-btn').first().click(); await pauza(700);
          if (await f.locator('[data-demo-qr]').count()) await scan();
          if (await f.locator('.liv-dovada').count()) { await f.fill('[name=primit_de]', 'Recepția'); await f.click('[data-comuta-poza]'); await f.fill('[name=fara_poza]', 'Doar o probă'); await f.click('.liv-dovada [type=submit]'); await pauza(900); }
        } else if (await f.locator('#demoOra').isEnabled()) { await f.click('#demoOra'); await pauza(900); } else { await f.click('#acCorp .ac-btn2'); await pauza(700); if (await f.locator('[data-demo-qr]').count()) await scan(); }
      }
      throw new Error('ziua nu se termină: ' + vazute.join(' / '));
    }
    await f.waitForFunction(() => /Începe tura/.test((document.querySelector('#acCorp .ac-titlu') || {}).textContent || '')); await pauza(700); await poza('01-incepe-tura');
    let v = await ziua(/Tura s-a încheiat/); console.log('  Vânzare:', v.join(' / ')); assert.ok(v.length >= 12);
    await rol('PPT'); v = await ziua(/Tura s-a încheiat/); console.log('  Laborator:', v.join(' / ')); assert.ok(v.some(x => /Cafenea/.test(x)) && v.some(x => /Hotel/.test(x)));
    await rol('LOG'); await f.click('#acCorp .ac-btn'); await f.waitForFunction(() => /Predă/.test(document.querySelector('#acCorp').textContent)); await pauza(5000); await poza('04-predare-b2b');
    v = await ziua(/Ești la zi/); console.log('  Șofer:', v.join(' / ')); assert.ok(v.length >= 3);
    await rol('RL'); const primul = await titlu(); assert.match(primul, /Începe tura/); await f.click('#acCorp .ac-btn'); await scan(); assert.match(await titlu(), /Ce ai primit/); v = await ziua(/Mașina de cafea/); await f.click('#acCorp [data-ac=tarziu]'); await pauza(700); v = v.concat(await ziua(/Tura s-a încheiat|Mașina de cafea/)); console.log('  Responsabil:', v.join(' / '));
    await rol('V'); assert.match(await titlu(), /Tura s-a încheiat/); await f.click('.bara-jos a[href="#/calendar"]'); await f.waitForSelector('.cal-grup'); await pauza(500); await poza('05-calendar'); await f.click('.bara-jos a[href="#/cursuri"]'); await f.waitForSelector('#cursBody .cat-box, #cursBody a'); await pauza(400); if (poze) await p.screenshot({ path: path.join(poze, 'x-academia.png') });
    await rol('GM'); await f.waitForSelector('.cd-card'); assert.match(await f.locator('.cd-card .ac-titlu').innerText(), /4 schimbări față de comanda fixă/); assert.equal(await f.locator('.cd-card [data-cd=ajusteaza]').count(), 0); assert.equal(await f.locator('.cd-card [data-cd=aproba]').innerText().then(x => x.toLowerCase()), 'done');
    await f.click('[data-cd=aproba]'); await pauza(5800); await rol2('AE'); assert.match(await f.locator('.vt-stare').innerText(), /Aprobat pentru mâine[\s\S]*Patron Demo/);
    const tot = () => f.locator('.vt-total').first().innerText().then(x => x.replace(/\s+/g, ' ')); assert.equal(await tot(), 'Total 69 67 67');
    await f.locator('[data-vt=produs]').first().click(); await f.fill('.ac-foaie [name=cantitate]', '22'); await f.click('.ac-foaie [type=submit]'); assert.match(await f.locator('.ac-foaie .err').innerText(), /motivul/); await f.fill('.ac-foaie [name=motiv]', 'probă'); await f.click('.ac-foaie [type=submit]'); await pauza(500); assert.equal(await tot(), 'Total 69 67 69');
    await f.locator('[data-vt=opreste]').first().click(); await f.fill('.qr-modal textarea', 'închis mâine'); await f.click('.qr-modal [type=submit]'); await pauza(500); assert.equal(await tot(), 'Total 69 67 0'); assert.match(await f.locator('.vt-ist').first().innerText(), /oprită[\s\S]*Control Demo · închis mâine/); console.log('  Control: aprobarea se vede, cantitate schimbată, comandă oprită');
    await rol('GM'); await f.waitForSelector('.cd-card'); assert.match(await f.locator('.cd-card .ac-titlu').innerText(), /Creștere preț unt \+4,5% în SoftPro/); assert.equal(await f.locator('.ac-cifra').count(), 3); assert.ok(!/—|…/.test(await f.locator('.ac-cifre').innerText())); await poza('06-patron');
    await f.click('[data-cd=aproba]'); await pauza(700); await f.click('[data-cd=anuleaza]'); await pauza(600); assert.match(await f.locator('.cd-card .ac-titlu').innerText(), /unt/); await pauza(200); await f.click('[data-cd=aproba]'); await pauza(700);
    assert.match(await f.locator('.cd-card .ac-titlu').innerText(), /Cafenea/); await f.click('[data-cd=ajusteaza]'); await f.waitForSelector('.cd-linie'); await f.fill('[data-c=cantitate]', '36'); await f.click('.ac-foaie [value=da]'); await pauza(800);
    assert.match(await f.locator('.cd-card .ac-titlu').innerText(), /Tura/); await f.click('[data-cd=aproba]'); await f.click('[data-motiv]'); await f.click('.ac-foaie [value=da]'); await pauza(800); assert.match(await f.locator('#cdCoada').innerText(), /Nimic de hotărât[\s\S]*3 decizii/); await pauza(5500); assert.match(await f.locator('#cdCoada').innerText(), /Nimic de hotărât/); console.log('  Patron: trei decizii');
    await f.click('#maiMult'); await f.waitForSelector('.ac-foaie.toate'); const L = await f.$$eval('.ac-foaie.toate a[href]', a => a.map(x => x.getAttribute('href'))); await f.click('.ac-foaie .ac-inchide');
    for (const r of ['V', 'GM', 'RL', 'PPT', 'LOG', 'AE']) { await (r === 'AE' ? rol2 : rol)(r); for (const h of new Set([...L, '#/comanda-agent', '#/comenzi', '#/livrari', '#/pl', '#/orarul-meu', '#/semnalari', '#/calendar', '#/tablou', '#/c/1', '#/', '#/s/centru'])) { await f.evaluate(x => { location.hash = x; }, h); await pauza(170); const s = await f.evaluate(() => [document.getElementById('view').innerText.trim().length, document.documentElement.scrollWidth - innerWidth]); if (s[0] < 20 || s[1] > 0) err.push(`${r} ${h}: ${s}`); } }
    await f.selectOption('#demoRol', 'V'); await pauza(700); await f.selectOption('#demoRol', 'reia'); await pauza(1200); assert.match(await titlu(), /Începe tura/); console.log('  De la capăt: merge');
  }
  let cod = 0;
  for (const iframe of [false, true]) { console.log(iframe ? 'în iframe izolat' : 'direct, cu CSP strict'); const x = await deschide(iframe); try { await zile(x, iframe ? null : POZE); } catch (e) { cod = 1; console.log('PICAT', e.stack.slice(0, 700)); await x.p.screenshot({ path: `/tmp/previz-eroare${iframe ? 2 : 1}.png` }); } await x.c.close(); }
  if (cereri.length) { cod = 1; console.log('CERERI ÎN REȚEA:', [...new Set(cereri)].slice(0, 8)); } if (err.length) { cod = 1; console.log('ERORI:\n ' + [...new Set(err)].slice(0, 15).join('\n ')); }
  await b.close(); console.log(cod ? 'Nu a trecut.' : 'Totul a trecut.'); process.exit(cod);
})();
