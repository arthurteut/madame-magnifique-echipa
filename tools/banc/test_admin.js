// Meniul conducerii, orarul unic și conturile din Admin, pe pagina reală cu date inventate: node tools/banc/test_admin.js
// POZE=<folder> pentru capturi, SCRIE=<fișier.html> pentru pagina de probă. Înainte: tools/pagina.py și tools/previzualizare.py.
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), assert = require('assert');
const { POZE, SCRIE } = process.env; let H = fs.readFileSync(path.resolve(__dirname, '../../previzualizare/index.html'), 'utf8');
const pune = (a, b) => { assert.equal(H.split(a).length, 2, 'locul din previzualizare s-a schimbat: ' + a.slice(0, 60)); H = H.replace(a, () => b); };
// Previzualizarea obișnuită nu arată Admin și orarul; aici se deschid, cu conturi și ture inventate.
pune('  if (DEMO.pagina()) return;\n', '');
pune("rolD('GM', 'Patron', 1, { is_admin: false, sees_all: true })", "rolD('GM', 'Patron', 1, { is_admin: true, sees_all: true })");
pune('orar_sef: () => false', `orar_sef: () => ['GM', 'AE', 'RL'].includes(rol), acoperire: ({ p_space, p_luni }) => { const l = p_luni || luniDin(zi(0)); return { azi: zi(0), luni: l, necesar: [], zile: [...Array(7).keys()].map(i => ({ zi: plusZile(l, i), ore: [8, 12, 16].map(h => ({ h, pusi: T.shifts.filter(t => t.space_id === p_space && t.day === plusZile(l, i) && +t.starts.slice(0, 2) <= h && +t.ends.slice(0, 2) > h).length, necesar: 0 })) })) }; },
    orar_saptamana: ({ p_luni }) => { const l = p_luni || luniDin(zi(0)), z = [...Array(7).keys()].map(i => plusZile(l, i)); return { luni: l, azi: zi(0), acum: '09:30', locatii: T.spaces.map(s => ({ id: s.id, nume: s.title })), pontaj: [], oameni: T.profiles.filter(p => !['GM', 'AE'].includes(p.role_code)).map(p => ({ user_id: p.user_id, nume: p.full_name, rol: p.role_code, acasa: 'centru' })), ture: T.shifts.filter(t => z.includes(t.day)).map(t => ({ ...t, starts: t.starts.slice(0, 5), ends: t.ends.slice(0, 5), de: '' })) }; }`);
pune('functions: { invoke: async () => ras(null, { message: \'Nu este în previzualizare.\' }) }', `functions: { invoke: async (n, { body: b }) => { const refuz = (status, error) => ({ data: null, error: { context: { status, json: async () => ({ error }) } } }); window.CERERI = (window.CERERI || []).concat(b);
      if (b.action === 'create') { if (T.profiles.some(p => p.username === b.username)) return refuz(409, 'Utilizatorul „' + b.username + '” există deja.'); T.profiles.push({ user_id: 'nou-' + ++nr, username: b.username, full_name: b.full_name, role_code: b.role_code, active: true }); }
      if (b.action === 'delete') T.profiles = T.profiles.filter(p => p.user_id !== b.user_id); return ras({ ok: true }); } }`);
pune('\n    F = {', `\n    for (const [i, [full_name, username, role_code]] of [['Ana Exemplu', 'ana.v', 'V'], ['Mihai Inventat', 'mihai.v', 'V'], ['Ioana Probă', 'ioana.ppt', 'PPT'], ['Radu Fictiv', 'radu.log', 'LOG']].entries()) T.profiles.push({ user_id: 'x' + i, username, full_name, role_code, active: i !== 1 });
    T.profile_roles = []; T.profile_spaces = [{ user_id: 'x0', space_id: 'parc' }];
    F = {`);
if (SCRIE) fs.writeFileSync(SCRIE, H);
(async () => {
  const b = await chromium.launch(), err = [];
  const deschide = async (w, h) => { const c = await b.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: POZE ? 2 : 1, locale: 'ro-RO' });
    await c.route('**/*', r => r.request().url() === 'http://demo.test/' ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: H }) : r.abort());
    const p = await c.newPage(); p.setDefaultTimeout(6000); p.on('pageerror', e => err.push(String(e.stack).slice(0, 300))); await p.goto('http://demo.test/'); await p.waitForFunction(() => typeof ME !== 'undefined' && !!ME && !!document.querySelector('#view > *')); return p; };
  const rol = async (p, r) => { await p.selectOption('#demoRol', r); await p.waitForFunction(r => ME.role_code === r && document.querySelector('#view > *'), r); await p.waitForTimeout(600); };
  const mergi = async (p, h, asteapta) => { await p.evaluate(h => { location.hash = h; }, h); await p.waitForSelector(asteapta); await p.waitForTimeout(150); };
  const poza = (p, n) => POZE && p.screenshot({ path: path.join(POZE, n + '.png') }), incape = async (p, ce) => assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'iese din ecran: ' + ce);
  const meniu = async p => { await p.evaluate(() => deschideToate()); const x = await p.evaluate(() => { const f = document.querySelector('.ac-foaie.toate'), t = a => a.querySelector('b').textContent; return { sus: [...f.querySelectorAll('.ac-lista:not(details *) a')].map(t), rar: [...f.querySelectorAll('details a')].map(t), deschis: !!f.querySelector('details[open]') }; }); return x; };
  await Promise.all([['telefon', 390, 844], ['calculator', 1440, 900]].map(async ([n, w, h]) => {
    const p = await deschide(w, h); await rol(p, 'GM');
    // ----- Meniul: puține sus, nimic pierdut -----
    let m = await meniu(p); await poza(p, n + '-meniu');
    assert.deepEqual(m.sus, ['Azi', 'Echipa azi', 'Orar general', 'Cifre', 'Scrie un mesaj', 'Mesaje']); assert.ok(!m.deschis);
    const vechi = await p.evaluate(() => { const t = meniuLegaturi('acum', {}).G.flatMap(g => g[1]); return t.map(x => x[1]); });
    for (const x of ['#/comenzi', '#/livrari', '#/standarde', '#/evenimente', '#/semnalari', '#/echipa?tab=toate', '#/pontaje', '#/echipa?tab=oameni', '#/activitate', '#/bilant', '#/contacte', '#/', '#/roluri', '#/pl', '#/admin', '#/cifre', '#/rebut', '#/zi', '#/s/']) assert.ok(vechi.some(v => v === x || v.startsWith(x + '?') || (x === '#/s/' && v.startsWith(x))), 'lipsește din meniu: ' + x);
    assert.equal(new Set(vechi).size, vechi.length, 'o intrare apare de două ori');
    await p.evaluate(() => acInchideFoaia()); await mergi(p, '#/evenimente', '#evBody'); assert.ok((await meniu(p)).deschis, 'pagina din „Mai rar” se vede în meniu'); await p.evaluate(() => acInchideFoaia());
    // ----- Un singur orar -----
    await mergi(p, '#/echipa?tab=program&s=parc&sapt=2027-01-18', '.or-tab'); assert.equal(await p.evaluate(() => location.hash), '#/orar?luni=2027-01-18&s=parc');
    await mergi(p, '#/orar', '.or-tab'); await poza(p, n + '-orar'); await incape(p, 'orarul'); await p.click('nav[aria-label="Orarul"] a:text("Acoperire")'); await p.waitForSelector('.ac-t'); assert.ok(!/Program pe ture/.test(await p.innerText('#view')));
    if (w > 900) assert.equal(await p.innerText('#meniuLat a.on'), 'Orar general'); await p.click('nav[aria-label="Orarul"] a:text("Turele")'); await p.waitForSelector('.or-tab');
    // ----- Conturile -----
    await mergi(p, '#/admin', '#utLista [data-om]'); await poza(p, n + '-conturi'); await incape(p, 'conturile');
    const vaz = () => p.locator('#utLista [data-om]:visible').count(), rand = q => p.locator(`#utLista [data-om="${q}"]`), foaie = p.locator('.ac-foaie');
    await p.fill('#utCauta', 'parc'); assert.equal(await vaz(), 1); await p.fill('#utCauta', 'proba'); assert.equal(await vaz(), 1); await p.fill('#utCauta', 'zzz'); assert.ok(await p.isVisible('#utNimic')); await p.fill('#utCauta', '');
    assert.match(await rand('x1').innerText(), /dezactivat/i);
    await rand('x0').click(); await poza(p, n + '-cont'); assert.ok(!await foaie.locator('[data-sterge]').isVisible(), 'ștergerea nu stă la vedere');
    await foaie.locator('[data-sec=locatii] summary').click(); await foaie.locator('[data-loc=gara]').check(); await p.waitForFunction(() => /Gară/.test(document.querySelector('[data-om=x0]').textContent)); assert.ok(await foaie.locator('[data-sec=locatii]').evaluate(x => x.open), 'secțiunea rămâne deschisă');
    await foaie.locator('[data-sec=roluri] summary').click(); await foaie.locator('[data-plus=RL]').check(); await p.waitForFunction(() => /V \+ RL/.test(document.querySelector('[data-om=x0]').textContent));
    await foaie.locator('[data-rol]').selectOption('RL'); await p.waitForFunction(() => /ana\.v · RL ·/.test(document.querySelector('[data-om=x0]').textContent));      // rolul principal nu rămâne și „în plus”
    // Baza refuză: foaia revine la ce era.
    await p.evaluate(() => { window.__f = SB.from; SB.from = t => t === 'profiles' ? { update: () => ({ eq: () => ({ select: async () => ({ data: null, error: { message: 'Numai conducerea.' } }) }) }) } : __f(t); });
    await foaie.locator('[data-rol]').selectOption('GM'); await p.waitForFunction(() => /Numai conducerea/.test(document.getElementById('toast').textContent)); assert.equal(await foaie.locator('[data-rol]').inputValue(), 'RL'); await p.evaluate(() => { SB.from = __f; });
    await foaie.locator('[data-parola]').click(); await p.click('.qr-modal [data-renunt]'); assert.equal(await p.evaluate(() => (window.CERERI || []).length), 0, 'Renunț nu trimite nimic');
    await foaie.locator('[data-parola]').click(); await p.click('.qr-modal [type=submit]'); await p.waitForSelector('#rezParola code'); assert.equal(await foaie.count(), 0); await p.fill('#utCauta', 'ana'); assert.ok(await p.isVisible('#rezParola code'), 'parola rămâne pe pagină'); await poza(p, n + '-parola'); await p.fill('#utCauta', '');
    // Cont nou, cu utilizatorul propus.
    await p.click('[data-cont-nou]'); await foaie.locator('[name=nume]').fill('Ștefania Țepeș'); assert.equal(await foaie.locator('[name=user]').inputValue(), 'stefania.v'); await foaie.locator('[name=rol]').selectOption('PP + B'); assert.equal(await foaie.locator('[name=user]').inputValue(), 'stefania.ppb');
    await foaie.locator('[name=rol]').selectOption('V'); await foaie.locator('[name=nume]').fill('Ana Nouă'); assert.equal(await foaie.locator('[name=user]').inputValue(), 'anan.v'); await poza(p, n + '-cont-nou');
    await foaie.locator('[name=user]').fill('ana.v'); await foaie.locator('[type=submit]').click(); await p.waitForFunction(() => /există deja/.test(document.querySelector('.ac-foaie .err').textContent)); assert.equal(await foaie.locator('[name=nume]').inputValue(), 'Ana Nouă');
    await foaie.locator('[name=user]').fill('ana.noua'); await foaie.locator('[type=submit]').click(); await p.waitForFunction(() => /ana\.noua/.test(document.getElementById('utLista').textContent) && /ana\.noua/.test(document.getElementById('rezParola').textContent));
    // Reactivare și ștergere.
    await rand('x1').click(); await foaie.locator('[data-activ]').click(); await p.waitForFunction(() => !/dezactivat/.test(document.querySelector('[data-om=x1]').textContent)); await foaie.locator('.ut-sterge summary').click(); await foaie.locator('[data-sterge]').click(); await p.click('.qr-modal [type=submit]'); await p.waitForFunction(() => !document.querySelector('[data-om=x1]'));
    await p.click('#multi summary'); await p.fill('#multiText', 'Dan Probă\tV\tParc\tdan.v'); await p.click('#multiVerifica'); p.once('dialog', d => d.accept()); await p.click('#multiCreeaza'); await p.waitForFunction(() => /dan\.v/.test(document.getElementById('utLista').textContent));
    // Ceilalți: meniul lor nu se schimbă.
    await rol(p, 'RL'); m = await meniu(p); assert.ok(m.sus.includes('Acoperire pe ore') && m.sus.includes('Orar general') && !m.rar.length); await p.evaluate(() => acInchideFoaia());
    await rol(p, 'V'); m = await meniu(p); assert.ok(!m.rar.length && !m.sus.includes('Admin') && !m.sus.includes('Orar general')); await p.evaluate(() => { acInchideFoaia(); location.hash = '#/admin'; }); await p.waitForTimeout(300); assert.equal(await p.locator('#utLista').count(), 0);
    await rol(p, 'AE'); m = await meniu(p); assert.equal(m.sus[1], 'Comanda magazinelor'); assert.ok(!m.rar.includes('P&L'));
    console.log('  ' + n + ': în regulă');
  }));
  assert.deepEqual(err, []); await b.close(); console.log('Meniul, orarul și conturile: toate probele au trecut.');
})().catch(e => { console.error(e); process.exit(1); });
