// Orarul pe telefon și „Câți oameni pe oră”, pe pagina reală cu date inventate: node tools/banc/test_orar.js
// POZE=<folder> pentru capturi. Înainte: tools/pagina.py și tools/previzualizare.py.
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), assert = require('assert');
const { POZE } = process.env; let H = fs.readFileSync(path.resolve(__dirname, '../../previzualizare/index.html'), 'utf8');
const pune = (a, b) => { assert.equal(H.split(a).length, 2, 'locul din previzualizare s-a schimbat: ' + a.slice(0, 60)); H = H.replace(a, () => b); };
pune('  if (DEMO.pagina()) return;\n', ''); require('./orar_proba.js')(pune);
(async () => {
  const b = await chromium.launch(), err = [];
  const deschide = async (width, height) => { const c = await b.newContext({ viewport: { width, height }, deviceScaleFactor: POZE ? 2 : 1, locale: 'ro-RO', hasTouch: width < 900 });
    await c.route('**/*', r => r.request().url() === 'http://demo.test/' ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: H }) : r.abort());
    const p = await c.newPage(); p.setDefaultTimeout(6000); p.on('pageerror', e => err.push(String(e.stack).slice(0, 400))); await p.goto('http://demo.test/'); await p.waitForFunction(() => typeof ME !== 'undefined' && !!ME && !!document.querySelector('#view > *')); return p; };
  const rol = async (p, r) => { await p.selectOption('#demoRol', r); await p.waitForFunction(r => ME.role_code === r && document.querySelector('#view > *'), r); await p.waitForTimeout(600); await p.evaluate(() => { OT.loc = OT.zi = ''; localStorage.removeItem('mm-loc-orar'); }); };
  const mergi = async (p, h, s) => { await p.evaluate(h => { location.hash = h; }, h); await p.waitForSelector(s); await p.waitForTimeout(150); };
  const poza = (p, n, o) => POZE && p.screenshot({ path: path.join(POZE, n + '.png'), ...o });
  const incape = async (p, ce) => { assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth && !document.querySelector('.ac-foaie, .ot') || [...document.querySelectorAll('.ac-foaie, .ot')].every(x => x.scrollWidth <= x.clientWidth + 1) && document.documentElement.scrollWidth <= innerWidth), 'iese din ecran: ' + ce);
    const mici = await p.$$eval('.ot button, .ot a, .ot select, .ac-foaie button, .ac-foaie .field, .ac-foaie .lg-alege label, .ac-foaie .ac-rand', L => L.filter(x => x.offsetParent && x.getBoundingClientRect().height < 47.5 && !x.closest('.tabs')).map(x => x.outerHTML.slice(0, 80))); assert.deepEqual(mici, [], 'prea mic de atins: ' + ce); };
  const foaie = p => p.locator('.ac-foaie'), pe = async (p, k) => { await p.waitForSelector(`#drForm[data-pas="${k}"]`); await p.waitForTimeout(60); }, done = p => p.click('.ac-foaie [type=submit]'), alege = (p, t) => p.locator('.ac-foaie :is(.lg-alege, .ac-lista) label', { hasText: t }).first().click(), grs = (p, t) => p.waitForFunction(t => new RegExp(t).test((document.querySelector('#drForm .kt-err') || {}).textContent), t), T = (p, f) => p.evaluate(f), alba = 'button.ot-t:has-text("Alba Demo")', gol = p => p.waitForFunction(() => !document.querySelector('.ac-foaie'));
  // Fiecare rol și lățime pe pagina lui, deodată.
  await Promise.all([360, 390].flatMap(w => ['GM', 'RL', 'SP'].map(async r => {
    const p = await deschide(w, 800);
    {
      await rol(p, r); await mergi(p, '#/orar', '.ot-zile'); await incape(p, r + ' orar'); if (w === 390) await poza(p, `orar-${r}`, { fullPage: true });
      assert.equal(await p.locator('.or-tab').count(), 0, 'fără tabel pe telefon');
      if (r !== 'SP') assert.equal(await p.inputValue('#otLoc'), 'centru', r);
      await p.selectOption('#otLoc', 'centru'); await p.click('[data-ot-zi] >> nth=0'); await p.waitForSelector(alba); assert.match(await p.innerText(alba), /07:30–15:30/); assert.match(await p.innerText('.ot-h'), /^Luni/);
      // O tură nouă, pusă în două zile, cu orele propuse din turele de acolo.
      await p.click('[data-ot-sapt="7"]'); await p.waitForFunction(() => document.querySelectorAll('.ot-t').length === 0); assert.match(await p.innerText('.ot-h'), /^Luni/, 'aceeași zi din săptămână');
      // Un singur lucru pe ecran: începe, termină, zilele; „Înapoi” păstrează ce era ales.
      const intreb = t => p.waitForFunction(t => (document.querySelector('.ot-intreb') || {}).textContent === t, t), campuri = () => foaie(p).locator('input:not([type=checkbox])').count();
      await p.click('[data-ot-om="or0"]'); await intreb('La ce oră începe?'); await p.waitForSelector('.ot-ore button'); await incape(p, r + ' începe'); assert.equal(await campuri(), 0); if (r === 'GM') await poza(p, `orar-pas-1-${w}`);
      const O = await foaie(p).locator('[data-ora]').allInnerTexts(); assert.ok(O.includes('07:30') && O.length <= 6 && String(O) === String([...O].sort()), 'orele de început: ' + O); await foaie(p).locator('[data-ora="07:30"]').click();
      await intreb('La ce oră termină?'); await incape(p, r + ' termină'); assert.match(await foaie(p).locator('.ot-nota').innerText(), /de la 07:30/); if (r === 'GM') await poza(p, `orar-pas-2-${w}`);
      await foaie(p).locator('[data-alta]').click(); await incape(p, r + ' altă oră'); if (r === 'GM') await poza(p, `orar-pas-alta-${w}`); await foaie(p).locator('[type=submit]').click(); assert.match(await foaie(p).locator('.err').innerText(), /Alege ora/);
      await foaie(p).locator('[name=b]').fill('07:00'); await foaie(p).locator('[type=submit]').click(); assert.match(await foaie(p).locator('.err').innerText(), /după 07:30/); await foaie(p).locator('[name=b]').fill('15:10'); await foaie(p).locator('[type=submit]').click(); await intreb('În ce zile?');
      await foaie(p).locator('[data-inapoi]').click(); await intreb('La ce oră termină?'); assert.equal(await foaie(p).locator('[data-ora="15:10"]').getAttribute('aria-pressed'), 'true'); await foaie(p).locator('[data-ora="15:30"]').click();
      await intreb('În ce zile?'); await incape(p, r + ' zilele'); assert.match(await foaie(p).locator('.ot-nota').innerText(), /07:30–15:30/); if (r === 'GM') await poza(p, `orar-pas-3-${w}`);
      await foaie(p).locator('.ot-si label').nth(0).click(); await foaie(p).locator('[type=submit]').click(); assert.match(await foaie(p).locator('.err').innerText(), /cel puțin o zi/); await foaie(p).locator('.ot-si label').nth(0).click();
      await foaie(p).locator('.ot-si label').nth(1).click(); await foaie(p).locator('.ot-bifa').first().click();
      await T(p, () => { window.PICA = 1; }); await foaie(p).locator('[type=submit]').click(); await p.waitForFunction(() => /Nu s-a salvat/.test(document.querySelector('.ot-f .err').textContent)); assert.ok(await foaie(p).locator('[name=opens]').isChecked(), 'ce era ales rămâne');
      await foaie(p).locator('[type=submit]').click(); await gol(p); await p.waitForSelector(alba); assert.match(await p.innerText(alba), /deschide/); assert.deepEqual(await p.$$eval('.ot-zile i', L => L.map(x => x.textContent).slice(0, 3)), ['1', '1', '–']);
      // Schimbare, apoi scoatere cu a doua apăsare.
      await p.click(alba); await pe(p, 'ce'); await incape(p, r + ' schimbarea'); await done(p); await grs(p, 'Alege ce schimbi'); await alege(p, 'Orele'); await done(p); await pe(p, 'ore'); await alege(p, 'Alte ore'); await done(p); await pe(p, 'de'); assert.equal(await p.inputValue('[name=starts]'), '07:30'); await done(p); await pe(p, 'pana'); await p.fill('[name=ends]', '07:00'); await done(p); await grs(p, 'după cea de început'); await p.fill('[name=ends]', '16:00'); await done(p); await gol(p); await p.waitForFunction(() => /07:30–16:00/.test(document.querySelector('.ot').innerText));
      for (const k of [0, 1]) { await p.click(`[data-ot-zi] >> nth=${k}`); await p.click(alba); await foaie(p).locator('[data-dr=scoate]').click(); assert.ok(await foaie(p).isVisible()); await foaie(p).locator('[data-dr=scoate]').click(); await gol(p); await p.waitForFunction(() => !document.querySelector('.ot-t')); }
      // Alt om, căutat.
      await p.click('[data-ot-alt]'); await p.fill('#otCauta', 'filip'); assert.equal(await p.locator('.ot-alege button:visible').count(), 1); await p.click('.ot-alege button:visible'); assert.match(await foaie(p).locator('h2').first().innerText(), /Filip/); await p.keyboard.press('Escape');
      // Responsabilul vede celelalte locații, dar nu le schimbă.
      await p.click('[data-ot-sapt="-7"]'); await p.waitForSelector(alba); await p.selectOption('#otLoc', 'parc'); const pot = await p.locator('button.ot-t').count(); assert.equal(pot > 0, r !== 'RL', r + ' la alt magazin'); if (r === 'RL') { assert.ok(await p.locator('div.ot-t').count()); assert.match(await p.innerText('.ot'), /le schimbă cine face programul/); await poza(p, `orar-RL-alt-magazin-${w}`); }
      await p.selectOption('#otLoc', 'toate'); await incape(p, r + ' toate');
      // Pe „Toate locațiile”, cine are mai multe locuri alege întâi locul.
      if (r !== 'RL') { await p.click('.ot-om >> nth=0'); await p.waitForFunction(() => document.querySelector('.ot-intreb').textContent === 'Unde lucrează?'); await incape(p, r + ' locul'); await foaie(p).locator('[data-loc="parc"]').click(); await p.waitForFunction(() => /începe/.test(document.querySelector('.ot-intreb').textContent)); assert.match(await foaie(p).locator('.ot-nota').innerText(), /Parc/i); await p.keyboard.press('Escape'); await gol(p); }
      // Tras într-o parte = ziua următoare.
      const z0 = await p.innerText('.ot-h'); await p.evaluate(() => { const e = document.getElementById('otZi'), t = x => [new Touch({ identifier: 1, target: e, clientX: x, clientY: 400 })]; e.dispatchEvent(new TouchEvent('touchstart', { touches: t(300), changedTouches: t(300), bubbles: true })); e.dispatchEvent(new TouchEvent('touchend', { touches: [], changedTouches: t(120), bubbles: true })); }); assert.notEqual(await p.innerText('.ot-h'), z0);
      // Copierea spune ce face și nu pleacă fără apăsare.
      await p.selectOption('#otLoc', 'centru'); await p.click('[data-ot-sapt="7"]'); await p.waitForFunction(() => !document.querySelector('.ot-t')); await p.click('[data-ot-copiaza]'); await foaie(p).locator('[data-da]').click(); await gol(p); await p.waitForSelector('.ot-t');
      // ----- Câți oameni pe oră -----
      if (!await T(p, () => vedeEchipa())) { assert.equal(await p.locator('.ot .tabs').count(), 0); console.log(`  telefon ${w}, ${r}: în regulă, fără vederea pe ore`); return p.context().close(); }
      await mergi(p, '#/acoperire?s=centru', '.acp-sus'); await incape(p, r + ' ore'); await p.click('[data-acp-zi] >> nth=0'); assert.match(await p.innerText('.acp-sus'), /Ai destui oameni/);
      await p.click('[data-acp-zi] >> nth=3'); assert.match(await p.innerText('.acp-sus'), /Între 8 și 10 ai un om prea puțin/); assert.match(await p.innerText('a.acp-r >> nth=0'), /8–9\s+1 om\s+trebuie 2, lipsește 1/); if (w === 390 && r === 'GM') await poza(p, 'ore', { fullPage: true });
      const ziua = await p.getAttribute('[data-acp-zi][aria-pressed=true]', 'data-acp-zi'); await p.click('a.acp-r >> nth=0'); await p.waitForSelector('[data-ot-zi]'); assert.equal(await p.getAttribute('[data-ot-zi][aria-pressed=true]', 'data-ot-zi'), ziua, 'ora descoperită duce la ziua ei'); assert.equal(await p.inputValue('#otLoc'), 'centru');
      if (r === 'GM') { await mergi(p, '#/acoperire?s=parc', '.acp-sus'); await p.click('[data-acp-zi] >> nth=1'); assert.match(await p.innerText('.acp'), /Nu știm dacă sunt destui oameni[\s\S]*de stabilit/); if (w === 390) await poza(p, 'ore-de-stabilit', { fullPage: true });
        await p.click('.acp-nec summary'); await p.click('#acNou'); await pe(p, 'zi'); await done(p); await grs(p, 'Alege ziua'); await alege(p, 'În fiecare zi'); await done(p); await pe(p, 'de'); await done(p); await grs(p, 'ora de început'); await p.fill('[name=starts]', '08:00'); await done(p); await pe(p, 'pana'); await p.fill('[name=ends]', '19:00'); await done(p); await pe(p, 'oameni'); await p.fill('[name=oameni]', '2'); await done(p); await gol(p); await p.waitForFunction(() => /un om prea puțin/.test(document.querySelector('.acp-sus').innerText)); assert.ok(await p.isVisible('#acNou')); await incape(p, 'necesarul');
        await p.click('[data-nec-sterge]'); await p.click('[data-nec-sterge]'); await p.waitForFunction(() => /Nu știm/.test(document.querySelector('.acp-sus').innerText)); }
    }
    console.log(`  telefon ${w}, ${r}: în regulă`); await p.context().close();
  })));
  // Calculatorul rămâne cu tabelul lui.
  const p = await deschide(1440, 900); await rol(p, 'GM'); await mergi(p, '#/orar', '.or-tab'); assert.equal(await p.locator('.ot-zile').count(), 0); await poza(p, 'orar-calculator'); await mergi(p, '#/acoperire?s=centru', '.acp-sus'); await poza(p, 'ore-calculator');
  assert.deepEqual(err, []); await b.close(); console.log('Orarul pe telefon și orele: toate probele au trecut.');
})().catch(e => { console.error(e); process.exit(1); });
