// ---------- Batch-ul de croissant (#/jurnal/<id>): un lucru pe ecran. Pașii și etapele: src/batch-motor.js; foaia: drIncepe din src/dep.js ----------
// Un batch ține ore: fiecare răspuns se salvează singur, iar „Continuă” duce la primul lucru nescris. Ce nu a ajuns în bază stă în telefon și pleacă la semnal.
let BT = null;      // { b: rândul din bază, v: ce e pe ecran, ies: ultima formă pusă la salvat, pend: ce nu a ajuns încă, stare, desc: etapa deschisă }
const btCheie = id => `mm-batch-${SB_USER_ID}-${id || 'nou'}`, btCiorna = id => { try { const c = JSON.parse(localStorage.getItem(btCheie(id))); return c && Object.keys(c).length ? c : null; } catch (e) { return null; } };
const btTine = s => { try { if (Object.keys(s.pend).length) localStorage.setItem(btCheie(s.b.id), JSON.stringify(s.pend)); else localStorage.removeItem(btCheie(s.b.id)); } catch (e) {} };

// Fișele de lucru se citesc o dată; fără migrarea 0105 sau fără semnal, batch-ul se scrie liber.
async function btFise() { if (btFise.om === SB_USER_ID) return; const r = await SB.rpc('batch_fise', {}).then(r => r, () => ({})); if (r.data) { jcPuneFise(r.data); btFise.om = SB_USER_ID; } }

function viewBatch(id) {
  setTimeout(() => btIncarca(id), 0);
  return jurnalBand('batch', '<span id="jcTitlu">Batch</span>', '<span id="jcSub"></span>', '') + '<section class="block jc"><div class="wrap jb" id="batchBody"><p class="muted">Se încarcă…</p></div></section>';
}
async function btIncarca(id) {
  const box = document.getElementById('batchBody'), { params } = parseHash(), nou = id === 'nou', c = btCiorna(nou ? null : id); if (!box) return; let b; await btFise();
  if (nou) {
    b = { id: null, day: ziLocala(), name: '', score: null, data: {}, created_by: SB_USER_ID };
    if (!c && params.din) { const r = await SB.from('croissant_batches').select('data').eq('id', +params.din).maybeSingle(); if (r.data) b.din = jcDin(r.data.data, b.day); else toast('Batch-ul de la care porneai nu s-a încărcat. Începi unul gol.', true); }
  } else {
    const r = await SB.from('croissant_batches').select('*').eq('id', +id).maybeSingle();
    if (r.error) { box.innerHTML = '<p class="ac-text">Batch-ul nu s-a încărcat, semnalul e slab.</p><button class="btn" type="button" data-bt="reia">Încearcă din nou</button>'; return; }
    if (!r.data) { box.innerHTML = '<p class="ac-text">Batch-ul nu mai este în jurnal.</p><a class="btn" href="#/jurnal">Înapoi la jurnal</a>'; return; }
    b = r.data;
  }
  if (!box.isConnected) return;
  const s = BT = { b, v: b.din || jcIntra(c ? { ...b, ...jcRand(b, c) } : b), pend: c || {}, stare: '', desc: null, incercat: !!(c && c.cheie), zbor: Promise.resolve() }; s.ies = b.din ? {} : jcIes(s.v); btArata(s);
  if (c) btSalveaza(s); if (nou) btFoaie(s, jcUrmeaza(s.v));
}

// ----- Salvarea: în spate, pe rând, numai ce s-a schimbat -----
function btScrie(s, v) {
  s.v = { ...v }; const o = jcIes(v), d = jcSchimbat(s.ies, o); if (!Object.keys(d).length) return;
  Object.assign(s.pend, d); s.ies = { ...s.ies, ...o }; btTine(s); s.stare = 'salveaza'; clearTimeout(s.timer); s.timer = setTimeout(() => btSalveaza(s), 700);
}
const btSalveaza = s => { clearTimeout(s.timer); return s.zbor = s.zbor.then(() => btTrimite(s)); };
async function btTrimite(s) {
  if (!Object.keys(s.pend).length) return true; const P = { ...s.pend }, T = () => SB.from('croissant_batches'); let er = null;
  try {
    if (!navigator.onLine) throw new Error('network');
    if (!s.b.id) {      // un răspuns pierdut pe drum nu face un al doilea batch: cheia îl regăsește
      if (!s.b.cheie) s.b.cheie = P.cheie || fbCheie(); s.pend.cheie = P.cheie = s.b.cheie; btTine(s);
      const e = s.incercat ? await cuTimp(foSb(T().select('id,data,name,day,score').eq('data->>cheie', s.b.cheie).maybeSingle())) : null; s.incercat = true;
      const r = e || await cuTimp(foSb(T().insert({ ...jcRand(s.b, P), created_by: SB_USER_ID }).select('id').single())), era = btCheie(null), aici = BT === s && location.hash.startsWith('#/jurnal/nou');
      Object.assign(s.b, e || jcRand(s.b, P), { id: r.id }); try { localStorage.removeItem(era); } catch (x) {} if (aici) history.replaceState(null, '', `#/jurnal/${r.id}`);
      if (e) { s.stare = 'salveaza'; btTine(s); return btTrimite(s); }
    } else {
      const a = await cuTimp(foSb(T().select('day,name,score,data').eq('id', s.b.id).maybeSingle())); if (!a) throw new Error('Batch-ul a fost șters din jurnal.');
      const r = jcRand(a, P); await cuTimp(foSb(T().update(r).eq('id', s.b.id).select('id').single())); Object.assign(s.b, r);
    }
    for (const k of Object.keys(P)) if (JSON.stringify(s.pend[k]) === JSON.stringify(P[k])) delete s.pend[k]; btTine(s);
    if (!document.querySelector('.ac-voal') && !Object.keys(s.pend).length) { s.v = jcIntra(s.b); s.ies = jcIes(s.v); }      // ce a scris între timp un coleg
  } catch (e) { er = e; console[faraSemnal(e) ? 'warn' : 'error']('Jurnal:', e); }
  s.stare = er ? faraSemnal(er) ? 'semnal' : er.message || 'eroare' : Object.keys(s.pend).length ? 'salveaza' : 'salvat'; btArata(s); return !er;
}
window.addEventListener('online', () => { if (BT && Object.keys(BT.pend).length) btSalveaza(BT); });

// ----- Foaia: etapa de la primul lucru nescris sau, la o corectură, numai câmpul ales -----
function btFoaie(s, etapa, unul) {
  const v0 = { ...s.v }, e = JC.find(x => x.id === (unul ? jcCamp(unul).etapa : etapa)); if (!e) return;
  const prop = (k, v) => !jcGol(v[k]) ? v[k] : v.copiate && !jcGol(v.copiate[k]) ? v.copiate[k] : ['congelatZi', 'scosZi'].includes(k) ? ziLocala() : jcDinFisa(v, k);      // propus; se scrie numai după Done
  drIncepe({ titlu: e.t, get unde() { return jcCamp(DR.pas).grup; }, get zi() { return DR.v.day; }, pas: unul || jcDeScris(e.id, v0)[0], v0, pasi: v => unul ? jcPasiUnul(unul, v0, v) : jcPasi(e.id, v0, v),
    intreb: k => { const c = jcCamp(k); const r = jcReper(k, DR.v); return [['check', 'fisa', 'bife'].includes(c.fel) ? c.et + '?' : c.et, r && r.t ? 'Fișa: ' + r.t : k === 'score' ? '1 = de aruncat, 5 = vandabil, cu defecte, 8 = standardul Madame, 10 = fără nimic de reproșat' : typeof c.x === 'string' && c.x ? 'De exemplu: ' + c.x : '']; },
    camp: (k, v) => { const c = jcCamp(k), x = prop(k, v); return (c.fel === 'poza' ? lgPozaPas(x ? 'Fă altă poză' : 'Fă o poză') : c.fel === 'fisa' ? drRadio(k, [...jcFiseleDeAles(), ['alta', 'Altă rețetă']], x, 1) : c.fel === 'lista' ? btLista(v) + drRadio(k, [['da', 'Exact ca în fișă'], ['nu', 'Am schimbat ceva']], x, 1) : c.fel === 'bife' ? foBife(k, Object.keys(jcFisa(v).cantitati).map(q => [q, jcCamp(q).et, jcArata(jcCamp(q), { [q]: jcFisa(v).cantitati[q] })]), x) : c.fel === 'select' ? drRadio(k, c.x.map(o => [o, o]), x, 1) : c.fel === 'check' ? drRadio(k, [['da', 'Da'], ['nu', 'Nu']], x, 2) : c.fel === 'scor' ? `<div class="jb-scor">${drRadio(k, Array.from({ length: 10 }, (_, i) => [String(i + 1), String(i + 1)]), String(x || ''), 0)}</div>` : c.fel === 'area' ? foText(k, x) : c.fel === 'time' ? foOra(k, x) : c.fel === 'zi' ? drUn(k, x, `type="date" ${k === 'scosZi' && v.congelatZi ? `min="${v.congelatZi}"` : ''} max="${ziLocala()}"`)
      : c.fel === 'num' ? `<span class="pct jb-nr">${drUn(k, jcGol(x) ? '' : String(x).replace('.', ','), 'inputmode="decimal" maxlength="9" enterkeyhint="done"')}<i>${c.unit}</i></span>` : drUn(k, x, 'maxlength="80" enterkeyhint="done"')) + (JC_VIU[k] || jcReper(k, v) ? '<div id="drViu" class="dr-viu" aria-live="polite"></div>' : ''); },
    citeste: (t, v) => { if (t.type === 'checkbox') { v[t.name] = dpAlese(t.form.elements, t.name); return; } v[t.name] = t.value; if (!jcGol(t.value)) v.sarite = (v.sarite || []).filter(k => k !== t.name); },
    viu: (k, v) => { const p = jcPeste(k, v); return esc(jcViu(k, v)) + (p ? mvSemafor('rosu', esc(p)) : ''); }, jos: (k, v) => { const f = jcFisa(v), t = f && (f.cum || {})[jcCamp(k).grup]; return t ? `<details class="jb-cum"><summary>Cum se face</summary><p>${esc(t)}</p></details>` : ''; },
    bt: s, inainte: S => jcCamp(S.pas).fel === 'poza' ? btPoza(s, S) : true,
    lipsa: (k, v) => { if (jcCamp(k).fel === 'poza' && DR.poza) return ''; if (k === DR.pas) { const x = prop(k, v); if (jcLipseste(jcCamp(k), v) && !jcGol(x)) v[k] = String(x); if (!jcLipsa(k, v)) jcAplica(k, v); } return jcLipsa(k, v); },
    leg: k => [...(JC_ZERO.includes(k) ? [['zero', 'Nu pun']] : k === 'rebutFormare' ? [['zero', 'Nu am rebut']] : []), ...(jcCamp(k).fel === 'poza' && DR.v[k] ? [['vezi', 'Vezi poza']] : []), ...(jcCamp(k).fel === 'time' ? [['acum', `Acum, ${oraLocala(new Date())}`]] : []), ...(['day', 'fisa', 'cantitati', 'schimbate'].includes(k) ? [] : [['sar', jcSar(jcCamp(k))]])],
    fa: (ce, v, k) => { if (ce === 'vezi') { stdArataPoza(v[k]); return false; } if (ce === 'sar') { if (jcCamp(k).fel === 'poza') DR.poza = null; v[k] = ''; v.sarite = [...(v.sarite || []).filter(x => x !== k), k]; } else { v[k] = ce === 'zero' ? '0' : oraLocala(new Date()); v.sarite = (v.sarite || []).filter(x => x !== k); } return true; },
    tine: v => btScrie(s, v), trimite: async S => { btScrie(s, S.v); S.f.inchide(); s.desc = unul ? e.id : null; btArata(s); btSalveaza(s); return true; } });
}

// Poza pleacă la Done, în același loc privat ca pozele de la standarde. Fără semnal, rămâne aleasă și se trimite la următorul Done.
async function btPoza(s, S) {
  if (!S.poza) return true; const k = S.pas, b = S.f.form.querySelector('[type=submit]'); if (b.disabled) return false; b.disabled = true; b.textContent = 'Se salvează poza'; const f = S.poza;
  try {
    const cale = await stdUrca(f, 'batch', fbCheie()); if (S.poza === f) S.poza = null; for (const x of new Set([S, DR])) if (x && x.def.bt === s) { x.v[k] = cale; x.v.sarite = (x.v.sarite || []).filter(q => q !== k); }
    btScrie(s, { ...s.v, [k]: cale, sarite: (s.v.sarite || []).filter(q => q !== k) }); btArata(s); return DR === S && S.pas === k && S.f.el.isConnected;
  } catch (e) { console[faraSemnal(e) ? 'warn' : 'error']('Poza batch-ului:', e); b.disabled = false; b.textContent = 'Done'; if (DR === S && S.pas === k) drGresit('Poza încă nu s-a salvat. Apasă Done din nou.'); return false; }
}

// Cantitățile din fișă, cu temperatura la care se pregătesc.
const btLista = v => { const f = jcFisa(v); return `<table class="jb-lista"><tbody>${Object.entries(f.cantitati).filter(([k]) => jcCamp(k).fel === 'num').map(([k, x]) => `<tr><th scope="row">${esc(jcCamp(k).et)}</th><td>${esc(jcArata(jcCamp(k), { [k]: x }))}</td><td>${esc((f.temperaturi || {})[k] || '')}</td></tr>`).join('')}</tbody></table>`; };

// ----- Pagina: cele opt etape ca reper, procentele de brutar, ce e scris se atinge și se corectează -----
function btArata(s) {
  const box = document.getElementById('batchBody'); if (!box || BT !== s) return; const v = s.v, b = s.b, urm = jcUrmeaza(v), rap = jcRapoarte(jcIes(v)), e = JC.find(x => x.id === urm), act = document.activeElement, foc = box.contains(act) && ['btEt', 'btK', 'bt'].map(k => act.dataset[k] && `[data-${k.replace(/[A-Z]/g, m => '-' + m.toLowerCase())}="${act.dataset[k]}"]`).find(Boolean);
  document.getElementById('jcTitlu').textContent = v.name || (b.id ? 'Batch fără nume' : 'Batch nou'); document.getElementById('jcSub').textContent = ziUman(v.day);
  const nesalvat = s.stare && !['salveaza', 'salvat'].includes(s.stare), etapa = (x, i) => { const st = jcStare(x.id, v), on = s.desc === x.id;
    return `<div class="jb-et ${on ? 'on' : ''}"><button type="button" class="ac-rand" data-bt-et="${x.id}" ${st === 'nou' ? '' : `aria-expanded="${on}"`}><i>${i + 1}</i><b>${esc(x.t)}</b>${st === 'nou' ? '' : `<span class="dp-st ${st}">${st === 'gata' ? 'făcut' : 'începută'}</span>`}</button>
      ${st === 'nou' ? '' : `<div class="jb-corp">${x.grupuri.map(([g]) => [g, jcVede(x.id, v).filter(c => c.grup === g)]).filter(([, L]) => L.length).map(([g, L]) => `<h3>${esc(g)}</h3>${L.map(c => `<button type="button" class="ac-rand" data-bt-k="${c.k}"><b>${esc(c.et)}${jcPeste(c.k, v) ? `<small class="fb-rau">${esc(jcPeste(c.k, v))}</small>` : ''}</b><span>${esc(c.k === 'day' ? ziUman(v.day) : jcArata(c, v))}</span></button>`).join('')}`).join('')}${st === 'gata' ? '' : `<button type="button" class="ac-btn2" data-bt-cont="${x.id}">Continuă</button>`}</div>`}</div>`; };
  box.innerHTML = `${nesalvat ? `<div class="ac-bloc jb-er" role="alert"><p>${s.stare === 'semnal' ? 'Încă nu s-a salvat, semnalul e slab. Ce ai scris stă în telefon.' : 'Încă nu s-a salvat. Ce ai scris stă în telefon.'}</p><button class="iz-leg" type="button" data-bt="salveaza">Salvează acum</button></div>` : ''}
    ${e ? `<button class="ac-btn jb-urm" type="button" data-bt-cont="${e.id}">${b.id || Object.keys(s.pend).length ? 'Continuă' : 'Începe'}: ${esc(e.t)}</button>` : ''}
    <div class="jb-doi"><section class="ac-bloc" aria-label="Etapele">${JC.map(etapa).join('')}</section>${rap.length ? `<section class="ac-bloc jb-rap"><h2>Procente de brutar</h2><table class="calc-tbl jc-rap"><tbody>${rap.map(([n, x]) => `<tr><td>${esc(n)}</td><td>${esc(x)}</td></tr>`).join('')}</tbody></table></section>` : ''}</div>
    ${b.id ? `<div class="jc-act"><a class="btn ghost sm" href="#/jurnal/nou?din=${b.id}">Batch nou pornind de la acesta</a><button class="btn ghost sm" type="button" data-bt="tipar">Printează</button>${b.created_by === SB_USER_ID || ME.admin ? '<button class="btn danger sm" type="button" data-bt="sterge">Șterge batch-ul</button>' : ''}</div>` : ''}`;
  if (foc) { const x = box.querySelector(foc); if (x) x.focus({ preventScroll: true }); }
}
document.addEventListener('click', async ev => {
  const x = ev.target.closest && ev.target.closest('#batchBody button'); if (!x) return; const d = x.dataset, s = BT;
  if (d.bt === 'reia') return btIncarca(parseHash().parts[1]); if (!s) return;
  if (d.btCont) return btFoaie(s, d.btCont); if (d.btK) return btFoaie(s, null, d.btK);
  if (d.btEt) { if (jcStare(d.btEt, s.v) === 'nou') return btFoaie(s, d.btEt); s.desc = s.desc === d.btEt ? null : d.btEt; return btArata(s); }
  if (d.bt === 'salveaza') { x.disabled = true; x.textContent = 'Se salvează'; return btSalveaza(s); }
  if (d.bt === 'tipar') return window.print();
  if (d.bt === 'sterge') {
    if (!confirm('Ștergi definitiv batch-ul din jurnal?')) return; clearTimeout(s.timer); await s.zbor; const { error } = await SB.from('croissant_batches').delete().eq('id', s.b.id);
    if (error) return toast('Batch-ul nu s-a șters. Apasă din nou.', true); s.pend = {}; btTine(s); BT = null; toast('Batch șters.'); location.hash = '#/jurnal';
  }
});

// ----- Pe ecranul secției Patiserie (#/fabrica): batch-ul neterminat și „Batch nou”. Același formular, fără a doua copie. -----
const btPeEcran = sectie => sectie === 'patiserie' && poateJurnal();
async function btDeschise() { await btFise(); const r = await SB.from('croissant_batches').select('id,day,name,data').is('score', null).gte('day', plusZile(ziLocala(), -2)).order('id', { ascending: false }).limit(2).then(r => r, () => ({})); return r.data || []; }
const btRanduri = L => `${(L || []).map(b => { const u = JC.find(e => e.id === jcUrmeaza(jcIntra(b))); return `<a class="ac-rand" href="#/jurnal/${b.id}"><b>Continuă: ${esc(b.name || 'batch fără nume')}<small>${esc([ziUman(b.day), u && u.t].filter(Boolean).join(' · '))}</small></b></a>`; }).join('')}<a class="ac-rand" href="#/jurnal/nou"><b>Batch nou<small>Jurnalul de croissant</small></b></a>`;
