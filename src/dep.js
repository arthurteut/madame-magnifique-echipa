// ---------- Depozitul: „Azi” al gestiunii, cererile către depozit (#/necesar) și documentele pentru contabilitate (#/documente) ----------
// Un rând deschide o foaie cu un singur Done. Ce apare și în ce ordine: src/dep-motor.js; drepturile și socotelile sunt în bază (migrarea 0077).
let DP = null, DP_AM = false, NS_LOC = [], NS = null, DC = null;
const dpVerifica = async () => { DP = NS = DC = null; NS_LOC = []; DP_AM = await SB.rpc('necesar_locurile_mele').then(r => { if (r.error) return false; NS_LOC = r.data || []; return true; }, () => false); };      // fără migrarea 0077, nimic nu se vede
const dpVede = () => DP_AM && areRol('GD') && !ME.vedeTot, nsVede = () => DP_AM && NS_LOC.length > 0, dcVede = () => DP_AM && areRol('EC', 'ADM', 'RL');
const dpMeniu = a => !ME ? [] : [...(nsVede() ? [['Cere la depozit', '#/necesar', a === 'necesar']] : []), ...(dcVede() ? [['Documente', '#/documente', a === 'documente']] : [])];
const dpAzi = () => ziLocala();
const dpNr = i => i && i.value.trim() !== '' ? plNr(i.value) : null;
const dpGresit = (f, r) => { lgGreseala(f, r[0], r[1]); return false; };

// ----- O foaie, un Done -----
// După o eroare ne uităm în bază: dacă pasul a intrat totuși, foaia se închide, nu se cere încă o dată.
async function dpSalveaza(f, fa, text, dejaFacut) {
  const b = f.form.querySelector('[type=submit]'); if (b.disabled) return false; b.disabled = true; b.textContent = 'Se salvează'; vibreaza(); let mers = false, er = null;
  try { await cuTimp(fa(), 40000); mers = true; } catch (e) { er = e; console.error('Depozit:', e); if (dejaFacut) try { mers = await cuTimp(dejaFacut(), 8000); } catch (x) {} }
  if (!mers) { b.disabled = false; b.textContent = 'Done'; toast(textEroare(er), true); dpReia(); return false; }
  f.inchide(); toast(text); dpReia(); return true;
}
const dpReia = () => document.getElementById('dp') ? dpIncarca() : document.getElementById('ns') ? nsIncarca() : document.getElementById('dc') ? dcIncarca() : null;
function dpFoaie(titlu, html, gata) {
  const f = acFoaie(titlu, `<form class="lg-foaie" novalidate autocomplete="off">${html}<button class="ac-btn" type="submit">Done</button></form>`); f.form = f.el.querySelector('form');
  f.form.addEventListener('input', e => e.target.removeAttribute('aria-invalid')); f.form.addEventListener('submit', e => { e.preventDefault(); gata(f.form.elements, f); }); return f;
}
const dpEcran = () => clCheama('dep_ecran', {}), dpRand = (nume, sub, dr) => `<div class="dp-l"><span><b>${esc(nume)}</b>${sub ? `<small>${esc(sub)}</small>` : ''}</span>${dr}</div>`;
const dpBifa = (nume, val, et, sub, dr = '', da = true) => `<div class="dp-l"><label class="ac-rand"><input type="checkbox" name="${nume}" value="${esc(val)}" ${da ? 'checked' : ''}><b>${esc(et)}${sub ? `<small>${esc(sub)}</small>` : ''}</b></label>${dr}</div>`;
const dpCamp = (et, nume, x = '') => `<label class="lg-camp">${et}<input class="field" name="${nume}" ${x}></label>`, dpAlese = (el, nume) => [].concat(el[nume] instanceof RadioNodeList ? [...el[nume]] : el[nume] || []).filter(x => x.checked).map(x => x.value);
const dpLista = (id, L) => `<datalist id="${id}">${L.map(x => `<option value="${esc(x)}"></option>`).join('')}</datalist>`;

// ----- Pagina gestiunii -----
function viewDep() {
  if (!DP || DP.om !== SB_USER_ID) DP = { om: SB_USER_ID, d: null, tura: null, mesaje: 0 };
  setTimeout(() => { if (DP && DP.d) dpArata(); dpIncarca(); }, 0);
  return `<div id="dp">${acBanda(numeScurt(), '<p class="ac-prog-t" id="dpFacute"></p>', 'p', true)}<section class="ac dp"><div id="dpCorp"><div class="ac-card"><p class="ac-text">Se încarcă…</p></div></div></section></div>`;
}
async function dpIncarca() {
  if (!document.getElementById('dp')) return; const om = SB_USER_ID, azi = dpAzi(), un = p => cuTimp(p).then(r => r.error ? null : r.data, () => null);
  try {
    const [d, ture, pont, m] = await Promise.all([cuTimp(dpEcran()), un(SB.from('shifts').select('*').eq('user_id', om).eq('day', azi)), un(SB.from('clockings').select('*').eq('user_id', om).order('clock_in', { ascending: false }).range(0, 1)), un(SB.rpc('mesaje_de_facut'))]);
    if (om !== SB_USER_ID || !DP) return; const c = ptAplica(pont || []), azi1 = c.some(x => ziLocala(new Date(x.clock_in)) === azi);
    Object.assign(DP, { d, veche: false, mesaje: m && m.mie ? m.mie.length : 0, tura: c.some(x => !x.clock_out) ? 'iesire' : (ture || []).length && !azi1 ? 'intrare' : null });
  } catch (e) { console.warn('Depozit:', e.message || e); if (om !== SB_USER_ID || !DP) return; DP.veche = true; if (!DP.d) { const x = document.getElementById('dpCorp'); if (x) x.innerHTML = `<article class="ac-card"><h1 class="ac-titlu">Lista nu s-a încărcat</h1><p class="ac-text">${esc(faraSemnal(e) ? 'Telefonul nu are semnal acum.' : e.message)}</p><button class="ac-btn" type="button" data-dp="reia">Încearcă din nou</button></article>`; return; } }
  dpArata();
}
const dpRandHtml = r => { const in_ = `<b>${esc(r.titlu)}${r.sub ? `<small>${esc(r.sub)}</small>` : ''}</b>${r.stare ? `<span class="dp-st ${r.semn === 'gata' ? 'gata' : ''}">${esc(r.stare)}</span>` : ''}`, c = `ac-rand ${r.semn && r.semn !== 'gata' ? 'dp-' + r.semn : ''}`; return r.ce ? `<button type="button" class="${c}" data-dp="${r.ce}" data-id="${esc(r.id)}">${in_}</button>` : `<div class="${c}">${in_}</div>`; };
const dpBloc = (b, dupa = '') => { const V = b.randuri.slice(0, 6), rest = b.randuri.slice(6); return `<section class="ac-bloc" aria-labelledby="dp-${b.cheie}" data-bloc="${b.cheie}"><h2 class="dp-t" id="dp-${b.cheie}">${b.titlu}</h2>${V.map(dpRandHtml).join('')}${rest.length ? `<details class="dp-rest" ${document.querySelector(`[data-bloc=${b.cheie}] .dp-rest[open]`) ? 'open' : ''}><summary class="ac-rand"><b>Încă ${rest.length}</b></summary>${rest.map(dpRandHtml).join('')}</details>` : ''}${dupa}</section>`; };
function dpArata() {
  const box = document.getElementById('dpCorp'); if (!box || !DP || !DP.d || document.querySelector('.ac-voal')) return;
  const d = DP.d, B = dpBlocuri(d), n = d.predari_azi.length, r = (t, ce) => `<button type="button" class="ac-rand" data-dp="${ce}"><b>${t}</b></button>`, leg = (t, h) => `<a class="ac-rand" href="${h}"><b>${t}</b></a>`;
  const jos = { documente: r('Document nou', 'document'), stoc: r('Produse și minime', 'produs'), cumparaturi: '', predari: d.articole.length ? r('Dau din stoc', 'dinstoc') : '' };
  document.getElementById('dpFacute').textContent = n ? (n === 1 ? 'Ai făcut o predare' : `Ai făcut ${dpCate(n, '', 'predări')}`) : ''; const ram = B.flatMap(b => b.randuri).filter(x => x.ce && x.ce !== 'numara' && x.ce !== 'linie').length; acAprinde(n ? n / (n + ram) * 100 : 0);
  box.innerHTML = `${DP.veche ? '<p class="ac-stare ac-atent" role="status">Fără semnal. Lista este cea de dinainte.</p>' : ''}${DP.tura === 'intrare' ? '<div class="ac-card dp-tura"><h1 class="ac-titlu">Începe tura</h1><button class="ac-btn" type="button" data-dp="intrare">Scanează codul</button></div>' : ''}
    <div class="dp-col">${B.map(b => b.randuri.length || jos[b.cheie] ? dpBloc(b, jos[b.cheie]) : '').join('')}
    <section class="ac-bloc">${DP.mesaje ? leg(DP.mesaje === 1 ? 'Ai un mesaj' : `Ai ${DP.mesaje} mesaje`, '#/acum?lista=1') : ''}${leg('Pașii turei', '#/acum?lista=1')}${leg('Scrie un mesaj', '#/scrie')}${DP.tura === 'iesire' ? r('Încheie tura', 'iesire') : ''}</section></div>${eIOS() || /android/i.test(navigator.userAgent) ? pushCard() : ''}`;
}
document.addEventListener('visibilitychange', () => { if (!document.hidden && ME && document.getElementById('dp')) dpIncarca(); });
document.addEventListener('click', e => {
  const b = e.target.closest('[data-dp]'); if (!b || b.disabled) return; const ce = b.dataset.dp, id = b.dataset.id;
  if (ce === 'reia') return dpIncarca(); if (ce === 'intrare' || ce === 'iesire') return scaneaza(ce);
  if (DP && DP.d && DP_FOI[ce]) DP_FOI[ce](id);
});

// ----- Documentul: aceleași câmpuri la recepție, la bonul fiscal, la responsabil și la corectură -----
const DC_FEL = [['aviz', 'Aviz'], ['factura', 'Factură'], ['bon_fiscal', 'Bon fiscal']];
async function dcUrca(file) { if (!file) return ''; const cale = `${SB_USER_ID}/${dpAzi()}-${lgCheie()}.jpg`, { error } = await SB.storage.from('documente').upload(cale, await livMicsoreaza(file), { contentType: 'image/jpeg' }); if (error) throw error; return cale; }
// Răspunsul pierdut pe drum: documentul e deja în bază, deci se folosește acela.
async function dcPune(v, file, space, dinNou) {
  const p = { ...v, poza: await dcUrca(file), ...(space ? { space } : {}) };
  try { return await clCheama('document_pune', { p }); } catch (e) { if (!dinNou || !/deja introdus/.test(e.message || '')) throw e; const c = x => String(x || '').replace(/\D/g, ''), D = (await dinNou()).find(x => x.fel === v.fel && x.numar === v.numar && x.data === v.data && (v.cui ? c(x.cui) === c(v.cui) : x.furnizor === v.furnizor)); if (D) return D.id; throw e; }
}
async function dcPoza(cale) { const f = acFoaie('Documentul', '<p class="ac-text">Se încarcă…</p>'), { data } = await SB.storage.from('documente').createSignedUrl(cale, 600).catch(() => ({})), p = f.el.querySelector('.ac-text'); if (data && data.signedUrl) p.outerHTML = `<img class="dp-img" alt="Documentul fotografiat" src="${esc(data.signedUrl)}">`; else p.textContent = 'Poza nu s-a încărcat. Închide și încearcă din nou.'; }

// ----- O foaie pas cu pas: o întrebare, Done, următoarea. Ciorna stă în telefon până pleacă. „def” aduce pașii: pasi, intreb, camp, citeste, lipsa, leg, fa, trimite -----
let DR = null;      // { def, v, pas, poza, doc, f, ult, er }
const drCui = x => String(x || '').replace(/\D/g, ''), drLista = () => DR.def.pasi(DR.v, DR), drCheie = (fel, id) => `mm-${fel}-${SB_USER_ID}${id ? '-' + id : ''}`;
const drTine = () => { if (DR.def.tine) DR.def.tine(DR.v); if (DR.def.cheie) try { localStorage.setItem(DR.def.cheie, JSON.stringify({ zi: dpAzi(), v: DR.v, pas: DR.pas, doc: DR.doc })); } catch (e) {} }, drUita = s => { try { localStorage.removeItem(s.def.cheie); } catch (e) {} };
function drIncepe(def) {
  let c = null; try { c = def.cheie ? JSON.parse(localStorage.getItem(def.cheie)) : null; } catch (e) {} if (c && (!c.v || def.azi && c.zi !== dpAzi())) c = null; const v = { ...def.v0, ...(c && c.v) }; if (def.v0.q) v.q = { ...def.v0.q, ...v.q };
  DR = { def, v, pas: c ? c.pas : def.pas, doc: c && c.doc || null, poza: null, ult: -1, er: '' }; const L = drLista(); if (!L.includes(DR.pas)) DR.pas = L[0];
  { const t = document.getElementById('toast'); if (t && !t.querySelector('button')) t.hidden = true; }      // anunțul de dinainte ar sta peste Done
  const f = DR.f = acFoaie(def.titlu, '<p class="dr-sus" id="drSus"></p><div id="dr"></div>'), x = f.el, ia = t => { if (!t.name || t.name === 'poza') return; def.citeste(t, DR.v, DR.pas); drTine(); drViu(); };
  x.addEventListener('submit', e => { e.preventDefault(); drDone(); });
  x.addEventListener('input', e => { ia(e.target); if (DR.er) drGresit(''); });
  x.addEventListener('change', e => { if (e.target.name === 'poza') DR.poza = e.target.files[0] || DR.poza; else ia(e.target); if (DR.er) drGresit(''); });
  x.addEventListener('click', e => { const b = e.target.closest('[data-dr]'); if (!b || b.disabled) return; const k = b.dataset.dr; if (k === 'inapoi') { const L = drLista(); return drMergi(L[L.indexOf(DR.pas) - 1]); } if (def.fa(k, DR.v, DR.pas, b)) { drTine(); drDone(); } });
  drArata(true);
}
const drViuHtml = () => DR.def.viu ? DR.def.viu(DR.pas, DR.v) : '', drViu = () => { const x = document.getElementById('drViu'); if (x && x.dataset.t !== drViuHtml()) { x.dataset.t = drViuHtml(); mvPune(x, x.dataset.t); } };
const drCat = (val, unit, nume) => `<div class="fb-cat">${cantHtml(val >= 0 && val !== null && val !== undefined ? cmdNr(val) : '', 'name="cat"', unit, nume)}<b>${esc(unit)}</b></div>`;
const drRadio = (nume, L, ales, doi) => `<div class="lg-alege ${doi === 1 ? 'dp-unu' : doi ? 'dp-doi' : ''}" role="radiogroup" aria-labelledby="drTitlu">${L.map(([k, n]) => `<label><input type="radio" name="${nume}" value="${esc(k)}" ${ales === k ? 'checked' : ''}><span>${esc(n)}</span></label>`).join('')}</div>`;
const drUn = (nume, val, x) => `<input class="field" name="${nume}" aria-labelledby="drTitlu" aria-describedby="drAjutor" value="${esc(val || '')}" ${x}>`;
function drArata(muta) {
  const el = document.getElementById('dr'), D = DR.def, p = DR.pas, L = drLista(), i = L.indexOf(p), [titlu, aj] = D.intreb(p, DR.v), sens = i < DR.ult ? -1 : 1; DR.ult = i; if (!el) return;
  document.getElementById('drSus').textContent = `${D.unde} · ${dpZi(D.zi || dpAzi())} · pasul ${i + 1} din ${L.length}`; const leg = ([k, t]) => `<button class="iz-leg" type="button" data-dr="${k}">${t}</button>`;
  mvPune(el, `<form class="ps dr" id="drForm" data-pas="${p}" data-mv="dr" data-mv-h data-mv-v="${p}" novalidate autocomplete="off">${i ? leg(['inapoi', 'Înapoi']) : ''}<h2 id="drTitlu" tabindex="-1">${esc(titlu)}</h2>${D.camp(p, DR.v)}${aj ? `<small id="drAjutor">${esc(aj)}</small>` : ''}<p class="kt-err" role="alert" ${DR.er ? '' : 'hidden'}>${esc(DR.er)}</p><button class="ac-btn" type="submit">Done</button>${D.leg(p, DR.v).map(leg).join('')}${D.jos ? D.jos(p, DR.v) : ''}</form>`, sens, el);
  DR.f.form = document.getElementById('drForm'); { const x = document.getElementById('drViu'); if (x) { x.dataset.t = drViuHtml(); x.innerHTML = x.dataset.t; } } if (muta) { (el.querySelector('.q-n, input.field:not([type=date])') || document.getElementById('drTitlu')).focus({ preventScroll: true }); DR.f.el.firstElementChild.scrollTop = 0; }
}
const drGresit = m => { DR.er = m; const e = DR.f.form.querySelector('.kt-err'); if (e) { e.textContent = m; e.hidden = !m; } if (m) vibreaza([40, 60, 40]); }, drMergi = p => { DR.pas = p; DR.er = ''; drTine(); drArata(true); };
async function drDone() {
  const s = DR, er = s.def.lipsa(s.pas, s.v); if (er) return drGresit(er); if (s.def.inainte && !await s.def.inainte(s)) return; const L = drLista(), i = L.indexOf(s.pas); if (i < L.length - 1) return drMergi(L[i + 1]);
  const gol = L.find(p => s.def.lipsa(p, s.v)); if (gol) return drMergi(gol);
  if (await s.def.trimite(s)) drUita(s); else if (DR === s && s.f.el.isConnected) drArata();
}
// Rândurile unui document, aceleași la recepție, la documentul nou și la bonul fiscal.
const DC_INTREB = { fel: 'Ce document este?', furnizor: 'Furnizorul', cui: 'Codul fiscal al furnizorului', numar: 'Numărul documentului', data: 'Data de pe document', total: 'Totalul cu TVA, în lei', scadenta: 'Scadența', avize: 'Ce avize acoperă factura?', poza: 'Poza documentului' };
const DC_AJUTOR = { furnizor: 'Numele firmei, ca pe document.', cui: 'Este sus pe document, lângă numele furnizorului.', numar: 'Seria și numărul, ca pe hârtie.', total: 'Ultimul rând, „Total de plată”.', scadenta: 'Data până la care se plătește.' };
const DC_BON = { furnizor: ['Magazinul', 'Numele de sus, de pe bon.'], numar: ['Numărul bonului', 'Este jos, lângă dată.'], data: ['Data de pe bon', ''], total: ['Totalul de pe bon, în lei', 'Rândul „Total”.'], poza: ['Poza bonului', ''] };
const dcIntreb = (p, v) => v.fel === 'bon_fiscal' && DC_BON[p] || [DC_INTREB[p], DC_AJUTOR[p]], dcLeg = p => p === 'scadenta' ? [['farascadenta', 'Nu este scrisă']] : [], dcFa = (k, v) => k === 'farascadenta' ? (v.scadenta = null, true) : false;
const dcAleLui = (A, v, cui) => v.fel === 'factura' && drCui(cui) ? (A || []).filter(a => drCui(a.cui) === drCui(cui)) : [];
function dcUn(p, v, o = {}) {
  if (p === 'fel') return drRadio('fel', o.fel, v.fel, o.fel.length === 2); if (p === 'furnizor') return drUn(p, v.furnizor, 'maxlength="120" list="dcFurn" enterkeyhint="done"') + dpLista('dcFurn', (o.furnizori || []).map(f => f.nume));
  if (p === 'cui') return drUn(p, v.cui, 'inputmode="numeric" maxlength="14"'); if (p === 'numar') return drUn(p, v.numar, 'maxlength="40" enterkeyhint="done"'); if (p === 'data') return drUn(p, v.data, `type="date" max="${plusZile(dpAzi(), 1)}"`);
  if (p === 'total') return drUn(p, v.total ? String(v.total).replace('.', ',') : '', 'inputmode="decimal" maxlength="14" enterkeyhint="done"'); if (p === 'scadenta') return drUn(p, v.scadenta, 'type="date"');
  if (p === 'avize') return `<div class="ac-lista">${o.avize.map(a => dpBifa('aviz', a.id, 'Aviz ' + a.numar, a.data ? dpZi(a.data) : '', '', (v.avize || []).includes(String(a.id)))).join('')}</div>`; return lgPozaHtml(DR.poza ? 'Fă altă poză' : 'Fă o poză');
}
function dcIa(x, v) {
  if (x.name === 'aviz') v.avize = dpAlese(x.form.elements, 'aviz'); else if (x.name === 'total') v.total = plNr(x.value) || null; else if (x.name === 'furnizor') { const t = x.value.trim(); if (t !== (v.furnizor || '')) v.cui = null; v.furnizor = t; }
  else if (['fel', 'cui', 'numar', 'data', 'scadenta'].includes(x.name)) v[x.name] = x.value.trim() || null;
}
const dcFapt = (v, o) => ({ fel: v.fel, furnizor: o.furnizor || v.furnizor, cui: v.fel === 'bon_fiscal' ? null : o.cui || v.cui || null, numar: v.numar, data: v.data, total: v.fel === 'aviz' ? null : v.total, scadenta: v.fel === 'factura' && v.scadenta || null, avize: v.fel === 'factura' ? (v.avize || []).filter(a => (o.avize || []).some(x => String(x.id) === a)) : [] });
// Document nou: la gestiune și la responsabilul magazinului.
function dcNou(o) {
  const stiut = v => o.furnizori.find(f => f.nume.toLowerCase() === String(v.furnizor || '').toLowerCase()) || {}, av = v => dcAleLui(o.avize, v, stiut(v).cui || v.cui);
  drIncepe({ titlu: 'Document nou', unde: o.unde, cheie: drCheie('doc', o.space), azi: true, v0: { data: dpAzi() }, pasi: v => dcPasi(v, { cui: !!stiut(v).cui, avize: av(v).length }), intreb: dcIntreb, camp: (p, v) => dcUn(p, v, { fel: DC_FEL, furnizori: o.furnizori, avize: av(v) }), citeste: dcIa, lipsa: drLipsa, leg: dcLeg, fa: dcFa,
    trimite: s => dpSalveaza(s.f, () => dcPune(dcFapt(s.v, { furnizor: stiut(s.v).nume, cui: stiut(s.v).cui, avize: av(s.v) }), s.poza, o.space, o.scrise), 'Scris. Contabilitatea îl vede.') });
}
// Recepția: fiecare produs, apoi documentul.
function drPrimeste(r) {
  const cui = r.cui || (DP.d.furnizori.find(x => x.nume === r.furnizor) || {}).cui || null, av = v => dcAleLui(DP.d.avize, v, cui || v.cui), lin = p => r.linii.find(l => 'q-' + l.linie === p);
  const I = { fel: ['Ce document a venit cu marfa?', ''], nimic: ['Nu a venit nimic?', 'Produsele se întorc pe lista de cumpărat.'], trimite: ['Pune marfa în stoc', 'Documentul este deja scris.'] };
  const dif = v => { const D = drDiferente(r, v); return `<div class="dr-viu">${D.length ? D.map(t => mvSemafor('galben', esc(t))).join('') : mvSemafor('verde', 'Tot ce ai comandat a venit')}</div>`; };
  drIncepe({ titlu: `Marfa de la ${r.furnizor}`, unde: 'Depozit', cheie: drCheie('rec', r.comanda), v0: { q: {}, data: dpAzi() }, pasi: (v, s) => drPasi(r, v, { cui: !!cui, avize: av(v).length, scris: !!s.doc }),
    intreb: (p, v) => { const l = lin(p); return l ? [`Cât a venit: ${l.nume}`, `Comandat: ${dpCat(l.cantitate, l.unitate)}`] : I[p] || dcIntreb(p, v); },
    camp: (p, v) => { const l = lin(p); return l ? drCat(v.q[l.linie], l.unitate, l.nume) + '<div class="dr-viu" id="drViu" aria-live="polite"></div>' : p === 'nimic' ? '' : p === 'trimite' ? dif(v) : dcUn(p, v, { fel: DC_FEL.slice(0, 2), avize: av(v) }) + (p === 'poza' ? dif(v) : ''); },
    viu: (p, v) => { const l = lin(p), s = l && drStare(l, v.q[l.linie]); return s ? mvSemafor(s[0], esc(s[1]), 'st') : ''; }, citeste: (x, v, p) => { const l = lin(p); if (l) v.q[l.linie] = dpNr(x); else dcIa(x, v); },
    lipsa: (p, v) => drLipsa(p, v), leg: p => lin(p) ? [['nimic', 'N-a venit']] : dcLeg(p), fa: (k, v, p) => k === 'nimic' ? (v.q[lin(p).linie] = 0, true) : dcFa(k, v),
    trimite: s => { const v = s.v; return dpSalveaza(s.f, async () => {
      if (r.linii.some(l => v.q[l.linie] > 0) && !s.doc) { s.doc = await dcPune(dcFapt(v, { furnizor: r.furnizor, cui, avize: av(v) }), s.poza, '', async () => { const d = await dpEcran(); return [...d.documente, ...d.avize.map(a => ({ ...a, fel: 'aviz' }))]; }); s.pas = 'trimite'; if (DR === s) drTine(); }
      const x = await clCheama('dep_primeste', { p_comanda: r.comanda, p_linii: r.linii.map(l => ({ linie: l.linie, primit: v.q[l.linie] })), p_document: s.doc }); if (x && !x.complet) setTimeout(() => toast('Scris. Diferența rămâne pe document, iar ce lipsește s-a întors pe listă.'), 50);
    }, 'Marfa e în stoc.', async () => !(await dpEcran()).receptii.some(x => x.comanda === r.comanda)); } });
}
// Bonul fiscal al cumpărăturilor: ce e pe bon, apoi bonul scris deja sau unul nou.
function drBon() {
  const L = DP.d.cumparaturi_fara_bon, B = DP.d.bonuri, poze = [...new Set(L.map(l => l.poza).filter(Boolean))], ids = v => L.filter(l => v.l.includes(String(l.linie))).map(l => l.linie), I = { l: ['Ce produse sunt pe bon?', ''], care: ['Care bon?', ''], trimite: ['Leagă bonul de produse', 'Bonul este deja scris.'] };
  drIncepe({ titlu: 'Bonul fiscal al cumpărăturilor', unde: 'Depozit', cheie: drCheie('bon'), azi: true, v0: { fel: 'bon_fiscal', l: L.map(l => String(l.linie)), furnizor: L[0].de_unde || '', data: dpAzi() }, pasi: (v, s) => dcBonPasi(v, { bonuri: B.length, scris: !!s.doc }), intreb: (p, v) => I[p] || dcIntreb(p, v),
    camp: (p, v) => p === 'l' ? `<div class="ac-lista">${L.map(l => dpBifa('l', l.linie, `${l.nume}, ${dpCat(l.sosit, l.unitate)}`, [l.sofer, l.de_unde, dpZi(l.zi)].filter(Boolean).join(' · '), '', v.l.includes(String(l.linie)))).join('')}</div>${poze.map((x, i) => `<button class="ac-btn2" type="button" data-dr="poza" data-v="${esc(x)}">Vezi poza bonului${poze.length > 1 ? ' ' + (i + 1) : ''}</button>`).join('')}` : p === 'care' ? drRadio('care', [...B.map(b => [String(b.id), `${b.furnizor}, ${b.numar} din ${dpZi(b.data)}`]), ['nou', 'Bon nou']], v.care) : p === 'trimite' ? '' : dcUn(p, v, {}),
    citeste: (x, v) => { if (x.name === 'l') v.l = dpAlese(x.form.elements, 'l'); else if (x.name === 'care') v.care = x.value; else dcIa(x, v); }, lipsa: (p, v) => p === 'l' ? (ids(v).length ? '' : 'Alege produsele de pe bon.') : p === 'care' ? (v.care === 'nou' || B.some(b => String(b.id) === v.care) ? '' : 'Alege bonul.') : drLipsa(p, v), leg: () => [],
    fa: (k, v, p, b) => { if (k === 'poza') SB.storage.from('documente').createSignedUrl(b.dataset.v, 600).then(r => { if (r.data) b.outerHTML = `<img class="dp-img" alt="Bonul fotografiat" src="${esc(r.data.signedUrl)}">`; else toast('Poza nu s-a încărcat. Apasă din nou.', true); }); return false; },
    trimite: s => { const I = ids(s.v), vechi = B.length && s.v.care !== 'nou' ? B.find(b => String(b.id) === s.v.care).id : null; return dpSalveaza(s.f, async () => {
      if (!vechi && !s.doc) { s.doc = await dcPune(dcFapt(s.v, {}), s.poza, '', async () => (await dpEcran()).bonuri.map(b => ({ ...b, fel: 'bon_fiscal' }))); s.pas = 'trimite'; if (DR === s) drTine(); }
      await clCheama('dep_leaga_bon', { p_linii: I, p_document: vechi || s.doc });
    }, 'Bonul e legat de cumpărături.', async () => !(await dpEcran()).cumparaturi_fara_bon.some(l => I.includes(l.linie))); } });
}
// Predarea: cât pleacă din fiecare produs, apoi numărul bonului, cu lista de scris pe el.
const drPleaca = L => `<div class="ac-lista">${L.map(l => dpRand(l.text, '', l.i === undefined ? '' : `<button class="ac-btn2 lg-mic" type="button" data-dr="scoate" data-v="${l.i}" aria-label="Scoate ${esc(l.text)}">Scoate</button>`)).join('')}</div>`, drBonCamp = v => drUn('bon', v.bon, 'inputmode="numeric" maxlength="24" enterkeyhint="done"'), DR_BON = ['Numărul bonului de transfer', 'Scrie pe bon ce vezi în listă.'];
function drPreda(g) {
  const lin = p => g.linii.find(l => 'q-' + l.necesar === p), pleaca = v => g.linii.filter(l => v.q[l.necesar] > 0);
  drIncepe({ titlu: g.loc, unde: 'Depozit', cheie: drCheie('preda', g.cheie), azi: true, v0: { q: Object.fromEntries(g.linii.map(l => [l.necesar, +l.cantitate])) }, pasi: v => dpPredaPasi(g.linii, v), lipsa: dpPredaLipsa,
    intreb: p => { const l = lin(p); return l ? [`Cât pleacă: ${l.nume}`, `Cerut: ${dpCat(l.cantitate, l.unitate)}`] : p === 'bon' ? DR_BON : ['Nu pleacă nimic?', 'Cererile rămân pe listă.']; },
    camp: (p, v) => { const l = lin(p); return l ? drCat(v.q[l.necesar], l.unitate, l.nume) : p === 'bon' ? drPleaca(pleaca(v).map(x => ({ text: `${x.nume}, ${dpCat(v.q[x.necesar], x.unitate)}` }))) + drBonCamp(v) : ''; },
    citeste: (x, v, p) => { const l = lin(p); if (l) v.q[l.necesar] = dpNr(x); else v.bon = x.value.trim(); }, leg: p => lin(p) ? [['nu', 'Nu pleacă acum']] : [], fa: (k, v, p) => (v.q[lin(p).necesar] = 0, true),
    trimite: s => { const L = pleaca(s.v); if (!L.length) { s.f.inchide(); return true; } return dpPleaca(s.f, g.space, g.sectie, lgBon(s.v.bon), L.map(l => ({ necesar: l.necesar, cantitate: s.v.q[l.necesar] }))); } });
}
function drDinStoc() {
  const L = DP.d.locuri, A = DP.d.articole, art = id => A.find(a => a.id === id) || {}, nr = p => +p.slice(2), cheie = l => dpLoc(l.space, l.sectie);
  drIncepe({ titlu: 'Dau din stoc', unde: 'Depozit', cheie: drCheie('dinstoc'), azi: true, v0: { linii: [{}] }, pasi: dpStocPasi, lipsa: (p, v) => p === 'loc' && !L.some(l => cheie(l) === v.loc) ? 'Alege unde merge.' : dpPredaLipsa(p, v),
    intreb: (p, v) => { if (p === 'loc') return ['Unde merge?', '']; if (p === 'bon') return DR_BON; if (p[0] === 'a') return ['Ce produs pleacă?', '']; const a = art(v.linii[nr(p)].articol); return [`Cât pleacă: ${a.nume}`, a.stoc === null || a.stoc === undefined ? '' : `În depozit: ${dpCat(a.stoc, a.unitate)}`]; },
    camp: (p, v) => { if (p === 'loc') return drRadio('loc', L.map(l => [cheie(l), l.nume]), v.loc); if (p === 'bon') return drPleaca(v.linii.map((l, i) => ({ text: `${art(l.articol).nume}, ${dpCat(l.cantitate, art(l.articol).unitate)}`, ...(v.linii.length > 1 ? { i } : {}) }))) + drBonCamp(v); const i = nr(p), l = v.linii[i];
      return p[0] === 'c' ? drCat(l.cantitate, art(l.articol).unitate, art(l.articol).nume) : `<select class="field" name="articol" aria-labelledby="drTitlu"><option value="">Alege</option>${A.filter(a => !v.linii.some((x, j) => j !== i && x.articol === a.id)).map(a => `<option value="${esc(a.id)}" ${a.id === l.articol ? 'selected' : ''}>${esc(a.nume)}</option>`).join('')}</select>`; },
    citeste: (x, v, p) => { if (p === 'loc') v.loc = x.value; else if (p === 'bon') v.bon = x.value.trim(); else if (p[0] === 'c') v.linii[nr(p)].cantitate = dpNr(x); else if (v.linii[nr(p)].articol !== x.value) v.linii[nr(p)] = { articol: x.value }; },
    leg: (p, v) => p === 'bon' && v.linii.length < A.length ? [['inca', 'Încă un produs']] : p[0] === 'a' && nr(p) ? [['gata', 'Atât pleacă']] : [],
    fa: (k, v, p, b) => { if (k === 'inca') { v.linii.push({}); drMergi('a-' + (v.linii.length - 1)); } else { v.linii.splice(k === 'gata' ? nr(p) : +b.dataset.v, 1); drMergi('bon'); } return false; },
    trimite: s => { const l = L.find(x => cheie(x) === s.v.loc); return dpPleaca(s.f, l.space, l.sectie, lgBon(s.v.bon), s.v.linii.map(x => ({ articol: x.articol, cantitate: x.cantitate }))); } });
}

// Restul foilor gestiunii.
const DR_TIP = [['materie_prima', 'Materie primă'], ['ambalaj', 'Ambalaj'], ['consumabil', 'Consumabil']], DR_UM = [['kg', 'kg'], ['l', 'litri'], ['buc', 'bucăți']], DR_CALE = [['furnizor', 'Furnizor'], ['sofer', 'Șofer']];
const drZi = (nume, val) => drUn(nume, val, `type="date" min="${dpAzi()}"`), drSelect = (nume, L, ales, nou) => `<select class="field" name="${nume}" aria-labelledby="drTitlu"><option value="">Alege</option>${nou ? `<option value="nou" ${ales === 'nou' ? 'selected' : ''}>Produs nou</option>` : ''}${L.map(([k, n]) => `<option value="${esc(k)}" ${k === ales ? 'selected' : ''}>${esc(n)}</option>`).join('')}</select>`;
const drFara = { leg: () => [], fa: () => false }, drText = (x, v) => { v[x.name] = x.value.trim(); };
const DR_PRODUS = { nume: ['Numele produsului', 'Ca pe factură sau pe etichetă.', 'Scrie numele produsului.'], tip: ['Ce fel de produs este?', '', 'Alege ce fel de produs este.'], um: ['În ce se numără?', '', 'Alege în ce se numără.'] };
const drProdusCamp = (p, v) => p === 'nume' ? drUn('nume', v.nume, 'maxlength="120" enterkeyhint="done"') : drRadio(p, p === 'tip' ? DR_TIP : DR_UM, v[p]), drProdusLipsa = (p, v) => (p === 'nume' ? String(v.nume || '').length < 2 : !v[p]) ? DR_PRODUS[p][2] : '';
function drNumara() {
  const A = DP.d.articole.filter(a => a.in_lista).sort((a, b) => !!a.numarat - !!b.numarat), art = p => A.find(a => 'q-' + a.id === p), scrise = v => A.filter(a => v.q[a.id] >= 0 && v.q[a.id] !== null).map(a => ({ articol: a.id, cantitate: v.q[a.id] }));
  drIncepe({ titlu: 'Numără stocul', unde: 'Depozit', cheie: drCheie('numara'), azi: true, v0: { q: {}, sar: {}, pana: '' }, pasi: v => dpNumaraPasi(A, v), intreb: p => [art(p).nume, art(p).numarat ? `Numărat ultima dată pe ${dpZi(art(p).numarat)}.` : ''], camp: (p, v) => drCat(v.q[p.slice(2)], art(p).unitate, art(p).nume),
    citeste: (x, v, p) => { v.q[p.slice(2)] = dpNr(x); delete v.sar[p.slice(2)]; v.pana = ''; }, lipsa: (p, v) => v.sar[p.slice(2)] || v.q[p.slice(2)] >= 0 && v.q[p.slice(2)] !== null ? '' : 'Scrie cât ai numărat.', leg: p => [['zero', 'Nu mai este deloc'], ['sar', 'Sar peste'], ...(p === 'q-' + A[A.length - 1].id ? [] : [['atat', 'Mă opresc aici']])],
    fa: (k, v, p) => { const id = p.slice(2); if (k === 'zero') { v.q[id] = 0; delete v.sar[id]; } else { if (k === 'sar') v.q[id] = null; if (!(v.q[id] >= 0) || v.q[id] === null) v.sar[id] = 1; if (k === 'atat') v.pana = p; } return true; },
    trimite: s => { const L = scrise(s.v); if (!L.length) { s.f.inchide(); return true; } return dpSalveaza(s.f, () => clCheama('dep_numara', { p_linii: L }), dpCate(L.length, 'Un produs numărat.', 'produse numărate.')); } });
}
function drImparte() {
  const H = dpImparte(DP.d).hot, h = p => H.find(x => x.articol === p.slice(2)), gata = new Set(), ales = v => H.filter(x => ['furnizor', 'sofer'].includes(v.c[x.articol])); if (!H.length) return dpIncarca();
  const spune = x => [dpPentru(x.locuri), x.urgent ? 'urgent' : '', x.pana_la ? 'până pe ' + dpZi(x.pana_la) : '', x.liber === null ? '' : 'în depozit ' + dpCat(x.liber, x.unitate), dpDeja(x)].filter(Boolean).join(' · ');
  drIncepe({ titlu: 'De unde vin cererile', unde: 'Depozit', cheie: drCheie('imparte'), azi: true, v0: { c: {}, m: {} }, pasi: v => dpImpartePasi(H, v), intreb: p => p[0] === 'c' ? [`${h(p).nume}, ${dpCat(h(p).total, h(p).unitate)}`, ''] : [`De ce mai cumperi o dată: ${h(p).nume}?`, dpDeja(h(p))],
    camp: (p, v) => { const x = h(p); return p[0] === 'm' ? drUn('motiv', v.m[x.articol], 'maxlength="200" enterkeyhint="done"') : `<p class="ac-text">${esc(spune(x))}</p>${x.locuri.filter(l => l.motiv).map(l => `<p class="dp-nota">„${esc(l.motiv)}”</p>`).join('')}${drRadio('cale', DR_CALE, v.c[x.articol], true)}`; },
    citeste: (x, v, p) => { (p[0] === 'm' ? v.m : v.c)[p.slice(2)] = x.value.trim(); }, lipsa: (p, v) => p[0] === 'm' ? (String(v.m[p.slice(2)] || '').length < 5 ? 'Scrie de ce mai cumperi o dată, în câteva cuvinte.' : '') : v.c[p.slice(2)] ? '' : 'Alege furnizor sau șofer.', leg: p => p[0] === 'c' ? [['apoi', 'Hotărăsc mai târziu']] : [], fa: (k, v, p) => (v.c[p.slice(2)] = 'apoi', true),
    trimite: s => { const A = ales(s.v); if (!A.length) { s.f.inchide(); return true; } return dpSalveaza(s.f, async () => { for (const x of A) { if (gata.has(x.articol)) continue; const cale = s.v.c[x.articol]; await clCheama('dep_aduna', { p_articol: x.articol, p_cale: cale, p_necesare: x.locuri.map(l => l.necesar), p_exceptie: dpDublu(x, cale) ? s.v.m[x.articol] : null }); gata.add(x.articol); } }, 'Împărțit.', async () => { const d = await dpEcran(); return !A.some(x => d.de_hotarat.some(y => y.articol === x.articol && y.locuri.some(l => x.locuri.some(z => z.necesar === l.necesar)))); }); } });
}
function drComanda() {
  const L = DP.d.de_comandat, F = DP.d.furnizori, lin = p => L.find(l => 'q-' + l.linie === p); if (!L.length) return dpIncarca();
  drIncepe({ titlu: 'De comandat la furnizor', unde: 'Depozit', cheie: drCheie('comanda'), azi: true, v0: { furnizor: '', l: L.map(l => String(l.linie)), q: Object.fromEntries(L.map(l => [l.linie, +l.cantitate])) }, pasi: v => dpComandaPasi({ l: v.l.filter(i => lin('q-' + i)) }),
    intreb: p => p === 'furnizor' ? ['Furnizorul', 'De la cine comanzi.'] : p === 'l' ? ['Ce comanzi acum?', ''] : p === 'zi' ? ['Când vine marfa?', ''] : [`Cât comanzi: ${lin(p).nume}`, `Necesar: ${dpCat(lin(p).cantitate, lin(p).unitate)}`],
    camp: (p, v) => p === 'furnizor' ? drUn(p, v.furnizor, 'maxlength="120" list="dpFurn" enterkeyhint="done"') + dpLista('dpFurn', F.map(x => x.nume)) : p === 'l' ? `<div class="ac-lista">${L.map(l => dpBifa('l', l.linie, l.nume, dpCat(l.cantitate, l.unitate), '', v.l.includes(String(l.linie)))).join('')}</div>` : p === 'zi' ? drZi('zi', v.zi) : drCat(v.q[p.slice(2)], lin(p).unitate, lin(p).nume),
    citeste: (x, v, p) => { if (x.name === 'l') v.l = dpAlese(x.form.elements, 'l'); else if (x.name === 'cat') v.q[p.slice(2)] = dpNr(x); else drText(x, v); }, leg: p => p[0] === 'q' ? [['scoate', 'Nu mai trebuie']] : [], fa: (k, v, p) => { DP_FOI.scoate(lin(p)); return false; },
    lipsa: (p, v) => p === 'furnizor' ? (v.furnizor.length < 2 ? 'Scrie furnizorul.' : '') : p === 'l' ? (v.l.some(i => lin('q-' + i)) ? '' : 'Alege ce comanzi.') : p === 'zi' ? (v.zi ? '' : 'Alege ziua în care vine marfa.') : v.q[p.slice(2)] >= +lin(p).cantitate ? '' : `Este nevoie de cel puțin ${dpCat(lin(p).cantitate, lin(p).unitate)}.`,
    trimite: s => { const v = s.v, X = L.filter(l => v.l.includes(String(l.linie))), k = F.find(x => x.nume.toLowerCase() === v.furnizor.toLowerCase()); return dpSalveaza(s.f, () => clCheama('dep_comanda', { p_furnizor: k ? k.nume : v.furnizor, p_cui: k && k.cui || null, p_zi: v.zi, p_linii: X.map(l => ({ linie: l.linie, cantitate: v.q[l.linie] })) }), `Comanda e notată. O vezi la recepții pe ${dpZi(v.zi)}.`, async () => !(await dpEcran()).de_comandat.some(l => X.some(x => x.linie === l.linie))); } });
}
function drCompleteaza(s0) {
  drIncepe({ ...drFara, titlu: s0.nume, unde: 'Depozit', cheie: drCheie('completeaza', s0.articol), azi: true, v0: { pana: plusZile(dpAzi(), 1) }, pasi: () => ['cat', 'cale', 'pana'], intreb: p => p === 'cat' ? ['Cât aduci?', `Au rămas ${dpCat(s0.cantitate, s0.unitate)}, minimul este ${dpCat(s0.minim, s0.unitate)}.`] : p === 'cale' ? ['De unde?', ''] : ['Până când?', ''],
    camp: (p, v) => p === 'cat' ? drCat(v.cat, s0.unitate, s0.nume) : p === 'cale' ? drRadio('cale', DR_CALE, v.cale, true) : drZi('pana', v.pana), citeste: (x, v) => { if (x.name === 'cat') v.cat = dpNr(x); else drText(x, v); }, lipsa: (p, v) => p === 'cat' ? (v.cat > 0 ? '' : 'Scrie cât aduci.') : p === 'cale' ? (v.cale ? '' : 'Alege furnizor sau șofer.') : v.pana ? '' : 'Alege până când.',
    trimite: s => dpSalveaza(s.f, () => clCheama('dep_completeaza', { p_articol: s0.articol, p_cantitate: s.v.cat, p_cale: s.v.cale, p_pana_la: s.v.pana }), s.v.cale === 'sofer' ? 'E pe lista șoferilor.' : 'E la comanda către furnizor.', async () => (await dpEcran()).stoc.sub_minim.some(x => x.articol === s0.articol && x.in_drum)) });
}
function drProdus() {
  const A = DP.d.articole, art = v => A.find(a => a.id === v.id);
  drIncepe({ titlu: 'Produse și minime', unde: 'Depozit', cheie: drCheie('produs'), azi: true, v0: {}, pasi: v => dpProdusPasi(v, A.length), intreb: (p, v) => DR_PRODUS[p] || (p === 'id' ? ['Ce produs?', ''] : [`Minimul din depozit: ${art(v) ? art(v).nume : v.nume}`, 'Sub cât trebuie adus din nou.']),
    camp: (p, v) => p === 'id' ? drSelect('id', A.map(a => [a.id, a.nume]), v.id, true) : p === 'minim' ? drCat(v.minim, art(v) ? art(v).unitate : v.um, 'Minimul') : drProdusCamp(p, v), citeste: (x, v) => { if (x.name === 'cat') v.minim = dpNr(x); else { drText(x, v); if (x.name === 'id') { const a = art(v); v.minim = a && a.minim ? +a.minim : null; } } },
    lipsa: (p, v) => p === 'id' ? (v.id === 'nou' || art(v) ? '' : 'Alege produsul.') : p === 'minim' ? (v.minim >= 0 && v.minim !== null || v.faraMinim ? '' : 'Scrie minimul sau apasă „Nu este stabilit”.') : drProdusLipsa(p, v), leg: p => p === 'minim' ? [['fara', 'Nu este stabilit']] : [], fa: (k, v) => { v.minim = null; v.faraMinim = true; return true; },
    trimite: s => { const v = s.v, a = art(v), nume = a ? a.nume : v.nume, minim = v.minim ?? null; return dpSalveaza(s.f, () => clCheama('dep_articol', { p_denumire: nume, p_tip: a ? 'materie_prima' : v.tip, p_um: a ? a.unitate : v.um, p_minim: minim, p_id: a ? a.id : null }), `${nume} e în listă.`, async () => (await dpEcran()).articole.some(x => x.nume === nume && x.in_lista && (minim === null || +x.minim === minim))); } });
}
function drLamureste(n) {
  const A = DP.d.articole, um = v => { const a = A.find(x => x.id === (n.articol || v.articol)); return a ? a.unitate : v.um || 'unitatea de bază'; };
  drIncepe({ ...drFara, titlu: `${n.nume}, ${dpCat(n.cantitate, n.unitate)}`, unde: 'Depozit', cheie: drCheie('lamureste', n.necesar), azi: true, v0: { nume: n.nume }, pasi: v => dpLamurestePasi(v, n), intreb: (p, v) => DR_PRODUS[p] || (p === 'articol' ? ['Ce produs din listă este?', `Cerut de: ${n.loc}`] : [`Cât are 1 ${n.unitate}, în ${um(v)}?`, 'Este scris pe ambalaj.']),
    camp: (p, v) => p === 'articol' ? drSelect('articol', A.map(a => [a.id, a.nume]), v.articol, true) : p === 'factor' ? drCat(v.factor, um(v), `1 ${n.unitate}`) : drProdusCamp(p, v), citeste: (x, v) => { if (x.name === 'cat') v.factor = dpNr(x); else { drText(x, v); if (x.name === 'articol' || x.name === 'um') { v.cere = false; v.factor = null; } } },
    lipsa: (p, v) => p === 'articol' ? (v.articol === 'nou' || A.some(a => a.id === v.articol) ? '' : 'Alege produsul.') : p === 'factor' ? (v.factor > 0 ? '' : `Scrie cât are 1 ${n.unitate}, în ${um(v)}.`) : drProdusLipsa(p, v),
    trimite: s => { const v = s.v, art = n.articol || (v.articol === 'nou' ? null : v.articol); return dpSalveaza(s.f, async () => { try { await clCheama('dep_lamureste', { p_necesar: n.necesar, p_articol: art, p_factor: n.articol || v.cere ? v.factor : null, p_nou: art ? null : { nume: v.nume, tip: v.tip, um: v.um } }); } catch (e) { if (/^Scrie cât are/.test(e.message || '') && DR === s) { v.cere = true; s.pas = 'factor'; drTine(); } throw e; } }, 'Reținut. Data viitoare nu mai întreabă.', async () => !(await dpEcran()).de_lamurit.some(x => x.necesar === n.necesar)); } });
}
function drAloca() {
  const L = DP.d.cumparaturi.filter(c => c.stare !== 'cumparat'), S = DP.d.soferi, ids = v => L.filter(l => v.l.includes(String(l.linie))).map(l => l.linie); if (!L.length) return dpIncarca();
  drIncepe({ titlu: 'De dat șoferului', unde: 'Depozit', cheie: drCheie('aloca'), azi: true, v0: { l: L.filter(l => l.stare === 'cerut').map(l => String(l.linie)), sofer: S.length === 1 ? S[0].id : '', zi: dpAzi(), de_unde: '' }, pasi: () => ['l', 'sofer', 'zi', 'de_unde'], intreb: p => ({ l: ['Ce cumpără?', ''], sofer: ['Cine cumpără?', ''], zi: ['În ce zi?', ''], de_unde: ['De unde cumpără?', 'Numele magazinului.'] })[p],
    camp: (p, v) => p === 'l' ? `<div class="ac-lista">${L.map(l => dpBifa('l', l.linie, `${l.nume}, ${dpCat(l.cantitate, l.unitate)}`, l.stare === 'alocat' ? `la ${l.sofer}, ${dpZi(l.zi)}` : dpPentru(l.pentru), '', v.l.includes(String(l.linie)))).join('')}</div>` : p === 'sofer' ? drRadio('sofer', S.map(s => [s.id, s.nume]), v.sofer) : p === 'zi' ? drZi('zi', v.zi) : drUn(p, v.de_unde, 'maxlength="120" enterkeyhint="done"'),
    citeste: (x, v) => { if (x.name === 'l') v.l = dpAlese(x.form.elements, 'l'); else { drText(x, v); if (x.name === 'de_unde') v.oriunde = false; } }, lipsa: (p, v) => p === 'l' ? (ids(v).length ? '' : 'Alege ce cumpără.') : p === 'sofer' ? (S.some(s => s.id === v.sofer) ? '' : S.length ? 'Alege șoferul.' : 'Nu este niciun șofer în listă.') : p === 'zi' ? (v.zi ? '' : 'Alege ziua.') : v.de_unde || v.oriunde ? '' : 'Scrie magazinul sau apasă „Alege șoferul de unde”.', leg: p => p === 'de_unde' ? [['oriunde', 'Alege șoferul de unde']] : [], fa: (k, v) => { v.de_unde = ''; v.oriunde = true; return true; },
    trimite: s => { const v = s.v, I = ids(v); return dpSalveaza(s.f, () => clCheama('dep_aloca_sofer', { p_sofer: v.sofer, p_zi: v.zi, p_linii: I, p_de_unde: v.de_unde || null }), 'Șoferul a primit lista.', async () => { const d = await dpEcran(), n = (S.find(x => x.id === v.sofer) || {}).nume; return I.every(i => d.cumparaturi.some(c => c.linie === i && c.stare === 'alocat' && c.sofer === n && c.zi === v.zi)); }); } });
}
// Documentul întors de contabilitate: întâi ce e greșit, apoi numai rândurile acelea.
function drCorecteaza(x, o) {
  const NUME = { furnizor: 'Furnizorul', cui: 'Codul fiscal', numar: 'Numărul', data: 'Data', total: 'Totalul', scadenta: 'Scadența' }, doc = { fel: x.fel, furnizor: x.furnizor, cui: x.cui || null, numar: x.numar, data: x.data, total: +x.total || null, scadenta: x.scadenta || null }, D = v => ({ ...doc, ...v.nou, fel: x.fel });
  drIncepe({ titlu: `De corectat: ${dpDoc(x)}`, unde: o.unde, cheie: drCheie('corecteaza', x.id), azi: true, v0: { ce: [], nou: {} }, pasi: v => dcCorectPasi({ fel: x.fel, ce: v.ce, doc }), intreb: (p, v) => p === 'ce' ? ['Ce corectezi?', ''] : dcIntreb(p, D(v)), camp: (p, v) => p === 'ce' ? `<p class="dp-nota dp-atent">${esc(x.nota)}</p><div class="ac-lista">${dcRanduri(x.fel).map(r => dpBifa('ce', r, NUME[r], r === 'data' || r === 'scadenta' ? (doc[r] ? dpZi(doc[r]) + '.' + doc[r].slice(0, 4) : '') : String(doc[r] || '').replace('.', r === 'total' ? ',' : '.'), '', v.ce.includes(r))).join('')}</div>` : dcUn(p, D(v), { furnizori: o.furnizori }),
    citeste: (t, v) => { if (t.name === 'ce') v.ce = dpAlese(t.form.elements, 'ce'); else v.nou[t.name] = t.name === 'total' ? plNr(t.value) || null : t.value.trim() || null; }, lipsa: (p, v) => p === 'ce' ? (dcCorectPasi({ fel: x.fel, ce: v.ce, doc }).length > 1 ? '' : 'Alege ce corectezi.') : drLipsa(p, D(v)), leg: dcLeg, fa: (k, v) => k === 'farascadenta' ? (v.nou.scadenta = null, true) : false,
    trimite: s => { const nou = Object.fromEntries(dcCorectPasi({ fel: x.fel, ce: s.v.ce, doc }).slice(1).map(r => [r, D(s.v)[r]])); return dpSalveaza(s.f, () => clCheama('document_corecteaza', { p_id: x.id, p: { ...doc, ...nou, avize: [] } }), 'Corectat. Contabilitatea îl verifică din nou.', async () => { const y = (await dcReciteste()).find(q => q.id === x.id); return !y || y.status !== 'neconcordanta'; }); } });
}
function drVerifica(x) {
  drIncepe({ titlu: dpDoc(x), unde: 'Contabilitate', cheie: drCheie('verifica', x.id), azi: true, v0: { nu: false }, pasi: v => dcVerificaPasi(v, x.fel === 'factura' && !x.scadenta), intreb: p => p === 'vezi' ? ['Se potrivește cu documentul?', ''] : p === 'nota' ? ['Ce nu se potrivește?', 'Cine a scris documentul vede textul.'] : [DC_INTREB.scadenta, DC_AJUTOR.scadenta],
    camp: (p, v) => p === 'vezi' ? dcDate(x) : p === 'nota' ? drUn('nota', v.nota, 'maxlength="300" enterkeyhint="done"') : dcUn(p, v), citeste: drText, lipsa: (p, v) => p === 'nota' ? (String(v.nota || '').length < 3 ? 'Scrie ce nu se potrivește.' : '') : p === 'scadenta' ? (v.scadenta ? '' : 'Scrie scadența facturii.') : '', leg: p => p === 'vezi' ? [['nu', 'Nu se potrivește']] : [], fa: (k, v) => (v.nu = true),
    trimite: s => { const v = s.v, st = v.nu ? 'neconcordanta' : 'ok'; return dpSalveaza(s.f, () => clCheama('document_verifica', { p_id: x.id, p_status: st, p_scadenta: v.nu ? null : v.scadenta || null, p_nota: v.nu ? v.nota : '' }), v.nu ? 'Trimis la corectat.' : 'Verificat.', async () => { const y = (await dcReciteste()).find(q => q.id === x.id); return !y || y.status === st; }); } });
}

// ----- Foile gestiunii -----
const DP_FOI = {
  primeste(id) { const r = DP.d.receptii.find(x => String(x.comanda) === id); if (!r) return dpIncarca(); drPrimeste(r); },
  document() { dcNou({ unde: 'Depozit', furnizori: DP.d.furnizori, avize: DP.d.avize, space: '', scrise: async () => { const d = await dpEcran(); return [...d.documente, ...d.bonuri.map(x => ({ ...x, fel: 'bon_fiscal' })), ...d.avize.map(x => ({ ...x, fel: 'aviz' }))]; } }); },
  corecteaza(id) { const x = DP.d.documente.find(q => q.id === id); if (x) drCorecteaza(x, { unde: 'Depozit', furnizori: DP.d.furnizori }); },
  softpro(id) { const x = DP.d.documente.find(q => q.id === id); if (x) dcSoftpro(x); },
  bon() { if (DP.d.cumparaturi_fara_bon.length) drBon(); else dpIncarca(); },
  lamureste(id) { const n = DP.d.de_lamurit.find(x => String(x.necesar) === id); if (n) drLamureste(n); else dpIncarca(); },
  imparte() { drImparte(); },
  comanda() { drComanda(); },
  completeaza(id) { const s = DP.d.stoc.sub_minim.find(x => x.articol === id); if (s) drCompleteaza(s); else dpIncarca(); },
  numara() { drNumara(); },
  produs() { drProdus(); },
  aloca() { drAloca(); },
  linie(id) { const l = DP.d.cumparaturi.find(x => String(x.linie) === id); if (l) DP_FOI.scoate(l); },
  scoate(l) { const f = dpFoaie('Scoate din listă', `<p class="ac-text">${esc(l.nume)}, ${dpCat(l.cantitate, l.unitate)}${l.sofer ? '. Este la ' + esc(l.sofer) + '.' : ''}</p>${(l.pentru || []).map(p => `<p class="dp-nota">${esc(p.loc)}: ${dpCat(p.cantitate, l.unitate)}</p>`).join('')}${dpCamp('De ce', 'motiv', 'maxlength="200"')}`, el => { const m = el.motiv.value.trim(); if (m.length < 5) return dpGresit(f.form, ['Scrie de ce, în câteva cuvinte.', 'motiv']); dpSalveaza(f, () => clCheama('dep_scoate', { p_linie: l.linie, p_motiv: m }), 'Scos. Cererile s-au întors la împărțit.', async () => { const d = await dpEcran(); return ![...d.cumparaturi, ...d.de_comandat].some(x => x.linie === l.linie); }); }); },
  preda(id) { const g = dpPredari(DP.d).find(x => x.cheie === id); if (g) drPreda(g); else dpIncarca(); },
  dinstoc() { drDinStoc(); }
};
const dpPleaca = (f, space, sectie, bon, linii) => dpSalveaza(f, () => clCheama('dep_preda', { p_catre_space: space, p_catre_sectie: sectie || null, p_bon: bon, p_linii: linii }), `Bonul ${bon} e scris. Cine primește află.`, async () => (await dpEcran()).predari_azi.some(p => p.bon === bon && p.produse === linii.length));

// ----- Cere la depozit: responsabilul magazinului și șeful de secție -----
const NS_UM = ['kg', 'g', 'l', 'ml', 'buc', 'bax', 'cutie', 'sac', 'pachet'];
function viewNecesar(params) {
  const vrut = params.s ? NS_LOC.findIndex(l => l.space === params.s && (l.sectie || '') === (params.sectie || '')) : -1, i = vrut >= 0 ? vrut : Math.max(0, NS_LOC.findIndex(l => l.space === locCurenta()));
  const L = NS_LOC.map((l, j) => ({ id: String(j), nume: l.nume, loc: l })); psIncepe('necesar', { locuri: vrut >= 0 ? [L[vrut]] : L, loc: String(i) });
  NS = { loc: NS_LOC[+PS.loc], ale: null }; setTimeout(() => { psArata(); nsIncarca(true); }, 0);
  return `${acBanda('Cere la depozit', '<p class="ac-unde" id="psSus"></p>', 'h1')}<div class="ac" id="ns"><div class="ac-bloc"><div id="ps"></div><div id="nsLista"></div></div></div>`;
}
async function nsIncarca(tot) {
  const s = NS, a = { p_space: s.loc.space, p_sectie: s.loc.sectie || null }, loc = s.loc; if (!document.getElementById('ns')) return; let prod = null;
  try { [s.ale, prod] = await Promise.all([cuTimp(clCheama('necesar_ale_mele', a)), tot ? clCheama('necesar_produse', a).catch(() => []) : null]); s.er = ''; } catch (e) { console.warn('Necesar:', e.message || e); s.er = faraSemnal(e) ? 'Telefonul nu are semnal acum.' : e.message; }
  if (NS !== s || s.loc !== loc) return; if (prod && PS && PS.flux === 'necesar') { PS.produse = prod; const g = document.getElementById('psGasite'); if (g) g.innerHTML = psGasite(); } nsLista();
}
const nsCand = l => l.pana_la ? (l.pana_la === dpAzi() ? 'azi' : 'până pe ' + dpZi(l.pana_la)) : '';
function nsLista() {
  const x = document.getElementById('nsLista'); if (!x) return; const s = NS;
  x.innerHTML = s.er && !s.ale ? `<div class="ac-rand"><b>Cererile nu s-au încărcat<small>${esc(s.er)}</small></b><button class="ac-btn2 lg-mic" type="button" data-ns="reia">Din nou</button></div>` : (s.ale || []).map(n => `<div class="ac-rand ${n.urgent && n.stadiu !== 'plecat' ? 'dp-rosu' : ''}"><b>${esc(n.nume)}, ${dpCat(n.cantitate, n.unitate)}<small>${esc([n.fel === 'lunar' ? 'pe lună' : n.stadiu === 'plecat' ? '' : nsCand(n), nsStare(n)].filter(Boolean).join(' · '))}</small></b>${n.stadiu === 'trimis' ? `<button class="ac-btn2 lg-mic" type="button" data-ns="nu" data-id="${n.id}">Nu mai trebuie</button>` : ''}</div>`).join('');
}
document.addEventListener('click', async e => {
  const b = e.target.closest('[data-ns]'); if (!b || b.disabled) return; if (b.dataset.ns === 'reia') return nsIncarca(true);
  b.disabled = true; try { await cuTimp(clCheama('necesar_anuleaza', { p_id: +b.dataset.id })); toast('Scos. Depozitul află.'); } catch (x) { toast(textEroare(x), true); } nsIncarca();
});

// ----- Documentele: expertul contabil verifică, administrativul vede, responsabilul le introduce pe ale lui -----
const dcCine = () => areRol('EC') ? 'EC' : areRol('ADM') ? 'ADM' : 'RL';
function viewDocumente() { setTimeout(dcIncarca, 0); return `${acBanda('Documente', '', 'h1')}<div class="ac" id="dc"><div class="ac-card"><p class="ac-text">Se încarcă…</p></div></div>`; }
async function dcIncarca() {
  const el = document.getElementById('dc'); if (!el) return; const cine = dcCine();
  try { const r = cine === 'RL' ? await cuTimp(clCheama('documente_ale_mele', { p_space: dcLocul() })) : { documente: await cuTimp(clCheama('documente_de_verificat', {})), avize: [] }; DC = { cine, ...r }; }
  catch (e) { console.error('Documente:', e); if (!DC) el.innerHTML = `<div class="ac-card"><p class="ac-text">Lista nu s-a încărcat.</p><button class="ac-btn" type="button" data-dc-b="reia">Încearcă din nou</button></div>`; return; }
  if (el.isConnected && !document.querySelector('.ac-voal')) dcArata();
}
const dcLocul = () => (NS_LOC.find(l => !l.sectie && l.space === locCurenta()) || NS_LOC.find(l => !l.sectie) || {}).space || locCurenta();
const dcLocNume = () => (NS_LOC.find(l => l.space === dcLocul() && !l.sectie) || {}).nume || 'Magazin';
const dcSub = x => [x.furnizor, dpZi(x.data), x.diferente ? 'marfa nu se potrivește' : '', x.status === 'neconcordanta' ? x.nota : ''].filter(Boolean).join(' · ');
function dcArata() {
  const el = document.getElementById('dc'), D = DC.documente, r = (x, semn) => `<button type="button" class="ac-rand ${semn}" data-dc-b="doc" data-id="${esc(x.id)}"><b>${esc(dpDoc(x))}<small>${esc(dcSub(x))}</small></b></button>`, gr = (t, L, semn = '') => L.length ? `<section class="ac-bloc" data-bloc="${t}"><h2 class="dp-t">${t}</h2>${L.map(x => r(x, semn)).join('')}</section>` : '';
  const rau = D.filter(x => x.status === 'neconcordanta'), sp = D.filter(x => x.status !== 'neconcordanta' && !x.softpro_nr);
  const html = DC.cine === 'RL' ? gr('De corectat', rau, 'dp-rosu') + gr('Fără număr din SoftPro', sp) + '<section class="ac-bloc"><button type="button" class="ac-rand" data-dc-b="nou"><b>Document nou</b></button></section>'
    : gr('De verificat', D.filter(x => x.status === 'de_stabilit')) + gr('Așteaptă corectura', rau) + gr('Verificate, fără număr din SoftPro', D.filter(x => x.status === 'ok' && !x.softpro_nr));
  el.innerHTML = html || '<div class="ac-card"><h2 class="ac-titlu">Nimic de verificat</h2></div>'; el.classList.add('dp-col1');
}
const dcRand = (et, v) => v || v === 0 ? `<div class="cf-rand"><span>${et}</span><b>${esc(v)}</b></div>` : '';
const dcDate = x => `<div class="cf-tabel">${dcRand('Furnizor', x.furnizor)}${dcRand('Cod fiscal', x.cui)}${dcRand('Data', x.data && dpZi(x.data) + '.' + x.data.slice(0, 4))}${dcRand('Total cu TVA', x.total === null || x.total === undefined ? '' : (+x.total).toLocaleString('ro-RO', { minimumFractionDigits: 2 }) + ' lei')}${dcRand('Scadența', x.scadenta && dpZi(x.scadenta) + '.' + x.scadenta.slice(0, 4))}${dcRand('Nr. SoftPro', x.softpro_nr)}${dcRand('Introdus de', x.introdus_de)}</div>${x.diferente ? `<p class="dp-nota dp-atent">${esc(x.diferente)}</p>` : ''}${x.nota ? `<p class="dp-nota dp-atent">${esc(x.nota)}</p>` : ''}${x.poza ? `<button class="ac-btn2" type="button" data-dc-b="poza" data-cale="${esc(x.poza)}">Vezi poza</button>` : ''}`;
const dcReciteste = async () => DC && DC.cine !== 'RL' ? (await clCheama('documente_de_verificat', {})) : DC && document.getElementById('dc') ? (await clCheama('documente_ale_mele', { p_space: dcLocul() })).documente : (await dpEcran()).documente;
function dcSoftpro(x) { const f = dpFoaie(dpDoc(x), `${dcDate(x)}${dpCamp('Numărul din SoftPro', 'nr', 'maxlength="40"')}`, el => { const nr = el.nr.value.trim(); if (!nr) return dpGresit(f.form, ['Scrie numărul din SoftPro.', 'nr']); dpSalveaza(f, () => clCheama('document_softpro', { p_id: x.id, p_nr: nr }), 'Scris.', async () => { const y = (await dcReciteste()).find(q => q.id === x.id); return !y || y.softpro_nr === nr; }); }); }
function dcVerifica(x) {
  if (DC.cine === 'ADM' || x.al_meu || x.status === 'neconcordanta') { acFoaie(dpDoc(x), dcDate(x)); return; } if (x.status === 'ok') return dcSoftpro(x);
  drVerifica(x);
}
document.addEventListener('click', e => {
  const b = e.target.closest('[data-dc-b]'); if (!b) return; const ce = b.dataset.dcB; if (ce === 'reia') return dcIncarca(); if (ce === 'poza') return dcPoza(b.dataset.cale); if (!DC) return;
  if (ce === 'nou') { const space = dcLocul(); return dcNou({ unde: dcLocNume(), furnizori: [], avize: DC.avize, space, scrise: async () => (await clCheama('documente_ale_mele', { p_space: space })).documente }); }
  const x = DC.documente.find(q => q.id === b.dataset.id); if (!x) return; if (DC.cine !== 'RL') return dcVerifica(x); return x.status === 'neconcordanta' ? drCorecteaza(x, { unde: dcLocNume(), furnizori: [] }) : dcSoftpro(x);
});
