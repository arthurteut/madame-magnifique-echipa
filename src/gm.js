// ---------- „Firma azi” (#/firma): o pagină comună a conducerii ----------
// Baza hotărăște cine o primește (gm_azi); pagina numai citește și arată. Socoteala: src/gm-motor.js.
let GMD = null, GM_T = 0;
const GM_DESCHISE = new Set(), gmVede = () => CF_DREPT === 'complet', gmMeniu = a => gmVede() ? [['Firma azi', '#/firma', a === 'firma']] : [];
function viewFirma() {
  if (GMD && GMD.uid !== SB_USER_ID) { GMD = null; GM_DESCHISE.clear(); }
  setTimeout(gmIncarca, 0);
  return '<div class="gm" id="gm"><div id="gmSus" aria-live="polite"><section class="band gm-band"><div class="wrap"><h1>Firma azi</h1><p>Se încarcă…</p></div></section></div><div class="gm-corp" id="gmCorp"></div></div>';
}
async function gmIncarca() {
  clearTimeout(GM_T); if (!document.getElementById('gm')) return;
  if (GMD) gmDeseneaza();
  const uid = SB_USER_ID; let d = null; try { d = await clCheama('gm_azi', {}); } catch (e) { console.error('Firma azi:', e); }
  if (!document.getElementById('gm') || uid !== SB_USER_ID) return;
  GMD = d ? { ...d, uid, citit_zi: ziLocala(new Date(d.citit_la)) } : GMD && { ...GMD, veche: true };
  gmDeseneaza(); GM_T = setTimeout(gmIncarca, 60000);
}
const gmSemn = s => GM_STARI[s] ? `<span class="gm-semn gm-${s}">${GM_STARI[s]}</span>` : '';
const gmPliu = (cheie, cls, cap, corp) => `<details class="${cls}" data-gm="${esc(cheie)}" ${GM_DESCHISE.has(cheie) ? 'open' : ''}><summary>${cap}</summary><div class="gm-in">${corp}</div></details>`;
const gmLinie = l => { const h = `<span>${esc(l.ce)}</span><b>${esc(l.val)}${l.stare === 'info' ? '' : gmSemn(l.stare)}</b>`; return l.href ? `<a class="gm-linie" href="${esc(l.href)}">${h}</a>` : `<div class="gm-linie">${h}</div>`; };
function gmRand(r) {
  const cap = `<span class="gm-ce"><strong>${esc(r.ce)}</strong><small>${esc(r.sub)}</small></span>${gmSemn(r.stare)}`, acum = r.linii.filter(l => !l.tarziu), apoi = r.linii.filter(l => l.tarziu);
  if (!r.linii.length) return r.href ? `<a class="gm-rand" href="${esc(r.href)}">${cap}</a>` : `<div class="gm-rand">${cap}</div>`;
  return gmPliu(r.cheie, 'gm-rand', cap, `${acum.map(gmLinie).join('')}${apoi.length ? `<h3>Până la 30 de zile</h3>${apoi.map(gmLinie).join('')}` : ''}${r.href ? `<a class="gm-leg" href="${esc(r.href)}">Deschide</a>` : ''}`);
}
const gmExc = e => gmPliu('x-' + e.cheie, `gm-exc gm-e-${e.stare}`, `<strong>${esc(e.titlu)}</strong>${gmSemn(e.stare)}`, `<dl>${[['Cine', e.cine], ['Unde', e.unde], ['De ce', e.dece]].map(([k, v]) => `<div><dt>${k}</dt><dd>${esc(v || 'de stabilit')}</dd></div>`).join('')}</dl>${e.href ? `<a class="gm-leg" href="${esc(e.href)}">Deschide</a>` : ''}`);
const gmBloc = b => `<section class="gm-bloc"><h2>${esc(b.titlu)}</h2>${b.randuri.map(gmRand).join('')}${b.gri.length ? gmPliu('g-' + b.titlu, 'gm-rand gm-nec', `<span class="gm-ce"><strong>${gmCate(b.gri.length, 'Un lucru nu se știe încă', 'lucruri nu se știu încă')}</strong></span>${gmSemn('gri')}`, `<ul>${b.gri.map(g => `<li><b>${esc(g.ce)}</b><small>${esc(g.dece)}</small></li>`).join('')}</ul>`) : ''}</section>`;
function gmDeseneaza() {
  const sus = document.getElementById('gmSus'), corp = document.getElementById('gmCorp'); if (!sus || !corp) return;
  corp.querySelectorAll('details').forEach(x => GM_DESCHISE[x.open ? 'add' : 'delete'](x.dataset.gm));   // evenimentul „toggle” vine cu întârziere
  if (!GMD) { sus.innerHTML = '<section class="band gm-band"><div class="wrap"><h1>Firma azi</h1></div></section>'; corp.innerHTML = '<div class="gm-rand"><span class="gm-ce"><strong>Datele nu s-au putut încărca</strong><small>Verifică internetul și încearcă din nou.</small></span><button class="gm-btn" type="button" data-gm-reia>Încearcă din nou</button></div>'; return; }
  const p = gmPagina(GMD), ora = new Intl.DateTimeFormat('ro-RO', { hour: '2-digit', minute: '2-digit', timeZone: 'Europe/Bucharest' }).format(new Date(GMD.citit_la)), foc = document.activeElement && document.activeElement.closest('#gmCorp details') && document.activeElement.tagName === 'SUMMARY' ? document.activeElement.parentNode.dataset.gm : '';
  const antet = `<section class="band gm-band"><div class="wrap"><h1>${esc(p.verdict.titlu)}</h1><p>${esc(p.verdict.sub)} ${GMD.veche ? `Fără legătură; datele sunt de la ${ora}.` : `Citit la ${ora}.`}</p></div></section>`;
  if (sus.innerHTML !== antet) sus.innerHTML = antet;
  const alerte = p.nesetate.length ? gmPliu('g-alerte', 'gm-rand gm-nec', `<span class="gm-ce"><strong>${p.nesetate.length === 3 ? 'Alertele critice nu pot suna' : 'O parte din alertele critice nu poate suna'}</strong></span>${gmSemn('gri')}`, `<ul>${p.nesetate.map(x => `<li><b>${esc(x)}</b><small>nu este setată</small></li>`).join('')}</ul>`) : '';
  corp.innerHTML = `<div class="gm-st">${gmBloc(p.blocuri[0])}${gmBloc(p.blocuri[1])}</div>
    <div class="gm-dr"><section class="gm-bloc gm-sus"><h2>Excepții și alerte</h2>${p.exceptii.map(gmExc).join('') || '<div class="gm-rand"><span class="gm-ce"><strong>Nimic de rezolvat acum</strong></span></div>'}${alerte}</section>${gmBloc(p.blocuri[2])}<a class="gm-btn" href="#/comenzi">Adaugă o comandă B2B</a></div>`;
  if (foc) { const s = [...corp.querySelectorAll('details')].find(x => x.dataset.gm === foc); if (s) s.firstElementChild.focus({ preventScroll: true }); }
}
document.addEventListener('toggle', e => { const k = e.target.dataset && e.target.dataset.gm; if (k) GM_DESCHISE[e.target.open ? 'add' : 'delete'](k); }, true);
document.addEventListener('click', e => { if (e.target.closest('[data-gm-reia]')) gmIncarca(); });
document.addEventListener('visibilitychange', () => { if (!document.hidden && document.getElementById('gm')) gmIncarca(); });
