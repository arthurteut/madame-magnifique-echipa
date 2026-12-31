// ---------- „Cifre”, la conducere (#/tablou?cifre=1, migrarea 0085) ----------
// Numai din Gesto, numai de citit: azi, ieri, 7 zile, orele, produsele. Cuvintele și intervalele: src/gesto-motor.js.
let GS = null, GS_T = 0, GS_LOC = 'toate', GS_ORE = 'azi';
function viewGesto() {
  if (GS && GS.uid !== SB_USER_ID) GS = null;
  setTimeout(gsIncarca, 0);
  return `<section class="band tura-band"><div class="wrap lat"><h1>Cifre</h1><p class="sub">Din Gesto, lei cu TVA.</p></div></section>
    <section class="block"><div class="wrap tura lat"><div id="gsCorp" class="ot gs">${GS ? '' : '<p class="muted">Se încarcă…</p>'}</div></div></section>`;
}
async function gsIncarca() {
  clearTimeout(GS_T); if (!document.getElementById('gsCorp')) return; if (GS) gsDeseneaza();
  const uid = SB_USER_ID, r = await SB.rpc('cifre_gesto').then(x => x, e => ({ error: e })); if (uid !== SB_USER_ID || !document.getElementById('gsCorp')) return;
  if (r.error) { console.error('Cifre:', r.error); if (GS) GS.veche = true; } else GS = { ...r.data, uid };
  gsDeseneaza(); GS_T = setTimeout(gsIncarca, 300000);
}
const gsBon = z => `${Number(z.bonuri || 0).toLocaleString('ro-RO')} ${+z.bonuri === 1 ? 'bon' : 'bonuri'}`, gsMedie = v => v == null ? '—' : Number(v).toLocaleString('ro-RO', { minimumFractionDigits: 2, maximumFractionDigits: 2 }) + ' lei';
function gsZi(et, z, azi) {
  const s = gsStare(z, azi);
  return `<section class="gs-card gs-zi${azi ? ' gs-azi' : ''}"><h2>${et}${s.gol ? '' : ' <small>cu TVA</small>'}</h2>${s.gol ? `<p class="gs-gol">${s.text}</p>` : `<b class="gs-lei">${panLei(z.lei)}</b><dl><div><dt>Bonuri</dt><dd>${Number(z.bonuri || 0).toLocaleString('ro-RO')}</dd></div><div><dt>Media bonului</dt><dd>${gsMedie(z.medie)}</dd></div></dl>`}
    ${!s.gol && (z.stare === 'pana_acum' && z.la || s.text) ? `<p class="gs-nota">${[z.stare === 'pana_acum' && z.la ? `Citit la ${oraLocala(z.la)}` : '', s.text].filter(Boolean).join(' · ')}</p>` : ''}</section>`;
}
const gsBara = (et, x, val, tip, gol) => `<button type="button" class="gs-b${gol ? ' gol' : ''}" data-gs-tip="${esc(tip)}" aria-label="${esc(tip)}"><span>${val}</span><i style="height:${x || 0}%"></i><small>${et}</small></button>`;
const gsScurt = v => v == null ? '' : v >= 1000 ? (Math.round(v / 100) / 10).toLocaleString('ro-RO') + 'k' : String(Math.round(v));
function gsOreHtml(g) {
  const o = (g.ore || {})[GS_ORE], L = o ? gsOre(o.ore) : [], top = o ? gsIntervale(o.ore) : [], in3 = h => top.some(([a, b]) => h >= a && h < b), mag = GS_LOC === 'toate' && o ? gsMag(o.magazine, GS.magazine) : '';
  return `<section class="gs-card"><h2>Pe ore</h2><div class="gs-fel" role="group" aria-label="Perioada">${[['azi', 'Azi'], ['perioada', 'Ultimele 4 săptămâni']].map(([k, t]) => `<button type="button" data-gs-ore="${k}" aria-pressed="${GS_ORE === k}">${t}</button>`).join('')}</div>
    ${L.length ? `<p class="gs-spune">Cel mai mult se vinde ${gsSpune(top)}.</p><div class="gs-bare ore" role="group" aria-label="Vânzările pe ore">${L.map(x => gsBara(x.h, x.pct, '', `${x.h}–${x.h + 1}: ${panLei(x.lei)}, ${gsBon(x)}`).replace('class="gs-b', `class="gs-b${in3(x.h) ? ' top' : ''}`)).join('')}</div><p class="gs-tip" aria-live="polite"></p>${mag ? `<p class="gs-nota">${mag}</p>` : ''}`
      : `<p class="gs-gol">Nu știm încă. ${GS_ORE === 'azi' ? 'Gesto nu a fost citit azi.' : 'Orele nu au venit din Gesto.'}</p>`}</section>`;
}
function gsDeseneaza() {
  const box = document.getElementById('gsCorp'); if (!box) return;
  if (!GS) { box.innerHTML = '<div class="gs-card"><p class="gs-gol">Cifrele nu s-au putut încărca. Verifică internetul și încearcă din nou.</p><button class="ac-btn" type="button" data-gs-reia>Încearcă din nou</button></div>'; return; }
  const G = GS.grupe || [], g = G.find(x => x.id === GS_LOC) || G[0]; if (!g) { box.innerHTML = '<div class="gs-card"><p class="gs-gol">Niciun magazin nu este legat la Gesto.</p></div>'; return; } GS_LOC = g.id;
  const [azi, ieri] = g.zile, Z = gsZile(g.zile), s = g.sapte || {}, foc = document.activeElement && box.contains(document.activeElement) && document.activeElement.dataset.gsOre, val = z => { const q = gsStare(z, z === undefined); return q.gol ? q.inchis ? 'închis' : 'nu știm' : panLei(z.lei); };
  box.innerHTML = `${GS.veche ? '<p class="gs-nota">Fără legătură acum. Vezi ce s-a citit ultima dată.</p>' : ''}
    ${G.length > 2 ? `<select class="field ot-loc" id="gsLoc" aria-label="Magazinul">${G.map(x => `<option value="${esc(x.id)}" ${x.id === g.id ? 'selected' : ''}>${esc(x.nume)}</option>`).join('')}</select>` : ''}
    <div class="gs-doi">${gsZi('Azi', azi, true)}${gsZi('Ieri', ieri)}</div>
    ${g.id === 'toate' ? `<div class="ac-lista gs-mag"><div class="gs-cap" aria-hidden="true"><b></b><span>Azi</span><span>Ieri</span></div>${G.filter(x => x.id !== 'toate').map(x => `<button type="button" class="ac-rand" data-gs-loc="${esc(x.id)}"><b>${esc(x.nume)}</b><span>${val(x.zile[0])}</span><span>${val(x.zile[1])}</span></button>`).join('')}</div>` : ''}
    <section class="gs-card"><h2>Ultimele 7 zile</h2>${s.lei == null ? '<p class="gs-gol">Nu știm. Zilele nu au venit din Gesto.</p>' : `<b class="gs-lei">${panLei(s.lei)}</b><div class="gs-bare" role="group" aria-label="Încasările pe zile">${Z.map(z => { const q = gsStare(z); return gsBara(ziScurta(z.zi), z.pct, q.gol ? q.inchis ? 'închis' : '?' : gsScurt(z.lei), `${ziUman(z.zi)}: ${q.gol ? q.text : `${panLei(z.lei)}, ${gsBon(z)}${q.text ? `, ${q.text}` : ''}`}`, q.gol); }).join('')}</div><p class="gs-tip" aria-live="polite"></p>${s.lipsa ? `<p class="gs-nota">${s.lipsa === 1 ? 'O zi nu este întreagă' : `${s.lipsa} zile nu sunt întregi`}: suma este numai din ce s-a citit.</p>` : ''}`}</section>
    ${gsOreHtml(g)}
    <section class="gs-card"><h2>Cele mai vândute, ultimele 7 zile</h2>${(g.produse || []).length ? `<ol class="gs-top">${g.produse.map(p => `<li><b>${esc(p.nume)}</b><small>${cmdNr(p.cant)}</small><span>${panLei(p.lei)}</span></li>`).join('')}</ol>` : '<p class="gs-gol">Nu știm. Produsele nu au venit din Gesto.</p>'}</section>
    ${(g.diferente || []).length ? `<details class="gs-card gs-dif"><summary>Scris de mână altfel decât în Gesto: ${g.diferente.length}</summary>${g.diferente.map(d => `<div><b>${esc(d.nume)}, ${esc(ziScurta(d.zi))}</b><span>scris ${plIn(d.scris)} lei, ${d.bonuri_scrise} bonuri</span><span>Gesto ${plIn(d.gesto)} lei, ${d.bonuri_gesto ?? '—'} bonuri</span></div>`).join('')}</details>` : ''}`;
  if (foc) { const b = box.querySelector(`[data-gs-ore="${foc}"]`); if (b) b.focus({ preventScroll: true }); }
}
document.addEventListener('change', e => { if (e.target.id === 'gsLoc') { GS_LOC = e.target.value; gsDeseneaza(); document.getElementById('gsLoc').focus(); } });
document.addEventListener('click', e => {
  const q = s => e.target.closest('#gsCorp ' + s); let b;
  if (b = q('[data-gs-loc]')) { GS_LOC = b.dataset.gsLoc; gsDeseneaza(); scrollTo(0, 0); }
  else if (b = q('[data-gs-ore]')) { GS_ORE = b.dataset.gsOre; gsDeseneaza(); }
  else if (b = q('[data-gs-tip]')) { const c = b.closest('.gs-card'); c.querySelectorAll('.gs-b.on').forEach(x => x.classList.remove('on')); b.classList.add('on'); c.querySelector('.gs-tip').textContent = b.dataset.gsTip; }
  else if (q('[data-gs-reia]')) gsIncarca();
});
document.addEventListener('pointerover', e => { if (e.pointerType === 'mouse') { const b = e.target.closest && e.target.closest('#gsCorp [data-gs-tip]'); if (b) b.closest('.gs-card').querySelector('.gs-tip').textContent = b.dataset.gsTip; } });
document.addEventListener('visibilitychange', () => { if (!document.hidden && document.getElementById('gsCorp')) gsIncarca(); });
