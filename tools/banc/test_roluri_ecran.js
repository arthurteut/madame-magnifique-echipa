// Niciun cod de rol nu se vede pe ecran: trece prin pagini, pe fiecare rol din previzualizare. node tools/banc/test_roluri_ecran.js
const { chromium } = require('/opt/node22/lib/node_modules/playwright'), fs = require('fs'), path = require('path'), { execFileSync } = require('child_process'), os = require('os');
// Pagina de probă din test_admin.js: aceeași previzualizare, dar cu toate paginile deschise și cu conturi și ture inventate. HTML=<fișier> o înlocuiește.
const F = process.env.HTML || path.join(os.tmpdir(), 'roluri-proba.html'); if (!process.env.HTML) execFileSync('node', [path.join(__dirname, 'test_admin.js')], { env: { ...process.env, SCRIE: F, POZE: '' }, stdio: 'ignore' });
const H = fs.readFileSync(F, 'utf8');
const PAG = ['acum', 'orar', 'acoperire', 'echipa', 'echipa?tab=oameni', 'echipa?tab=program', 'admin', 'admin?tab=drepturi', 'admin?tab=cursuri', 'admin?tab=progres', 'admin?tab=documente', 'activitate', 'agenda', 'agenda?lista=1', 'bilant', 'comenzi', 'contacte', 'evenimente', 'fabrica', 'ghid', 'ghidul-meu', 'ghiduri', 'inchidere', 'mesaje', 'orarul-meu', 'pontaje', 'proceduri', 'progres', 'roluri', 'r/RL', 'r/V', 's/centru', 's/centru?rol=V', 's/laborator', 'semnalari', 'standarde', 'tablou', 'tura', 'zi', 'rebut', 'note', 'academia-azi', 'bonus', 'cursuri', 'livrari', 'marfa', 'firma', 'cifre', 'recomandari', 'jurnal'];
const COD = /(?<![\p{L}\d_.&-])(RL|SP|DEP|GD|LOG|EC|ADM|CB2B|GM|AE|DP|PPT|PCF|PBR|PBP|BRT|MKT|PP \+ B)(?![\p{L}\d_-])|[(·] ?V(?=[)\s·]|$)/u;
(async () => {
  const b = await chromium.launch(), rau = new Map();
  const c0 = await b.newContext(), p0 = await c0.newPage(); await c0.route('**/*', r => r.request().url() === 'http://demo.test/' ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: H }) : r.abort()); await p0.goto('http://demo.test/');
  const roluri = await p0.evaluate(() => [...document.querySelector('#demoRol').options].map(o => o.value).filter(v => !['prima', 'slab', 'acces', 'primul', 'reia'].includes(v))); await c0.close();
  await Promise.all(roluri.map(async rol => {
    const c = await b.newContext({ viewport: { width: 1280, height: 900 }, locale: 'ro-RO' }), p = await c.newPage(); p.setDefaultTimeout(15000);
    await c.route('**/*', r => r.request().url() === 'http://demo.test/' ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: H }) : r.abort()); await p.goto('http://demo.test/');
    await p.waitForFunction(() => typeof ME !== 'undefined' && !!ME); await p.selectOption('#demoRol', rol); await p.waitForFunction(r => ME && ME.role_code === r, rol); await p.waitForTimeout(400);
    for (const a of PAG) {
      await p.evaluate(a => { location.hash = '#/' + a; }, a); await p.waitForTimeout(450);
      const L = await p.evaluate(() => { document.querySelectorAll('details').forEach(d => { d.open = true; }); return [...document.querySelectorAll('body *')].filter(x => !x.closest('#demoRol, script, style, [class*=demo]') && x.checkVisibility() || x.tagName === 'OPTION' && !x.closest('#demoRol')).flatMap(x => [...x.childNodes].filter(n => n.nodeType === 3 && n.data.trim()).map(n => n.data.trim())); });
      for (const t of L) if (COD.test(t)) { const k = t.slice(0, 90); rau.set(k, (rau.get(k) || new Set()).add(a + ' ' + rol)); }
    }
    await c.close();
  }));
  await b.close();
  for (const [t, u] of rau) console.log(JSON.stringify(t), '|', [...u].slice(0, 3).join(', '));
  if (rau.size) { console.log(`Au rămas ${rau.size} texte cu cod.`); process.exit(1); } console.log(`Niciun cod de rol pe ecran: ${PAG.length} pagini, ${roluri.length} roluri.`);
})().catch(e => { console.error(e); process.exit(1); });
