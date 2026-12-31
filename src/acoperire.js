// ---------- Câți oameni pe oră (migrarea 0033) ----------
// O zi: răspunsul sus, apoi o linie pe oră, câți sunt și câți trebuie. Socoteala ecranului: src/acoperire-motor.js.
function viewAcoperire(params) {
  setTimeout(() => incarcaAcoperire(params), 0);
  return `<section class="band tura-band"><div class="wrap lat">
      <span class="eyebrow">Orar general</span><h1>Câți oameni pe oră</h1>
    </div></section>
    <section class="block"><div class="wrap tura lat">${tabsOm('echipa')}<div id="acBody"><p class="muted">Se încarcă…</p></div></div></section>`;
}
async function incarcaAcoperire(params) {
  const box = document.getElementById('acBody'); if (!box) return;
  const locuri = locatiiOperative(); let ultim = ''; try { ultim = localStorage.getItem('mm-loc-ac') || ''; } catch (e) {}
  const loc = (locuri.find(s => s.id === params.s) || locuri.find(s => s.id === ultim) || locuri[0] || {}).id;
  if (!loc) { box.innerHTML = '<p class="lvl4">Nu vezi nicio locație.</p>'; return; }
  const [{ data: d, error }] = await Promise.all([SB.rpc('acoperire', { p_space: loc, p_luni: /^\d{4}-\d{2}-\d{2}$/.test(params.luni || '') ? params.luni : null }), oreLocatii()]);
  if (!document.getElementById('acBody')) return;
  if (error) { box.innerHTML = `<p class="err">${esc(/PGRST20|42883|schema cache|does not exist/i.test((error.code || '') + ' ' + (error.message || '')) ? 'Acoperirea se activează după ce rulezi în Supabase migrarea 0033_contacte_acoperire.sql.' : error.message || 'Orele nu s-au putut încărca. Încearcă din nou.')}</p>`; return; }
  try { localStorage.setItem('mm-loc-ac', loc); } catch (e) {}
  const Z = d.zile.map(z => ({ zi: z.zi, ore: acpOre(z.ore, oraLocatie(loc, z.zi, 'opens'), oraLocatie(loc, z.zi, 'closes')) })), areNec = d.necesar.length > 0;
  let zi = [params.zi, d.azi].find(x => Z.some(z => z.zi === x)) || Z[0].zi, deschis = !!params.scrie;
  const url = o => '#/acoperire?' + Object.entries({ s: loc, luni: d.luni, zi, ...o }).map(([k, v]) => k + '=' + enc(v)).join('&'), orar = () => ORAR_SEF ? `#/orar?luni=${d.luni}&s=${enc(loc)}&zi=${zi}` : programUrl(loc);
  const linia = r => { const rau = r.lipsa || r.nimeni, n = Math.max(r.sunt, r.trebuie || 0), t = rau ? 'a' : 'div';
    return `<${t} class="ac-rand acp-r${rau ? ' rau' : ''}"${rau ? ` href="${orar()}"` : ''}><b>${r.h}–${r.h + 1}</b><i aria-hidden="true">${Array.from({ length: Math.min(n, 8) }, (_, k) => `<u class="${k < r.sunt ? '' : 'gol'}"></u>`).join('')}</i><span>${r.sunt === 1 ? '1 om' : r.sunt + ' oameni'}${r.trebuie ? `<small>trebuie ${r.trebuie}${r.lipsa ? r.lipsa === 1 ? ', lipsește 1' : ', lipsesc ' + r.lipsa : ''}</small>` : ''}</span></${t}>`; };
  function deseneaza() {
    const R = Z.find(z => z.zi === zi).ore, x = acpRaspuns(R);
    box.innerHTML = `<div class="ot acp">${orarVederi('acoperire', loc, d.luni)}
      ${locuri.length > 1 ? `<select class="field ot-loc" id="acpLoc" aria-label="Locația">${locuri.map(s => `<option value="${esc(s.id)}" ${s.id === loc ? 'selected' : ''}>${esc(numeLoc(s.id))}</option>`).join('')}</select>` : `<h2 class="ot-h">${esc(numeLoc(loc))}</h2>`}
      <div class="ot-sapt"><a href="${url({ luni: actZi(d.luni, -7), zi: actZi(zi, -7) })}" aria-label="Săptămâna dinainte">‹</a><b>${otSapt(d.luni, actZi(d.luni, 6))}</b><a href="${url({ luni: actZi(d.luni, 7), zi: actZi(zi, 7) })}" aria-label="Săptămâna următoare">›</a></div>
      <div class="ot-zile" role="group" aria-label="Ziua">${Z.map((z, i) => { const s = acpSemn(z.ore); return `<button type="button" data-acp-zi="${z.zi}" class="${z.zi === d.azi ? 'azi' : ''}" aria-pressed="${z.zi === zi}" aria-label="${esc(otZiua(z.zi))}, ${{ '!': 'prea puțini oameni', '✓': 'destui oameni', '?': 'de stabilit câți trebuie', '–': 'nicio tură' }[s]}"><small>${ZI_SCURT[i]}</small><b>${+z.zi.slice(8)}</b><i class="${s === '!' ? 'rau' : ''}">${s}</i></button>`; }).join('')}</div>
      <div class="acp-sus ${x.stare}" aria-live="polite"><small>${esc(otZiua(zi))}${zi === d.azi ? ' · azi' : ''}</small>${x.text.map(t => `<p>${t}</p>`).join('')}</div>
      <p class="ot-nota">${areNec ? '„Câți trebuie” vine din orele scrise mai jos de șefii locației.' : 'Câți trebuie: de stabilit. Nimeni nu a scris încă, pentru locația asta, câți oameni trebuie pe ore.'}</p>
      ${R.length ? `<div class="ac-lista">${R.map(linia).join('')}</div>` : ''}
      <a class="ac-btn" href="${orar()}">Deschide ziua în orar</a>
      <details class="acp-nec" ${deschis ? 'open' : ''}><summary>${areNec ? 'Schimbă câți oameni trebuie' : 'Scrie câți oameni trebuie'}</summary>
        ${areNec ? `<div class="ac-lista">${d.necesar.map(n => `<div class="ac-rand" data-nec="${n.id}"><b>${n.de_la}–${n.pana} · ${n.oameni} ${n.oameni === 1 ? 'om' : 'oameni'}<small>${n.zi_sapt ? AG_ZILE[n.zi_sapt] : 'în fiecare zi'}${n.nota ? ' · ' + esc(n.nota) : ''}</small></b><button class="acp-sterge" type="button" data-nec-sterge>Șterge</button></div>`).join('')}</div>` : ''}
        <form class="ot-f" id="acNou" autocomplete="off" novalidate><div class="ot-doi"><label>De la<input class="field" name="de_la" type="time"></label><label>Până la<input class="field" name="pana" type="time"></label></div>
          <div class="ot-doi"><label>Câți oameni<input class="field" name="oameni" type="number" inputmode="numeric" min="1" max="20"></label><label>Ziua<select class="field" name="zi_sapt"><option value="">în fiecare zi</option>${AG_ZILE.slice(1).map((z, i) => `<option value="${i + 1}">${z}</option>`).join('')}</select></label></div>
          <p class="err" role="alert"></p><button class="ac-btn ac-nu" type="submit">Adaugă</button></form></details></div>`;
    box.querySelector('.acp-nec').ontoggle = e => { deschis = e.target.open; };
  }
  deseneaza();
  const reia = () => incarcaAcoperire({ s: loc, luni: d.luni, zi, scrie: deschis });
  box.onchange = e => { if (e.target.id === 'acpLoc') location.hash = url({ s: e.target.value }); };
  box.onclick = async e => { const z = e.target.closest('[data-acp-zi]'), b = e.target.closest('[data-nec-sterge]');
    if (z) { zi = z.dataset.acpZi; history.replaceState(null, '', url({})); deseneaza(); box.querySelector(`[data-acp-zi="${zi}"]`).focus({ preventScroll: true }); }
    if (!b) return; if (!b.dataset.sigur) { b.dataset.sigur = 1; b.textContent = 'Sigur?'; return; } b.disabled = true;
    const { error } = await SB.rpc('acoperire_sterge', { p_id: +b.closest('[data-nec]').dataset.nec }); if (error) { b.disabled = false; return toast(error.message || 'Nu s-a șters.', true); } reia(); };
  box.onsubmit = async e => { const f = e.target.closest('#acNou'); if (!f) return; e.preventDefault(); const el = f.elements, er = f.querySelector('.err'), b = f.querySelector('[type=submit]'), n = +el.oameni.value;
    er.textContent = !el.de_la.value || !el.pana.value ? 'Pune ora de început și ora de sfârșit.' : el.pana.value <= el.de_la.value ? 'Ora de sfârșit trebuie să fie după cea de început.' : !(Number.isInteger(n) && n >= 1 && n <= 20) ? 'Scrie câți oameni trebuie, între 1 și 20.' : ''; if (er.textContent) return;
    b.disabled = true; const { error } = await SB.rpc('acoperire_pune', { p: { space_id: loc, de_la: el.de_la.value, pana: el.pana.value, oameni: String(n), zi_sapt: el.zi_sapt.value, nota: '' } }).then(x => x, () => ({ error: {} }));
    if (error) { b.disabled = false; er.textContent = error.message || 'Nu s-a salvat. Încearcă din nou.'; return; } toast('E scris.'); reia(); };
}
