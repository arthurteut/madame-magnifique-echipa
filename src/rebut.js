// ---------- Rebut: anexa la bonul de consum. Tot ce s-a scos de la vânzare se strânge aici, pe loc, până se scoate bonul ----------
let RB = null;
const rbVede = () => !!ME && areRol('GM', 'GD', 'EC', 'RL'), rbMeniu = a => rbVede() || rnVede() ? [['Rebut', '#/rebut', a === 'rebut']] : [];
const rbNr = (n, um) => String(Math.round(n * 1000) / 1000).replace('.', ',') + ' ' + um, rbZi = z => z.slice(8) + '.' + z.slice(5, 7);
// Pe bon intră un rând de produs, cu totalul lui. Degustarea are totalul ei: nu e pierdere.
function rbTotal(linii) { const m = new Map(); for (const l of linii) { const g = l.motiv === 'degustare', k = [l.cod || '', l.nume, l.unitate, g].join('|'), x = m.get(k) || { degustare: g, cod: l.cod, nume: l.nume, unitate: l.unitate, cantitate: 0, linii: [] }; x.cantitate += +l.cantitate; x.linii.push(l); m.set(k, x); } return [...m.values()]; }
function viewRebut() { setTimeout(rbIncarca, 0); return `${acBanda('Rebut', '', 'h1')}<div class="ac rb">${rnVede() ? '<a class="ac-btn ps-nou" href="#/rebut?nou=1">Scrie rebut</a>' : ''}<div class="rb" id="rb"><p class="ac-text">Se încarcă…</p></div></div>`; }
async function rbIncarca() {
  try { RB = await clCheama('rebut_anexa', {}); } catch (e) { console.error('Rebut:', e); const el = document.getElementById('rb'); if (el) el.innerHTML = `<div class="ac-card"><div class="ac-stare">Anexa încă nu s-a încărcat.</div><button class="ac-btn2" type="button" data-rb="reia">Încearcă din nou</button></div>`; return; }
  rbArata();
}
const rbProduse = linii => rbTotal(linii).map(x => `<details class="rb-p"><summary><span>${esc(msCurat(x.nume))}<small>${esc(x.cod || 'fără cod')}${x.degustare ? ' · degustare' : ''}</small></span><b>${rbNr(x.cantitate, x.unitate)}</b></summary>${x.linii.map(l => `<p>${rbZi(l.zi)} · ${rbNr(l.cantitate, l.unitate)}${l.de ? ' · ' + esc(l.de) : ''}${l.text ? '<br>' + esc(l.text) : ''}</p>`).join('')}</details>`).join('');
function rbArata() {
  const el = document.getElementById('rb'); if (!el) return; if (!RB.length) { el.innerHTML = '<div class="ac-card"><div class="ac-stare">Nimic de scos.</div></div>'; return; }
  el.innerHTML = RB.map((a, i) => `<section class="ac-card rb-loc"><h2>${esc(numeLoc(a.space_id))}</h2>${a.linii.length ? rbProduse(a.linii) : '<p class="ac-text">Nimic de scos.</p>'}
    ${a.linii.length ? `${a.scoate ? `<form class="rb-bon" data-i="${i}"><input name="numar" maxlength="30" placeholder="Nr. bon de consum" aria-label="Numărul bonului de consum" autocomplete="off" required><button class="ac-btn" type="submit">Done</button></form>` : ''}<button class="ac-btn2" type="button" data-rb="tipar" data-i="${i}">Tipărește anexa</button>` : ''}
    ${a.bonuri.map((b, j) => `<details class="rb-vechi"><summary><span>Bon ${esc(b.numar)}</span><small>${esc(ziUman(ziLocala(new Date(b.la))))}</small></summary>${rbProduse(b.linii)}<div class="ac-doi"><button class="ac-btn2" type="button" data-rb="tipar" data-i="${i}" data-j="${j}">Tipărește</button>${a.scoate && !j ? `<button class="ac-btn2" type="button" data-rb="inapoi" data-id="${b.id}">Anulează</button>` : ''}</div></details>`).join('')}</section>`).join('');
}
const rbGata = () => document.body.classList.remove('rb-tipar'); addEventListener('hashchange', rbGata);      // telefonul pregătește foaia în ritmul lui
function rbTipar(a, b) {
  const L = b ? b.linii : a.linii, zile = L.map(l => l.zi).sort(); let d = document.getElementById('rbTipar'); if (!d) { d = document.createElement('div'); d.id = 'rbTipar'; document.body.appendChild(d); }
  d.innerHTML = `<h1>Anexă la bonul de consum nr. ${b ? esc(b.numar) : '................'}</h1><p>${esc(numeLoc(a.space_id))} · ${rbZi(zile[0])}–${rbZi(zile[zile.length - 1])}.${zile[zile.length - 1].slice(0, 4)}</p><table><thead><tr><th>Cod</th><th>Produs</th><th>Data</th><th>Motiv</th><th>Cine</th><th>UM</th><th>Cantitate</th></tr></thead><tbody>${rbTotal(L).map(x =>
    x.linii.map(l => `<tr${x.linii.length > 1 ? '' : ' class="t"'}><td>${esc(l.cod || '')}</td><td>${esc(l.nume)}</td><td>${rbZi(l.zi)}</td><td>${esc(l.text || l.motiv)}</td><td>${esc(l.de || '')}</td><td>${l.unitate}</td><td>${rbNr(l.cantitate, '')}</td></tr>`).join('') + (x.linii.length < 2 ? '' : `<tr class="t"><td>${esc(x.cod || '')}</td><td colspan="4">Total ${esc(x.nume)}${x.degustare ? ', degustare' : ''}</td><td>${x.unitate}</td><td>${rbNr(x.cantitate, '')}</td></tr>`)).join('')}</tbody></table>`;
  document.body.classList.add('rb-tipar'); addEventListener('afterprint', rbGata, { once: true }); window.print();
}
document.addEventListener('submit', async e => {
  const f = e.target.closest('.rb-bon'); if (!f) return; e.preventDefault(); const b = f.querySelector('button'), a = RB[+f.dataset.i]; if (b.disabled) return; b.disabled = true;
  try { await clCheama('rebut_pe_bon', { p_space: a.space_id, p_numar: f.numar.value, p_linii: a.linii.map(l => l.id) }); vibreaza(); await new Promise(g => setTimeout(g, bravo(f.closest('.ac-card')))); await rbIncarca(); } catch (x) { console.error('Rebut, bon:', x); b.disabled = false; toast(acEroare(x), true); if (/schimbat/.test(x.message || '')) rbIncarca(); }
});
document.addEventListener('click', async e => {
  const b = e.target.closest('[data-rb]'); if (!b) return; const k = b.dataset.rb; if (k === 'reia') return rbIncarca(); const a = RB[+b.dataset.i];
  if (k === 'tipar') return rbTipar(a, b.dataset.j === undefined ? null : a.bonuri[+b.dataset.j]);
  if (k === 'inapoi') { if (b.disabled) return; b.disabled = true; try { await clCheama('rebut_bon_anuleaza', { p_id: +b.dataset.id }); await rbIncarca(); } catch (x) { console.error('Rebut, anulare:', x); b.disabled = false; toast(acEroare(x), true); } }
});
