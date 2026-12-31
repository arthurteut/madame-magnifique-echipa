// ---------- „Scrie”: un singur loc în care omul scrie orice, iar platforma duce mesajul la cine poate face ceva ----------
// Motorul (mesaje-motor.js) citește mesajul pe telefon; baza hotărăște cine îl primește și îl duce. Nimic nu pleacă fără o apăsare a omului.
let MJ = null, MJ_TEXT = '', MJ_OM = null;                                                  // MJ: datele paginii; MJ_TEXT: ce scria, dacă iese și se întoarce
const MJ_ROL = { 'PP + B': 'artizan', LOG: 'livrator', GD: 'depozit', DP: 'laborator', EC: 'contabilitate', RL: 'responsabil magazin' };
// Cheia mesajului: merge și pe telefoanele fără crypto.randomUUID.
const mjCheie = () => { const b = crypto.getRandomValues(new Uint8Array(16)); b[6] = b[6] & 15 | 64; b[8] = b[8] & 63 | 128; return [...b].map((x, i) => ([4, 6, 8, 10].includes(i) ? '-' : '') + x.toString(16).padStart(2, '0')).join(''); };
const mjScurt = n => String(n || '').split(' ')[0], mjSi = a => a.length < 2 ? a.join('') : a.slice(0, -1).join(', ') + ' și ' + a[a.length - 1];
// Ce s-a trimis și încă nu e confirmat: același text pleacă din nou cu aceeași cheie, și după ce omul a ieșit din pagină.
let MJ_TINUT = null; const MJ_SS = 'mj-trimis';
const mjTine = x => { MJ_TINUT = x; try { if (x) sessionStorage.setItem(MJ_SS, JSON.stringify(x)); else sessionStorage.removeItem(MJ_SS); } catch (e) {} };
const mjTinut = () => { let x = MJ_TINUT; if (!x) try { x = JSON.parse(sessionStorage.getItem(MJ_SS)); } catch (e) {} return x && x.om === SB_USER_ID ? x : null; };
const mjSterge = text => { if (MJ_TEXT.trim() !== text) return false; MJ_TEXT = ''; const t = document.getElementById('mjText'); if (t) { t.value = ''; t.placeholder = 'Scrie'; mjInalt(); } return true; };
function viewScrie(params) {
  if (MJ) MJ.raspund = MJ.p = null;                                                 // un răspuns început nu rămâne agățat de următorul mesaj
  const gh = ghCatre(params);                                                       // venit din ghid: mesajul are deja oamenii lui
  setTimeout(() => mjIncarca(params), 0);
  return `${acBanda('Mesaj', '', 'h1')}<div class="ac mj" id="mj"><div class="mj-fir" id="mjFir"><p class="ac-text">Se încarcă…</p></div><div id="mjCard" aria-live="polite" tabindex="-1"></div>
    <form class="mj-jos" id="mjForm"><label class="sr-only" for="mjText">Mesajul tău</label><textarea id="mjText" rows="1" maxlength="2000" placeholder="${gh ? 'Scrie lui ' + esc(gh.oameni.length > 1 ? 'unuia dintre ei' : mjScurt(gh.oameni[0].nume)) : 'Scrie'}" enterkeyhint="send">${esc(MJ_TEXT)}</textarea><button type="submit" aria-label="Mai departe"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 19V5M6 11l6-6 6 6"/></svg></button></form></div>`;
}
async function mjIncarca(params = {}) {
  let d = null; try { d = await clCheama('mesaj_start', {}); } catch (e) {
    console.error('Mesaje:', e); if (!document.getElementById('mj')) return;
    if (/PGRST202|could not find the function/i.test((e.code || '') + ' ' + (e.message || ''))) { location.replace('#/semnalari?nou=1' + (typeof AC !== 'undefined' && AC && AC.s && AC.s.loc ? '&s=' + enc(AC.s.loc) : '')); return; }      // baza nu are încă mesajele: rămâne formularul de semnalare
    if (!MJ) { document.getElementById('mjFir').innerHTML = `<div class="ac-card"><div class="ac-stare">Mesajele încă nu s-au încărcat.</div><button class="ac-btn2" type="button" data-mj="reia">Încearcă din nou</button></div>`; return; }
  }
  if (!document.getElementById('mj')) return; if (d) MJ = { ...(MJ || {}), ...d, gestiune: msGestiune(d.gestiune) };
  const tin = d && !MJ.p && mjTinut(), ajuns = tin && MJ.fir.find(m => m.cheie === tin.cheie); if (ajuns) { mjTine(null); if (mjSterge(tin.text)) params = { m: ajuns.id }; }      // a ajuns, deși răspunsul s-a pierdut
  mjFir(); mjInalt(); if (params.m) { const el = document.getElementById('mj-' + params.m); if (el) { el.scrollIntoView({ block: 'center' }); return; } } if (MJ.fir.length) mjLaCapat();
}
const mjLaCapat = () => requestAnimationFrame(() => scrollTo({ top: document.body.scrollHeight }));
const mjInalt = () => { const t = document.getElementById('mjText'); if (t) { t.style.height = 'auto'; t.style.height = Math.min(t.scrollHeight, 150) + 'px'; } };
const mjPericol = m => m.fel === 'neconform' && m.catre.length > 0;                         // rebutul are destinatar numai când e un pericol; hotărăște baza
const mjStare = m => m.fel === 'neconform' ? (m.bon ? 'Pe bonul de consum ' + m.bon : 'În anexa la bonul de consum') + (mjPericol(m) ? ' · a ajuns la ' + mjSi(m.catre.map(mjScurt)) : '') : m.stare === 'gata' ? (m.fel === 'om' ? 'Citit' : `Rezolvat${m.facut_de ? ' de ' + mjScurt(m.facut_de) : ''}`) : m.stare === 'nu' ? 'Închis' : m.stare === 'lucru' ? 'Se ocupă cineva' : 'A ajuns la ' + mjSi(m.catre.map(mjScurt));
function mjRand(m) {
  const linii = m.linii.map(l => msLinie(m.fel === 'neconform' ? { ...l, nume: msCurat(l.nume) } : l)).join(', '), sus = [m.al_meu ? '' : m.de_la, m.fel === 'om' ? '' : mjPericol(m) ? 'Pericol în produs' : MS_FEL[m.fel], m.urgent ? 'Urgent' : ''].filter(Boolean).join(' · ');
  return `<article class="mj-m ${m.al_meu ? 'eu' : 'lor'} ${m.stare}" id="mj-${m.id}">${sus ? `<small>${esc(sus)}</small>` : ''}<p>${esc(m.text)}</p>${linii && m.fel !== 'om' ? `<b>${esc(linii)}</b>` : ''}${m.raspuns ? `<q>${esc(m.raspuns)}</q>` : ''}
    <div class="mj-p">${m.al_meu ? `<span>${esc(mjStare(m))}</span>${m.stare === 'nou' ? `<button type="button" data-mj="retrage" data-id="${m.id}">Retrage</button>` : ''}`
      : m.pentru_mine && ['nou', 'lucru'].includes(m.stare) ? `<button class="mj-gata" type="button" data-mj="gata" data-id="${m.id}">${m.fel === 'om' ? 'Am citit' : 'Done'}</button><button type="button" data-mj="raspunde" data-id="${m.id}">Răspunde</button>` : `<span>${esc(mjStare(m))}</span>`}</div></article>`;
}
function mjFir() {
  const el = document.getElementById('mjFir'); if (!el || !MJ) return; let zi = '';
  el.innerHTML = MJ.fir.length ? MJ.fir.map(m => { const z = ziLocala(new Date(m.la)), cap = z !== zi ? `<h2 class="mj-zi">${z === ziLocala() ? 'Azi' : esc(ziUman(z))}</h2>` : ''; zi = z; return cap + mjRand(m); }).join('')
    : `<div class="mj-gol"></div>`;
}
// ----- Cardul de confirmare: ce am înțeles, unde merge, o apăsare -----
const mjOm = id => (MJ.oameni.find(o => o.id === id) || {}).nume || '';
const mjP = () => { const p = MJ.p; return { fel: p.fel, space_id: p.loc, catre: p.fel === 'om' ? p.catre : null, rol: p.fel === 'om' && !p.catre ? p.rol : null, urgent: p.urgent, motiv: p.motiv,
  linii: mjLinii(p).map(l => ({ id: l.id, cod: l.cod, nume: l.nume, unitate: l.unitate, cantitate: l.cantitate })) }; };
const mjRebut = p => p.fel === 'neconform', mjLinii = p => mjRebut(p) ? p.scoase : p.linii, mjCompleta = p => !mjRebut(p) || !p.scris && p.scoase.length > 0 && p.scoase.every(l => !l.variante && l.cantitate > 0);      // p.scris: un produs căutat și neales oprește trimiterea
// Căutarea unui produs din gestiune; ce nu e acolo intră cu numele scris de om.
const mjCauta = t => { const c = msNorm(t).split(' ').filter(Boolean); if (!c.length) return []; const g = MJ.gestiune.map((x, i) => ({ x, i })).filter(({ x }) => c.every(k => msNorm(x.nume).split(' ').some(n => n.startsWith(k)))).slice(0, 6).map(({ x, i }) => [i, x.nume]); return t.trim().length > 2 && g.length < 3 ? [...g, ['t', '„' + t.trim() + '”']] : g; };
const mjGasite = t => mjCauta(t).map(([k, et]) => `<button type="button" data-mj="adauga" data-v="${k}">${esc(et)}</button>`).join('');
const MJ_PLUS = '<button class="mj-plus" type="button" data-mj="plus">+ Produs</button>';
const mjGataDeDus = p => p.fel && (p.fel === 'om' ? p.catre || p.rol : p.loc);
const mjMerge = p => p.cine && p.cine.length ? `<p class="mj-merge">Merge la <b>${esc(mjSi(p.cine.map(x => x.nume)))}</b></p>` : '';
async function mjPropune() {
  const p = MJ.p; p.cine = null; p.er = ''; mjCard(); if (!mjGataDeDus(p)) return; const ver = p.ver = (p.ver || 0) + 1;
  try { const c = await clCheama('mesaj_catre_cine', { p: { ...mjP(), text: p.text } }); if (MJ.p !== p || p.ver !== ver) return; p.cine = c; if (mjRebut(p)) { const el = document.getElementById('mjMerge'); if (el) el.innerHTML = mjMerge(p); return; } if (!c.length) p.er = 'Nu am găsit pe nimeni acum. Alege un om.'; } catch (e) { if (MJ.p !== p || p.ver !== ver || mjRebut(p)) return; p.er = acEroare(e); } mjCard();
}
function mjCard() {
  const el = document.getElementById('mjCard'); if (!el) return; const p = MJ.p; document.getElementById('mjForm').hidden = !!p; if (!p) { el.innerHTML = ''; return; }
  const locuri = locatiiOperative(), chip = (k, v, et, on) => `<button type="button" data-mj="${k}" data-v="${esc(v)}" aria-pressed="${!!on}">${esc(et)}</button>`, chips = x => `<div class="mj-chips">${x.join('')}</div>`;
  const intreb = !p.fel || p.alege ? `<h2>${p.fel || p.schimba ? 'Unde îl duc?' : 'Ce fel de mesaj e?'}</h2>${chips(Object.entries(MS_FEL).filter(([k]) => p.schimba || k !== 'altceva').sort((a, b) => p.variante.includes(b[0]) - p.variante.includes(a[0])).map(([k, et]) => chip('fel', k, k === 'om' ? 'Pentru un coleg' : et, p.fel === k)))}` : '';
  const om = p.fel === 'om' && !p.catre && !p.rol, oameni = p.dintre.length ? MJ.oameni.filter(o => p.dintre.includes(o.id)) : MJ.oameni;
  const cine = om ? `<h2>Cui îi scrii?</h2><div class="mj-chips mj-oameni">${oameni.map(o => chip('om', o.id, o.nume, false)).join('')}</div>` : '';
  const loc = p.fel && p.fel !== 'om' && !p.loc ? `<h2>Unde ești?</h2>${chips(locuri.map(s => chip('loc', s.id, numeLoc(s.id), false)))}` : '';
  const reb = mjRebut(p), L = mjLinii(p);
  const cauta = x => `<div class="mj-cauta"><input id="mjProd" type="search" placeholder="Produsul" autocomplete="off" aria-label="Produsul" value="${esc(p.scris || '')}"><div class="mj-chips" id="mjGasite">${mjGasite(p.scris || '')}${x || ''}</div></div>`;
  const linii = p.fel && p.fel !== 'om' ? L.map((l, i) => l.variante ? `<h2>Care ${l.fara && l.q.n && l.q.u !== 'x' ? String(l.q.n).replace('.', ',') + ' ' : ''}${esc(l.nume)}?</h2>${reb && p.rand === i ? cauta() : chips([...l.variante.map(v => chip('prod', i + ':' + (reb ? v.cod : v.id), v.nume, false)), ...(reb ? [...(l.variante.length || l.fara ? [] : [chip('scris', i, '„' + l.nume + '”', false)]), chip('cauta', i, l.fara ? 'Alege produsul' : 'Altul', false), `<button type="button" data-mj="scoate" data-v="${i}" aria-label="Scoate ${esc(l.nume)}">×</button>`] : [])])}`
    : `<label class="mj-l"><input inputmode="decimal" value="${l.cantitate === null ? '' : String(l.cantitate).replace('.', ',')}" placeholder="${reb ? '' : 'câte'}" data-mj-nr="${i}" aria-label="Cantitatea: ${esc(l.nume)}">${reb ? (l.cod ? `<i>${l.unitate}</i>` : `<button class="mj-um" type="button" data-mj="um" data-v="${i}" aria-label="Schimbă unitatea">${l.unitate}</button>`) : ''}<span>${esc(l.nume)}</span>${reb ? `<button class="mj-x" type="button" data-mj="scoate" data-v="${i}" aria-label="Scoate ${esc(l.nume)}">×</button>` : ''}</label>`).join('')
    + (reb && p.loc && !L.some(l => l.variante) ? L.length && !p.cauta ? MJ_PLUS : cauta() : '') : '';
  const alese = !L.some(l => l.variante), merge = reb ? `<div id="mjMerge">${mjMerge(p)}</div>` : mjMerge(p) ? mjMerge(p) : p.er ? `<p class="mj-merge">${esc(p.er)}</p>` : '';
  const gata = reb ? p.loc && L.length && alese : p.cine && p.cine.length && (p.fel === 'om' || alese);
  el.innerHTML = `<div class="mj-m eu"><p>${esc(p.text)}</p></div><div class="ac-card mj-card">${p.fel && !p.alege ? `<p class="ac-et">${esc([p.fel === 'om' ? '' : MS_FEL[p.fel], p.loc && p.fel !== 'om' ? numeLoc(p.loc) : '', p.urgent ? 'Urgent' : ''].filter(Boolean).join(' · ') || 'Mesaj')}</p>` : ''}${intreb}${cine}${loc}${linii}${merge}
    ${gata ? `<button class="ac-btn" type="button" data-mj="trimite" ${p.pleaca || !mjCompleta(p) ? 'disabled' : ''}>${reb ? 'Scoate din gestiune' : 'Trimite'}</button>` : ''}<div class="ac-doi">${(gata || reb) && !p.alege ? '<button class="ac-btn2" type="button" data-mj="schimba">Altundeva</button>' : ''}<button class="ac-btn2" type="button" data-mj="inapoi">Mai scriu</button></div></div>`;
 mjLaCapat();
}
function mjCiteste(text, x = {}) {
  const r = msCiteste(text, MJ), locuri = locatiiOperative(), loc = MJ.loc && locuri.some(s => s.id === MJ.loc) ? MJ.loc : locuri.length === 1 ? locuri[0].id : null;
  const tin = mjTinut(), iar = !!tin && tin.text === text;
  MJ.p = { cheie: iar ? tin.cheie : mjCheie(), incercat: iar, text, propus: r.fel, fel: r.fel, variante: r.variante, linii: r.linii, scoase: r.scoase, motiv: r.motiv, catre: r.catre, rol: r.rol, dintre: r.alege, urgent: r.urgent, loc, ...x }; mjPropune(); document.getElementById('mjCard').focus({ preventScroll: true });
}
const mjTimp = x => Promise.race([x, new Promise((_, nu) => setTimeout(() => nu(new Error('Nu a plecat încă. Încearcă din nou.')), 20000))]);
// După o trimitere fără răspuns: întâi se citește dacă mesajul a ajuns, ca să nu plece de două ori.
async function mjAjuns(p) { MJ.fir = (await mjTimp(clCheama('mesaj_start', {}))).fir; return MJ.fir.find(m => m.cheie === p.cheie); }
// Firul se deschide la mesajul trimis; dacă era deja acolo, la cel existent.
async function mjGataTrimis(p, id) { if (MJ.p === p) MJ.p = null; mjTine(null); GH_CATRE = null; mjSterge(p.text); await mjIncarca({ m: id }); if (MJ.p) return; mjCard(); const el = document.getElementById('mj-' + id); if (el) el.scrollIntoView({ block: 'center' }); }
// Mesajul din bază spune același lucru ca și cardul?
const mjLaFel = (m, p) => { const f = L => JSON.stringify(L.map(l => [String(l.cod || l.id || l.nume).trim().slice(0, 60), l.cantitate ?? null, p.fel === 'neconform' ? l.unitate : null])); return m.fel === p.fel && (p.fel === 'om' ? !p.catre || m.catre.includes(mjOm(p.catre)) : m.space_id === p.loc) && f(m.linii) === f(mjLinii(p)); };
// Omul a corectat cardul după ce prima variantă ajunsese: cea veche se retrage. Numai un refuz al bazei închide cardul; o eroare de rețea îl lasă deschis.
async function mjInlocuieste(p, a) {
  try { await mjTimp(clCheama('mesaj_retrage', { p_id: a.id })); } catch (e) { if (e.code !== 'P0001') throw e; toast('A ajuns deja prima variantă. ' + acEroare(e), true); await mjGataTrimis(p, a.id); return false; }
  p.cheie = mjCheie(); return true;
}
async function mjTrimite() {
  const p = MJ.p; if (!p || p.pleaca || !mjCompleta(p)) return; p.pleaca = true; const b = document.querySelector('#mjCard .ac-btn'); if (b) b.disabled = true;
  try {
    const iar = p.incercat, a = iar && await mjAjuns(p);
    if (a && mjLaFel(a, p)) return await mjGataTrimis(p, a.id);
    if (a && !await mjInlocuieste(p, a)) return;
    // Pe rețea slabă nu rămâne agățat; aceeași cheie nu trimite de două ori.
    const duce = () => { mjTine({ om: SB_USER_ID, text: p.text, cheie: p.cheie }); return mjTimp(clCheama('mesaj_trimite', { p: { ...mjP(), cheie: p.cheie, text: p.text, propus: p.propus, urgent: p.urgent, cuvinte: msCuvinte(p.text, MJ.oameni) } })); };
    let id = await duce();
    // La o reluare, prima trimitere poate ajunge abia acum: se compară ce e în bază cu ce e pe card.
    const m = iar && await mjAjuns(p); if (m && !mjLaFel(m, p)) { if (!await mjInlocuieste(p, m)) return; id = await duce(); }
    vibreaza(); const card = document.querySelector('.mj-card'); await new Promise(g => setTimeout(g, bravo(card)));
    await mjGataTrimis(p, id);
  } catch (e) { console.error('Mesaj, trimitere:', e); p.pleaca = false; p.incercat = true; vibreaza([40, 60, 40]); p.er = ''; mjCard(); toast(acEroare(e), true); }
}
document.addEventListener('submit', e => { if (e.target.id !== 'mjForm') return; e.preventDefault(); const t = document.getElementById('mjText'), v = t.value.trim(); if (!v || !MJ) { t.focus(); return; } t.blur(); const r = MJ.raspund; MJ.raspund = null; mjCiteste(v, r ? { fel: 'om', propus: 'om', catre: r, dintre: [], raspund: r } : ghPentruMesaj() || {}); });
document.addEventListener('input', e => { if (e.target.id === 'mjText') { MJ_TEXT = e.target.value; mjInalt(); } const i = e.target.dataset && e.target.dataset.mjNr; if (i !== undefined && MJ && MJ.p) { const v = e.target.value.trim().replace(',', '.'), l = mjLinii(MJ.p)[+i], n = /^\d{1,4}(\.\d{1,3})?$/.test(v) && +v > 0 ? +v : null; l.cantitate = mjRebut(MJ.p) && l.unitate === 'buc' && n % 1 ? null : n; const b = document.querySelector('[data-mj=trimite]'); if (b) b.disabled = MJ.p.pleaca || !mjCompleta(MJ.p); }
  if (e.target.id === 'mjProd') { MJ.p.scris = e.target.value.trim(); const b = document.querySelector('[data-mj=trimite]'); if (b) b.disabled = MJ.p.pleaca || !mjCompleta(MJ.p); document.getElementById('mjGasite').innerHTML = mjGasite(e.target.value); } });
// Căutarea deschisă și lăsată goală se închide când omul trece la alt rând.
const mjInchide = () => { const p = MJ.p; if (!p.cauta || p.scris) return false; p.cauta = null; p.scris = ''; return true; };
document.addEventListener('focusin', e => { if (!e.target.dataset || e.target.dataset.mjNr === undefined || !MJ || !MJ.p || !mjInchide()) return; const c = document.querySelector('#mjCard .mj-cauta'), b = document.querySelector('[data-mj=trimite]'); if (c) c.outerHTML = MJ_PLUS; if (b) b.disabled = MJ.p.pleaca || !mjCompleta(MJ.p); });
document.addEventListener('keydown', e => { if (e.target.id === 'mjProd' && e.key === 'Enter') e.preventDefault(); if (e.target.id === 'mjText' && e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); e.target.form.requestSubmit(); } });
document.addEventListener('click', async e => {
  const b = e.target.closest('[data-mj]'); if (!b) return; const k = b.dataset.mj, v = b.dataset.v, p = MJ && MJ.p, id = +b.dataset.id;
  if (k === 'reia') return mjIncarca(); if (!MJ) return;
  if (k === 'trimite') return mjTrimite();
  if (k === 'inapoi') {
    if (p.pleaca) return; if (p.incercat) { try { const a = await mjAjuns(p); if (a) return mjGataTrimis(p, a.id); } catch (x) { toast('Nu a plecat încă. Încearcă din nou.', true); return; } }
    MJ.raspund = p.raspund || null; MJ.p = null; mjCard(); const t = document.getElementById('mjText'); t.focus(); mjInalt(); return; }
  if (k === 'fel' || k === 'schimba' || k === 'plus' || k === 'cauta') p.scris = '';
  if (k === 'schimba') { p.alege = p.schimba = true; mjCard(); return; }
  if (k === 'fel') { GH_CATRE = null; p.dintre = []; p.fel = v; p.alege = false; if (v === 'om') { p.catre = null; p.rol = null; } mjPropune(); return; }
  if (k === 'om') { p.catre = v; mjPropune(); return; }
  if (k === 'loc') { p.loc = MJ.loc = v; mjPropune(); return; }
  if (k === 'prod' && mjRebut(p)) { const [i, cod] = v.split(':'), l = p.scoase[+i], a = l.variante.find(x => x.cod === cod); p.scoase[+i] = { ...a, q: l.q, cantitate: msCat(l.q, a.unitate) }; mjCard(); return; }
  if (k === 'scoate') { e.preventDefault(); p.scoase.splice(+v, 1); if (p.rand === +v || !p.scoase.length) { p.rand = null; p.scris = ''; } else if (p.rand > +v) p.rand--; mjCard(); return; }
  if (k === 'cauta') { p.rand = +v; mjCard(); document.getElementById('mjProd').focus(); return; }
  if (k === 'scris') { const l = p.scoase[+v]; p.scoase[+v] = { cod: null, nume: l.nume, unitate: l.unitate, q: l.q, cantitate: msCat(l.q, l.unitate) }; mjCard(); return; }
  if (k === 'um') { e.preventDefault(); const l = p.scoase[+v]; l.unitate = l.unitate === 'kg' ? 'buc' : 'kg'; if (l.unitate === 'buc' && l.cantitate % 1) l.cantitate = null; mjInchide(); mjCard(); return; }
  if (k === 'plus') { p.cauta = {}; mjCard(); document.getElementById('mjProd').focus(); return; }
  if (k === 'adauga') { const t = document.getElementById('mjProd').value.trim(), i = p.rand ?? p.scoase.length, q = (p.scoase[i] || {}).q || {}, g = v === 't' ? { cod: null, nume: t, unitate: 'buc' } : MJ.gestiune[+v]; p.scoase[i] = { cod: g.cod, nume: g.nume, unitate: g.unitate, q, cantitate: q.n ? msCat(q, g.unitate) : null }; p.cauta = p.rand = null; p.scris = ''; mjCard(); const c = document.querySelector(`[data-mj-nr="${i}"]`); if (c) c.focus(); return; }
  if (k === 'prod') { const [i, pid] = v.split(':'), l = p.linii[+i], ales = l.variante.find(x => String(x.id) === pid); p.linii[+i] = { ...ales, cantitate: l.cantitate }; mjPropune(); return; }
  if (k === 'raspunde') { const m = MJ.fir.find(x => x.id === id); MJ.raspund = m.de_la_id; const t = document.getElementById('mjText'); t.placeholder = 'Răspunzi lui ' + mjScurt(m.de_la); t.focus(); return; }
  if (k === 'gata' || k === 'retrage') {
    if (b.disabled) return; b.disabled = true;
    try { await clCheama(k === 'gata' ? 'mesaj_gata' : 'mesaj_retrage', { p_id: id }); vibreaza(); await mjIncarca({ m: id }); if (k === 'retrage') toast('Mesajul e retras.'); } catch (x) { console.error('Mesaj:', x); b.disabled = false; toast(acEroare(x), true); }
  }
});
