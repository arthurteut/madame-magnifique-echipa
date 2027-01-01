// ---------- Un singur pas odată: rebutul scris de pe telefon (#/rebut?nou=1) și cererea către depozit (#/necesar) ----------
// O întrebare pe ecran, Done, apoi următoarea. Ce s-a scris rămâne în telefon până pleacă. Trimit prin funcțiile care există deja: mesaj_trimite și necesar_trimite.
let PS = null;      // { flux, loc, locuri, produse, v, pas, linii, cheie, trimis, er, gata }
const psCheie = f => `mm-pasi-${f}-${SB_USER_ID}`;
const psTine = () => { try { localStorage.setItem(psCheie(PS.flux), JSON.stringify({ zi: ziLocala(), v: PS.v, pas: PS.pas, linii: PS.linii, cheie: PS.cheie, trimis: PS.trimis, loc: PS.loc })); } catch (e) {} };
const psUita = f => { try { localStorage.removeItem(psCheie(f)); } catch (e) {} };
// Ciorna de ieri nu se continuă: marfa și termenele ei nu mai sunt cele de azi.
const psCiorna = f => { try { const c = JSON.parse(localStorage.getItem(psCheie(f))); return c && c.zi === ziLocala() && c.v ? c : null; } catch (e) { return null; } };
const psCtx = () => ({ locuri: PS.locuri.length, azi: ziLocala() }), psLista = () => PS.def ? PS.def.pasi(PS.v) : psPasi(PS.flux, PS.v, psCtx());
// Alte ecrane își aduc pașii prin „def”: pasi, lipsa, intreb, fel (alege, multe, text, numar, ora), optiuni, trimite. Vezi src/plan-lab.js.
const psFel = () => PS.def ? PS.def.fel(PS.pas) : '', psUndeText = () => PS.def ? PS.pas : 'altul', psUndeNr = () => PS.def ? PS.pas : 'cantitate';
function psIncepe(flux, x) {
  const c = psCiorna(flux), bun = c && (!c.loc || x.locuri.some(l => l.id === c.loc)); PS = { flux, produse: [], linii: [], v: {}, cheie: null, trimis: null, er: '', gata: null, ...x };
  if (bun) Object.assign(PS, { v: c.v, linii: c.linii || [], cheie: c.cheie, trimis: c.trimis, loc: c.loc || PS.loc, pas: c.pas });
  if (PS.locuri.length > 1) PS.v.loc = PS.v.loc || PS.loc; else delete PS.v.loc; const L = psLista(); if (!L.includes(PS.pas)) PS.pas = L[0];
}
const PS_INTREB = {
  rebut: { loc: ['Unde ești?', ''], produs: ['Ce scoți de la vânzare?', 'Numele de pe eticheta din vitrină.'], unitate: ['Cum se vinde?', 'Ca pe eticheta de preț.'], motiv: ['De ce?', ''], altul: ['Ce s-a întâmplat?', 'Pe scurt, cu cuvintele tale.'] },
  necesar: { loc: ['Pentru cine?', ''], fel: ['Pentru când?', ''], produs: ['Ce îți trebuie?', 'Numele de pe ambalaj.'], unitate: ['În ce unitate?', 'Ca pe ambalaj.'], termen: ['Până când?', ''], data: ['În ce zi?', 'Ziua în care trebuie să fie la tine.'], trimite: ['Cererea ta', ''] },
  limita: { loc: ['Ce secție?', ''], zile: ['Când se închid comenzile B2B?', 'Din programul secției: cu cât înainte de livrare începe lucrul.'], ora: ['La ce oră?', 'Ultima oră la care secția mai poate primi o schimbare.'] }
};
const psIntreb = () => PS.def ? PS.def.intreb(PS.pas, PS.v) : PS.pas !== 'cantitate' ? PS_INTREB[PS.flux][PS.pas] : PS.flux === 'necesar' ? ['Cât îți trebuie?', 'Cât lipsește de pe raft.'] : PS.v.unitate === 'kg' ? ['Câte kilograme?', 'Cifra de pe cântar.'] : ['Câte bucăți?', 'Numără-le pe cele scoase acum.'];
const psOptiuni = () => PS.def ? (['alege', 'multe'].includes(psFel()) ? PS.def.optiuni(PS.pas, PS.v) : null) : ({ loc: PS.locuri.map(l => [l.id, l.nume]), fel: [['punctual', 'Acum'], ['lunar', 'Pe toată luna']], unitate: (PS.flux === 'rebut' ? ['buc', 'kg'] : NS_UM).map(u => [u, u === 'buc' ? 'bucăți' : u]), motiv: PS_MOTIV, termen: [['urgent', 'Azi, urgent'], ['azi', 'Azi'], ['maine', 'Mâine'], ['alta', 'Altă zi']], zile: [['0', 'În ziua livrării'], ['1', 'Cu o zi înainte'], ...['2', '3', '4', '5'].map(n => [n, `Cu ${n} zile înainte`])] })[PS.pas];
const psScris = () => PS.def ? PS.def.scris || '' : [PS.v.nume && !['loc', 'fel', 'produs', 'trimite'].includes(PS.pas) ? PS.v.nume + (PS.v.cantitate > 0 && PS.pas !== 'cantitate' && PS.v.unitate ? ', ' + psNr(PS.v.cantitate, PS.v.unitate) : '') : ''].join('');
function psCamp() {
  const v = PS.v, p = PS.pas, al = PS.def && PS.def.camp && PS.def.camp(p, v); if (al) return al; const O = psOptiuni(); if (O) return `<div class="mj-chips ps-chips" role="group" aria-labelledby="psTitlu">${O.map(([k, n]) => `<button type="button" data-ps="alege" data-v="${esc(k)}" aria-pressed="${psFel() === 'multe' ? (v[p] || []).includes(k) : v[p] === k}">${esc(n)}</button>`).join('')}</div>`;
  if (psFel() === 'text') return `<input class="field" id="psText" maxlength="200" autocomplete="off" enterkeyhint="done" aria-labelledby="psTitlu" aria-describedby="psAjutor" value="${esc(v[p] || '')}">`;
  if (psFel() === 'numar') { const um = PS.def.um(p, v); return `<div class="fb-cat">${cantHtml(v[p] > 0 || v[p] === 0 ? cmdNr(v[p]) : '', 'id="psCat" aria-describedby="psAjutor"', um, PS.def.titlu)}<b>${esc(um)}</b></div>`; }
  if (p === 'produs') return `<div class="mj-cauta"><input id="psCauta" maxlength="60" autocomplete="off" enterkeyhint="done" aria-labelledby="psTitlu" aria-describedby="psAjutor" value="${esc(PS.scris ?? v.nume ?? '')}"><div class="mj-chips" id="psGasite">${psGasite()}</div></div>`;
  if (p === 'cantitate') return `<div class="fb-cat">${cantHtml(v.cantitate > 0 ? cmdNr(v.cantitate) : '', 'id="psCat" aria-describedby="psAjutor"', v.unitate, v.nume)}<b>${esc(v.unitate)}</b></div>`;
  if (p === 'altul') return `<input class="field" id="psText" maxlength="160" autocomplete="off" enterkeyhint="done" aria-labelledby="psTitlu" aria-describedby="psAjutor" value="${esc(v.altul || '')}">`;
  if (p === 'ora' || psFel() === 'ora') return `<input class="field" id="psOra" type="time" aria-labelledby="psTitlu" aria-describedby="psAjutor" value="${esc(v[p] || '')}">`;
  if (p === 'data') return `<input class="field" id="psData" type="date" min="${ziLocala()}" aria-labelledby="psTitlu" aria-describedby="psAjutor" value="${esc(v.data || '')}">`;
  return `<div class="ac-lista">${PS.linii.map((l, i) => { const c = psCerere(l, ziLocala(), plusZile(ziLocala(), 1)); return `<div class="ac-rand" data-mv="l-${esc(psCurat(l.nume) + l.unitate)}"><b>${esc(l.nume)}, ${psNr(l.cantitate, l.unitate)}<small>${esc(c.pana_la ? [c.urgent ? 'urgent' : '', nsCand(c)].filter(Boolean).join(' · ') : 'pe toată luna')}</small></b><button class="ac-btn2 lg-mic" type="button" data-ps="scoate" data-i="${i}" aria-label="Scoate ${esc(l.nume)}">Scoate</button></div>`; }).join('')}</div>`;
}
function psGasite() {
  const t = PS.scris ?? PS.v.nume ?? '', L = psCauta(t, PS.produse), are = L.some(p => psCurat(p.nume) === psCurat(t));
  return L.map(p => `<button type="button" data-ps="produs" data-v="${PS.produse.indexOf(p)}" aria-pressed="${PS.v.nume === p.nume && (PS.v.cod || null) === (p.cod || null)}">${esc(p.nume)}</button>`).join('') + (!are && psCurat(t).length > 1 ? `<button type="button" data-ps="liber" aria-pressed="${PS.v.nume === t.trim() && !PS.v.stiut}">Nu e în listă: ${esc(t.trim())}</button>` : '');
}
function psArata(muta) {
  const el = document.getElementById('ps'); if (!el || !PS) return; const L = psLista(), i = L.indexOf(PS.pas), loc = PS.locuri.find(l => l.id === (PS.v.loc || PS.loc)), sus = document.getElementById('psSus');
  sus.textContent = PS.def ? PS.def.sus(i + 1, L.length) : [loc && loc.nume, PS.flux === 'limita' ? ziUman(ziLocala()) : '', PS.gata ? '' : `pasul ${i + 1} din ${L.length}`].filter(Boolean).join(' · ');
  const sens = i < PS.ult ? -1 : 1; PS.ult = PS.gata ? -1 : i;
  if (PS.gata) mvPune(el, `<div class="ac-card ps" role="status" data-mv="ps" data-mv-h data-mv-v="gata"><h2>Scris</h2><p>${esc(PS.gata.ce)}</p><button class="ac-btn" type="button" data-ps="inca">Încă un produs</button><button class="iz-leg" type="button" data-ps="retrage">Am greșit, scoate-l</button></div>`, 1);
  else { const [titlu, ajutor] = psIntreb(), scris = psScris();
    mvPune(el, `<form class="ac-card ps" id="psForm" data-mv="ps" data-mv-h data-mv-v="${PS.pas}" data-pas="${PS.pas}" novalidate autocomplete="off">${i || PS.def && !PS.def.acasa ? '<button class="iz-leg" type="button" data-ps="inapoi">Înapoi</button>' : ''}${scris ? `<p class="ps-scris">${esc(scris)}</p>` : ''}<h2 id="psTitlu" tabindex="-1">${titlu}</h2>${psCamp()}${ajutor ? `<small id="psAjutor">${ajutor}</small>` : ''}<p class="kt-err" role="alert" ${PS.er ? '' : 'hidden'}>${esc(PS.er)}</p><button class="ac-btn" type="submit">Done</button>${PS.pas === 'trimite' ? '<button class="iz-leg" type="button" data-ps="inca">Încă un produs</button>' : ''}${PS.def && PS.def.jos ? PS.def.jos(PS.pas, PS.v) : ''}</form>`, sens); }
  const jos = document.getElementById('nsLista'); if (jos) jos.hidden = i > 0 || PS.linii.length > 0;       // cererile de dinainte se văd numai la început
  if (muta) { const c = el.querySelector('#psCauta, #psCat, #psText, #psOra') || el.querySelector('h2'); c.focus({ preventScroll: true }); scrollTo(0, 0); }
}
const psZi = m => { PS.er = m; const e = document.querySelector('#psForm .kt-err'); if (e) { e.textContent = m; e.hidden = !m; } if (m) vibreaza([40, 60, 40]); };
const psMergi = pas => { PS.pas = pas; PS.er = ''; PS.scris = null; psTine(); psArata(true); };
function psCiteste() {
  const x = id => document.getElementById(id), v = PS.v;
  if (x('psCat')) { const t = x('psCat').value.trim(); v[psUndeNr()] = t ? plNr(t) : null; } if (x('psText')) v[psUndeText()] = x('psText').value; if (PS.pas === 'data') v.data = x('psData').value; if (x('psOra')) v[PS.pas] = x('psOra').value;
  if (PS.pas === 'produs' && PS.scris != null && psCurat(PS.scris) !== psCurat(v.nume)) {       // a scris, dar nu a ales
    const e = psExact(PS.scris, PS.produse), t = PS.scris.trim(); if (e) PS.v = psAlege(v, e); else if (t.length < 2) PS.v = psAlege(v, { nume: '' }); else if (psCauta(t, PS.produse).length) return 'Alege din listă.'; else PS.v = psAlege(v, { nume: t }); }
  return PS.def ? PS.def.lipsa(PS.pas, PS.v) : psLipsa(PS.pas, PS.v, psCtx());
}
async function psDone(f) {
  if (PS.pleaca) return; const er = psCiteste(); if (er) return psZi(er); const L = psLista(), i = L.indexOf(PS.pas); PS.er = '';
  if (PS.pas === 'loc' && PS.flux === 'necesar') { const l = PS.locuri.find(x => x.id === PS.v.loc); if (l.id !== PS.loc) { PS.loc = l.id; NS.loc = l.loc; NS.ale = null; PS.produse = []; nsIncarca(true); } }
  if (PS.flux === 'necesar' && L[i + 1] === 'trimite') { PS.linii = nsAdauga(PS.linii, { ...PS.v }); PS.v = { loc: PS.v.loc, fel: PS.v.fel }; return psMergi('trimite'); }
  { const M = psLista(); if (i < M.length - 1) return psMergi(M[i + 1]); }       // răspunsul poate adăuga un pas
  const b = f.querySelector('.ac-btn'); PS.pleaca = true; b.disabled = true; b.textContent = 'Se salvează'; vibreaza(); const s = PS;
  try { await (s.def ? s.def.trimite(s) : s.flux === 'rebut' ? psTrimiteRebut(s) : s.flux === 'limita' ? lmTrimite(s) : psTrimiteCerere(s)); s.pleaca = false; } catch (e) { console.error('Pas:', e); s.pleaca = false; if (PS !== s) return toast(acEroare(e), true); s.er = acEroare(e); vibreaza([40, 60, 40]); psArata(); }
}
async function psTrimiteRebut(s) {
  const p = psRebut(s.v, s.v.loc || s.loc), t = JSON.stringify(p);
  // Răspuns pierdut, apoi omul a schimbat ceva: varianta ajunsă se retrage. Aceeași variantă pleacă cu aceeași cheie și rămâne una singură.
  if (s.cheie && s.trimis !== t) { const a = (await cuTimp(clCheama('mesaj_start', {}), 20000)).fir.find(m => m.cheie === s.cheie); if (a) await cuTimp(clCheama('mesaj_retrage', { p_id: a.id }), 20000); s.cheie = null; }
  s.cheie = s.cheie || mjCheie(); s.trimis = t; if (PS === s) psTine();
  const id = await cuTimp(clCheama('mesaj_trimite', { p: { ...p, cheie: s.cheie } }), 20000), iar = s.ultim === id; psUita('rebut');
  s.gata = { id, ce: `${psNr(s.v.cantitate, s.v.unitate)} ${s.v.nume}, ${s.v.motiv === 'altul' ? s.v.altul.trim() : s.v.motiv}` }; s.ultim = id; s.cheie = s.trimis = null; s.v = { loc: s.v.loc }; s.linii = [];
  if (iar) toast('Era deja scris o dată. Dacă mai sunt, scoate-l și scrie totalul.', true);      // baza ține același text o singură dată în 90 de secunde
  if (PS === s) psArata(true);
}
async function psTrimiteCerere(s) {
  const a = ziLocala(), m = plusZile(a, 1), l = NS_LOC[+(s.v.loc || s.loc)];
  // Retrimiterea aceluiași produs îl corectează, nu îl adună, deci o apăsare reluată nu cere de două ori.
  await cuTimp(clCheama('necesar_trimite', { p_space: l.space, p_sectie: l.sectie || null, p_fel: s.v.fel, p_linii: s.linii.map(x => psCerere(x, a, m)) }), 30000);
  psUita('necesar'); s.linii = []; s.v = { loc: s.v.loc }; s.pas = psLista()[0]; toast('Depozitul a primit cererea.'); if (PS === s) psArata(true); nsIncarca();
}
const psAici = x => PS && !PS.pleaca && document.getElementById('ps') && x;
document.addEventListener('submit', e => { if (e.target.id !== 'psForm') return; e.preventDefault(); if (PS) psDone(e.target); });
document.addEventListener('input', e => {
  if (!psAici(e.target.closest('#psForm'))) return; if (PS.er) psZi(''); if (e.target.id === 'psCauta') { PS.scris = e.target.value; document.getElementById('psGasite').innerHTML = psGasite(); }
  if (e.target.id === 'psText') { PS.v[psUndeText()] = e.target.value; psTine(); } if (e.target.id === 'psCat') { PS.v[psUndeNr()] = plNr(e.target.value) || null; psTine(); }
});
document.addEventListener('change', e => { if (!psAici(e.target.closest('#psForm'))) return; if (PS.er) psZi(''); if (e.target.id === 'psCat') { PS.v[psUndeNr()] = plNr(e.target.value) || null; psTine(); } if (e.target.id === 'psData') { PS.v.data = e.target.value; psTine(); } if (e.target.id === 'psOra') { PS.v[PS.pas] = e.target.value; psTine(); } });
document.addEventListener('click', async e => {
  const b = e.target.closest('[data-ps]'); if (!b) return; const k = b.dataset.ps, v = b.dataset.v; if (k === 'reia') return rnIncarca(); if (!psAici(true)) return;
  if (k === 'alege' && psFel() === 'multe') { const L = PS.v[PS.pas] || []; PS.v[PS.pas] = v === '-' ? ['-'] : L.includes(v) ? L.filter(x => x !== v) : [...L.filter(x => x !== '-'), v]; psTine(); psZi(''); for (const x of b.parentElement.children) x.setAttribute('aria-pressed', PS.v[PS.pas].includes(x.dataset.v)); return; }
  if (k === 'alege') { PS.v[PS.pas] = v; psTine(); psZi(''); for (const x of b.parentElement.children) x.setAttribute('aria-pressed', x === b); return; }
  if (k === 'produs' || k === 'liber') { const c = document.getElementById('psCauta'), p = k === 'liber' ? { nume: c.value.trim() } : PS.produse[+v]; PS.v = psAlege(PS.v, p); PS.scris = null; c.value = p.nume; psTine(); psZi(''); for (const x of b.parentElement.children) x.setAttribute('aria-pressed', x === b); return; }
  if (k === 'inapoi' && PS.def && psLista().indexOf(PS.pas) < 1) return PS.def.iesi();
  if (k === 'inapoi') { const L = psLista(), i = L.indexOf(PS.pas); if (PS.pas === 'trimite' && PS.linii.length) { PS.v = { ...PS.linii[PS.linii.length - 1] }; PS.linii = PS.linii.slice(0, -1); const M = psLista(); return psMergi(M[M.length - 2]); } if (PS.pas === 'produs' && PS.linii.length) { PS.v = { loc: PS.v.loc, fel: PS.v.fel }; return psMergi('trimite'); } return psMergi(L[i - 1]); }
  if (k === 'inca') { PS.gata = null; PS.ult = -1; if (PS.flux === 'rebut') PS.v = { loc: PS.v.loc }; return psMergi('produs'); }
  if (k === 'scoate') { PS.linii.splice(+b.dataset.i, 1); return PS.linii.length ? (psTine(), psArata()) : psMergi('produs'); }
  if (k === 'retrage') { b.disabled = true; const s = PS; try { await cuTimp(clCheama('mesaj_retrage', { p_id: s.gata.id })); s.gata = null; s.ultim = null; toast('Scos.'); if (PS === s) psMergi('produs'); } catch (x) { console.error('Rebut, retragere:', x); b.disabled = false; toast(acEroare(x), true); } }
});

// ----- Rebutul, scris pe loc de cine e în magazin. Lista pentru bonul de consum rămâne în rebut.js -----
const rnLocuri = () => D.spatii.filter(s => s.tip === 'magazin' && locatiiOperative().includes(s)), rnVede = () => !!ME && !ME.vedeTot && areRol('RL', 'V', 'BAR', 'PP + B') && rnLocuri().length > 0;
function viewRebutNou() { setTimeout(rnIncarca, 0); return `${acBanda('Rebut', '<p class="ac-unde" id="psSus"></p>', 'h1')}<div class="ac"><div class="ac-bloc" id="ps"><div class="ac-card"><p class="ac-text">Se încarcă…</p></div></div></div>`; }
async function rnIncarca() {
  const el = document.getElementById('ps'); if (!el) return; let d;
  try { d = await cuTimp(clCheama('mesaj_start', {})); } catch (e) { console.error('Rebut:', e); if (el.isConnected) el.innerHTML = '<div class="ac-card"><p class="ac-text">Lista de produse încă nu s-a încărcat.</p><button class="ac-btn" type="button" data-ps="reia">Încearcă din nou</button></div>'; return; }
  if (!el.isConnected) return; const L = rnLocuri().map(s => ({ id: s.id, nume: numeLoc(s.id) })), aici = L.find(l => l.id === d.loc);      // locul turei e sigur; altfel se întreabă
  psIncepe('rebut', { locuri: aici ? [aici] : L, loc: aici ? aici.id : L.length === 1 ? L[0].id : null, produse: msGestiune(d.gestiune) }); psArata();
}
