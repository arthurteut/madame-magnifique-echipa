// ---------- Controlul calității în laborator (#/calitate): checklistul zilei, batch-ul brutăriei, abaterile ----------
// Echipa scrie, șeful secției lămurește, conducerea vede. Cuvintele și pasul: src/calitate-motor.js; starea zilei o hotărăște baza (0106).
let QC_AM = null, QC = { d: null, s: null, sel: null, b: null, sarite: {} };      // QC_AM: starea la intrare; gol = fără migrare sau fără drept
const qcVerifica = async () => { QC = { d: null, s: null, sel: null, b: null, sarite: {} }; QC_AM = await SB.rpc('cq_ecran', {}).then(r => r.error ? null : r.data, () => null); if (QC_AM && !QC_AM.sectii.length) QC_AM = null; };
const qcVede = () => !!ME && !!QC_AM, qcUrl = (x = {}) => `#/calitate?s=${enc(QC.s)}${x.p ? '&p=' + x.p : ''}${x.b ? '&b=' + x.b : ''}`, qcSef = () => QC.d.drept === 'sef', qcScrie = () => QC.d.drept !== 'vede';
const qcRand = s => qcVede() && QC_AM.sectii.some(x => x.id === s) ? `<a class="ac-rand" href="#/calitate?s=${enc(s)}"><b>Controlul calității${QC_AM.sectie === s && QC_AM.stare.stare === 'abateri' ? `<small class="fb-rau">${esc(qcStare(QC_AM.stare)[1])}</small>` : ''}</b></a>` : '';
function viewCalitate(params) {
  const s = QC_AM.sectii.some(x => x.id === params.s) ? params.s : QC.s || QC_AM.sectie; if (s !== QC.s) QC.d = null; Object.assign(QC, { s, p: params.p || null, bid: params.b || null, b: null, sel: null }); PS = null; setTimeout(qcIncarca, 0);
  return `${acBanda('Controlul calității', '<p class="ac-unde" id="psSus"></p>', 'h1')}<div class="ac lp" id="cq"><p class="ac-text">Se încarcă…</p></div>`;
}
async function qcIncarca(dupa) {
  if (!document.getElementById('cq')) return; const cer = QC.s + QC.bid;
  try { const [d, b] = await cuTimp(Promise.all([clCheama('cq_ecran', { p_sectie: QC.s }), QC.bid ? clCheama('cq_batch', { p_id: +QC.bid }) : null])); if (cer !== QC.s + QC.bid || !document.getElementById('cq')) return; Object.assign(QC, { d, b }); QC_AM = { ...QC_AM, sectie: d.sectie, stare: d.stare }; qcArata(dupa === true); }
  catch (e) { console.error('Calitate:', e); const el = document.getElementById('cq'); if (el && !QC.d) el.innerHTML = `<div class="ac-bloc"><div class="ac-card"><p class="ac-text">${esc(acEroare(e))}</p><button class="ac-btn" type="button" data-cq="reia">Încearcă din nou</button></div></div>`; else toast(dupa === true ? 'Scris. Lista se actualizează când revine semnalul.' : acEroare(e), true); }
}
const qcCard = (t, corp = '') => `<div class="ac-card ps"><h2 id="psTitlu" tabindex="-1">${esc(t)}</h2>${corp}<p class="kt-err" role="alert" hidden></p></div>`, qcBifa = on => `<i class="fm-b">${on ? ICON.check : ''}</i>`;
function qcArata(muta) {
  const el = document.getElementById('cq'), d = QC.d; if (!el || !d) return; PS = null; const sus = document.getElementById('psSus'); sus.textContent = [d.nume, ziUman(d.zi)].join(' · ');
  if (QC.p === 'reguli' && qcSef()) return qcReguliArata(el); if (QC.b) return qcBatchArata(el, muta);
  const R = qcRanduri(d), [cul, cuv] = qcStare(d.stare), urm = qcScrie() ? R.find(r => r.cheie === QC.sel) || qcUrm(R) : null, A = qcAuto(d), nou = d.jurnal === 'croissant' ? '#/jurnal/nou' : null; QC.R = R;
  el.innerHTML = `${d.sectii.length > 1 ? `<div class="mj-chips lp-chips" role="group" aria-label="Secția">${d.sectii.map(x => `<button type="button" data-cq="sectie" data-v="${esc(x.id)}" aria-pressed="${x.id === d.sectie}">${esc(x.nume)}</button>`).join('')}</div>` : ''}
    <div class="cq-st">${mvSemafor(cul, cuv)}</div>
    ${d.abateri.length ? `<div class="ac-bloc cq-ab">${d.abateri.map(a => { const c = `<b>${esc(a.text)}<small>${esc([a.unde, fbCand(a.la)].filter(Boolean).join(' · '))}</small></b>`; return qcSef() ? `<button type="button" class="ac-rand" data-cq="rezolva" data-v="${a.id}">${c}</button>` : `<div class="ac-rand">${c}</div>`; }).join('')}</div>` : ''}
    <div class="ac-bloc">${urm ? '<div id="ps"></div>' : ''}<div class="lp-lista">${R.map(r => { const m = qcMic(r), c = `${qcBifa(r.gata)}<b>${esc(r.titlu)}${m ? `<small ${r.rau ? 'class="fb-rau"' : ''}>${esc(m)}</small>` : ''}</b>`; return r.blocat && qcSef() ? `<a class="ac-rand" href="${qcUrl({ p: 'reguli' })}">${c}</a>` : !qcScrie() || r.blocat ? `<div class="ac-rand ${r.gata ? 'cq-da' : ''}">${c}</div>` : `<button type="button" class="ac-rand ${r.gata ? 'cq-da' : ''}" data-cq="rand" data-v="${r.cheie}" ${r === urm ? 'aria-current="step"' : ''}>${c}</button>`; }).join('')}</div></div>
    ${d.jurnal ? `<div class="ac-bloc">${d.batchuri.map(b => `<a class="ac-rand" href="${b.sursa === 'croissant' ? '#/jurnal/' + b.id : qcUrl({ b: b.id })}"><b>${b.inchis ? '' : 'Continuă: '}${esc(b.nume)}<small>${esc(b.inchis ? 'încheiat' : ziUman(b.zi))}</small></b></a>`).join('')}${!qcScrie() ? '' : nou ? `<a class="ac-rand" href="${nou}"><b>Batch nou</b></a>` : '<button type="button" class="ac-rand" data-cq="batch"><b>Batch nou</b></button>'}</div>` : ''}
    ${A.length || d.rebut_mediu || d.zile_lipsa.length ? `<details class="ac-bloc lp-det"><summary class="ac-rand"><b>Ce mai trebuie închis</b><span>${A.length + d.zile_lipsa.length || ''}</span></summary>${A.map(x => `<div class="ac-rand"><b>${esc(x.t)}${x.s ? `<small>${esc(x.s)}</small>` : ''}</b></div>`).join('')}${d.zile_lipsa.map(z => `<div class="ac-rand"><b>Nescris ${esc(ziUman(z.zi))}<small>${esc(z.ce.join(', '))}</small></b></div>`).join('')}${d.rebut_mediu ? `<div class="ac-rand"><b>Rebut mediu la formare<small>${d.rebut_mediu.batchuri} batch-uri, ultimele 6 săptămâni</small></b><span>${qcNr(d.rebut_mediu.medie)} ${d.rebut_mediu.unitate}</span></div>` : ''}</details>` : ''}
    ${qcSef() ? `<div class="ac-bloc"><a class="ac-rand" href="${qcUrl({ p: 'reguli' })}"><b>Limite și ore</b></a></div>` : ''}`;
  if (urm) qcPunct(urm, muta || !!QC.sel);
}
// ----- Un punct: bifă, poză sau o valoare. Done salvează și trece la următorul -----
const qcCamp = (k, v) => `<div class="fb-cat cq-gr"><button type="button" class="ac-btn2" data-cq="semn" aria-label="Schimbă semnul">+/−</button><input class="field" id="psCat" type="text" inputmode="decimal" enterkeyhint="done" autocomplete="off" aria-labelledby="psTitlu" value="${esc(typeof v[k] === 'number' && !isNaN(v[k]) ? String(v[k]).replace('.', ',') : '')}"><b>°C</b></div>`;
function qcFlux(flux, def, v = {}, muta = true) {
  psIncepe(`cq-${QC.s}-${QC.d.zi}-${flux}`, { locuri: [], def: { um: () => 'buc', optiuni: () => [], titlu: '', scris: '', camp: (k, w) => def.fel(k) === 'grade' ? qcCamp(k, w) : '', sus: (i, n) => [QC.d.nume, ziUman(QC.d.zi), n > 1 ? `pasul ${i} din ${n}` : ''].filter(Boolean).join(' · '), iesi: () => { QC.sel = null; qcArata(); }, ...def } });
  PS.v = { ...v, ...PS.v }; delete PS.v.loc; if (!psLista().includes(PS.pas)) PS.pas = psLista()[0]; psArata(muta);
}
const qcGata = async (s, rpc, args, ok) => { const r = await cuTimp(clCheama(rpc, args)); psUita(s.flux); if (PS === s) PS = null; QC.sel = null; if (ok) toast(ok); if (document.getElementById('cq')) await qcIncarca(true); return r; };
const qcSingurEcran = () => { document.getElementById('cq').innerHTML = '<div class="ac-bloc" id="ps"></div>'; };
function qcPunct(r, muta) {
  const el = document.getElementById('ps'), p = r.p, v0 = r.scrise[0]; QC.r = r;
  if (r.gata && r.fel !== 'miez') { el.innerHTML = qcCard(r.titlu, `<p>${esc(qcMic(r))}</p>${v0.pot_anula ? `<button class="ac-btn2" type="button" data-cq="anuleaza" data-v="${v0.id}">Anulează</button>` : ''}<button class="iz-leg" type="button" data-cq="lasa">Înapoi</button>`); if (muta) scrollTo(0, 0); return; }
  if (['bifa', 'poza'].includes(r.fel)) { el.innerHTML = qcCard(r.titlu, `${p.ajutor ? `<p>${esc(p.ajutor)}</p>` : ''}<button class="ac-btn" type="button" data-cq="done" data-poza="${r.fel === 'poza' || p.poza === 'da' ? 1 : ''}">Done</button>${r.fel === 'bifa' && p.poza === 'voie' ? '<button class="iz-leg" type="button" data-cq="done" data-poza="1">Done, cu poză</button>' : ''}`); if (muta) scrollTo(0, 0); return; }
  const um = r.fel === 'ora' ? 'ora' : 'grade', lim = r.fel === 'ora' ? '' : qcAreLim(r.lim) ? qcLim(r.lim, '°C') : '', miez = r.fel === 'miez', sus = lim ? lim[0].toUpperCase() + lim.slice(1) + '.' : '', scrise = miez ? r.scrise.map(v => qcValoare(v)).join(' | ') : '';
  qcFlux('p-' + r.cheie + '-' + r.scrise.length, { acasa: !QC.sel, scris: scrise, pasi: () => miez ? ['produs_id', 'v'] : ['v'], fel: k => k === 'v' ? um : 'alege', optiuni: () => QC.d.produse.map(x => [String(x.id), x.nume]), intreb: k => k === 'produs_id' ? [`${esc(r.titlu)}: ce produs?`, ''] : [esc(r.titlu), esc(p.ajutor || sus)], lipsa: (k, v) => k === 'v' ? qcLipsa(um, v.v) : v.produs_id ? '' : 'Alege produsul.',
    jos: () => miez && v0 && v0.pot_anula ? `<button class="iz-leg" type="button" data-cq="anuleaza" data-v="${r.scrise[r.scrise.length - 1].id}">Anulează ultima</button>` : '',
    trimite: s => { s.cheie = s.cheie || fbCheie(); psTine(); return qcGata(s, 'cq_gata', { p_punct: p.id, p_cheie: s.cheie, p_valoare: um === 'grade' ? s.v.v : null, p_ora: um === 'ora' ? s.v.v : null, p_poza: null, p_aparat: r.aparat || null, p_produs: miez ? +s.v.produs_id : null }); } }, {}, muta);
}
// Cheia și poza rămân până se salvează: la reluare nu se face a doua oară.
async function qcDone(b) {
  const r = QC.r, k = QC.d.zi + r.cheie, T = QC.tin && QC.tin.k === k ? QC.tin : QC.tin = { k, cheie: fbCheie() };
  if (b.dataset.poza && !T.f) { const f = await pzAlege(); if (!f) return; T.f = f; } if (!b.isConnected || QC.pleaca) return; QC.pleaca = true; const t = b.textContent; b.disabled = true; b.textContent = 'Se salvează'; vibreaza();
  try { if (b.dataset.poza && !T.cale) T.cale = await cuTimp(stdUrca(T.f, `pasi/${QC.d.space_id}`, lgCheie()), 40000); await cuTimp(clCheama('cq_gata', { p_punct: r.p.id, p_cheie: T.cheie, p_valoare: null, p_ora: null, p_poza: b.dataset.poza ? T.cale : null, p_aparat: null, p_produs: null })); QC.tin = null; QC.sel = null; await qcIncarca(true); }
  catch (e) { console.error('Calitate:', e); vibreaza([40, 60, 40]); if (/poză/.test(e.message || '')) Object.assign(T, { f: null, cale: null }); b.disabled = false; b.textContent = t; const er = document.querySelector('#ps .kt-err'); if (er) { er.textContent = acEroare(e); er.hidden = false; } }
  finally { QC.pleaca = false; }
}
function qcRezolva(a) { qcSingurEcran(); qcFlux('ab-' + a.id, { scris: `${a.unde}. ${a.text}`, pasi: () => ['m'], fel: () => 'text', intreb: () => ['Ce ai făcut?', 'Pe scurt, cu cuvintele tale.'], lipsa: (k, v) => qcLipsa('text', v.m), trimite: s => qcGata(s, 'cq_rezolva', { p_id: a.id, p_masura: s.v.m }, 'Lămurit.') }); }
// ----- Batch-ul brutăriei -----
function qcBatchNou() {
  qcSingurEcran(); qcFlux('batch-nou', { pasi: () => ['produs'], fel: () => 'alege', optiuni: () => QC.d.produse.map(x => [String(x.id), x.nume]), intreb: () => ['Ce se face?', ''], lipsa: (k, v) => v.produs ? '' : 'Alege produsul.',
    trimite: async s => { s.cheie = s.cheie || fbCheie(); psTine(); const id = await cuTimp(clCheama('cq_batch_nou', { p_sectie: QC.s, p_produs: +s.v.produs, p_cheie: s.cheie })); psUita(s.flux); if (PS === s) { PS = null; location.hash = qcUrl({ b: id }); } } });
}
function qcBatchArata(el, muta) {
  const b = QC.b, v = b.data, S = QC.sarite[b.id] = QC.sarite[b.id] || [], k = !b.scrie ? null : QC.sel || (b.inchis_la ? null : qcBatchUrm(v, S)), rele = b.reguli.filter(r => r.stare === 'abatere'), nest = b.reguli.filter(r => r.stare === 'nestiut'); document.getElementById('psSus').textContent = [b.produs, ziUman(b.zi)].join(' · ');
  el.innerHTML = `${b.inchis_la ? `<div class="cq-st">${rele.length ? mvSemafor('rosu', 'Cu abatere') : nest.length ? mvSemafor('galben', 'De stabilit') : mvSemafor('verde', 'În regulă')}</div>${rele.length + nest.length ? `<div class="ac-bloc">${[...rele, ...nest].map(r => `<div class="ac-rand"><b ${r.stare === 'abatere' ? 'class="fb-rau"' : ''}>${esc(r.text)}</b></div>`).join('')}</div>` : ''}` : ''}
    <div class="ac-bloc">${k ? '<div id="ps"></div>' : !b.inchis_la && b.scrie ? `<div id="ps">${qcCard('Batch-ul e gata?', '<button class="ac-btn" type="button" data-cq="incheie">Done</button>')}</div>` : ''}<div class="lp-lista">${qcCampuri(v).map(c => { const x = `<b>${QC_NUME[c]}</b><span>${esc(qcCampText(v, c))}</span>`; return b.scrie ? `<button type="button" class="ac-rand" data-cq="camp" data-v="${c}" ${c === k ? 'aria-current="step"' : ''}>${x}</button>` : `<div class="ac-rand">${x}</div>`; }).join('')}</div></div><div class="ac-bloc"><a class="ac-rand" href="${qcUrl()}"><b>Toate verificările</b></a></div>`;
  if (!k) return; const [t, a, fel] = QC_CAMP[k], nr = ['grade', 'numar'].includes(fel), v0 = qcAre(v, k) ? (nr ? +String(v[k]).replace(',', '.') : v[k]) : undefined;
  qcFlux(`b-${b.id}-${k}`, { acasa: !QC.sel, titlu: QC_NUME[k], sus: () => [b.produs, ziUman(b.zi)].join(' · '), pasi: () => [k], fel: () => fel, optiuni: () => [['da', 'Da'], ['nu', 'Nu']], intreb: () => [t, a], lipsa: (q, w) => qcLipsa(fel, w[k]), jos: () => qcAre(v, k) || b.inchis_la ? '' : '<button class="iz-leg" type="button" data-cq="nustiu">Nu știu acum</button>',
    trimite: s => qcGata(s, 'cq_batch_scrie', { p_id: b.id, p_camp: k, p_val: nr ? String(s.v[k]) : s.v[k].trim() }) }, v0 === undefined ? {} : { [k]: v0 }, muta || !!QC.sel);
}
// ----- Limite și ore: le scrie șeful secției; ce nu e scris rămâne de stabilit -----
function qcReguliArata(el) {
  const d = QC.d, L = qcReguli(d), ore = d.puncte.filter(p => p.critic); QC.L = L;
  el.innerHTML = `<div class="ac-bloc"><a class="ac-rand" href="${qcUrl()}"><b>Toate verificările</b></a>${L.map((x, i) => `<button type="button" class="ac-rand" data-cq="limita" data-v="${i}"><b>${esc(x.t)}<small>${esc(qcLim(x.lim, x.um))}</small></b></button>`).join('')}<button type="button" class="ac-rand" data-cq="aparat"><b>Adaugă un frigider sau congelator</b></button></div>
    <div class="ac-bloc">${ore.map(p => `<button type="button" class="ac-rand" data-cq="ora" data-v="${p.id}"><b>${esc(p.titlu)}<small>${p.pana_la ? 'până la ' + qcOra(p.pana_la) : 'ora este de stabilit, fără memento'}</small></b></button>`).join('')}</div>`;
}
function qcLimita(x) {
  qcSingurEcran(); const gr = x.um === '°C', l = x.lim || {}, F = k => k === 'ce' ? 'alege' : gr ? 'grade' : 'numar', ce0 = qcAreLim(x.lim) ? (l.min != null && l.max != null ? 'doua' : l.max != null ? 'max' : 'min') : undefined;
  qcFlux('lim-' + x.ce, { scris: x.t, um: () => 'min', pasi: v => ['ce', ...(['min', 'doua'].includes(v.ce) ? ['min'] : []), ...(['max', 'doua'].includes(v.ce) ? ['max'] : [])], fel: F, optiuni: () => [['max', 'Cel mult'], ['min', 'Cel puțin'], ['doua', 'Între două valori'], ...(x.scos ? [['scos', 'Nu mai este aici']] : [])], intreb: k => ({ ce: ['Care este limita?', ''], min: ['Cel puțin cât?', gr ? '' : 'În minute.'], max: ['Cel mult cât?', gr ? '' : 'În minute.'] })[k], lipsa: (k, v) => k === 'ce' ? qcLipsa('alege', v.ce) : qcLipsa(F(k), v[k]) || (k === 'max' && v.ce === 'doua' && v.max < v.min ? 'Este sub minim.' : ''),
    trimite: s => s.v.ce === 'scos' ? qcGata(s, 'cq_aparat_scos', { p_id: x.scos }, 'Scos.') : qcGata(s, 'cq_limita_pune', { p_sectie: QC.s, p_ce: x.ce, p_min: s.v.ce === 'max' ? null : s.v.min, p_max: s.v.ce === 'min' ? null : s.v.max }, 'Scris.') }, { ce: ce0, ...(l.min != null ? { min: +l.min } : {}), ...(l.max != null ? { max: +l.max } : {}) });
}
document.addEventListener('click', e => {
  const b = e.target.closest('[data-cq]'); if (!b || !document.getElementById('cq')) return; const k = b.dataset.cq, v = b.dataset.v; if (k === 'reia') return qcIncarca(); if (k === 'semn') { const i = document.getElementById('psCat'), t = i.value.trim(); i.value = /^[-−]/.test(t) ? t.slice(1) : '−' + t; i.dispatchEvent(new Event('input', { bubbles: true })); return i.focus(); }
  if (!QC.d || QC.pleaca || (PS && PS.pleaca)) return; const d = QC.d;
  if (k === 'sectie') { QC.s = v; location.hash = qcUrl(); return; } if (k === 'rand' || k === 'camp') { QC.sel = v; return qcArata(true); } if (k === 'lasa') { QC.sel = null; return qcArata(); }
  if (k === 'done') return qcDone(b); if (k === 'rezolva') return qcRezolva(d.abateri.find(a => a.id === +v)); if (k === 'batch') return qcBatchNou(); if (k === 'limita') return qcLimita(QC.L[+v]);
  if (k === 'nustiu') { QC.sarite[QC.b.id].push(PS.pas); psUita(PS.flux); QC.sel = null; return qcArata(true); }
  if (k === 'aparat') { qcSingurEcran(); return qcFlux('aparat', { pasi: () => ['n'], fel: () => 'text', intreb: () => ['Cum îi spuneți?', 'Numele de pe ușă.'], lipsa: (q, w) => qcLipsa('text', w.n), trimite: s => qcGata(s, 'cq_aparat', { p_sectie: QC.s, p_nume: s.v.n }, 'Pus pe listă.') }); }
  if (k === 'ora') { const p = d.puncte.find(x => x.id === +v); qcSingurEcran(); return qcFlux('ora-' + p.id, { scris: p.titlu, pasi: () => ['o'], fel: () => 'ora', intreb: () => ['Până la ce oră?', 'Atunci sună, dacă nu e făcut.'], lipsa: (q, w) => qcLipsa('ora', w.o), trimite: s => qcGata(s, 'cq_ora', { p_punct: p.id, p_ora: s.v.o }, 'Scris.') }, p.pana_la ? { o: qcOra(p.pana_la) } : {}); }
  if (k === 'anuleaza' || k === 'incheie') { QC.pleaca = true; b.disabled = true; vibreaza(); cuTimp(k === 'incheie' ? clCheama('cq_batch_incheie', { p_id: QC.b.id }) : clCheama('cq_anuleaza', { p_id: +v })).then(() => { QC.sel = null; return qcIncarca(true); }).catch(x => { console.error('Calitate:', x); b.disabled = false; toast(acEroare(x), true); if (/câte bucăți/.test(x.message || '')) { QC.sel = 'bucati'; qcArata(true); } }).finally(() => { QC.pleaca = false; }); }
});
