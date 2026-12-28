// ---------- Regulile din teren ----------
// Aceleași trei reguli, la vedere, în fiecare zi, pentru magazin și laborator. La închidere, șeful de tură spune la fiecare: Făcut sau Lipsă.
// Baza hotărăște cine le vede și cine bifează (reguli_teren); fără funcția din bază nu apare nimic.
const RT_REGULI = ['Niciun produs nu pleacă fără bon de transfer', 'Rebutul se operează pe loc', 'Butonul Done se apasă la finalul sarcinii'];
// Bifarea apare cu o oră înainte de închidere sau de plecarea celui care bifează; ce s-a bifat rămâne la vedere și se poate schimba.
const rtSeara = (acum, inchide, pleaca, stari = {}) => Object.keys(stari).length > 0 || [inchide, pleaca].some(t => typeof t === 'number' && isFinite(t) && acum >= t - 3600000);
let RT_OCUPAT = false;
function rtRandAcum(s) {
  const r = s.teren; if (!r) return ''; const c = acCtx(s), t = acTura(c).tura, seara = r.sef && rtSeara(c.now, c.ore.closes ? c.moment(c.azi, c.ore.closes) : NaN, t ? t.sfarsit : NaN, r.stari);
  const stare = n => ({ facut: 'Făcut', lipsa: 'Lipsă' })[r.stari[n]] || '';
  return `<section class="rt" aria-labelledby="rtT"><h2 class="ac-et vt-t" id="rtT">Regulile noastre</h2><ol class="ac-lista rt-lista">${RT_REGULI.map((x, i) => { const n = i + 1; return `<li class="ac-rand"><b>${x}</b>${seara
    ? `<span class="rt-alege" role="group" aria-label="${x}">${[['facut', 'Făcut'], ['lipsa', 'Lipsă']].map(([k, et]) => `<button type="button" data-rt="${n}" data-stare="${k}" aria-pressed="${r.stari[n] === k}">${et}</button>`).join('')}</span>`
    : stare(n) ? `<span>${stare(n)}</span>` : ''}</li>`; }).join('')}</ol></section>`;
}
document.addEventListener('click', async e => {
  const b = e.target.closest('[data-rt]'); if (!b || RT_OCUPAT || !AC || !AC.s || b.getAttribute('aria-pressed') === 'true') return; const s = AC.s, n = +b.dataset.rt, k = b.dataset.stare; RT_OCUPAT = true;
  try { s.teren = await clCheama('reguli_teren_bifa', { p_space: s.loc, p_regula: n, p_stare: k }); AC.scris = Date.now(); acDeseneaza(); const x = document.querySelector(`[data-rt="${n}"][data-stare="${k}"]`); if (x) x.focus(); }
  catch (x) { console.error('Regulile:', x); toast('Nu s-a salvat. Încearcă din nou.'); }
  RT_OCUPAT = false;
});
