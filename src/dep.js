// ---------- Depozitul: „Azi” al gestiunii, cererile către depozit (#/necesar) și documentele pentru contabilitate (#/documente) ----------
// Un rând deschide o foaie cu un singur Done. Ce apare și în ce ordine: src/dep-motor.js; drepturile și socotelile sunt în bază (migrarea 0077).
let DP = null, DP_AM = false, NS_LOC = [], NS = null, DC = null;
const dpVerifica = async () => { DP = NS = DC = null; NS_LOC = []; DP_AM = await SB.rpc('necesar_locurile_mele').then(r => { if (r.error) return false; NS_LOC = r.data || []; return true; }, () => false); };      // fără migrarea 0077, nimic nu se vede
const dpVede = () => DP_AM && areRol('GD') && !ME.vedeTot, nsVede = () => DP_AM && NS_LOC.length > 0, dcVede = () => DP_AM && areRol('EC', 'ADM', 'RL');
const dpMeniu = a => !ME ? [] : [...(nsVede() ? [['Cere la depozit', '#/necesar', a === 'necesar']] : []), ...(dcVede() ? [['Documente', '#/documente', a === 'documente']] : [])];
const dpAzi = () => ziLocala(), dpCant = (val, nume, x, unit) => cantHtml(val === '' ? '' : cmdNr(val), `name="${x}"`, unit, nume).replace('placeholder="0"', 'placeholder="cât"');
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
const dpSelect = (et, nume, L, gol = 'Alege') => `<label class="lg-camp">${et}<select class="field" name="${nume}"><option value="">${gol}</option>${L.map(([v, n]) => `<option value="${esc(v)}">${esc(n)}</option>`).join('')}</select></label>`;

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
function dcCampuri(v = {}, o = {}) {
  const fel = o.fel || DC_FEL;
  return `${fel.length > 1 ? lgAlege('fel', fel, 'Ce document este') : `<input type="hidden" name="fel" value="${fel[0][0]}">`}${v.fix ? '' : dpCamp(fel.length === 1 && fel[0][0] === 'bon_fiscal' ? 'Magazinul' : 'Furnizorul', 'furnizor', `maxlength="120" list="dcFurn" value="${esc(v.furnizor || '')}"`) + dpLista('dcFurn', (o.furnizori || []).map(f => f.nume))}
    <div data-dc="cui" ${v.fix && v.cui || fel[0][0] === 'bon_fiscal' && fel.length === 1 ? 'hidden' : ''}>${dpCamp('Codul fiscal', 'cui', `inputmode="numeric" maxlength="14" value="${esc(v.cui || '')}"`)}</div>${dpCamp('Numărul', 'numar', `maxlength="40" value="${esc(v.numar || '')}"`)}${dpCamp('Data', 'data', `type="date" max="${plusZile(dpAzi(), 1)}" value="${esc(v.data || dpAzi())}"`)}
    <div data-dc="total">${dpCamp('Totalul cu TVA, în lei', 'total', `inputmode="decimal" maxlength="14" value="${v.total ? esc(String(v.total).replace('.', ',')) : ''}"`)}</div><div data-dc="scadenta">${dpCamp('Scadența, dacă e scrisă', 'scadenta', `type="date" value="${esc(v.scadenta || '')}"`)}</div><div data-dc="avize"></div>${o.fara_poza ? '' : lgPozaHtml('Fă o poză')}`;
}
function dcLeaga(form, v = {}, o = {}) {
  const el = form.elements, cui = x => String(x || '').replace(/\D/g, ''); if (v.fel && form.querySelector('[type=radio][name=fel]')) el.fel.value = v.fel;
  const arata = () => { const f = el.fel.value; form.querySelector('[data-dc=total]').hidden = f === 'aviz'; form.querySelector('[data-dc=scadenta]').hidden = f !== 'factura'; if (!(v.fix && v.cui)) form.querySelector('[data-dc=cui]').hidden = f === 'bon_fiscal';
    const box = form.querySelector('[data-dc=avize]'), A = f === 'factura' && cui(el.cui.value) ? (o.avize || []).filter(a => cui(a.cui) === cui(el.cui.value)) : [], k = A.map(a => a.id).join(); if (box.dataset.k !== k) { box.dataset.k = k; box.innerHTML = A.length ? `<p class="dp-et">Avizele acoperite de factură</p><div class="ac-lista">${A.map(a => dpBifa('aviz', a.id, 'Aviz ' + a.numar, a.data ? dpZi(a.data) : '', '', false)).join('')}</div>` : ''; } };
  form.addEventListener('change', e => { if (e.target.name === 'furnizor') { const f = (o.furnizori || []).find(x => x.nume.toLowerCase() === e.target.value.trim().toLowerCase()); if (f && f.cui) el.cui.value = f.cui; } arata(); }); arata();
}
const dcCiteste = (el, v = {}) => { const f = el.fel.value; return { fel: f, furnizor: v.fix ? v.furnizor : el.furnizor.value.trim(), cui: f === 'bon_fiscal' ? null : el.cui.value.trim() || v.cui || null, numar: el.numar.value.trim(), data: el.data.value, total: f === 'aviz' ? null : plNr(el.total.value) || null, scadenta: f === 'factura' && el.scadenta.value || null, avize: el.aviz ? dpAlese(el, 'aviz') : [] }; };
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
const drTine = () => { try { localStorage.setItem(DR.def.cheie, JSON.stringify({ zi: dpAzi(), v: DR.v, pas: DR.pas, doc: DR.doc })); } catch (e) {} }, drUita = s => { try { localStorage.removeItem(s.def.cheie); } catch (e) {} };
function drIncepe(def) {
  let c = null; try { c = JSON.parse(localStorage.getItem(def.cheie)); } catch (e) {} if (c && (!c.v || def.azi && c.zi !== dpAzi())) c = null; const v = { ...def.v0, ...(c && c.v) }; if (def.v0.q) v.q = { ...def.v0.q, ...v.q };
  DR = { def, v, pas: c && c.pas, doc: c && c.doc || null, poza: null, ult: -1, er: '' }; const L = drLista(); if (!L.includes(DR.pas)) DR.pas = L[0];
  const f = DR.f = acFoaie(def.titlu, '<p class="dr-sus" id="drSus"></p><div id="dr"></div>'), x = f.el, ia = t => { if (!t.name || t.name === 'poza') return; def.citeste(t, DR.v, DR.pas); drTine(); drViu(); };
  x.addEventListener('submit', e => { e.preventDefault(); drDone(); });
  x.addEventListener('input', e => { ia(e.target); if (DR.er) drGresit(''); });
  x.addEventListener('change', e => { if (e.target.name === 'poza') DR.poza = e.target.files[0] || DR.poza; else ia(e.target); if (DR.er) drGresit(''); });
  x.addEventListener('click', e => { const b = e.target.closest('[data-dr]'); if (!b || b.disabled) return; const k = b.dataset.dr; if (k === 'inapoi') { const L = drLista(); return drMergi(L[L.indexOf(DR.pas) - 1]); } if (def.fa(k, DR.v, DR.pas, b)) { drTine(); drDone(); } });
  drArata(true);
}
const drViuHtml = () => DR.def.viu ? DR.def.viu(DR.pas, DR.v) : '', drViu = () => { const x = document.getElementById('drViu'); if (x && x.dataset.t !== drViuHtml()) { x.dataset.t = drViuHtml(); mvPune(x, x.dataset.t); } };
const drCat = (val, unit, nume) => `<div class="fb-cat">${cantHtml(val >= 0 && val !== null && val !== undefined ? cmdNr(val) : '', 'name="cat"', unit, nume)}<b>${esc(unit)}</b></div>`;
const drRadio = (nume, L, ales, doi) => `<div class="lg-alege ${doi ? 'dp-doi' : ''}" role="radiogroup" aria-labelledby="drTitlu">${L.map(([k, n]) => `<label><input type="radio" name="${nume}" value="${esc(k)}" ${ales === k ? 'checked' : ''}><span>${esc(n)}</span></label>`).join('')}</div>`;
const drUn = (nume, val, x) => `<input class="field" name="${nume}" aria-labelledby="drTitlu" aria-describedby="drAjutor" value="${esc(val || '')}" ${x}>`;
function drArata(muta) {
  const el = document.getElementById('dr'), D = DR.def, p = DR.pas, L = drLista(), i = L.indexOf(p), [titlu, aj] = D.intreb(p, DR.v), sens = i < DR.ult ? -1 : 1; DR.ult = i; if (!el) return;
  document.getElementById('drSus').textContent = `${D.unde} · ${dpZi(dpAzi())} · pasul ${i + 1} din ${L.length}`; const leg = ([k, t]) => `<button class="iz-leg" type="button" data-dr="${k}">${t}</button>`;
  mvPune(el, `<form class="ps dr" id="drForm" data-pas="${p}" data-mv="dr" data-mv-h data-mv-v="${p}" novalidate autocomplete="off">${i ? leg(['inapoi', 'Înapoi']) : ''}<h2 id="drTitlu" tabindex="-1">${esc(titlu)}</h2>${D.camp(p, DR.v)}${aj ? `<small id="drAjutor">${esc(aj)}</small>` : ''}<p class="kt-err" role="alert" ${DR.er ? '' : 'hidden'}>${esc(DR.er)}</p><button class="ac-btn" type="submit">Done</button>${D.leg(p, DR.v).map(leg).join('')}</form>`, sens, el);
  DR.f.form = document.getElementById('drForm'); { const x = document.getElementById('drViu'); if (x) { x.dataset.t = drViuHtml(); x.innerHTML = x.dataset.t; } } if (muta) { (el.querySelector('.q-n, input.field:not([type=date])') || document.getElementById('drTitlu')).focus({ preventScroll: true }); DR.f.el.firstElementChild.scrollTop = 0; }
}
const drGresit = m => { DR.er = m; const e = DR.f.form.querySelector('.kt-err'); if (e) { e.textContent = m; e.hidden = !m; } if (m) vibreaza([40, 60, 40]); }, drMergi = p => { DR.pas = p; DR.er = ''; drTine(); drArata(true); };
async function drDone() {
  const s = DR, er = s.def.lipsa(s.pas, s.v); if (er) return drGresit(er); const L = drLista(), i = L.indexOf(s.pas); if (i < L.length - 1) return drMergi(L[i + 1]);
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

// ----- Foile gestiunii -----
const DP_FOI = {
  primeste(id) { const r = DP.d.receptii.find(x => String(x.comanda) === id); if (!r) return dpIncarca(); drPrimeste(r); },
  document() { dcNou({ unde: 'Depozit', furnizori: DP.d.furnizori, avize: DP.d.avize, space: '', scrise: async () => { const d = await dpEcran(); return [...d.documente, ...d.bonuri.map(x => ({ ...x, fel: 'bon_fiscal' })), ...d.avize.map(x => ({ ...x, fel: 'aviz' }))]; } }); },
  corecteaza(id) { const x = DP.d.documente.find(q => q.id === id); if (x) dcCorecteaza(x, { furnizori: DP.d.furnizori }); },
  softpro(id) { const x = DP.d.documente.find(q => q.id === id); if (x) dcSoftpro(x); },
  bon() { if (DP.d.cumparaturi_fara_bon.length) drBon(); else dpIncarca(); },
  lamureste(id) {
    const n = DP.d.de_lamurit.find(x => String(x.necesar) === id); if (!n) return dpIncarca(); const A = DP.d.articole, UM = [['kg', 'kg'], ['l', 'litri'], ['buc', 'bucăți']];
    const f = dpFoaie(`${n.nume}, ${dpCat(n.cantitate, n.unitate)}`, `${n.articol ? '' : dpSelect('Ce produs din listă este', 'articol', A.map(a => [a.id, a.nume]), 'Produs nou') + `<div data-nou>${dpCamp('Numele produsului', 'nume', `maxlength="120" value="${esc(n.nume)}"`)}${dpTip}${lgAlege('um', UM, 'Se numără în')}</div>`}<div data-factor ${n.articol ? '' : 'hidden'}><label class="lg-camp"><span>Cât are 1 ${esc(n.unitate)}, în <span data-um></span></span><input class="field" name="factor" inputmode="decimal" maxlength="10"></label></div>`, el => {
      const art = n.articol || el.articol.value, um = dpUmBaza(art, el), nou = art ? null : { nume: el.nume.value.trim(), tip: el.tip.value, um: el.um.value }, factor = f.form.querySelector('[data-factor]').hidden ? null : plNr(el.factor.value) || null;
      const rau = nou && nou.nume.length < 2 ? ['Scrie numele produsului.', 'nume'] : nou && !nou.tip ? ['Alege ce fel de produs este.', ''] : nou && !nou.um ? ['Alege în ce se numără.', ''] : !f.form.querySelector('[data-factor]').hidden && !factor ? [`Scrie cât are 1 ${n.unitate}, în ${um}.`, 'factor'] : null; if (rau) return dpGresit(f.form, rau);
      dpSalveaza(f, async () => { try { await clCheama('dep_lamureste', { p_necesar: n.necesar, p_articol: art || null, p_factor: factor, p_nou: nou }); } catch (e) { if (/^Scrie cât are/.test(e.message || '')) { f.form.querySelector('[data-factor]').hidden = false; arata(); } throw e; } }, 'Reținut. Data viitoare nu mai întreabă.', async () => !(await dpEcran()).de_lamurit.some(x => x.necesar === n.necesar));
    });
    const arata = () => { const el = f.form.elements, art = n.articol || el.articol.value, um = dpUmBaza(art, el); if (!n.articol) { f.form.querySelector('[data-nou]').hidden = !!art; } f.form.querySelector('[data-um]').textContent = um || 'unitatea de bază'; }; arata(); f.form.addEventListener('change', arata);
  },
  imparte() {
    const H = dpImparte(DP.d).hot, f = dpFoaie('De unde vin cererile', H.map((h, i) => `<fieldset class="dp-im" data-i="${i}"><legend>${esc(h.nume)}, ${dpCat(h.total, h.unitate)}${h.urgent ? ' <em>urgent</em>' : ''}</legend><p>${esc([dpPentru(h.locuri), h.pana_la ? 'până pe ' + dpZi(h.pana_la) : '', h.liber === null ? '' : 'în depozit ' + dpCat(h.liber, h.unitate), dpDeja(h)].filter(Boolean).join(' · '))}</p>${h.locuri.filter(l => l.motiv).map(l => `<p>„${esc(l.motiv)}”</p>`).join('')}<div class="lg-alege dp-doi">${[['furnizor', 'Furnizor'], ['sofer', 'Șofer']].map(([k, n]) => `<label><input type="radio" name="c${i}" value="${k}"><span>${n}</span></label>`).join('')}</div><div data-motiv hidden>${dpCamp('De ce mai cumperi o dată', 'm' + i, 'maxlength="200"')}</div></fieldset>`).join(''), el => {
      const A = H.map((h, i) => ({ h, i, cale: el['c' + i].value, motiv: el['m' + i].value.trim() })).filter(x => x.cale), r = A.find(x => dpDublu(x.h, x.cale) && x.motiv.length < 5), rau = !A.length ? ['Alege furnizor sau șofer la cel puțin un produs.', ''] : r ? [`Scrie de ce mai cumperi o dată: ${r.h.nume}.`, 'm' + r.i] : null; if (rau) return dpGresit(f.form, rau);
      dpSalveaza(f, async () => { for (const x of A) { if (x.gata) continue; await clCheama('dep_aduna', { p_articol: x.h.articol, p_cale: x.cale, p_necesare: x.h.locuri.map(l => l.necesar), p_exceptie: dpDublu(x.h, x.cale) ? x.motiv : null }); x.gata = true; f.form.querySelector(`[data-i="${x.i}"]`).disabled = true; } }, 'Împărțit.', async () => { const d = await dpEcran(); return !A.some(x => d.de_hotarat.some(h => h.articol === x.h.articol && h.locuri.some(l => x.h.locuri.some(y => y.necesar === l.necesar)))); });
    });
    f.form.addEventListener('change', e => { const s = e.target.closest('.dp-im'); if (s && e.target.type === 'radio') s.querySelector('[data-motiv]').hidden = !dpDublu(H[+s.dataset.i], e.target.value); });
  },
  comanda() {
    const L = DP.d.de_comandat, f = dpFoaie('De comandat la furnizor', `<div class="ac-lista">${L.map(l => dpBifa('l', l.linie, l.nume, `necesar ${dpCat(l.cantitate, l.unitate)}`, `${dpCant(l.cantitate, l.nume, 'q-' + l.linie, l.unitate)}<button class="ac-btn2 lg-mic" type="button" data-scoate="${l.linie}" aria-label="Scoate ${esc(l.nume)}">Scoate</button>`)).join('')}</div>${dpCamp('Furnizorul', 'furnizor', 'maxlength="120" list="dpFurn"')}${dpLista('dpFurn', DP.d.furnizori.map(x => x.nume))}${dpCamp('Când vine', 'zi', `type="date" min="${dpAzi()}"`)}`, el => {
      const ids = dpAlese(el, 'l').map(Number), X = L.filter(l => ids.includes(l.linie)).map(l => ({ ...l, scris: dpNr(el['q-' + l.linie]) })), mic = X.find(x => !(x.scris >= x.cantitate)), rau = !X.length ? ['Alege ce comanzi.', ''] : mic ? [`${mic.nume}: este nevoie de cel puțin ${dpCat(mic.cantitate, mic.unitate)}.`, 'q-' + mic.linie] : el.furnizor.value.trim().length < 2 ? ['Scrie furnizorul.', 'furnizor'] : !el.zi.value ? ['Alege ziua în care vine marfa.', 'zi'] : null; if (rau) return dpGresit(f.form, rau);
      const nume = el.furnizor.value.trim(), k = DP.d.furnizori.find(x => x.nume.toLowerCase() === nume.toLowerCase()); dpSalveaza(f, () => clCheama('dep_comanda', { p_furnizor: k ? k.nume : nume, p_cui: k ? k.cui : null, p_zi: el.zi.value, p_linii: X.map(x => ({ linie: x.linie, cantitate: x.scris })) }), `Comanda e notată. O vezi la recepții pe ${dpZi(el.zi.value)}.`, async () => !(await dpEcran()).de_comandat.some(l => ids.includes(l.linie)));
    }); f.form.addEventListener('click', e => { const b = e.target.closest('[data-scoate]'); if (b) DP_FOI.scoate(L.find(l => l.linie === +b.dataset.scoate)); });
  },
  completeaza(id) {
    const s = DP.d.stoc.sub_minim.find(x => x.articol === id); if (!s) return dpIncarca();
    const f = dpFoaie(s.nume, `<p class="ac-text">Au rămas ${dpCat(s.cantitate, s.unitate)}, minimul este ${dpCat(s.minim, s.unitate)}.</p><div class="lg-cat"><span>Cât aduci</span>${dpCant('', s.nume, 'cat', s.unitate)}<b>${s.unitate}</b></div>${lgAlege('cale', [['furnizor', 'Furnizor'], ['sofer', 'Șofer']], 'De unde')}${dpCamp('Până când', 'pana', `type="date" min="${dpAzi()}" value="${plusZile(dpAzi(), 1)}"`)}`, el => {
      const c = dpNr(el.cat), rau = !(c > 0) ? ['Scrie cât aduci.', 'cat'] : !el.cale.value ? ['Alege furnizor sau șofer.', ''] : !el.pana.value ? ['Alege până când.', 'pana'] : null; if (rau) return dpGresit(f.form, rau);
      dpSalveaza(f, () => clCheama('dep_completeaza', { p_articol: s.articol, p_cantitate: c, p_cale: el.cale.value, p_pana_la: el.pana.value }), el.cale.value === 'sofer' ? 'E pe lista șoferilor.' : 'E la comanda către furnizor.', async () => (await dpEcran()).stoc.sub_minim.some(x => x.articol === s.articol && x.in_drum));
    });
  },
  numara() {
    const A = DP.d.articole.filter(a => a.in_lista).sort((a, b) => !!a.numarat - !!b.numarat), f = dpFoaie('Numără stocul', `${A.length > 10 ? dpCamp('Caută', 'caut', 'type="search"') : ''}<div class="ac-lista">${A.map(a => dpRand(a.nume, a.numarat ? `numărat pe ${dpZi(a.numarat)}` : 'nenumărat', `${dpCant('', a.nume, 'q-' + a.id, a.unitate)}<b class="dp-u">${a.unitate}</b>`)).join('')}</div>`, el => {
      const L = A.map(a => ({ articol: a.id, nume: a.nume, cantitate: dpNr(el['q-' + a.id]) })).filter(x => x.cantitate !== null), rau = L.find(x => !(x.cantitate >= 0)); if (rau) return dpGresit(f.form, [`Scrie numai cifre: ${rau.nume}.`, 'q-' + rau.articol]); if (!L.length) return dpGresit(f.form, ['Scrie cel puțin o cantitate.', 'q-' + A[0].id]); dpSalveaza(f, () => clCheama('dep_numara', { p_linii: L.map(({ articol, cantitate }) => ({ articol, cantitate })) }), dpCate(L.length, 'Un produs numărat.', 'produse numărate.'));
    }); if (f.form.elements.caut) f.form.elements.caut.addEventListener('input', e => { const t = e.target.value.trim().toLowerCase(); f.form.querySelectorAll('.dp-l').forEach((x, i) => { x.hidden = !A[i].nume.toLowerCase().includes(t); }); });
  },
  produs() {
    const A = DP.d.articole, f = dpFoaie('Produse și minime', `${A.length ? dpSelect('Produsul', 'id', A.map(a => [a.id, a.nume]), 'Produs nou') : ''}<div data-nou>${dpCamp('Numele produsului', 'nume', 'maxlength="120"')}${dpTip}${lgAlege('um', [['kg', 'kg'], ['l', 'litri'], ['buc', 'bucăți']], 'Se numără în')}</div>${dpCamp('Minimul din depozit', 'minim', 'inputmode="decimal" maxlength="10" placeholder="de stabilit"')}`, el => {
      const a = A.find(x => el.id && x.id === el.id.value), minim = el.minim.value.trim() === '' ? null : plNr(el.minim.value), rau = minim !== null && !(minim >= 0) ? ['Scrie minimul numai în cifre.', 'minim'] : a ? null : el.nume.value.trim().length < 2 ? ['Scrie numele produsului.', 'nume'] : !el.tip.value ? ['Alege ce fel de produs este.', ''] : !el.um.value ? ['Alege în ce se numără.', ''] : null; if (rau) return dpGresit(f.form, rau);
      const nume = a ? a.nume : el.nume.value.trim(); dpSalveaza(f, () => clCheama('dep_articol', { p_denumire: nume, p_tip: a ? 'materie_prima' : el.tip.value, p_um: a ? a.unitate : el.um.value, p_minim: minim, p_id: a ? a.id : null }), `${nume} e în listă.`, async () => (await dpEcran()).articole.some(x => x.nume === nume && x.in_lista && (minim === null || +x.minim === minim)));
    }); f.form.addEventListener('change', e => { if (e.target.name !== 'id') return; const a = A.find(x => x.id === e.target.value); f.form.querySelector('[data-nou]').hidden = !!a; f.form.elements.minim.value = a && a.minim ? cmdNr(a.minim) : ''; });
  },
  aloca() {
    const L = DP.d.cumparaturi.filter(c => c.stare !== 'cumparat'), S = DP.d.soferi, f = dpFoaie('De dat șoferului', `<div class="ac-lista">${L.map(l => dpBifa('l', l.linie, `${l.nume}, ${dpCat(l.cantitate, l.unitate)}`, l.stare === 'alocat' ? `la ${l.sofer}, ${dpZi(l.zi)}` : dpPentru(l.pentru), '', l.stare === 'cerut')).join('')}</div>${lgAlege('sofer', S.map(s => [s.id, s.nume]), 'Șoferul')}${dpCamp('Ziua', 'zi', `type="date" min="${dpAzi()}" value="${dpAzi()}"`)}${dpCamp('Magazinul de unde cumpără', 'de_unde', 'maxlength="120"')}`, el => {
      const ids = dpAlese(el, 'l').map(Number), rau = !ids.length ? ['Alege ce cumpără.', ''] : !S.length || !el.sofer.value ? ['Alege șoferul.', ''] : !el.zi.value ? ['Alege ziua.', 'zi'] : null; if (rau) return dpGresit(f.form, rau);
      dpSalveaza(f, () => clCheama('dep_aloca_sofer', { p_sofer: el.sofer.value, p_zi: el.zi.value, p_linii: ids, p_de_unde: el.de_unde.value.trim() || null }), 'Șoferul a primit lista.', async () => { const d = await dpEcran(), s = (S.find(x => x.id === el.sofer.value) || {}).nume; return ids.every(i => d.cumparaturi.some(c => c.linie === i && c.stare === 'alocat' && c.sofer === s && c.zi === el.zi.value)); });
    }); if (S.length === 1) f.form.elements.sofer.checked = true;
  },
  linie(id) { const l = DP.d.cumparaturi.find(x => String(x.linie) === id); if (l) DP_FOI.scoate(l); },
  scoate(l) { const f = dpFoaie('Scoate din listă', `<p class="ac-text">${esc(l.nume)}, ${dpCat(l.cantitate, l.unitate)}${l.sofer ? '. Este la ' + esc(l.sofer) + '.' : ''}</p>${(l.pentru || []).map(p => `<p class="dp-nota">${esc(p.loc)}: ${dpCat(p.cantitate, l.unitate)}</p>`).join('')}${dpCamp('De ce', 'motiv', 'maxlength="200"')}`, el => { const m = el.motiv.value.trim(); if (m.length < 5) return dpGresit(f.form, ['Scrie de ce, în câteva cuvinte.', 'motiv']); dpSalveaza(f, () => clCheama('dep_scoate', { p_linie: l.linie, p_motiv: m }), 'Scos. Cererile s-au întors la împărțit.', async () => { const d = await dpEcran(); return ![...d.cumparaturi, ...d.de_comandat].some(x => x.linie === l.linie); }); }); },
  preda(id) { const g = dpPredari(DP.d).find(x => x.cheie === id); if (g) drPreda(g); else dpIncarca(); },
  dinstoc() { drDinStoc(); }
};
const dpTip = lgAlege('tip', [['materie_prima', 'Materie primă'], ['ambalaj', 'Ambalaj'], ['consumabil', 'Consumabil']], 'Ce fel de produs este');
const dpUmBaza = (art, el) => art ? (DP.d.articole.find(a => a.id === art) || {}).unitate || '' : el.um ? el.um.value : '';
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
function dcCorecteaza(x, o) {
  const f = dpFoaie(`De corectat: ${dpDoc(x)}`, `<p class="dp-nota dp-atent">${esc(x.nota)}</p>${dcCampuri(x, { ...o, fel: DC_FEL.filter(k => k[0] === x.fel), fara_poza: true })}`, el => { const v = dcCiteste(el), rau = dpLipsaDoc(v); if (rau) return dpGresit(f.form, rau); dpSalveaza(f, () => clCheama('document_corecteaza', { p_id: x.id, p: v }), 'Corectat. Contabilitatea îl verifică din nou.', async () => { const y = (await dcReciteste()).find(q => q.id === x.id); return !y || y.status !== 'neconcordanta'; }); });
  dcLeaga(f.form, x, {});
}
function dcVerifica(x) {
  if (DC.cine === 'ADM' || x.al_meu || x.status === 'neconcordanta') { acFoaie(dpDoc(x), dcDate(x)); return; } if (x.status === 'ok') return dcSoftpro(x);
  const f = dpFoaie(dpDoc(x), `${dcDate(x)}${x.fel === 'factura' && !x.scadenta ? dpCamp('Scadența', 'scadenta', 'type="date"') : ''}`, el => { if (el.scadenta && !el.scadenta.value) return dpGresit(f.form, ['Scrie scadența facturii.', 'scadenta']); trimite('ok', '', el.scadenta ? el.scadenta.value : null, 'Verificat.'); });
  const trimite = (st, nota, sc, text) => dpSalveaza(f, () => clCheama('document_verifica', { p_id: x.id, p_status: st, p_scadenta: sc, p_nota: nota }), text, async () => { const y = (await dcReciteste()).find(q => q.id === x.id); return !y || y.status === st; });
  f.form.insertAdjacentHTML('beforeend', '<div data-nu hidden>' + dpCamp('Ce nu se potrivește', 'nota', 'maxlength="300"') + '</div><button class="ac-btn2" type="button" data-nu-b>Nu se potrivește</button>');
  f.form.querySelector('[data-nu-b]').addEventListener('click', e => { const n = f.form.querySelector('[data-nu]'); if (n.hidden) { n.hidden = false; e.target.textContent = 'Trimite la corectat'; n.querySelector('input').focus(); return; } const t = f.form.elements.nota.value.trim(); if (t.length < 3) return dpGresit(f.form, ['Scrie ce nu se potrivește.', 'nota']); trimite('neconcordanta', t, null, 'Trimis la corectat.'); });
}
document.addEventListener('click', e => {
  const b = e.target.closest('[data-dc-b]'); if (!b) return; const ce = b.dataset.dcB; if (ce === 'reia') return dcIncarca(); if (ce === 'poza') return dcPoza(b.dataset.cale); if (!DC) return;
  if (ce === 'nou') { const space = dcLocul(); return dcNou({ unde: (NS_LOC.find(l => l.space === space && !l.sectie) || {}).nume || 'Magazin', furnizori: [], avize: DC.avize, space, scrise: async () => (await clCheama('documente_ale_mele', { p_space: space })).documente }); }
  const x = DC.documente.find(q => q.id === b.dataset.id); if (!x) return; if (DC.cine !== 'RL') return dcVerifica(x); return x.status === 'neconcordanta' ? dcCorecteaza(x, {}) : dcSoftpro(x);
});
