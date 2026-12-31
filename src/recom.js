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
  if (!RC || RC.cheie !== cheie) RC = { cheie, loc: L.id, sectie: S.cod, de: params.de || null, pana: params.pana || null, d: null, forma: null, deschise: new Set(), stoc: false, pas: null, sv: null, livr: '', nou: null, eroare: '', ocupat: false };
  setTimeout(rcIncarca, 0);
  return `<div class="rc" id="rc"><section class="band rl-band"><div class="wrap"><h1>${RC_LOC.length > 1 ? `<select id="rcLoc" aria-label="Magazinul">${RC_LOC.map(l => `<option value="${esc(l.id)}" ${l.id === L.id ? 'selected' : ''}>${esc(l.nume)}</option>`).join('')}</select>` : esc(L.nume)}</h1><p id="rcZi">Se încarcă…</p><p id="rcPas"></p></div></section>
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
const rcLeg = (text, x) => `<button class="rl-leg" type="button" ${x} ${RC.ocupat ? 'disabled' : ''}>${text}</button>`;
function rcFormaHtml(l) {
  const f = RC.forma; if (!f || f.id !== l.id) return ''; const v = f.v, d = RC.d, P = RC_FORMA[f.ce], i = P.indexOf(f.pas), um = v.fel === 'cantitate' || f.ce !== 'buffer' ? l.unitate : '%';
  const camp = f.pas === 'fel' ? `<div class="rc-fel" role="radiogroup" aria-label="Cum adaugi">${[['procent', 'Procent'], ['cantitate', l.unitate === 'buc' ? 'Bucăți' : l.unitate]].map(([k, n]) => `<label><input type="radio" name="fel" value="${k}" ${(v.fel || 'procent') === k ? 'checked' : ''}><span>${esc(n)}</span></label>`).join('')}</div>`
    : f.pas === 'motiv' ? rcCamp('Motivul', 'name="motiv" maxlength="200"', v.motiv) : rcCamp(f.ce === 'minim' ? 'Minim în vitrină' : f.ce === 'buffer' ? 'Cât adaugi' : 'Cantitatea', `name="cantitate" inputmode="decimal" ${f.ce === 'buffer' && um === '%' ? `placeholder="sugestie: ${rcNr(d.buffer_sugerat)}%"` : f.ce === 'minim' ? 'placeholder="fără minim"' : ''}`, v.cantitate);
  return `<form class="rc-forma" data-rc-forma data-pas="${f.pas}" data-mv="f-${l.id}" data-mv-h data-mv-v="${f.ce}-${f.pas}" novalidate>${f.pas === 'motiv' && v.cantitate ? `<p>${f.ce === 'buffer' ? 'Adaugi' : 'Cantitatea'}: ${esc(v.cantitate)}${um === '%' ? '%' : ' ' + esc(um)}</p>` : ''}${camp}
    ${f.eroare ? `<p class="rc-err" role="alert">${esc(f.eroare)}</p>` : ''}${rcButon(i < P.length - 1 ? 'Done' : { buffer: 'Adaugă bufferul', minim: 'Salvează minimul', respins: 'Respinge', modificat: 'Trimite cantitatea' }[f.ce], 'data-rc-trimite')}${i ? rcLeg('Înapoi', 'data-rc-finapoi') : rcLeg('Renunță', 'data-rc-renunt')}</form>`;
}
// Cifra curge când se schimbă; un cuvânt („respins”, „de stabilit”) nu e o cifră.
const rcCifraHtml = l => { const t = rcCifra(l), m = /^(\d+)(?:,\d+)?( .*)?$/.exec(t); return m ? `<span data-n="${rcCit(t.split(' ')[0])}" data-nk="${l.id}">${esc(t.split(' ')[0])}</span>${esc(m[2] || '')}` : esc(t); };
function rcRand(l, poate) {
  const s = rcStare(l), F = rcFactori(l), f = RC.forma && RC.forma.id === l.id, b = (ce, t) => `<button class="rl-leg" type="button" data-rc-ce="${ce}">${t}</button>`;
  return `<details class="rc-rand rc-${s}" data-rc="${l.id}" data-mv="r-${l.id}" ${RC.deschise.has(l.id) ? 'open' : ''}><summary><span class="rl-ce"><strong>${esc(l.produs)}</strong><small>${esc(rcSub(l))}</small></span><b class="rc-nr">${rcCifraHtml(l)}</b></summary><div class="rc-in">
    ${l.motiv_buffer ? `<p>Buffer: ${esc(l.motiv_buffer)}</p>` : ''}${poate && f ? rcFormaHtml(l) : poate ? `<div class="rl-sub">${s === 'aproba' ? b('aprobat', `Aprobă ${esc(rcCifra(l))}`) : l.decizie && !rcLipsa(l) && l.recomandat !== null && l.recomandat !== l.decizie.cantitate ? b('aprobat', `Aprobă ${esc(rcCu(l.recomandat, l.unitate))}`) : ''}${rcLipsa(l) ? '' : b('modificat', 'Modifică')}${s === 'respins' ? '' : b('respins', 'Respinge')}${+l.buffer > 0 ? b('farabuffer', 'Scoate bufferul') : l.prognoza === null || l.prognoza === undefined ? '' : b('buffer', 'Adaugă buffer')}${b('minim', l.minim_vitrina === null ? 'Pune minim de vitrină' : `Minim de vitrină: ${rcNr(l.minim_vitrina)}`)}</div>` : l.minim_vitrina === null ? '' : `<p>Minim în vitrină: ${rcNr(l.minim_vitrina)}</p>`}
    ${F.length ? `<details class="rc-de"><summary>Din ce iese prognoza</summary>${F.map(z => `<p><b>${esc(rcZi(z.zi))}: ${z.prognoza}</b>${z.intra.map(x => `<br>${esc(x)}`).join('')}${z.lipsesc.length ? `<br><small>Lipsesc: ${esc(z.lipsesc.join(', '))}</small>` : ''}</p>`).join('')}<p><small>Prognoza Gesto: ${rcNr(l.gesto)}</small></p></details>` : ''}</div></details>`;
}
// ----- Stocul: un produs, o cifră, Done. Ce s-a scris rămâne în telefon până pleacă -----
const rcStCheie = () => `mm-rc-${SB_USER_ID}-${RC.loc}-${RC.sectie}-${RC.d.de_la}`;
const rcStTine = () => { try { localStorage.setItem(rcStCheie(), JSON.stringify({ zi: RC.d.azi, v: RC.sv, pas: RC.pas })); } catch (e) {} }, rcStUita = () => { try { localStorage.removeItem(rcStCheie()); } catch (e) {} RC.sv = RC.pas = null; };
function rcStPas() {
  const L = rcStocPasi(RC.d); if (!RC.sv) { let c = null; try { c = JSON.parse(localStorage.getItem(rcStCheie())); } catch (e) {} if (c && c.zi === RC.d.azi && c.v) { RC.sv = c.v; RC.pas = c.pas; } else RC.sv = rcStocStart(RC.d); }
  let i = L.findIndex(p => p.k === RC.pas); if (i < 0) i = Math.max(0, L.findIndex(p => !(p.k in RC.sv))); RC.pas = L[i].k; return { L, i, p: L[i] };
}
function rcStocHtml() {
  const { i, p } = rcStPas(), v = RC.sv[p.k] ?? RC.scris ?? '';
  return `<form class="ac-bloc rc-card rc-st" data-rc-stoc data-pas="${p.k}" data-mv="sus" data-mv-h data-mv-v="${p.k}" novalidate>${i ? rcLeg('Înapoi', 'data-rc-stinapoi') : ''}<h2>${esc(p.l.produs)}</h2><p id="rcStAj">${p.ce === 'stoc' ? 'Cât ai acum în magazin?' : 'Cât este pe drum spre magazin?'}</p><div class="fb-cat">${cantHtml(v, 'id="rcSt" aria-describedby="rcStAj"', p.l.unitate, p.l.produs)}<b>${esc(p.l.unitate)}</b></div>${rcErr()}${rcButon('Done', 'data-rc-stdone')}<div class="rc-doi">${rcLeg(p.ce === 'stoc' ? 'Nu am' : 'Nimic pe drum', 'data-rc-stzero')}${rcLeg('Nu știu acum', 'data-rc-stsari')}</div></form>`;
}
function rcStMergi(k) { RC.pas = k; RC.scris = null; RC.eroare = ''; rcStTine(); rcDeseneaza(true); }
function rcStDone(val) {      // val: '0' la „Nu am”, '' la „Nu știu acum”; altfel ce e scris în câmp
  const { p } = rcStPas(), scris = val === undefined ? document.getElementById('rcSt').value : val, er = val === undefined ? rcStocLipsa(scris) : ''; if (er) { RC.scris = scris; delete RC.sv[p.k]; RC.eroare = er; return rcDeseneaza(true); }
  RC.sv[p.k] = String(scris).trim(); RC.scris = null; const urm = rcStocUrm(RC.d, RC.sv, p.k); if (urm) return rcStMergi(urm); rcStTine();
  const linii = rcStocLinii(RC.d, RC.sv); if (!linii.some(l => l.stoc !== null || l.tranzit !== null)) { delete RC.sv[p.k]; RC.eroare = 'Scrie stocul măcar la un produs. Dacă nu ai deloc, apasă „Nu am”.'; return rcDeseneaza(true); }
  rcSalveaza('recomandari_completeaza', linii, 'Stocul este salvat.', 'stoc');
}
// Fără grafic de livrare la secție, RL alege zilele: întâi următoarea livrare, iar prima numai dacă nu e cea propusă.
function rcLivrare(d) {
  if (d.zile_livrare || d.rol !== 'rl' || !d.deschis) return ''; const z = (de, n) => [...Array(n).keys()].map(i => actZi(de, i + 1)), ales = (n, et, val, L) => `<label>${et}<select class="field" id="${n}"><option value="">Alege</option>${L.map(x => `<option value="${x}" ${x === val ? 'selected' : ''}>${esc(rcZi(x, true))}</option>`).join('')}</select></label>`;
  const pas = RC.livr || (d.pana_la ? '' : 'pana'); if (!pas) return `<div data-mv="livr">${rcLeg('Schimbă zilele de livrare', 'data-rc-livr="de"')}</div>`;
  return `<div class="ac-bloc rc-card" data-mv="livr" data-mv-h data-mv-v="${pas}">${pas === 'de' ? ales('rcDe', 'Livrarea', d.de_la, z(d.azi, 15)) + rcLeg('Rămâne ' + esc(rcZi(d.de_la)), 'data-rc-livr="pana"') : ales('rcPana', 'Următoarea livrare', d.pana_la, z(d.de_la, 14)) + rcLeg('Schimbă prima livrare', 'data-rc-livr="de"')}</div>`;
}
// Un produs care nu e în listă: întâi care, apoi minimul lui.
function rcNouHtml(d) {
  const n = RC.nou; if (!n) return `<div data-mv="nou">${rcLeg('Alt produs', 'data-rc-nou-deschide')}</div>`; const x = d.altele.find(q => q.id === n.id);
  return `<form class="ac-bloc rc-card rc-nou" data-rc-nou data-mv="nou" data-mv-h data-mv-v="${n.pas}" novalidate>${n.pas === 'id' ? `<label>Alt produs<select class="field" name="id"><option value="">Alege</option>${d.altele.map(q => `<option value="${q.id}" ${q.id === n.id ? 'selected' : ''}>${esc(q.produs)}</option>`).join('')}</select></label>` : `<h2>${esc(x.produs)}</h2>${rcCamp('Minim în vitrină', 'name="minim" inputmode="decimal"', n.minim)}`}${n.eroare ? `<p class="rc-err" role="alert">${esc(n.eroare)}</p>` : ''}<button class="btn ghost" type="button" data-rc-adauga ${RC.ocupat ? 'disabled' : ''}>${n.pas === 'id' ? 'Done' : 'Adaugă'}</button>${n.pas === 'id' ? rcLeg('Renunță', 'data-rc-nou-inchide') : rcLeg('Înapoi', 'data-rc-nou-inapoi')}</form>`;
}
function rcDeseneaza(muta) {
  const corp = document.getElementById('rcCorp'), d = RC && RC.d; if (!corp || !RC) return;
  if (!d) { document.getElementById('rcZi').textContent = ''; corp.innerHTML = `<div class="ac-bloc rc-card">${rcErr()}<button class="ac-btn" type="button" data-rc-reia>Încearcă din nou</button></div>`; return; }
  corp.querySelectorAll('details[data-rc]').forEach(x => RC.deschise[x.open ? 'add' : 'delete'](+x.dataset.rc));
  document.getElementById('rcZi').textContent = d.pana_la ? `Livrare ${rcZi(d.de_la, true)}, până ${rcZi(d.pana_la)}` : `Livrare ${rcZi(d.de_la, true)}`;
  const pas = rcPas(d), poate = d.rol === 'rl' && d.deschis, stoc = pas === 'stoc' || RC.stoc && poate, A = rcDeAprobat(d), lipsa = d.linii.filter(l => rcStare(l) === 'stoc').length, sec = (RC_LOC.find(l => l.id === RC.loc).sectii.find(s => s.cod === RC.sectie) || {}).nume;
  const urm = d.pana_la && poate && pas === 'gata' ? `<a class="rl-leg" href="${rcAdresa(RC.loc, RC.sectie, d.pana_la)}">Livrarea de ${esc(rcZi(d.pana_la))}</a>` : '';
  const sus = pas === 'livrare' ? (poate ? '' : '<div class="ac-bloc rc-card" data-mv="sus" data-mv-v="livrare"><h2>Livrarea următoare nu este aleasă</h2></div>') : pas === 'gol' ? '<div class="ac-bloc rc-card" data-mv="sus" data-mv-v="gol"><h2>Niciun produs la secția aceasta</h2></div>' : stoc ? rcStocHtml()
    : pas === 'gata' ? `<div class="ac-bloc rc-card" data-mv="sus" data-mv-h data-mv-v="gata"><h2>${d.comanda && d.comanda.stare === 'trimisa' ? `Comanda este la ${esc(sec)}` : 'Nimic de comandat'}</h2>${rcErr()}${urm}</div>`
    : pas === 'hotaraste' && (A.length || lipsa || RC.eroare) ? `<div class="ac-bloc rc-card" data-mv="sus" data-mv-h data-mv-v="hotaraste">${rcErr()}${A.length ? rcButon(`Aprobă ${gmCate(A.length, 'un produs', 'produse')}`, 'data-rc-toate') : ''}${lipsa ? `<button class="rl-leg" type="button" data-rc-stoc-scrie>Scrie stocul la ${gmCate(lipsa, 'un produs', 'produse')}</button>` : ''}</div>`
    : pas === 'vede' && !d.pornit ? '<div class="ac-bloc rc-card" data-mv="sus" data-mv-v="oprit"><h2>Secția nu este pornită la acest magazin</h2></div>' : '';
  const alt = poate && d.pana_la && d.altele.length && !stoc ? rcNouHtml(d) : '';
  if (stoc) { const { L, i } = rcStPas(); document.getElementById('rcPas').textContent = `pasul ${i + 1} din ${L.length}`; } else document.getElementById('rcPas').textContent = '';
  const ord = stoc ? rcStPas().i : RC.forma ? RC_FORMA[RC.forma.ce].indexOf(RC.forma.pas) : RC.nou ? +(RC.nou.pas === 'minim') : RC.livr === 'de' ? 0 : 1, sens = ord < RC.ord ? -1 : 1; RC.ord = ord;
  const cifre = mvCifreTine(corp); mvPune(corp, `${rcLivrare(d)}${sus}${d.linii.length && d.pana_la && !stoc ? `<div class="ac-bloc rc-lista" data-mv="lista">${d.linii.map(l => rcRand(l, poate)).join('')}</div>` : ''}${alt}`, sens, corp); mvCifrePorneste(corp, cifre, rcNr);
  if (muta) { const x = corp.querySelector('#rcSt, [data-rc-forma] input:not([type=radio]), [data-rc-forma] input:checked, .rc-nou :is(input, select)'); if (x) x.focus({ preventScroll: true }); if (stoc) scrollTo(0, 0); }
}
// O salvare o dată; răspunsul bazei este ecranul nou. La eroare, ce a scris omul rămâne.
async function rcSalveaza(fn, linii, gata, laEroare) {
  const c = RC; if (c.ocupat) return; c.ocupat = true; c.eroare = ''; RC_NR++; vibreaza(); document.querySelectorAll('#rc button').forEach(b => { b.disabled = true; }); const b = document.querySelector('#rc .ac-btn.apasat, #rc .ac-btn'); if (b) b.textContent = 'Se salvează…';
  try { const d = await cuTimp(clCheama(fn, { p_space: c.loc, p_de: c.d.de_la, p_pana: c.d.pana_la, p_linii: linii })); c.d = d; c.de = d.de_la; c.pana = d.pana_la; c.ocupat = false; c.forma = null; c.nou = null; c.livr = ''; if (laEroare === 'stoc' && c === RC) rcStUita(); c.stoc = false; toast(gata); }
  catch (e) { console.error('Comanda magazinului:', e); c.ocupat = false; const t = textEroare(e); if (e.code === 'PN001') { c.forma = null; if (c === RC) await rcIncarca(); } if (c !== RC) return toast(t, true); if (laEroare && c.forma) c.forma.eroare = t; else c.eroare = t; }
  if (c === RC) rcDeseneaza();
}
const rcFormaTine = () => { const el = document.querySelector('[data-rc-forma]'); if (el && RC.forma) Object.assign(RC.forma.v, Object.fromEntries(new FormData(el))); };
function rcTrimite() {
  rcFormaTine(); const f = RC.forma, l = RC.d.linii.find(x => x.id === f.id), P = RC_FORMA[f.ce], i = P.indexOf(f.pas); f.eroare = rcFormaLipsa(l, f.ce, f.pas, f.v); if (f.eroare) return rcDeseneaza(true);
  if (i < P.length - 1) { f.pas = P[i + 1]; return rcDeseneaza(true); } const r = rcForma(l, f.ce, f.v); if (r.eroare) { f.eroare = r.eroare; return rcDeseneaza(true); }
  rcSalveaza({ buffer: 'recomandari_buffer', minim: 'recomandari_vitrina' }[f.ce] || 'recomandari_decide', [r.linie], { buffer: 'Bufferul este adăugat.', minim: 'Minimul este salvat.', respins: 'Produsul este respins.', modificat: 'Cantitatea este la secție.' }[f.ce], 'forma');
}
function rcAdauga(b) {
  const F = new FormData(b.closest('form')), n = RC.nou; n.eroare = '';
  if (n.pas === 'id') { n.id = +F.get('id') || null; if (n.id) n.pas = 'minim'; else n.eroare = 'Alege produsul.'; return rcDeseneaza(true); }
  n.minim = F.get('minim'); const m = rcCit(n.minim); if (m === null || Number.isNaN(m)) { n.eroare = 'Scrie minimul în cifre.'; return rcDeseneaza(true); } rcSalveaza('recomandari_vitrina', [{ id: n.id, minim: m }], 'Produsul este în listă.');
}
document.addEventListener('click', e => {
  const b = e.target.closest && e.target.closest('#rc button'); if (!b || !RC) return; const x = b.dataset;
  if ('rcReia' in x) return rcIncarca();
  if ('rcToate' in x) return rcSalveaza('recomandari_decide', rcDeAprobat(RC.d), 'Comanda este la secție.');
  if ('rcStocScrie' in x) { RC.stoc = true; RC.sv = RC.pas = null; return rcDeseneaza(true); }
  if ('rcStdone' in x) return rcStDone(); if ('rcStzero' in x) return rcStDone('0'); if ('rcStsari' in x) return rcStDone('');
  if ('rcStinapoi' in x) { const { L, i } = rcStPas(); return rcStMergi(L[i - 1].k); }
  if ('rcLivr' in x) { RC.livr = x.rcLivr; return rcDeseneaza(); }
  if ('rcNouDeschide' in x) { RC.nou = { pas: 'id', id: null, minim: '', eroare: '' }; RC.ord = -1; return rcDeseneaza(true); } if ('rcNouInchide' in x) { RC.nou = null; return rcDeseneaza(); } if ('rcNouInapoi' in x) { RC.nou.pas = 'id'; RC.nou.eroare = ''; return rcDeseneaza(true); }
  if ('rcFinapoi' in x) { rcFormaTine(); const f = RC.forma, P = RC_FORMA[f.ce]; f.pas = P[P.indexOf(f.pas) - 1]; f.eroare = ''; return rcDeseneaza(true); }
  if ('rcRenunt' in x) { RC.forma = null; return rcDeseneaza(); }
  if ('rcTrimite' in x) return rcTrimite();
  if ('rcAdauga' in x) return rcAdauga(b);
  if (x.rcCe) { const id = +b.closest('[data-rc]').dataset.rc, l = RC.d.linii.find(q => q.id === id); RC.deschise.add(id);
    if (x.rcCe === 'aprobat') return rcSalveaza('recomandari_decide', [{ id, ce: 'aprobat', recomandat: l.recomandat }], 'Cantitatea este la secție.');
    if (x.rcCe === 'farabuffer') return rcSalveaza('recomandari_buffer', [{ id, activ: false }], 'Bufferul este scos.');
    RC.ord = -1; RC.forma = { id, ce: x.rcCe, pas: RC_FORMA[x.rcCe][0], v: x.rcCe === 'minim' && l.minim_vitrina !== null ? { cantitate: rcNr(l.minim_vitrina) } : {}, eroare: '' }; rcDeseneaza(true); }
});
document.addEventListener('submit', e => { const f = e.target.closest('#rc form'); if (!f) return; e.preventDefault(); const b = f.querySelector('[data-rc-trimite], [data-rc-stdone], [data-rc-adauga]'); if (b && !b.disabled) b.click(); });
document.addEventListener('input', e => { if (!RC || !RC.d || !e.target.closest('#rc')) return; if (e.target.id === 'rcSt') { RC.scris = e.target.value; delete RC.sv[RC.pas]; } else if (e.target.closest('[data-rc-forma]')) rcFormaTine(); });
document.addEventListener('change', e => {
  if (!RC || !e.target.closest('#rc')) return;
  if (e.target.id === 'rcLoc') location.hash = rcAdresa(e.target.value, RC.sectie);
  if (e.target.id === 'rcSt') { RC.scris = e.target.value; delete RC.sv[RC.pas]; }
  if (e.target.id === 'rcDe' && e.target.value) location.hash = rcAdresa(RC.loc, RC.sectie, e.target.value);
  if (e.target.id === 'rcPana' && e.target.value) location.hash = rcAdresa(RC.loc, RC.sectie, RC.d.de_la, e.target.value);
});
