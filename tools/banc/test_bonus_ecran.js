// Pagina „Bonus” (0107): echipa vede creșterea, treptele și fondul, fără vânzări în lei; responsabilul își vede cifrele. Date inventate: node tools/banc/test_bonus_ecran.js
const { chromium } = require('/opt/node22/lib/node_modules/playwright'), fs = require('fs'), path = require('path'), assert = require('assert');
const H = fs.readFileSync(path.resolve(__dirname, '../../previzualizare/index.html'), 'utf8'), U = 'http://demo.test/';
const BONUS = lei => ({ activ: true, space_id: 'centru', luna: '2026-03-01', luni: [{ luna: '2026-03-01', inchisa: false }], inchisa: null, pornita: true, pot_evalua: false, pot_administra: false, eu: null, oameni: [], dovezi: {},
  setari: { procent_vanzare: 80, procent_coacere: 20, conformitate_suma: 200, calitate_suma: 0, prag_proceduri: 100, calitate_prag: 9.5 },
  vanzari: { an_trecut: lei ? { an: 2025, vanzari: 26000, medie_zilnica: 1000, bonuri_zi: 50, bon_mediu: 20 } : { an: 2025 }, acum: lei ? { an: 2026, vanzari: 30000, medie_zilnica: 1150 } : { an: 2026 }, crestere: 15, declin: false, treapta: { prag: 10, fond: 700 }, fond: 700, repere: [{ prag: 10, fond: 700, ...(lei ? { medie_necesara: 1100 } : {}) }] },
  conformitate: { completa: false, criterii: [] }, calitate: { medie: null, zile: 0, note: [] }, proceduri: { lipsa: [] } });
(async () => {
  const b = await chromium.launch();
  for (const [rol, lei, w] of [['V', false, 390], ['RL', true, 1280]]) {
    const p = await (await b.newContext({ viewport: { width: w, height: 844 }, locale: 'ro-RO' })).newPage(), err = []; p.on('pageerror', e => err.push(e.message));
    await p.route('**/*', r => r.request().url() === U ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: H }) : r.abort()); await p.goto(U); await p.waitForFunction(() => document.querySelector('#acCorp .ac-titlu'));
    await p.selectOption('#demoRol', rol); await p.waitForFunction(r => ME && ME.role_code === r, rol); await p.waitForTimeout(500);
    for (const stiut of [true, false]) {
      const d = BONUS(lei); if (!stiut) d.vanzari.crestere = null;
      await p.evaluate(d => { const r = window.__rpc ||= SB.rpc; SB.rpc = (n, a) => n === 'bonus_calcul' ? Promise.resolve({ data: d, error: null }) : r.call(SB, n, a); BONUS_LOC = ['centru']; location.hash = '#/acum'; }, d); await p.waitForTimeout(200);
      await p.evaluate(() => { location.hash = '#/bonus'; }); await p.waitForSelector('.bn-mag'); const t = (await p.innerText('.bn-mag')).replace(/\u00a0/g, ' ');
      if (stiut) assert.match(t, /\+15%/); assert.match(t, /700 lei/); assert.equal(/1\.?000 lei|1\.?100 lei|1\.?150|bon mediu|media zilnică necesară/i.test(t), lei, rol + ': ' + t); assert.ok(!/undefined|NaN|— lei/.test(t), t);
      assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'iese în lateral');
    }
    if (process.env.POZE) await p.screenshot({ path: `${process.env.POZE}/bonus-${rol}.png`, fullPage: true });
    assert.deepEqual(err, []); console.log(`  ${rol}: bine`);
  }
  await b.close(); console.log('bonusul: toate probele de ecran trecute');
})().catch(e => { console.error(e); process.exit(1); });
