// ---------- Orarul general pe telefon ----------
// O zi pe ecran, locația sus, tura ca un rând mare. Aceleași date și aceleași reguli ca tabelul de pe calculator (incarcaOrar).
const OT = { loc: '', zi: '', trecut: {} }, OT_LAT = matchMedia('(max-width: 900px)');
const otTel = () => OT_LAT.matches;
OT_LAT.addEventListener('change', () => { if (document.getElementById('orBody')) viewReia(); });
const viewReia = () => window.dispatchEvent(new HashChangeEvent('hashchange'));
const otZiua = z => { const t = ziUman(z); return t[0].toUpperCase() + t.slice(1); };
const otLuna = (z, o) => new Intl.DateTimeFormat('ro-RO', { day: 'numeric', timeZone: 'UTC', ...o }).format(new Date(z + 'T12:00:00Z'));
const otSapt = (a, b) => `${otLuna(a, a.slice(0, 7) === b.slice(0, 7) ? {} : { month: 'short' })} – ${otLuna(b, { month: 'long' })}`;
// Orele propuse vin din turele puse deja acolo, cele mai dese întâi; nicio oră nu este inventată.
function otOre(ture, u, loc) {
  const n = {}; for (const t of ture) if (t.space_id === loc || t.user_id === u) { const k = t.starts + '|' + t.ends; n[k] = (n[k] || 0) + (t.user_id === u && t.space_id === loc ? 3 : t.space_id === loc ? 1 : .5); }
  return Object.entries(n).sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0])).slice(0, 4).map(([k]) => k.split('|'));
}
// Orele de început puse deja acolo; cu `dupa`, orele de sfârșit ale turelor, întâi cele care încep la fel. Cel mult șase.
function otCand(ture, u, loc, dupa) {
  const n = {}; for (const t of ture) if (t.space_id === loc || t.user_id === u) { const h = dupa ? t.ends : t.starts; if (dupa && h <= dupa) continue; n[h] = (n[h] || 0) + (t.user_id === u && t.space_id === loc ? 3 : t.space_id === loc ? 1 : .5) + (dupa && t.starts === dupa ? 100 : 0); }
  return Object.entries(n).sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0])).slice(0, 6).map(([h]) => h);
}
function otPagina(box, d, params, c) {
  const { L, ALE, doarAle, zile, numeL, tureOm, pont, stare, ST } = c, este = id => id === 'toate' || L.some(l => l.id === id);
  let tinut = ''; try { tinut = localStorage.getItem('mm-loc-orar') || ''; } catch (e) {}
  OT.loc = [params.s, OT.loc, tinut, (ALE.find(l => l.id === locCurenta()) || ALE[0] || L[0] || {}).id].find(x => x && este(x)) || 'toate';
  if (doarAle && !params.s && OT.loc !== 'toate' && !ALE.some(l => l.id === OT.loc) && ALE[0]) OT.loc = ALE[0].id;
  const veche = OT.zi ? (new Date(OT.zi + 'T12:00:00Z').getUTCDay() + 6) % 7 : -1;
  OT.zi = zile.includes(params.zi) ? params.zi : zile.includes(OT.zi) ? OT.zi : zile.includes(d.azi) ? d.azi : veche >= 0 ? zile[veche] : zile[0];
  const adresa = o => { const q = { luni: d.luni, s: OT.loc, zi: OT.zi, ...o }; return '#/orar?' + Object.entries(q).filter(x => x[1]).map(([k, v]) => k + '=' + enc(v)).join('&'); };
  const reia = () => incarcaOrar({ luni: d.luni, s: OT.loc, zi: OT.zi }), poate = l => ALE.some(x => x.id === l), om = u => d.oameni.find(o => o.user_id === u) || { user_id: u, nume: '—', rol: '' };
  const numar = z => new Set(d.ture.filter(t => t.day === z && (OT.loc === 'toate' || t.space_id === OT.loc)).map(t => t.user_id)).size;
  const tura = t => { const o = om(t.user_id), st = stare(t), sub = [rolName(o.rol), t.opens && 'deschide', t.closes && 'închide', st && ST[st]].filter(Boolean).join(' · ');
    const h = `<b>${esc(o.nume)}<small class="${st === 'lipsa' ? 'ot-rosu' : ''}">${esc(sub)}</small>${t.note ? `<small>${esc(t.note)}</small>` : ''}</b><span>${t.starts}–${t.ends}</span>`;
    return poate(t.space_id) ? `<button class="ac-rand ot-t" type="button" data-ot-tura="${t.id}">${h}</button>` : `<div class="ac-rand ot-t">${h}</div>`; };
  const locul = id => { const T = d.ture.filter(t => t.day === OT.zi && t.space_id === id).sort((a, b) => a.starts.localeCompare(b.starts) || a.ends.localeCompare(b.ends));
    return T.length ? `<div class="ac-lista">${T.map(tura).join('')}</div>` : '<div class="ac-lista"><p class="ot-gol">Nicio tură pusă.</p></div>'; };
  function deseneaza() {
    const toate = OT.loc === 'toate', z = OT.zi, pun = toate ? ALE.length > 0 : poate(OT.loc);
    const liberi = pun ? d.oameni.filter(o => toate ? !tureOm(o.user_id, z).length : o.acasa === OT.loc && !tureOm(o.user_id, z).some(t => t.space_id === OT.loc)) : [];
    const sub = o => { const t = tureOm(o.user_id, z)[0], p = pont(o.user_id, z)[0]; return [rolName(o.rol), t ? `la ${numeL(t.space_id)}, ${t.starts}–${t.ends}` : p && `clock-in ${p.in}, fără tură`].filter(Boolean).join(' · '); };
    box.innerHTML = `<div class="ot">${orarVederi('orar', toate ? '' : OT.loc, d.luni)}
      <select class="field ot-loc" id="otLoc" aria-label="Locația">${L.map(l => `<option value="${esc(l.id)}" ${l.id === OT.loc ? 'selected' : ''}>${esc(l.nume)}</option>`).join('')}<option value="toate" ${toate ? 'selected' : ''}>Toate locațiile</option></select>
      <div class="ot-sapt"><button type="button" data-ot-sapt="-7" aria-label="Săptămâna dinainte">‹</button><b>${otSapt(zile[0], zile[6])}</b><button type="button" data-ot-sapt="7" aria-label="Săptămâna următoare">›</button></div>
      <div class="ot-zile" role="group" aria-label="Ziua">${zile.map((x, i) => `<button type="button" data-ot-zi="${x}" class="${x === d.azi ? 'azi' : ''}" aria-pressed="${x === z}" aria-label="${esc(otZiua(x))}, ${numar(x)} în orar"><small>${ZI_SCURT[i]}</small><b>${+x.slice(8)}</b><i>${numar(x) || '–'}</i></button>`).join('')}</div>
      <div id="otZi"><h2 class="ot-h">${esc(otZiua(z))}${z === d.azi ? ' · azi' : ''}</h2>
      ${toate ? L.map(l => `<h3 class="ac-et">${esc(l.nume)}</h3>${locul(l.id)}`).join('') : locul(OT.loc)}
      ${pun ? (liberi.length ? `<h3 class="ac-et">Fără tură</h3><div class="ac-lista">${liberi.map(o => `<button class="ac-rand ot-om" type="button" data-ot-om="${esc(o.user_id)}"><b>${esc(o.nume)}<small>${esc(sub(o))}</small></b></button>`).join('')}</div>` : '')
        + (toate ? '' : '<button class="ac-btn ac-nu" type="button" data-ot-alt>Adaugă alt om</button>') : '<p class="ot-nota">Turele de aici le schimbă cine face programul locației.</p>'}</div>
      <div class="ac-lista ot-jos"><button class="ac-rand" type="button" data-ot-acum><b>Cine e în tură acum</b></button>${ALE.length ? '<button class="ac-rand" type="button" data-ot-copiaza><b>Copiază săptămâna trecută</b></button>' : ''}</div></div>`;
  }
  const alegeZi = z => { if (!zile.includes(z)) { location.hash = adresa({ luni: luniDin(z), zi: z }); return; } OT.zi = z; history.replaceState(null, '', adresa()); deseneaza(); };
  const dinTrecut = () => (OT.trecut[SB_USER_ID + d.luni] || {}).ture || [];
  // Tura nouă: un singur lucru pe ecran. Începe, termină, zilele. Locul se întreabă numai când pagina arată toate locațiile.
  function pasi(o) {
    const zi = OT.zi, v = { loc: OT.loc !== 'toate' && poate(OT.loc) ? OT.loc : ALE.length === 1 ? ALE[0].id : '', a: '', b: '', zile: new Set([zi]), opens: false, closes: false };
    const PASI = v.loc ? ['a', 'b', 'zile'] : ['loc', 'a', 'b', 'zile'], INTREB = { loc: 'Unde lucrează?', a: 'La ce oră începe?', b: 'La ce oră termină?', zile: 'În ce zile?' };
    let i = 0, alta = false;
    const f = acFoaie(o.nume, '<form class="ot-f ot-p" autocomplete="off" novalidate></form>', { clasa: 'ot-foaie' }), fr = f.el.querySelector('form');
    const er = m => { fr.querySelector('.err').textContent = m || ''; };
    const camp = (n, x) => `<input class="field ot-cand" type="time" name="${n}" value="${x}" aria-label="${INTREB[n]}"><p class="err" role="alert"></p><button class="ac-btn" type="submit">Mai departe</button>`;
    const ore = n => { const O = otCand([...d.ture, ...dinTrecut()], o.user_id, v.loc, n === 'b' ? v.a : ''); if (v[n] && !O.includes(v[n])) O.push(v[n]);
      return alta || !O.length ? camp(n, v[n]) : `<div class="ot-ore">${O.sort().map(h => `<button type="button" data-ora="${h}" aria-pressed="${v[n] === h}">${h}</button>`).join('')}</div><button class="ac-btn2" type="button" data-alta>Altă oră</button><p class="err" role="alert"></p>`; };
    const corp = { a: () => ore('a'), b: () => ore('b'),
      loc: () => `<div class="ac-lista">${ALE.map(l => `<button class="ac-rand" type="button" data-loc="${esc(l.id)}"><b>${esc(l.nume)}</b></button>`).join('')}</div>`,
      zile: () => `<div class="ot-si" role="group" aria-label="Zilele">${zile.map((z, k) => { const are = z !== zi && tureOm(o.user_id, z).length; return `<label><input type="checkbox" name="zi" value="${z}" ${v.zile.has(z) ? 'checked' : ''} ${are ? 'disabled' : ''} aria-label="${esc(otZiua(z))}${are ? ', are deja tură' : ''}"><span>${ZI_SCURT[k]}<small>${are ? 'are' : +z.slice(8)}</small></span></label>`; }).join('')}</div>
        <div class="ot-doi">${[['opens', 'Deschide'], ['closes', 'Închide']].map(([n, t]) => `<label class="ot-bifa"><input type="checkbox" name="${n}" ${v[n] ? 'checked' : ''}><span>${t}</span></label>`).join('')}</div><p class="err" role="alert"></p><button class="ac-btn" type="submit">Pune în orar</button>` };
    const arata = () => { const ales = [v.loc && numeL(v.loc), v.a && (v.b ? `${v.a}–${v.b}` : `de la ${v.a}`)].filter(Boolean).join(' · ');
      fr.innerHTML = `<p class="ot-nota">${esc(ales)}</p><h3 class="ot-intreb" tabindex="-1">${INTREB[PASI[i]]}</h3>${corp[PASI[i]]()}${i || alta ? '<button class="ac-btn2" type="button" data-inapoi>Înapoi</button>' : ''}`;
      fr.querySelector('.ot-intreb').focus({ preventScroll: true }); };
    const mergi = k => { i = k; alta = false; arata(); };
    const pune = (n, h) => { if (!h) return er('Alege ora.'); if (n === 'b' && h <= v.a) return er(`Trebuie să fie după ${v.a}.`); v[n] = h; if (n === 'a' && v.b && v.b <= h) v.b = ''; mergi(i + 1); };
    fr.addEventListener('input', () => er());
    fr.addEventListener('change', e => { const x = e.target; if (x.name === 'zi') v.zile[x.checked ? 'add' : 'delete'](x.value); else if (x.type === 'checkbox') v[x.name] = x.checked; });
    fr.addEventListener('click', e => { const q = s => e.target.closest(s); let x;
      if (x = q('[data-ora]')) pune(PASI[i], x.dataset.ora); else if (x = q('[data-loc]')) { v.loc = x.dataset.loc; mergi(i + 1); }
      else if (q('[data-alta]')) { alta = true; arata(); fr.querySelector('.ot-cand').focus(); }
      else if (q('[data-inapoi]')) { if (alta) mergi(i); else mergi(i - 1); } });
    fr.onsubmit = async e => { e.preventDefault(); const n = PASI[i]; if (n !== 'zile') { const c = fr.querySelector('.ot-cand'); return c && pune(n, c.value); }
      if (!v.zile.size) return er('Alege cel puțin o zi.');
      const B = [...fr.querySelectorAll('button')], b = fr.querySelector('[type=submit]'), Z = [...v.zile].sort(); B.forEach(x => { x.disabled = true; }); b.textContent = 'Se salvează…';
      const r = await SB.rpc('orar_pune', { p: { user_id: o.user_id, space_id: v.loc, day: Z[0], starts: v.a, ends: v.b, opens: v.opens, closes: v.closes, note: '', zile: Z } }).then(x => x, () => ({ error: { message: 'Nu s-a salvat. Verifică internetul și încearcă din nou.' } }));
      if (r.error) { B.forEach(x => { x.disabled = false; }); b.textContent = 'Pune în orar'; er(r.error.message || 'Nu s-a salvat. Încearcă din nou.'); return; }
      f.inchide(); toast(r.data > 1 ? `${r.data} ture puse.` : 'Tura e pusă.'); if (document.querySelector('.ot')) reia(); };
    arata(); if (OT.vine) OT.vine.then(() => { const c = fr.querySelector('.ot-cand'); if (fr.isConnected && PASI[i] === 'a' && !alta && !(c && c.value)) arata(); });   // turele din săptămâna trecută pot ajunge după deschidere
  }
  function forma(o, t) {
    const zi = OT.zi, loc0 = t.space_id;
    const f = acFoaie(o.nume, `<form class="ot-f" autocomplete="off" novalidate><p class="ot-nota">${esc(otZiua(zi))}${o.rol ? ' · ' + esc(rolName(o.rol)) : ''}${t.de ? ` · pusă de ${esc(t.de)}` : ''}</p>
      ${ALE.length > 1 ? `<label>Locația<select class="field" name="space_id">${ALE.map(l => `<option value="${esc(l.id)}" ${l.id === loc0 ? 'selected' : ''}>${esc(l.nume)}</option>`).join('')}</select></label>` : `<input type="hidden" name="space_id" value="${esc(loc0)}">`}
      <div class="ot-ore"></div>
      <div class="ot-doi"><label>De la<input class="field" type="time" name="starts" value="${t.starts}"></label><label>Până la<input class="field" type="time" name="ends" value="${t.ends}"></label></div>
      <div class="ot-doi"><label class="ot-bifa"><input type="checkbox" name="opens" ${t.opens ? 'checked' : ''}><span>Deschide</span></label><label class="ot-bifa"><input type="checkbox" name="closes" ${t.closes ? 'checked' : ''}><span>Închide</span></label></div>
      <details class="ot-nt" ${t.note ? 'open' : ''}><summary>Notă</summary><input class="field" name="note" maxlength="120" aria-label="Notă" value="${esc(t.note || '')}"></details>
      <p class="err" role="alert"></p><button class="ac-btn" type="submit">Salvează</button><button class="ac-btn2 cd-nu" type="button" data-ot-scoate>Scoate tura</button></form>`, { clasa: 'ot-foaie' });
    const fr = f.el.querySelector('form'), el = fr.elements, er = fr.querySelector('.err'), buton = fr.querySelector('[type=submit]');
    const ore = () => { const O = otOre([...d.ture, ...dinTrecut()], o.user_id, el.space_id.value);
      fr.querySelector('.ot-ore').innerHTML = O.map(([a, b]) => `<button type="button" data-ore="${a}|${b}" aria-pressed="${el.starts.value === a && el.ends.value === b}">${a}–${b}</button>`).join(''); };
    ore(); if (OT.vine) OT.vine.then(() => fr.isConnected && ore());   // turele din săptămâna trecută pot ajunge după deschidere
    fr.addEventListener('input', e => { er.textContent = ''; if (['starts', 'ends', 'space_id'].includes(e.target.name)) ore(); });
    const lucreaza = (da, b, text) => { buton.disabled = da; const s = fr.querySelector('[data-ot-scoate]'); if (s) s.disabled = da; b.textContent = text; };
    const cere = async (fn, p, b, text, gata) => { const inainte = b.textContent; lucreaza(true, b, text); const r = await SB.rpc(fn, p).then(x => x, () => ({ error: { message: 'Nu s-a salvat. Verifică internetul și încearcă din nou.' } }));
      if (r.error) { lucreaza(false, b, inainte); er.textContent = r.error.message || 'Nu s-a salvat. Încearcă din nou.'; er.scrollIntoView({ block: 'nearest' }); return; } f.inchide(); toast(gata(r.data)); if (document.querySelector('.ot')) reia(); };
    fr.addEventListener('click', e => { const h = e.target.closest('[data-ore]'), s = e.target.closest('[data-ot-scoate]');
      if (h) { [el.starts.value, el.ends.value] = h.dataset.ore.split('|'); er.textContent = ''; ore(); }
      if (s) { if (!s.dataset.sigur) { s.dataset.sigur = 1; s.textContent = 'Apasă din nou ca să o scoți'; return; } cere('orar_sterge', { p_id: t.id }, s, 'Se scoate…', () => 'Tura e scoasă.'); } });
    fr.onsubmit = e => { e.preventDefault(); if (!el.starts.value || !el.ends.value) { er.textContent = 'Pune ora de început și ora de sfârșit.'; return; } if (el.ends.value <= el.starts.value) { er.textContent = 'Ora de sfârșit trebuie să fie după cea de început.'; return; }
      const p = { user_id: o.user_id, space_id: el.space_id.value, day: zi, starts: el.starts.value, ends: el.ends.value, opens: el.opens.checked, closes: el.closes.checked, note: el.note.value.trim(), id: t.id };
      cere('orar_pune', { p }, buton, 'Se salvează…', () => 'Tura e schimbată.'); };
  }
  function altOm() {
    const O = d.oameni.filter(o => !tureOm(o.user_id, OT.zi).some(t => t.space_id === OT.loc) && o.acasa !== OT.loc);
    const f = acFoaie('Alege omul', `<input class="field" type="search" id="otCauta" placeholder="Caută un nume" aria-label="Caută un nume" autocomplete="off"><div class="ac-lista ot-alege">${O.map(o => { const t = tureOm(o.user_id, OT.zi)[0];
      return `<button class="ac-rand" type="button" data-om="${esc(o.user_id)}" data-q="${esc(plNorm(o.nume + ' ' + rolName(o.rol)))}"><b>${esc(o.nume)}<small>${esc([rolName(o.rol), t ? `la ${numeL(t.space_id)}, ${t.starts}–${t.ends}` : o.acasa && numeL(o.acasa)].filter(Boolean).join(' · '))}</small></b></button>`; }).join('') || '<p class="ot-gol">Toți oamenii sunt deja în listă.</p>'}</div>`, { clasa: 'ot-foaie' });
    f.el.querySelector('#otCauta').oninput = e => { const q = plNorm(e.target.value.trim()); f.el.querySelectorAll('[data-q]').forEach(r => { r.hidden = !!q && !r.dataset.q.includes(q); }); };
    f.el.addEventListener('click', e => { const b = e.target.closest('[data-om]'); if (b) pasi(om(b.dataset.om)); });
  }
  function copiaza() {
    const f = acFoaie('Copiază săptămâna trecută', `<p class="ac-text">Turele din ${otSapt(actZi(d.luni, -7), actZi(d.luni, -1))} intră și în ${otSapt(zile[0], zile[6])}, ${doarAle ? 'numai la ' + esc(ALE.map(l => l.nume).join(', ')) : 'la toate locațiile'}. Ce e deja pus rămâne.</p><p class="err" role="alert"></p><button class="ac-btn" type="button" data-da>Copiază</button>`);
    f.el.querySelector('[data-da]').onclick = async e => { const b = e.target; b.disabled = true; b.textContent = 'Se copiază…'; const { data, error } = await SB.rpc('orar_copiaza', { p_luni: d.luni }).then(x => x, () => ({ error: {} }));
      if (error) { b.disabled = false; b.textContent = 'Copiază'; f.el.querySelector('.err').textContent = error.message || 'Nu s-a copiat. Încearcă din nou.'; return; } f.inchide(); toast(data ? `${data} ture copiate.` : 'Nu era nimic de copiat.'); reia(); };
  }
  box.onchange = e => { if (e.target.id !== 'otLoc') return; OT.loc = e.target.value; try { localStorage.setItem('mm-loc-orar', OT.loc); } catch (x) {} history.replaceState(null, '', adresa()); deseneaza(); document.getElementById('otLoc').focus({ preventScroll: true }); };
  box.onclick = e => { const q = s => e.target.closest(s); let b;
    if (b = q('[data-ot-zi]')) { alegeZi(b.dataset.otZi); const n = box.querySelector(`[data-ot-zi="${OT.zi}"]`); if (n) n.focus({ preventScroll: true }); }
    else if (b = q('[data-ot-sapt]')) alegeZi(actZi(OT.zi, +b.dataset.otSapt));
    else if (b = q('[data-ot-tura]')) { const t = d.ture.find(x => String(x.id) === b.dataset.otTura); if (t) forma(om(t.user_id), t); }
    else if (b = q('[data-ot-om]')) pasi(om(b.dataset.otOm));
    else if (q('[data-ot-alt]')) altOm(); else if (q('[data-ot-acum]')) orarAcum(); else if (q('[data-ot-copiaza]')) copiaza(); };
  // Ziua se schimbă și trăgând lista într-o parte.
  let x0 = null, y0 = 0; box.ontouchstart = e => { x0 = e.touches.length === 1 && e.target.closest('#otZi') ? e.touches[0].clientX : null; y0 = e.touches[0].clientY; };
  box.ontouchend = e => { if (x0 === null) return; const dx = e.changedTouches[0].clientX - x0, dy = e.changedTouches[0].clientY - y0; x0 = null; if (Math.abs(dx) > 70 && Math.abs(dx) > 2 * Math.abs(dy)) alegeZi(actZi(OT.zi, dx < 0 ? 1 : -1)); };
  deseneaza();
  const cheie = SB_USER_ID + d.luni; if (!OT.trecut[cheie]) { OT.trecut[cheie] = {}; OT.vine = SB.rpc('orar_saptamana', { p_luni: actZi(d.luni, -7) }).then(r => { if (r.error) delete OT.trecut[cheie]; else OT.trecut[cheie] = r.data; }, () => { delete OT.trecut[cheie]; }); }
  if (params.acum) orarAcum();
}
