// ---------- Mesajul important (migrarea 0097) ----------
// Stă cu roșu, primul pe „Acum”, până la „Am citit”. Conducerea vede cine a confirmat. Fără migrare nu apare nimic. Se scrie la „Mesaje”, „Anunț nou”.
let MI = { uid: null, d: null }, MI_T = 0;
const MI_ACUM = () => /^#\/acum/.test(location.hash || '#/acum');
function miPune() {   // sub antet, pe orice formă a paginii „Acum”
  if (!ME || !MI_ACUM() || document.getElementById('miAcum')) return; const b = document.querySelector('#view section.band'); if (!b) return;
  b.insertAdjacentHTML('afterend', '<div id="miAcum" class="mi" aria-live="polite"></div>'); miDeseneaza(); miIncarca();
}
async function miIncarca() {
  const uid = SB_USER_ID, r = await SB.rpc('mesaje_importante').then(x => x, e => ({ error: e })); if (uid !== SB_USER_ID) return;
  if (r.error) { if (!cdLipsaMigrare(r.error)) console.warn('Mesajele importante:', r.error); return; }
  const inainte = MI.uid === uid && MI.d ? MI.d.ale_mele : [], d = r.data || { ale_mele: [] }; for (const x of d.ale_mele) { const v = inainte.find(y => y.id === x.id); if (v) x.eroare = v.eroare; }
  MI = { uid, d: { ...d, ale_mele: d.ale_mele.filter(x => !MI_PLEACA.has(x.id)) } }; miDeseneaza();
}
const MI_PLEACA = new Set();   // „Am citit” apăsat, încă în drum spre bază
const miText = t => esc(t).replace(/\*\*(.+?)\*\*/g, '<b>$1</b>');
function miUrmarit(x) {
  const n = x.da.length, t = n + x.nu.length;
  return `<details class="mi-cine"><summary><b>${esc(x.titlu)}<small>${x.nu.length ? `au confirmat ${n} din ${t}` : 'au confirmat toți'}</small></b></summary>${x.nu.length ? `<p><small>Încă nu:</small> ${x.nu.map(esc).join(', ')}</p>` : ''}${n ? `<p><small>Au confirmat:</small> ${x.da.map(o => `${esc(o.nume)}, ${oraLocala(o.la)}`).join('; ')}</p>` : ''}</details>`;
}
function miDeseneaza() {
  const el = document.getElementById('miAcum'); if (!el) return; const d = MI.uid === SB_USER_ID && MI.d, x = d && d.ale_mele[0], U = d && d.urmarite || [];
  const deschis = new Set([...el.querySelectorAll('details[open]')].map(y => y.dataset.k)), h = `${x ? `<article class="mi-card" data-mi="${x.id}"><span>Important${d.ale_mele.length > 1 ? ` · 1 din ${d.ale_mele.length}` : ''}</span><h2>${esc(x.titlu)}</h2>${x.text ? `<p>${miText(x.text)}</p>` : ''}
    ${x.pasi ? `<details><summary>Vezi pașii</summary><div>${miText(x.pasi)}</div></details>` : ''}${x.eroare ? '<p class="mi-err" role="alert">Încă nu s-a salvat. Apasă din nou.</p>' : ''}<button type="button" data-mi-citit>Am citit</button></article>` : ''}${U.length ? `<div class="mi-lista">${U.map(miUrmarit).join('')}</div>` : ''}`;
  if (el.dataset.h === h) return; el.innerHTML = h; el.dataset.h = h;
  el.querySelectorAll('details').forEach((y, i) => { y.dataset.k = (x ? x.id : '') + '|' + i; if (deschis.has(y.dataset.k)) y.open = true; });
}
async function miCitit(id) {   // dispare pe loc; la eroare se întoarce, cu motivul
  const uid = SB_USER_ID, x = MI.d.ale_mele.find(y => y.id === id); if (!x) return; MI_PLEACA.add(id); MI.d.ale_mele = MI.d.ale_mele.filter(y => y !== x); miDeseneaza();
  const r = await SB.from('anunturi_citiri').update({ read_at: new Date().toISOString() }).eq('anunt_id', id).eq('user_id', uid).then(y => y, e => ({ error: e })); MI_PLEACA.delete(id); if (uid !== SB_USER_ID) return;
  if (r.error) { console.error('Mesajul important:', r.error); x.eroare = true; if (!MI.d.ale_mele.some(y => y.id === id)) MI.d.ale_mele.unshift(x); miDeseneaza(); if (!document.getElementById('miAcum')) toast('Mesajul nu s-a salvat ca citit. Îl găsești din nou pe „Acum”.', true); return; }
  mesajeDeConfirmat(); miIncarca();
}
document.addEventListener('click', e => { const b = e.target.closest('[data-mi-citit]'); if (!b || Date.now() - MI_T < 600) return; MI_T = Date.now(); miCitit(+b.closest('[data-mi]').dataset.mi); });
const miReia = () => { if (document.visibilityState === 'visible' && document.getElementById('miAcum')) miIncarca(); };
document.addEventListener('visibilitychange', miReia); window.addEventListener('online', miReia); setInterval(miReia, 60000);
