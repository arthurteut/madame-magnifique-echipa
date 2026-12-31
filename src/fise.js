// ---------- Fișele magazinului (#/fise-magazin): curățenia, recepția pâinii, bonul de patiserie. Un singur lucru pe ecran, apoi Done ----------
// Cuvintele și pașii: src/fise-motor.js; pașii de completat: src/pasi.js. Baza (0102) spune cine scrie și socotește diferența.
let FM = { are: false, locuri: [], loc: null, f: null, d: null, dus: new Set() };
const fmVerifica = async () => { FM = { are: await SB.rpc('fm_locuri', {}).then(r => !r.error && Array.isArray(r.data), () => false), locuri: [], loc: null, f: null, d: null, dus: new Set() }; };
const fmVede = () => FM.are && (rnVede() || areRol('GM')), fmMeniu = a => fmVede() ? [['Fișele magazinului', '#/fise-magazin', a === 'fise-magazin']] : [];
const fmRand = () => FM.are && rnVede() ? `<a class="ac-scrie" href="#/fise-magazin">${picto('lista')}<span>Fișele magazinului</span></a>` : '';
const fmUrl = (f, s = FM.loc) => `#/fise-magazin?s=${enc(s)}${f ? '&f=' + f : ''}`, fmScrie = () => FM.d && FM.d.drept !== 'vede', fmEl = () => document.getElementById('fm');
function viewFise(params) {
  if (params.s && params.s !== FM.loc) { FM.loc = params.s; FM.d = null; } FM.f = params.f === 'curatenie' || FM_FISE[params.f] ? params.f : null; PS = null; setTimeout(fmIncarca, 0);
  return `${acBanda(FM.f ? FM.f === 'curatenie' ? 'Curățenie' : FM_FISE[FM.f].nume : 'Fișele magazinului', '<p class="ac-unde" id="psSus"></p>', 'h1')}<div class="ac lp" id="fm"><p class="ac-text">Se încarcă…</p></div>`;
}
const fmMesaj = (t, reia) => { const el = fmEl(); if (el) el.innerHTML = `<div class="ac-bloc"><div class="ac-card"><p class="ac-text">${esc(t)}</p>${reia ? '<button class="ac-btn" type="button" data-fm="reia">Încearcă din nou</button>' : ''}</div></div>`; };
async function fmIncarca() {
  if (!fmEl()) return; const f = FM.f;
  try {
    FM.locuri = await cuTimp(clCheama('fm_locuri', {})); if (!FM.locuri.length) return fmMesaj('Fișele se deschid după ce începi tura în magazin.');
    if (!FM.locuri.some(l => l.id === FM.loc)) { FM.loc = (FM.locuri.find(l => l.id === locCurenta()) || FM.locuri[0]).id; FM.d = null; }
    const s = FM.loc, d = await cuTimp(clCheama('fm_ecran', { p_space: s })); if (s !== FM.loc || f !== FM.f || !fmEl()) return; FM.d = d;
    for (const c of d.curatenie) if (FM.dus.has(c.id)) c.gata = !c.gata;      // o bifă încă pe drum nu dispare de pe ecran
    if (!PS || !document.getElementById('psForm')) fmArata();
  } catch (e) { console.error('Fișe:', e); if (!FM.d) fmMesaj(acEroare(e), true); else toast(acEroare(e), true); }
}
const fmSus = (...t) => { const e = document.getElementById('psSus'); if (e) e.textContent = [FM.d.loc, ziUman(FM.d.zi), ...t].filter(Boolean).join(' · '); };
function fmArata() {
  const el = fmEl(), d = FM.d; if (!el || !d) return; if (FM.f === 'curatenie') return fmCuratenie(el); if (FM.f) return fmFisa(el); fmSus();
  el.innerHTML = `${FM.locuri.length > 1 ? `<div class="mj-chips lp-chips" role="group" aria-label="Magazinul">${FM.locuri.map(l => `<a href="${fmUrl('', l.id)}" ${l.id === FM.loc ? 'aria-current="true"' : ''}>${esc(l.nume)}</a>`).join('')}</div>` : ''}<div class="ac-bloc">${[['curatenie', 'Curățenie'], ...Object.entries(FM_FISE).map(([k, x]) => [k, x.nume])].map(([k, n]) => `<a class="ac-rand" href="${fmUrl(k)}"><b>${n}<small>${fmStare(d, k)}</small></b></a>`).join('')}</div>`;
}
// ----- Curățenia: primul lucru nefăcut; toată lista rămâne la îndemână, pentru cine face altă zonă -----
function fmCuratenie(el) {
  const d = FM.d, c = fmCurat(d), w = fmScrie(), C = d.curatenie, desch = !!el.querySelector('.fm-lista[open]'), card = (cheie, t, corp) => `<div class="ac-card ps" data-mv="fm" data-mv-h data-mv-v="${cheie}"><h2 id="psTitlu" tabindex="-1">${esc(t)}</h2>${corp}</div>`; fmSus(c.nr ? `pasul ${c.nr} din ${c.din}` : '');
  const sus = c.fel === 'zona' ? card('z' + c.zona, FM_ZONE[c.zona][1], '<div class="mj-chips ps-chips"><button type="button" data-fm="zona" data-v="1">Da</button><button type="button" data-fm="zona" data-v="">Nu</button></div>')
    : c.fel === 'pas' && w ? card('p' + c.x.id, c.x.titlu, `<p>${esc([FM_ZONE[c.x.zona][0], FM_RITM[c.x.ritm]].filter(Boolean).join(' · '))}</p><button class="ac-btn" type="button" data-fm="bifa" data-v="${c.x.id}">Done</button>`)
      : card(c.fel, { stabilit: 'Lista e de stabilit', nimic: 'Nimic de făcut azi', gata: 'Totul e curat', pas: `Împreună au făcut ${c.nr - 1} din ${c.din}` }[c.fel], c.fel === 'stabilit' ? '<p>Responsabilul spune ce are magazinul.</p>' : '');
  const zone = d.drept === 'sef' && c.fel !== 'zona' ? `<details class="ac-bloc lp-det"><summary class="ac-rand"><b>Ce are magazinul</b></summary>${d.zone.map(z => `<button type="button" class="ac-rand" data-fm="schimba" data-v="${z.zona}" aria-pressed="${z.are}"><b>${FM_ZONE[z.zona][0]}</b><span>${z.are ? 'Da' : 'Nu'}</span></button>`).join('')}</details>` : '';
  const html = `<div class="ac-bloc" id="ps">${sus}</div>${C.length && c.fel !== 'zona' ? `<details class="ac-bloc lp-det fm-lista" ${desch ? 'open' : ''}><summary class="ac-rand"><b>Toată lista</b></summary>${C.map(x => { const t = `<b>${esc(x.titlu)}<small>${esc([FM_ZONE[x.zona][0], x.gata ? x.gata_de : ''].filter(Boolean).join(' · '))}</small></b><i class="fm-b" aria-hidden="true">${x.gata ? '✓' : ''}</i>`; return w && (!x.gata || x.al_meu || d.drept === 'sef') ? `<button type="button" class="ac-rand" data-fm="bifa" data-v="${x.id}" aria-pressed="${x.gata}">${t}</button>` : `<div class="ac-rand">${t}</div>`; }).join('')}</details>` : ''}${zone}`;
  const ps = el.querySelector('#ps'); if (ps && el.querySelector('[data-mv="fm"]')) { mvPune(ps, sus, 1); const t = document.createElement('div'); t.innerHTML = html; t.firstElementChild.remove(); while (ps.nextSibling) ps.nextSibling.remove(); ps.after(...t.childNodes); } else el.innerHTML = html;
}
async function fmBifa(id) {      // răspunde pe loc, salvează în spate; la eroare revine și spune de ce
  const x = FM.d.curatenie.find(c => String(c.id) === id); if (!x || FM.dus.has(x.id)) return; const vechi = { ...x }, loc = FM.loc, da = !x.gata; FM.dus.add(x.id); Object.assign(x, { gata: da, gata_de: da ? numeScurt() : null, al_meu: da }); vibreaza(); fmArata();
  try { await cuTimp(clCheama('fm_curat', { p_space: loc, p_punct: x.id, p_facut: da })); }
  catch (e) { console.error('Curățenie:', e); vibreaza([40, 60, 40]); toast(acEroare(e), true); const a = FM.d && FM.loc === loc && FM.d.curatenie.find(c => c.id === x.id); if (a) Object.assign(a, vechi); } finally { FM.dus.delete(x.id); if (FM.f === 'curatenie' && fmEl()) fmArata(); }
}
async function fmZona(b, zona, are) {
  if (FM.pleaca) return; FM.pleaca = true; for (const x of b.parentElement.querySelectorAll('button')) x.disabled = true; vibreaza();
  try { await cuTimp(clCheama('fm_zona', { p_space: FM.loc, p_zona: zona, p_are: are })); await fmIncarca(); } catch (e) { console.error('Zonă:', e); toast(acEroare(e), true); fmArata(); } finally { FM.pleaca = false; }
}
// ----- Recepția pâinii și bonul de patiserie -----
function fmFisa(el) {
  const d = FM.d, f = FM_FISE[FM.f], L = d.produse.filter(p => p.fisa === FM.f), A = d.azi.filter(a => a.fisa === FM.f); fmSus();
  el.innerHTML = `${fmScrie() && L.length ? `<div class="ac-bloc" id="ps"><div class="ac-card ps"><h2 id="psTitlu" tabindex="-1">${A.length ? 'Scris azi' : f.nume}</h2><button class="ac-btn" type="button" data-fm="incepe">${A.length ? 'Mai scrie una' : 'Începe'}</button></div></div>` : `<div class="ac-bloc"><div class="ac-card ps"><h2>${!L.length ? 'Lista de produse e de stabilit' : A.length ? 'Scris azi' : 'Nescris azi'}</h2></div></div>`}
    ${A.map(a => { const n = a.linii.filter(l => +l.diferenta).length; return `<details class="ac-bloc lp-det"><summary class="ac-rand"><b>${new Date(a.la).toLocaleTimeString('ro-RO', { hour: '2-digit', minute: '2-digit', timeZone: 'Europe/Bucharest' })}<small>${esc(a.de)}</small></b><span class="${n ? 'fm-dif' : ''}">${n ? n === 1 ? 'o diferență' : n + ' diferențe' : 'fără diferențe'}</span></summary>${a.linii.map(l => `<div class="ac-rand"><b>${esc(l.nume)}<small>${f.cap[0]} ${fmNr(+l.hartie)}, ${f.cap[1]} ${fmNr(+l.gasit)} ${esc(l.unitate)}${l.bucati !== null && l.bucati !== undefined ? `, ${l.bucati} buc` : ''}</small></b>${+l.diferenta ? `<span class="fm-dif">${+l.diferenta > 0 ? '+' : '−'}${fmNr(Math.abs(l.diferenta))} ${esc(l.unitate)}</span>` : ''}</div>`).join('')}${a.pot_anula ? `<button type="button" class="ac-rand" data-fm="anuleaza" data-v="${a.id}"><b>Am greșit, anulează</b></button>` : ''}</details>`; }).join('')}`;
}
function fmIncepe() {
  const fisa = FM.f, loc = FM.loc, d = FM.d, L = d.produse.filter(p => p.fisa === fisa); fmEl().innerHTML = '<div class="ac-bloc" id="ps"></div>';
  psIncepe(`fisa-${loc}-${fisa}`, { locuri: [], def: { pasi: v => fmPasi(fisa, v, L), fel: p => p === 'ce' ? 'multe' : p === 'gata' ? '' : 'numar', optiuni: () => L.map(x => [String(x.id), x.nume]), um: p => p[0] === 'b' ? 'buc' : fmDin(p, L).unitate, intreb: (p, v) => fmIntreb(fisa, p, v, L).map(esc), lipsa: (p, v) => fmLipsa(p, v, L), titlu: '', scris: '',
    sus: (i, n) => [d.loc, ziUman(d.zi), (PS.v.ce || []).length ? `pasul ${i} din ${n}` : ''].filter(Boolean).join(' · '), iesi: () => { PS = null; fmArata(); }, trimite: s => fmTrimite(s, loc, fisa, L) } }); psArata(true);
}
async function fmTrimite(s, loc, fisa, L) {
  const p = fmTrimis(fmLinii(s.v, L)), t = JSON.stringify(p);
  // Răspuns pierdut, apoi omul a schimbat o cifră: varianta ajunsă se anulează. Aceeași variantă pleacă cu aceeași cheie și rămâne una singură.
  if (s.cheie && s.trimis !== t) { const a = (await cuTimp(clCheama('fm_ecran', { p_space: loc }))).azi.find(x => x.cheie === s.cheie); if (a) await cuTimp(clCheama('fm_anuleaza', { p_id: a.id })); s.cheie = null; }
  s.cheie = s.cheie || mjCheie(); s.trimis = t; if (PS === s) psTine();
  await cuTimp(clCheama('fm_trimite', { p_space: loc, p_fisa: fisa, p_cheie: s.cheie, p_linii: p }), 20000); psUita(s.flux); toast('Scris.'); if (PS === s) { PS = null; await fmIncarca(); scrollTo(0, 0); }
}
document.addEventListener('click', async e => {
  const b = e.target.closest('[data-fm]'); if (!b || !fmEl()) return; const k = b.dataset.fm, v = b.dataset.v; if (k === 'reia') return fmIncarca(); if (!FM.d) return;
  if (k === 'bifa') return fmBifa(v); if (k === 'incepe') return fmIncepe(); if (k === 'zona') return fmZona(b, fmCurat(FM.d).zona, !!v); if (k === 'schimba') return fmZona(b, v, !FM.d.zone.find(z => z.zona === v).are);
  if (k === 'anuleaza') { if (b.disabled) return; b.disabled = true; try { await cuTimp(clCheama('fm_anuleaza', { p_id: +v })); toast('Anulat.'); await fmIncarca(); } catch (x) { console.error('Fișă, anulare:', x); b.disabled = false; toast(acEroare(x), true); } }
});
