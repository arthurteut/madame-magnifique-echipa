// ---------- Validarea datelor (#/validare): bonurile de corecție, scadențele, ce e de stabilit ----------
// Contabilitatea corectează la sursă (SoftPro, Gesto) și apasă Done; baza verifică pe loc și închide bonul numai dacă sursa arată bine. Conducerea numai citește.
let VL = null, VL_ROL = null;
const VL_LUCRU = {}, VL_ERORI = {}, VL_DESCHISE = new Set();
const vlVerifica = async () => { VL = null; for (const o of [VL_LUCRU, VL_ERORI]) for (const k in o) delete o[k]; VL_DESCHISE.clear(); VL_ROL = areRol('GM', 'EC') ? await SB.rpc('verif_am').then(r => r.error ? null : r.data || null, () => null) : null; };
MENIU_PAGINI.add('validare');
const vlMeniu = a => VL_ROL ? [['Bonuri de corecție', '#/validare', a === 'validare']] : [];
function viewValidare() {
  setTimeout(vlIncarca, 0);
  return `<div class="kt" id="vl"><section class="band kt-band"><div class="wrap"><h1>Bonuri de corecție</h1></div></section><div class="kt-corp" id="vlCorp"><p>Se încarcă…</p></div></div>`;
}
async function vlIncarca() {
  if (!document.getElementById('vl')) return; const uid = SB_USER_ID, bun = () => VL && VL.uid === uid; if (bun()) vlDeseneaza();
  let d = null; try { d = await cuTimp(clCheama('verif_ecran', {})); } catch (e) { console.error('Validarea:', e); }
  const c = document.getElementById('vlCorp'); if (!c || uid !== SB_USER_ID) return;
  if (d) VL = { ...d, uid }; else if (!bun()) { c.innerHTML = `<article class="ac-bloc kt-card"><h2>Pagina nu s-a putut încărca</h2><p>Verifică internetul și încearcă din nou.</p></article><button class="ac-btn" type="button" data-vl="reia">Încearcă din nou</button>`; return; } else toast('Fără legătură; vezi ce s-a citit ultima dată.', true);
  vlDeseneaza();
}
const vlEr = k => VL_ERORI[k] ? `<p class="kt-err" role="alert">${esc(VL_ERORI[k])}</p>` : '';
const vlCard = b => { const k = 'b' + b.id, o = VL_LUCRU[k]; return `<article class="ac-bloc kt-card" data-vl-bon="${b.id}"><div class="kt-ce"><h2>${esc(b.titlu)}</h2><small>${esc(b.cand)}${b.tarziu ? '<span class="rau"> · termen depășit</span>' : ''}</small></div><ol class="vl-r">${b.randuri.map(r => `<li>${esc(r)}</li>`).join('')}</ol>${b.inca ? `<p>${b.inca}</p>` : ''}${b.semnalat ? `<p class="kt-galben">Semnalat${b.nota ? ': ' + esc(b.nota) : ''}. Sursa arată încă la fel.</p>` : ''}
  ${b.done ? `<button class="ac-btn" type="button" data-vl="gata" data-id="${b.id}" ${o ? 'disabled' : ''}>${o || 'Done'}</button>` : ''}${b.ramane ? `<button class="vl-leg" type="button" data-vl="ramane" data-id="${b.id}" ${o ? 'disabled' : ''}>Diferența rămâne</button>` : ''}${vlEr(k)}</article>`; };
const vlPliat = (k, t, L) => L.length ? `<details class="kt-d ac-bloc" data-vl-d="${k}" ${VL_DESCHISE.has(k) ? 'open' : ''}><summary><span class="kt-ce"><b>${t}</b></span></summary>${L.map(x => `<div class="kt-doc"><div class="kt-r">${x.semn ? ctSemn(x.semn) : ''}<span class="kt-ce"><b>${esc(x.titlu)}</b><small class="${x.rau ? 'rau' : ''}">${esc(x.text || '')}</small></span></div></div>`).join('')}</details>` : '';
function vlDeseneaza() {
  const c = document.getElementById('vlCorp'); if (!c || !VL) return; c.querySelectorAll('details[data-vl-d]').forEach(x => VL_DESCHISE[x.open ? 'add' : 'delete'](x.dataset.vlD));
  const B = vlBonuri(VL, Date.now()), S = VL.scadente || [], n = vlRest(VL);
  c.innerHTML = (B.length ? B.map(vlCard).join('') : `<article class="ac-bloc kt-card"><h2>${vlGol(VL)}</h2></article>`)
    + ctGrup('Scadențe', S.map(s => { const k = 's' + s.id; return `<div class="kt-doc"><div class="kt-r"><span class="kt-ce"><b>${esc(s.titlu)}</b>${s.depasit ? '<small class="rau">termen depășit</small>' : ''}</span>${VL.drept === 'EC' ? `<button class="kt-b" type="button" data-vl="platita" data-id="${esc(s.id)}" ${VL_LUCRU[k] ? 'disabled' : ''}>${VL_LUCRU[k] || 'Plătită'}</button>` : ''}</div>${vlEr(k)}</div>`; }).join(''))
    + vlPliat('st', 'De stabilit', vlStabilit(VL)) + vlPliat('su', n ? `Surse: ${n} nu ajung încă` : 'Surse', vlSurse(VL));
}
async function vlFa(k, fa) {
  if (VL_LUCRU[k]) return; VL_LUCRU[k] = 'Se verifică…'; delete VL_ERORI[k]; vibreaza(); vlDeseneaza(); let r = null, slab = false;
  try { r = await fa() || {}; } catch (e) { slab = faraSemnal(e); VL_ERORI[k] = textEroare(e); }
  delete VL_LUCRU[k]; if (slab) vlDeseneaza(); else await vlIncarca(); return r;
}
// O foaie cu un singur câmp: motivul diferenței sau data plății.
function vlFoaie(titlu, camp, buton, fa) {
  const f = acFoaie(titlu, `${camp}<p class="kt-err" role="alert" hidden></p><button class="ac-btn" type="button">${buton}</button>`), b = f.el.querySelector('.ac-btn'), e = f.el.querySelector('.kt-err');
  b.onclick = async () => { b.disabled = true; e.hidden = true; try { const r = await fa(f.el.querySelector('.field').value); f.inchide(); toast(r && r.inchis === false ? 'Salvat. Mai sunt rânduri pe bonul acesta.' : 'Salvat.'); vlIncarca(); } catch (x) { e.textContent = textEroare(x); e.hidden = false; b.disabled = false; } };
}
document.addEventListener('click', e => {
  const b = e.target.closest && e.target.closest('#vl [data-vl]'); if (!b) return; const { vl, id } = b.dataset; if (vl === 'reia') return vlIncarca();
  if (vl === 'gata') return vlFa('b' + id, () => cuTimp(clCheama('verif_bon_gata', { p_id: +id }))).then(r => { if (r) toast(r.inchis ? 'Done. Bonul este închis.' : 'Sursa arată încă la fel. Bonul rămâne deschis.', !r.inchis); });
  if (vl === 'ramane') { const x = VL.bonuri.find(y => y.id === +id); return vlFoaie('Diferența rămâne', '<label class="kt-cu">De ce<input class="field" maxlength="300" autocomplete="off"></label>', 'Salvează', m => cuTimp(clCheama('verif_bon_accepta', { p_id: x.id, p_motiv: m, p_randuri: x.randuri }))); }
  if (vl === 'platita') return vlFoaie('Factură plătită', `<label class="kt-cu">Data plății<input class="field" type="date" max="${VL.azi}" value="${VL.azi}"></label>`, 'Salvează', z => cuTimp(acRpc('verif_factura_platita', { p_id: id, p_data: z || null })));
});
document.addEventListener('visibilitychange', () => { if (!document.hidden && document.getElementById('vl') && !Object.keys(VL_LUCRU).length) vlIncarca(); });
