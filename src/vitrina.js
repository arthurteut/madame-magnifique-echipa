// ---------- Comanda magazinelor ----------
// Mai multe locuri, după dreptul dat de baza de date (vitrina_rol): magazinul scrie ce a primit și ce a rămas (cardul din „Acum”),
// cine aprobă are un card în coada de decizii, iar cine conduce agentul are pagina #/comanda-agent.
// Fără funcția vitrina_rol în bază, VT_ROL rămâne gol și nimic din toate acestea nu se vede. Regulile de calcul stau în bază, nu aici.
let VT_ROL = '', VT = null, VT_PR = null;
// Rolul în lanțul producției, din productie_rol: are comutatorul lui, separat de comanda magazinelor. Gol: nimic din producție nu se vede.
let PR_ROL = '';
const vtNr = x => cmdNr(x), vtProcent = (a, b) => b > 0 ? Math.round(a / b * 100) + '%' : '—';
const vtSuma = (L, f) => L.reduce((s, x) => s + (+f(x) || 0), 0);

// ----- Magazinul: cardul din „Acum” -----
function vtCard(p) {
  const primit = p.ce === 'primit', camp = l => { const v = primit ? l.cantitate : l.ramas;
    return `<label class="ac-rand vt-camp"><b>${esc(l.produs)}${primit ? '' : `<small>primit ${vtNr(l.cantitate)}</small>`}</b><input class="field vt-nr" data-id="${esc(l.id)}" type="text" inputmode="decimal" autocomplete="off" aria-label="${esc(l.produs)}, ${esc(l.unitate)}" value="${v === null || v === undefined ? '' : esc(vtNr(v))}"></label>`; };
  return acCap(p, primit ? 'Marfa de azi' : 'Înainte de închidere', p.titlu, primit ? 'Schimbă doar ce nu se potrivește cu ce ai în față.' : 'Numără fiecare produs. Dacă nu a rămas nimic, scrie 0.')
    + `<form data-ac-form novalidate><div class="ac-lista">${p.linii.map(camp).join('')}</div><button class="ac-btn" type="submit" data-ac="da">Done</button></form>`;
}
function vtSalveaza(p) {
  const linii = []; let gresit = null, pesteCat = null;
  for (const i of document.querySelectorAll('#acCorp .vt-nr')) {
    const x = i.value.trim().replace(',', '.'), l = p.linii.find(y => String(y.id) === i.dataset.id), ok = /^\d{1,4}(\.\d{1,2})?$/.test(x);
    i.setAttribute('aria-invalid', String(!ok)); if (!ok) { gresit = gresit || i; continue; }
    if (p.ce === 'ramas' && +x > +l.cantitate) pesteCat = pesteCat || i;
    linii.push({ id: l.id, cantitate: +x });
  }
  if (gresit) { toast('Scrie un număr la fiecare produs.', true); gresit.focus(); return; }
  // Mai mult decât a intrat e aproape mereu o greșeală de scris; dacă e adevărat, al doilea Done trece.
  if (pesteCat && pesteCat.dataset.vazut !== pesteCat.value) { pesteCat.dataset.vazut = pesteCat.value; pesteCat.setAttribute('aria-invalid', 'true'); toast('La un produs a rămas mai mult decât ai primit. Verifică și apasă din nou Done.', true); pesteCat.focus(); return; }
  if (document.activeElement) document.activeElement.blur();
  const loc = AC.s.loc, camp = p.ce === 'primit' ? 'cantitate' : 'ramas';
  return acSalveaza(() => acRpc('vitrina_salveaza', { p_space: loc, p_ce: p.ce, p_linii: linii }), () => {
    const v = AC.s.vitrina; for (const n of linii) { const l = v.linii.find(y => y.id === n.id); if (l) l[camp] = n.cantitate; } v[p.ce + '_gata'] = true; acSpune('Salvat.');
    acInapoi({ et: 'Salvat', fa: async () => { await acRpc('vitrina_anuleaza', { p_space: loc, p_ce: p.ce }); AC.s.vitrina[p.ce + '_gata'] = false; AC.fortat = p.id; } });
  });
}

// ----- Cine aprobă: numai diferențele față de comanda fixă -----
const vtSchimbare = l => `<div class="ac-rand vt-dif"><b>${esc(l.produs)}<small>${esc(l.motiv)}</small></b><span>${vtNr(l.fix)} → <strong>${vtNr(l.propus)}</strong></span></div>`;
const vtDecizie = x => x.schimbari ? prDecizieHtml(x) : `${x.magazine.map(m => `<h3 class="ac-et vt-mag">${esc(m.nume)}</h3><div class="ac-lista">${m.linii.map(vtSchimbare).join('')}</div>`).join('')}
  ${x.magazine.length ? '<p class="ac-text">Restul rămâne ca în comanda fixă.</p>' : ''}${x.plan ? prDecizieHtml(x) : ''}<p class="ac-text">Fără Done până diseară, pleacă comanda fixă.</p>`;

// ----- Lanțul producției: comenzi → total → creme → cumpărături → fișa artizanului -----
// Calculul stă în productie-motor.js. productie_date dă comenzile, rețetele, stocul și ce s-a văzut la fiecare Done; fără ea, nimic din toate acestea nu apare.
const prDe = n => n % 100 >= 20 || (n && n % 100 === 0) ? ' de' : '';
const prBucati = n => n === 1 ? 'o bucată' : `${vtNr(n)}${Number.isInteger(n) ? prDe(n) : ''} bucăți`;
const prCat = (n, fel) => { const m = Math.abs(n); return fel === 'g' ? (m >= 1000 ? vtNr(m / 1000) + ' kg' : vtNr(m) + ' g') : fel === 'ml' ? (m >= 1000 ? vtNr(m / 1000) + ' l' : vtNr(m) + ' ml') : `${vtNr(m)} ${fel || 'buc'}`; };
const prNumeZi = z => z === ziLocala() ? 'azi' : z === plusZile(ziLocala(), 1) ? 'mâine' : new Intl.DateTimeFormat('ro-RO', { weekday: 'long', timeZone: 'UTC' }).format(new Date(z + 'T12:00:00Z'));
const prSi = L => L.length > 1 ? L.slice(0, -1).join(', ') + ' și ' + L[L.length - 1] : L.join('');
// Zilele acoperite: „de mâine până vineri” numai dacă nu lipsește niciuna între ele.
const prZileText = Z => Z.length > 2 && Z.every((z, i) => !i || z === plusZile(Z[i - 1], 1)) ? `de ${prNumeZi(Z[0])} până ${prNumeZi(Z[Z.length - 1])}` : 'pentru ' + prSi(Z.map(prNumeZi));
const prRand = (nume, sub, val, c = '') => `<div class="ac-rand vt-pr ${c}"><b>${esc(nume)}${sub ? `<small>${esc(sub)}</small>` : ''}</b><span>${esc(val)}</span></div>`;
const PR_AMP = { artizan: ['urgent', 'umplere', 'creme'], gestiune: ['furnizor'], sofer: ['magazin'], magazin: ['local'] };

// Planurile de care are nevoie omul, cu ce e gata și ce s-a schimbat. d: { azi, space_id, intrare, responsabili, gata: { ce: { zi, vazut, de, la } } }
function prCitita(d) {
  const ce = PR_AMP[PR_ROL] || [], lista = PR_ROL === 'gestiune' || PR_ROL === 'sofer', inchisa = lista ? prUltimaLista(d.intrare, d.azi) : null;
  let plan = lista ? prPlanLista(d.intrare, inchisa) : prPlanAzi(d.intrare, d.azi);
  if (!plan) plan = prPlan({});      // fără zilele de listă în setări
  if (PR_ROL === 'magazin') plan = { ...plan, local: plan.local.filter(c => c.dest === 'm:' + d.space_id) };
  const s = { d, plan, zi: inchisa || d.azi, listaAzi: inchisa === d.azi, responsabili: d.responsabili || [], rol: PR_ROL, stari: {} };
  s.reia = () => { for (const k of ce) s.stari[k] = prStare(plan, k, prVazut(d, k, s.zi)); s.probleme = prDeFacut(d, PR_ROL); }; s.reia(); return s;
}
const prVazut = (d, ce, zi) => { const g = (d.gata || {})[ce]; return g && g.zi === zi ? g.vazut : null; };

const prIng = L => L.map(i => `<div class="vt-ing"><b>${esc(i.nume)}</b><span>${prCat(i.n, i.fel)}</span></div>`).join('');
const prCrema = c => `<section class="ac-lista vt-crema">${prRand(c.nume, c.dif || (c.local ? '' : prZileText(c.zile)), (c.dif ? '+' : '') + prCat(c.n || c.necesar, 'g'), 'vt-cap2')}${c.lipsa ? `<p class="vt-met vt-lipsa">Nu se poate cântări: ${esc(c.lipsa)}.</p>` : c.n ? prIng(c.ing) + (c.metoda ? `<p class="vt-met">${esc(c.metoda)}</p>` : '') : '<p class="vt-met">Ajunge ce e făcut.</p>'}</section>`;
const prLinie = l => prRand(l.nume, [l.faraReteta ? 'fără rețetă de umplere' : '', ...l.umpleri.map(u => `${u.nume}${u.g ? ' ' + vtNr(u.g) + '\u00a0g' : ''}${u.local ? ', se pune în magazin' : ''}`)].filter(Boolean).join(' · '), l.unitate === 'buc' ? vtNr(l.n) : `${vtNr(l.n)} ${l.unitate}`).replace(esc(l.nume), esc(l.nume) + (l.varianta ? `<em>${esc(l.varianta)}</em>` : ''));
const prDest = (d, toate) => { const L = d.linii.filter(l => toate || !l.simplu); return L.length ? `<h2 class="ac-et vt-mag">${esc(d.nume)}${d.fixa ? ' · comanda fixă' : ''}</h2><div class="ac-lista">${L.map(prLinie).join('')}</div>` : ''; };
// Numai diferența: cât era, cât e, cât în plus sau în minus.
const prDif = L => !L.length ? '' : `<div class="ac-lista">${L.map(s => prRand(s.nume, [s.unde, `${prCat(s.vechi, s.fel)} → ${prCat(s.nou, s.fel)}`].filter(Boolean).join(' · '), (s.plus > 0 ? '+' : '−') + prCat(s.plus, s.fel))).join('')}</div>`;

// ----- Ce lipsește: cui îi revine, pentru ce, până când -----
const PR_ET = { crema: 'Crema lipsește', reteta: 'De completat', gramaj: 'De completat', baza: 'De completat', setare: 'De completat', stoc: 'Stoc de corectat', stocIng: 'Stoc de corectat', sursa: 'Fără sursă', netrimisa: 'Comanda de mâine', comanda: 'Comanda de mâine' };
const PR_CINE = { artizan: 'artizanul', gestiune: 'gestiunea', birou: 'biroul' };
const prPana = t => t.zi <= ziLocala() ? (t.parte === 'seara' ? 'până diseară' : 'acum') : 'până ' + (t.zi === plusZile(ziLocala(), 1) ? (t.parte === 'seara' ? 'mâine seară' : 'mâine dimineață') : `${prNumeZi(t.zi)} ${t.parte}`);
const prCui = p => prSi(p.cui.map(c => PR_CINE[c] || (p.locuri.length === 1 ? 'responsabilul' : 'responsabilii')));
const prMare = t => t.charAt(0).toUpperCase() + t.slice(1);
const prLipsaRanduri = q => { const r = (et, v) => v ? `<div class="ac-rand vt-pr vt-pt"><b><small>${et}</small>${esc(v)}</b></div>` : '';
  return `<div class="ac-lista">${r('Pentru', q.produse.filter(x => x !== q.nume).join(', '))}${r('Unde', q.fel === 'netrimisa' ? '' : q.locuri.join(', '))}${r('Când', prPana(q.pana))}</div>`; };
const prLipsaCard = p => { const q = p.problema; return acCap(p, PR_ET[q.fel] || 'Comandă neclară', q.nume, q.ce ? esc(prMare(q.ce)) + '.' : '') + prLipsaRanduri(q) + '<button class="ac-btn" type="button" data-ac="da">Done</button>'; };
// Contul biroului B2B care are ecranul conducerii: aceleași probleme, în coada lui de hotărâri, cu Done și „Anulează”. În umbră, nimic.
const prBirou = d => !d || !d.pornit ? [] : prDeFacut(d, 'birou').filter(q => !q.rezolvat).map(q => ({ org: 'productie', sursa: 'productie', id: 'lipsa|' + q.k, azi: d.azi, problema: q, eticheta: PR_ET[q.fel] || 'Comandă neclară', titlu: q.nume, text: q.ce ? prMare(q.ce) + '.' : '' }));
// Pentru patron și control: doar de citit, cine se ocupă și dacă s-a rezolvat.
const prProblemeRanduri = L => L.map(p => prRand(p.nume, `${p.ce ? p.ce + ' · ' : ''}${p.rezolvat ? p.rezolvat.de || prCui(p) : `${prCui(p)} · ${prPana(p.pana)}`}`, p.rezolvat ? 'rezolvat' : 'deschis', p.rezolvat ? 'vt-ok' : '')).join('');
const prDeRezolvat = n => n === 1 ? 'Un lucru de rezolvat' : `${n}${prDe(n)} lucruri de rezolvat`;
function prProblemeHtml(L) {
  const n = L.filter(p => !p.rezolvat).length; if (!L.length) return '';
  return `<details class="vt-tabel vt-lant vt-info" data-d="pr-probleme"><summary>${prRand(n ? prDeRezolvat(n) : 'Totul e rezolvat', '', '')}</summary>${prProblemeRanduri(L)}</details>`;
}
// Alarma de seară nu cuprinde ce rezolvă numai biroul: acelea rămân în coada lui, până la Done. În lista de mai sus se văd și ele.
const prAlarmaHtml = L => { const N = prNerezolvate(L, Date.now() >= Date.parse(laOra(ziLocala(), AC_SEARA))).filter(p => p.cui.some(c => c !== 'birou')); return N.length ? `<section class="vt-alarma"><h2 class="ac-et">Nerezolvat până seara</h2><div class="ac-lista">${prProblemeRanduri(N)}</div></section>` : ''; };

function prCard(p) {
  if (p.ce === 'lipsa') return prLipsaCard(p);
  const s = AC.s.productie, P = s.plan, done = '<button class="ac-btn" type="button" data-ac="da">Done</button>', ce = p.ce, lista = ce === 'furnizor' || ce === 'magazin';
  if (p.schimbari) {
    const plus = PR_CREME.includes(ce) ? p.schimbari.filter(x => x.plus > 0).map(x => { const c = P[ce].find(y => y.k === x.k); return c && { ...c, dif: `${prCat(x.vechi, 'g')} → ${prCat(x.nou, 'g')}`, n: x.plus, ing: prParte(s.d.intrare, c.id, x.plus) }; }).filter(Boolean) : [];
    return acCap(p, { urgent: 'Crema care lipsește', creme: 'Cremele de azi', umplere: 'De umplut', local: 'De preparat azi', furnizor: 'Comanda la furnizori', magazin: 'Cumpărături' }[ce], p.titlu, 'Restul rămâne cum ai făcut.') + prDif(p.schimbari.filter(x => !plus.some(c => c.k === x.k))) + plus.map(prCrema).join('') + done;
  }
  if (PR_CREME.includes(ce)) return acCap(p, { urgent: 'Înainte de umplut', creme: 'După umplut', local: 'Se face în magazin' }[ce], p.titlu) + P[ce].filter(c => c.n > 0 || c.lipsa).map(c => prCrema(ce === 'local' ? { ...c, local: true } : c)).join('') + done;
  if (ce === 'umplere') return acCap(p, 'Dimineața', p.titlu) + P.umplere.filter(d => d.zi === P.zi).map(d => prDest(d)).join('') + done;
  return acCap(p, lista && s.listaAzi ? 'Diseară' : 'Lista de ' + prNumeZi(s.zi), p.titlu, `Pentru ce se produce de ${esc(prNumeZi(P.lista.de))} până ${esc(prNumeZi(P.lista.pana))}. Ce e în stoc nu mai apare.`)
    + `<div class="ac-lista">${P[ce].map(i => prRand(i.nume, '', prCat(i.n, i.fel))).join('')}</div>` + done;
}
// Done pe o comandă neclară trimite înapoi liniile de pe card; baza le închide numai pe acelea. PN001: comenzile s-au schimbat, deci ecranul se citește din nou.
const prSchimbat = e => e && e.code === 'PN001';
async function prLinieGata(q, space) {
  if (!Array.isArray(q.chei)) throw Object.assign(new Error('Comenzile neclare nu s-au putut citi. Încearcă din nou.'), { code: 'PN001' });
  const { data, error } = await SB.rpc('productie_neclar_gata', { p_ce: 'lipsa|' + q.k, p_space: space || null, p_chei: q.chei }); if (error) throw error; return data;
}
function prGataLinie(p) {
  const d = AC.s.productie.d, q = p.problema, pune = (s, x) => { if (Array.isArray(s.d.neclare)) { s.d.neclare = s.d.neclare.map(y => y.k === q.k && y.cui.includes(PR_ROL) ? { ...y, rezolvat: x } : y); s.reia(); } };
  return acSalveaza(async () => { try { return await prLinieGata(q, d.space_id); } catch (e) { if (prSchimbat(e)) { AC.ocupat = false; AC.scris = 0; await incarcaAcum(); } throw e; } }, nr => {
    pune(AC.s.productie, true); acSpune('Salvat.');
    if (nr) acInapoi({ et: 'Salvat', fa: async () => { await acRpc('productie_neclar_anuleaza', { p_id: nr }); pune(AC.s.productie, false); AC.fortat = p.id; } });
  });
}
function prGata(p) {
  if (p.problema && PR_LINII.includes(p.problema.fel)) return prGataLinie(p);
  const s = AC.s.productie, q = p.problema, ce = q ? 'lipsa|' + q.k : p.ce, zi = q ? s.d.azi : s.zi, vechi = s.d.gata[ce], vazut = q ? { nume: q.nume, ce: q.ce } : prAmprenta(s.plan, ce, prVazut(s.d, ce, s.zi)), a = { p_zi: zi, p_ce: ce, p_space: s.d.space_id || null };
  return acSalveaza(() => acRpc('productie_gata', { ...a, p_vazut: vazut }), () => {
    s.d.gata[ce] = { zi, vazut }; s.reia(); acSpune('Salvat.');
    acInapoi({ et: 'Salvat', fa: async () => { await acRpc('productie_anuleaza', a); const x = AC.s.productie; if (vechi) x.d.gata[ce] = vechi; else delete x.d.gata[ce]; x.reia(); AC.fortat = p.id; } });
  });
}

// ----- Patronul: totul în cardul comenzii de mâine, cu același Done -----
// Pregătește cardul. După aprobare rămâne doar dacă s-a schimbat ceva; întoarce false când nu mai are ce arăta.
// Cât timp magazinele au schimbări neaprobate, cardul rămâne întreg, chiar dacă producția a primit deja un Done.
function prDecizie(x) {
  if (x.sursa !== 'comanda' || !x.productie) return true;
  const { intrare, azi, zi, vazut } = x.productie; x.plan = prPlanMaine(intrare, zi); x.liste = prListe(intrare, azi); x.schimbari = null;
  if (vazut && !x.magazine.length) { x.schimbari = prSchimbari(x.plan, 'aproba', vazut); x.titlu = 'S-a schimbat după Done'; return x.schimbari.length > 0; }
  if (!x.magazine.length) x.titlu = 'Patiseria de mâine';
  return true;
}
// Lista închisă ultima și cea care urmează.
const prListe = (intrare, azi) => { const u = prUltimaLista(intrare, azi), L = prPlanLista(intrare, u); return !L ? [] : [L, prPlanLista(intrare, L.lista.urmatoarea)]; };
const prZiStoc = z => z ? 'stoc din ' + cdZiua(z + 'T12:00:00Z') : 'stoc fără dată';
const prStocHtml = P => { const L = [...new Map(P.flatMap(p => p.dinStoc.map(i => [i.k, i]))).values()]; return L.length ? `<h3 class="ac-et vt-mag">Scoase din listă, sunt în stoc</h3><div class="ac-lista">${L.map(i => prRand(i.nume, prZiStoc(i.stocZi), prCat(i.stoc, i.fel))).join('')}</div>` : ''; };
const prTotal = (P, k) => vtSuma(P.totaluri.filter(t => t.zi === P.zi && t.unitate === 'buc'), t => t[k]);
function prDecizieHtml(x) {
  const P = x.plan, S = x.schimbari;
  if (S) return `${prDif(S.slice(0, 6))}${S.length > 6 ? `<p class="ac-text">și încă ${S.length - 6}</p>` : ''}`;
  const T = P.totaluri.filter(t => t.zi === P.zi);
  return `<h3 class="ac-et vt-mag">Mâine, în total</h3><div class="ac-lista">${prRand('Patiserie', `magazine ${vtNr(prTotal(P, 'magazine'))} · clienți ${vtNr(prTotal(P, 'clienti'))}`, prBucati(prTotal(P, 'total')))}</div>
    <details class="ac-detalii"><summary>Pe produse</summary><div class="ac-lista">${T.map(t => prRand(t.nume, Object.entries(t.variante).map(([v, n]) => `${vtNr(n)} ${v}`).join(' · '), t.unitate === 'buc' ? vtNr(t.total) : `${vtNr(t.total)} ${t.unitate}`)).join('')}</div>${prStocHtml(x.liste)}</details>`;
}

// ----- Controlul: tot lanțul, doar de citit, în pagina agentului -----
function prControl(d) {
  const x = d.intrare, P = prPlanMaine(x, d.zi), azi = prPlanAzi(x, d.azi), L = prListe(x, d.azi), ziua = P.umplere.filter(u => u.zi === P.zi), T = P.totaluri.filter(t => t.zi === P.zi), B = P.baze.filter(b => b.zi === P.zi), g = d.gata || {};
  const stare = (plan, ce, zi) => { const q = g[ce]; if (!q || q.zi !== zi) return 'fără Done'; const n = prSchimbari(plan, ce, q.vazut).length; return `Done: ${q.de}${n ? (n === 1 ? ' · o schimbare după' : ` · ${n}${prDe(n)} schimbări după`) : ''}`; };
  // Valorile presupuse se văd ca atare până le confirmă omul: pierderea, ziua în care vine marfa, cremele mutate pe altă zi.
  const S = { ...PR_SETARI, ...x.setari }, nesigur = S.de_confirmat || [], deConf = da => da ? ', de confirmat' : '', mutate = (S.sarje_zile || []).filter(z => z.de_confirmat), sosire = S.sosire === 1 ? 'a doua zi' : S.sosire ? `după ${S.sosire}${prDe(S.sosire)} zile` : 'în aceeași zi';
  const presupus = [...(nesigur.includes('pierdere') ? [['Pierdere la creme', '', vtNr(S.pierdere) + '%']] : []), ...(nesigur.includes('sosire') ? [['Marfa comandată vine', '', sosire]] : []), ...mutate.filter(z => z.face >= d.azi && z.zile.length).map(z => ['Creme făcute ' + cdZiua(z.face + 'T12:00:00Z'), 'pentru ' + prSi(z.zile.map(y => cdZiua(y + 'T12:00:00Z'))), 'propunere'])];
  const bloc = (k, titlu, sub, val, corp) => corp ? `<details class="vt-tabel vt-lant" data-d="pr-${k}"><summary>${prRand(titlu, sub, val)}</summary>${corp}</details>` : '';
  const tabel = `<div class="vt-rand vt-cap"><b>Produs</b><i>Clienți</i><i>Magazine</i><i>Total</i></div>${T.map(t => `<div class="vt-rand"><b>${esc(t.nume)}${Object.keys(t.variante).length ? `<small>${esc(Object.entries(t.variante).map(([v, n]) => `${vtNr(n)} ${v}`).join(' · '))}</small>` : ''}</b><i>${vtNr(t.clienti)}</i><i>${vtNr(t.magazine)}</i><i class="vt-f">${vtNr(t.total)}${t.unitate === 'buc' ? '' : `<small>${esc(t.unitate)}</small>`}</i></div>`).join('')}`;
  const lista = p => { const nume = prNumeZi(p.lista.lista), tot = p.furnizor.length + p.magazin.length + p.faraSursa.length, parte = (ce, et) => p[ce].length ? `<h3 class="ac-et vt-sub">${et}${ce === 'faraSursa' ? '' : ' · ' + esc(stare(p, ce, p.lista.lista))}</h3>${p[ce].map(i => prRand(i.nume, i.schimbata ? 'sursă schimbată pentru lista aceasta' : '', prCat(i.n, i.fel))).join('')}` : '';
    return bloc('lista-' + p.lista.lista, 'Lista de ' + nume, `pentru ce se produce de ${prNumeZi(p.lista.de)} până ${prNumeZi(p.lista.pana)} · marfa vine ${sosire}${deConf(nesigur.includes('sosire'))}`, tot === 1 ? 'un ingredient' : `${tot}${prDe(tot)} ingrediente`, parte('furnizor', 'Livrează furnizorii') + parte('magazin', 'Din magazine') + parte('faraSursa', 'Fără sursă') + (p.dinStoc.length ? `<h3 class="ac-et vt-sub">Scoase, sunt în stoc</h3>${p.dinStoc.map(i => prRand(i.nume, prZiStoc(i.stocZi), prCat(i.stoc, i.fel))).join('')}` : '')); };
  const creme = p => p.creme.map(prCrema).join(''), kg = p => prCat(vtSuma(p.creme, c => c.n), 'g');
  return `<h2 class="ac-et vt-t">Producția pentru ${esc(ziUman(P.zi))}</h2>${prProblemeHtml(prProbleme(x, d.azi, g))}
    ${bloc('confirmat', 'De confirmat', 'valori presupuse, folosite în calcul', presupus.length === 1 ? 'o valoare' : presupus.length + ' valori', presupus.map(r => prRand(...r)).join(''))}
    ${bloc('total', 'Total pe produse', P.fixe.filter(f => f.zi === P.zi).map(f => f.nume + ': comanda fixă').join(' · '), prBucati(prTotal(P, 'total')), tabel)}
    ${bloc('baze', 'Baze de trimis, neumplute', '', prBucati(vtSuma(B, b => b.n)), B.map(b => prRand(b.nume, '', vtNr(b.n))).join(''))}
    ${bloc('creme', azi.creme.length ? 'Cremele de azi' : 'Cremele pentru mâine', `cu ${vtNr(S.pierdere)}% pierdere${deConf(nesigur.includes('pierdere'))} · ${azi.creme.length ? stare(azi, 'creme', d.azi) : 'făcute ' + prSi([...new Set(P.creme.map(c => prNumeZi(c.face)))])}${deConf(mutate.some(z => (azi.creme.length ? azi : P).creme.some(c => c.face === z.face)))}`, kg(azi.creme.length ? azi : P), creme(azi.creme.length ? azi : P))}
    ${bloc('umplut', 'De umplut mâine', '', prBucati(vtSuma(ziua.flatMap(u => u.linii.filter(l => !l.simplu && l.unitate === 'buc')), l => l.n)), ziua.map(u => prDest(u)).join(''))}
    ${bloc('local', 'Se fac în magazine', '', prCat(vtSuma(P.local.filter(c => c.zi === P.zi), c => c.n), 'g'), P.local.filter(c => c.zi === P.zi).map(c => prRand(c.nume, c.unde, prCat(c.n, 'g'))).join(''))}
    ${L.map(lista).join('')}`;
}

// ----- Pagina agentului -----
// Ce pleacă la producție pentru un produs: hotărârea omului, apoi propunerea aprobată, apoi comanda fixă.
function vtFinal(d, m, l) {
  if (m.oprita) return 0;
  if (l.trimis !== null && l.trimis !== undefined) return l.trimis;   // a plecat deja
  if (l.schimbat) return l.schimbat.cantitate;
  return d.pornit && d.aprobare ? l.propus : l.fix;
}
function viewComandaAgent() {
  setTimeout(() => vtIncarca(), 0);
  return `${acBanda('Comanda magazinelor', '', 'paine-cos', 'h1')}<div class="ac vt" id="vtCorp">${VT ? vtHtml(VT) : '<p class="ac-text">Se încarcă…</p>'}</div>`;
}
async function vtIncarca() {
  let r; let pr = null; try { [r, pr] = await Promise.all([SB.rpc('comanda_agent', {}), SB.rpc('productie_date', { p_space: null }).then(y => (y.error ? null : y.data), () => null), oreLocatii()]); } catch (e) { r = { error: e }; }
  const el = document.getElementById('vtCorp'); if (!el) return;
  if (r.error) { console.error('Comanda magazinelor:', r.error); el.innerHTML = '<div class="ac-card"><div class="ac-stare ac-atent">Comanda nu s-a putut încărca.</div><button class="ac-btn2" type="button" data-vt="reia">Încearcă din nou</button></div>'; return; }
  VT = r.data; VT_PR = pr; const deschise = [...el.querySelectorAll('details[open]')].map(x => x.dataset.d); el.innerHTML = vtHtml(VT);
  for (const k of deschise) { const x = el.querySelector(`details[data-d="${k}"]`); if (x) x.open = true; }
}
function vtHtml(d) {
  const maine = d.zi === plusZile(ziLocala(), 1), ziua = maine ? 'mâine' : ziUman(d.zi);
  // „oprit” și „umbra”: echipa nu vede nimic. Fără mod (previzualizarea), pagina e cea pornită.
  const proba = d.mod === 'umbra', oprit = d.mod === 'oprit', L = proba && d.blocaje || [];
  const stare = oprit ? ['Totul e oprit', 'Nu pleacă nicio comandă, iar echipa nu vede nimic.'] : proba ? ['Probă, numai pentru tine', `Calculează și salvează, fără să trimită ceva. ${L.length ? 'Înainte de pornire: ' + L.join(' ') : 'Echipa nu vede nimic.'}`]
    : d.trimis_la ? ['A plecat la producție', `${vtCand(d.trimis_la)}. Ce schimbi acum ajunge imediat la secție.`]
    : !d.pornit ? ['Agentul e oprit', `${maine ? 'Mâine' : 'Pentru ' + ziua} pleacă comanda fixă, cu schimbările făcute de tine.`] : d.aprobare ? [`Aprobat pentru ${ziua}`, `${d.aprobare.de}, la ${oraLocala(d.aprobare.la)}.`]
    : d.mod && !d.magazine.some(m => !m.oprita && m.linii.some(l => l.propus !== l.fix && !l.schimbat)) ? ['Nimic de aprobat', `${maine ? 'Mâine' : 'Pentru ' + ziua} pleacă comanda fixă, la ora ${d.ora_limita}.`]
    : ['Așteaptă aprobarea', `Fără Done până la ${d.ora_limita}, pleacă comanda fixă.`];
  const mod = (catre, text, c = 'ac-btn') => `<button class="${c}" type="button" data-vt="mod" data-m="${catre}">${text}</button>`;
  const butoane = oprit ? mod('umbra', 'Pornește proba') : proba ? mod('pornit', 'Pornește pentru echipă') + mod('oprit', 'Oprește proba', 'ac-btn2')
    : `<button class="ac-btn ${d.pornit ? 'ac-nu' : ''}" type="button" data-vt="comuta">${d.pornit ? 'Oprește agentul' : 'Pornește agentul'}</button>${d.mod ? mod('oprit', 'Oprește tot', 'ac-btn2') : ''}`;
  return `<article class="ac-card vt-stare"><span class="ac-et">${d.pornit && !proba ? 'Agentul e pornit' : 'Agentul'}</span><h2 class="ac-titlu">${esc(stare[0])}</h2><p class="ac-text">${esc(stare[1])}</p>
      ${butoane}</article>
    <h2 class="ac-et vt-t">Comanda pentru ${esc(ziUman(d.zi))}</h2>${d.magazine.map(m => vtMagazin(d, m)).join('')}${VT_PR ? prControl(VT_PR) : ''}
    <h2 class="ac-et vt-t">Limitele agentului</h2><div class="ac-lista vt-limite">${vtLimite(d)}</div>${(d.lipsuri || []).length ? `<p class="ac-text">Până le stabilești, rămâne comanda fixă. ${d.lipsuri.map(esc).join(' ')}</p>` : ''}
    <h2 class="ac-et vt-t">Ultimele 7 zile</h2>${d.mers.map(vtMers).join('')}
    <h2 class="ac-et vt-t">Istoric</h2><div class="ac-lista">${d.istoric.length ? d.istoric.map(h => `<div class="ac-rand vt-ist"><b>${esc(h.ce)}<small>${esc(h.cine)}${h.motiv ? ' · ' + esc(h.motiv) : ''}</small></b><span>${esc(vtCand(h.la))}</span></div>`).join('') : '<p class="ac-text vt-gol">Nicio schimbare încă.</p>'}</div>`;
}
const vtCand = t => ziLocala(new Date(t)) === ziLocala() ? oraLocala(t) : `${cdZiua(t)}, ${oraLocala(t)}`;
function vtMagazin(d, m) {
  const f = l => vtFinal(d, m, l), rand = l => { const x = l.schimbat, difera = l.propus !== l.fix, nota = x ? `${x.de}: ${x.motiv}` : difera ? l.motiv : '';
    return `<button type="button" class="vt-rand ${difera || x ? 'vt-alt' : ''}" data-vt="produs" data-s="${esc(m.space_id)}" data-p="${esc(l.id)}" ${m.oprita ? 'disabled' : ''}><b>${esc(l.produs)}${nota ? `<small>${esc(nota)}</small>` : ''}</b><i>${vtNr(l.fix)}</i><i>${d.pornit ? vtNr(l.propus) : '—'}</i><i class="vt-f">${vtNr(f(l))}</i></button>`; };
  return `<section class="vt-tabel" aria-label="${esc(m.nume)}"><div class="vt-rand vt-cap"><b>${esc(m.nume)}</b><i>Fix</i><i>Propus</i><i>Pleacă</i></div>${m.linii.map(rand).join('')}
    <div class="vt-rand vt-total"><b>Total</b><i>${vtNr(vtSuma(m.linii, l => l.fix))}</i><i>${d.pornit ? vtNr(vtSuma(m.linii, l => l.propus)) : '—'}</i><i class="vt-f">${vtNr(vtSuma(m.linii, f))}</i></div>
    ${m.oprita ? `<p class="vt-oprit">Comanda e oprită de ${esc(m.oprita.de)}: ${esc(m.oprita.motiv)}</p>` : ''}
    <button class="ac-btn2" type="button" data-vt="opreste" data-s="${esc(m.space_id)}">${m.oprita ? 'Pornește comanda la loc' : 'Oprește comanda'}</button></section>`;
}
function vtMers(m) {
  const S = k => vtSuma(m.linii, l => l[k]), rand = (nume, x, c = '') => `<div class="vt-rand ${c}"><b>${esc(nume)}</b><i>${vtNr(x.intrat)}</i><i>${vtNr(x.vandut)}</i><i class="vt-f">${vtNr(x.ramas)}<small>${vtProcent(x.ramas, x.intrat)}</small></i></div>`;
  return `<details class="vt-tabel" data-d="${esc(m.space_id)}"><summary><div class="vt-rand vt-cap"><b>${esc(m.nume)}</b><i>Intrat</i><i>Vândut</i><i>Rămas</i></div>${rand('Total', { intrat: S('intrat'), vandut: S('vandut'), ramas: S('ramas') }, 'vt-sum')}<span class="ac-btn2 vt-mai">Pe produse</span></summary>${m.linii.map(l => rand(l.produs, l)).join('')}</details>`;
}
async function vtFa(nume, args, gata) {
  try { await acRpc(nume, args); toast(gata); } catch (e) { console.error(nume, e); toast(acEroare(e), true); return; }
  await vtIncarca();
}
function vtFoaieProdus(m, l) {
  const f = acFoaie(l.produs, `<form class="frm"><p class="ac-text">${esc(m.nume)} · fix ${vtNr(l.fix)}, propus ${vtNr(l.propus)}${l.pastrat ? '. ' + esc(l.pastrat) + '.' : ''}</p><label>Cât pleacă<input class="field" name="cantitate" inputmode="decimal" autocomplete="off" value="${esc(vtNr(vtFinal(VT, m, l)))}"></label>
    <label>De ce<input class="field" name="motiv" maxlength="200" autocomplete="off"></label><p class="err" role="alert"></p><button class="ac-btn" type="submit">Salvează</button></form>`);
  f.el.querySelector('form').addEventListener('submit', e => { e.preventDefault(); const el = e.target.elements, x = el.cantitate.value.trim().replace(',', '.'), n = el.motiv.value.trim(), er = f.el.querySelector('.err');
    if (!/^\d{1,4}(\.\d{1,2})?$/.test(x)) { er.textContent = 'Scrie un număr.'; return; } if (n.length < 3) { er.textContent = 'Scrie motivul, ca să rămână în istoric.'; return; }
    f.inchide(); vtFa('comanda_agent_schimba', { p_space: m.space_id, p_produs: l.id, p_cantitate: +x, p_motiv: n }, 'Cantitatea e schimbată.'); });
}
const vtDurata = n => `${n >= 60 ? Math.floor(n / 60) + 'h' : ''}${n % 60 ? (n >= 60 ? String(n % 60).padStart(2, '0') : n % 60 + ' min') : ''}`;
// Ora până la care vitrina stă plină, din programul fiecărui magazin. Aceeași peste tot: o singură oră.
function vtPlinaPana(d) {
  const L = d.magazine.map(m => { const c = m.inchide || oraLocatie(m.space_id, d.zi, 'closes'); if (!c) return [m.nume, 'fără program']; const n = +c.slice(0, 2) * 60 + +c.slice(3, 5) - d.limite.plina_minute; return [m.nume, `${String(Math.floor(n / 60)).padStart(2, '0')}:${String(n % 60).padStart(2, '0')}`]; });
  return new Set(L.map(x => x[1])).size === 1 ? (d.zi === plusZile(ziLocala(), 1) ? 'Mâine, ora ' : ziUman(d.zi) + ', ora ') + L[0][1] : L.map(x => x.join(' ')).join(' · ');
}
function vtLimite(d) {
  const L = d.limite, raman = L.la_inchidere.filter(x => x.bucati > 0), rand = (ce, et, val, sub) => `<button type="button" class="ac-rand" data-vt="limite" data-l="${ce}"><b>${et}<small>${sub}</small></b><span>${val}</span></button>`;
  return rand('maxim', 'Cel mult pe produs, pe zi', `${vtNr(L.procent)}% sau ${vtNr(L.bucati)} buc`, 'se ia valoarea mai mare')
    + rand('plina', 'Vitrina plină până la', esc(vtDurata(L.plina_minute)), `înainte de închidere · ${esc(vtPlinaPana(d))}`)
    + rand('inchidere', 'La închidere rămân', raman.length ? `${vtNr(vtSuma(raman, x => x.bucati))} buc` : L.la_inchidere.some(x => x.bucati === null) ? 'de stabilit' : 'nimic', `doar cele mai vândute${raman.length ? ': ' + raman.map(x => `${esc(x.produs)} ${vtNr(x.bucati)}`).join(', ') : ''}`)
    + (L.saptamani === undefined ? '' : rand('saptamani', 'Câte săptămâni compară', L.saptamani === null ? 'de stabilit' : vtNr(L.saptamani), 'aceeași zi a săptămânii'))
    + (L.vitrina ? rand('vitrina', 'O vitrină plină are', L.vitrina.every(x => x.bucati === null) ? 'de stabilit' : 'bucăți', L.vitrina.map(x => `${esc(x.nume)} ${x.bucati === null ? '—' : vtNr(x.bucati)}`).join(' · ')) : '');
}
function vtFoaieLimite(ce) {
  const L = VT.limite, camp = (et, n, v) => `<label>${et}<input class="field" name="${n}" inputmode="numeric" autocomplete="off" value="${esc(v)}"></label>`;
  const [titlu, text, corp, ia] = {
    maxim: ['Cel mult pe produs, pe zi', 'Agentul nu poate schimba singur mai mult de atât. Se ia valoarea mai mare.', camp('În procente', 'procent', L.procent) + camp('În bucăți', 'bucati', L.bucati), v => ({ procent: v('procent'), bucati: v('bucati') })],
    plina: ['Vitrina plină până la', 'Până la ora asta vitrina nu arată goală. După ea, marfa poate scădea.', camp('Minute înainte de închidere', 'plina_minute', L.plina_minute), v => ({ plina_minute: v('plina_minute') })],
    inchidere: ['La închidere rămân', 'Doar cele mai vândute, câte bucăți din fiecare. La restul rămâne 0.', `<div class="ac-lista">${L.la_inchidere.map(x => `<label class="ac-rand vt-camp"><b>${esc(x.produs)}</b><input class="field vt-nr" name="p${esc(x.id)}" inputmode="numeric" autocomplete="off" value="${esc(x.bucati ?? '')}"></label>`).join('')}</div>`, v => ({ la_inchidere: L.la_inchidere.map(x => ({ id: x.id, bucati: v('p' + x.id, true) })) })],
    saptamani: ['Câte săptămâni compară', 'Agentul ia media acelorași zile ale săptămânii, din același magazin.', camp('Săptămâni', 'saptamani', L.saptamani ?? ''), v => ({ saptamani: v('saptamani') })],
    vitrina: ['O vitrină plină are', 'Câte bucăți de patiserie are dimineața. Sub jumătate, vitrina arată goală, deci agentul nu mai scade comanda.', (L.vitrina || []).map((x, i) => camp(esc(x.nume), 'v' + i, x.bucati ?? '')).join(''), v => ({ vitrina: L.vitrina.map((x, i) => ({ id: x.id, bucati: v('v' + i, true) })) })],
  }[ce];
  const f = acFoaie(titlu, `<form class="frm"><p class="ac-text">${text}</p>${corp}<label>De ce<input class="field" name="motiv" maxlength="200" autocomplete="off"></label><p class="err" role="alert"></p><button class="ac-btn" type="submit">Salvează</button></form>`);
  f.el.querySelector('form').addEventListener('submit', e => { e.preventDefault(); const el = e.target.elements, er = f.el.querySelector('.err'), n = el.motiv.value.trim(); let bun = true;
    const p = ia((k, gol) => { const x = el[k].value.trim(); if (gol && !x) return null; if (!/^\d{1,3}$/.test(x)) bun = false; return +x; });
    if (!bun || p.procent > 100) { er.textContent = 'Scrie numere întregi' + (ce === 'maxim' ? '; procentul, cel mult 100.' : '.'); return; } if (n.length < 3) { er.textContent = 'Scrie motivul, ca să rămână în istoric.'; return; }
    f.inchide(); vtFa('comanda_agent_limite', { p_limite: p, p_motiv: n }, 'Limita e schimbată.'); });
}
document.addEventListener('click', async e => {
  const b = e.target.closest('#vtCorp [data-vt]'); if (!b || b.disabled) return; const ce = b.dataset.vt; if (ce === 'reia') return vtIncarca();
  if (!VT) return; const m = VT.magazine.find(x => x.space_id === b.dataset.s);
  if (ce === 'produs') return vtFoaieProdus(m, m.linii.find(l => String(l.id) === b.dataset.p));
  if (ce === 'limite') return vtFoaieLimite(b.dataset.l);
  const motiv = (titlu, text, buton) => intreaba(titlu, { text, loc: 'Motivul rămâne în istoric.', obligatoriu: true, buton });
  if (ce === 'mod') { const M = { umbra: ['Pornești proba?', 'Calculează în fiecare zi, numai pentru tine.', 'Pornește', 'Proba e pornită.'], pornit: ['Pornești comanda magazinelor?', 'De la ora-limită, comenzile pleacă singure la producție. Magazinele și cine aprobă văd cardurile și primesc mesaje.', 'Pornește', 'Comanda magazinelor e pornită.'],
      oprit: ['Oprești tot?', 'Nu mai pleacă nicio comandă, nici cea fixă. Ce a plecat deja rămâne.', 'Oprește', 'Totul e oprit.'] }[b.dataset.m], n = await motiv(M[0], M[1], M[2]);
    if (n) vtFa('comanda_agent_mod', { p_mod: b.dataset.m, p_motiv: n }, M[3]); return; }
  if (ce === 'comuta') { const pe = !VT.pornit, n = await motiv(pe ? 'Pornești agentul?' : 'Oprești agentul?', pe ? 'Propune din nou schimbări față de comanda fixă.' : 'Până îl pornești la loc, magazinele primesc comanda fixă.', pe ? 'Pornește' : 'Oprește');
    if (n) vtFa('comanda_agent_porneste', { p_pornit: pe, p_motiv: n }, pe ? 'Agentul e pornit.' : 'Agentul e oprit.'); return; }
  if (ce === 'opreste') { const op = !m.oprita, n = await motiv(op ? `Oprești comanda pentru ${m.nume}?` : `Pornești comanda pentru ${m.nume}?`, op ? 'Magazinul nu primește marfă din această comandă.' : 'Comanda pleacă din nou, cu cantitățile din tabel.', op ? 'Oprește' : 'Pornește');
    if (n) vtFa('comanda_agent_opreste', { p_space: m.space_id, p_opreste: op, p_motiv: n }, op ? 'Comanda e oprită.' : 'Comanda e pornită.'); }
});
