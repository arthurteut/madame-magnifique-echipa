// ---------- Răspuns pe loc: atingerea se vede imediat, salvarea merge în spate ----------
// Orice acțiune de aici are trei stări: salvată, „se salvează” (un punct discret) și eroare (ecranul revine la ce era și oferă „Reîncearcă”). Nimic nu se pierde în tăcere.
const vibreaza = (t = 30) => { try { if (navigator.vibrate) navigator.vibrate(t); } catch (e) {} };
// Atingerea oprită de protecția la dublu-clic nu primește verde: confirmarea se vede numai când apăsarea a contat.
const ignorata = b => b.dataset.ac !== undefined ? b.dataset.ac !== 'inapoi' && !!AC && !!AC.pus && Date.now() - AC.pus < 350 : b.dataset.cd !== undefined && !/^(reia|anuleaza|toate)$/.test(b.dataset.cd) && Date.now() - CD.pus < CD_SARIT;
// Butonul apăsat rămâne verde o clipă, și la o atingere foarte scurtă; stilul stă în design.css.
document.addEventListener('click', e => { const b = e.target.closest && e.target.closest('.btn, .ac-btn, .ac-btn2, .ac-undo button, .q-b'); if (!b || b.disabled || ignorata(b)) return; b.classList.add('apasat'); setTimeout(() => b.classList.remove('apasat'), 260); }, true);
document.addEventListener('touchstart', () => {}, { passive: true });      // fără el, Safari pe iPhone nu arată starea „apăsat”
// Clipa de „bravo”: după Done, butonul rămâne verde, cu bifă, și abia apoi vine pasul următor. Salvarea a plecat deja, omul nu așteaptă după ea.
const bravo = card => { const b = card && card.querySelector('.ac-btn.apasat:not(.ac-nu):not(.cd-alt)'); if (!b) return 0; b.classList.add('bravo'); return 380; };
// Pe semnal slab cererea poate atârna; după atât o socotim eșuată și spunem.
const cuTimp = (p, ms = 15000) => { let h; return Promise.race([p, new Promise((_, nu) => { h = setTimeout(() => nu(new Error('timeout')), ms); })]).finally(() => clearTimeout(h)); };
const faraSemnal = e => !navigator.onLine || /fetch|network|timeout|load failed/i.test((e && e.message) || '');
// Mesajele spun ce s-a întâmplat și ce urmează, fără vină.
const AC_IN_TURA = 'Se salvează numai din tură: începe tura la locația asta, apoi apasă din nou.';
const textEroare = (e, implicit = 'Încă nu s-a salvat. Apasă din nou.') => faraSemnal(e) ? 'Încă nu s-a salvat, semnalul e slab. Apasă din nou.' : /row-level security/i.test((e && e.message) || '') ? AC_IN_TURA : (e && e.message) || implicit;

// ----- Pontajul: scanezi și gata -----
let PT = null;      // pontajul care se salvează acum: { s, k, ce, la, stare: 'salveaza' | 'gata' | 'eroare', text }
const ptGata = () => PT && PT.stare === 'salveaza' ? PT.promisiune : Promise.resolve(!PT || PT.stare !== 'eroare');
// Cât se salvează, paginile văd tura ca începută, respectiv încheiată.
function ptAplica(L) {
  if (!PT || PT.stare !== 'salveaza') return L;
  if (PT.ce === 'iesire') return L.map(c => !c.clock_out && c.space_id === PT.s ? { ...c, clock_out: PT.la } : c);
  return L.some(c => !c.clock_out) ? L : [{ id: 'nou', user_id: SB_USER_ID, space_id: PT.s, shift_id: null, clock_in: PT.la, clock_out: null }, ...L];
}
async function pontaj(spaceId, token, ce) {
  PT = { s: spaceId, k: token, ce, la: new Date().toISOString(), stare: 'salveaza', text: '' };
  vibreaza(); PT.promisiune = ptTrimite(PT); ptEcran(PT);
  return true;
}
async function ptTrimite(a) {
  const fn = a.ce === 'iesire' ? 'pontaj_iesire' : 'pontaj_intrare', q = { p_space: a.s, p_token: a.k };
  try {
    const poz = await pozitieAcum() || { p_lat: null, p_lng: null, p_acc: null };
    let r = await cuTimp(SB.rpc(fn + '_geo', { ...q, ...poz }));
    if (r.error && r.error.code === 'PGRST202') r = await cuTimp(SB.rpc(fn, q));   // fără migrarea GPS
    if (r.error) throw r.error;
    a.la = (a.ce === 'iesire' ? r.data.clock_out : r.data.clock_in) || a.la; a.stare = 'gata';
    if (r.data.geo === 'de_verificat') toast(`Managerul confirmă tura${r.data.geo_motiv ? ': ' + r.data.geo_motiv : ''}.`);
  } catch (e) {
    console.error('Pontaj:', e);
    // Răspunsul s-a putut pierde pe drum deși pontajul a intrat: întâi ne uităm, abia apoi spunem că nu a mers.
    const deschis = !faraSemnal(e) ? undefined : await cuTimp(SB.from('clockings').select('*').eq('user_id', SB_USER_ID).order('clock_in', { ascending: false }).range(0, 1), 6000).then(x => x.error ? undefined : (x.data || []).find(c => !c.clock_out) || null, () => undefined);
    const intrat = deschis !== undefined && (a.ce === 'iesire' ? !deschis : !!deschis && deschis.space_id === a.s);
    a.stare = intrat ? 'gata' : 'eroare';
    if (!intrat) { a.text = faraSemnal(e) ? 'Semnalul e slab și pontajul nu a ajuns încă. Încearcă din nou.' : e.message || 'Nu a mers. Încearcă din nou.'; vibreaza([40, 60, 40]); }
  }
  if (PT === a) { ptEcran(a); ptReincarca(); }
  if (a.stare === 'gata') puncteNoiCurand();
  return a.stare === 'gata';
}
function ptReincarca() {
  if (document.getElementById('dp')) dpIncarca(); else if (document.getElementById('acum')) { if (AC) { AC.scris = 0; AC.tine = null; } incarcaAcum(); } else if (document.getElementById('turaBody')) incarcaTura(); else if (document.getElementById('fisaBody')) route();
}
function ptEcran(a) {
  let el = document.getElementById('ptEcran');
  if (!el && a.stare === 'gata') return;                       // omul a trecut deja mai departe
  if (!el) { el = document.createElement('div'); el.id = 'ptEcran'; el.className = 'pt-voal'; el.setAttribute('role', 'status'); document.body.appendChild(el); }
  const rau = a.stare === 'eroare', iese = a.ce === 'iesire';
  el.innerHTML = `<div class="pt-box ${rau ? 'rau' : ''}"><span class="pt-semn">${rau ? '!' : ICON.check}</span>
    <h2>${rau ? (iese ? 'Tura nu s-a încheiat' : 'Tura nu a început') : iese ? 'Tura s-a încheiat' : 'Ești în tură'}</h2>
    <p>${rau ? esc(a.text) : `${iese ? 'Mulțumim. ' : ''}${esc(numeLoc(a.s))} · <b>${oraLocala(a.la)}</b>`}</p>
    ${rau ? '<button class="btn" type="button" data-pt-reia>Încearcă din nou</button><button class="btn ghost" type="button" data-pt-inchide>Închide</button>'
      : `<small class="salv ${a.stare === 'gata' ? 'gata' : ''}">${a.stare === 'gata' ? 'Salvat' : 'Se salvează'}</small><small>Poziția se citește o singură dată, la scanare, și nu se păstrează.</small>`}</div>`;
  clearTimeout(ptEcran.h);
  if (!rau) ptEcran.h = setTimeout(() => el.remove(), a.stare === 'gata' ? 1100 : 2000);
  else el.querySelector('[data-pt-reia]').focus();
}
document.addEventListener('click', e => {
  const el = e.target.closest('#ptEcran'); if (!el || !PT) return;
  if (e.target.closest('[data-pt-reia]')) { const a = PT; el.remove(); pontaj(a.s, a.k, a.ce); ptReincarca(); }
  else if (PT.stare !== 'eroare' || e.target.closest('[data-pt-inchide]')) { el.remove(); if (PT.stare === 'eroare') PT = null; }
});

// ----- Cantitatea: − și + pentru una-două bucăți, atingerea pe număr pentru tastat direct -----
// Același câmp peste tot. Când intri în el se mărește și e selectat, deci „40” se scrie din două atingeri.
const cantHtml = (val, x = '', unit = '', nume = '') => `<span class="cnt"><button type="button" class="q-b" data-q="-1" aria-label="Mai puțin${nume ? ': ' + esc(nume) : ''}">−</button><input class="q-n" type="text" inputmode="${!unit || unit === 'buc' ? 'numeric' : 'decimal'}" enterkeyhint="done" autocomplete="off" value="${esc(val)}" placeholder="0" aria-label="Cantitatea${nume ? ': ' + esc(nume) : ''}" ${x}><button type="button" class="q-b" data-q="1" aria-label="Mai mult${nume ? ': ' + esc(nume) : ''}">+</button></span>`;
document.addEventListener('focusin', e => { if (e.target.matches && e.target.matches('.q-n')) { const i = e.target; i.dataset.vechi = i.value; setTimeout(() => { try { i.select(); } catch (x) {} }, 0); } });
document.addEventListener('click', e => {
  const b = e.target.closest('.cnt [data-q]'); if (!b) return;
  const i = b.parentElement.querySelector('.q-n'), v = plNr(i.value) || 0, n = Math.max(i.hasAttribute('data-l') ? 1 : 0, Math.round((v + +b.dataset.q) * 1000) / 1000);
  if (n === v) return; vibreaza(12); i.value = n ? cmdNr(n) : ''; i.dispatchEvent(new Event('change', { bubbles: true }));
});
document.addEventListener('keydown', e => { if (e.key === 'Enter' && e.target.matches && e.target.matches('.q-n[data-l]')) { e.preventDefault(); e.target.blur(); } });

// ----- Cantitatea schimbată direct pe comandă -----
// Se strâng apăsările de o secundă și pleacă o singură salvare, ca secția să primească un singur anunț.
const CQ = new Map();      // comanda → { zi, linii: Map(linie → { nou, vechi }), h, stare }
function cqStare(id) {
  const card = document.getElementById('cmd-' + id), x = CQ.get(id); if (!card) return;
  const s = card.querySelector('[data-cq]'); if (!s) return;
  s.innerHTML = !x ? '' : x.stare === 'eroare' ? `<span class="q-rau" role="alert">${esc(x.text)} Am pus înapoi cantitatea dinainte.</span><button type="button" class="btn sm" data-cq-reia="${id}">Reîncearcă</button>` : `<small class="salv ${x.stare === 'gata' ? 'gata' : ''}">${x.stare === 'gata' ? 'Salvat. Secția confirmă din nou.' : 'Se salvează'}</small>`;
}
const cqPune = (id, linie, v) => { const i = document.querySelector(`#cmd-${id} .q-n[data-l="${linie}"]`); if (i && i !== document.activeElement) i.value = cmdNr(v); };
function cqSchimba(c, l, v) {
  let x = CQ.get(c.id); if (x && x.stare === 'eroare') { CQ.delete(c.id); x = null; }
  if (!x) { x = { zi: c.zi, linii: new Map(), stare: 'asteapta' }; CQ.set(c.id, x); }
  const y = x.linii.get(l.id) || { vechi: Number(l.cantitate) }; y.nou = v; x.linii.set(l.id, y); l.cantitate = v;
  if (x.stare === 'trimite') { x.iar = true; return; }
  if ([...x.linii.values()].every(z => z.nou === z.vechi)) { clearTimeout(x.h); CQ.delete(c.id); return cqStare(c.id); }
  x.stare = 'asteapta'; clearTimeout(x.h); x.h = setTimeout(() => cqTrimite(c.id), 1100); cqStare(c.id);
}
async function cqTrimite(id) {
  const x = CQ.get(id); if (!x || x.stare === 'trimite') return;
  clearTimeout(x.h); x.stare = 'trimite'; x.iar = false; cqStare(id);
  const trimis = new Map([...x.linii].map(([k, y]) => [k, y.nou]));
  try {
    if (!navigator.onLine) throw new Error('network');
    // Comanda se recitește înainte de salvare: ce a schimbat altcineva între timp rămâne.
    const r = await cuTimp(SB.rpc('cmd_zi', { p_zi: x.zi })); if (r.error) throw r.error;
    const c = r.data.comenzi.find(o => o.id === id); if (!c || c.stare === 'anulata') throw new Error('Comanda nu mai e activă.');
    if ([...trimis.keys()].some(k => !c.linii.some(l => l.id === k))) throw new Error('Comanda s-a schimbat între timp.');
    const p = { id: c.id, fel: c.fel, zi: c.zi, client_id: c.client_id || null, client_nume: c.client_nume || '', space_id: c.space_id || null, telefon: c.telefon || '', avans: c.avans === undefined ? null : c.avans, livrare: c.livrare || '', ora: c.ora || '', tura: c.tura || null, aviz_pe: c.aviz_pe || '', nota: c.nota || '',
      linii: c.linii.map(l => ({ id: l.id, produs_id: l.produs_id || null, produs_nume: l.produs_id ? null : l.produs, sectie: l.sectie, cantitate: trimis.has(l.id) ? trimis.get(l.id) : Number(l.cantitate), unitate: l.unitate, detalii: l.detalii || '' })) };
    const s = await cuTimp(SB.rpc('cmd_salveaza', { p })); if (s.error) throw s.error;
    for (const [k, v] of trimis) { const y = x.linii.get(k); y.vechi = v; if (y.nou === v) x.linii.delete(k); }
    if (x.linii.size) { x.stare = 'asteapta'; return cqTrimite(id); }
    x.stare = 'gata'; cqStare(id);
    const reia = CMD.reia; setTimeout(() => { if (CQ.get(id) !== x || x.stare !== 'gata') return; CQ.delete(id); if (reia && document.getElementById('cmdBody') && !CQ.size && !document.querySelector('.ac-voal') && !(document.activeElement && document.activeElement.matches('.q-n'))) reia(); else cqStare(id); }, 1500);
  } catch (e) {
    console.error('Cantitate:', e); x.stare = 'eroare'; x.text = textEroare(e); vibreaza([40, 60, 40]);
    for (const [k, y] of x.linii) { const c = CMD.d && CMD.d.comenzi.find(o => o.id === id), l = c && c.linii.find(z => z.id === k); if (l) l.cantitate = y.vechi; const i = document.querySelector(`#cmd-${id} .q-n[data-l="${k}"]`); if (i) i.value = cmdNr(y.vechi); }
    cqStare(id);
    if (!document.getElementById('cmd-' + id)) toast('O cantitate nu s-a salvat încă în comandă.', true, { et: 'Reîncearcă', fa: () => cqReia(id) });
  }
}
function cqReia(id) {
  const x = CQ.get(id); if (!x) return; x.stare = 'asteapta';
  for (const [k, y] of x.linii) { const c = CMD.d && CMD.d.comenzi.find(o => o.id === id), l = c && c.linii.find(z => z.id === k); if (l) l.cantitate = y.nou; cqPune(id, k, y.nou); }
  cqTrimite(id);
}
document.addEventListener('click', e => { const b = e.target.closest('[data-cq-reia]'); if (b) cqReia(+b.dataset.cqReia); });
// Telefonul blocat sau aplicația închisă imediat după o apăsare: ce așteaptă pleacă acum.
document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'hidden') for (const [id, x] of CQ) if (x.stare === 'asteapta') cqTrimite(id); });
