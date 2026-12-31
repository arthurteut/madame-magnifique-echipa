// Mișcarea și meniul scurt, în previzualizare: node tools/banc/test_miscare.js (GSAP=cale/gsap.min.js,cale/ScrollTrigger.min.js ca pe live; POZE=folder)
const { chromium } = require('/opt/node22/lib/node_modules/playwright'), fs = require('fs'), path = require('path'), assert = require('assert');
let H = fs.readFileSync(path.resolve(__dirname, '../../previzualizare/index.html'), 'utf8'); const U = 'https://demo.test/', POZE = process.env.POZE;
if (process.env.GSAP) H = H.replace('</head>', () => process.env.GSAP.split(',').map(f => `<script>${fs.readFileSync(f, 'utf8')}</script>`).join('') + '</head>');
(async () => {
  const b = await chromium.launch();
  const deschide = async (w, h, o = {}) => { const c = await b.newContext({ viewport: { width: w, height: h }, locale: 'ro-RO', ...o }), p = await c.newPage(), err = []; p.setDefaultTimeout(6000); p.on('pageerror', e => err.push(String(e))); await c.route('**/*', r => r.request().url() === U ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: H }) : r.abort()); await p.goto(U); await p.waitForFunction(() => window.ME ? ME : typeof ME !== 'undefined' && ME); await p.waitForTimeout(600);
    const rol = async r => { await p.selectOption('#demoRol', r); await p.waitForFunction(r => ME.role_code === r, r); await p.waitForTimeout(700); }; return { p, err, rol, gata: () => c.close() }; };
  const inchidere = async x => { await x.rol('RL'); await x.p.evaluate(() => { location.hash = '#/inchidere'; }); await x.p.waitForSelector('#iz [data-iz-c=vectron]'); await x.p.waitForTimeout(400); };
  const miscari = async () => {
    const x = await deschide(390, 844), { p } = x; await inchidere(x); if (process.env.GSAP) assert.ok(await p.evaluate(() => HAS_GSAP && document.documentElement.classList.contains('cu-gsap')), 'GSAP e pornit');
    // Pasul nou e în pagină și se apasă din prima clipă; umbra celui vechi nu se atinge; nicio mișcare nu trece de 300 ms.
    const r = await p.evaluate(async () => { const c = document.querySelector('#izCorp'), v = Date.now(); await izPune(await clCheama('inchidere_card', { p_space: 'centru', p_zi: IZ.d.zi, p_vectron: 100, p_pos: null })); const i = c.querySelector('[data-iz-c=pos]'), d = c.querySelector('.ac-btn'), q = d.getBoundingClientRect(), A = document.getAnimations();
      return { nou: !!i, apasa: !!document.elementFromPoint(q.x + q.width / 2, q.y + q.height / 2).closest('.ac-btn'), umbra: document.querySelectorAll('#mvLoc .mv-umbra').length, chei: document.querySelectorAll('#mvLoc :is([id], [data-iz], [data-iz-c], [name])').length, n: A.length, lung: Math.max(...A.map(a => a.effect.getComputedTiming().endTime)) }; });
    assert.deepEqual([r.nou, r.apasa, r.umbra > 0, r.chei], [true, true, true, 0]); assert.ok(r.n > 2 && r.lung <= 300, JSON.stringify(r)); await p.waitForTimeout(350); assert.equal(await p.locator('.mv-umbra').count(), 0, 'umbra pleacă');
    // Apăsări în rafală: nimic nu se pierde, ultima stare e cea adevărată.
    await p.evaluate(() => { IZ_PAS = 'bancnote'; izDeseneaza(); });
    for (const n of ['2', '3', '1']) { await p.keyboard.type(n, { delay: 0 }); await p.keyboard.press('Enter'); } assert.deepEqual(await p.evaluate(() => ['500', '200', '100'].map(k => IZ_C['c:' + k])), ['2', '3', '1'], 'trei cupiuri scrise una după alta, fără așteptare'); assert.equal(await p.evaluate(() => document.activeElement.dataset.izC), 'c:50', 'tastatura rămâne');
    // Cifra curge și se oprește exact.
    const V = await p.evaluate(async () => { const L = [], f = document.activeElement; f.value = '4'; f.dispatchEvent(new Event('input', { bubbles: true })); for (let i = 0; i < 40; i++) { L.push(document.querySelector('#izLive span:last-child b').innerText); await new Promise(requestAnimationFrame); } return L; }); assert.ok(new Set(V).size > 3, 'cifra trece prin valori: ' + V.slice(0, 5)); assert.equal(V.at(-1), '1.900 lei'); assert.equal(await p.locator('#izLive[aria-busy]').count(), 0);
    assert.deepEqual(x.err, []); await x.gata(); console.log('  mișcarea: bine');
  };
  const redus = async () => { const x = await deschide(390, 844, { reducedMotion: 'reduce' }), { p } = x; await inchidere(x); assert.equal(await p.evaluate(async () => { izPune(await clCheama('inchidere_card', { p_space: 'centru', p_zi: IZ.d.zi, p_vectron: 100, p_pos: null })); return document.getAnimations().length + document.querySelectorAll('.mv-umbra').length; }), 0, 'mișcare redusă: nimic nu se mișcă'); assert.deepEqual(x.err, []); await x.gata(); console.log('  mișcare redusă: bine'); };
  const meniu = async () => {
    const x = await deschide(1366, 800), { p } = x; for (const r of (await p.$$eval('#demoRol option', o => o.map(y => y.value))).filter(y => /^[A-Z]/.test(y))) { await x.rol(r); await p.evaluate(() => { location.hash = '#/mesaje'; }); await p.waitForSelector('#meniuLat');
      const m = await p.evaluate(() => { const t = meniuLegaturi('mesaje', {}).G.flatMap(g => g[1].map(l => l[1])).sort(), s = [...document.querySelectorAll('#meniuLat a')].map(a => a.getAttribute('href')).sort(); return { la: t.join() === s.join(), sus: [...document.querySelectorAll('#meniuLat > .meniu-g:not(details) a')].map(a => a.innerText.trim()), rest: document.querySelectorAll('#meniuLat details a').length, lat: document.documentElement.scrollWidth <= innerWidth }; });
      assert.ok(m.la, r + ': aceleași legături ca înainte'); assert.ok(m.sus.length >= 4 && m.sus.length <= 6, r + ': ' + m.sus); assert.ok(m.lat); console.log(`  ${r}: ${m.sus.join(' · ')} (+${m.rest})`); await p.evaluate(() => { location.hash = '#/acum'; }); }
    assert.deepEqual(x.err, []); await x.gata(); };
  await Promise.all([miscari(), redus(), meniu()]); await b.close(); console.log('mișcarea și meniul: toate probele au trecut');
})().catch(e => { console.error(e); process.exit(1); });
