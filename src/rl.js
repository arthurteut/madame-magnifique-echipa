// ---------- Ecranul responsabilului de locație: Azi, Săptămâna, Lună ----------
// O singură citire (rl_ecran) și un singur Done (rl_done). Baza hotărăște cine are voie, ce e de azi și ce e gata; ordinea: src/rl-motor.js.
let RLD = null, RL_T = 0, RL_TAB = 'azi', RL_ALES = 0;
const RL_DESCHISE = new Set(), RL_ERORI = {}, RL_PLEACA = new Set();
const rlVede = () => !!ME && ME.role_code === 'RL' && AGENDA_AM, rlLoc = params => { const L = D.spatii.filter(s => s.tip === 'magazin'); return (L.find(s => s.id === params.s) || L.find(s => s.id === locCurenta()) || L[0] || {}).id || ''; };
function viewRl(params) {
  const loc = rlLoc(params); if (RLD && (RLD.uid !== SB_USER_ID || RLD.space_id !== loc)) { RLD = null; RL_TAB = 'azi'; RL_ALES = 0; RL_DESCHISE.clear(); }
  setTimeout(() => rlIncarca(), 0);
  return `<div class="rl" id="rl" data-loc="${esc(loc)}"><section class="band rl-band"><div class="wrap"><h1>${esc(loc ? numeLoc(loc) : 'Agenda')}</h1><p id="rlZi">${loc ? 'Se încarcă…' : 'Contul tău nu e legat de niciun magazin.'}</p></div></section>
    <div class="rl-taburi" role="tablist" aria-label="Agenda magazinului">${[['azi', 'Azi'], ['sapt', 'Săptămâna'], ['luna', 'Lună']].map(([k, n]) => `<button type="button" role="tab" id="rlT-${k}" aria-controls="rlC-${k}" aria-selected="${RL_TAB === k}" data-rl-tab="${k}">${n}</button>`).join('')}</div>
    <div class="rl-corp">${[['azi', 'Azi'], ['sapt', 'Săptămâna'], ['luna', 'Lună']].map(([k, n]) => `<section class="rl-col ${RL_TAB === k ? '' : 'rl-alt'}" id="rlC-${k}" role="tabpanel" aria-labelledby="rlT-${k}"><h2>${n}</h2><div class="rl-col" data-rl-col="${k}"></div></section>`).join('')}</div></div>`;
}
async function rlIncarca() {
  clearTimeout(RL_T); const cutie = document.getElementById('rl'), loc = cutie && cutie.dataset.loc; if (!loc) return;
  if (RLD) rlDeseneaza();
  const uid = SB_USER_ID; let d = null;
  try { d = await clCheama('rl_ecran', { p_space: loc }); } catch (e) {
    if (/PGRST20|42883|schema cache|does not exist/i.test((e.code || '') + ' ' + (e.message || ''))) return location.replace('#/agenda?lista=1&s=' + enc(loc));   // baza nu are încă migrarea 0074
    console.error('Ecranul responsabilului:', e); }
  if (d) await pzAfla(['tab_azi', 'tab_saptamana', 'tab_luna'].flatMap(k => d[k] || []).map(t => t.titlu));
  const acum = document.getElementById('rl'); if (!acum || acum.dataset.loc !== loc || uid !== SB_USER_ID) return;
  RLD = d ? { ...d, uid, la: Date.now() } : RLD && { ...RLD, veche: true };
  rlDeseneaza(); RL_T = setTimeout(rlIncarca, 60000);
}
const rlSemnHtml = t => { const [x, c] = rlSemn(t); return x ? `<span class="rl-semn ${c}">${x}</span>` : ''; };
const rlDovHtml = t => { const v = rlDovada(t); return v ? `<div class="rl-dov ${v.stare}">${esc(v.text)}${v.lista.length ? `<ul>${v.lista.map(x => `<li><span>${esc(x.ce)}</span><b class="${x.rau ? 'rau' : ''}">${esc(x.val)}</b></li>`).join('')}</ul>` : ''}</div>` : ''; };
// Partea de lucru, aceeași în card și în rândul deschis: ce știe portalul, un buton, apoi legăturile.
function rlLucru(t) {
  const rc = rcSarcina(t, RLD.space_id); if (rc) t = { ...t, unde: rc };   // comanda pornită pe ecranul nou
  const a = rlApasa(t, oraLocala(new Date())), pleaca = RL_PLEACA.has(t.id), leg = (t.unde || '').startsWith('#/'), ziua = t.la_cerere || t.ritm === 'la_nevoie', facutDeOm = a.fel === 'facut' && t.bifat_om;
  return `${rlDovHtml(t)}${RL_ERORI[t.id] ? `<p class="rl-err" role="alert">${esc(RL_ERORI[t.id])}</p>` : ''}
    ${a.fel === 'done' ? `<button class="ac-btn" type="button" data-rl-done="${t.id}" ${pleaca ? 'disabled' : ''}>${pleaca ? 'Se salvează…' : 'Done'}</button>` : a.fel === 'leg' ? `<a class="ac-btn" href="${esc(t.unde)}">${a.text}</a>` : a.fel === 'nu' ? `<p>${esc(a.text)}</p>` : ''}
    <div class="rl-sub">${leg && a.fel !== 'leg' ? `<a class="rl-leg" href="${esc(t.unde)}">${rc ? 'Deschide comanda' : RL_COMENZI.includes(t.fel) || t.unde === '#/comenzi' ? 'Deschide comenzile' : 'Deschide pagina'}</a>` : ''}${ziua && !t.bifat_azi ? `<button class="rl-leg" type="button" data-rl-zi="${t.id}">Alege o zi</button>` : ''}${facutDeOm ? `<button class="rl-leg" type="button" data-rl-inapoi="${t.id}" ${pleaca ? 'disabled' : ''}>Scoate bifa de azi</button>` : ''}</div>`;
}
const rlText = t => `${t.detaliu ? `<p>${esc(t.detaliu)}</p>` : ''}${t.unde && !t.unde.startsWith('#/') && !(t.titlu + t.detaliu).includes(t.unde) ? `<p>Se face în ${esc(t.unde)}.</p>` : ''}`;
const rlCard = (t, alarma) => `<article class="ac-bloc rl-card ${alarma ? 'rl-alarma' : ''}" data-rl-card="${t.id}">${t.stare === 'intarziata' || t.ora ? `<span class="rl-cand">${t.stare === 'intarziata' ? 'În urmă' : `La ${esc(t.ora)}`}</span>` : ''}<h3>${esc(t.titlu)}</h3>${rlText(t)}${rlLucru(t)}</article>`;
const rlRand = (t, col, azi) => `<details class="rl-rand" data-rl="${col}-${t.id}" ${RL_DESCHISE.has(`${col}-${t.id}`) ? 'open' : ''}><summary><span class="rl-ce"><strong>${esc(t.titlu)}</strong><small>${esc(rlCand(t, azi))}</small></span>${col === 'azi' && t.stare === 'azi' ? '' : rlSemnHtml(t)}</summary><div class="rl-in">${rlText(t)}${rlLucru(t)}</div></details>`;
const rlGrup = (titlu, L, col, azi) => L.length ? `<section class="rl-grup"><h2>${titlu}</h2><div class="ac-bloc">${L.map(t => rlRand(t, col, azi)).join('')}</div></section>` : '';
const rlMesaj = (titlu, text) => `<article class="ac-bloc rl-card"><h3>${esc(titlu)}</h3>${text ? `<p>${esc(text)}</p>` : ''}</article>`;
function rlDeseneaza() {
  const col = k => document.querySelector(`[data-rl-col="${k}"]`), cutie = document.getElementById('rl'); if (!cutie) return;
  cutie.querySelectorAll('details[data-rl]').forEach(x => RL_DESCHISE[x.open ? 'add' : 'delete'](x.dataset.rl));
  if (!RLD) { document.getElementById('rlZi').textContent = 'Fără legătură'; col('azi').innerHTML = rlMesaj('Agenda nu s-a putut încărca', 'Verifică internetul și încearcă din nou.') + '<button class="ac-btn" type="button" data-rl-reia>Încearcă din nou</button>'; return; }
  const d = RLD, z = rlAziLista(d), f = document.activeElement, foc = f && cutie.contains(f) && f.tagName === 'SUMMARY' ? f.parentNode.dataset.rl : '', zi = rlZi(d.azi);
  document.getElementById('rlZi').textContent = `${zi[0].toUpperCase()}${zi.slice(1)}${d.veche ? `. Fără legătură; lista este de la ${oraLocala(new Date(d.la))}.` : ''}`;
  const prima = z.apoi[0], cardul = z.acum ? rlCard(z.acum, z.alarma) : prima ? rlMesaj(`Gata până la ${prima.ora}`, '') : d.inchis ? rlMesaj('Azi este închis', 'Nimic de bifat și nicio alarmă.') : rlMesaj('Ziua e gata', '');
  col('azi').innerHTML = `${cardul}${rlGrup('Urmează', z.apoi, 'azi', d.azi)}${rcAgenda(d.space_id)}${rlGrup('Făcute azi', z.facute, 'azi', d.azi)}`;
  col('sapt').innerHTML = rlSaptamana(d).map(([t, L]) => rlGrup(t, L, 'sapt', d.azi)).join('') || rlMesaj('Nimic săptămâna asta', '');
  col('luna').innerHTML = `${rlGrup('Luna asta', d.tab_luna, 'luna', d.azi) || rlMesaj('Nimic luna asta', '')}<a class="rl-leg" href="#/agenda?lista=1&s=${enc(d.space_id)}">Adaugă sau programează o sarcină</a>`;
  if (foc) { const x = [...cutie.querySelectorAll('details[data-rl]')].find(y => y.dataset.rl === foc); if (x) x.firstElementChild.focus({ preventScroll: true }); }
}
const rlTask = id => ['tab_azi', 'tab_saptamana', 'tab_luna'].flatMap(k => (RLD || {})[k] || []).find(t => t.id === id);
// Butonul spune că se salvează; la eroare revine Done, cu motivul lângă el.
async function rlSalveaza(id, fa, gata, ms) {
  if (RL_PLEACA.has(id)) return; const loc = RLD.space_id; RL_PLEACA.add(id); delete RL_ERORI[id]; vibreaza(); rlDeseneaza();
  try { await cuTimp(fa(loc), ms); RL_PLEACA.delete(id); for (const k of ['azi', 'sapt', 'luna']) RL_DESCHISE.delete(`${k}-${id}`); document.querySelectorAll(`#rl details[data-rl$="-${id}"]`).forEach(x => { x.open = false; }); toast(gata); await rlIncarca(); }
  catch (e) { RL_PLEACA.delete(id); pzRefuz(e, (rlTask(id) || {}).titlu, 'ag:' + id); RL_ERORI[id] = textEroare(e); rlDeseneaza(); }
}
document.addEventListener('click', e => {
  const b = e.target.closest && e.target.closest('#rl [data-rl-tab], #rl [data-rl-done], #rl [data-rl-inapoi], #rl [data-rl-zi], #rl [data-rl-reia]'); if (!b) return; const x = b.dataset;
  if (x.rlTab) { RL_TAB = x.rlTab; document.querySelectorAll('#rl [data-rl-tab]').forEach(t => { const da = t.dataset.rlTab === RL_TAB; t.setAttribute('aria-selected', da); document.getElementById('rlC-' + t.dataset.rlTab).classList.toggle('rl-alt', !da); }); return; }
  if (x.rlDone) { const id = +x.rlDone, t = rlTask(id) || {}; return pzCuPoza('ag:' + id, t.titlu, z => rlSalveaza(id, async loc => { if (!z) return acRpc('rl_done', { p_sarcina: id, p_space: loc }); await acRpc('agenda_gata_cu_poza', { p_sarcina: id, p_space: loc, p_poza: await pzUrca(z, loc) }); pzGata(z); }, 'Done. Se vede și la conducere.', z ? 60000 : 15000)); }
  if (x.rlInapoi) return rlSalveaza(+x.rlInapoi, loc => acRpc('agenda_bifeaza', { p_sarcina: +x.rlInapoi, p_space: loc, p_facut: false, p_nota: '' }), 'Bifa de azi e scoasă.');
  if (x.rlZi) { const t = rlTask(+x.rlZi); if (t) agProgrameaza(t, RLD.space_id, rlIncarca); return; }
  rlIncarca();
});
document.addEventListener('toggle', e => { const k = e.target.dataset && e.target.dataset.rl; if (k) RL_DESCHISE[e.target.open ? 'add' : 'delete'](k); }, true);
document.addEventListener('visibilitychange', () => { if (!document.hidden && document.getElementById('rl')) rlIncarca(); });
