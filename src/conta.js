// ---------- Contabilitatea (#/contabilitate): Azi, Închidere, Documente ----------
// O singură citire (conta_ecran). Baza hotărăște ce vede fiecare: documentele sensibile rămân închise până le deschide conducerea pe rol (horeca.conta_acces).
// Fișierul merge direct în spațiul privat „contabilitate”; se deschide numai după ce deschiderea a intrat în jurnal, cu un link de 60 de secunde.
let CT = null, CT_ROL = null;
const CT_LUCRU = {}, CT_ERORI = {}, CT_DESCHISE = new Set();   // ce se salvează, ce n-a mers și ce rând e deschis
const ctVerifica = async () => { const vl = vlVerifica(); CT = null; for (const o of [CT_LUCRU, CT_ERORI]) for (const k in o) delete o[k]; CT_DESCHISE.clear(); CT_ROL = areRol('GM', 'EC', 'ADM') ? await SB.rpc('conta_am').then(r => r.error ? null : r.data || null, () => null) : null; await vl; };
const ctMeniu = a => [...(CT_ROL ? [['Contabilitate', '#/contabilitate', a === 'contabilitate']] : []), ...vlMeniu(a)];
const ctUrl = o => '#/contabilitate?' + Object.entries(o).filter(([, v]) => v).map(([k, v]) => `${k}=${enc(v)}`).join('&');
const ctTab = () => (document.getElementById('ct') || { dataset: {} }).dataset;

function viewConta(params) {
  const l = ctLunaBuna(params.l, ziLocala()) ? params.l : '', p = CT_PASI[params.p] ? params.p : '', t = CT_ROL === 'GM' ? 'gm' : p ? 'pas' : ['azi', 'documente'].includes(params.t) ? params.t : 'inchidere';
  setTimeout(ctIncarca, 0);
  const titlu = p && t === 'pas' ? CT_PASI[p][0] : 'Contabilitate';
  return `<div class="kt" id="ct" data-l="${l}" data-t="${t}" data-p="${t === 'pas' ? p : ''}"><section class="band kt-band"><div class="wrap">${t === 'pas' ? `<a class="kt-inapoi" href="${ctUrl({ l })}">Închidere</a>` : ''}<h1>${titlu}</h1><p id="ctSus"></p></div></section>
    ${t === 'gm' || t === 'pas' ? '' : `<nav class="kt-taburi" aria-label="Contabilitate">${[['azi', 'Azi'], ['inchidere', 'Închidere'], ['documente', 'Documente']].map(([k, n]) => `<a href="${ctUrl({ t: k, l })}" ${t === k ? 'aria-current="page"' : ''}>${n}</a>`).join('')}</nav>`}
    <div class="kt-corp" id="ctCorp"><p>Se încarcă…</p></div></div>`;
}
async function ctIncarca() {
  const cutie = document.getElementById('ct'); if (!cutie) return; const l = cutie.dataset.l, uid = SB_USER_ID, bun = () => CT && CT.uid === uid && CT.cerut === l;
  if (bun()) ctDeseneaza();
  let d = null, er = null; try { d = await cuTimp(clCheama('conta_ecran', l ? { p_luna: l } : {})); } catch (e) { er = e; console.error('Contabilitatea:', e); }
  const acum = document.getElementById('ct'); if (!acum || acum.dataset.l !== l || uid !== SB_USER_ID) return;
  if (d) CT = { ...d, uid, cerut: l };
  else if (!bun()) { document.getElementById('ctCorp').innerHTML = `<article class="ac-bloc kt-card"><h2>Pagina nu s-a putut încărca</h2><p>Verifică internetul și încearcă din nou.</p></article><button class="ac-btn" type="button" data-ct="reia">Încearcă din nou</button>`; return; }
  else toast('Fără legătură; vezi ce s-a citit ultima dată.', true);
  ctDeseneaza();
}
function ctDeseneaza() {
  const c = document.getElementById('ctCorp'), t = ctTab().t; if (!c || !CT) return;
  c.querySelectorAll('details[data-ct-d]').forEach(x => CT_DESCHISE[x.open ? 'add' : 'delete'](x.dataset.ctD));
  const scris = Object.fromEntries([...c.querySelectorAll('[data-ct-camp]')].map(x => [x.dataset.ctCamp, x.value]));
  document.getElementById('ctSus').textContent = t === 'pas' ? ctLuna(CT.luna) : '';
  c.innerHTML = { azi: ctAzi, inchidere: ctInchidere, documente: ctDocumente, pas: ctPasul, gm: ctConducere }[t]();
  c.querySelectorAll('[data-ct-camp]').forEach(x => { if (scris[x.dataset.ctCamp]) x.value = scris[x.dataset.ctCamp]; });
}
// ----- Bucățile comune -----
const ctAlege = () => { const l = CT.luna, an = l.slice(0, 4), A = [...new Set([an, ...ctAni(CT.azi).map(String)])].sort().reverse(); return `<div class="kt-luna"><label>Luna<select class="field" id="ctL">${CT_LUNI.map((n, i) => { const m = String(i + 1).padStart(2, '0'); return `<option value="${m}" ${l.slice(5, 7) === m ? 'selected' : ''} ${`${an}-${m}-01` > CT.azi ? 'disabled' : ''}>${n}</option>`; }).join('')}</select></label><label>Anul<select class="field" id="ctA">${A.map(a => `<option ${a === an ? 'selected' : ''}>${a}</option>`).join('')}</select></label></div>`; };
const ctSemn = s => `<i class="kt-semn ${({ validat: 'gata', in_verificare: 'inceput', incarcat: 'plin' })[s] || s}" aria-hidden="true"></i>`;
const ctGrup = (t, h) => h ? `<section class="kt-grup"><h2>${t}</h2><div class="ac-bloc">${h}</div></section>` : '';
const ctEr = k => CT_ERORI[k] ? `<p class="kt-err" role="alert">${esc(CT_ERORI[k])}</p>` : '';
const ctBtn = (fa, k, text, x = '') => `<button class="kt-b" type="button" data-ct="${fa}" data-k="${esc(k)}" ${x} ${CT_LUCRU[k] ? 'disabled' : ''}>${CT_LUCRU[k] || text}</button>`;
const ctAlegeFisier = (r, text, inl) => `<label class="kt-b kt-fis ${CT_LUCRU[r.cheie] ? 'ocupat' : ''}">${CT_LUCRU[r.cheie] || text}<input type="file" accept=".pdf,.xlsx,.xls,.csv,.xml" data-ct-fisier="${esc(r.cheie)}" ${inl ? 'data-inl="1"' : ''} aria-label="${text}: ${esc(r.titlu)}" ${CT_LUCRU[r.cheie] ? 'disabled' : ''}></label>`;
const ctLucreaza = () => CT.drept === 'EC' && !CT.inchisa;
function ctDoc(k, r) {   // un document, cu ce se poate face cu el
  const poate = CT.drept === 'EC' && (!CT.inchisa || !r.pas), cu = r.magazin && poate && k.stare === 'in_verificare';
  return `<div class="kt-doc"><div class="kt-r">${ctSemn(k.stare)}<span class="kt-ce"><b>${esc(r.multiplu || r.ritm === 'la_nevoie' ? k.titlu || k.fisier : r.titlu)}</b><small>${(r.multiplu || r.ritm === 'la_nevoie') && !k.titlu ? '' : esc(k.fisier) + ' · '}${CT_STARI[k.stare]}</small></span>${ctBtn('deschide', k.id, k.stare === 'validat' || !poate ? 'Vezi' : 'Deschide')}</div>
    ${cu ? `<label class="kt-cu">Diferențele, lămurite cu<select class="field" data-ct-camp="cu-${k.id}"><option value="">Alege omul</option>${CT.cu_cine.map(o => `<option value="${esc(o.id)}">${esc(o.nume)}</option>`).join('')}</select></label>` : ''}
    ${poate && k.stare === 'in_verificare' ? `<div class="kt-jos">${ctBtn('valideaza', 'v-' + k.id, 'Validează', `data-id="${k.id}"`)}</div>` : ''}${poate && !r.multiplu ? `<div class="kt-jos kt-mic">${ctAlegeFisier(r, 'Înlocuiește', true)}</div>` : ''}${ctEr(k.id)}${ctEr('v-' + k.id)}</div>`;
}
function ctLoc(r) {
  if (r.inchis) return `<div class="kt-doc"><div class="kt-r">${ctSemn('inchis')}<span class="kt-ce"><b>${esc(r.nume)}</b><small>${ctStareaInchis(r)} · închis pentru contul tău</small></span></div></div>`;
  const poate = CT.drept === 'EC' && (!CT.inchisa || !r.pas), D = r.documente;
  const gol = `<div class="kt-doc" ${poate ? `data-ct-loc="${esc(r.cheie)}"` : ''}><div class="kt-r">${ctSemn('gol')}<span class="kt-ce"><b>${esc(D.length ? 'Încă un document' : r.titlu)}</b>${D.length ? '' : `<small>${[CT_STARI.lipseste, CT_SURSE[r.sursa]].filter(Boolean).join(' · ')}</small>`}</span>${poate ? ctAlegeFisier(r, 'Încarcă') : ''}</div></div>`;
  return (D.length && r.multiplu ? `<h3 class="kt-sub">${esc(r.nume)}</h3>` : '') + D.map(k => ctDoc(k, r)).join('') + (!D.length || (r.multiplu && poate) ? gol : '') + (r.cheie ? ctEr(r.cheie) : '');
}
const ctToateLocurile = () => ctLocuri(CT, () => true).concat((CT.feluri || []).filter(f => f.ritm === 'la_nevoie').map(f => ({ ...f, cheie: f.fel + '||', titlu: f.nume, multiplu: true, acces: true, pas: null, documente: CT.istoric.filter(k => k.fel === f.fel && k.stare !== 'inlocuit') })));
const ctContinua = () => { const u = ctUrmator(CT); return u ? `<a class="ac-btn" href="${ctUrl({ l: CT.luna, p: u.pas })}">Continuă: ${esc(u.scurt)}</a>` : ''; };
// ----- Azi -----
const ctBonuri = () => (CT.gatekeeper.lista_bonuri || []).map(b => `<details class="kt-d" data-ct-d="b${b.id}" ${CT_DESCHISE.has('b' + b.id) ? 'open' : ''}><summary><span class="kt-ce"><b>Bon de corecție${b.unitate ? ', ' + esc(b.unitate) : ''}</b><small>${esc(b.fisier)}</small></span></summary><ol>${b.randuri.map(r => `<li>${esc(typeof r === 'string' ? r : '')}</li>`).join('')}</ol>${b.inca ? `<p>După acestea, ${b.inca === 1 ? 'mai este o problemă' : `mai sunt ${b.inca} probleme`}.</p>` : ''}</details>`).join('');
const ctNeclar = () => (CT.gatekeeper.de_lamurit || []).map(z => `<div class="kt-doc"><div class="kt-r">${ctSemn('gol')}<span class="kt-ce"><b>${esc((x => x[0].toUpperCase() + x.slice(1))(z.ce || z.categorie))}, ${esc(z.unitate)}</b><small>${esc([z.stare === 'de_stabilit' ? 'de stabilit' : z.stare === 'lipsa_sursa' ? 'lipsește sursa' : z.stare.replace(/_/g, ' '), z.comentariu].filter(Boolean).join(': '))}</small></span></div></div>`).join('');
const ctFacturi = () => typeof dcVede === 'function' && dcVede() ? `<a class="ac-rand" href="#/documente"><b>Facturi și avize de verificat</b>${CT.gatekeeper.documente ? `<span>${CT.gatekeeper.documente}</span>` : ''}</a>` : '';
function ctAzi() {
  const T = ctTermene(CT), nB = (CT.gatekeeper.lista_bonuri || []).length, clar = (VL_ROL ? nB ? `<a class="ac-rand" href="#/validare"><b>Bonuri de corecție</b><span>${nB}</span></a>` : '' : ctBonuri()) + ctNeclar();
  return `<h2 class="kt-lunaT">${ctLuna(CT.luna)}</h2>${ctGrup('De lămurit', clar || `<div class="kt-doc"><div class="kt-r"><span class="kt-ce"><b>${ctNeclare(CT) ? 'Sunt facturi neverificate' : 'Nimic de lămurit'}</b></span></div></div>`)}${ctFacturi() || izRandEc() ? `<div class="ac-bloc">${ctFacturi()}${izRandEc()}</div>` : ''}
    ${ctGrup('Termene', T.map(t => `<details class="kt-d" data-ct-d="t${t.fel}" ${CT_DESCHISE.has('t' + t.fel) ? 'open' : ''}><summary><span class="kt-ce"><b>${esc(t.nume)}</b><small class="${t.tarziu ? 'rau' : ''}">${t.termen ? `${t.tarziu ? 'termen trecut' : 'până pe'} ${ctZi(t.termen)}` : 'termen de stabilit'}</small></span></summary><label class="kt-cu">Termenul din calendarul ANAF<input class="field" type="date" min="${ctUrmatoarea(CT.luna)}" data-ct-camp="t-${t.fel}" value="${t.termen || ''}"></label><div class="kt-jos">${ctBtn('termen', 't-' + t.fel, 'Salvează', `data-fel="${t.fel}"`)}</div>${ctEr('t-' + t.fel)}</details>`).join(''))}${ctContinua()}`;
}
// ----- Închidere -----
const ctPasiHtml = () => ctPasi(CT).map((p, i) => `<a class="kt-pas" href="${ctUrl({ l: CT.luna, p: p.pas })}">${ctSemn(p.gata ? 'gata' : p.stare)}<span class="kt-ce"><b>${i + 1}. ${esc(p.nume)}</b>${p.text ? `<small>${p.text}</small>` : ''}</span></a>`).join('');
const ctInchisaHtml = () => CT.inchisa ? `<article class="ac-bloc kt-card"><h2>Luna este închisă</h2><p>${ctZi(ziLocala(new Date(CT.inchisa.la)))}, ${oraLocala(new Date(CT.inchisa.la))} · ${esc(CT.inchisa.de)}</p>${CT.inchisa.gatekeeper === 'nerulat' ? '<p class="kt-galben">P&L-ul lunii nu trecuse încă prin Gatekeeper.</p>' : ''}</article>` : '';
const ctNehotarat = () => CT.acces_nehotarat ? `<p class="kt-galben">${CT.drept === 'GM' ? 'Documentele sensibile sunt închise pentru contabilitate până hotărăști cine le vede.' : 'Documentele sensibile se deschid după ce conducerea hotărăște cine le vede.'}</p>` : '';
function ctInchidere() {
  const cerut = CT.redeschidere_ceruta;
  return `${ctAlege()}${ctNehotarat()}${ctInchisaHtml()}<div class="ac-bloc">${ctPasiHtml()}</div>${CT.inchisa ? cerut ? '<p class="kt-nota">Ai cerut redeschiderea. Conducerea a fost anunțată.</p>' : `<button class="ac-btn2" type="button" data-ct="cere">Cere redeschiderea</button>` : ctContinua()}`;
}
// ----- Un pas: documentele lui și un singur Done -----
const ctContNou = () => CT.conturi_acces && ctLucreaza() ? `<details class="kt-d ac-bloc" data-ct-d="cont" ${CT_DESCHISE.has('cont') || !CT.conturi.length ? 'open' : ''}><summary><span class="kt-ce"><b>Adaugă un cont bancar</b></span></summary><div class="kt-form"><label>Banca<input class="field" data-ct-camp="banca" maxlength="60" autocomplete="off"></label><label>Ultimele 4 caractere din IBAN<input class="field" data-ct-camp="patru" maxlength="4" autocomplete="off" autocapitalize="characters"></label><label>Valuta<select class="field" data-ct-camp="valuta"><option>RON</option><option>EUR</option></select></label></div><div class="kt-jos">${ctBtn('cont', 'cont', 'Adaugă')}</div>${ctEr('cont')}</details>` : '';
function ctPasul() {
  const pas = ctTab().p, p = ctPasi(CT).find(x => x.pas === pas), L = ctLocuri(CT, z => z.pas === pas), a = ctDone(CT, pas), g = ctGate(CT), k = 'pas-' + pas;
  const corp = pas === 'inchisa' ? `<div class="ac-bloc">${ctPasi(CT).filter(x => x.pas !== 'inchisa').map(x => `<a class="kt-pas" href="${ctUrl({ l: CT.luna, p: x.pas })}">${ctSemn(x.stare)}<span class="kt-ce"><b>${esc(x.nume)}</b></span></a>`).join('')}<div class="kt-doc"><div class="kt-r">${ctSemn(g[1] === 'gata' ? 'gata' : 'gol')}<span class="kt-ce"><b>${g[0]}</b></span></div></div></div>${ctBonuri() || ctNeclar() ? ctGrup('De lămurit', ctBonuri() + ctNeclar()) : ''}`
    : `${L.length ? `<div class="ac-bloc">${L.map(ctLoc).join('')}</div>` : pas === 'extrase' ? '' : '<p class="kt-nota">Luna asta nu se cere nimic aici.</p>'}${pas === 'extrase' ? ctContNou() : ''}`;
  return `${ctNehotarat()}${corp}${a.fel === 'gata' ? p.gata && !CT.inchisa ? `<p class="kt-gata">Pas gata</p>${ctContinua()}` : '' : `<button class="ac-btn" type="button" data-ct="done" data-k="${k}" ${a.fel === 'done' && !CT_LUCRU[k] ? '' : 'disabled'}>${CT_LUCRU[k] || 'Done'}</button>${a.text ? `<p class="kt-nota">${esc(a.text)}</p>` : ''}${ctEr(k)}`}`;
}
// ----- Documente: declarațiile fără pas, alt document, istoricul -----
const ctIstoric = () => ctGrup('Istoric', CT.istoric.map(k => `<div class="kt-doc"><div class="kt-r">${ctSemn(k.stare)}<span class="kt-ce"><b>${esc(k.titlu || k.nume)}</b><small>${esc(k.fisier)}</small><small>${CT_STARI[k.stare]}${k.versiune > 1 || k.stare === 'inlocuit' ? ` · versiunea ${k.versiune}` : ''} · ${ctZi(ziLocala(new Date(k.la)))}, ${esc(k.de)}</small></span>${ctBtn('deschide', k.id, 'Vezi')}</div>${ctEr(k.id)}</div>`).join(''));
const ctLista = () => `<details class="kt-d ac-bloc" data-ct-d="lista" ${CT_DESCHISE.has('lista') ? 'open' : ''}><summary><span class="kt-ce"><b>Ce documente se cer</b></span></summary><div class="kt-form">${CT.lista.map(c => `<label>${esc(c.nume)}<select class="field" data-ct-ritm="${c.fel}" ${CT_LUCRU['r-' + c.fel] ? 'disabled' : ''}>${Object.entries(CT_RITM).filter(([r]) => r !== 'la_nevoie' || !c.pas).map(([r, n]) => `<option value="${r}" ${c.activ && c.ritm === r ? 'selected' : ''}>${n}</option>`).join('')}<option value="" ${c.activ ? '' : 'selected'}>nu se cere</option></select>${ctEr('r-' + c.fel)}</label>`).join('')}</div></details>`;
function ctDocumente() {
  const L = ctLocuri(CT, z => !z.pas), alte = ctToateLocurile().filter(r => r.ritm === 'la_nevoie');
  return `${ctAlege()}${ctNehotarat()}${ctGrup('Declarații', L.map(ctLoc).join(''))}
    ${alte.length && CT.drept === 'EC' ? ctGrup('Alt document', `<div class="kt-form"><label>Ce este<input class="field" data-ct-camp="titlu" maxlength="120" autocomplete="off"></label>${alte.length > 1 ? `<label>Felul<select class="field" data-ct-camp="felAlt">${alte.map(r => `<option value="${esc(r.cheie)}">${esc(r.nume)}</option>`).join('')}</select></label>` : ''}</div><div class="kt-jos">${ctAlegeFisier({ cheie: 'alt', titlu: 'Alt document' }, 'Încarcă')}</div>${ctEr('alt')}${alte.map(r => r.documente.filter(k => k.stare !== 'validat').map(k => ctDoc(k, r)).join('')).join('')}`) : ''}${ctIstoric()}${CT.drept === 'EC' ? ctLista() : ''}`;
}
// ----- Conducerea: starea lunii, documentele, jurnalul, redeschiderea -----
function ctConducere() {
  const r = CT.redeschidere_ceruta, g = ctGate(CT), k = 'redeschide';
  return `${ctAlege()}${r ? `<article class="kt-galben"><b>Contabilitatea cere redeschiderea lunii</b><br>${esc(r.motiv)}</article>` : ''}${ctNehotarat()}${ctInchisaHtml()}
    <div class="ac-bloc">${ctPasi(CT).filter(p => p.pas !== 'inchisa').map(p => `<div class="kt-doc"><div class="kt-r">${ctSemn(p.stare)}<span class="kt-ce"><b>${esc(p.nume)}</b><small>${p.text}</small></span></div></div>`).join('')}<div class="kt-doc"><div class="kt-r">${ctSemn(g[1] === 'gata' ? 'gata' : 'gol')}<span class="kt-ce"><b>${g[0]}</b></span></div></div></div>
    ${CT.inchisa ? `<div class="ac-bloc kt-card"><label class="kt-cu">Motivul redeschiderii<input class="field" data-ct-camp="motiv" maxlength="200" autocomplete="off"></label><button class="ac-btn2" type="button" data-ct="redeschide" data-k="${k}" ${CT_LUCRU[k] ? 'disabled' : ''}>${CT_LUCRU[k] || 'Redeschide luna'}</button>${ctEr(k)}</div>` : ''}${ctIstoric()}
    ${(CT.jurnal || []).length ? `<details class="kt-d ac-bloc" data-ct-d="jurnal" ${CT_DESCHISE.has('jurnal') ? 'open' : ''}><summary><span class="kt-ce"><b>Jurnal</b></span></summary>${CT.jurnal.map(j => `<div class="kt-doc"><span class="kt-ce"><b>${CT_FAPTE[j.fapta] || esc(j.fapta)}${j.fisier ? ': ' + esc(j.fisier) : ''}</b><small>${esc(j.cine || '')} · ${ctZi(ziLocala(new Date(j.la)))}, ${oraLocala(new Date(j.la))}${j.detaliu && !/^(pas_|luna_inchisa)/.test(j.fapta) ? ' · ' + esc(j.detaliu) : ''}</small></span></div>`).join('')}</details>` : ''}`;
}
// ----- Salvarea: butonul spune ce face, iar la eroare revine, cu motivul lângă el -----
async function ctFa(k, text, fa, gata) {
  if (CT_LUCRU[k]) return; CT_LUCRU[k] = text; delete CT_ERORI[k]; vibreaza(); ctDeseneaza(); let bine = false, slab = false;
  try { await fa(); bine = true; } catch (e) { slab = faraSemnal(e); CT_ERORI[k] = textEroare(e); }
  delete CT_LUCRU[k]; if (bine && gata) toast(gata); if (slab) ctDeseneaza(); else await ctIncarca(); return bine;
}
const ctSha = async f => { if (!window.crypto || !crypto.subtle) throw new Error('Telefonul acesta nu poate verifica fișierul. Încarcă-l de pe alt dispozitiv.'); return [...new Uint8Array(await crypto.subtle.digest('SHA-256', await f.arrayBuffer()))].map(x => x.toString(16).padStart(2, '0')).join(''); };
async function ctUrca(cheie, f, inlocuieste) {
  const camp = q => ((document.querySelector(`#ct [data-ct-camp="${q}"]`) || {}).value || '').trim(), titlu = cheie === 'alt' ? camp('titlu') : '', L = ctToateLocurile(), r = cheie === 'alt' ? L.find(x => x.cheie === camp('felAlt')) || L.find(x => x.ritm === 'la_nevoie') : L.find(x => x.cheie === cheie), v = ctFisier(f.name, f.size), luna = CT.luna;
  if (!r) return; if (v.rau || (cheie === 'alt' && titlu.length < 3)) { CT_ERORI[cheie] = v.rau || 'Scrie întâi ce este documentul.'; return ctDeseneaza(); }
  const ok = await ctFa(cheie, 'Se încarcă…', async () => {
    const b = await cuTimp(clCheama('conta_incarca', { p: { fel: r.fel, luna, cont: r.cont || null, magazin: r.magazin || null, titlu: titlu || null, fisier: v.nume, sha256: await ctSha(f), inlocuieste: !!inlocuieste } }));
    const { error } = await cuTimp(SB.storage.from('contabilitate').upload(b.cale, f, { contentType: v.tip, upsert: false }), 180000); if (error) throw error;
    try { await cuTimp(acRpc('conta_incarcat', { p_id: b.id })); } catch (e) { if (!faraSemnal(e)) throw e; await cuTimp(acRpc('conta_incarcat', { p_id: b.id })).catch(x => { if (!/nu mai este deschisă/.test(x.message || '')) throw x; }); }   // răspuns pierdut: se confirmă încă o dată; dacă era deja confirmat, e bine
  }, 'Documentul a ajuns.');
  if (ok && cheie === 'alt') { const t = document.querySelector('#ct [data-ct-camp="titlu"]'); if (t) t.value = ''; }
}
function ctDeschide(id) {   // fereastra se deschide din atingere, ca telefonul să nu o blocheze; linkul vine după ce deschiderea a intrat în jurnal
  const w = window.open('', '_blank'); if (w) w.opener = null;
  return ctFa(id, 'Se deschide…', async () => { try {
    const d = await cuTimp(clCheama('conta_deschide', { p_id: id })), { data, error } = await cuTimp(SB.storage.from('contabilitate').createSignedUrl(d.cale, d.secunde)); if (error || !data) throw new Error('Fișierul nu s-a deschis. Încearcă din nou.');
    if (w) w.location.replace(data.signedUrl); else location.assign(data.signedUrl); } catch (e) { if (w) w.close(); throw e; } });
}
function ctCere() {
  const luna = CT.luna, f = acFoaie('Cere redeschiderea', '<label class="kt-cu">Ce trebuie schimbat<input class="field" id="ctMotiv" maxlength="200" autocomplete="off"></label><p class="kt-err" id="ctMotivE" role="alert" hidden></p><button class="ac-btn" type="button">Trimite conducerii</button>'), b = f.el.querySelector('.ac-btn'), e = f.el.querySelector('#ctMotivE');
  b.onclick = async () => { b.disabled = true; e.hidden = true; try { await cuTimp(acRpc('conta_cere_redeschidere', { p_luna: luna, p_motiv: f.el.querySelector('#ctMotiv').value })); f.inchide(); toast('Conducerea a fost anunțată.'); ctIncarca(); } catch (x) { e.textContent = textEroare(x); e.hidden = false; b.disabled = false; } };
}
document.addEventListener('click', e => {
  const b = e.target.closest && e.target.closest('#ct [data-ct]'); if (!b) return; const { ct, k, id, fel } = b.dataset, camp = q => ((document.querySelector(`#ct [data-ct-camp="${q}"]`) || {}).value || '').trim(), luna = CT && CT.luna;
  if (ct === 'reia') return ctIncarca();
  if (ct === 'deschide') return ctDeschide(k);
  if (ct === 'valideaza') { const cu = document.querySelector(`#ct [data-ct-camp="cu-${id}"]`); if (cu && !cu.value) { CT_ERORI[k] = 'Alege cu cine ai lămurit diferențele.'; return ctDeseneaza(); } return ctFa(k, 'Se salvează…', () => cuTimp(acRpc('conta_valideaza', { p_id: id, p_lamurit_cu: cu ? cu.value : null })), 'Document validat.'); }
  if (ct === 'done') { const pas = ctTab().p; return ctFa(k, 'Se salvează…', () => cuTimp(acRpc('conta_pas_gata', { p_luna: luna, p_pas: pas })), pas === 'inchisa' ? 'Mulțumim. Luna este închisă.' : 'Done.'); }
  if (ct === 'termen') { const z = camp(k); if (!z) { CT_ERORI[k] = 'Alege data.'; return ctDeseneaza(); } return ctFa(k, 'Se salvează…', () => cuTimp(acRpc('conta_termen', { p_cod: fel, p_luna: luna, p_termen: z })), 'Termen salvat.'); }
  if (ct === 'cont') { const [banca, patru, valuta] = ['banca', 'patru', 'valuta'].map(camp); if (banca.length < 2 || !/^[0-9A-Za-z]{4}$/.test(patru)) { CT_ERORI.cont = 'Scrie banca și ultimele 4 caractere din IBAN.'; return ctDeseneaza(); } return ctFa(k, 'Se salvează…', async () => { await cuTimp(clCheama('conta_cont_banca', { p_banca: banca, p_ultimele4: patru, p_valuta: valuta, p_din_luna: luna })); document.querySelectorAll('#ct [data-ct-camp="banca"], #ct [data-ct-camp="patru"]').forEach(x => { x.value = ''; }); }, 'Cont adăugat.'); }
  if (ct === 'cere') return ctCere();
  if (ct === 'redeschide') return ctFa(k, 'Se salvează…', () => cuTimp(acRpc('conta_redeschide', { p_luna: luna, p_motiv: camp('motiv') })), 'Luna este redeschisă.');
});
document.addEventListener('change', e => {
  const x = e.target; if (!x.closest || !x.closest('#ct')) return;
  if (x.id === 'ctL' || x.id === 'ctA') { let l = `${document.getElementById('ctA').value}-${document.getElementById('ctL').value}-01`; if (l > CT.azi) l = CT.azi.slice(0, 8) + '01'; const t = ctTab().t; location.hash = ctUrl({ t: ['azi', 'documente'].includes(t) ? t : '', l }); return; }
  if (x.dataset.ctFisier) { const f = x.files[0]; x.value = ''; if (f) ctUrca(x.dataset.ctFisier, f, x.dataset.inl); return; }
  if (x.dataset.ctRitm) { const c = CT.lista.find(y => y.fel === x.dataset.ctRitm); ctFa('r-' + c.fel, 'Se salvează…', () => cuTimp(acRpc('conta_cerinta', { p_cod: c.fel, p_activ: !!x.value, p_ritm: x.value || c.ritm })), 'Lista e schimbată.'); }
});
// Pe calculator, fișierul se poate trage direct pe rândul lui.
for (const n of ['dragover', 'drop']) document.addEventListener(n, e => { const z = e.target.closest && e.target.closest('#ct [data-ct-loc]'); if (!document.getElementById('ct') || !(e.dataTransfer && [...e.dataTransfer.types].includes('Files'))) return; e.preventDefault(); if (n === 'drop' && z && e.dataTransfer.files[0]) ctUrca(z.dataset.ctLoc, e.dataTransfer.files[0]); });
document.addEventListener('visibilitychange', () => { if (!document.hidden && document.getElementById('ct') && !Object.keys(CT_LUCRU).length) ctIncarca(); });
