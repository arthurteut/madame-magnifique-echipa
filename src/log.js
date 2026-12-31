// ---------- Șoferii și marfa pe drum: ridicare, predare, confirmarea magazinului, diferențe, mașina ----------
// Un Done pleacă pe loc; fără semnal rămâne pe telefon, cu ora apăsării și cu o cheie, și se trimite singur o singură dată. Ordinea și regulile: src/log-motor.js.
let LG = null, LG_AM = false, LG_COADA = [], LG_TRIMITE = false, LG_T = 0, LG_OM = null, MF = null;
const lgVerifica = async () => { LG_AM = false; LG_AM = await SB.rpc('log_diferente_deschise').then(r => !r.error || !cdLipsaMigrare(r.error), () => true); if (areRol('LOG')) lgCiteste(); };
const lgVede = () => LG_AM && eSimpluLog();                                                // fără migrarea 0075, șoferul rămâne pe lista de până acum
const mfVede = () => LG_AM && !!ME && !areRol('LOG') && locatiiOperative().length > 0, mfMeniu = a => mfVede() ? [['Marfa', '#/marfa', a === 'marfa']] : [];
const lgCheie = () => crypto.randomUUID ? crypto.randomUUID() : '10000000-1000-4000-8000-100000000000'.replace(/[018]/g, c => (+c ^ crypto.getRandomValues(new Uint8Array(1))[0] & 15 >> +c / 4).toString(16));
// ----- Coada de pe telefon -----
const lgLoc = () => 'mm-log-' + SB_USER_ID;
function lgCiteste() { LG_OM = SB_USER_ID; try { LG_COADA = JSON.parse(localStorage.getItem(lgLoc()) || '[]'); } catch (e) { LG_COADA = []; } if (LG_COADA.length) lgTrimite(); }
function lgScrie() { try { if (LG_COADA.length) localStorage.setItem(lgLoc(), JSON.stringify(LG_COADA)); else localStorage.removeItem(lgLoc()); return true; } catch (e) { console.warn('Coada șoferului:', e); return false; } }
function lgPune(a) {
  if (LG_OM !== SB_USER_ID) lgCiteste();
  LG_COADA.push({ cheie: lgCheie(), la: new Date().toISOString(), ...a }); vibreaza(); LG.ales = null; LG.eroare = ''; const t = document.getElementById('toast'); if (t) t.hidden = true;
  if (!lgScrie()) toast('Telefonul nu mai are loc. Ține pagina deschisă până se trimite.', true);
  lgDeseneaza(true); lgTrimite();
}
const lgBlob = u => new Blob([Uint8Array.from(atob(u.split(',')[1]), c => c.charCodeAt(0))], { type: 'image/jpeg' });
async function lgPoza(a) {
  if (!a.poza || a.cale) return; const cump = a.fel === 'cumpar', cale = cump ? `${SB_USER_ID}/${a.cheie}.jpg` : `${ziLocala()}/${a.livrare || 'masina'}-${a.cheie}.jpg`, { error } = await SB.storage.from(cump ? 'documente' : 'livrari').upload(cale, lgBlob(a.poza), { contentType: 'image/jpeg' });
  if (error && !/exists|duplicate/i.test(error.message || '')) throw error; a.cale = cale; a.poza = ''; lgScrie();
}
async function lgPleaca(a) {
  await lgPoza(a); const k = { p_cheie: a.cheie, p_la: a.la }, poza = a.cale || '';
  if (a.fel === 'ridic') return clCheama('log_ridic', { p_de: a.de, p_livrari: a.livrari, p_bonuri: a.bonuri, ...k });
  if (a.fel === 'predau') return clCheama('log_predau', { p_livrare: a.livrare, p: { ...a.p, poza }, ...k });
  if (a.fel === 'diferenta') return clCheama('log_diferenta', { p_livrare: a.livrare, p: { ...a.p, poza }, ...k });
  if (a.fel === 'cumpar') { for (const l of a.linii) await clCheama('cumparat', { p_linie: l.linie, p_cantitate: l.cantitate, p_document: null, p_la: a.la, p_poza: poza }); return; }      // repetarea aceleiași linii nu schimbă nimic
  if (a.fel === 'masina') { const { ce, ...p } = a.p; return clCheama('log_masina', { p_fel: ce, p: { ...p, poza }, ...k }); }
  return clCheama('liv_stare', { p_id: a.livrare, p_stare: a.fel === 'reiau' ? 'de_facut' : 'problema', p: a.fel === 'reiau' ? {} : { problema: a.text } });
}
async function lgTrimite() {
  if (LG_TRIMITE || !LG_COADA.length || LG_OM !== SB_USER_ID) return; LG_TRIMITE = true; const om = LG_OM; let mers = false;
  try {
    while (LG_COADA.length && om === SB_USER_ID) {
      const a = LG_COADA[0];
      try { if (!navigator.onLine) throw new Error('network'); const r = await cuTimp(lgPleaca(a), 30000); if (om !== SB_USER_ID) return; if (LG && LG.d) LG.d = lgAplica(LG.d, [a]); LG_COADA.shift(); mers = true;      // până vine lista nouă, ce s-a trimis rămâne făcut
        if (r && r.stare === 'scrisa_deja') toast(`Era deja scrisă de ${r.de}: ${String(r.cantitate).replace('.', ',')} ${r.unitate}.`); }
      catch (e) {
        if (om !== SB_USER_ID) return; if (lgSemnal(e) || !navigator.onLine) break;
        console.error('Livrare:', e); const inainte = LG_COADA.length; LG_COADA = lgDupaRefuz(LG_COADA, a); mers = true; vibreaza([40, 60, 40]);
        const text = `${e.message || 'Încă nu s-a salvat.'}${inainte - LG_COADA.length > 1 ? ' Verifică din nou oprirea.' : ''}`; if (LG) LG.eroare = text; toast(text, true);
      }
      lgScrie();
    }
  } finally { LG_TRIMITE = false; }
  if (om !== SB_USER_ID) return; lgDeseneaza(); if (mers) lgIncarca(); if (LG_COADA.length) { clearTimeout(lgTrimite.h); lgTrimite.h = setTimeout(lgTrimite, 15000); }
}
addEventListener('online', () => { lgTrimite(); }); addEventListener('offline', () => lgNet());
document.addEventListener('visibilitychange', () => { if (!document.hidden && ME) { lgTrimite(); if (document.getElementById('lg')) lgIncarca(); if (document.getElementById('mf')) mfIncarca(); } });

// ----- Ecranul șoferului -----
function viewLog() {
  if (!LG || LG.om !== SB_USER_ID) LG = { om: SB_USER_ID, d: null, ales: null, eroare: '', html: '', mesaje: 0 }; LG.html = ''; if (LG_OM !== SB_USER_ID) lgCiteste();
  setTimeout(() => { if (LG && LG.d) lgDeseneaza(); lgIncarca(); }, 0);
  return `<div id="lg">${acBanda(numeScurt(), '<p class="ac-prog-t"><span id="lgFacute"></span><small class="salv" id="lgSalv" hidden>Se salvează</small></p><p class="ac-stare ac-atent" id="lgNet" role="status" hidden></p>', 'p', true)}<section class="ac"><div class="ac-bloc"><div id="lgCorp"><p class="ac-text lg-asteapta">Se încarcă…</p></div><div id="lgRand"></div></div></section></div>`;
}
async function lgIncarca() {
  clearTimeout(LG_T); if (!document.getElementById('lg')) return; const om = SB_USER_ID, inainte = LG_COADA.map(a => a.cheie).join();
  try { const [d, m] = await Promise.all([cuTimp(clCheama('log_ecran', {})), SB.rpc('mesaje_de_facut').then(r => r.error ? 0 : r.data.mie.length, () => 0)]); if (om !== SB_USER_ID || !LG) return; LG.mesaje = m;
    if (inainte === LG_COADA.map(a => a.cheie).join()) { LG.d = d; LG.veche = false; } }      // altfel lista e mai veche decât ultima apăsare
  catch (e) { console.warn('Livrările:', e.message || e); if (om !== SB_USER_ID || !LG) return; LG.veche = true; if (!LG.d) { const c = document.getElementById('lgCorp'); if (c) c.innerHTML = `<article class="ac-card"><h1 class="ac-titlu" tabindex="-1">Livrările nu s-au încărcat</h1><p class="ac-text">${esc(faraSemnal(e) ? 'Telefonul nu are semnal acum.' : e.message)}</p><button class="ac-btn" type="button" data-lg="reia">Încearcă din nou</button></article>`; } }
  lgDeseneaza(); LG_T = setTimeout(lgIncarca, 60000);
}
function lgNet() {
  const n = document.getElementById('lgNet'), s = document.getElementById('lgSalv'); if (!n) return; const fara = !navigator.onLine || (LG && LG.veche && LG_COADA.length), k = LG_COADA.length;
  s.hidden = fara || !k; n.hidden = !fara; n.textContent = !fara ? '' : k ? `Fără semnal. ${k === 1 ? 'Un Done pleacă' : `${k} apăsări pleacă`} singur${k === 1 ? '' : 'e'} când revine.` : 'Fără semnal. Poți apăsa Done, pleacă singur când revine.';
}
const lgProd = L => L && L.length ? acLista(L.map(x => `<b>${cmdNr(x.cantitate)} ${esc(x.unitate)}</b> ${esc(x.produs)}`)) : '';
const lgTotal = L => L.some(l => l.produse.length) ? `<details class="ac-detalii"><summary>Produsele</summary>${L.filter(l => l.produse.length).map(l => `<p><b>${esc(l.catre)}</b></p><ul>${l.produse.map(x => `<li>${cmdNr(x.cantitate)} ${esc(x.unitate)} ${esc(x.produs)}</li>`).join('')}</ul>`).join('')}</details>` : '';
const lgHarta = a => `<a class="lg-leg" href="https://www.google.com/maps/search/?api=1&query=${enc(a)}" target="_blank" rel="noopener">${esc(a)}</a>`;
const lgLegaturi = l => `<div class="ac-doi"><button class="ac-btn2" type="button" data-lg="dif" data-id="${l.id}">Diferență sau rebut</button><button class="ac-btn2" type="button" data-lg="nu" data-id="${l.id}">Nu pot preda</button></div>`;
const lgPozaHtml = et => `<label class="lg-poza"><input type="file" name="poza" accept="image/*" capture="environment"><span>${et}</span></label>`;
function lgCard(p) {
  const er = LG.eroare ? `<p class="ac-esec" role="alert">${esc(LG.eroare)}</p>` : '', cap = (et, t) => `${et ? `<span class="ac-et">${esc(et)}</span>` : ''}<h1 class="ac-titlu" tabindex="-1">${esc(t)}</h1>${er}`;
  if (p.fel === 'ridic') {
    const g = p.g, unu = g.livrari.length === 1;
    return `<article class="ac-card" data-pas="${esc(p.id)}">${cap(p.ora ? 'Prima oprire la ' + p.ora : '', p.titlu)}<form data-lg-form="ridic" autocomplete="off" novalidate>
      <div class="ac-lista">${g.livrari.map(l => `<div class="lg-ia"><label class="ac-rand"><input type="checkbox" name="ia" value="${l.id}" checked ${unu ? 'hidden' : ''}><b>${esc(l.catre)}<small>${esc([l.bonuri.length ? 'bon ' + l.bonuri.join(', ') : '', l.ora ? 'la ' + l.ora : '', l.gata_la ? 'gata la ' + l.gata_la : ''].filter(Boolean).join(' · '))}</small></b></label></div>`).join('')}</div>
      ${lgTotal(g.livrari)}<button class="ac-btn" type="submit">Done</button></form></article>`;
  }
  if (p.fel === 'cumpar') return `<article class="ac-card" data-pas="${esc(p.id)}">${cap('', p.titlu)}<form data-lg-form="cumpar" autocomplete="off" novalidate><div class="ac-lista">${p.linii.map(l => `<label class="ac-rand"><input type="checkbox" name="ia" value="${l.linie}"><b>${esc(l.nume)}<small>${esc([l.urgent ? 'urgent' : '', dpPentru(l.pentru)].filter(Boolean).join(' · '))}</small></b><span>${cmdNr(l.cantitate)} ${esc(l.unitate)}</span></label>`).join('')}</div><button class="ac-btn" type="submit">Done</button><button class="ac-btn2" type="button" data-lg="negasit">Nu am găsit restul</button></form></article>`;
  const l = p.l; if (p.fel === 'sarcina') return `<article class="ac-card" data-pas="${p.id}">${cap(l.ora ? 'La ' + l.ora : '', p.titlu)}${l.detalii ? `<p class="ac-text">${esc(l.detalii)}</p>` : ''}<button class="ac-btn" type="button" data-lg="predau" data-id="${l.id}">Done</button><button class="ac-btn2" type="button" data-lg="nu" data-id="${l.id}">Nu se poate</button></article>`;
  const bon = 'Bon ' + l.bonuri.join(', '); if (p.fel === 'magazin') return `<article class="ac-card" data-pas="${p.id}">${cap(bon, p.titlu)}${l.detalii ? `<p class="ac-text">${esc(l.detalii)}</p>` : ''}${lgProd(l.produse)}<button class="ac-btn" type="button" data-lg="predau" data-id="${l.id}">Done</button>${lgLegaturi(l)}</article>`;
  return `<article class="ac-card" data-pas="${p.id}">${cap([l.ora ? 'La ' + l.ora : '', bon].filter(Boolean).join(' · '), p.titlu)}${l.adresa ? `<p class="lg-rand">${lgHarta(l.adresa)}</p>` : ''}${l.contact || l.telefon ? `<p class="lg-rand">${esc(l.contact || '')}${l.telefon ? ` <a class="lg-leg" href="tel:${esc(l.telefon.replace(/[^\d+]/g, ''))}">${esc(l.telefon)}</a>` : ''}</p>` : ''}${l.detalii ? `<p class="ac-text">${esc(l.detalii)}</p>` : ''}${lgProd(l.produse)}
    <button class="ac-btn" type="button" data-lg="client" data-id="${l.id}">Done</button>${lgLegaturi(l)}</article>`;
}
const lgScriu = () => { const e = document.activeElement, f = document.querySelector('#lgCorp form'); return !!document.querySelector('.ac-voal') || !!f && (f.contains(e) && /^(INPUT|SELECT)$/.test(e.tagName) && e.type !== 'checkbox' || [...f.elements].some(x => x.type === 'file' ? x.files.length : x.type === 'checkbox' ? x.checked !== x.defaultChecked : x.value !== x.defaultValue && x.tagName === 'INPUT' || x.tagName === 'SELECT' && x.value)); };
function lgDeseneaza(mutat) {
  const box = document.getElementById('lgCorp'); if (!box || !LG || !LG.d) return; lgNet();
  const d = lgAplica(LG.d, LG_COADA), P = lgPasi(d), p = lgCurent(P, LG.ales), gata = d.gata.filter(l => l.stare === 'livrat'), semn = d.masina_semne, luate = (d.cumparaturi || []).filter(l => l.stare === 'cumparat');
  document.getElementById('lgFacute').textContent = gata.length ? `Ai dus ${gata.length}` : ''; acAprinde(gata.length ? gata.length / (gata.length + P.length) * 100 : 0);
  const rand = (x, sub, ce) => `<button type="button" class="ac-rand" ${ce}><b>${esc(x)}${sub ? `<small>${esc(sub)}</small>` : ''}</b></button>`;
  document.getElementById('lgRand').innerHTML = P.filter(x => x !== p).map(x => rand(x.titlu, [x.fel === 'cumpar' ? x.linii.map(l => l.nume).join(', ') : '', x.ora ? 'la ' + x.ora : '', x.fel === 'ridic' ? x.g.livrari.map(l => l.catre).join(', ') : ''].filter(Boolean).join(' · '), `data-lg-pas="${esc(x.id)}"`)).join('')
    + (LG.mesaje || PR_ROL === 'sofer' ? `<a class="ac-rand" href="#/acum?lista=1"><b>${LG.mesaje ? (LG.mesaje === 1 ? 'Ai un mesaj' : `Ai ${LG.mesaje} mesaje`) : DP_AM ? 'Cumpărături pentru producție' : 'Lista de cumpărături'}</b></a>` : '')
    + rand('Mașina', semn.length ? semn.map(s => ({ problema: 'problemă', itp: 'ITP', revizie: 'revizie' })[s.fel] + ' anunțat' + (s.fel === 'itp' ? '' : 'ă') + ' la ' + oraLocala(s.la)).join(', ') : '', 'data-lg="masina"')
    + `<a class="ac-rand" href="#/scrie"><b>Scrie un mesaj</b></a>`
    + (luate.length ? `<details class="lg-gata"><summary class="ac-rand"><b>Cumpărate azi</b><span>${luate.length}</span></summary>${luate.map(l => `<div class="ac-rand"><b>${esc(l.nume)}, ${cmdNr(l.cantitate)} ${esc(l.unitate)}</b></div>`).join('')}</details>` : '')
    + (d.gata.length ? `<details class="lg-gata" ${document.querySelector('.lg-gata[open]') ? 'open' : ''}><summary class="ac-rand"><b>Făcute azi</b><span>${gata.length}</span></summary>${d.gata.map(l => `<div class="ac-rand"><b>${esc(l.catre)}<small>${oraLocala(l.facut_la)} · ${esc(lgStareGata(l))}</small></b>${l.stare === 'problema' ? `<button class="ac-btn2 lg-mic" type="button" data-lg="reiau" data-id="${l.id}">Reiau</button>` : l.fel === 'sarcina' ? '' : `<button class="ac-btn2 lg-mic" type="button" data-lg="dif" data-id="${l.id}">Diferență</button>`}</div>`).join('')}</details>` : '')
    + (eIOS() || /android/i.test(navigator.userAgent) ? pushCard() : '');
  const html = p ? lgCard(p) : `<article class="ac-card"><h1 class="ac-titlu" tabindex="-1">${d.gata.length ? 'Ai dus tot' : 'Nimic de dus acum'}</h1>${d.gata.length ? '<p class="ac-multumim">Mulțumim.</p>' : ''}${LG.eroare ? `<p class="ac-esec" role="alert">${esc(LG.eroare)}</p>` : ''}</article>`;
  if (html === LG.html || (!mutat && lgScriu())) return; LG.html = html;
  const pune = () => { if (!box.isConnected || LG.html !== html) return; box.innerHTML = html; if (mutat) { box.firstElementChild.classList.add('ac-intra'); box.querySelector('.ac-titlu').focus({ preventScroll: true }); scrollTo({ top: 0, behavior: 'instant' }); } };
  const stai = mutat ? bravo(box.firstElementChild) : 0; if (stai) { box.firstElementChild.inert = true; setTimeout(pune, stai); } else pune();
}
const lgText = f => new Promise((ok, nu) => { const r = new FileReader(); r.onload = () => ok(r.result); r.onerror = () => nu(new Error('Poza nu s-a putut citi.')); r.readAsDataURL(f); });
const lgIaPoza = async f => f ? lgText(await livMicsoreaza(f)) : '';
const lgGreseala = (f, text, nume) => { toast(text, true); const x = nume && f.elements[nume]; if (x && x.setAttribute) { x.setAttribute('aria-invalid', 'true'); x.focus(); } };
document.addEventListener('submit', e => {
  const f = e.target.closest('[data-lg-form]'); if (!f) return; e.preventDefault(); const p = lgPasi(lgAplica(LG.d, LG_COADA)).find(x => x.id === f.closest('[data-pas]').dataset.pas); if (!p) return lgDeseneaza(true);
  const alese = [...f.querySelectorAll('[name=ia]:checked')].map(x => +x.value); if (!alese.length) return toast(p.fel === 'ridic' ? 'Alege ce iei.' : 'Bifează ce ai cumpărat.', true);
  return p.fel === 'ridic' ? lgRidic(p, alese) : lgCumpar(p, alese);
});
// ----- Ce cere mai mult de o apăsare: aceeași foaie ca la depozit (drIncepe), câte un lucru pe ecran. La sfârșit apăsarea intră în coadă, deci merge și fără semnal -----
async function lgGata(s, fa) { const b = s.f.form.querySelector('[type=submit]'); if (b.disabled) return false; b.disabled = true; try { const poza = await lgIaPoza(s.poza); s.f.inchide(); fa(poza); return true; } catch (e) { toast(e.message || 'Poza nu s-a putut pregăti.', true); b.disabled = false; return false; } }
const lgPozaPas = (et = 'Fă o poză') => lgPozaHtml(DR.poza ? 'Fă altă poză' : et), LG_UNDE = 'Livrări';
function lgRidic(p, alese) {
  const g = p.g, A = lgRidicPasi(g, alese), l = q => g.livrari.find(x => 'b-' + x.id === q); if (!A.length) return lgPune({ fel: 'ridic', de: g.de_id, livrari: alese, bonuri: [] });
  drIncepe({ ...drFara, titlu: p.titlu, unde: LG_UNDE, cheie: drCheie('ridic', p.id), azi: true, v0: { q: {} }, pasi: () => A, intreb: q => q === 'loc' ? ['De unde iei marfa?', ''] : ['Bonul pentru ' + l(q).catre, 'Numărul de pe bonul de transfer.'],
    camp: (q, v) => q === 'loc' ? drSelect('loc', locatiiOperative().map(s => [s.id, numeLoc(s.id)]), v.loc) : drUn('bon', v.q[q], 'inputmode="numeric" enterkeyhint="done" maxlength="24"'), citeste: (x, v, q) => { if (q === 'loc') v.loc = x.value; else v.q[q] = x.value.trim(); }, lipsa: (q, v) => lgRidicLipsa(q, v, g, alese),
    trimite: s => lgGata(s, () => lgPune({ fel: 'ridic', de: g.de_id || s.v.loc, livrari: alese, bonuri: lgBonuri(g, alese, lgNumere(s.v)) })) });
}
function lgCumpar(p, alese) {
  const L = p.linii.filter(l => alese.includes(l.linie)), l = q => L.find(x => 'q-' + x.linie === q);
  drIncepe({ titlu: p.titlu, unde: LG_UNDE, cheie: drCheie('cumpar', p.id), azi: true, v0: { q: Object.fromEntries(L.map(x => [x.linie, +x.cantitate])) }, pasi: () => [...L.map(x => 'q-' + x.linie), 'poza'], intreb: q => q === 'poza' ? ['Poza bonului', ''] : ['Cât ai cumpărat: ' + l(q).nume, `Pe listă: ${cmdNr(l(q).cantitate)} ${l(q).unitate}`],
    camp: (q, v) => q === 'poza' ? lgPozaPas('Fotografiază bonul') : drCat(v.q[l(q).linie], l(q).unitate, l(q).nume), citeste: (x, v, q) => { v.q[q.slice(2)] = dpNr(x); }, lipsa: (q, v) => q === 'poza' ? (DR.poza || v.fara ? '' : 'Fotografiază bonul sau apasă „Nu am bonul”.') : lgLipsaCumpar([{ nume: l(q).nume, cantitate: v.q[q.slice(2)] }]),
    leg: q => q === 'poza' ? [['fara', 'Nu am bonul']] : [], fa: (k, v) => v.fara = true, trimite: s => lgGata(s, poza => lgPune({ fel: 'cumpar', linii: L.map(x => ({ linie: x.linie, cantitate: s.v.q[x.linie] })), poza })) });
}
function lgClient(l) {
  drIncepe({ titlu: 'La ' + l.catre, unde: LG_UNDE, cheie: drCheie('client', l.id), azi: true, v0: { primit_de: l.contact || '' }, pasi: lgClientPasi, intreb: q => ({ cine: ['Cine a primit?', ''], poza: ['Poza predării', ''], fara: ['De ce nu se poate face poza?', ''] })[q],
    camp: (q, v) => q === 'cine' ? drUn('primit_de', v.primit_de, 'maxlength="120" enterkeyhint="done"') : q === 'poza' ? lgPozaPas() : drUn('fara_poza', v.fara_poza, 'maxlength="200" enterkeyhint="done"'), citeste: drText, lipsa: (q, v) => lgClientLipsa(q, v, !!DR.poza),
    leg: q => q === 'poza' ? [['fara', 'Nu pot face poză']] : q === 'fara' ? [['cupoza', 'Fac totuși poza']] : [], fa: (k, v) => { v.fara = k === 'fara'; drMergi(v.fara ? 'fara' : 'poza'); return false; },
    trimite: s => lgGata(s, poza => lgPune({ fel: 'predau', livrare: l.id, p: { primit_de: s.v.primit_de, fara_poza: s.v.fara ? s.v.fara_poza : '' }, poza: s.v.fara ? '' : poza })) });
}
document.addEventListener('change', e => { if (!e.target.closest('.lg-poza')) return; const f = e.target.files[0]; const s = e.target.nextElementSibling; s.dataset.et = s.dataset.et || s.textContent; s.textContent = f ? 'Poza e făcută' : s.dataset.et; e.target.parentNode.classList.toggle('are', !!f); });
document.addEventListener('click', async e => {
  const r = e.target.closest('#lg [data-lg-pas]'); if (r) { LG.ales = r.dataset.lgPas; LG.eroare = ''; return lgDeseneaza(true); }
  const b = e.target.closest('#lg [data-lg]'); if (!b || b.disabled) return; const ce = b.dataset.lg, id = +b.dataset.id, l = LG.d && lgLivrari(lgAplica(LG.d, LG_COADA)).find(x => x.id === id);
  if (ce === 'reia') return lgIncarca();
  if (ce === 'masina') return lgMasina();
  if (ce === 'negasit') { const f = b.closest('form'), L = [...f.querySelectorAll('[name=ia]')], rest = L.filter(x => !x.checked), nume = x => x.closest('label').querySelector('b').firstChild.textContent; if (!rest.length) return toast('Toate sunt bifate. Apasă Done.', true); if (rest.length < L.length) return toast('Apasă întâi Done pentru ce ai cumpărat.', true);
    const g = acFoaie('Nu am găsit', `<p class="ac-text">${esc(rest.map(nume).join(', '))}</p><p class="dp-nota">Depozitul află și caută altă cale.</p><button class="ac-btn" type="button">Done</button>`); g.el.querySelector('.ac-btn').addEventListener('click', () => { g.inchide(); lgPune({ fel: 'cumpar', linii: rest.map(x => ({ linie: +x.value, cantitate: 0 })), poza: '' }); }); return; }
  if (!l) return;
  if (ce === 'client') return lgClient(l);
  if (ce === 'predau') return lgPune({ fel: 'predau', livrare: id, p: {} });
  if (ce === 'dif') return lgDiferenta(l, (p, poza) => lgPune({ fel: 'diferenta', livrare: id, p, poza }), true);
  if (ce === 'reiau') return lgPune({ fel: 'reiau', livrare: id, de_id: l.de_id });
  if (ce === 'nu') { const text = await intreaba('Ce nu a mers?', { text: l.catre, loc: 'Biroul află pe loc.', obligatoriu: true, buton: 'Trimite' }); if (text && text.trim().length > 2) lgPune({ fel: 'problema', livrare: id, text: text.trim() }); }
});
// O singură foaie pentru șofer și pentru magazin. Poza o poate atașa numai șoferul.
async function lgDiferenta(l, gata, cuPoza) {
  let cat = []; try { cat = (await cuTimp(cmdCatalog(), 4000)).produse.filter(p => p.activ); } catch (e) {}      // fără semnal rămân produsele opririi
  const P = (l.produse || []).map(p => ({ nume: p.produs, u: lgUnit(p.unitate) })), alt = cat.filter(c => !P.some(p => p.nume === c.nume)).map(p => ({ nume: p.nume, u: lgUnit(p.unitate) })), un = v => ([...P, ...alt].find(x => x.nume === v.produs) || {}).u || 'buc';
  drIncepe({ titlu: 'Diferență sau rebut', unde: l.catre || 'De la ' + (l.de || 'șofer'), cheie: drCheie('dif', l.id), azi: true, v0: { alt: !P.length }, pasi: v => lgDifPasi(v, cuPoza), intreb: p => ({ fel: ['Ce s-a întâmplat?', ''], produs: ['La ce produs?', ''], cat: ['Cât?', ''], motiv: ['Din ce motiv?', ''], poza: ['O poză, dacă ajută', ''] })[p],
    camp: (p, v) => p === 'fel' ? drRadio('fel', [['lipsa', 'Lipsă'], ['in_plus', 'În plus'], ['rebut', 'Rebut']], v.fel) : p === 'produs' ? (v.alt ? drSelect('produs', alt.map(x => [x.nume, x.nume]), v.produs) : drRadio('produs', P.map(x => [x.nume, x.nume]), v.produs, true)) : p === 'cat' ? drCat(v.cantitate, un(v), v.produs) : p === 'motiv' ? drRadio('motiv', [['căzut', 'Căzut'], ['rupt', 'Rupt'], ['stricat', 'Stricat']], v.motiv) : lgPozaPas(),
    citeste: (x, v) => { if (x.name === 'cat') v.cantitate = dpNr(x); else drText(x, v); }, lipsa: (p, v) => lgDifLipsa(p, v, !!DR.poza),
    leg: (p, v) => p === 'poza' ? [['fara', 'Fără poză']] : p === 'produs' && !v.alt && alt.length ? [['alt', 'Alt produs']] : [], fa: (k, v) => { if (k === 'fara') return v.fara = true; v.alt = true; v.produs = ''; drMergi('produs'); return false; },
    trimite: async s => { const b = s.f.form.querySelector('[type=submit]'); if (b.disabled) return false; b.disabled = true; const v = s.v; let ok = false; try { ok = await gata({ fel: v.fel, produs: v.produs, unitate: un(v), cantitate: v.cantitate, motiv: v.fel === 'rebut' ? v.motiv : '' }, cuPoza ? await lgIaPoza(s.poza) : '') !== false; } catch (e) { toast(e.message || 'Poza nu s-a putut pregăti.', true); } if (ok) s.f.inchide(); else b.disabled = false; return ok; } });
}
function lgMasina() {
  const M = (LG.d || {}).masini || [];
  drIncepe({ titlu: 'Mașina', unde: LG_UNDE, cheie: drCheie('masina'), azi: true, v0: {}, pasi: v => lgMasinaPasi(v, M.length), intreb: p => ({ masina: ['Care mașină?', ''], ce: ['Ce are mașina?', ''], stop: ['Poți pleca cu ea?', ''], text: ['Ce se vede sau se aude?', ''], poza: ['O poză, dacă ajută', ''] })[p],
    camp: (p, v) => p === 'masina' ? drRadio('masina', M.map(m => [String(m.id), m.nume]), v.masina, true) : p === 'ce' ? drRadio('ce', [['problema', 'Problemă'], ['itp', 'ITP'], ['revizie', 'Revizie']], v.ce) : p === 'stop' ? drRadio('stop', [['da', 'Da'], ['nu', 'Nu pot pleca']], v.stop, true) : p === 'text' ? drUn('text', v.text, 'maxlength="300" enterkeyhint="done"') : lgPozaPas(),
    citeste: drText, lipsa: (p, v) => lgMasinaLipsa(p, v, !!DR.poza), leg: p => p === 'text' ? [['nimic', 'Nimic de adăugat']] : p === 'poza' ? [['fara', 'Fără poză']] : [], fa: (k, v) => { if (k === 'nimic') { v.text = ''; v.nimic = true; } else v.fara = true; return true; },
    trimite: s => lgGata(s, poza => { const v = s.v, m = M.length > 1 ? v.masina : M[0] ? String(M[0].id) : '', nu = v.stop === 'nu'; lgPune({ fel: 'masina', p: { ce: v.ce, nu_pot_pleca: nu, text: v.text || '', ...(m ? { masina: m } : {}) }, poza: v.ce === 'problema' ? poza : '' }); toast(nu ? 'Conducerea, depozitul și biroul află.' : 'Biroul află.'); }) });
}

// ----- Magazinul, laboratorul și depozitul: ce vine, ce pleacă, ce e de lămurit (#/marfa) -----
function viewMarfa() { setTimeout(mfIncarca, 0); const loc = locCurenta(); return `${acBanda('Marfa', `<p class="ac-unde">${esc(loc ? numeLoc(loc) : '')}</p>`, 'h1')}<div class="ac mf" id="mf" data-loc="${esc(loc)}"><p class="ac-text">Se încarcă…</p></div>`; }
async function mfIncarca() {
  const el = document.getElementById('mf'); if (!el) return; const loc = el.dataset.loc;
  try { const [vin, dif] = await Promise.all([clCheama('log_de_primit', { p_space: loc }).catch(e => { if (e.code === '42501') return null; throw e; }), clCheama('log_diferente_deschise', {})]); MF = { loc, vin, dif }; }
  catch (e) { console.error('Marfa:', e); if (document.getElementById('mf') === el && !(MF && MF.loc === loc)) el.innerHTML = '<div class="ac-card"><p class="ac-text">Lista nu s-a încărcat.</p><button class="ac-btn" type="button" data-mf="reia">Încearcă din nou</button></div>'; return; }
  if (document.getElementById('mf') === el && !document.querySelector('.ac-voal')) mfArata();
}
function mfArata() {
  const el = document.getElementById('mf'), { vin, dif, loc } = MF, p = vin && vin[0];
  const card = !vin ? '<div class="ac-card"><p class="ac-text">Marfa o confirmă oamenii din tură și responsabilul.</p></div>' : !p ? '<div class="ac-card"><h2 class="ac-titlu">Nimic de primit</h2></div>' : `<article class="ac-card"><span class="ac-et">${esc([p.stare === 'livrat' ? 'A ajuns la ' + oraLocala(p.ajuns_la) : 'Pe drum', 'bon ' + p.bonuri.join(', ')].join(' · '))}</span><h2 class="ac-titlu">${esc('De la ' + (p.de || 'șofer'))}</h2>${lgProd(p.produse)}<button class="ac-btn" type="button" data-mf="primesc" data-id="${p.id}">Done</button><button class="ac-btn2" type="button" data-mf="dif" data-id="${p.id}">Diferență sau rebut</button></article>`;
  el.innerHTML = `<div class="ac-bloc">${card}${vin ? vin.slice(1).map(x => `<div class="ac-rand"><b>De la ${esc(x.de || 'șofer')}<small>${x.stare === 'livrat' ? 'a ajuns la ' + oraLocala(x.ajuns_la) : 'pe drum'} · bon ${esc(x.bonuri.join(', '))}</small></b></div>`).join('') : ''}${vin ? '<button type="button" class="ac-rand" data-mf="trimit"><b>Trimit marfă în alt loc</b></button>' : ''}</div>${lgDeschise(dif)}`;
}
const lgDeschise = (dif, masina = []) => dif.length + masina.length ? `<h2 class="ac-et vt-t">De lămurit</h2><div class="ac-lista">${masina.map(m => `<div class="ac-rand"><b>Mașina: ${({ problema: 'problemă', itp: 'ITP', revizie: 'revizie' })[m.fel]}${m.nu_pot_pleca ? ', nu poate pleca' : ''}<small>${esc([m.text, m.de, oraLocala(m.la)].filter(Boolean).join(' · '))}</small></b><button class="ac-btn2 lg-mic" type="button" data-mf="masina" data-id="${m.id}">Done</button></div>`).join('')}${dif.map(d => `<div class="ac-rand"><b>${esc(lgDifText(d))}<small>${esc([(d.de || 'șofer') + ' → ' + d.catre, d.spus_de, oraLocala(d.la)].join(' · '))}</small></b>${d.pot_lamuri ? `<button class="ac-btn2 lg-mic" type="button" data-mf="lamurit" data-id="${d.id}">Lămurit</button>` : ''}</div>`).join('')}</div>` : '';
// Blocul de sus din Livrări, pentru birou; datele șoferului se completează pe comanda clientului.
async function lgBirou(box) { try { const [dif, m] = await Promise.all([clCheama('log_diferente_deschise', {}), clCheama('log_masina_deschise', {})]); const x = box.isConnected && box.querySelector('#lgBirou'); if (x) x.innerHTML = lgDeschise(dif, m); } catch (e) { console.warn('De lămurit:', e.message || e); } }
const mfReia = () => document.getElementById('mf') ? mfIncarca() : lgBirou(document.getElementById('livBody'));
const MF_CHEI = {};      // aceeași apăsare reluată păstrează cheia, ca să nu se scrie de două ori
async function mfSalveaza(b, k, fa, text) {
  if (b.disabled) return false; b.disabled = true; vibreaza(); const cheie = MF_CHEI[k] = MF_CHEI[k] || { p_cheie: lgCheie(), p_la: new Date().toISOString() };
  try { const r = await cuTimp(fa(cheie)); delete MF_CHEI[k]; toast(r && r.stare === 'scrisa_deja' ? `Era deja scrisă de ${r.de}.` : text); if (AC) AC.scris = Date.now(); await mfReia(); return true; }
  catch (e) { console.error('Marfa:', e); if (!faraSemnal(e)) delete MF_CHEI[k]; toast(textEroare(e), true); b.disabled = false; return false; }
}
document.addEventListener('click', async e => {
  const b = e.target.closest('[data-mf]'); if (!b || b.disabled) return; const ce = b.dataset.mf, id = +b.dataset.id;
  if (ce === 'reia') return mfIncarca();
  if (ce === 'primesc') return mfSalveaza(b, 'p' + id, k => clCheama('log_primesc', { p_livrare: id, ...k }), 'Primit. Șoferul vede.');
  if (ce === 'dif') { const x = MF.vin.find(v => v.id === id); return lgDiferenta(x, p => mfSalveaza({}, 'd' + id + p.fel + p.produs, k => clCheama('log_diferenta', { p_livrare: id, p, ...k }), 'Scris. Află și cine a trimis marfa.')); }
  if (ce === 'masina') return mfSalveaza(b, 'm' + id, () => clCheama('log_masina_gata', { p_id: id }), 'Rezolvat. Șoferul află.');
  if (ce === 'lamurit') { const t = await intreaba('Cum s-a rezolvat?', { obligatoriu: true, buton: 'Done' }); if (t) mfSalveaza(b, 'l' + id, () => clCheama('log_lamurit', { p_id: id, p_cum: t }), 'Lămurit.'); return; }
  if (ce === 'sofer') return lgPentruSofer(id);
  if (ce !== 'trimit') return;
  const L = locatiiOperative().filter(s => s.id !== MF.loc);
  drIncepe({ ...drFara, titlu: 'Trimit marfă', unde: numeLoc(MF.loc), cheie: drCheie('trimit', MF.loc), azi: true, v0: {}, pasi: () => ['catre', 'bon'], intreb: p => p === 'catre' ? ['Unde merge marfa?', ''] : ['Numărul bonului de transfer', 'Fără bon nu pleacă nimic.'], camp: (p, v) => p === 'catre' ? drRadio('catre', L.map(s => [s.id, numeLoc(s.id)]), v.catre, true) : drUn('bon', v.bon, 'inputmode="numeric" enterkeyhint="done" maxlength="24"'),
    citeste: drText, lipsa: (p, v) => p === 'catre' ? (L.some(s => s.id === v.catre) ? '' : 'Alege unde merge marfa.') : lgBonBun(v.bon) ? '' : 'Scrie numărul bonului. Fără bon nu pleacă nimic.',
    trimite: async s => { const bon = lgBon(s.v.bon), c = s.v.catre, ok = await mfSalveaza(s.f.form.querySelector('[type=submit]'), 't' + bon + c, k => clCheama('log_transfer', { p_de: MF.loc, p_catre: c, p_bon: bon, ...k }), 'Șoferii au primit anunțul.'); if (ok) s.f.inchide(); return ok; } });
});
async function lgPentruSofer(id) {
  let v; try { v = ((await clCheama('log_livrare_date', { p_livrare: id })) || [])[0] || {}; } catch (e) { return toast(textEroare(e), true); }
  const f = acFoaie('Pentru șofer', `<form class="lg-foaie" autocomplete="off"><label class="lg-camp">Cine primește<input class="field" name="contact" maxlength="120" value="${esc(v.contact || '')}"></label><label class="lg-camp">Ce trebuie să știe<input class="field" name="text" maxlength="300" value="${esc(v.pentru_sofer || '')}"></label><button class="ac-btn" type="submit">Done</button></form>`), form = f.el.querySelector('form');
  form.addEventListener('submit', async e => { e.preventDefault(); if (await mfSalveaza(form.querySelector('[type=submit]'), 's' + id, () => clCheama('log_pentru_sofer', { p_livrare: id, p_contact: form.elements.contact.value, p_text: form.elements.text.value }), 'Șoferul vede la oprirea lui.')) f.inchide(); });
}
