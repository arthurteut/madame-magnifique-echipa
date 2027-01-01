// ---------- Ghidul meu: ce fac, de ce răspund, pe cine anunț ----------
// O singură citire (ghidul_meu): fiecare primește numai rolurile lui. Conducerea schimbă textele la #/ghiduri; dreptul îl verifică baza.
let GH = null, GH_TAB = 'anunt', GH_CATRE = null, GE = null;
const GH_TABURI = [['fac', 'Ce fac', 'Ce fac eu'], ['raspund', 'Răspund de', 'Pentru ce răspund direct'], ['anunt', 'Pe cine anunț', 'Pe cine anunț']];
const ghLipsaMigrare = e => /PGRST20|42883|schema cache|does not exist/i.test((e.code || '') + ' ' + (e.message || '')), ghLat = () => matchMedia('(min-width: 1100px)').matches, ghEditor = () => !!ME && areRol('GM');
const ghAntet = (sus, titlu, inapoi) => `<section class="band gh-band"><div class="wrap"><a class="gh-inapoi" href="${inapoi[0]}"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M15 5l-7 7 7 7"/></svg>${inapoi[1]}</a><p id="ghRoluri">${esc(sus)}</p><h1 id="ghRegula">${esc(titlu)}</h1></div></section>`;
function viewGhidulMeu() {
  if (GH && GH.uid !== SB_USER_ID) GH = null; GH_TAB = 'anunt'; setTimeout(ghIncarca, 0);
  return `<div class="gh" id="gh">${ghAntet('Ghidul meu', 'Se încarcă…', ['#/acum', 'Acum'])}
    <div class="gh-taburi" role="tablist" aria-label="Ghidul meu">${GH_TABURI.map(([k, n]) => `<button type="button" role="tab" id="ghT-${k}" aria-controls="ghC-${k}" aria-selected="${GH_TAB === k}" data-gh-tab="${k}">${n}</button>`).join('')}</div>
    <div class="gh-corp">${GH_TABURI.map(([k, , n]) => `<section class="gh-col ${GH_TAB === k ? '' : 'gh-alt'}" id="ghC-${k}" role="tabpanel" aria-labelledby="ghT-${k}"><h2>${n}</h2><div data-gh-col="${k}"></div></section>`).join('')}</div>${ghEditor() ? '<p class="gh-jos"><a class="gh-leg" href="#/ghiduri">Schimbă ghidurile rolurilor</a></p>' : ''}</div>`;
}
async function ghIncarca() {
  if (GH) ghDeseneaza(); const uid = SB_USER_ID; let d = null, er = null;
  try { d = await cuTimp(clCheama('ghidul_meu', {})); } catch (e) { er = e; if (!ghLipsaMigrare(e)) console.error('Ghidul meu:', e); }
  if (!document.getElementById('gh') || uid !== SB_USER_ID) return;
  if (d) GH = { ...d, uid }; else if (!GH) return ghMesaj(ghLipsaMigrare(er) ? 'Ghidul nu e pornit încă.' : 'Ghidul nu s-a putut încărca.', !ghLipsaMigrare(er));
  ghDeseneaza();
}
function ghMesaj(text, reia) {
  document.getElementById('ghRegula').textContent = text;
  document.querySelectorAll('[data-gh-col]').forEach(x => { x.innerHTML = reia && x.dataset.ghCol === GH_TAB ? '<button class="ac-btn" type="button" data-gh-reia>Încearcă din nou</button>' : ''; });
}
const ghLucru = x => `<details class="gh-rand" ${ghLat() ? 'open' : ''}><summary><b>${esc(x.text)}</b><small>${esc(ghCand(x))}</small></summary>${x.verificare ? `<p>Se verifică: ${esc(ghCrede(x.verificare))}</p>` : ''}</details>`;
const ghSituatie = x => { const i = GH.anunt.indexOf(x); return `<div class="gh-rand gh-anunt"><div><span>${x.urgent ? '<em>Urgent</em> · ' : ''}${esc(x.daca)}</span><b>${esc(ghNume(x.oameni))}</b><small>${esc(ghFunctii(x.oameni))}</small></div><a href="#/scrie?ghid=${i}" data-gh-scrie="${i}" aria-label="Scrie despre: ${esc(x.daca)}">${picto('mesaje')}</a></div>`; };
function ghDeseneaza() {
  const roluri = (GH.coduri || []).map((c, i) => ghRol(c, GH.roluri[i])); document.getElementById('ghRoluri').textContent = ['Ghidul meu', ...roluri].join(' · ');
  if (!GH.regula && !GH.fac.length && !GH.raspund.length && !GH.anunt.length) return ghMesaj('Rolul tău nu are încă un ghid.', false);
  document.getElementById('ghRegula').textContent = GH.regula || 'Ghidul meu';
  for (const [k] of GH_TABURI) { const g = ghGrupe(GH[k]), f = k === 'anunt' ? ghSituatie : ghLucru;
    document.querySelector(`[data-gh-col="${k}"]`).innerHTML = g.sus.length ? `<div class="ac-bloc">${g.sus.map(f).join('')}${g.alt.length ? `<details class="gh-restul"><summary><span>${esc(g.titlu)}</span><i>${g.alt.length}</i></summary>${g.alt.map(f).join('')}</details>` : ''}</div>` : '<p class="gh-gol">Nimic aici.</p>'; }
}
// „Scrie un mesaj” pornește cu oamenii din ghid; omul scrie, vede cui pleacă și trimite.
const ghCatre = params => { GH_CATRE = params.ghid !== undefined && GH && GH.uid === SB_USER_ID && GH.anunt[+params.ghid] || null; return GH_CATRE; };
function ghPentruMesaj() {
  const g = GH_CATRE; if (!g) return null; const id = g.oameni.map(o => o.id).filter(x => MJ.oameni.some(o => o.id === x)); if (!id.length) return null;
  return { fel: 'om', propus: 'om', rol: null, catre: id.length === 1 ? id[0] : null, dintre: id.length === 1 ? [] : id, ...(g.urgent ? { urgent: true } : {}) };
}

// ---------- Ghidurile rolurilor: pagina conducerii ----------
function viewGhiduri(params) {
  if (GE && GE.uid !== SB_USER_ID) GE = null; const rol = params.r || (GE && GE.rol) || 'RL'; if (!GE || GE.rol !== rol) GE = { uid: SB_USER_ID, rol, d: GE && GE.d }; setTimeout(geIncarca, 0);
  return `<div class="gh ge" id="ge">${ghAntet('Ce schimbi aici se vede imediat la oamenii cu rolul acesta.', 'Ghidurile rolurilor', ['#/ghidul-meu', 'Ghidul meu'])}<div class="ge-corp"><div id="geRoluri"></div><div id="geRanduri"><p class="gh-gol">Se încarcă…</p></div></div></div>`;
}
async function geIncarca() {
  const g = GE; try { const d = await cuTimp(clCheama('ghid_editor', { p_rol: g.rol })); if (GE !== g) return; g.d = d; g.pentru = g.rol; g.er = ''; } catch (e) { if (GE !== g) return; if (!ghLipsaMigrare(e)) console.error('Ghidurile rolurilor:', e); g.er = ghLipsaMigrare(e) ? 'Ghidul nu e pornit încă.' : 'Ghidurile nu s-au putut încărca.'; }
  if (document.getElementById('ge')) geDeseneaza();
}
const geOameni = n => n === 1 ? '1 om' : `${n} oameni`, geRol = c => { const r = GE.d.roluri.find(x => x.cod === c); return ghRol(c, r && r.nume); };
function geDeseneaza() {
  const g = GE, L = document.getElementById('geRanduri'), R = document.getElementById('geRoluri');
  if (g.er && !(g.d && g.pentru === g.rol)) { L.innerHTML = `<p class="gh-gol">${esc(g.er)}</p><button class="ac-btn" type="button" data-ge="reia">Încearcă din nou</button>`; return; }
  const roluri = g.d.roluri.filter(r => r.oameni || r.randuri || r.cod === g.rol);
  R.innerHTML = `<label class="ge-alege"><span class="sr-only">Rolul</span><select class="field" id="geRol">${roluri.map(r => `<option value="${esc(r.cod)}" ${r.cod === g.rol ? 'selected' : ''}>${esc(ghRol(r.cod, r.nume))} · ${geOameni(r.oameni)}</option>`).join('')}</select></label>
    <nav class="ge-roluri" aria-label="Rolurile">${roluri.map(r => `<a href="#/ghiduri?r=${enc(r.cod)}" ${r.cod === g.rol ? 'aria-current="true"' : ''}><span>${esc(ghRol(r.cod, r.nume))}</span><small>${geOameni(r.oameni)}</small></a>`).join('')}</nav>`;
  if (g.pentru !== g.rol) { L.innerHTML = '<p class="gh-gol">Se încarcă…</p>'; return; }
  const dr = r => r.fel === 'anunt' ? r.catre.map(geRol).join(', ') : r.sursa === 'propunere' ? 'propunere' : '';
  L.innerHTML = `${g.d.atentie.length ? `<details class="ge-atentie"><summary>${g.d.atentie.length === 1 ? 'Un lucru de hotărât' : `${g.d.atentie.length} lucruri de hotărât`}</summary><ul>${g.d.atentie.map(x => `<li>${esc(x)}</li>`).join('')}</ul></details>` : ''}
    ${GH_FEL.map(([k, n, max]) => { const r = g.d.randuri.filter(x => x.fel === k); return `<section><h2>${n}</h2><div class="ac-bloc">${r.map(x => `<button class="ge-rand" type="button" data-ge="rand" data-id="${x.id}"><span>${x.urgent ? '<em>Urgent</em> · ' : ''}${esc(x.text)}</span><small>${esc(dr(x))}</small></button>`).join('')}${r.length < max ? `<button class="ge-rand ge-nou" type="button" data-ge="nou" data-fel="${k}"><span>Adaugă</span></button>` : ''}</div></section>`; }).join('')}`;
}
const GE_UNDE = [['loc', 'Din locul meu'], ['sectie', 'Din secția mea'], ['oriunde', 'Toți cu rolul']];
document.addEventListener('change', e => { if (e.target.id === 'geRol') location.hash = '#/ghiduri?r=' + enc(e.target.value); });
document.addEventListener('click', e => {
  const t = e.target.closest && e.target.closest('[data-gh-tab], [data-gh-reia], [data-ge]'); if (!t) return; const x = t.dataset;
  if (x.ghTab) { GH_TAB = x.ghTab; document.querySelectorAll('[data-gh-tab]').forEach(b => { const da = b.dataset.ghTab === GH_TAB; b.setAttribute('aria-selected', da); document.getElementById('ghC-' + b.dataset.ghTab).classList.toggle('gh-alt', !da); }); return; }
  if (x.ghReia !== undefined) return ghIncarca();
  if (x.ge === 'reia') return geIncarca();
  if (x.ge === 'rand') return boGhid(GE.d.randuri.find(y => y.id === +x.id));
  if (x.ge === 'nou') boGhid({ fel: x.fel, text: '', cand: '', cat: '', verificare: '', catre: [], rezerva: ['GM'], unde: 'oriunde', urgent: false });
});
