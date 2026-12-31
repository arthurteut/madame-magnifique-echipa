// ---------- Comenzile B2B (#/b2b): coordonatorul B2B și conducerea ----------
// Ce e de făcut hotărăște baza (cb2b_ecran), cuvintele le alege src/b2b-motor.js. Aici: un pas, un buton; salvarea merge în spate, iar la eroare pasul se întoarce cu ce era scris.
let CBD = null, CB_ARE = false, CB_T = 0, CB_VER = 0;
const CB_SCRIS = {}, CB_ESEC = new Map(), CB_OPT = new Set();
const cbRol = () => !!ME && areRol('CB2B', 'GM'), cbVede = () => CB_ARE && cbRol(), cbMeniu = a => cbVede() ? [['Comenzile B2B', '#/b2b', a === 'b2b']] : [];
// O dată, la intrare. Numai lipsa funcției ascunde pagina; la o rețea căzută legătura rămâne.
const cbVerifica = async () => { CBD = null; CB_ESEC.clear(); CB_OPT.clear(); for (const k in CB_SCRIS) delete CB_SCRIS[k]; CB_ARE = false; if (cbRol()) CB_ARE = await SB.rpc('cb2b_ecran', {}).then(r => !(r.error && (cdLipsaMigrare(r.error) || r.error.code === '42501')), () => true); };
const cbNumeSectii = () => Object.fromEntries(((CMD.cat || {}).sectii || []).map(s => [s.cod, s.nume]));
const cbDate = d => d && { ...d, ora: oraLocala(d.citit_la) };
function viewB2B(params) {
  setTimeout(cbIncarca, 0);
  return `${acBanda('Comenzile B2B', '<p class="ac-unde" id="cbSub"></p>', 'h1')}<section class="ac cb" id="cbCorp" data-c="${/^\d+$/.test(params.c || '') ? params.c : ''}" data-v="${params.v === 'calendar' ? 'calendar' : ''}"><p class="ac-text">Se încarcă…</p></section><p class="sr-only" id="cbVoce" role="status" aria-live="polite"></p>`;
}
async function cbIncarca() {
  clearTimeout(CB_T); if (!document.getElementById('cbCorp')) return;
  if (CBD) cbDeseneaza();
  const ver = ++CB_VER, uid = SB_USER_ID; let d = null; if (!CMD.cat) await cmdCatalog().catch(() => {});   // numele secțiilor
  try { d = cbDate(await clCheama('cb2b_ecran', {})); } catch (e) { console.error('Comenzile B2B:', e); }
  if (ver !== CB_VER || uid !== SB_USER_ID || !document.getElementById('cbCorp')) return;      // un răspuns pornit înainte de ultima salvare e vechi
  if (d) CBD = d; else if (CBD) CBD.veche = true;
  cbDeseneaza(); CB_T = setTimeout(cbIncarca, 60000);
}
const cbSemn = s => `<span class="cb-semn ${cbTon(s) ? 'cb-' + cbTon(s) : ''}">${esc(CB_STARI[s] || s)}</span>`;
const cbRandComanda = c => `<a class="ac-rand" href="#/b2b?c=${c.id}"><b>${esc(c.client)}<small>${esc([c.zi > cbPlus(CBD.azi, 2) ? cbZi(c.zi, CBD.azi) : '', c.ora && 'ora ' + c.ora, cbLinii(c).map(cbLinie).join('; ')].filter(Boolean).join(' · '))}</small></b>${cbSemn(c.etapa)}</a>`;
const cbGrup = (t, h) => h ? `<h2 class="ac-et vt-t">${esc(t)}</h2><div class="ac-lista">${h}</div>` : '';
const cbCamp = (p, n, et, x = '', val = '') => { const v = (CB_SCRIS[p.id] || {})[n]; return `<label>${esc(et)}<input class="field" name="${n}" value="${esc(v === undefined ? val : v)}" ${x}></label>`; };
const cbBifa = (p, n, v, et, implicit, tip = 'radio') => { const s = (CB_SCRIS[p.id] || {})[n], on = s === undefined ? implicit : tip === 'checkbox' ? !!s : s === v; return `<label class="ac-rand vt-alege"><input type="${tip}" name="${n}" value="${v}" ${on ? 'checked' : ''}><b>${esc(et)}</b></label>`; };
const cbTel = c => c.telefon ? `<a class="ac-btn2" href="tel:${esc(c.telefon.replace(/[^\d+]/g, ''))}">Sună: ${esc(c.telefon)}</a>` : '';

// Cardul pasului: un singur buton plin. Fără pas, o stare liniștită.
function cbCard(p, inComanda) {
  const c = p.comanda, cap = `<span class="ac-et ${p.intarziat ? 'ac-atent' : ''}">${esc(p.cap)}</span><h2 class="ac-titlu" tabindex="-1">${esc(p.titlu)}</h2>${p.text ? `<p class="ac-text">${esc(p.text)}</p>` : ''}${CB_ESEC.has(p.id) ? `<p class="ac-esec" role="alert">${esc(CB_ESEC.get(p.id))}</p>` : ''}`;
  const forma = h => `<form class="frm cb-frm" data-cb-form novalidate>${h}<button class="ac-btn" type="submit">Done</button></form>`, drum = (h, et) => `<a class="ac-btn" href="${h}">${et}</a>`; let h = '', jos = '';
  if (p.fel === 'sarcina') h = forma('');
  else if (p.fel === 'aproba_pret') { const x = p.pret; h = `<div class="cf-tabel">${[['Preț fără TVA', `${cbLei(x.pret)} / ${x.unitate}`], ['TVA', cbN(x.cota) + '%'], ['De la', cbZi(x.de_la, CBD.azi)], ...(x.motiv ? [['Motiv', x.motiv]] : []), ['Propus de', x.propus_de]].map(([k, v]) => `<div class="cf-rand"><span>${k}</span><b>${esc(v)}</b></div>`).join('')}</div><form data-cb-form><button class="ac-btn" type="submit">Aprobă prețul</button></form>`; jos = '<button class="ac-btn2" type="button" data-cb="nu">Nu aprob</button>'; }
  else if (p.fel === 'aproba_limita') { h = `<div class="cf-tabel">${[['Acum', p.limita.ora ? lmCand(p.limita.zile, p.limita.ora) : 'de stabilit'], ['Propusă de', p.limita.propunere.de]].map(([k, v]) => `<div class="cf-rand"><span>${k}</span><b>${esc(v)}</b></div>`).join('')}</div><p class="ac-text">În planul secției intră numai comenzile confirmate. După oră, o schimbare intră numai dacă secția poate.</p><form data-cb-form><button class="ac-btn" type="submit">Aprobă ora</button></form>`; jos = '<button class="ac-btn2" type="button" data-cb="nu">Nu aprob</button>'; }
  else if (p.fel === 'cere_tarziu') { h = '<form data-cb-form><button class="ac-btn" type="submit">Trimite întrebarea</button></form>'; jos = cbTel(c); }
  else if (p.fel === 'spune_conditii') h = forma([['contract', 'Are contract?'], ['program', 'Are program zilnic?']].map(([n, t]) => `<fieldset class="cd-bife"><legend>${t}</legend>${cbBifa(p, n, 'da', 'Da')}${cbBifa(p, n, 'nu', 'Nu')}</fieldset>`).join(''));
  else if (p.fel === 'suna_clientul' || p.fel === 'intreaba_cum_a_fost') { h = forma(`<fieldset class="cd-bife"><legend>Ce a spus clientul?</legend>${cbBifa(p, 'multumit', 'da', 'E mulțumit')}${cbBifa(p, 'multumit', 'nu', 'Nu e mulțumit')}</fieldset>${cbCamp(p, 'nota', 'Pe scurt, cu vorbele clientului', 'maxlength="400" autocomplete="off"')}`); jos = cbTel(c); }
  else if (p.fel === 'alege_altceva') { h = drum(`#/comenzi?zi=${c.zi}&c=${c.id}`, 'Schimbă comanda'); jos = cbTel(c); }
  else if (p.fel === 'lamureste_livrarea') h = drum('#/livrari?zi=' + c.zi, 'Vezi livrarea');
  else if (p.fel === 'intreaba_sectia') h = drum('#/contacte', 'Vezi contactele');
  else if (p.fel === 'completeaza') { const T = { contact: 'autocomplete="off" maxlength="80"', telefon: 'type="tel" inputmode="tel" autocomplete="off" maxlength="30"', loc: 'autocomplete="off" maxlength="200"', ora: 'type="time"', ora_predare: 'type="time"' };
    h = forma(Object.keys(CB_LIPSA).filter(k => c.lipsa.includes(k)).map(k => cbCamp(p, k, CB_LIPSA[k], T[k])).join('') + cbCamp(p, 'pentru_sofer', 'Pentru șofer, dacă e ceva de știut', 'maxlength="200" autocomplete="off"', c.pentru_sofer)); }
  else if (p.fel === 'cere_pret' && p.asteapta) h = '<p class="ac-text">Conducerea a primit propunerea. După aprobare, comanda se confirmă cu clientul.</p>';
  else if (p.fel === 'cere_pret') h = p.produs.produs_id ? forma(`<div class="frm-2">${cbCamp(p, 'pret', `Preț fără TVA, pe ${p.produs.unitate}`, 'inputmode="decimal" autocomplete="off"')}${cbCamp(p, 'cota', 'TVA, în %', 'inputmode="decimal" autocomplete="off"')}</div>
      ${c.client_id ? `<fieldset class="cd-bife"><legend>Pentru cine?</legend>${cbBifa(p, 'cui', 'client', 'Numai ' + c.client)}${cbBifa(p, 'cui', 'toti', 'Toți clienții B2B')}</fieldset>` : ''}${cbCamp(p, 'motiv', 'De ce acest preț', 'maxlength="200" autocomplete="off"')}`) : cmdDinCatalog(CMD.cat, p.produs.produs) ? `<p class="ac-text">Produsul este acum în catalog. Salvează comanda din nou, ca să poată primi preț.</p>${drum(`#/comenzi?zi=${c.zi}&c=${c.id}`, 'Deschide comanda')}` : `<p class="ac-text">Produsul nu este în catalog, deci nu poate avea preț.</p>${drum(`#/comenzi?zi=${c.zi}&v=catalog`, 'Adaugă-l în catalog')}`;
  else if (p.fel === 'confirma_clientul') { h = `<p class="cb-mesaj" id="cbMesaj">${esc(cbMesaj(c, CBD))}</p><button class="ac-btn2 cb-copie" type="button" data-cb="copiaza">Copiază mesajul</button>` + forma(`${(c.avans || {}).ok ? '' : cbCamp(p, 'avans', `Avans primit, în lei (minim ${cbLei((c.avans || {}).lipsa)})`, 'inputmode="decimal" autocomplete="off"')}<p class="ac-text">Apasă după ce clientul a răspuns da${(c.avans || {}).ok ? '' : ' și avansul a intrat'}.</p>`); jos = cbTel(c); }
  return `<article class="ac-card" data-cb-pas="${esc(p.id)}">${cap}${h}${jos}${c && !inComanda ? `<a class="ac-btn2" href="#/b2b?c=${c.id}">Vezi comanda</a>` : ''}</article>`;
}
// Contractul și programul zilnic se scriu o dată pe client, de pe oricare comandă a lui.
const cbConditiiHtml = c => { if (!c.client_id || !(c.avans || {}).conditii) return ''; const p = { id: 'conditii-client:' + c.client_id }, k = c.avans.conditii || {}, esec = CB_ESEC.get(p.id);
  return `<details class="ac-detalii" ${CB_SCRIS[p.id] || esec ? 'open' : ''}><summary>${cbConditii(c.avans)}</summary>${esec ? `<p class="ac-esec" role="alert">${esc(esec)}</p>` : ''}<form class="frm cb-frm" data-cb-form="${p.id}" novalidate>${cbBifa(p, 'contract', 'da', 'Are contract', !!k.contract, 'checkbox')}${cbBifa(p, 'program', 'da', 'Are program zilnic', !!k.program_zilnic, 'checkbox')}<button class="ac-btn2" type="submit">Salvează</button></form></details>`; };
function cbComandaHtml(id, P) {
  const c = CBD.comenzi.find(x => x.id === +id), inapoi = '<a class="ac-btn2" href="#/b2b">Toate comenzile B2B</a>'; if (!c) return `<article class="ac-card"><h2 class="ac-titlu" tabindex="-1">Comanda nu mai e în lista de acum</h2><a class="ac-btn" href="#/comenzi">Caută în Comenzi</a></article>${inapoi}`;
  const p = P.find(x => x.comanda && x.comanda.id === c.id), v = c.valoare || {}, L = c.livrare || {}, S = cbNumeSectii();
  const date = [['Ziua', cbZi(c.zi, CBD.azi)], ['Ora la client', c.ora], ['Adresa', c.loc], ['Contact', [c.contact, c.telefon].filter(Boolean).join(', ')], ['Pleacă șoferul', c.ora_predare], ...(c.pentru_sofer ? [['Pentru șofer', c.pentru_sofer]] : []), ...(L.sofer ? [['Șofer', L.sofer]] : []), ['Valoare, cu TVA', v.stare === 'ok' ? cbLei(v.cu_tva) : ''], ['Avans', cbAvansText(c.avans || {})], ...(c.nota ? [['Notă', c.nota]] : []), ['Preluată de', c.preluata_de]];
  return `${p ? cbCard(p, true) : `<article class="ac-card"><span class="ac-et">${esc(c.client)}</span><h2 class="ac-titlu" tabindex="-1">${esc(CB_STARI[c.etapa] || c.etapa)}</h2></article>`}
    ${(c.sectii || []).map(s => cbGrup(`${cbSectie(s.sectie, S)} · ${s.gata ? 'gata' : { noua: ['nu a răspuns', 'nu au răspuns'], confirmata: ['a confirmat', 'au confirmat'], refuzata: ['nu poate', 'nu pot'] }[s.raspuns][+(s.sectie === 'artizani')]}`, s.linii.map(l => `<div class="ac-rand"><b>${esc(l.produs)}${l.detalii || l.raspuns || l.ceruta ? `<small>${esc([l.detalii, l.ceruta ? `s-au cerut ${cbN(l.ceruta, 3)}` : '', l.raspuns].filter(Boolean).join(' · '))}</small>` : ''}</b><span>${cbN(l.cantitate, 3)} ${esc(l.unitate)}</span></div>`).join(''))).join('')}
    <h2 class="ac-et vt-t">Comanda</h2><div class="ac-card cf-card2">${date.map(([k, x]) => `<div class="cf-rand ${x ? '' : 'cf-gol'}"><span>${k}</span><b>${esc(x || 'de stabilit')}</b></div>`).join('')}</div>
    ${p && p.fel === 'alege_altceva' ? '' : `<a class="ac-btn2" href="#/comenzi?zi=${c.zi}&c=${c.id}">Schimbă comanda</a>`}${+(c.avans || {}).primit > 0 && c.etapa !== 'livrat' ? `<details class="ac-detalii"><summary>Avansul e scris greșit</summary><button class="ac-btn2" type="button" data-cb="avans" data-id="${c.id}">Scoate avansul</button></details>` : ''}${cbConditiiHtml(c)}${inapoi}`;
}
function cbCalendarHtml() {
  const K = cbCalendar(CBD, cbNumeSectii()), rand = e => { const x = `<b>${esc(e.titlu)}<small>${esc([e.ora && 'ora ' + e.ora, e.unde, e.cine].filter(Boolean).join(' · '))}</small></b>${e.stare && CB_STARI[e.stare] ? cbSemn(e.stare) : ''}`; return e.comanda_id ? `<a class="ac-rand" href="#/b2b?c=${e.comanda_id}">${x}</a>` : `<div class="ac-rand">${x}</div>`; };
  const zile = Z => Z.map(z => cbGrup(z.titlu, z.incarcare.map(i => `<p class="cb-plin cb-${i.ton}">${esc(i.text)}</p>`).join('') + z.evenimente.map(rand).join(''))).join('');
  return `${K.necunoscut.length ? `<p class="cb-plin">Nu știm cât încape. Lipsește: ${esc(K.necunoscut.join('; '))}.</p>` : ''}${zile(K.aproape) || '<article class="ac-card"><h2 class="ac-titlu" tabindex="-1">Nimic în următoarele 7 zile</h2></article>'}${K.apoi.length ? `<details class="ac-detalii cb-apoi"><summary>Până la 30 de zile</summary>${zile(K.apoi)}</details>` : ''}<a class="ac-btn2" href="#/b2b">Toate comenzile B2B</a>`;
}
const cbSarcinaNoua = () => { const p = { id: 'noua' }, O = CBD.oameni || []; return CBD.drept !== 'gm' || !O.length ? '' : `<details class="ac-detalii cb-noua" ${CB_SCRIS.noua || CB_ESEC.has('noua') ? 'open' : ''}><summary>Dă o sarcină</summary>${CB_ESEC.has('noua') ? `<p class="ac-esec" role="alert">${esc(CB_ESEC.get('noua'))}</p>` : ''}<form class="frm cb-frm" data-cb-form="noua" novalidate>${O.length > 1 ? `<label>Cui<select class="field" name="pentru">${O.map(o => `<option value="${esc(o.id)}" ${(CB_SCRIS.noua || {}).pentru === o.id ? 'selected' : ''}>${esc(o.nume)}</option>`).join('')}</select></label>` : ''}${cbCamp(p, 'titlu', O.length > 1 ? 'Ce e de făcut' : `Ce are de făcut ${O[0].nume}`, 'maxlength="120" autocomplete="off"')}${cbCamp(p, 'termen', 'Până când', `type="date" min="${CBD.azi}"`)}<button class="ac-btn" type="submit">Trimite sarcina</button></form></details>`; };
const cbLimiteHtml = () => { const L = (CBD.limite || []).filter(x => x.ora); return CBD.drept !== 'gm' || !L.length ? '' : `<details class="ac-detalii"><summary>Ore-limită B2B (${L.length})</summary><div class="ac-lista">${L.map(x => `<div class="ac-rand"><b>${esc(x.nume)}<small>${esc(lmCand(x.zile, x.ora))}</small></b><button class="ac-btn2 lg-mic" type="button" data-cb="opreste" data-s="${esc(x.sectie)}" aria-label="Oprește ora pentru ${esc(x.nume)}">Oprește</button></div>`).join('')}</div></details>`; };
function cbDeseneaza(fortat) {
  const el = document.getElementById('cbCorp'), sub = document.getElementById('cbSub'); if (!el) return;
  if (!CBD) { el.innerHTML = '<article class="ac-card"><h2 class="ac-titlu" tabindex="-1">Comenzile nu s-au putut încărca</h2><p class="ac-text">Verifică internetul și încearcă din nou.</p><button class="ac-btn" type="button" data-cb="reia">Încearcă din nou</button></article>'; return; }
  // Cât omul scrie, reîmprospătarea nu îi mută câmpul de sub deget.
  if (!fortat && el.contains(document.activeElement) && document.activeElement.matches('input, select, textarea')) return;
  const P = cbPasi(CBD, cbNumeSectii()).filter(p => !CB_OPT.has(p.id)), v = cbVerdict(CBD, P), prim = P.find(p => !p.asteapta);
  sub.textContent = el.dataset.v ? 'Evenimente și comenzi, 30 de zile' : CBD.veche ? `Fără legătură. Datele sunt de la ${CBD.ora}.` : v.sub;
  const h = el.dataset.c ? cbComandaHtml(el.dataset.c, P) : el.dataset.v ? cbCalendarHtml() : `${prim ? cbCard(prim) : `<article class="ac-card"><h2 class="ac-titlu" tabindex="-1">${v.titlu}</h2></article>`}
    ${cbGrup('Urmează', P.filter(p => p !== prim).map(p => p.comanda ? `<a class="ac-rand" href="#/b2b?c=${p.comanda.id}"><b>${esc(p.titlu)}<small>${esc(p.cap)}</small></b></a>` : `<div class="ac-rand"><b>${esc(p.titlu)}<small>${esc([p.cap, /^aproba_/.test(p.fel) ? p.text : ''].filter(Boolean).join(' · '))}</small></b></div>`).join(''))}
    ${cbZile(CBD).map(z => cbGrup(z.titlu, z.comenzi.map(cbRandComanda).join(''))).join('')}
    <div class="ac-lista cb-jos"><a class="ac-rand" href="#/comenzi"><b>Scrie o comandă nouă</b></a><a class="ac-rand" href="#/b2b?v=calendar"><b>Calendarul evenimentelor</b></a>${CBD.drept !== 'gm' && lmVede() ? '<a class="ac-rand" href="#/limita-b2b"><b>Propune ora-limită a unei secții</b></a>' : ''}</div>${cbLimiteHtml()}${(CBD.fara_avans || []).length ? `<details class="ac-detalii"><summary>Clienți fără avans (${CBD.fara_avans.length})</summary><div class="ac-lista">${CBD.fara_avans.map(x => `<div class="ac-rand"><b>${esc(x.client)}<small>${esc(`scris de ${x.de}, ${cbZiLunga(x.la)}`)}</small></b></div>`).join('')}</div></details>` : ''}${cbSarcinaNoua()}`;
  if (el.dataset.html !== h) { const desc = el.querySelector('.cb-apoi[open]'); el.innerHTML = h; el.dataset.html = h; if (desc && el.querySelector('.cb-apoi')) el.querySelector('.cb-apoi').open = true; }
}
// ----- Salvarea: pasul pleacă de pe ecran la atingere; dacă nu s-a salvat, se întoarce cu motivul și cu ce era scris -----
async function cbTrimite(id, lucru, gata) {
  if (CB_OPT.has(id)) return; vibreaza();
  const uid = SB_USER_ID, card = document.querySelector('#cbCorp .ac-card'); CB_VER++; CB_OPT.add(id); CB_ESEC.delete(id);
  const cererea = cuTimp(lucru()).then(r => { if (r && r.error) throw r.error; }).then(() => null, e => e);
  await new Promise(g => setTimeout(g, bravo(card))); if (document.activeElement && document.activeElement.closest('#cbCorp')) document.activeElement.blur(); cbDeseneaza(true);
  const er = await cererea; if (uid !== SB_USER_ID) return; CB_VER++;
  if (er) { console.error('Comenzile B2B, salvare:', er); CB_OPT.delete(id); CB_ESEC.set(id, textEroare(er)); vibreaza([40, 60, 40]); toast(textEroare(er), true); cbDeseneaza(true); if (!faraSemnal(er)) cbIncarca(); return; }
  delete CB_SCRIS[id]; const v = document.getElementById('cbVoce'); if (v) v.textContent = gata; toast(gata);
  await cbIncarca(); CB_OPT.delete(id); cbDeseneaza();
}
const cbGresit = (f, n, t) => { toast(t, true); const i = f.elements[n]; if (i && i.focus) { i.setAttribute('aria-invalid', 'true'); i.focus(); } };
function cbApasa(p, f) {
  const v = Object.fromEntries(new FormData(f)), c = p.comanda, r = (n, a) => () => SB.rpc(n, a);
  if (p.fel === 'sarcina') return cbTrimite(p.id, r('sarcina_gata', { p_id: p.sarcina.id }), 'Făcut. Cine ți-a dat sarcina a aflat.');
  if (p.fel === 'aproba_pret') return cbTrimite(p.id, r('cmd_pret_decide', { p_id: p.pret.id, p_da: true }), 'Preț aprobat.');
  if (p.fel === 'aproba_limita') return cbTrimite(p.id, r('cmd_limita_decide', { p_id: p.limita.propunere.id, p_da: true }), 'Ora e aprobată.');
  if (p.fel === 'cere_tarziu') return cbTrimite(p.id, r('cmd_cere_tarziu', { p_id: c.id }), 'Producția a primit întrebarea.');
  if (p.fel === 'spune_conditii') { if (!v.contract || !v.program) return toast(v.contract ? 'Spune dacă are program zilnic.' : 'Spune dacă are contract.', true); const da = v.contract === 'da' && v.program === 'da';
    return cbTrimite(p.id, r('cmd_client_conditii_scrie', { p_client: c.client_id, p_contract: v.contract === 'da', p_program: v.program === 'da' }), da ? 'Notat. Clientul nu plătește avans.' : 'Notat. Clientul plătește avans.'); }
  if (p.fel === 'suna_clientul' || p.fel === 'intreaba_cum_a_fost') {
    if (!v.multumit) return toast('Alege ce a spus clientul.', true); if (v.multumit === 'nu' && (v.nota || '').trim().length < 3) return cbGresit(f, 'nota', 'Scrie pe scurt ce nu a fost bine.');
    return cbTrimite(p.id, r('cmd_urmarire_pune', { p_comanda: c.id, p_multumit: v.multumit === 'da', p_nota: v.nota || '' }), v.multumit === 'da' ? 'Notat.' : 'Notat. Conducerea a fost anunțată.'); }
  if (p.fel === 'completeaza') { const l = cbLipsuri(c, v)[0]; if (l) return cbGresit(f, l, `Mai lipsește: ${CB_LIPSA[l].toLowerCase()}.`); return cbTrimite(p.id, r('cmd_completeaza', { p_id: c.id, p: v }), 'Comanda e completă.'); }
  if (p.fel === 'cere_pret') { const pret = cbPret(v.pret), cota = cbPret(v.cota); if (!pret) return cbGresit(f, 'pret', 'Scrie prețul fără TVA, de exemplu 7,50.'); if (cota === null || cota > 30) return cbGresit(f, 'cota', 'Scrie cota de TVA, în procente.'); if (c.client_id && !v.cui) return toast('Alege pentru cine e prețul.', true);
    return cbTrimite(p.id, r('cmd_pret_propune', { p_produs: p.produs.produs_id, p_client: v.cui === 'client' ? c.client_id : null, p_unitate: p.produs.unitate, p_pret: pret, p_cota: cota, p_de_la: CBD.azi, p_motiv: v.motiv || '' }), 'Prețul a plecat la conducere.'); }
  if (p.fel === 'confirma_clientul') { const A = c.avans || {}, x = A.ok ? { suma: null } : cbAvans(v.avans, A);
    if (!A.ok && !x.suma) return cbGresit(f, 'avans', 'Scrie avansul primit, în lei.'); if (x.mic) return cbGresit(f, 'avans', `Avansul minim este ${cbLei(A.lipsa)}.`);
    return cbTrimite(p.id, r('cmd_client_confirmat', { p_id: c.id, p_amprenta: c.amprenta, p_avans: x.suma }), 'Comanda e confirmată.'); }
}
document.addEventListener('submit', e => {
  const f = e.target.closest('#cbCorp [data-cb-form]'); if (!f) return; e.preventDefault();
  if (!CBD) { toast('Pagina se încarcă. Apasă din nou.', true); return; }
  if (f.dataset.cbForm === 'noua') { const v = Object.fromEntries(new FormData(f)); if ((v.titlu || '').trim().length < 3) return cbGresit(f, 'titlu', 'Scrie ce e de făcut.'); if (!v.termen) return cbGresit(f, 'termen', 'Alege până când.');
    const p = { titlu: v.titlu, termen: v.termen, pentru: v.pentru || CBD.oameni[0].id }; CB_SCRIS.noua = v; return cbTrimite('noua', () => SB.rpc('sarcina_da', { p }), 'Sarcina a plecat.'); }
  if (f.dataset.cbForm) { const k = f.dataset.cbForm, contract = f.elements.contract.checked, program = f.elements.program.checked;
    return cbTrimite(k, () => SB.rpc('cmd_client_conditii_scrie', { p_client: +k.split(':')[1], p_contract: contract, p_program: program }), contract && program ? 'Salvat. Clientul nu mai plătește avans.' : 'Salvat. Clientul plătește avans.'); }
  const id = f.closest('[data-cb-pas]').dataset.cbPas, p = cbPasi(CBD, cbNumeSectii()).find(x => x.id === id); if (p) cbApasa(p, f); else cbIncarca();
});
// Ce scrie omul rămâne, și după o reîncărcare a listei.
document.addEventListener('input', e => { const f = e.target.closest('#cbCorp [data-cb-form]'); if (!f || !e.target.name) return; const k = f.dataset.cbForm || f.closest('[data-cb-pas]').dataset.cbPas; (CB_SCRIS[k] = CB_SCRIS[k] || {})[e.target.name] = e.target.type === 'checkbox' ? e.target.checked : e.target.value; e.target.removeAttribute('aria-invalid'); });
document.addEventListener('click', async e => {
  const b = e.target.closest('#cbCorp [data-cb]'); if (!b) return;
  if (b.dataset.cb === 'reia') return cbIncarca();
  if (!CBD) { toast('Pagina se încarcă. Apasă din nou.', true); return; }
  if (b.dataset.cb === 'copiaza') { const t = document.getElementById('cbMesaj'); try { await navigator.clipboard.writeText(t.textContent); toast('Mesaj copiat.'); } catch (x) { getSelection().selectAllChildren(t); toast('Mesajul e selectat. Copiază-l de aici.'); } return; }
  if (b.dataset.cb === 'avans') return cbTrimite('avans:' + b.dataset.id, () => SB.rpc('cmd_avans_scoate', { p_id: +b.dataset.id }), 'Avansul a fost scos. Comanda nu mai e confirmată.');
  if (b.dataset.cb === 'nu') { const id = b.closest('[data-cb-pas]').dataset.cbPas, p = cbPasi(CBD).find(x => x.id === id); if (p) cbTrimite(p.id, () => p.limita ? SB.rpc('cmd_limita_decide', { p_id: p.limita.propunere.id, p_da: false }) : SB.rpc('cmd_pret_decide', { p_id: p.pret.id, p_da: false }), p.limita ? 'Oră respinsă. Secția a fost anunțată.' : 'Preț respins. B2B a fost anunțat.'); }
  if (b.dataset.cb === 'opreste') return cbTrimite('opreste:' + b.dataset.s, () => SB.rpc('cmd_limita_opreste', { p_sectie: b.dataset.s }), 'Ora e oprită. Secția a fost anunțată.');
});
document.addEventListener('visibilitychange', () => { if (!document.hidden && document.getElementById('cbCorp')) cbIncarca(); });
