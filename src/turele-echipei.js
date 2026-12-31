// ---------- Turele echipei (#/turele-echipei): un om pune turele rolului lui, pas cu pas (migrarea 0103) ----------
// Se vede numai la cine are dreptul în bază. Restul orarului rămâne al șefilor. Pașii: src/pasi.js, prin „def”.
let TE = { am: false, d: null };
const teVerifica = async () => { TE = { am: !ORAR_SEF && await SB.rpc('orar_echipa_rol').then(r => !r.error && !!r.data, () => false), d: null }; };
const teMeniu = a => TE.am ? [['Turele echipei', '#/turele-echipei', a === 'turele-echipei']] : [];
const teZi = z => new Intl.DateTimeFormat('ro-RO', { weekday: 'long', day: 'numeric', month: 'short', timeZone: 'UTC' }).format(new Date(z + 'T12:00:00Z'));
const teOra = t => /^([01]\d|2[0-3]):[0-5]\d$/.test(t || ''), teTure = n => n === 1 ? 'O tură pusă.' : `${n} ture puse.`;
function viewTureleEchipei() { PS = null; setTimeout(teIncarca, 0); return `${acBanda('Turele echipei', '<p class="ac-unde" id="psSus"></p>', 'h1')}<div class="ac" id="te"><p class="ac-text">Se încarcă…</p></div>`; }
async function teIncarca() {
  if (!document.getElementById('te')) return; if (TE.d) teArata();
  try { TE.d = await cuTimp(clCheama('orar_echipa', {})); if (!PS) teArata(); }
  catch (e) { console.error('Turele echipei:', e); const el = document.getElementById('te'); if (!el) return; if (TE.d) return toast(acEroare(e), true); el.innerHTML = `<div class="ac-bloc"><div class="ac-card"><p class="ac-text">${esc(acEroare(e))}</p><button class="ac-btn" type="button" data-te="reia">Încearcă din nou</button></div></div>`; }
}
function teArata() {
  const el = document.getElementById('te'), d = TE.d; if (!el || !d) return; document.getElementById('psSus').textContent = '';
  el.innerHTML = `<div class="ac-bloc"><div class="ac-card"><h2>${d.ture.length ? 'Următoarele două săptămâni' : 'Nicio tură pusă încă'}</h2><button class="ac-btn" type="button" data-te="pune">Pune ture</button></div>
    ${d.ture.map(t => `<div class="ac-rand"><b>${esc(t.nume)}<small>${esc(teZi(t.zi))} · ${t.de_la}–${t.pana} · ${esc(t.loc)}</small></b><button class="ac-btn2 lg-mic" type="button" data-te="scoate" data-v="${t.id}" aria-label="Scoate tura: ${esc(t.nume)}, ${esc(ziUman(t.zi))}">Scoate</button></div>`).join('')}</div>`;
}
function tePune() {
  const d = TE.d, om = v => d.oameni.find(o => o.id === v.om), INTREB = { om: ['Pentru cine?', ''], zile: ['În ce zile?', 'Poți alege mai multe, dacă orele sunt aceleași.'], de_la: ['La ce oră începe?', ''], pana: ['La ce oră termină?', ''], loc: ['De unde pleacă?', ''] };
  document.getElementById('te').innerHTML = '<div class="ac-bloc" id="ps"></div>';
  psIncepe('ture-echipa', { locuri: [], def: { scris: '', titlu: '', um: () => '', pasi: () => Object.keys(INTREB), fel: p => ({ zile: 'multe', de_la: 'ora', pana: 'ora' })[p] || 'alege',
    optiuni: p => p === 'om' ? d.oameni.map(o => [o.id, o.eu ? `${o.nume} (eu)` : o.nume]) : p === 'zile' ? d.zile.map(z => [z, teZi(z)]) : d.locatii.map(l => [l.id, l.nume]),
    intreb: p => INTREB[p], sus: (i, n) => [om(PS.v) && PS.pas !== 'om' ? om(PS.v).nume : '', `pasul ${i} din ${n}`].filter(Boolean).join(' · '), iesi: () => { PS = null; teArata(); },
    lipsa: (p, v) => p === 'om' ? (om(v) ? '' : 'Alege omul.') : p === 'zile' ? ((v.zile || []).length ? '' : 'Alege ziua.') : p === 'loc' ? (v.loc ? '' : 'Alege locul.') : !teOra(v[p]) ? 'Scrie ora.' : p === 'pana' && v.pana <= v.de_la ? 'Ora de sfârșit trebuie să fie după cea de început.' : '',
    trimite: async s => { const n = await cuTimp(clCheama('orar_echipa_pune', { p_om: s.v.om, p_zile: [...s.v.zile].sort(), p_de_la: s.v.de_la, p_pana: s.v.pana, p_loc: s.v.loc }), 20000); psUita('ture-echipa'); if (PS === s) PS = null; toast(n ? teTure(n) : 'Era deja în orar.'); await teIncarca(); scrollTo(0, 0); } } });
  psArata(true);
}
document.addEventListener('click', async e => {
  const b = e.target.closest('[data-te]'); if (!b) return; const k = b.dataset.te; if (k === 'reia') return teIncarca(); if (k === 'pune') return tePune();
  if (!b.dataset.sigur) { b.dataset.sigur = 1; b.textContent = 'Sigur?'; return; }      // a doua apăsare scoate tura
  b.disabled = true; try { await cuTimp(clCheama('orar_echipa_sterge', { p_id: +b.dataset.v })); toast('Tura e scoasă.'); await teIncarca(); } catch (x) { console.error('Turele echipei:', x); b.disabled = false; delete b.dataset.sigur; b.textContent = 'Scoate'; toast(acEroare(x), true); }
});
