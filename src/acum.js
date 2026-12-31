// ---------- Ecranul „Acum” ----------
// Un singur card și un singur buton. Ce apare pe card hotărăște motorul (acum-motor.js); aici se citesc datele, se desenează și se salvează.
let AC = null;
const acNou = () => ({ s: null, r: null, tine: null, fortat: null, amanari: {}, vazute: new Map(), ocupat: false, undo: null, ver: 0, scris: 0, pus: 0, html: '', ascuns: 0, sectii: null, joc: 0, zi: ziLocala(), om: SB_USER_ID, opt: new Map(), esec: new Map(), scrise: {}, coada: Promise.resolve() });
const acCheieAm = () => `mm-acum-${SB_USER_ID}-${ziLocala()}`;
// Ce a fost amânat sau văzut se ține minte pe telefon, doar pentru ziua de azi.
function acCitesteAmanari() { try { return JSON.parse(localStorage.getItem(acCheieAm()) || '{}'); } catch (e) { return {}; } }
function acAmana(id, pana) {
  AC.amanari[id] = pana;
  try { for (const k of Object.keys(localStorage)) if (k.startsWith('mm-acum-') && k !== acCheieAm()) localStorage.removeItem(k); localStorage.setItem(acCheieAm(), JSON.stringify(AC.amanari)); } catch (e) {}
}
function viewAcum(params) {
  if (dpVede() && !params.lista) return viewDep();      // gestiunea are ecranul depozitului; pașii turei rămân la ?lista=1
  if (lgVede() && !params.lista) return viewLog();      // șoferul are ecranul lui; mesajele și lista de cumpărături rămân la ?lista=1
  if (!AC || AC.om !== SB_USER_ID || AC.zi !== ziLocala()) { AC = acNou(); AC.amanari = acCitesteAmanari(); }
  AC.html = ''; AC.tine = null; AC.ocupat = false;
  setTimeout(() => { if (AC && AC.s) acDeseneaza(); incarcaAcum(); }, 0);
  return `<div id="acum">${acBanda(numeScurt(), `<p class="ac-unde" id="acLoc"></p><div id="acProg"></div>`, 'p', true)}<section class="ac"><div class="ac-bloc"><div id="acCorp"><p class="ac-text">Se încarcă…</p></div><a class="ac-scrie" href="#/scrie">${picto('mesaje')}<span>Scrie un mesaj</span></a>${rnVede() ? `<a class="ac-scrie" href="#/rebut?nou=1">${picto('rebut')}<span>Scrie rebut</span></a>` : ''}${fmRand()}<div id="acInchide"></div><div id="acFab"></div><div id="acZi"></div><div id="acPush"></div></div><div id="acUndo"></div><div id="acMarfa"></div><p class="sr-only" id="acVoce" role="status" aria-live="polite"></p></section></div>`;
}
// Antetul negru al ecranelor de lucru: data, salutul la mijloc, fără poză. Pe „Acum” are deasupra un cadran din linii, care se aprinde cu pașii făcuți.
const CADRAN = 45;
const acCadran = () => `<svg class="cadran" viewBox="0 0 300 152" aria-hidden="true">${Array.from({ length: CADRAN }, (_, i) => { const u = Math.PI * (1 - i / (CADRAN - 1)), c = Math.cos(u), s = Math.sin(u), r = i % 11 ? 134 : 128, f = n => n.toFixed(1); return `<line x1="${f(150 + r * c)}" y1="${f(150 - r * s)}" x2="${f(150 + 145 * c)}" y2="${f(150 - 145 * s)}" style="--i:${i}"/>`; }).join('')}</svg>`;
function acAprinde(p) { document.querySelectorAll('.cadran line').forEach((l, i) => l.classList.toggle('on', p > 0 && i <= Math.round(p / 100 * (CADRAN - 1)))); }
const numeScurt = () => `Bună, ${(ME.full_name || '').split(' ')[0]}`;
const acBanda = (titlu, sub, et = 'p', cadran = false) => `<section class="band ac-band ${cadran ? 'cu-cadran' : ''}"><div class="wrap">${cadran ? acCadran() : ''}<div><span class="eyebrow">${esc(ziUman(ziLocala()))}</span><${et} class="ac-salut">${esc(titlu)}</${et}>${sub}</div></div></section>`;
// Locația turei de azi.
function acLocul() {
  const T = acTura(acCtx(AC.s)), t = T.training || T.tura || T.reluata, loc = AC.s.loc || (t ? t.space_id : ''); $('#acLoc').textContent = loc ? numeLoc(loc) : '';
}

// ----- Procedura pasului -----
// Totul vine din procedurile, sarcinile și rolurile existente; aici nu se scrie niciun conținut nou.
const AC_CUVINTE = 70;                                                      // cam 30 de secunde de citit
function acExtras(doc) {
  const sec = []; for (const r of String(doc.body || '').split('\n')) { const x = r.trim(); if (x.startsWith('## ')) sec.push({ t: x.slice(3), l: [] }); else if (sec.length) sec[sec.length - 1].l.push(x); }
  const gol = x => /_{3,}|☐/.test(x), nr = /^\d{1,2}\.\s+/, liniuta = /^[-•]\s+/;
  // Lista unei secțiuni, cu tot ce ține de fiecare pas. Se oprește la primul rând de completat sau când începe altă listă: un pas nu dispare din mijloc.
  const lista = (s, re) => {
    const o = []; let lipit = false, rest = false;
    for (const x of s.l) {
      if (!x) { lipit = false; continue; }
      if (re.test(x)) { if (gol(x) || (re === nr && o.length && /^1\./.test(x))) { rest = true; break; } o.push({ t: x.replace(re, ''), sub: [] }); lipit = true; }
      else if (!o.length) continue;
      else if (x.startsWith('|') || x.startsWith('>') || !(lipit || liniuta.test(x))) { rest = true; break; }
      else if (gol(x)) { o.pop(); rest = true; break; }
      else if (liniuta.test(x)) o[o.length - 1].sub.push(x.replace(liniuta, ''));
      else if (o[o.length - 1].sub.length) o[o.length - 1].sub.push(x); else o[o.length - 1].t += ' ' + x;
    }
    return { rest, toate: o.map(p => p.sub.length ? p.t.replace(/[.:;]$/, '') + ': ' + p.sub.join('; ') : p.t) };
  };
  for (const re of [/^PAS CU PAS/i, /^PE SCURT/i, /^CUM /i, /REGUL|^CE VERIFICI|^TASK-URILE TALE/i, /^SCOPUL/i]) for (const s of sec.filter(x => re.test(x.t))) {
    const pasi = s.l.some(x => nr.test(x)), scop = /^SCOPUL/i.test(s.t); if (/^CUM /i.test(s.t) && !pasi) continue;
    const L = scop ? { rest: false, toate: s.l.some(gol) ? [] : s.l.filter(x => x && !/^[|>]/.test(x)).join(' ').split(/(?<=[.!?])\s+/).filter(Boolean) } : lista(s, pasi ? nr : liniuta), linii = []; let n = 0;
    for (const x of L.toate) { const k = x.split(/\s+/).length; if (linii.length && n + k > AC_CUVINTE) break; linii.push(x); n += k; }   // numai pași întregi
    if (linii.length) return { linii, lista: scop ? '' : pasi ? 'ol' : 'ul', rest: L.rest || linii.length < L.toate.length };
  }
  return null;
}
const acText = d => { const e = acExtras(d); return e && (e.lista ? `<${e.lista}>${e.linii.map(x => `<li>${esc(x)}</li>`).join('')}</${e.lista}>` : `<p>${esc(e.linii.join(' '))}</p>`) + `<small>${e.rest ? 'Începutul procedurii' : 'Procedura'} ${esc(d.procedure_code || '')} · ${esc(d.title)}</small>`; };
// Procedura legată de sarcina de pe card, prin codul pus deja la sarcină.
function acProcedura(p) {
  if (!/^taskuri/.test(p.cheie || '')) return '';
  const rol = p.cheie.split(':')[1], aj = (SP[AC.s.loc] || {}).ajustari || {}, R = [rol, ...(ME.roluri || [])];
  const T = D.taskuri.map(t => ({ ...t, ...Object.fromEntries(Object.entries(aj[t.id] || {}).filter(([, v]) => v)) })).filter(t => t.rol === rol && t.t === p.titlu && /^Zilnic/i.test(t.cand || ''));
  const pr = [...new Set((p.ora && T.some(t => t.cand.includes(p.ora)) ? T.filter(t => t.cand.includes(p.ora)) : T).map(t => t.proc))];
  if (pr.length !== 1 || !pr[0]) return '';                                  // două sarcini cu același text și proceduri diferite: mai bine nimic decât procedura greșită
  const L = D.docs.filter(d => d.procedure_code === pr[0] && (!d.space_id || d.space_id === AC.s.loc) && (!d.role_code || R.includes(d.role_code)));
  const d = L.find(x => x.role_code === rol && x.space_id) || L.find(x => x.role_code === rol) || L[0], h = d && acText(d);
  return h ? `<section class="ac-proc" aria-label="Cum se face"><b>Cum se face</b>${h}</section>` : '';
}

// ----- La prima intrare: aplicația pe ecranul telefonului, apoi notificările -----
let AC_INSTALEAZA = null;                                                   // fereastra de instalare oferită de Chrome
window.addEventListener('beforeinstallprompt', e => { e.preventDefault(); AC_INSTALEAZA = e; if (AC && AC.s) acDeseneaza(); });
window.addEventListener('appinstalled', () => { AC_INSTALEAZA = null; acTelScrie({ gata: true }); if (AC && AC.s) acDeseneaza(); });
const acTel = () => { try { return JSON.parse(localStorage.getItem('mm-telefon') || '{}'); } catch (e) { return {}; } };
const acTelScrie = x => { try { localStorage.setItem('mm-telefon', JSON.stringify({ ...acTel(), ...x })); } catch (e) {} AC_TEL_AMANAT = AC_TEL_AMANAT || !!x.zi; };
let AC_TEL_AMANAT = false;                                                  // dacă telefonul nu lasă pagina să țină minte
// Ce mai are de pus la punct telefonul. Cel mult o dată pe zi și de trei ori în total: nu stă în calea turei.
function acTelefon() {
  const t = acTel(); if (AC_TEL_AMANAT || t.zi === ziLocala() || !(eIOS() || /android/i.test(navigator.userAgent))) return '';
  const instalata = eInstalata() || t.gata;
  if (!instalata && (t.ori || 0) < 3) return pushInApp() ? 'browser' : eIOS() ? 'ios' : AC_INSTALEAZA ? 'android' : 'android-meniu';
  return '';      // notificările nu mai ocupă cardul: au butonul lor, sub pașii zilei
}
function acTelefonCard(ce) {
  const pasi = l => `<ol class="ac-pasi">${l.map(x => `<li>${x}</li>`).join('')}</ol>`, [titlu, corp, buton] = {
    browser: ['Deschide pagina în browser', pasi(['Apasă cele trei puncte din colț.', eIOS() ? 'Alege „Deschide în Safari”.' : 'Alege „Deschide în Chrome”.']), ''],
    ios: ['Adaugă pe ecranul principal', pasi(['Deschide pagina în Safari și apasă <b>Share</b>, pătratul cu săgeată.', 'Alege <b>„Adaugă la ecranul principal”</b> (Add to Home Screen).', 'De acum intră din iconița <b>Madame</b> de pe ecran.']), ''],
    android: ['Adaugă pe ecranul principal', '<p class="ac-text">Intri dintr-o atingere, ca în orice aplicație.</p>', 'Adaugă acum'],
    'android-meniu': ['Adaugă pe ecranul principal', pasi(['Apasă cele trei puncte din colțul Chrome.', 'Alege <b>„Adaugă pe ecranul principal”</b> sau „Instalează aplicația”.', 'De acum intră din iconița <b>Madame</b> de pe ecran.']), ''] }[ce];
  return `<article class="ac-card" data-telefon="${ce}"><span class="ac-et">Telefonul tău</span><h1 class="ac-titlu" tabindex="-1">${titlu}</h1>${corp}${buton ? `<button class="ac-btn" type="button" data-ac="telefon">${buton}</button>${acPeste('telefon-nu', 'Mai târziu')}` : '<button class="ac-btn" type="button" data-ac="telefon-nu">Am înțeles</button>'}</article>`;
}
async function acTelefonApasa(ce) {
  const care = acTelefon(), t = acTel();
  if (ce === 'telefon' && care === 'android') { const e = AC_INSTALEAZA; try { await e.prompt(); const r = await e.userChoice; AC_INSTALEAZA = null; if (r.outcome === 'accepted') { acTelScrie({ gata: true }); return acDeseneaza(true); } } catch (x) { AC_INSTALEAZA = null; console.warn('instalare:', x); } }
  acTelScrie({ zi: ziLocala(), ori: (t.ori || 0) + 1 });
  acDeseneaza(true);
}

// ----- Datele -----
async function acDate() {
  const un = p => p.then(r => { if (r.error) throw r.error; return r.data; }), tacut = p => un(p).catch(e => { console.warn('Acum:', e.message || e); return null; });
  const [t] = await Promise.all([dateTura(), oreLocatii()]), azi = t.azi, loc = t.deschis ? t.deschis.space_id : '';
  const b2b = areRol('CB2B'), sofer = areRol('LOG');
  if (!AC.sectii) { const L = (await tacut(SB.rpc('cmd_sectiile_mele'))) || []; AC.sectii = L; }   // AC se poate schimba cât așteptăm (alt cont)
  const s = { azi, t, loc, b2b, fise: [], runs: [], marks: [], colegi: [], comenzi: [], deGatit: [], deTerminat: [], cb2b: null, livrari: null, agenda: [], semnalari: [], evenimente: [], vitrina: null, productie: null, clienti: null, teren: null, mesaje: null, marfa: [], fabrica: null };
  if (lgVede()) s.livrari = { sofer: true, birou: false, soferi: [], lista: [] };
  const comenzi = async () => {
    const zile = (await tacut(SB.rpc('cmd_zile', { p_de: azi, p_pana: plusZile(azi, 7) }))) || [];
    const d = await Promise.all(zile.filter(z => z.de_confirmat || z.refuzate).slice(0, 4).map(z => tacut(SB.rpc('cmd_zi', { p_zi: z.zi }))));
    s.comenzi = d.filter(Boolean).flatMap(x => x.comenzi);
    // Ce are secția de terminat pentru clienții de azi și de mâine.
    if (loc && AC.sectii.length) { const gasite = new Map(d.filter(Boolean).map(x => [x.zi, x])), z = [azi, plusZile(azi, 1)].filter(q => zile.some(y => y.zi === q)); s.deTerminat = (await Promise.all(z.map(q => gasite.get(q) || tacut(SB.rpc('cmd_zi', { p_zi: q }))))).filter(Boolean).flatMap(x => x.comenzi); }
  };
  const livrari = async () => {
    const d = await Promise.all([azi, ...(b2b ? [plusZile(azi, 1)] : [])].map(zi => tacut(SB.rpc('liv_zi', { p_zi: zi })))), x = d.find(Boolean);
    if (x) s.livrari = { sofer: x.sofer, birou: x.birou, soferi: x.soferi || [], lista: d.filter(Boolean).flatMap(y => y.livrari.map(l => ({ ...l, zi: y.zi }))) };
  };
  const fise = async () => {
    s.fise = fiseleTuturorRolurilor(loc).map(f => ({ ...f, doc_id: f.doc ? f.doc.id : null, titlu: f.titlu, pasi: f.doc ? pasiDin(f.doc.body, f.doc.title) : taskuriZilei(f.rol, loc, f.seara) }));
    // Fișele se citesc cu eroare cu tot: fără ele, ecranul ar spune din greșeală „Ești la zi”.
    s.runs = (await un(SB.from('checklist_runs').select('*').eq('space_id', loc).eq('day', azi))) || [];
    if (s.runs.length) s.marks = (await un(SB.from('checklist_marks').select('*').in('run_id', s.runs.map(r => r.id)))) || [];
  };
  await Promise.all([
    FB_AM && loc && loc === FB_AM.space_id && tacut(SB.rpc('fabrica_ecran', {})).then(d => { s.fabrica = d; }),
    loc && fise(), loc && tacut(SB.from('shifts').select('*').eq('space_id', loc).eq('day', azi)).then(x => { s.colegi = x || []; }),
    (b2b || (loc && (AC.sectii.length || areRol('RL')))) && comenzi(), (b2b || (sofer && !lgVede())) && livrari(),
    loc && LG_AM && (SP[loc] || {}).tip === 'magazin' && tacut(SB.rpc('log_de_primit', { p_space: loc })).then(d => { s.marfa = d || []; }),
    // Artizanul vede comenzile clienților care se pregătesc azi în magazinul în care e pontat.
    loc && areRol('PP + B') && (SP[loc] || {}).tip === 'magazin' && tacut(SB.rpc('cmd_zi', { p_zi: azi })).then(d => { s.deGatit = d ? d.comenzi.filter(o => o.pregatit_la === loc) : []; }),
    loc && AGENDA_AM && (SP[loc] || {}).tip === 'magazin' && tacut(SB.rpc('agenda_zi', { p_space: loc })).then(d => { s.agenda = d ? d.sarcini : []; }),
    loc && VT_ROL === 'magazin' && (SP[loc] || {}).tip === 'magazin' && tacut(SB.rpc('vitrina_zi', { p_space: loc })).then(d => { s.vitrina = d; }),
    (['sofer', 'birou'].includes(PR_ROL) || (loc && (['artizan', 'gestiune'].includes(PR_ROL) || (PR_ROL === 'magazin' && (SP[loc] || {}).tip === 'magazin')))) && tacut(SB.rpc('productie_date', { p_space: loc || null })).then(d => { s.productie = d && prCitita(d); }),
    clVede() && VT_ROL === 'birou' && tacut(SB.rpc('clienti_date', {})).then(d => { s.clienti = d; }),
    loc && (!IZ_ROL || IZ_V) && (SP[loc] || {}).tip === 'magazin' && tacut(SB.rpc('inchidere_am')).then(async d => { izPuneRol(d || null); s.inchide = IZ_V; if (IZ_V) s.inchideLa = await tacut(SB.rpc('inchidere_ora', { p_space: loc })); }),
    loc && tacut(SB.rpc('reguli_teren', { p_space: loc })).then(d => { s.teren = d; }),
    tacut(SB.rpc('mesaje_de_facut')).then(d => { s.mesaje = d && { ...d, mie: d.mie.map(m => ({ ...m, eticheta: mjPericol(m) ? 'Pericol în produs' : MS_FEL[m.fel], scurt: m.linii.map(msLinie).join(', '), unde: m.space_id && m.space_id !== loc ? numeLoc(m.space_id) : '' })) }; }),
    loc && vedeEchipa() && tacut(SB.rpc('semnalarile', { p_space: loc })).then(d => { s.semnalari = d || []; }),
    b2b && cbVede() && tacut(SB.rpc('cb2b_ecran', {})).then(d => { s.cb2b = d; }),
    b2b && tacut(SB.rpc('evenimente_lista', { p_de: azi, p_pana: plusZile(azi, 14) })).then(d => { s.evenimente = d ? d.evenimente : []; }),
  ]);
  await pzAfla([...s.fise.flatMap(f => f.pasi.map(x => x.t)), ...s.runs.flatMap(r => r.steps.map(x => x.t)), ...s.agenda.map(t => t.titlu)]);
  return s;
}
// Pașii atinși și încă nesalvați se văd ca făcuți: cardul următor vine imediat, fără să aștepte rețeaua.
function acCuOptimist(s) {
  if (!AC.opt.size) return s;
  const runs = s.runs.slice(), marks = s.marks.slice();
  for (const o of AC.opt.values()) {
    if (!o.cheie) continue;
    let r = runs.find(x => x.cheie === o.cheie); if (!r) { const f = s.fise.find(x => x.cheie === o.cheie); if (!f) continue; r = { id: 'nou:' + o.cheie, cheie: o.cheie, steps: f.pasi, space_id: s.loc }; runs.push(r); }
    if (!marks.some(m => m.run_id === r.id && m.idx === o.idx)) marks.push({ run_id: r.id, idx: o.idx, status: o.status, value: o.value, marked_by: SB_USER_ID, at: o.at });
  }
  const lg = new Set([...AC.opt.values()].flatMap(o => o.linii || [])), cuGata = L => lg.size ? L.map(o => ({ ...o, linii: o.linii.map(l => lg.has(l.id) ? { ...l, gata_la: 'acum' } : l) })) : L;
  return { ...s, runs, marks, deGatit: cuGata(s.deGatit), deTerminat: cuGata(s.deTerminat), cb2b: s.cb2b && { ...s.cb2b, sarcini: s.cb2b.sarcini.filter(x => !AC.opt.has('sarcina:' + x.id)) }, marfa: s.marfa.filter(m => !AC.opt.has('marfa:' + m.id)), agenda: s.agenda.map(t => AC.opt.has('ag:' + t.id) ? { ...t, bifat_azi: true } : t), mesaje: s.mesaje && { ...s.mesaje, mie: s.mesaje.mie.filter(m => !AC.opt.has('msg:' + m.id)) } };
}
const acCtx = (s0, now = Date.now(), s = acCuOptimist(s0)) => ({ now, azi: s.azi, moment: (zi, ora) => Date.parse(laOra(zi, ora)), eu: { id: SB_USER_ID, areTura: areTura() }, pontaj: s.t.pontaj, ture: s.t.ture, colegi: s.colegi,
  ore: s.loc ? { opens: oraLocatie(s.loc, s.azi, 'opens'), closes: oraLocatie(s.loc, s.azi, 'closes') } : {}, fise: s.fise, runs: s.runs, marks: s.marks, comenzi: s.comenzi, deGatit: s.deGatit, deTerminat: s.deTerminat, cb2b: s.cb2b && cbPasi(s.cb2b, cbNumeSectii()).filter(p => p.fel !== 'aproba_pret'), sectii: s.loc ? AC.sectii : [], livrari: s.livrari,
  agenda: s.agenda, semnalari: s.semnalari, mesaje: s.mesaje, marfa: s.marfa, fabrica: s.fabrica, evenimente: s.evenimente, vitrina: s.vitrina, productie: s.productie, clienti: s.clienti && clHotarari(s.clienti, clTimp()), b2b: s.b2b, amanari: AC.amanari });
async function incarcaAcum() {
  if (!document.getElementById('acum') || AC.ocupat) return;
  if (AC.zi !== ziLocala()) { route(); return; }     // a trecut miezul nopții
  const ver = ++AC.ver, inceput = Date.now(), a = AC;
  let s;
  try { s = await acDate(); }
  catch (e) {
    console.error('Acum:', e); if (a !== AC || !document.getElementById('acum')) return;
    if (AC.s) return acStareNet();
    $('#acCorp').innerHTML = `<article class="ac-card"><h1 class="ac-titlu" tabindex="-1">Nu s-au putut încărca pașii</h1><p class="ac-text">${navigator.onLine ? 'Încearcă din nou peste câteva secunde.' : 'Telefonul nu are internet.'}</p><button class="ac-btn" type="button" data-ac="reia">Încearcă din nou</button></article>`;
    return;
  }
  // Un răspuns pornit înainte de ultima salvare e vechi: ar pune la loc pasul abia bifat.
  if (a !== AC || ver !== AC.ver || inceput < AC.scris || AC.ocupat || !document.getElementById('acum')) return;
  AC.s = s; acDeseneaza(); acAscultaColegii(s);
  if (Date.now() - AC.joc > 300000) { AC.joc = Date.now(); jocEu().then(j => { if (j && document.getElementById('acum')) { verificaJoc(j); puneDeConfirmat(j.de_confirmat); } }); }
}
const acReincarca = amanat(() => incarcaAcum(), 700);
function acAscultaColegii(s) {
  canal('acum-om', [['clockings', `user_id=eq.${SB_USER_ID}`], ['shifts', `user_id=eq.${SB_USER_ID}`]], acReincarca);
  if (s.loc) canal('acum-fise', [['checklist_runs', `space_id=eq.${s.loc}`]], acReincarca);
  if (s.runs.length) canal('acum-bife-' + s.runs.map(r => r.id).join('-'), [['checklist_marks', `run_id=in.(${s.runs.map(r => r.id).join(',')})`]], acReincarca);
}
setInterval(() => { if (document.visibilityState === 'visible' && document.getElementById('acum')) { if (AC.s) acDeseneaza(); incarcaAcum(); } }, 60000);
document.addEventListener('visibilitychange', () => {
  if (!AC || !document.getElementById('acum')) return;
  if (document.visibilityState !== 'visible') { AC.ascuns = Date.now(); return; }
  if (Date.now() - AC.ascuns > 180000 && !acScrie()) AC.tine = null;      // după o pauză se pornește de la cel mai important pas
  if (AC.s) acDeseneaza(); incarcaAcum();
});
for (const ev of ['online', 'offline']) window.addEventListener(ev, () => { if (AC && document.getElementById('acum')) { acStareNet(); if (ev === 'online') incarcaAcum(); } });

// ----- Desenul -----
// Omul scrie într-un câmp sau are o foaie deschisă: nu se redesenează peste el.
const acScrie = () => { const e = document.activeElement; return !!document.querySelector('.ac-voal, .qr-modal') || !!(e && e.closest && e.closest('#acCorp') && /^(INPUT|TEXTAREA|SELECT)$/.test(e.tagName) && e.value); };
function acCalculeaza() {
  const c = acCtx(AC.s);
  for (const p of pasiiZilei(c)) if (['comanda', 'livrare', 'sofer', 'client', 'mesaj'].includes(p.fel) || (p.fel === 'productie' && p.schimbari) || (p.fel === 'link' && !p.eveniment && !p.auto)) AC.vazute.set(p.id, { id: p.id, etapa: p.etapa, cat: p.cat });
  c.disparute = [...AC.vazute.values()];
  // Pasul de pe ecran rămâne pe loc până îl termini, chiar dacă între timp a devenit scadent altul: altfel s-ar schimba sub deget.
  const f = AC.fortat && pasiiZilei(c).find(p => p.id === AC.fortat && !p.gata), t = !f && AC.tine && pasiiZilei(c).find(p => p.id === AC.tine && p.activ && p.fel !== 'pontaj');
  c.fortat = f ? f.id : t ? t.id : null;
  if (!f) AC.fortat = null;
  return pasulCurent(c);
}
function acDeseneaza(mutat) {
  const box = document.getElementById('acCorp'); if (!box || !AC.s || (AC.ocupat && !mutat) || (!mutat && acScrie())) return;
  const r = AC.r = acCalculeaza(), tel = !r.curent || (r.curent.id === 'intrare' && !r.curent.intarziat) ? acTelefon() : '', pasul = tel ? 'telefon-' + tel : r.curent ? r.curent.id : r.stare, html = tel ? acTelefonCard(tel) : r.curent ? acCard(r) : acLiniste(r), nou = html !== AC.html, alt = pasul !== AC.pas;
  AC.tine = r.curent ? r.curent.id : null;
  $('#acInchide').innerHTML = izRandAcum(AC.s); $('#acProg').innerHTML = tel ? '' : acProgres(r); if (r.tura.deschis) AC_ZIUA = r.tura.uitata ? null : { ...r.facute, om: SB_USER_ID, zi: ziLocala() }; acAprinde(r.stare === 'incheiat' && acFinal() ? (acFinal().tot ? 100 : Math.min(96, acFinal().total / acFinal().din * 100)) : tel || !r.cadran.total ? 0 : r.cadran.gata / r.cadran.total * 100); acStareNet(); acLocul(); $('#acFab').innerHTML = AC.s.fabrica && !(r.curent && /^fab:/.test(r.curent.id)) ? `<a class="ac-scrie" href="#/fabrica">${picto('lista')}<span>${esc(AC.s.fabrica.nume)}</span></a>` : ''; $('#acMarfa').innerHTML = rtRandAcum(AC.s); acZiua(r); $('#acPush').innerHTML = !tel && (eIOS() || /android/i.test(navigator.userAgent)) ? pushCard() : '';
  if (!nou) return;
  AC.html = html; AC.pas = pasul;
  const pune = () => {
    if (!document.getElementById('acCorp') || AC.html !== html) return;
    box.innerHTML = html; if (alt) AC.pus = Date.now();
    const card = box.firstElementChild; if (alt && card) card.classList.add('ac-intra');
    if (mutat) { const h = box.querySelector('.ac-titlu'); if (h) h.focus({ preventScroll: true }); window.scrollTo({ top: 0, behavior: 'instant' }); }
  };
  const vechi = box.firstElementChild;
  if (!mutat || !alt || !vechi || !vechi.classList.contains('ac-card')) return pune();
  const misca = !matchMedia('(prefers-reduced-motion: reduce)').matches, stai = bravo(vechi);
  if (!misca && !stai) return pune();
  vechi.inert = true;
  setTimeout(() => { if (!vechi.isConnected || AC.html !== html || !misca) return pune(); vechi.classList.remove('ac-intra'); vechi.classList.add('ac-iese'); setTimeout(pune, 200); }, stai);
}
function acProgres(r) {
  const g = r.cadran, p = g.total ? Math.round(g.gata / g.total * 100) : 0;
  // Se spune ce e făcut, nu cât a rămas; cât a rămas arată cadranul.
  const et = !r.curent ? '' : r.curent.id === 'intrare' ? 'Primul pas' : r.curent.id === 'iesire' ? 'Ultimul pas' : r.etapa, text = [et, r.stare === 'lucru' || r.stare === 'la_zi' ? facuteText(r.facute) : ''].filter(Boolean).join(' · ');
  return `${g.total > 1 ? `<div class="ac-prog" role="progressbar" aria-label="Pașii de azi" aria-valuemin="0" aria-valuemax="100" aria-valuenow="${p}" aria-valuetext="${g.gata} din ${g.total}"><i style="width:${p}%"></i></div>` : ''}
    <p class="ac-prog-t">${esc(text)}<small class="salv" id="acSalv" ${AC.opt.size ? '' : 'hidden'}>Se salvează</small></p><p class="ac-stare ac-atent" id="acNet" hidden></p>`;
}
// Restul zilei, la cerere: ce mai e de făcut (se deschide pe card la atingere), ce vine mai târziu, ce e gata.
function acZiua(r) {
  const box = $('#acZi'), P = pasiiZilei(acCtx(AC.s)).filter(p => p.fel !== 'disparut' && !(r.curent && p.id === r.curent.id)), titlu = p => p.titlu || livTitluPas(p) || p.etapa;
  if (!r.tura.deschis || !P.length) { box.innerHTML = ''; return; }
  const rand = p => { const t = `<b>${esc(titlu(p))}<small>${esc(p.gata ? 'gata' : [p.etapa, p.activ && !p.amanat ? '' : acCand(p)].filter(Boolean).join(' · '))}</small></b>`;
    return !p.gata && p.activ && p.fel !== 'pontaj' ? `<button type="button" class="ac-rand" data-ac-pas="${esc(p.id)}">${t}</button>` : `<div class="ac-rand ${p.gata ? 'zi-gata' : 'zi-apoi'}">${p.gata ? ICON.check : ''}${t}</div>`; };
  const html = `<summary>${picto('lista')}Vezi toată ziua<span>${r.general.gata} din ${r.general.total}</span></summary><div class="ac-lista">${[...P.filter(p => !p.gata), ...P.filter(p => p.gata)].map(rand).join('')}</div>`;
  if (box.dataset.h === html && box.firstElementChild) return;
  let d = box.querySelector('details'); if (!d) { box.innerHTML = '<details class="zi-toata"></details>'; d = box.firstElementChild; } d.innerHTML = html; box.dataset.h = html;
}
document.addEventListener('click', e => { const b = e.target.closest('#acum [data-ac-pas]'); if (!b || AC.ocupat) return; AC.fortat = b.dataset.acPas; b.closest('details').open = false; acDeseneaza(true); });
function acStareNet() { const q = document.getElementById('acSalv'); if (q) q.hidden = !AC.opt.size; const n = document.getElementById('acNet'); if (n) { n.hidden = navigator.onLine; n.textContent = navigator.onLine ? '' : 'Internetul lipsește o clipă. Pasul te așteaptă aici.'; } }
// Eticheta și textul apar numai când schimbă ce face omul: un avertisment, o notă, o cantitate. Ce se vede deja în antet nu se repetă.
const acEt = (et, atent) => et ? `<span class="ac-et ${atent ? 'ac-atent' : ''}">${esc(et)}</span>` : '';
const acCap = (p, et, titlu, text = '') => `${acEt(p.intarziat ? 'În urmă' + (p.ora ? ' · era pentru ' + p.ora : '') : et, p.intarziat)}<h1 class="ac-titlu ${titlu.length > 80 ? 'lung' : ''}" tabindex="-1">${esc(titlu)}</h1>${text ? `<p class="ac-text">${text}</p>` : ''}${p.id && AC.esec.has(p.id) ? `<p class="ac-esec" role="alert">${esc(AC.esec.get(p.id))}</p>` : ''}`;
const acLista = l => l.length > 4 ? `<details class="ac-detalii"><summary>Detalii (${l.length})</summary><ul>${l.map(x => `<li>${x}</li>`).join('')}</ul></details>` : l.length ? `<ul class="ac-detalii">${l.map(x => `<li>${x}</li>`).join('')}</ul>` : '';
const acPeste = (id, et) => `<button class="ac-btn2" type="button" data-ac="${id}">${esc(et)}</button>`;
function acCard(r) {
  const p = r.curent, buton = (et, x = '') => `<button class="ac-btn" type="button" data-ac="da" ${x}>${esc(et)}</button>`, tarziu = acPeste('tarziu', 'Mai târziu');
  let h = '', jos = '';
  if (p.fel === 'pontaj') {
    const intra = p.ce === 'intrare', t = p.tura;
    h = acCap({}, p.uitata ? 'Tura de dinainte a rămas deschisă' : '', p.titlu,
      esc(p.uitata ? `Ești în tură la ${numeLoc(p.space_id)} de ${ziUman(ziLocala(new Date(AC.s.t.deschis.clock_in)))}, ${oraLocala(AC.s.t.deschis.clock_in)}.` : ''))
      + (intra && t.note ? `<p class="ac-text">${esc(t.note)}</p>` : '') + buton('Scanează');
  } else if (p.fel === 'fisa') {
    h = acCap(p, '', p.titlu, esc(p.text)) + acLista(p.detalii.map(esc));
    // La task-uri omul are o singură alegere: Done. Ce nu se poate face se anunță din meniu, la „Semnalează o problemă”.
    if (p.tip === 'valoare') h += `<form data-ac-form novalidate><div class="ac-cu-unit">${p.u === '°C' ? '<button class="ac-semn" type="button" data-ac="minus" aria-label="Schimbă semnul: plus sau minus">±</button>' : ''}<input class="ac-camp" id="acVal" type="text" inputmode="${p.u ? 'decimal' : 'text'}" autocomplete="off" enterkeyhint="done" value="${esc(AC.scrise[p.id] || '')}" aria-label="${esc(p.titlu)}${p.u ? ', în ' + esc(p.u) : ''}" placeholder="${p.u ? '0' : 'Scrie aici'}">${p.u ? `<span aria-hidden="true">${esc(p.u)}</span>` : ''}</div>
        <button class="ac-btn" type="submit" data-ac="da">Done</button></form>`;
    else h += buton('Done');
    jos = acProcedura(p);
  } else if (p.fel === 'vitrina') h = vtCard(p);
  else if (p.fel === 'productie') h = prCard(p);
  else if (p.fel === 'client') h = clCard(p);
  else if (p.fel === 'marfa') { const m = p.marfa; h = acCap(p, 'Bon ' + m.bonuri.join(', '), p.titlu, 'De la ' + esc(m.de || 'șofer')) + lgProd(m.produse) + buton('Done'); jos = '<a class="ac-btn2" href="#/marfa">Diferență sau rebut</a>'; }
  else if (p.fel === 'mesaj') { h = acCap({}, p.cap, p.titlu, esc(p.text)) + buton(p.om ? 'Am citit' : 'Done'); jos = `<a class="ac-btn2" href="#/scrie?m=${p.mesaj}">Răspunde</a>`; }
  else if (p.fel === 'agenda' || p.auto) {
    const unde = p.unde.startsWith('#/') ? p.unde : p.auto ? '#/zi?s=' + enc(AC.s.loc) : '';
    h = acCap(p, p.ora ? 'La ' + p.ora : '', p.titlu, esc(p.text) + (p.unde && !unde ? ` <b>${esc(p.unde)}</b>` : '')) + (p.auto ? `<a class="ac-btn" href="${esc(unde)}">Completează acum</a>` : buton('Done'));
  } else if (p.fel === 'comanda') {
    const o = p.comanda;
    h = acCap({}, `Comandă pentru ${cmdZiNume(o.zi)}${o.ora ? ' · ' + o.ora : ''}`, cmdCine(o), esc([o.nota ? 'Notă: ' + o.nota : '', p.linii.some(l => l.tarzie) ? 'Comandă târzie' : ''].filter(Boolean).join(' · ')))
      + acLista(p.linii.map(l => `<b>${cmdNr(l.cantitate)} ${esc(l.unitate)}</b> ${esc(l.produs)}${l.detalii ? ' · ' + esc(l.detalii) : ''}`)) + buton('Confirmă comanda');
    jos = acPeste('nu', 'Nu putem') + `<a class="ac-btn2" href="${cmdUrl(o.zi, 'foaie')}">Vezi foaia de producție</a>`;
  } else if (p.fel === 'gatit') {
    const o = p.comanda;
    h = acCap(p.inBaza ? { id: p.id } : {}, 'Comandă client' + (o.zi !== AC.s.azi ? ' · ' + cmdZiNume(o.zi) : '') + (p.ora ? ' · ' + p.ora : ''), p.titlu, o.nota ? 'Notă: ' + esc(o.nota) : '')
      + `<ul class="ac-detalii">${p.linii.map(l => `<li><b>${cmdNr(l.cantitate)} ${esc(l.unitate)}</b> ${esc(l.produs)}${l.detalii ? ' · ' + esc(l.detalii) : ''}</li>`).join('')}</ul>` + buton('Done');
  } else if (p.fel === 'livrare') {
    const l = p.livrare, b2b = l.fel === 'comanda', harta = l.unde && l.fel !== 'magazin' ? ` · <a href="https://www.google.com/maps/search/?api=1&query=${enc(l.unde + ', Timișoara')}" target="_blank" rel="noopener">hartă</a>` : '';
    h = acCap(p, { preiau: 'Livrare liberă', plec: 'Următoarea livrare', predau: 'Ești pe drum' }[p.ce] + (l.ora ? ' · ' + l.ora : ''), livTitlu(l), [l.de_unde ? 'De ridicat din ' + esc(l.de_unde) : '', l.unde ? esc(l.unde) + harta : '', esc(l.detalii || ''), l.nota ? 'Notă: ' + esc(l.nota) : ''].filter(Boolean).join('<br>'))
      + acLista((l.continut || []).map(x => `<b>${cmdNr(x.cantitate)} ${esc(x.unitate)}</b> ${esc(x.produs)}${x.confirmat ? '' : ' · neconfirmat de producție'}`))
      + buton(p.ce === 'preiau' ? 'Preiau livrarea' : p.ce === 'plec' ? 'Am plecat' : b2b ? 'Predă comanda B2B' : 'Predă marfa');
    jos = (p.ce === 'preiau' ? acPeste('sar', 'Nu o iau eu') : acPeste('nu', 'Nu s-a putut')) + `<a class="ac-btn2" href="${livUrl(AC.s.azi)}">Toate livrările</a>`;
  } else if (p.fel === 'sarcina') { h = acEt(p.cap, p.atent) + acCap({ id: p.id }, '', p.titlu, esc(p.text)) + buton('Done');
  } else if (p.fel === 'sofer') {
    const l = p.livrare; h = acCap(p, `Livrare ${cmdZiNume(l.zi)}${l.ora ? ' · ' + l.ora : ''}`, 'Alege șoferul: ' + livTitlu(l), esc(l.unde || '')) + buton('Alege șoferul'); jos = tarziu + `<a class="ac-btn2" href="${livUrl(l.zi)}">Toate livrările</a>`;
  } else {
    const o = p.comanda, e = p.eveniment;
    h = acCap({}, p.cap ? p.cap : o ? `${cmdCine(o)} · ${cmdZiNume(o.zi)}` : e ? `Eveniment ${cmdZiNume(e.zi)} · ${e.ora_start}` : p.etapa, p.titlu, esc(p.text)) + `<a class="ac-btn" href="${esc(p.href)}">${esc(p.buton)}</a>`;
    jos = p.vazut ? acPeste('sar', 'Am văzut') : tarziu;
  }
  if (r.poatePleca && p.fel !== 'fisa' && p.fel !== 'agenda' && p.fel !== 'vitrina' && p.fel !== 'productie' && p.fel !== 'client' && !p.auto) jos += acPeste('pleaca', 'Încheie tura');
  return `<article class="ac-card" data-pas="${esc(p.id)}">${h}${jos}</article>`;
}
// Nimic de făcut acum: stare liniștită, cu pasul următor și ora lui.
function acCand(p) {
  if (!p) return '';
  if (p.moment && !p.amanat) return p.moment;
  const t0 = p.amanat || p.deLa, t = Number.isFinite(t0) ? t0 : 0, zi = p.zi || (t ? ziLocala(new Date(t)) : AC.s.azi), ora = p.amanat ? oraLocala(p.amanat) : p.ora || (t ? oraLocala(t) : '');
  return (zi !== AC.s.azi ? cmdZiNume(zi) + (ora ? ', ' : '') : ora ? 'la ' : '') + ora;
}
const acTuraText = t => `${t.day === plusZile(AC.s.azi, 1) ? 'mâine' : ziUman(t.day)}, ${hm(t.starts)}–${hm(t.ends)}, ${numeLoc(t.space_id)}`;
// Finalul turei: după clock-out fișele nu se mai citesc, așa că ținem minte aici ce s-a făcut cât era omul în tură. După o reîncărcare rămâne numai „Mulțumim”.
let AC_ZIUA = null;
const acFinal = () => AC_ZIUA && AC_ZIUA.om === SB_USER_ID && AC_ZIUA.zi === ziLocala() ? AC_ZIUA : null;
function acLiniste(r) {
  if (r.stare === 'training') return acTraining(r);
  const u = r.urmatorul, T = r.tura, zi = r.stare === 'incheiat' ? acFinal() : null; let titlu, text = '', jos = '';
  if (r.stare === 'inainte') { titlu = `Tura ta începe la ${u.ora}`; jos = acPeste('acum', 'Încep acum'); }
  else if (r.stare === 'liber' || r.stare === 'incheiat') {
    titlu = r.stare === 'liber' ? 'Azi ești liber' : zi && zi.tot ? 'Ziua e întreagă' : 'Tura s-a încheiat'; text = T.urmatoarea ? 'Următoarea tură: ' + acTuraText(T.urmatoarea) : '';
    jos = acPeste('intra', r.stare === 'incheiat' && T.reluata ? 'Reiau tura' : 'Încep o tură');
  } else {
    titlu = 'Ești la zi'; text = u ? `Urmează: ${u.titlu || livTitluPas(u)}${acCand(u) ? ' · ' + acCand(u) : ''}` : '';
    if (u) jos = u.id === 'iesire' ? acPeste('pleaca', 'Încheie tura acum') : acPeste('acum', 'Fac acum');
    else if (r.iesire) jos = acPeste('pleaca', 'Încheie tura');
  }
  return `<article class="ac-card" data-stare="${r.stare}"><h1 class="ac-titlu" tabindex="-1">${esc(titlu)}</h1>${r.stare === 'incheiat' ? `<p class="ac-multumim">${esc([facuteText(zi), 'Mulțumim.'].filter(Boolean).join('. '))}</p>` : ''}${text ? `<p class="ac-text">${esc(text)}</p>` : ''}${jos}${AC.s.clienti ? '<a class="ac-btn2" href="#/clienti">Vezi comenzile clienților</a>' : ''}<a class="ac-btn2" href="#/calendar">Vezi calendarul</a></article>`;
}
// Tura care nu se pontează: ce e, când, și că nu e nimic de apăsat. Dacă omul mai are ceva azi (o livrare, o tură obișnuită), se vede dedesubt.
const faraPontaj = t => ({ titlu: t.note || numeLoc(t.space_id), text: `${hm(t.starts)}–${hm(t.ends)} · Nu te pontezi.` });
function acTraining(r) {
  const x = faraPontaj(r.tura.training), u = r.urmatorul;
  return `<article class="ac-card" data-stare="training"><h1 class="ac-titlu" tabindex="-1">${esc(x.titlu)}</h1><p class="ac-text">${esc(x.text)}</p>${u ? `<p class="ac-text">Urmează: ${esc(u.titlu || livTitluPas(u))}${acCand(u) ? ' · ' + esc(acCand(u)) : ''}</p>${u.id === 'intrare' ? '' : acPeste('acum', 'Fac acum')}` : ''}${AC.s.clienti ? '<a class="ac-btn2" href="#/clienti">Vezi comenzile clienților</a>' : ''}<a class="ac-btn2" href="#/calendar">Vezi calendarul</a></article>`;
}
const livTitluPas = p => p.livrare ? livTitlu(p.livrare) : p.comanda ? cmdCine(p.comanda) : '';

// ----- Salvarea -----
const acDublura = e => /duplicate key|23505/i.test((e.code || '') + ' ' + (e.message || ''));
const acSpune = t => { const v = document.getElementById('acVoce'); if (v) v.textContent = t; };
async function acSalveaza(lucru, gata) {
  if (AC.ocupat) return false;
  if (!navigator.onLine) { toast('Internetul lipsește o clipă. Încă nu s-a salvat: apasă din nou când revine.', true); return false; }
  vibreaza();
  const a = AC, apasat = document.querySelector('#acCorp .ac-btn.apasat'), butoane = [...document.querySelectorAll('#acCorp button')]; AC.ocupat = true; butoane.forEach(b => { b.disabled = true; });
  $('#acCorp').setAttribute('aria-busy', 'true');
  let ok = false;
  try { const r = await lucru(); ok = r !== false; if (ok) { acInapoi(null); if (gata) gata(r); } }   // „Anulează” ține doar de ultimul pas
  catch (e) { console.error('Acum, salvare:', e); toast(acEroare(e), true); }
  a.ocupat = false; if (ok) a.scris = Date.now();
  if (a !== AC || !document.getElementById('acum')) return ok;
  $('#acCorp').removeAttribute('aria-busy');
  if (ok) { if (apasat) apasat.classList.add('apasat'); AC.tine = null; AC.html = ''; acDeseneaza(true); acReincarca(); } else butoane.forEach(b => { b.disabled = false; });
  return ok;
}
const acEroare = e => /fetch|network|timeout|load failed/i.test(e.message || '') ? 'Încă nu s-a salvat, semnalul e slab. Apasă din nou.' : /row-level security/i.test(e.message || '') ? AC_IN_TURA : e.message || 'Încă nu s-a salvat. Apasă din nou.';
const acRpc = async (nume, args) => { const { error } = await SB.rpc(nume, args); if (error) throw error; };
// Un pas din fișă. Se adaugă, nu se suprascrie: dacă un coleg l-a bifat între timp, bifa lui rămâne și se trece mai departe.
async function acMarcheaza(p, status, value = '', note = '', poza = '') {
  const s = AC.s; let run = s.runs.find(r => r.cheie === p.cheie);
  if (!run) {
    const f = s.fise.find(x => x.cheie === p.cheie), x = await pornesteFisa(p.space_id, s.azi, f, f.pasi);
    if (!x.run) throw x.error || new Error('Fișa nu s-a putut porni.');
    run = x.run; s.runs.push(run);
  }
  if (!run.steps[p.idx] || run.steps[p.idx].t !== p.titlu) { AC.ocupat = false; AC.scris = 0; await incarcaAcum(); throw new Error('Fișa s-a schimbat între timp. Uită-te din nou la pas.'); }
  const rand = { run_id: run.id, idx: p.idx, status, value, note, marked_by: SB_USER_ID, ...(poza && { poza: await pzUrca(poza, run.space_id) }) };
  const { error } = await SB.from('checklist_marks').insert(rand);
  if (error && !acDublura(error)) throw error;
  if (error) {
    const r = await SB.from('checklist_marks').select('*').eq('run_id', run.id); if (r.error) throw r.error;
    s.marks = s.marks.filter(m => m.run_id !== run.id).concat(r.data || []);
    const m = s.marks.find(x => x.run_id === run.id && x.idx === p.idx);
    if (m && m.marked_by !== SB_USER_ID) toast('Pasul fusese făcut deja de un coleg.');
    return { coleg: true };
  }
  s.marks.push({ ...rand, at: new Date().toISOString() });
  return { run, terminata: s.marks.filter(m => m.run_id === run.id).length >= run.steps.length };
}
// Salvare în spate, pe rând. Pasul pleacă de pe ecran la atingere; dacă nu se salvează, se întoarce cu motivul și cu valoarea scrisă.
function acFundal(p, o, lucru, gata) {
  if (!navigator.onLine) { vibreaza([40, 60, 40]); toast('Internetul lipsește o clipă. Nu ai pierdut nimic: pasul te așteaptă aici.', true); return; }
  const a = AC, fortat = a.fortat === p.id; vibreaza();
  a.opt.set(p.id, { at: new Date().toISOString(), ...o }); a.esec.delete(p.id); delete a.scrise[p.id]; a.tine = null;
  a.fortat = fortat && p.inchidere ? `f:${p.cheie}:${p.idx + 1}` : null;      // „Fac acum” la o fișă care nu a ajuns la ora ei: se continuă cu pasul următor din aceeași fișă
  acInapoi(null); acDeseneaza(true);
  a.coada = a.coada.then(async () => {
    let er = null, r;
    try { r = await cuTimp(ptGata().then(ok => { if (!ok) throw new Error('Nu s-a salvat: pontajul nu a mers.'); return lucru(); }), o.poza ? 60000 : 15000); a.scris = Date.now(); } catch (e) { console.error('Acum, salvare:', e); er = e; pzRefuz(e, p.titlu, p.id); }
    a.opt.delete(p.id);
    const aici = a === AC && document.getElementById('acum');
    if (er) {
      if (o.value) a.scrise[p.id] = o.value; a.esec.set(p.id, acEroare(er)); vibreaza([40, 60, 40]);
      const v = document.getElementById('acVal'); if (aici && v && v.value && AC.r && AC.r.curent) a.scrise[AC.r.curent.id] = v.value;      // ce scria la pasul următor rămâne
      // Tura s-a încheiat cât se salva: pasul nu mai e pe ecran, deci nu i se cere omului să apese, iar finalul zilei nu îl mai numără.
      const incheiata = a.r && !a.r.tura.deschis; if (incheiata && AC_ZIUA) AC_ZIUA = { ...AC_ZIUA, tot: false, eu: Math.max(0, AC_ZIUA.eu - 1), total: Math.max(0, AC_ZIUA.total - 1) };
      a.fortat = a.esec.keys().next().value; toast(incheiata ? `„${p.titlu}” nu s-a salvat, iar tura e încheiată. Reia tura sau spune-i responsabilului.` : `${acEroare(er)} „${p.titlu}”`, true);
      if (aici) { if (document.activeElement && document.activeElement.id === 'acVal') document.activeElement.blur(); acDeseneaza(true); }
      return;
    }
    if (!aici) return;
    acSpune('Salvat.'); acStareNet(); acDeseneaza(); gata(r); acReincarca();
  });
}
const acBifeaza = (p, status, value = '', note = '', poza = '') => acFundal(p, { cheie: p.cheie, idx: p.idx, status, value, poza }, () => acMarcheaza(p, status, value, note, poza), r => {
  pzGata(poza);
  puncteNoiFisa();
  // Fișa terminată se închide în bază și nu mai poate fi schimbată, deci ultimul pas nu se poate da înapoi.
  if (!r.coleg && !r.terminata) acInapoi({ et: status === 'nefacut' ? 'Notat ca nefăcut' : 'Salvat', fa: async () => {
    const del = await SB.from('checklist_marks').delete().eq('run_id', r.run.id).eq('idx', p.idx).eq('marked_by', SB_USER_ID); if (del.error) throw del.error;
    const v = await SB.from('checklist_marks').select('*').eq('run_id', r.run.id); if (v.error) throw v.error;
    AC.s.marks = AC.s.marks.filter(m => m.run_id !== r.run.id).concat(v.data || []);
    if ((v.data || []).some(m => m.idx === p.idx)) throw new Error('Fișa s-a încheiat între timp; pasul nu mai poate fi dat înapoi.');
    AC.fortat = p.id;
  } });
});
function acInapoi(u) {
  clearTimeout(acInapoi.h); AC.undo = u; const b = document.getElementById('acUndo'); if (!b) return;
  b.innerHTML = u ? `<div class="ac-undo"><span>${esc(u.et)}</span><button type="button" data-ac="inapoi">Anulează</button></div>` : '';
  if (u) acInapoi.h = setTimeout(() => acInapoi(null), 7000);
}
// Numere cu virgulă sau punct, cu minus pentru congelatoare. Fără limite: ele se stabilesc de un om, nu de aplicație.
function acValoare(v, u) {
  const x = String(v || '').trim().replace(/[−–]/g, '-').replace(/\s+/g, '').replace(/°?C$/i, '');
  if (!u) return String(v || '').trim() || null;
  return /^[+-]?\d{1,7}([.,]\d{1,2})?$/.test(x) ? x.replace(/^\+/, '').replace('.', ',') : null;
}
// ----- Foaia de jos (dialog) -----
function acInchideFoaia() { document.querySelectorAll('.ac-voal').forEach(v => v.inchide()); }
function acFoaie(titlu, html, o = {}) {
  acInchideFoaia();
  const inainte = document.activeElement, el = document.createElement('div'); el.className = 'ac-voal';
  el.innerHTML = `<div class="ac-foaie ${o.clasa || ''}" role="dialog" aria-modal="true" aria-label="${esc(titlu)}" tabindex="-1"><div class="ac-foaie-cap"><h2>${esc(titlu)}</h2><button class="ac-inchide" type="button" data-inchide aria-label="Închide">×</button></div>${html}</div>`;
  const taste = e => {
    if (document.querySelector('.qr-modal')) return;
    if (e.key === 'Escape') return inchide();
    if (e.key !== 'Tab') return;
    const f = [...el.querySelectorAll('a[href], button, input, select, textarea, summary')].filter(x => !x.disabled && x.offsetParent), prim = f[0], ult = f[f.length - 1];
    if (e.shiftKey && (document.activeElement === prim || document.activeElement === el.firstElementChild)) { e.preventDefault(); ult.focus(); } else if (!e.shiftKey && document.activeElement === ult) { e.preventDefault(); prim.focus(); }
  };
  const inchide = () => { if (!el.isConnected) return; el.remove(); document.body.style.overflow = ''; document.removeEventListener('keydown', taste); if (inainte && inainte.isConnected) inainte.focus({ preventScroll: true }); };
  el.inchide = inchide;
  el.addEventListener('click', e => { if (e.target === el || e.target.closest('[data-inchide]')) inchide(); });
  document.addEventListener('keydown', taste); document.body.appendChild(el); document.body.style.overflow = 'hidden'; el.firstElementChild.focus({ preventScroll: true });
  return { el, inchide };
}
// ----- Butoanele -----
async function acApasa(ce) {
  if (AC.ocupat || (AC.pus && Date.now() - AC.pus < 350 && ce !== 'inapoi')) return;    // a doua atingere dintr-un dublu-clic nu cade pe cardul nou
  const p = AC.r && AC.r.curent;
  if (ce === 'reia') return incarcaAcum();
  if (/^telefon/.test(ce)) return acTelefonApasa(ce);
  if (ce === 'inapoi') { const u = AC.undo; acInapoi(null); if (u) acSalveaza(u.fa, () => acSpune('Pasul a fost dat înapoi.')); return; }
  if (ce === 'intra') return scaneaza('intrare');
  if (ce === 'pleaca') return scaneaza('iesire');
  if (ce === 'acum') { const u = AC.r.urmatorul; if (u.id === 'intrare') return scaneaza('intrare'); if (u.amanat) acAmana(u.id, 0); AC.fortat = u.id; return acDeseneaza(true); }
  if (!p) return;
  if (ce === 'tarziu' || ce === 'sar') { acAmana(p.id, ce === 'sar' ? Date.now() + 864000000 : Date.now() + 1800000); AC.tine = AC.fortat = null; return acDeseneaza(true); }
  if (ce === 'minus') { const i = $('#acVal'), v = i.value.trim(); i.value = /^[-−]/.test(v) ? v.slice(1) : '-' + v; i.focus(); return; }
  if (p.fel === 'pontaj') return scaneaza(p.ce);
  if (p.fel === 'fisa') {
    if (p.tip === 'valoare') { const i = $('#acVal'), v = acValoare(i.value, p.u); if (v === null) { toast(p.u ? 'Scrie un număr, de exemplu 3,5.' : 'Scrie valoarea.', true); i.setAttribute('aria-invalid', 'true'); i.focus(); return; } i.blur(); return pzCuPoza(p.id, p.titlu, z => acBifeaza(p, 'facut', v, '', z)); }
    return pzCuPoza(p.id, p.titlu, z => acBifeaza(p, 'facut', p.tip === 'dans' ? 'DA' : '', '', z));
  }
  if (p.fel === 'vitrina') return vtSalveaza(p);
  if (p.fel === 'productie') return prGata(p);
  if (p.fel === 'client') return clApasa(p, ce);
  if (p.fel === 'marfa') { const k = { p_livrare: p.marfa.id, p_cheie: lgCheie(), p_la: new Date().toISOString() }; return acFundal(p, {}, () => acRpc('log_primesc', k), () => { AC.s.marfa = AC.s.marfa.filter(m => m.id !== p.marfa.id); }); }
  if (p.fel === 'mesaj') return acFundal(p, { mesaj: p.mesaj }, () => acRpc('mesaj_gata', { p_id: p.mesaj }), () => { const vechi = AC.s.mesaje.mie.find(m => m.id === p.mesaj); AC.s.mesaje.mie = AC.s.mesaje.mie.filter(m => m.id !== p.mesaj);
    acInapoi({ et: p.om ? 'Citit' : 'Rezolvat', fa: async () => { await acRpc('mesaj_gata', { p_id: p.mesaj, p_gata: false }); if (vechi) AC.s.mesaje.mie.push(vechi); AC.vazute.delete(p.id); AC.fortat = p.id; } }); });
  if (p.fel === 'agenda') return pzCuPoza(p.id, p.titlu, z => acFundal(p, { agenda: p.sarcina, poza: z }, async () => { const loc = AC.s.loc; return z ? acRpc('agenda_gata_cu_poza', { p_sarcina: p.sarcina, p_space: loc, p_poza: await pzUrca(z, loc) }) : acRpc('agenda_bifeaza', { p_sarcina: p.sarcina, p_space: loc, p_facut: true, p_nota: '' }); }, () => { pzGata(z); const t = AC.s.agenda.find(x => x.id === p.sarcina), vechi = { ...t }; Object.assign(t, { bifat_azi: true });
    acInapoi({ et: 'Bifat în agendă', fa: async () => { await acRpc('agenda_bifeaza', { p_sarcina: p.sarcina, p_space: AC.s.loc, p_facut: false, p_nota: '' }); const x = AC.s.agenda.find(y => y.id === p.sarcina); if (x) Object.assign(x, vechi); AC.fortat = p.id; } }); }));
  if (p.fel === 'comanda') return ce === 'nu' ? acRefuz(p) : acRaspunde(p.linii, 'confirmata', '');
  // Done pe comanda clientului ajunge în bază: șoferul și B2B văd că e gata. Fără migrare, rămâne pe telefonul omului.
  if (p.fel === 'gatit' && p.inBaza) { const ids = p.linii.map(l => l.id), pune = v => { for (const o of [...AC.s.deGatit, ...AC.s.deTerminat]) for (const l of o.linii) if (ids.includes(l.id)) l.gata_la = v; };
    return acFundal(p, { linii: ids }, () => acRpc('cmd_linii_gata', { p_linii: ids }), () => { pune(new Date().toISOString()); acInapoi({ et: 'Comanda e gata', fa: async () => { await acRpc('cmd_linii_gata', { p_linii: ids, p_gata: false }); pune(null); AC.fortat = p.id; } }); }); }
  if (p.fel === 'gatit') { acAmana(p.id, Date.now() + 864000000); AC.tine = AC.fortat = null; return acDeseneaza(true); }
  if (p.fel === 'sarcina') return acFundal(p, { sarcina: p.sarcina.id }, () => acRpc('sarcina_gata', { p_id: p.sarcina.id }), () => { AC.s.cb2b.sarcini = AC.s.cb2b.sarcini.filter(x => x.id !== p.sarcina.id); });
  if (p.fel === 'sofer') return acSofer(p.livrare);
  if (p.fel === 'livrare') return acLivrare(p, ce);
}
// Datele se pot reîncărca cât o foaie e deschisă: după salvare se schimbă obiectul de acum, căutat după id, nu cel vechi.
const acLiv = l => ((AC.s.livrari || {}).lista || []).find(x => x.id === l.id) || l;
const acLinii = linii => { const id = new Set(linii.map(l => l.id)), L = AC.s.comenzi.flatMap(o => o.linii).filter(l => id.has(l.id)); return L.length ? L : linii; };
const acRaspunde = (linii, stare, raspuns) => acSalveaza(() => acRpc('cmd_raspunde', { p_linii: linii.map(l => l.id), p_stare: stare, p_raspuns: raspuns }), () => { acLinii(linii).forEach(l => { l.stare = stare; }); acSpune('Salvat.'); toast(stare === 'confirmata' ? 'Comandă confirmată.' : 'Am anunțat pe cine a comandat.'); });
async function acRefuz(p) {
  let alese = p.linii;
  if (p.linii.length > 1) {
    alese = await new Promise(gata => {
      const f = acFoaie('Ce nu puteți face?', `<form class="frm"><div class="ac-lista">${p.linii.map(l => `<label class="ac-rand"><input type="checkbox" value="${l.id}"><b>${cmdNr(l.cantitate)} ${esc(l.unitate)} ${esc(l.produs)}</b></label>`).join('')}</div><button class="ac-btn" type="submit">Mai departe</button></form>`);
      f.el.querySelector('form').addEventListener('submit', e => { e.preventDefault(); const v = [...f.el.querySelectorAll('input:checked')].map(i => +i.value); if (!v.length) return toast('Alege cel puțin un produs.', true); f.inchide(); gata(p.linii.filter(l => v.includes(l.id))); });
    });
  }
  const n = await intreaba('De ce nu se poate?', { text: alese.map(l => l.produs).join(', '), loc: 'Cine a comandat vede motivul.', obligatoriu: true, buton: 'Trimite' });
  if (n) acRaspunde(alese, 'refuzata', n);
}
function acSofer(l) {
  const S = AC.s.livrari.soferi, f = acFoaie('Cine duce?', S.length ? `<p class="ac-text">${esc(livTitlu(l))}</p><div class="ac-lista">${S.map(x => `<button type="button" class="ac-rand" data-om="${esc(x.user_id)}"><b>${esc(x.nume)}</b></button>`).join('')}</div>` : '<p class="ac-text">Niciun șofer în listă.</p>');
  f.el.addEventListener('click', e => { const b = e.target.closest('[data-om]'); if (!b) return; f.inchide();
    acSalveaza(() => acRpc('liv_pune_sofer', { p_id: l.id, p_sofer: b.dataset.om }), () => { acLiv(l).sofer_id = b.dataset.om; toast('Șoferul a fost anunțat.'); }); });
}
async function acLivrare(p, ce) {
  const l = p.livrare;
  if (ce === 'nu') { const n = await intreaba('Ce nu a mers?', { text: livTitlu(l), loc: 'Ex.: clientul era închis; a refuzat marfa. Biroul e anunțat pe loc.', obligatoriu: true, buton: 'Trimite' });
    return n ? acSalveaza(() => acRpc('liv_stare', { p_id: l.id, p_stare: 'problema', p: { problema: n } }), () => { acLiv(l).stare = 'problema'; toast('Am anunțat biroul.'); }) : undefined; }
  if (p.ce === 'preiau') return acSalveaza(() => acRpc('liv_pune_sofer', { p_id: l.id, p_sofer: SB_USER_ID }), () => { Object.assign(acLiv(l), { sofer_id: SB_USER_ID, al_meu: true }); AC.fortat = p.id; acSpune('E a ta.'); });
  if (p.ce === 'plec') return acSalveaza(() => acRpc('liv_stare', { p_id: l.id, p_stare: 'pe_drum', p: {} }), () => { acLiv(l).stare = 'pe_drum'; AC.fortat = p.id; acSpune('Drum bun.'); });
  const f = acFoaie('Predă: ' + livTitlu(l), livDovadaHtml('data-inchide'));
  livLeagaDovada(f.el.querySelector('form'), AC.s.azi, l.id, () => { f.inchide(); acSalveaza(async () => {}, () => { acLiv(l).stare = 'livrat'; toast('Livrare confirmată.'); acSpune('Livrare confirmată.'); }); });
}
document.addEventListener('click', e => { const b = e.target.closest('#acum [data-ac]'); if (b && !b.disabled && b.type !== 'submit') acApasa(b.dataset.ac); });
document.addEventListener('submit', e => { if (e.target.closest('[data-ac-form]')) { e.preventDefault(); acApasa('da'); } });
