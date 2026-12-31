// ---------- Comanda magazinului (#/recomandari): RL hotărăște, conducerea numai vede ----------
// Baza hotărăște cine vede, ce secții sunt pornite și cantitatea recomandată (migrarea 0083). Fără ea, nimic de aici nu apare.
let RC_LOC = [], RC = null, RC_NR = 0;
const rcVerifica = async () => { RC = null; RC_LOC = await SB.rpc('recomandari_locuri').then(r => r.error ? [] : r.data || [], () => []); };
const rcVede = () => RC_LOC.length > 0, rcAdresa = (s, sectie, de, pana) => `#/recomandari?s=${enc(s)}&sectie=${enc(sectie)}${de ? '&de=' + de : ''}${pana ? '&pana=' + pana : ''}`;
const rcMeniu = a => rcVede() ? [['Comanda magazinului', '#/recomandari', a === 'recomandari']] : [];
const rcSectii = loc => ((RC_LOC.find(l => l.id === loc && l.rol === 'rl') || {}).sectii || []);
const rcSarcina = (t, loc) => { const c = RC_SARCINI[t.fel]; return c && rcSectii(loc).some(s => s.cod === c) ? rcAdresa(loc, c) : ''; };
const rcAgenda = loc => { const L = rcSectii(loc); return L.length ? `<section class="rl-grup"><h2>Comanda magazinului</h2><div class="ac-bloc">${L.map(s => `<a class="rc-duce" href="${rcAdresa(loc, s.cod)}"><b>${esc(s.nume)}</b></a>`).join('')}</div></section>` : ''; };
function viewRecom(params) {
  const L = RC_LOC.find(l => l.id === params.s) || RC_LOC.find(l => l.id === locCurenta()) || RC_LOC[0], S = L.sectii.find(s => s.cod === params.sectie) || L.sectii.find(s => s.pornit) || L.sectii[0], cheie = [SB_USER_ID, L.id, S.cod, params.de || '', params.pana || ''].join('|');
  if (!RC || RC.cheie !== cheie) RC = { cheie, loc: L.id, sectie: S.cod, de: params.de || null, pana: params.pana || null, d: null, forma: null, deschise: new Set(), stoc: false, eroare: '', ocupat: false };
  setTimeout(rcIncarca, 0);
  return `<div class="rc" id="rc"><section class="band rl-band"><div class="wrap"><h1>${RC_LOC.length > 1 ? `<select id="rcLoc" aria-label="Magazinul">${RC_LOC.map(l => `<option value="${esc(l.id)}" ${l.id === L.id ? 'selected' : ''}>${esc(l.nume)}</option>`).join('')}</select>` : esc(L.nume)}</h1><p id="rcZi">Se încarcă…</p></div></section>
    ${L.sectii.length > 1 ? `<nav class="rc-sectii" aria-label="Secția">${L.sectii.map(s => `<a href="${rcAdresa(L.id, s.cod)}" ${s.cod === S.cod ? 'aria-current="page"' : ''}>${esc(s.nume)}</a>`).join('')}</nav>` : ''}<div class="rc-corp" id="rcCorp" aria-live="polite"></div></div>`;
}
async function rcIncarca() {
  const c = RC, nr = ++RC_NR; if (!document.getElementById('rc') || !c) return; if (c.d) rcDeseneaza();
  try { const d = await cuTimp(clCheama('recomandari', { p_space: c.loc, p_de: c.de, p_pana: c.pana, p_sectie: c.sectie })); if (c === RC && nr === RC_NR && !c.ocupat) { c.d = d; c.eroare = ''; } }
  catch (e) { console.error('Comanda magazinului:', e); if (c === RC) c.eroare = textEroare(e, 'Comanda nu s-a putut încărca.'); }
  if (c === RC && nr === RC_NR) rcDeseneaza();
}
const rcErr = () => RC.eroare ? `<p class="rc-err" role="alert">${esc(RC.eroare)}</p>` : '';
const rcButon = (text, x) => `<button class="ac-btn" type="button" ${x} ${RC.ocupat ? 'disabled' : ''}>${RC.ocupat ? 'Se salvează…' : text}</button>`;
const rcCamp = (et, x, val = '') => `<label>${et}<input class="field" type="text" autocomplete="off" value="${esc(val)}" ${x}></label>`;
function rcFormaHtml(l) {
  const f = RC.forma; if (!f || f.id !== l.id) return ''; const v = f.v, d = RC.d;
  return `<form class="rc-forma" data-rc-forma novalidate>${f.ce === 'buffer' ? `<div class="rc-fel" role="radiogroup" aria-label="Cum adaugi">${[['procent', 'Procent'], ['cantitate', l.unitate === 'buc' ? 'Bucăți' : l.unitate]].map(([k, n]) => `<label><input type="radio" name="fel" value="${k}" ${(v.fel || 'procent') === k ? 'checked' : ''}><span>${esc(n)}</span></label>`).join('')}</div>` : ''}
    ${f.ce === 'respins' ? '' : rcCamp(f.ce === 'minim' ? 'Minim în vitrină' : f.ce === 'buffer' ? 'Cât adaugi' : 'Cantitatea', `name="cantitate" inputmode="decimal" ${f.ce === 'buffer' ? `placeholder="sugestie: ${rcNr(d.buffer_sugerat)}%"` : f.ce === 'minim' ? 'placeholder="fără minim"' : ''}`, v.cantitate)}
    ${f.ce === 'minim' ? '' : rcCamp('Motivul', 'name="motiv" maxlength="200"', v.motiv)}
    ${f.eroare ? `<p class="rc-err" role="alert">${esc(f.eroare)}</p>` : ''}${rcButon({ buffer: 'Adaugă bufferul', minim: 'Salvează minimul', respins: 'Respinge', modificat: 'Trimite cantitatea' }[f.ce], 'data-rc-trimite')}<button class="rl-leg" type="button" data-rc-renunt>Renunță</button></form>`;
}
function rcRand(l, poate) {
  const s = rcStare(l), F = rcFactori(l), f = RC.forma && RC.forma.id === l.id, b = (ce, t) => `<button class="rl-leg" type="button" data-rc-ce="${ce}">${t}</button>`;
  return `<details class="rc-rand rc-${s}" data-rc="${l.id}" ${RC.deschise.has(l.id) ? 'open' : ''}><summary><span class="rl-ce"><strong>${esc(l.produs)}</strong><small>${esc(rcSub(l))}</small></span><b class="rc-nr">${esc(rcCifra(l))}</b></summary><div class="rc-in">
    ${l.motiv_buffer ? `<p>Buffer: ${esc(l.motiv_buffer)}</p>` : ''}${poate && f ? rcFormaHtml(l) : poate ? `<div class="rl-sub">${s === 'aproba' ? b('aprobat', `Aprobă ${esc(rcCifra(l))}`) : l.decizie && !rcLipsa(l) && l.recomandat !== null && l.recomandat !== l.decizie.cantitate ? b('aprobat', `Aprobă ${esc(rcCu(l.recomandat, l.unitate))}`) : ''}${rcLipsa(l) ? '' : b('modificat', 'Modifică')}${s === 'respins' ? '' : b('respins', 'Respinge')}${+l.buffer > 0 ? b('farabuffer', 'Scoate bufferul') : l.prognoza === null || l.prognoza === undefined ? '' : b('buffer', 'Adaugă buffer')}${b('minim', l.minim_vitrina === null ? 'Pune minim de vitrină' : `Minim de vitrină: ${rcNr(l.minim_vitrina)}`)}</div>` : l.minim_vitrina === null ? '' : `<p>Minim în vitrină: ${rcNr(l.minim_vitrina)}</p>`}
    ${F.length ? `<details class="rc-de"><summary>Din ce iese prognoza</summary>${F.map(z => `<p><b>${esc(rcZi(z.zi))}: ${z.prognoza}</b>${z.intra.map(x => `<br>${esc(x)}`).join('')}${z.lipsesc.length ? `<br><small>Lipsesc: ${esc(z.lipsesc.join(', '))}</small>` : ''}</p>`).join('')}<p><small>Prognoza Gesto: ${rcNr(l.gesto)}</small></p></details>` : ''}</div></details>`;
}
const rcStocHtml = d => `<form class="ac-bloc rc-card" data-rc-stoc novalidate><h2>Ce ai acum în magazin</h2><div class="rc-cap" aria-hidden="true"><span></span><span>Stoc</span><span>Pe drum</span></div>${d.linii.filter(l => !l.decizie).map(l => `<div class="rc-st"><b>${esc(l.produs)}</b><input class="field" inputmode="decimal" autocomplete="off" data-st="${l.id}" aria-label="Stoc: ${esc(l.produs)}" value="${l.stoc === null ? '' : rcNr(l.stoc)}">${l.tranzit_din === 'portal' ? `<span>${rcNr(l.tranzit)}</span>` : `<input class="field" inputmode="decimal" autocomplete="off" data-tr="${l.id}" aria-label="Pe drum: ${esc(l.produs)}" value="${l.tranzit === null ? '' : rcNr(l.tranzit)}">`}</div>`).join('')}${rcErr()}${rcButon('Salvează', 'data-rc-salveaza-stoc')}</form>`;
// Fără grafic de livrare la secție, RL alege cele două zile.
function rcLivrare(d) {
  if (d.zile_livrare) return ''; const z = [...Array(15).keys()].map(i => actZi(d.azi, i + 1)), ales = (n, val, L) => `<select class="field" id="${n}"><option value="">Alege</option>${L.map(x => `<option value="${x}" ${x === val ? 'selected' : ''}>${esc(rcZi(x, true))}</option>`).join('')}</select>`;
  return d.rol === 'rl' && d.deschis ? `<div class="ac-bloc rc-card rc-livr"><label>Livrarea${ales('rcDe', d.de_la, z)}</label><label>Următoarea livrare${ales('rcPana', d.pana_la, [...Array(14).keys()].map(i => actZi(d.de_la, i + 1)))}</label></div>` : '';
}
function rcDeseneaza() {
  const corp = document.getElementById('rcCorp'), d = RC && RC.d; if (!corp || !RC) return;
  if (!d) { document.getElementById('rcZi').textContent = ''; corp.innerHTML = `<div class="ac-bloc rc-card">${rcErr()}<button class="ac-btn" type="button" data-rc-reia>Încearcă din nou</button></div>`; return; }
  corp.querySelectorAll('details[data-rc]').forEach(x => RC.deschise[x.open ? 'add' : 'delete'](+x.dataset.rc));
  document.getElementById('rcZi').textContent = d.pana_la ? `Livrare ${rcZi(d.de_la, true)}, până ${rcZi(d.pana_la)}` : `Livrare ${rcZi(d.de_la, true)}`;
  const pas = rcPas(d), poate = d.rol === 'rl' && d.deschis, A = rcDeAprobat(d), lipsa = d.linii.filter(l => rcStare(l) === 'stoc').length, sec = (RC_LOC.find(l => l.id === RC.loc).sectii.find(s => s.cod === RC.sectie) || {}).nume;
  const urm = d.pana_la && poate && pas === 'gata' ? `<a class="rl-leg" href="${rcAdresa(RC.loc, RC.sectie, d.pana_la)}">Livrarea de ${esc(rcZi(d.pana_la))}</a>` : '';
  const sus = pas === 'livrare' ? (poate ? '' : '<div class="ac-bloc rc-card"><h2>Livrarea următoare nu este aleasă</h2></div>') : pas === 'gol' ? '<div class="ac-bloc rc-card"><h2>Niciun produs la secția aceasta</h2></div>' : pas === 'stoc' || RC.stoc && poate ? rcStocHtml(d)
    : pas === 'gata' ? `<div class="ac-bloc rc-card"><h2>${d.comanda && d.comanda.stare === 'trimisa' ? `Comanda este la ${esc(sec)}` : 'Nimic de comandat'}</h2>${rcErr()}${urm}</div>`
    : pas === 'hotaraste' && (A.length || lipsa || RC.eroare) ? `<div class="ac-bloc rc-card">${rcErr()}${A.length ? rcButon(`Aprobă ${gmCate(A.length, 'un produs', 'produse')}`, 'data-rc-toate') : ''}${lipsa ? `<button class="rl-leg" type="button" data-rc-stoc-scrie>Scrie stocul la ${gmCate(lipsa, 'un produs', 'produse')}</button>` : ''}</div>`
    : pas === 'vede' && !d.pornit ? '<div class="ac-bloc rc-card"><h2>Secția nu este pornită la acest magazin</h2></div>' : '';
  const alt = poate && d.pana_la && d.altele.length && !(pas === 'stoc' || RC.stoc) ? `<form class="ac-bloc rc-card rc-nou" data-rc-nou novalidate><label>Alt produs<select class="field" name="id">${d.altele.map(x => `<option value="${x.id}">${esc(x.produs)}</option>`).join('')}</select></label>${rcCamp('Minim în vitrină', 'name="minim" inputmode="decimal"')}<button class="btn ghost" type="button" data-rc-adauga ${RC.ocupat ? 'disabled' : ''}>Adaugă</button></form>` : '';
  corp.innerHTML = `${rcLivrare(d)}${sus}${d.linii.length && d.pana_la && !(pas === 'stoc' || RC.stoc && poate) ? `<div class="ac-bloc rc-lista">${d.linii.map(l => rcRand(l, poate)).join('')}</div>` : ''}${alt}`;
}
// O salvare o dată; răspunsul bazei este ecranul nou. La eroare, ce a scris omul rămâne.
async function rcSalveaza(fn, linii, gata, laEroare) {
  const c = RC; if (c.ocupat) return; c.ocupat = true; c.eroare = ''; RC_NR++; vibreaza(); document.querySelectorAll('#rc button').forEach(b => { b.disabled = true; }); const b = document.querySelector('#rc .ac-btn.apasat, #rc .ac-btn'); if (b) b.textContent = 'Se salvează…';
  try { const d = await cuTimp(clCheama(fn, { p_space: c.loc, p_de: c.d.de_la, p_pana: c.d.pana_la, p_linii: linii })); c.d = d; c.de = d.de_la; c.pana = d.pana_la; c.ocupat = false; c.forma = null; c.stoc = false; toast(gata); }
  catch (e) { console.error('Comanda magazinului:', e); c.ocupat = false; const t = textEroare(e); if (e.code === 'PN001') { c.forma = null; if (c === RC) await rcIncarca(); } if (c !== RC) return toast(t, true); if (laEroare && c.forma) c.forma.eroare = t; else c.eroare = t; if (laEroare === 'stoc') { document.querySelectorAll('#rc button').forEach(b => { b.disabled = false; }); return rcStocEroare(t); } }
  if (c === RC) rcDeseneaza();
}
function rcStocEroare(t) { const f = document.querySelector('[data-rc-stoc]'); if (!f) return; let p = f.querySelector('.rc-err'); const b = f.querySelector('.ac-btn'); if (!p) { p = document.createElement('p'); p.className = 'rc-err'; p.setAttribute('role', 'alert'); b.before(p); } p.textContent = t; b.textContent = 'Salvează'; }
function rcStoc() {
  const V = q => rcCit((document.querySelector(q) || {}).value), L = RC.d.linii.filter(l => !l.decizie).map(l => ({ l, stoc: V(`[data-st="${l.id}"]`), tranzit: V(`[data-tr="${l.id}"]`) })), rau = L.find(x => Number.isNaN(x.stoc) || Number.isNaN(x.tranzit));
  if (rau) return rcStocEroare(`La ${rau.l.produs} scrie numai cifre.`);
  const linii = L.filter(x => x.stoc !== null || x.tranzit !== null || x.l.stoc !== null || x.l.tranzit_din === 'RL').map(x => ({ id: x.l.id, stoc: x.stoc, tranzit: x.tranzit }));
  if (!linii.length) return rcStocEroare('Scrie stocul măcar la un produs. Dacă nu ai deloc, scrie 0.');
  rcSalveaza('recomandari_completeaza', linii, 'Stocul este salvat.', 'stoc');
}
function rcTrimite() {
  const el = document.querySelector('[data-rc-forma]'), f = RC.forma, l = RC.d.linii.find(x => x.id === f.id), F = new FormData(el); f.v = Object.fromEntries(F); const r = rcForma(l, f.ce, f.v);
  if (r.eroare) { f.eroare = r.eroare; return rcDeseneaza(); } f.eroare = '';
  rcSalveaza({ buffer: 'recomandari_buffer', minim: 'recomandari_vitrina' }[f.ce] || 'recomandari_decide', [r.linie], { buffer: 'Bufferul este adăugat.', minim: 'Minimul este salvat.', respins: 'Produsul este respins.', modificat: 'Cantitatea este la secție.' }[f.ce], 'forma');
}
document.addEventListener('click', e => {
  const b = e.target.closest && e.target.closest('#rc button'); if (!b || !RC) return; const x = b.dataset;
  if ('rcReia' in x) return rcIncarca();
  if ('rcToate' in x) return rcSalveaza('recomandari_decide', rcDeAprobat(RC.d), 'Comanda este la secție.');
  if ('rcStocScrie' in x) { RC.stoc = true; return rcDeseneaza(); }
  if ('rcSalveazaStoc' in x) return rcStoc();
  if ('rcRenunt' in x) { RC.forma = null; return rcDeseneaza(); }
  if ('rcTrimite' in x) return rcTrimite();
  if ('rcAdauga' in x) { const F = new FormData(b.closest('form')), n = rcCit(F.get('minim')); if (n === null || Number.isNaN(n)) return toast('Scrie minimul în cifre.', true); return rcSalveaza('recomandari_vitrina', [{ id: +F.get('id'), minim: n }], 'Produsul este în listă.'); }
  if (x.rcCe) { const id = +b.closest('[data-rc]').dataset.rc, l = RC.d.linii.find(q => q.id === id); RC.deschise.add(id);
    if (x.rcCe === 'aprobat') return rcSalveaza('recomandari_decide', [{ id, ce: 'aprobat', recomandat: l.recomandat }], 'Cantitatea este la secție.');
    if (x.rcCe === 'farabuffer') return rcSalveaza('recomandari_buffer', [{ id, activ: false }], 'Bufferul este scos.');
    RC.forma = { id, ce: x.rcCe, v: x.rcCe === 'minim' && l.minim_vitrina !== null ? { cantitate: rcNr(l.minim_vitrina) } : {}, eroare: '' }; rcDeseneaza(); const i = document.querySelector('[data-rc-forma] input[type=text]'); if (i) i.focus(); }
});
document.addEventListener('submit', e => { const f = e.target.closest('#rc form'); if (!f) return; e.preventDefault(); const b = f.querySelector('[data-rc-trimite], [data-rc-salveaza-stoc], [data-rc-adauga]'); if (b && !b.disabled) b.click(); });
document.addEventListener('change', e => {
  if (!RC || !e.target.closest('#rc')) return;
  if (e.target.id === 'rcLoc') location.hash = rcAdresa(e.target.value, RC.sectie);
  if (e.target.id === 'rcDe') location.hash = rcAdresa(RC.loc, RC.sectie, e.target.value);
  if (e.target.id === 'rcPana' && e.target.value) location.hash = rcAdresa(RC.loc, RC.sectie, RC.d.de_la, e.target.value);
});
