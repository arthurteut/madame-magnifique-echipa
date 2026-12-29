// Stratul de design și răspunsul pe loc, pe previzualizare, în condiții de telefon mediu: 360, 375 și 390 px, procesor încetinit de 4 ori, 4G.
// Se măsoară: zonele de atins (48×48), depășirea pe orizontală, cât durează de la atingere la răspuns, revenirea când salvarea eșuează.
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), assert = require('assert');
const H = fs.readFileSync(path.join(__dirname, '../../previzualizare/index.html'), 'utf8'), URL0 = 'http://demo.test/';
const zone = p => p.evaluate(() => [...document.querySelectorAll('#view a, #view button, #view summary, #view input:not([type=hidden]), #view select, .bara-jos a, header.top button, #ptEcran button')].filter(e => e.checkVisibility({ opacityProperty: false }) && !e.closest('.prose')).map(e => {
  const r = e.getBoundingClientRect(), b = getComputedStyle(e, '::before'), pl = e.matches('button.bifa') ? 22 : 0; return [e.className || e.tagName, (e.textContent || '').trim().slice(0, 24), Math.round(r.width + pl), Math.round(r.height + pl)]; }).filter(x => x[2] < 48 || x[3] < 48));
async function telefon(b, W) {
  const c = await b.newContext({ viewport: { width: W, height: 780 }, isMobile: true, hasTouch: true, locale: 'ro-RO', userAgent: 'Mozilla/5.0 (Linux; Android 13; SM-A145R) AppleWebKit/537.36 Chrome/131.0 Mobile Safari/537.36' });
  await c.route('**/*', r => r.request().url() === URL0 ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: H }) : r.abort());
  const p = await c.newPage(), er = []; p.setDefaultTimeout(8000); p.on('pageerror', e => er.push(e.stack.slice(0, 260)));
  await p.addInitScript(() => { window.__v = []; navigator.vibrate = x => { window.__v.push(x); return true; }; });
  const s = await c.newCDPSession(p); await s.send('Emulation.setCPUThrottlingRate', { rate: 4 }); await s.send('Network.enable'); await s.send('Network.emulateNetworkConditions', { offline: false, latency: 85, downloadThroughput: 9e6 / 8, uploadThroughput: 3e6 / 8 });
  await p.goto(URL0); await p.waitForSelector('#acCorp .ac-btn');
  const o = { p, er, w: t => p.waitForTimeout(t), rol: async r => { await p.selectOption('#demoRol', r); await p.waitForTimeout(1400); }, mergi: async (h, sel) => { const t = Date.now(); await p.evaluate(x => { location.hash = x; }, h); await p.waitForSelector(sel); return Date.now() - t; } };
  o.bun = async n => { const Z = await zone(p); assert(!Z.length, `${W}px ${n}: zone sub 48px ${JSON.stringify(Z.slice(0, 6))}`); assert(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), `${W}px ${n}: pagina depășește ecranul`); };
  // de la atingere până la prima imagine în care se vede efectul
  o.raspuns = (sel, efect) => p.evaluate(([s, ef]) => new Promise(ok => { const f = new Function('return ' + ef), t = performance.now(); document.querySelector(s).click(); const c = () => f() ? requestAnimationFrame(() => ok(Math.round(performance.now() - t))) : performance.now() - t > 4000 ? ok(9999) : requestAnimationFrame(c); c(); }), [sel, efect]);
  return o;
}
(async () => {
  const b = await chromium.launch(), timpi = {};
  await Promise.all([360, 375, 390].map(async W => {
    const o = await telefon(b, W), { p, w } = o; const t = timpi[W] = {};
    await o.bun('Acum'); assert.equal(await p.locator('#acPush .push-b').count(), 1, 'notificările au un singur buton');
    // O singură căsuță sub antet: rândurile ei au aceeași înălțime, aceeași margine și aceeași literă.
    assert.equal(await p.locator('.ac > .ac-bloc').count(), 1); assert.deepEqual(await p.$$eval('.ac-bloc :is(.ac-scrie, #acZi summary, .push-b)', L => [...new Set(L.map(x => { const r = x.getBoundingClientRect(), s = getComputedStyle(x); return [r.left, r.width, Math.round(r.height), x.querySelector('svg').getBoundingClientRect().left, s.fontSize, s.fontWeight].join(); }))].length), 1, 'rânduri egale');
    t.azi = await o.mergi('#/tura', '.azi-card'); await o.bun('Azi');
    // Pontajul: scanarea e singurul pas
    if (W === 360) await o.rol('slab');
    await p.click('[data-scan]'); await p.waitForSelector('[data-demo-qr]'); t.pontaj = await o.raspuns('[data-demo-qr]', "document.querySelector('#ptEcran h2')");
    assert.match(await p.textContent('#ptEcran'), /Ești în tură/); assert.equal(await p.locator('[data-pontaj]').count(), 0, 'fără ecran de confirmare');
    if (W === 360) {
      await p.waitForSelector('.pt-box.rau'); assert.match(await p.textContent('#ptEcran'), /Tura nu a început[\s\S]*Încearcă din nou/); await o.bun('pontaj eșuat');
      await p.evaluate(() => document.querySelector('[data-pt-reia]').blur()); await o.rol('slab'); await p.click('[data-pt-reia]');
    }
    await p.waitForSelector('#ptEcran', { state: 'detached' }); await p.waitForSelector('.azi-card.in');
    const fata = await p.$$eval('.azi-fise .azi-fisa', L => L.filter(x => !x.closest('details')).map(x => x.textContent)); assert(fata.some(x => /deschidere/i.test(x)) && !fata.some(x => /închidere/i.test(x)), 'dimineața, închiderea nu stă în față');
    await p.click('.zi-toata summary'); assert.match(await p.textContent('.zi-toata'), /închidere/i); await o.bun('Azi, toată ziua');
    assert(await p.evaluate(() => { const x = document.querySelector('.azi-puncte, .joc-banda'), z = document.querySelector('.zi-toata'); return !x || !!(z.compareDocumentPosition(x) & 4); }), 'punctele stau jos');
    // Lista de bifat: tot rândul, vibrație, bara, revenire
    const f = await p.evaluate(() => fiseleTuturorRolurilor('centru').find(x => x.tip === 'deschidere').cheie); t.fisa = await o.mergi('#/fisa?s=centru&c=' + encodeURIComponent(f), '.pas.apasa'); await o.bun('Fișa');
    assert.equal(await p.locator('text=/nu s-a putut face/i').count(), 0, 'fără butonul mare de excepție'); assert(await p.locator('.pas-ex').count() > 0);
    await p.evaluate(() => { window.__v = []; }); t.bifa = await o.raspuns('.pas.apasa .pas-txt', "document.querySelector('.pas.facut')"); assert.deepEqual(await p.evaluate(() => window.__v), [30]); assert.match(await p.textContent('.fisa-sus'), /1 din/);
    await p.waitForSelector('.pas.salveaza', { state: 'detached' });
    await p.click('.pas.facut .pas-txt > span'); await p.waitForFunction(() => !document.querySelector('.pas.facut') && !document.querySelector('.pas.salveaza'));      // a doua atingere o scoate
    await o.rol('slab'); await p.fill('[data-val]', '4'); await p.click('.pas.apasa .pas-txt'); assert.equal(await p.locator('.pas.facut').count(), 1); await p.waitForSelector('.pas-err'); assert.equal(await p.locator('.pas.facut').count(), 0, 'revine la starea dinainte'); assert.equal(await p.inputValue('[data-val]'), '4', 'ce era scris rămâne'); await o.bun('Fișa cu eroare');
    await o.rol('slab'); await p.click('[data-pas-reia]'); await p.waitForFunction(() => document.querySelector('.pas.facut') && !document.querySelector('.pas.salveaza') && !document.querySelector('.pas-err'));
    await p.click('.pas-ex'); await w(300); assert.match(await p.textContent('body'), /De ce nu s-a putut face/); await p.keyboard.press('Escape');
    // Acum: pasul pleacă la atingere și se întoarce dacă nu s-a salvat
    await o.mergi('#/acum', '#acCorp .ac-titlu'); await w(600); await o.rol('slab'); const pas = await p.evaluate(() => AC.r.curent.id), camp = await p.locator('#acVal').count(); if (camp) await p.fill('#acVal', '4');
    t.done = await o.raspuns('#acCorp .ac-btn', `AC.r.curent && AC.r.curent.id !== ${JSON.stringify(pas)}`); await p.waitForSelector('.ac-esec'); assert.equal(await p.evaluate(() => AC.r.curent.id), pas); if (camp) assert.equal(await p.inputValue('#acVal'), '4'); await o.bun('Acum cu eroare');
    await o.rol('slab'); await p.click('#acCorp .ac-btn'); await p.waitForFunction(x => AC.r.curent && AC.r.curent.id !== x && !AC.opt.size, pas); await p.click('#acZi summary'); await o.bun('Acum, toată ziua');
    // Comenzi
    await o.rol('CB2B'); t.comenzi = await o.mergi('#/comenzi', '.zb-banda'); await o.bun('Comenzi');
    assert.deepEqual((await p.$$eval('.zb:not(.zb-cal) span', L => L.map(x => x.textContent))).slice(0, 2), ['Azi', 'Mâine']); assert.equal(await p.locator('.zb').count(), 8); assert.match(await p.textContent('.zb.on'), /Mâine/); assert.equal(await p.evaluate(() => new Set([...document.querySelectorAll('.zb')].map(x => Math.round(x.getBoundingClientRect().top))).size), 1, 'un singur rând'); assert(await p.locator('.zb.gata').count() && await p.locator('.zb.astept').count(), 'bulinele de stare');
    const q = p.locator('.q-n').first(), v0 = +await q.inputValue(); t.cant = await o.raspuns('.q-b[data-q="1"]', `+document.querySelector('.q-n').value === ${v0 + 1}`); await p.locator('.q-b[data-q="1"]').first().click(); assert.equal(+await q.inputValue(), v0 + 2);
    await p.waitForSelector('.cq .salv.gata'); await p.waitForFunction(() => !document.querySelector('.cq .salv'));
    await p.locator('.q-n').first().tap(); await w(80); assert(await p.evaluate(() => { const i = document.activeElement; return i.matches('.q-n') && i.inputMode === 'numeric' && i.selectionEnd - i.selectionStart === i.value.length && i.getBoundingClientRect().height >= 70; }), 'atingerea pe număr deschide câmpul mare, selectat');
    await p.keyboard.type('120'); await p.keyboard.press('Enter'); await p.waitForSelector('.cq .salv.gata'); await w(1900); assert.equal(await p.locator('.q-n').first().inputValue(), '120');
    await o.rol('slab'); await p.locator('.q-b[data-q="-1"]').first().click(); assert.equal(await p.locator('.q-n').first().inputValue(), '119'); await p.waitForSelector('[data-cq-reia]'); assert.equal(await p.locator('.q-n').first().inputValue(), '120', 'cantitatea revine'); await o.bun('Comenzi cu eroare'); await o.rol('slab'); await p.click('[data-cq-reia]'); await p.waitForSelector('.cq .salv.gata'); assert.equal(await p.locator('.q-n').first().inputValue(), '119');
    await w(1700); await p.click('[data-cmd-nou]'); await p.fill('#cmdCauta', 'Croissant cu unt'); await w(400); await o.bun('Comandă nouă');
    t.calendar = await o.mergi('#/calendar', '.cal-zile, .cal-sus'); await w(400); await o.bun('Calendar');
    assert(!o.er.length, 'erori în pagină: ' + o.er.join(' | ')); for (const [k, x] of Object.entries(t)) assert(x < (/^(azi|fisa|comenzi|calendar)$/.test(k) ? 1500 : 300), `${W}px ${k}: ${x} ms`);
  }));
  console.log('ms de la atingere, procesor de 4 ori mai lent:', JSON.stringify(timpi)); console.log('Design și răspuns pe loc: totul a trecut.'); await b.close();
})().catch(e => { console.error(e); process.exit(1); });
