// ---------- „Acum” pentru conducere ----------
// Sus trei cifre din P&L, jos coada de decizii: un singur card, două butoane, apoi vine următorul. Decizia pleacă după 5 secunde,
// cât timp se poate anula. Lista vine din decizii_de_luat, iar hotărârea se scrie cu decizie_ia (migrarea 20261224050000).
const CD_ANULARE = 5000, CD_SARIT = 400;   // al doilea clic dintr-un dublu-clic nu cade pe cardul nou
let CD = { uid: null, lista: null, facute: 0, erori: [], asteapta: new Map(), eroare: '', faraMigrare: false, pus: 0, t: 0, urgente: null, cifre: null };
const cdCheie = x => `${x.org}|${x.sursa}|${x.id}`;
const cdLipsaMigrare = e => /PGRST20|42883|schema cache|does not exist/i.test((e.code || '') + ' ' + (e.message || ''));
const cdMiscare = () => !matchMedia('(prefers-reduced-motion: reduce)').matches;
const cdZiua = t => new Intl.DateTimeFormat('ro-RO', { day: 'numeric', month: 'long', timeZone: TZ }).format(new Date(t));

function viewConducere(params) {
  if (CD.uid !== SB_USER_ID) CD = { uid: SB_USER_ID, lista: null, facute: 0, erori: [], asteapta: new Map(), eroare: '', faraMigrare: false, pus: 0, t: 0, urgente: null, cifre: null };
  setTimeout(() => { if (!document.getElementById('cdCoada')) return; cdIncarcaCifre(); cdIncarca(); cdUrgente(); cdWire(); ntDeseneaza(); ntIncarcaAcum(); }, 0);
  return `${acBanda(numeScurt(), '', 'h1')}<div class="ac cd">
    ${poatePL() ? `<div id="cdCifre">${cdCifreHtml()}</div>` : ''}
    <div id="cdAlarma">${prAlarmaHtml(CD.probleme || [])}</div>
    <div id="cdCoada" aria-live="polite">${cdCoadaHtml()}</div>
    <div id="cdUndo">${cdUndoHtml()}</div>
    ${ntAcum()}
    <div id="cdProbleme">${prProblemeHtml(CD.probleme || [])}</div>
    <div class="ac-lista cd-jos" id="cdJos">${cdJosHtml()}</div></div>`;
}

// ----- Cele trei cifre -----
// Luna cea mai nouă cu date. Dacă firma e împărțită pe bucăți și toate au luna completată, se adună bucățile; altfel P&L-ul pe firmă. Niciodată amândouă.
function cdDinPortal() {
  for (const an of [...new Set(PL.carti.map(c => c.year))].sort((a, b) => b - a)) for (let m = 12; m >= 1; m--) {
    const are = c => plAreDate((PL.luni[c.id] || {})[m]), carti = PL.carti.filter(c => c.year === an), buc = carti.filter(c => (c.settings || {}).bucata), firma = carti.filter(c => !(c.settings || {}).bucata && are(c)), pline = buc.filter(are);
    const alese = pline.length && (pline.length === buc.length || !firma.length) ? pline : firma;
    if (!alese.length) continue;
    const r = plAduna(alese.map(c => plCalc(PL.luni[c.id][m].data, plSetari(c)))), i = plInd(r), azi = ziLocala(), partial = alese === pline && pline.length < buc.length;
    const lipsa = i.gol ? 'fără vânzări trecute' : !r.cogs ? 'lipsește materia primă' : !r.munca ? 'lipsesc salariile' : '';
    return { pana: new Date(Date.UTC(an, m, 0)).toISOString().slice(0, 10), et: `${LUNI_LUNG[m - 1]} ${an}`, venit: i.gol ? null : i.venit, prime: lipsa ? null : i.prime, net: lipsa || !(r.controlabile + r.necontrolabile) ? null : i.net,
      lipsa: { venit: 'fără vânzări trecute', prime: lipsa, net: lipsa || 'lipsesc cheltuielile' },
      nota: [partial ? `${pline.length} din ${buc.length} P&L-uri completate` : '', `${an}-${String(m).padStart(2, '0')}` === azi.slice(0, 7) ? 'luna nu s-a încheiat' : ''].filter(Boolean).join(' · ') };
  }
  return null;
}
async function cdIncarcaCifre() {
  if (!poatePL()) return;
  let c; try {
    const calc = SB.rpc('pl_calculat', {}).then(r => (r.error ? null : r.data), () => null);   // vine cu migrarea; fără ea rămâne P&L-ul din portal
    await incarcaPL(); const p = await calc; c = cdDinPortal();
    if (p && (!c || p.pana_la > c.pana)) { const nr = v => v === null || v === undefined || !isFinite(+v) ? null : +v, l = 'lipsesc date din rapoarte';
      c = { et: `${cdZiua(p.de_la + 'T12:00:00Z')} – ${cdZiua(p.pana_la + 'T12:00:00Z')}`, venit: nr(p.venit), prime: nr(p.prime_pct), net: nr(p.profit_net), lipsa: { venit: l, prime: l, net: l }, nota: 'calculat din casă și facturi' + (p.status === 'provizoriu' ? ' · provizoriu' : '') }; }
    CD.cifre = c || { gol: true };
  } catch (e) { console.error('Cifrele:', e); CD.cifre = { eroare: true }; }
  const el = document.getElementById('cdCifre'); if (el) el.innerHTML = cdCifreHtml();
}
function cdCifreHtml() {
  const c = CD.cifre, f = (et, v, lipsa, rosu) => `<a class="ac-cifra ${rosu ? 'minus' : ''}" href="#/pl"><small>${et}</small><b>${v}</b>${lipsa ? `<span>${esc(lipsa)}</span>` : ''}</a>`;
  if (c && c.eroare) return '<div class="ac-stare ac-atent">Cifrele nu s-au putut încărca.</div>';
  if (c && c.gol) return `<div class="ac-cifre">${f('Vânzări nete', '—')}${f('Prime Cost', '—')}${f('Profit estimat', '—')}</div><p class="cd-sursa">Nicio lună completată în P&amp;L.</p>`;
  if (!c) return `<div class="ac-cifre" aria-busy="true">${f('Vânzări nete', '…')}${f('Prime Cost', '…')}${f('Profit estimat', '…')}</div><p class="cd-sursa">&nbsp;</p>`;
  return `<div class="ac-cifre">${f('Vânzări nete', lei(c.venit), c.venit === null && c.lipsa.venit)}${f('Prime Cost', pc(c.prime), c.prime === null && c.lipsa.prime)}${f('Profit estimat', lei(c.net), c.net === null && c.lipsa.net, c.net < 0)}</div>
    <p class="cd-sursa">${esc(c.et)}, lei${c.nota ? ' · ' + esc(c.nota) : ''}</p>`;
}

// ----- Coada -----
async function cdIncarca(facute = 0) {
  const uid = SB_USER_ID, birou = PR_ROL && areRol('CB2B') ? SB.rpc('productie_date', { p_space: null }).then(y => y, e => ({ error: e })) : null; let r, b = null; try { r = await SB.rpc('decizii_de_luat', {}); } catch (e) { r = { error: e }; }
  if (birou) { b = await birou; if (b.error) console.error('Producția:', b.error); }
  if (uid !== SB_USER_ID || CD.uid !== uid) return;
  CD.t = Date.now(); CD.faraMigrare = !!r.error && cdLipsaMigrare(r.error); CD.eroare = r.error && !CD.faraMigrare ? 'Deciziile nu s-au putut încărca.' : '';
  if (r.error) { if (!CD.faraMigrare) console.error('Deciziile:', r.error); CD.lista = CD.lista || []; }
  else { const pr = (r.data.find(x => x.sursa === 'comanda' && x.productie) || {}).productie; CD.probleme = pr ? prProbleme(pr.intrare, pr.azi, pr.gata) : [];
    for (const [id, h] of [['cdAlarma', prAlarmaHtml], ['cdProbleme', prProblemeHtml]]) { const el = document.getElementById(id); if (el) el.innerHTML = h(CD.probleme); }
    CD.erori = [...r.data.filter(x => x.sursa === 'eroare').map(x => x.titlu), ...(b && b.error ? ['Comenzile neclare de la producție nu s-au putut citi.'] : [])]; CD.lista = [...prBirou(b && b.data), ...r.data].filter(x => x.sursa !== 'eroare' && prDecizie(x) && !CD.asteapta.has(cdCheie(x))); CD.facute = facute; }
  cdDeseneaza();
}
function cdDeseneaza(iese) {
  const el = document.getElementById('cdCoada'); if (!el) return;
  const pune = () => { if (!el.isConnected) return; el.innerHTML = cdCoadaHtml(iese); CD.pus = Date.now(); const u = document.getElementById('cdUndo'); if (u) u.innerHTML = cdUndoHtml(); };
  const card = el.querySelector('.ac-card');
  const stai = iese ? bravo(card) : 0;
  if (!iese || !card || (!cdMiscare() && !stai)) return pune();
  CD.pus = Date.now(); card.inert = true;
  setTimeout(() => { if (!cdMiscare()) return pune(); card.style.setProperty('--cd-spre', iese === 'stanga' ? '-120%' : '120%'); card.classList.add('ac-iese'); setTimeout(pune, 200); }, stai);
}
function cdCoadaHtml(intra) {
  const L = CD.lista, reia = '<button class="ac-btn2" type="button" data-cd="reia">Încearcă din nou</button>';
  if (!L) return '<div class="ac-card"><p class="ac-text">Se încarcă…</p></div>';
  if (CD.faraMigrare) return cdUrgenteHtml();
  if (CD.eroare && !L.length) return `<div class="ac-card"><div class="ac-stare ac-atent">${esc(CD.eroare)}</div>${reia}</div>`;
  const er = CD.erori.length ? `<p class="cd-erori">${CD.erori.map(esc).join(' ')}</p>` : '';
  if (!L.length) return er ? `<div class="ac-card"><div class="ac-stare ac-atent">Nu am putut citi tot.</div>${er}${reia}</div>`
    : `<div class="ac-card ${intra ? 'ac-intra' : ''}"><div class="ac-stare"><b>Nimic de hotărât</b>${CD.facute ? `<span>${CD.facute === 1 ? 'O decizie luată' : CD.facute + ' decizii luate'} acum.</span>` : '<span>Cardurile apar aici când e nevoie de tine.</span>'}</div></div>`;
  const tot = CD.facute + L.length;
  return `<p class="ac-prog-t">Card ${CD.facute + 1} din ${tot}</p>${tot > 1 ? `<div class="ac-prog"><i style="width:${Math.round(CD.facute / tot * 100)}%"></i></div>` : ''}${cdCardHtml(L[0], intra)}${er}`;
}
const cdOra = t => `${cdZiua(t)}, ${oraLocala(t)}`;
const cdLinie = l => `${l.cantitate ? esc(l.cantitate) + ' ' + esc(l.unitate || 'buc') : '? buc'} · ${esc(l.produs_nume || 'produs neclar')}${l.detalii ? ` <small>${esc(l.detalii)}</small>` : ''}`;
function cdCardHtml(x, intra) {
  const p = x.sursa === 'whatsapp' ? x.propunere || {} : {}, ev = x.actiune === 'eveniment', rand = (a, b) => b ? `<div class="ac-rand"><span>${a}</span><b>${b}</b></div>` : '';
  const zi = p.zi && /^\d{4}-\d\d-\d\d$/.test(p.zi) ? ziUman(p.zi) : '';
  const doar = x.sursa === 'comanda' || !!x.problema;   // comanda magazinelor și problemele biroului: un singur buton, fără ajustare
  const corp = x.problema ? `${x.text ? `<p class="ac-text">${esc(x.text)}</p>` : ''}${prLipsaRanduri(x.problema)}` : doar ? vtDecizie(x) : x.sursa === 'raport' ? `${x.text ? `<p class="ac-text">${esc(x.text)}</p>` : ''}${x.propunere ? `<p class="ac-text cd-prop"><b>Propunere</b> ${esc(x.propunere)}</p>` : ''}`
    : x.sursa === 'pontaj' ? `<div class="ac-lista">${rand('Intrare', cdOra(x.intrare))}${rand('Ieșire', x.iesire ? cdOra(x.iesire) : 'lipsește')}</div><p class="ac-text">${esc(x.text || '')}</p>`
    : `<div class="ac-lista">${rand('Când', esc([zi, ev ? p.ora_start : p.ora, !ev && p.tura ? 'tura ' + p.tura : ''].filter(Boolean).join(', ')))}${rand('Unde', esc(ev ? p.loc || '' : p.livrare || (p.space_id ? numeLoc(p.space_id) : '')))}${ev || x.actiune === 'anulare' ? '' : (p.linii || []).slice(0, 6).map(l => `<div class="ac-rand"><b>${cdLinie(l)}</b></div>`).join('')}${(p.linii || []).length > 6 ? `<div class="ac-rand"><span>și încă ${p.linii.length - 6}</span></div>` : ''}</div>${p.nota ? `<p class="ac-text">${esc(p.nota)}</p>` : ''}`;
  const det = x.sursa === 'raport' ? [...(x.detalii || []).map(([a, b]) => `${esc(a)}: <b>${esc(b)}</b>`), x.cauza ? `${x.ipoteza ? 'Cauză posibilă' : 'Cauză'}: ${esc(x.cauza)}` : '', x.provizoriu ? 'Cifre provizorii: lipsesc date.' : ''].filter(Boolean)
    : x.sursa === 'whatsapp' ? [x.text ? `<q>${esc(x.text)}</q>` : '', x.poze ? `${x.poze} ${x.poze === 1 ? 'poză' : 'poze'} în conversație` : ''].filter(Boolean) : [];
  return `<article class="ac-card cd-card ${intra ? 'ac-intra' : ''}" data-cheie="${esc(cdCheie(x))}" ${doar ? 'data-doar-done' : ''}><span class="ac-et ${x.gravitate === 'alarma' || (x.de_verificat || []).length ? 'ac-atent' : ''}">${esc(x.eticheta)}</span>
    <h2 class="ac-titlu" tabindex="-1">${esc(x.titlu)}</h2>${corp}
    ${(x.de_verificat || []).length ? `<ul class="cd-verif">${x.de_verificat.map(v => `<li>${esc(v)}</li>`).join('')}</ul>` : ''}
    ${det.length ? `<details class="ac-detalii"><summary>${x.sursa === 'whatsapp' ? 'Mesajul primit' : 'Detalii'}</summary><ul>${det.map(d => `<li>${d}</li>`).join('')}</ul></details>` : ''}
    ${x.eroare ? `<div class="ac-stare ac-atent" role="alert">${esc(x.eroare)}</div>` : ''}
    <div class="ac-doi"><button class="ac-btn" type="button" data-cd="aproba">${doar ? 'Done' : 'Aprobă'}</button>${doar ? '' : '<button class="ac-btn cd-alt" type="button" data-cd="ajusteaza">Ajustează</button>'}</div>
    ${CD.lista.length > 1 ? '<button class="ac-btn2" type="button" data-cd="tarziu">Mai târziu</button>' : ''}</article>`;
}

// ----- Hotărârea: pleacă după 5 secunde, dacă nu e anulată -----
const CD_FACUT = { aproba: 'Aprobat', ajusteaza: 'Aprobat cu schimbări', respinge: 'Respins' };
function cdUndoHtml() {
  const u = [...CD.asteapta.values()].filter(a => !a.pleaca).pop();
  return u ? `<div class="ac-undo" role="status"><span>${u.x.problema ? 'Salvat' : CD_FACUT[u.decizie]}</span><button type="button" data-cd="anuleaza">Anulează</button></div>` : '';
}
function cdHotaraste(x, decizie, nota = '', date = null, spre = 'dreapta') {
  const k = cdCheie(x); if (CD.asteapta.has(k)) return;
  x.eroare = ''; CD.lista = CD.lista.filter(y => cdCheie(y) !== k); CD.facute++;
  const a = { x, decizie, nota, date, pleaca: false, uid: SB_USER_ID }; a.h = setTimeout(() => cdTrimite(a), CD_ANULARE);
  CD.asteapta.set(k, a); cdDeseneaza(spre);
}
async function cdTrimite(a) {
  if (a.pleaca || a.uid !== SB_USER_ID) return; a.pleaca = true; clearTimeout(a.h);
  const de = CD, k = cdCheie(a.x), u = document.getElementById('cdUndo'); if (u) u.innerHTML = cdUndoHtml();
  let r; try { r = a.x.problema && PR_LINII.includes(a.x.problema.fel) ? { data: await prLinieGata(a.x.problema, null) } : a.x.problema ? await SB.rpc('productie_gata', { p_zi: a.x.azi, p_ce: a.x.id, p_space: null, p_vazut: { nume: a.x.problema.nume, ce: a.x.problema.ce } }) : await SB.rpc('decizie_ia', { p_org: a.x.org, p_sursa: a.x.sursa, p_id: String(a.x.id), p_decizie: a.decizie, p_nota: a.nota, p_date: a.date }); } catch (e) { r = { error: e }; }
  de.asteapta.delete(k); if (de !== CD) return;
  // O comandă neclară: după Done, sau dacă s-a schimbat între timp, lista se citește din nou, ca să apară ce a intrat după ea.
  if (a.x.problema && (!r.error || prSchimbat(r.error))) { if (r.error) toast(acEroare(r.error), true); return cdIncarca(Math.max(0, CD.facute - (r.error ? 1 : 0))); }
  if (r.error) { console.error('Decizia:', r.error);   // cardul se întoarce în față, cu motivul
    a.x.eroare = /fetch|network|timeout|load failed/i.test(r.error.message || '') ? 'Încă nu s-a salvat, semnalul e slab. Decizia te așteaptă aici: apasă din nou.' : 'Încă nu s-a salvat. ' + (r.error.message || '');
    cdInapoi(a.x); if (!document.getElementById('cdCoada')) toast('O decizie nu s-a salvat încă. Te așteaptă în „Acum”.', true); return; }
  if (r.data && r.data.stare === 'deja' && !r.data.eu) toast(`Hotărât deja${r.data.de ? ' de ' + r.data.de : ''}: ${(CD_FACUT[r.data.decizie] || '').toLowerCase()}.`);
  boUitaHotarare(a.x);
  if (r.data && r.data.stare === 'salvat' && a.x.sursa === 'raport' && a.decizie !== 'respinge' && !r.data.anuntati) toast('Notat. Niciun coleg nu a primit mesaj.');
}
function cdInapoi(x) { CD.lista = [x, ...(CD.lista || []).filter(y => cdCheie(y) !== cdCheie(x))]; CD.facute = Math.max(0, CD.facute - 1); acInchideFoaia(); cdDeseneaza(); }
function cdAnuleaza() { const a = [...CD.asteapta.values()].filter(y => !y.pleaca).pop(); if (!a) return; clearTimeout(a.h); CD.asteapta.delete(cdCheie(a.x)); cdInapoi(a.x); }
// Telefonul închis imediat după apăsare: decizia pleacă atunci, nu se pierde.
document.addEventListener('visibilitychange', () => {
  if (document.hidden) { for (const a of CD.asteapta.values()) cdTrimite(a); return; }
  if (document.getElementById('cdCoada') && Date.now() - CD.t > 60000 && !CD.asteapta.size && !document.querySelector('.ac-voal')) { cdIncarca(); cdUrgente(); ntIncarcaAcum(); }
});

function cdApasa(ce, spre) {
  if (ce === 'reia') { CD.lista = null; cdDeseneaza(); return cdIncarca(); }
  if (ce === 'anuleaza') return cdAnuleaza();
  if (ce === 'toate') return deschideToate();
  if (Date.now() - CD.pus < CD_SARIT) return;
  const x = CD.lista && CD.lista[0]; if (!x) return;
  if (ce === 'tarziu') { CD.lista = [...CD.lista.slice(1), x]; return cdDeseneaza('stanga'); }
  if (ce === 'aproba' && x.plan) return cdHotaraste(x, 'aproba', '', { productie: prAmprenta(x.plan, 'aproba') }, spre);   // ce a văzut la Done, ca schimbările de după să se poată arăta
  if (ce === 'aproba' && (x.direct || x.problema)) return cdHotaraste(x, 'aproba', '', null, spre);
  if (x.sursa === 'comanda' || x.problema) return;
  boDecide(x);      // foaia, pas cu pas: src/birou-foi.js
}
function cdWire() {
  const rad = document.querySelector('.ac.cd'); if (!rad || rad.dataset.gata) return; rad.dataset.gata = 1;
  rad.addEventListener('click', e => { const b = e.target.closest('[data-cd]'); if (b) cdApasa(b.dataset.cd); });
  // Glisare: dreapta aprobă (cu anulare), stânga ajustează.
  let g = null;
  const gata = lasa => { if (!g) return; const { card, dx, tras } = g; g = null; card.classList.remove('cd-tras', 'cd-da', 'cd-aj'); card.style.transform = '';
    if (!lasa || !tras || Math.abs(dx) < 96) return; CD.pus = 0; cdApasa(dx > 0 ? 'aproba' : 'ajusteaza'); };
  rad.addEventListener('pointerdown', e => { const card = e.target.closest('.cd-card'); if (!card || e.button || e.target.closest('button, a, summary, input, q')) return; g = { card, x: e.clientX, y: e.clientY, dx: 0, tras: false, id: e.pointerId }; });
  rad.addEventListener('pointermove', e => { if (!g || e.pointerId !== g.id) return; g.dx = e.clientX - g.x;
    if (!g.tras) { if (Math.abs(e.clientY - g.y) > 12) { g = null; return; } if (Math.abs(g.dx) < 10) return; g.tras = true; g.card.classList.add('cd-tras'); try { g.card.setPointerCapture(e.pointerId); } catch (x) {} }
    g.card.style.transform = `translateX(${g.dx}px) rotate(${cdMiscare() ? g.dx / 40 : 0}deg)`; g.card.classList.toggle('cd-da', g.dx > 60); g.card.classList.toggle('cd-aj', g.dx < -60 && !g.card.hasAttribute('data-doar-done')); });
  rad.addEventListener('pointerup', () => gata(true)); rad.addEventListener('pointercancel', () => gata(false));
}

// ----- Ce e urgent la locații: un rând mic; întreaga listă doar când coada nu e instalată -----
async function cdUrgente() {
  const azi = ziLocala(), uid = SB_USER_ID, un = r => r.then(x => (x.error ? null : x.data), () => null);
  const [tb, rr] = await Promise.all([un(SB.rpc('tablou_bord', { p_space: null })), un(SB.from('checklist_runs').select('id').eq('day', azi))]);
  const nef = rr && rr.length ? await un(SB.from('checklist_marks').select('run_id').eq('status', 'nefacut').in('run_id', rr.map(x => x.id))) : [];
  if (uid !== SB_USER_ID) return;
  if (!tb) CD.urgente = { eroare: true };
  else { const L = tb.locatii || [], n = f => L.reduce((s, l) => s + (f(l) || 0), 0), urg = n(l => (l.semnalari || {}).urgente);
    CD.urgente = { randuri: [[n(l => (l.lipsesc || []).length), 'Oameni care lipsesc', '', ORAR_SEF ? '#/orar?acum=1' : '#/echipa?tab=azi'], [n(l => (l.semnalari || {}).deschise), 'Semnalări deschise', urg ? `${urg} ${urg === 1 ? 'urgentă' : 'urgente'}` : '', '#/semnalari'],
      [n(l => (l.comenzi || {}).de_confirmat) + (tb.b2b_de_confirmat || 0), 'Rânduri de comandă de confirmat', '', '#/comenzi'], [(nef || []).length, 'Pași nefăcuți azi', '', '#/activitate']].filter(r => r[0]) }; }
  const j = document.getElementById('cdJos'); if (j) j.innerHTML = cdJosHtml(); if (CD.faraMigrare) cdDeseneaza();
}
function cdUrgenteHtml() {
  const u = CD.urgente; if (!u) return '<div class="ac-card"><p class="ac-text">Se încarcă…</p></div>';
  if (u.eroare) return '<div class="ac-card"><div class="ac-stare ac-atent">Datele de azi nu s-au putut încărca.</div><button class="ac-btn2" type="button" data-cd="reia">Încearcă din nou</button></div>';
  return u.randuri.length ? `<h2 class="ac-et">De rezolvat</h2><div class="ac-lista">${u.randuri.map(([n, et, sub, h]) => `<a class="ac-rand" href="${h}"><b>${et}${sub ? `<small>${sub}</small>` : ''}</b><i class="cd-nr">${n}</i></a>`).join('')}</div>` : '<div class="ac-card"><div class="ac-stare"><b>Nimic de rezolvat acum</b></div></div>';
}
function cdJosHtml() {
  const n = !CD.faraMigrare && CD.urgente && CD.urgente.randuri ? CD.urgente.randuri.reduce((s, r) => s + r[0], 0) : 0;
  return `${rcVede() ? '<a class="ac-rand" href="#/recomandari"><b>Comanda magazinului</b></a>' : VT_ROL === 'agent' ? '<a class="ac-rand" href="#/comanda-agent"><b>Comanda magazinelor</b></a>' : ''}${clVede() ? '<a class="ac-rand" href="#/clienti"><b>Comenzile clienților</b></a>' : ''}<a class="ac-rand" href="${gmVede() ? '#/firma' : '#/tablou'}"><b>${gmVede() ? 'Firma azi' : 'Locațiile, acum'}</b>${n ? `<i class="cd-nr" aria-label="${n} de rezolvat">${n}</i>` : ''}</a>${typeof deschideToate === 'function' ? '<button class="ac-rand" type="button" data-cd="toate"><b>Toate paginile</b></button>' : ''}`;
}
// Ieșirea din cont în cele 5 secunde: ce s-a hotărât pleacă înainte.
document.addEventListener('click', e => { if (e.target.closest('#logout')) for (const a of CD.asteapta.values()) cdTrimite(a); }, true);
