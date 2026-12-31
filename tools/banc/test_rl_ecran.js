// Ecranul responsabilului în previzualizare: node tools/banc/test_rl_ecran.js (POZE=folder pentru capturi)
const { chromium } = require('/opt/node22/lib/node_modules/playwright'), fs = require('fs'), path = require('path'), assert = require('assert');
const H = fs.readFileSync(path.resolve(__dirname, '../../previzualizare/index.html'), 'utf8'), POZE = process.env.POZE;
(async () => {
  const b = await chromium.launch();
  await Promise.all([[1280, 860], [390, 844], [320, 568]].map(async ([w, h]) => {
    const c = await b.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 2, isMobile: w < 900, hasTouch: w < 900, locale: 'ro-RO' }), p = await c.newPage(), err = [], mic = w < 1100; p.setDefaultTimeout(6000);
    p.on('pageerror', e => err.push(String(e.stack).slice(0, 300))); p.on('console', m => { if (m.type() === 'error' && !/Ecranul responsabilului:/.test(m.text())) err.push(m.text().slice(0, 300)); });
    await c.route('**/*', r => r.request().url() === 'http://demo.test/' ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: H }) : r.abort()); await p.goto('http://demo.test/');
    const poza = async n => { if (POZE) { await p.waitForTimeout(350); await p.screenshot({ path: `${POZE}/r${w}-${n}.png`, fullPage: true }); } }, dus = h => p.evaluate(h => { location.hash = h; }, h), azi = () => p.locator('[data-rl-col=azi]').innerText(), tab = async k => { if (mic) await p.click(`[data-rl-tab=${k}]`); };
    const bine = async () => { assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'pagina iese în lateral'); assert.deepEqual(await p.evaluate(() => [...document.querySelectorAll('.rl summary, .rl a, .rl button')].filter(x => x.offsetParent && x.getBoundingClientRect().height < 47.5).map(x => x.textContent.slice(0, 40))), [], 'zone de atins prea mici'); assert.doesNotMatch(await p.locator('#rl').innerText(), /undefined|null|NaN/); };
    // Numai responsabilul are ecranul și datele.
    await p.waitForFunction(() => /Începe tura/.test((document.querySelector('#acCorp') || {}).textContent || ''));
    for (const r of ['V', 'GM', 'EC']) { if (r !== 'V') { await p.selectOption('#demoRol', r); await p.waitForTimeout(500); } await dus('#/agenda'); await p.waitForTimeout(250); assert.equal(await p.locator('#rl').count(), 0, r); assert.ok(await p.evaluate(async () => !!(await SB.rpc('rl_ecran', { p_space: 'centru' })).error), r); await dus('#/acum'); }
    await p.selectOption('#demoRol', 'RL'); await p.waitForFunction(() => AGENDA_AM); await p.waitForTimeout(400); await dus('#/agenda'); await p.waitForSelector('.rl-card');
    // Dimineața: un singur lucru, un singur Done; stocul de seară nu se poate bifa.
    assert.equal(await p.locator('[data-rl-col=azi] .rl-card .ac-btn').count(), 1); assert.match(await p.locator('.rl-card h3').first().innerText(), /Vectron/); await bine(); await poza('1-dimineata');
    await p.locator('details[data-rl=azi-105] summary').click(); assert.match(await p.locator('details[data-rl=azi-105]').innerText(), /Se verifică de la 16:00/); assert.equal(await p.locator('details[data-rl=azi-105] [data-rl-done]').count(), 0);
    // Rândul deschis rămâne deschis, cu focul pe el, după reîmprospătare.
    await p.evaluate(() => rlIncarca()); assert.ok(await p.locator('details[data-rl=azi-105]').evaluate(x => x.open && x.contains(document.activeElement)), 'rândul se închide singur');
    // Eroare la salvare: Done rămâne, cu motivul. Apoi salvarea merge, iar bifa se poate scoate.
    await p.evaluate(() => { window.__c = SB.rpc; SB.rpc = (n, a) => n === 'rl_done' ? Promise.resolve({ data: null, error: { message: 'Failed to fetch' } }) : window.__c.call(SB, n, a); }); await p.click('.rl-card [data-rl-done]'); await p.waitForSelector('.rl-err'); assert.match(await azi(), /semnalul e slab/); await bine(); await poza('2-eroare'); await p.evaluate(() => { SB.rpc = window.__c; });
    await p.click('.rl-card [data-rl-done]'); await p.waitForFunction(() => /Făcute azi/.test(document.querySelector('[data-rl-col=azi]').innerText)); assert.doesNotMatch(await p.locator('.rl-card h3').first().innerText(), /Vectron/); assert.equal(await p.locator('.rl-err').count(), 0);
    await p.locator('details[data-rl=azi-102] summary').click(); await p.click('details[data-rl=azi-102] [data-rl-inapoi]'); await p.waitForFunction(() => !/Făcute azi/.test(document.querySelector('[data-rl-col=azi]').innerText));
    // Pe laptop: pagina ține toată lățimea chiar dacă browserul o lasă pe lățimea foii, iar coloanele nu se strâng sub 300 px.
    if (!mic) for (const W of [1100, 1280, 1366, 1536, 1920]) for (const foaie of [false, true]) { await p.setViewportSize({ width: W, height: 720 }); const [lat, col, iese] = await p.evaluate(f => { document.documentElement.style.width = f ? '718px' : ''; return [document.body.getBoundingClientRect().width, Math.min(...[...document.querySelectorAll('.rl-corp > .rl-col')].map(x => x.getBoundingClientRect().width)), document.documentElement.scrollWidth > innerWidth]; }, foaie); assert.ok(lat >= W - 40 && col >= 300 && !iese, `${W} px, foaie ${foaie}: pagina ${lat}, coloana ${col}`); }
    if (!mic) { await p.evaluate(() => { document.documentElement.style.width = ''; }); await p.setViewportSize({ width: w, height: h }); }
    // Săptămâna și Lună. O zi se poate alege numai la „după cerere”.
    await tab('sapt'); assert.match(await p.locator('[data-rl-col=sapt]').innerText(), /3-4 ori pe săptămână\s+1 din 3/); await p.locator('details[data-rl=sapt-112] summary').click(); await p.click('details[data-rl=sapt-112] [data-rl-zi]'); await p.waitForSelector('#agDataF'); await p.click('[data-renunt]'); await p.locator('details[data-rl=sapt-115] summary').click(); assert.equal(await p.locator('details[data-rl=sapt-115] [data-rl-zi]').count(), 0); await bine(); await poza('3-saptamana');
    await p.click('details[data-rl=sapt-111] summary'); await p.click('details[data-rl=sapt-111] [data-rl-done]'); await p.waitForFunction(() => /2 din 3/.test(document.querySelector('[data-rl-col=sapt]').innerText));
    await tab('luna'); assert.match(await p.locator('[data-rl-col=luna]').innerText(), /luni, 25 ianuarie/); await bine(); await poza('4-luna'); await tab('azi');
    // La 17:00 stocul trece în față, chiar dacă dimineața a rămas ceva; orele și „mai târziu” vin din bază.
    await p.evaluate(() => { SB.rpc = async (n, a) => { const r = await window.__c.call(SB, n, a); if (n === 'rl_ecran') for (const k of ['tab_azi', 'tab_saptamana', 'tab_luna']) for (const t of r.data[k]) { if (t.ora && t.ora <= '17:05') t.suna = true; if (t.id === 105) { t.de_la = '00:00'; t.dovada = { stare: 'de_vazut', text: '1 la zero sau sub zero, citit la 16:55', lista: [{ ce: 'Tartă <img src=x onerror="window.__rau=1">', cat: 0, um: 'buc' }, { ce: 'Ecler', cat: 6, um: 'buc' }] }; } } return r; }; return rlIncarca(); });
    assert.match(await p.locator('.rl-alarma h3').innerText(), /Stocul de prăjituri/); assert.equal(await p.locator('.rl-alarma .ac-btn').count(), 1); assert.deepEqual(await p.evaluate(() => ['.rl-alarma', '.rl-alarma .ac-btn'].map(q => { const c = getComputedStyle(document.querySelector(q)); return c.backgroundColor !== c.color; })), [true, true], 'text invizibil'); assert.equal(await p.evaluate(() => window.__rau), undefined); await bine(); await poza('5-ora17');
    // Zi închisă, apoi fără legătură, apoi baza fără migrare: pagina veche.
    await p.evaluate(() => { SB.rpc = async (n, a) => { const r = await window.__c.call(SB, n, a); if (n === 'rl_ecran') Object.assign(r.data, { inchis: true, tab_azi: [] }); return r; }; return rlIncarca(); }); assert.match(await azi(), /Azi este închis/); await poza('6-inchis');
    await p.evaluate(() => { SB.rpc = (n, a) => n === 'rl_ecran' ? Promise.resolve({ data: null, error: { message: 'proba' } }) : window.__c.call(SB, n, a); return rlIncarca(); }); assert.match(await p.locator('#rlZi').innerText(), /Fără legătură; lista este de la/); await p.evaluate(() => { RLD = null; return rlIncarca(); }); assert.match(await azi(), /nu s-a putut încărca/); await bine(); await p.evaluate(() => { SB.rpc = window.__c; }); await p.click('[data-rl-reia]'); await p.waitForSelector('.rl-card [data-rl-done]');
    await p.evaluate(() => { SB.rpc = (n, a) => n === 'rl_ecran' ? Promise.resolve({ data: null, error: { code: 'PGRST202', message: 'x' } }) : window.__c.call(SB, n, a); return rlIncarca(); }); await p.waitForSelector('#agBody .ag-grup'); assert.match(await p.evaluate(() => location.hash), /lista=1/); await p.evaluate(() => { SB.rpc = window.__c; });
    // Programul: toate locațiile se văd, dar numai turele din magazinul lui se schimbă. Fără al_meu (baza veche) rămâne ca înainte.
    const orar = async al => { await p.evaluate(async al => { document.querySelectorAll('.or-modal,#orBody').forEach(x => x.remove()); const d = document.createElement('div'); d.id = 'orBody'; document.querySelector('main').prepend(d);
      const z = '2027-01-11', t = (id, space_id, day) => ({ id, user_id: 'u1', space_id, day, starts: '08:00', ends: '12:00', de: 'Proba' });
      SB.rpc = (n, a) => n === 'orar_saptamana' ? Promise.resolve({ data: { luni: z, azi: z, acum: '07:00', pontaj: [], ture: [t(1, 'm1', z), t(2, 'm2', '2027-01-12')], oameni: [{ user_id: 'u1', nume: 'Om Probă', rol: 'V', acasa: 'm2' }],
        locatii: [{ id: 'm1', nume: 'Magazin A', tip: 'magazin' }, { id: 'm2', nume: 'Magazin B', tip: 'magazin' }].map((l, i) => al ? { ...l, al_meu: !i } : l) } }) : window.__c.call(SB, n, a); await incarcaOrar({}); }, al); };
    const locuri = () => p.locator('.or-modal .or-loc label').allInnerTexts(), apasa = q => p.evaluate(q => document.querySelector(q).click(), q);
    // Tabelul de pe calculator; forma de telefon are probele ei (test_orar.js).
    const marime = p.viewportSize(); await p.setViewportSize({ width: 1200, height: 800 }); await p.waitForTimeout(350);   // orarul se redesenează după schimbarea lățimii
    await orar(true); assert.match(await p.locator('#orBody').innerText(), /Schimbi numai turele de la Magazin A/); assert.equal(await p.locator('#orBody .or-t').count(), 2);
    await apasa('[data-or-tura="2"]'); assert.equal(await p.locator('.or-modal').count(), 0, 'tura străină se deschide');
    await apasa('[data-or-tura="1"]'); assert.deepEqual((await locuri()).map(x => x.trim()), ['Magazin A']); await apasa('.or-modal [data-or-renunt]');
    await apasa('[data-or-celula="u1|2027-01-13"]'); assert.ok(await p.locator('.or-modal [name=space_id]').first().isChecked(), 'tura nouă fără loc ales'); await poza('5-program');
    await orar(false); assert.doesNotMatch(await p.locator('#orBody').innerText(), /Schimbi numai/); await apasa('[data-or-tura="2"]'); assert.equal((await locuri()).length, 2); await p.evaluate(() => document.querySelectorAll('.or-modal,#orBody').forEach(x => x.remove())); await p.setViewportSize(marime);
    // Alt om pe același telefon nu vede ce a rămas.
    await p.selectOption('#demoRol', 'V'); await p.waitForTimeout(500); await dus('#/agenda'); await p.waitForTimeout(250); assert.equal(await p.locator('#rl').count(), 0);
    assert.deepEqual(err, []); console.log(`  ${w}x${h}: bine`); await c.close();
  }));
  await b.close(); console.log('ecranul responsabilului: toate probele de ecran trecute');
})().catch(e => { console.error(e); process.exit(1); });
