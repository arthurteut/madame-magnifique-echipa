// ---------- Notele zilei și Academia, la conducere (migrările 0086 și 0087) ----------
// Pe „Acum”: câte o notă necitită, cu „Am citit”, și un rând cu Academia de azi. Fără notificare. Dacă baza nu are migrarea, nu apare nimic.
let NT_T = 0;   // al doilea clic dintr-un dublu-clic nu trece peste nota următoare
let NT = { uid: null, L: null }, AZ = { uid: null, d: null };
const ntCheie = x => x.space_id + '|' + x.zi, ntCate = n => n === 1 ? 'Încă o notă necitită' : `Încă ${n}${n > 19 ? ' de' : ''} note necitite`;
const ntAcum = () => gmVede() ? '<div id="ntAcum"></div><div id="azAcum"></div>' : '';
async function ntIncarcaAcum() {
  if (!gmVede()) return; const uid = SB_USER_ID, un = f => SB.rpc(f).then(r => { if (r.error && uid === SB_USER_ID && !cdLipsaMigrare(r.error)) console.warn(f + ':', r.error); return r.error ? null : r.data; }, () => null);
  const [n, a] = await Promise.all([un('note_conducere'), un('academie_conducere')]); if (uid !== SB_USER_ID) return;
  if (n) NT = { uid, L: n }; if (a) AZ = { uid, d: a }; ntDeseneaza();
}
const ntCap = x => `${x.loc}, ${ziUman(x.zi)}`;
function ntDeseneaza() {
  const el = document.getElementById('ntAcum'), az = document.getElementById('azAcum'), L = NT.uid === SB_USER_ID && NT.L || [], x = L[0];
  if (el) el.innerHTML = x ? `<article class="ac-card nt-card" data-nt="${esc(ntCheie(x))}"><span class="ac-et">Nota zilei</span><h2 class="ac-titlu">${esc(ntCap(x))}</h2><p class="ac-text nt-text">${esc(x.text)}</p>${x.eroare ? '<div class="ac-stare ac-atent" role="alert">Încă nu s-a salvat. Apasă din nou.</div>' : ''}<button class="ac-btn" type="button" data-nt-citit>Am citit</button></article>
    ${L.length > 1 ? `<a class="ac-btn2" href="#/note">${ntCate(L.length - 1)}</a>` : ''}` : '';
  if (az) { const d = AZ.uid === SB_USER_ID && AZ.d; az.innerHTML = d ? `<div class="ac-lista"><a class="ac-rand" href="#/academia-azi"><b>Academia azi<small>${esc(azRezumat(d))}</small></b></a></div>` : ''; }
}
function azRezumat(d) {
  const L = d.oameni.filter(o => o.zi === d.azi), n = f => L.reduce((s, o) => s + f(o), 0), t = n(o => o.terminate.length), q = n(o => o.teste.length); if (!L.length) return 'nu a intrat nimeni';
  return [`${L.length} ${L.length === 1 ? 'om' : 'oameni'}`, t ? `${t} ${t === 1 ? 'lecție terminată' : 'lecții terminate'}` : '', q ? `${q} ${q === 1 ? 'test' : 'teste'}` : ''].filter(Boolean).join(', ');
}
async function ntCitita(x) {   // dispare pe loc; la eroare se întoarce, cu motivul
  const uid = SB_USER_ID; NT.L = NT.L.filter(y => y !== x); x.eroare = false; ntDeseneaza();
  const r = await SB.rpc('nota_citita', { p_space: x.space_id, p_zi: x.zi, p_la: x.la }).then(y => y, e => ({ error: e })); if (uid !== SB_USER_ID) return !r.error;
  if (r.error) { console.error('Nota:', r.error); x.eroare = true; if (!NT.L.includes(x)) NT.L.unshift(x); ntDeseneaza(); if (!document.getElementById('ntAcum') && !document.getElementById('ntLista')) toast('O notă nu s-a salvat ca citită. O găsești din nou pe „Acum”.', true); return false; }
  if (r.data === false) ntIncarcaAcum();   // nota s-a schimbat între timp: vine cu textul nou
  return true;
}
function viewNote() {
  setTimeout(async () => {
    const uid = SB_USER_ID, r = await SB.rpc('note_conducere', { p_toate: true }).then(x => x, e => ({ error: e })), box = document.getElementById('ntLista'); if (!box || uid !== SB_USER_ID) return;
    if (r.error) { console.error('Notele:', r.error); box.innerHTML = '<p class="gs-gol">Notele nu s-au putut încărca. Reîncarcă pagina.</p>'; return; }
    const L = r.data, pune = () => { box.innerHTML = L.length ? L.map((x, k) => `<article class="gs-card nt-rand${x.citita ? '' : ' nou'}"><h2>${esc(ntCap(x))}</h2><p class="nt-text">${esc(x.text)}</p><p class="gs-nota">${esc(x.de || 'fără nume')}, la ${oraLocala(x.la)}</p>${x.citita ? '' : `<button class="ac-btn" type="button" data-nt-k="${k}">Am citit</button>`}</article>`).join('') : '<div class="gs-card"><p class="gs-gol">Nicio notă încă.</p></div>'; }; pune();
    box.onclick = async e => { const b = e.target.closest('[data-nt-k]'); if (!b) return; const x = L[+b.dataset.ntK]; x.citita = true; pune(); const s = await SB.rpc('nota_citita', { p_space: x.space_id, p_zi: x.zi, p_la: x.la }).then(y => y, er => ({ error: er })); if (s.error) { x.citita = false; if (box.isConnected) pune(); toast('Încă nu s-a salvat. Apasă din nou.', true); } else if (s.data === false && box.isConnected) route(); };
  }, 0);
  return `<section class="band tura-band"><div class="wrap lat"><h1>Notele zilei</h1></div></section><section class="block"><div class="wrap tura lat"><div id="ntLista" class="ot gs"><p class="muted">Se încarcă…</p></div></div></section>`;
}
// ----- Academia, ultimele 7 zile -----
function viewAcademiaAzi() {
  setTimeout(async () => {
    const uid = SB_USER_ID, r = await SB.rpc('academie_conducere').then(x => x, e => ({ error: e })), box = document.getElementById('azLista'); if (!box || uid !== SB_USER_ID) return;
    if (r.error) { console.error('Academia:', r.error); box.innerHTML = '<p class="gs-gol">Academia nu s-a putut încărca. Reîncarcă pagina.</p>'; return; }
    box.innerHTML = azHtml(r.data);
  }, 0);
  return `<section class="band tura-band"><div class="wrap lat"><h1>Academia, ultimele 7 zile</h1></div></section><section class="block"><div class="wrap tura lat"><div id="azLista" class="ot gs"><p class="muted">Se încarcă…</p></div></div></section>`;
}
function azHtml(d) {
  const zile = Array.from({ length: 7 }, (_, k) => plusZile(d.azi, -k)), lista = (et, L) => L.length ? `<p><small>${et}</small> ${L.map(esc).join(', ')}</p>` : '';
  return zile.filter(z => z >= d.din || d.oameni.some(o => o.zi === z)).map(z => { const L = d.oameni.filter(o => o.zi === z);
    return `<section class="gs-card az-zi"><h2>${z === d.azi ? 'Azi' : z === plusZile(d.azi, -1) ? 'Ieri' : esc(ziUman(z))}</h2>${L.length ? L.map(o => `<div class="az-om"><b>${esc(o.nume)}</b>${o.intrat ? `<span>prima intrare la ${oraLocala(o.intrat)}</span>` : ''}
      ${lista('Lecții terminate:', o.terminate.map(x => x.titlu))}${lista('Lecții deschise:', o.deschise.map(x => x.titlu))}${lista('Teste:', o.teste.map(x => `${x.curs}, ${x.scor} din ${x.din}, ${x.trecut ? 'trecut' : 'de reluat'}`))}</div>`).join('') : '<p class="gs-gol">Nu a intrat nimeni.</p>'}</section>`; }).join('')
    + (d.din > plusZile(d.azi, -6) ? `<p class="gs-nota">Intrările și lecțiile deschise se înregistrează din ${esc(ziUman(d.din))}. Înainte se vedeau numai lecțiile terminate și testele.</p>` : '');
}
// Intrarea în Academie: un rând pe om și zi, scris în spate. Omul nu vede nimic, iar o eroare nu îl oprește.
const AZ_SCRIS = new Set();
function academieIntrare(lectie) {
  if (!SB_USER_ID || (typeof gmVede === 'function' && gmVede())) return; const k = `${SB_USER_ID}|${ziLocala()}|${lectie || ''}`; if (AZ_SCRIS.has(k)) return; AZ_SCRIS.add(k);
  SB.rpc('academie_intrare', { p_lectie: lectie || null }).then(r => { if (r.error) AZ_SCRIS.delete(k); }, () => AZ_SCRIS.delete(k));
}
document.addEventListener('toggle', e => { const m = e.target.open && /^lectie-(\d+)$/.exec(e.target.id || ''); if (m && document.getElementById('cursPagina')) academieIntrare(+m[1]); }, true);
document.addEventListener('click', e => { const b = e.target.closest('[data-nt-citit]'); if (!b || Date.now() - NT_T < 500) return; NT_T = Date.now(); const k = b.closest('[data-nt]').dataset.nt, x = (NT.L || []).find(y => ntCheie(y) === k); if (x) ntCitita(x); });
