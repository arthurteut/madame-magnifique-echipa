// ---------- Depozitul: ce e de făcut azi, ce acoperă stocul și ce lipsește dintr-o foaie ----------
// Funcții pure, fără pagină și fără rețea: node tools/banc/test_dep.js. Ce e cerut, comandat, sosit și plecat hotărăște baza (dep_ecran, migrarea 0077).
const dpCat = (n, u) => String(Math.round(+n * 1000) / 1000).replace('.', ',') + ' ' + u, dpZi = z => z ? z.slice(8, 10) + '.' + z.slice(5, 7) : '', dpCate = (n, unu, multe) => n === 1 ? unu : `${n} ${n % 100 > 19 || (n && n % 100 === 0) ? 'de ' : ''}${multe}`;
const DP_FEL = { factura: 'Factura', aviz: 'Avizul', bon_fiscal: 'Bonul fiscal' }, dpDoc = x => `${DP_FEL[x.fel]} ${x.numar}`;
const dpLoc = (space, sectie) => space + '|' + (sectie || '');

// Ce acoperă stocul numărat merge direct la predare; restul cere o hotărâre: furnizor sau șofer.
// Marfa sosită pentru alții stă tot în stoc, deci nu se promite de două ori. Stocul nenumărat nu se socotește.
function dpImparte(d) {
  const tinut = {}, hot = [], stoc = [];
  for (const p of d.de_predat) tinut[p.articol] = (tinut[p.articol] || 0) + +p.cantitate;
  for (const h of d.de_hotarat) {
    const liber = h.stoc === null || h.stoc === undefined ? null : Math.max(0, h.stoc - (tinut[h.articol] || 0)), alDepozitului = h.locuri.some(l => l.sectie === 'depozit');
    if (liber !== null && !alDepozitului && liber >= h.total) stoc.push(...h.locuri.map(l => ({ necesar: l.necesar, articol: h.articol, nume: h.nume, cantitate: l.cantitate, unitate: h.unitate, catre: l.space, sectie: l.sectie || null, loc: l.loc, urgent: l.urgent })));
    else hot.push({ ...h, liber });
  }
  return { hot, stoc };
}
// O predare este un loc și un bon, oricâte produse pleacă într-acolo.
function dpPredari(d) {
  const m = new Map();
  for (const p of [...d.de_predat, ...dpImparte(d).stoc]) { const k = dpLoc(p.catre, p.sectie), g = m.get(k) || { cheie: k, space: p.catre, sectie: p.sectie || null, loc: p.loc, urgent: false, linii: [] }; g.linii.push(p); g.urgent = g.urgent || !!p.urgent; m.set(k, g); }
  return [...m.values()].sort((a, b) => b.urgent - a.urgent);
}
// Calea aleasă se bate cu ce e deja pe drum? Atunci baza cere motivul, ca același produs să nu se cumpere de două ori.
const dpDublu = (h, cale) => !!h.deja && (h.deja === 'comandat' || h.deja_cale !== cale);
const dpDeja = h => !h.deja ? '' : h.deja === 'comandat' ? `vine de la furnizor pe ${dpZi(h.deja_zi)}` : h.deja_cale === 'sofer' ? 'e deja pe lista șoferilor' : 'e deja pe comanda către furnizor';

// Cele patru blocuri ale zilei. Un rând = un pas, cu un singur Done în foaia lui; ce nu cere nimic nu apare.
function dpBlocuri(d) {
  const { hot } = dpImparte(d), ziua = +d.zi.slice(8), sub = d.stoc.sub_minim.filter(s => !s.in_drum), cerute = d.cumparaturi.filter(c => c.stare === 'cerut'), urg = n => n ? `${n === 1 ? 'una urgentă' : n + ' urgente'}` : '';
  const faraLunar = ziua >= 25 ? (d.necesar_lunar || []).filter(n => !n.trimis_la) : [];
  return [
    { cheie: 'documente', titlu: 'Recepții și documente', randuri: [
      ...d.receptii.map(r => ({ ce: 'primeste', id: r.comanda, titlu: `Marfa de la ${r.furnizor}`, sub: [r.intarziata ? 'trebuia să vină pe ' + dpZi(r.zi) : '', dpCate((r.linii || []).length, 'un produs', 'produse')].filter(Boolean).join(' · '), semn: r.intarziata ? 'galben' : '' })),
      ...d.documente.filter(x => x.status === 'neconcordanta').map(x => ({ ce: 'corecteaza', id: x.id, titlu: `De corectat: ${dpDoc(x)}`, sub: `${x.furnizor} · ${x.nota}`, semn: 'rosu' })),
      ...(d.cumparaturi_fara_bon.length ? [{ ce: 'bon', id: '', titlu: 'Bonul fiscal al cumpărăturilor', sub: dpCate(d.cumparaturi_fara_bon.length, 'un produs fără bon', 'produse fără bon') }] : []),
      ...d.documente.filter(x => x.status !== 'neconcordanta' && !x.softpro_nr).map(x => ({ ce: 'softpro', id: x.id, titlu: `De trecut în SoftPro: ${dpDoc(x)}`, sub: [x.furnizor, x.diferente].filter(Boolean).join(' · ') }))] },
    { cheie: 'stoc', titlu: 'Stoc și necesare', randuri: [
      ...d.de_lamurit.map(n => ({ ce: 'lamureste', id: n.necesar, titlu: n.articol ? `Cât are 1 ${n.unitate}: ${n.nume}` : `Ce produs este: ${n.nume}`, sub: `${n.loc} · ${dpCat(n.cantitate, n.unitate)}`, semn: n.urgent ? 'rosu' : '' })),
      ...(hot.length ? [{ ce: 'imparte', id: '', titlu: 'De unde vin cererile', sub: [dpCate(hot.length, 'un produs', 'produse'), urg(hot.filter(h => h.urgent).length)].filter(Boolean).join(' · '), semn: hot.some(h => h.urgent) ? 'rosu' : '' }] : []),
      ...(d.de_comandat.length ? [{ ce: 'comanda', id: '', titlu: 'De comandat la furnizor', sub: dpCate(d.de_comandat.length, 'un produs', 'produse') }] : []),
      ...sub.map(s => ({ ce: 'completeaza', id: s.articol, titlu: s.nume, sub: `au rămas ${dpCat(s.cantitate, s.unitate)}, minimul este ${dpCat(s.minim, s.unitate)}`, semn: s.stare === 'rosu' ? 'rosu' : 'galben' })),
      ...faraLunar.map(n => ({ ce: '', id: n.loc, titlu: `Necesarul lunar de la ${n.loc}`, sub: 'nu a venit încă', semn: 'galben' })),
      ...(d.stoc.in_lista ? [{ ce: 'numara', id: '', titlu: 'Numără stocul', sub: d.stoc.nenumarate ? dpCate(d.stoc.nenumarate, 'un produs nenumărat', 'produse nenumărate') : '' }] : [])] },
    { cheie: 'cumparaturi', titlu: 'Cumpărături șoferi', randuri: [
      ...(cerute.length ? [{ ce: 'aloca', id: '', titlu: 'De dat șoferului', sub: dpCate(cerute.length, 'un produs', 'produse') }] : []),
      ...d.cumparaturi.map(c => ({ ce: c.stare === 'cumparat' ? '' : 'linie', id: c.linie, titlu: `${c.nume}, ${dpCat(c.stare === 'cumparat' ? c.sosit : c.cantitate, c.unitate)}`, stare: { cerut: 'Cerut', alocat: 'Alocat', cumparat: 'Cumpărat' }[c.stare],
        sub: [c.stare === 'cerut' ? '' : c.sofer, c.stare === 'alocat' && c.zi !== d.zi ? dpZi(c.zi) : '', c.stare === 'cumparat' ? '' : dpPentru(c.pentru)].filter(Boolean).join(' · '), semn: c.stare !== 'cumparat' && (c.pentru || []).some(p => p.urgent) ? 'rosu' : c.stare === 'cumparat' ? 'gata' : '' }))] },
    { cheie: 'predari', titlu: 'Predări din depozit', randuri: [
      ...dpPredari(d).map(g => ({ ce: 'preda', id: g.cheie, titlu: g.loc, sub: dpCate(g.linii.length, 'un produs', 'produse'), semn: g.urgent ? 'rosu' : '' })),
      ...d.predari_azi.map(p => ({ ce: '', id: p.bon, titlu: `${p.catre}, bon ${p.bon}`, sub: dpCate(p.produse, 'un produs', 'produse'), stare: p.primit_la ? 'Primit' : p.preluat_la ? 'Pe drum' : p.cu_sofer ? 'Așteaptă șoferul' : 'Predat', semn: 'gata' }))] }
  ];
}
const dpPentru = L => (L || []).map(p => p.loc).filter((x, i, a) => a.indexOf(x) === i).join(', ');

// Ce lipsește; gol = poate pleca. Textul spune ce urmează, fără vină.
const dpBonBun = s => /^\d{3,20}$/.test(String(s || '').replace(/[\s.]/g, ''));
function dpLipsaDoc(v) {
  if (!v.fel) return ['Alege ce document este.', 'fel'];
  if (String(v.furnizor || '').trim().length < 2) return ['Scrie furnizorul.', 'furnizor'];
  if (v.fel !== 'bon_fiscal' && !/^(ro)?\d{2,10}$/i.test(String(v.cui || '').replace(/\s/g, ''))) return ['Scrie codul fiscal al furnizorului. Este pe document.', 'cui'];
  if (!String(v.numar || '').trim()) return ['Scrie numărul documentului.', 'numar'];
  if (!v.data) return ['Alege data documentului.', 'data'];
  if (v.fel !== 'aviz' && !v.total) return ['Scrie totalul cu TVA.', 'total'];
  return null;
}
// Recepția, un lucru pe ecran: întâi fiecare produs, apoi documentul. Fără nimic sosit nu există document, iar un document deja scris nu se mai cere.
function drPasi(r, v, ctx = {}) {
  const Q = r.linii.map(l => 'q-' + l.linie), nimic = r.linii.every(l => v.q[l.linie] === 0); if (ctx.scris) return [...Q, 'trimite']; if (nimic) return [...Q, 'nimic'];
  return [...Q, 'fel', ...(ctx.cui ? [] : ['cui']), 'numar', 'data', ...(v.fel === 'factura' ? ['total', 'scadenta', ...(ctx.avize ? ['avize'] : [])] : []), 'poza'];
}
function drLipsa(pas, v, r) {
  if (pas.startsWith('q-')) { const n = v.q[pas.slice(2)]; return n === null || n === undefined || !(n >= 0) ? 'Scrie cât a venit. Dacă nu a venit, apasă „N-a venit”.' : ''; }
  if (['fel', 'furnizor', 'cui', 'numar', 'data', 'total'].includes(pas)) { const x = dpLipsaDoc({ fel: 'factura', furnizor: 'xx', cui: '12', numar: '1', data: '2027-01-01', total: 1, [pas]: v[pas] }); return x ? x[0] : ''; }
  return '';
}
// Documentul nou și bonul fiscal, câte un rând de pe hârtie. Furnizorul știut își aduce codul fiscal; bonul nu are cod.
const dcPasi = (v, ctx = {}) => [...(ctx.fel ? [] : ['fel']), 'furnizor', ...(v.fel === 'bon_fiscal' || ctx.cui ? [] : ['cui']), 'numar', 'data', ...(v.fel && v.fel !== 'aviz' ? ['total'] : []), ...(v.fel === 'factura' ? ['scadenta', ...(ctx.avize ? ['avize'] : [])] : []), 'poza'];
const dcBonPasi = (v, ctx = {}) => ctx.scris ? ['l', 'trimite'] : ['l', ...(ctx.bonuri ? ['care'] : []), ...(ctx.bonuri && v.care && v.care !== 'nou' ? [] : dcPasi({ fel: 'bon_fiscal' }, { fel: true }))];
// Predarea: întâi cât pleacă din fiecare produs, apoi bonul. Dacă nu pleacă nimic, nu există bon.
const dpPredaPasi = (linii, v) => [...linii.map(l => 'q-' + l.necesar), linii.every(l => v.q[l.necesar] === 0) ? 'nimic' : 'bon'];
// Din stoc, necerut: locul, apoi produs și cantitate, pe rând, apoi bonul.
const dpStocPasi = v => ['loc', ...v.linii.flatMap((l, i) => ['a-' + i, 'c-' + i]), 'bon'];
function dpPredaLipsa(pas, v) {
  const [k, i] = pas.split('-'); if (k === 'q') return v.q[i] >= 0 && v.q[i] !== null ? '' : 'Scrie cât pleacă. Dacă nu pleacă acum, apasă „Nu pleacă acum”.'; if (pas === 'loc') return v.loc ? '' : 'Alege unde merge.';
  if (k === 'a') return v.linii[i].articol ? '' : 'Alege produsul.'; if (k === 'c') return v.linii[i].cantitate > 0 ? '' : 'Scrie cât pleacă.'; return pas === 'bon' && !dpBonBun(v.bon) ? dpLipsaPreda([{ cantitate: 1 }], v.bon)[0] : '';
}
// Celelalte foi ale depozitului, tot un lucru pe ecran.
const dpNumaraPasi = (A, v) => { const L = A.map(a => 'q-' + a.id), i = L.indexOf(v.pana); return i < 0 ? L : L.slice(0, i + 1); };      // „pana”: omul s-a oprit aici
const dpImpartePasi = (H, v) => H.flatMap(h => ['c-' + h.articol, ...(dpDublu(h, v.c[h.articol]) && ['furnizor', 'sofer'].includes(v.c[h.articol]) ? ['m-' + h.articol] : [])]);
const dpComandaPasi = v => ['furnizor', 'l', ...v.l.map(l => 'q-' + l), 'zi'];
const dpProdusPasi = (v, are) => [...(are ? ['id'] : []), ...(v.id && v.id !== 'nou' ? [] : ['nume', 'tip', 'um']), 'minim'];
const dpLamurestePasi = (v, n) => [...(n.articol ? [] : ['articol', ...(v.articol === 'nou' ? ['nume', 'tip', 'um'] : [])]), ...(n.articol || v.cere ? ['factor'] : [])];
// La corectură se trec numai rândurile greșite; ce lipsește de pe document se cere oricum.
const DC_RANDURI = ['furnizor', 'cui', 'numar', 'data', 'total', 'scadenta'], dcRanduri = fel => DC_RANDURI.filter(r => !(r === 'cui' && fel === 'bon_fiscal' || r === 'total' && fel === 'aviz' || r === 'scadenta' && fel !== 'factura'));
const dcCorectPasi = v => ['ce', ...dcRanduri(v.fel).filter(r => v.ce.includes(r) || drLipsa(r, v.doc))];
const dcVerificaPasi = (v, faraScadenta) => ['vezi', ...(v.nu ? ['nota'] : faraScadenta ? ['scadenta'] : [])];
// Cât a venit față de cât s-a comandat. Gol = încă nu e numărat, deci nu se spune nimic.
function drStare(l, n) { if (n === null || n === undefined || !(n >= 0)) return null; const d = Math.round((n - l.cantitate) * 1000) / 1000; return !d ? ['verde', 'Cât ai comandat'] : ['galben', d < 0 ? `Lipsesc ${dpCat(-d, l.unitate)}` : `Cu ${dpCat(d, l.unitate)} mai mult`]; }
const drDiferente = (r, v) => r.linii.map(l => ({ l, s: drStare(l, v.q[l.linie]) })).filter(x => x.s && x.s[0] !== 'verde').map(x => `${x.l.nume}: ${x.s[1].charAt(0).toLowerCase() + x.s[1].slice(1)}`);
const dpLipsaPreda = (linii, bon) => !linii.length ? ['Alege ce pleacă.', ''] : (l => l ? [`Scrie cât pleacă: ${l.nume}.`, 'q-' + l.cheie] : !dpBonBun(bon) ? ['Scrie numărul bonului de transfer. Fără bon nu pleacă nimic.', 'bon'] : null)(linii.find(x => !(x.cantitate > 0)));
const nsStare = n => n.stadiu === 'trimis' ? 'Trimis' : n.stadiu === 'preluat' ? 'Preluat' : n.stadiu === 'plecat' ? 'Plecat' + (n.bon ? ', bon ' + n.bon : '') : n.stadiu === 'în depozit' ? 'În depozit' : (n.stadiu === 'la șofer' ? 'La șofer' : 'La furnizor') + (n.zi ? ', ' + dpZi(n.zi) : '');
// Același produs scris de două ori pe cerere se adună numai dacă are aceeași unitate; altfel rămâne cum l-a scris omul.
function nsAdauga(L, l) { const k = x => String(x.nume).trim().toLowerCase() + '|' + x.unitate, i = L.findIndex(x => k(x) === k(l)); return i < 0 ? [...L, l] : L.map((x, j) => j === i ? { ...x, ...l, cantitate: Math.round((x.cantitate + l.cantitate) * 1000) / 1000, urgent: x.urgent || l.urgent } : x); }
if (typeof module !== 'undefined') module.exports = { dpCat, dpCate, dpImparte, dpPredari, dpDublu, dpDeja, dpBlocuri, dpLipsaDoc, drPasi, dcPasi, dcBonPasi, dpNumaraPasi, dpImpartePasi, dpComandaPasi, dpProdusPasi, dpLamurestePasi, dcRanduri, dcCorectPasi, dcVerificaPasi, dpPredaPasi, dpStocPasi, dpPredaLipsa, drLipsa, drStare, drDiferente, dpLipsaPreda, dpBonBun, nsStare, nsAdauga };
