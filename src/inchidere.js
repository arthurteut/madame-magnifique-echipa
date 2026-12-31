// ---------- Închiderea zilei (#/inchidere): magazinul închide pe pași, contabilitatea lămurește, conducerea pune regulile ----------
// Baza socotește și hotărăște starea (migrarea 0090); aici se vede numai pasul curent, cu un singur Done. Pozele merg în spațiul privat „casa”.
let IZ_V = false, IZ_ROL = null, IZ = null, IZ_PAS = '', IZ_LUCRU = '', IZ_EROARE = '', IZ_BAN = '', IZ_DIN = false, IZ_FOC = '', IZ_ORD = 0;   // IZ_BAN: cupiura aleasă; IZ_DIN: deschisă din total
const IZ_C = {}, IZ_SARITE = new Set(), IZ_DESCHISE = new Set();   // ce a scris omul și încă nu s-a salvat, ce pas a sărit, ce rând e deschis
const izGoleste = () => { IZ = null; IZ_PAS = IZ_LUCRU = IZ_EROARE = IZ_BAN = IZ_FOC = ''; IZ_DIN = false; for (const k in IZ_C) delete IZ_C[k]; IZ_SARITE.clear(); IZ_DESCHISE.clear(); };
const izVerifica = async () => { izGoleste(); izPuneRol(await SB.rpc('inchidere_am').then(r => r.error ? null : r.data || null, () => null)); };
const izPuneRol = r => { IZ_V = r === 'V'; IZ_ROL = IZ_V ? 'RL' : r; };   // vânzătorul de pe tură are aceiași pași, numai pentru azi; magazinul îl spune baza, din tură
// Rândul de pe „Acum” al vânzătorului de pe tură: apare cu o oră înainte de închidere. Responsabilul are închiderea în agenda lui.
function izRandAcum(s) {
  const o = s.inchide && (hm(s.inchideLa) || oraLocatie(s.loc, ziLocala(), 'closes'));   // ora de azi, cu excepțiile din program (0101); altfel, programul obișnuit
  return s.inchide && (!o || Date.now() >= new Date(laOra(ziLocala(), o)) - 36e5) ? `<a class="ac-scrie" href="#/inchidere">${ICON.check}<span>Închiderea zilei</span></a>` : '';
}
const izMeniu = a => IZ_ROL ? [[IZ_ROL === 'EC' ? 'Închiderile de zi' : IZ_ROL === 'GM' ? 'Reguli la închidere' : 'Închiderea zilei', '#/inchidere', a === 'inchidere']] : [];
const izZi = z => new Date(z + 'T12:00:00').toLocaleDateString('ro-RO', { weekday: 'long', day: 'numeric', month: 'long' }), izMare = t => t ? t[0].toUpperCase() + t.slice(1) : '';
const izUrl = zi => '#/inchidere' + (zi ? '?zi=' + zi : '');

function viewInchidere(params) {
  const loc = IZ_ROL === 'RL' && !IZ_V ? rlLoc(params) : '', zi = !IZ_V && /^\d{4}-\d\d-\d\d$/.test(params.zi || '') ? params.zi : '';
  if (IZ && (IZ.uid !== SB_USER_ID || IZ.loc !== loc || IZ.cerut !== zi)) izGoleste(); IZ_EROARE = ''; setTimeout(izIncarca, 0);
  return `<div class="kt iz ${IZ_ROL === 'RL' ? 'iz-om' : ''}" id="iz" data-loc="${esc(loc)}" data-zi="${zi}"><section class="band kt-band"><div class="wrap">${zi && IZ_ROL === 'RL' ? '<a class="kt-inapoi" href="#/inchidere">Azi</a>' : ''}<h1 id="izTitlu">${IZ_ROL === 'EC' ? 'Închiderile de zi' : IZ_ROL === 'GM' ? 'Reguli la închidere' : loc ? esc(numeLoc(loc)) : 'Închiderea zilei'}</h1><p id="izSus"></p></div></section><div class="kt-corp" id="izCorp"><p>Se încarcă…</p></div></div>`;
}
const izCere = (c = document.getElementById('iz')) => IZ_ROL === 'EC' ? ['inchideri_ec', {}] : IZ_ROL === 'GM' ? ['inchidere_setari', {}] : ['inchidere_ecran', { p_space: c.dataset.loc || null, ...(c.dataset.zi ? { p_zi: c.dataset.zi } : {}) }];
async function izIncarca() {
  const c = document.getElementById('iz'); if (!c) return; const { loc, zi } = c.dataset, uid = SB_USER_ID; if (IZ) izDeseneaza();
  let d = null; try { d = await cuTimp(clCheama(...izCere(c))); } catch (e) { console.error('Închiderea zilei:', e); }
  const acum = document.getElementById('iz'); if (!acum || acum.dataset.loc !== loc || acum.dataset.zi !== zi || uid !== SB_USER_ID) return;
  if (d) izPune(d); else if (!IZ) document.getElementById('izCorp').innerHTML = '<article class="ac-bloc kt-card"><h2>Pagina nu s-a putut încărca</h2><p>Verifică internetul și încearcă din nou.</p></article><button class="ac-btn" type="button" data-iz="reia">Încearcă din nou</button>'; else toast('Fără legătură; vezi ce s-a citit ultima dată.', true);
}
function izPune(d) { const c = document.getElementById('iz'); IZ = { d, uid: SB_USER_ID, loc: c ? c.dataset.loc : IZ.loc, cerut: c ? c.dataset.zi : IZ.cerut }; if (IZ_ROL === 'RL') izCiorna(); izDeseneaza(); }
function izDeseneaza() {
  const c = document.getElementById('izCorp'); if (!c || !IZ) return; const f = document.activeElement, foc = f && c.contains(f) && f.dataset.izC;
  if (IZ_ROL !== 'RL') c.innerHTML = IZ_ROL === 'EC' ? izEc() : izGm();
  else { const o = izOrdine(), inainte = IZ_ORD; IZ_ORD = o; mvPune(c, izZiua(), o < inainte ? -1 : 1); }   // Înapoi vine din stânga, Done din dreapta
  if (foc) { const x = c.querySelector(`[data-iz-c="${foc}"]`); if (x) x.focus({ preventScroll: true }); }
  // Altă cupiură: tastatura rămâne deschisă, iar Done încape deasupra ei.
  const b = c.querySelector('[data-iz-foc]'), k = b ? b.dataset.izC : ''; if (b && k !== IZ_FOC && !IZ_LUCRU) { b.focus({ preventScroll: true }); b.select(); const u = /^c:/.test(k) && c.querySelector('.iz-sus'); if (u) u.scrollIntoView({ block: 'start', behavior: 'instant' }); } if (!IZ_LUCRU) IZ_FOC = k;
}
// ----- Bucățile comune -----
const izVal = (k, implicit = '') => IZ_C[k] === undefined ? implicit : IZ_C[k];
const izCampHtml = (k, nume, implicit, ajutor = '') => `<label class="iz-suma">${nume}<span><input class="field" type="text" inputmode="decimal" enterkeyhint="next" autocomplete="off" data-iz-c="${k}" value="${esc(izVal(k, implicit))}"><i>lei</i></span>${ajutor ? `<small>${ajutor}</small>` : ''}</label>`;   // ajutor: de unde se ia suma
const izEr = () => IZ_EROARE ? `<p class="kt-err" ${IZ_ROL === 'RL' ? 'data-mv="er"' : ''} role="alert">${esc(IZ_EROARE)}</p>` : '';
const izDone = (fa, x = '', text = 'Done') => `${izEr()}<button class="ac-btn ${/Confirmă/.test(text) ? 'verde' : ''}" type="button" ${IZ_ROL === 'RL' ? `data-mv="done-${fa}"` : ''} data-iz="${fa}" ${x} ${IZ_LUCRU ? 'disabled' : ''}>${IZ_LUCRU === fa ? 'Se salvează…' : text}</button>`;
const izPozaHtml = (k, nume, are, cale) => `<div class="iz-poza"><label class="kt-b kt-fis ${IZ_LUCRU ? 'ocupat' : ''}">${IZ_LUCRU === 'poza-' + k ? 'Se trimite…' : are ? 'Refă poza' : `Fă poza: ${nume}`}<input type="file" accept="image/*" capture="environment" data-iz-poza="${k}" aria-label="Poza: ${nume}" ${IZ_LUCRU ? 'disabled' : ''}></label>${are ? cale ? `<button class="iz-leg" type="button" data-iz="vezi" data-cale="${esc(cale)}">✓ Poza e salvată</button>` : '<span class="iz-ok">✓ Poza e salvată</span>' : ''}</div>`;
const izCumHtml = p => { const d = (D.docs || []).find(x => x.procedure_code === 'PR-10.5'), L = d ? izCum(d.body, p) : []; return L.length ? `<details class="kt-d ac-bloc" data-mv="cum" data-mv-v="${p}" data-iz-d="cum" ${IZ_DESCHISE.has('cum') ? 'open' : ''}><summary><span class="kt-ce"><b>Cum se face</b></span></summary><ol>${L.map(x => `<li>${esc(x)}</li>`).join('')}</ol></details>` : ''; };
const izDe = () => IZ.d.ziua.trimisa_la && IZ_C.dece ? `<label class="kt-cu" data-mv="dece">De ce corectezi<input class="field" data-iz-foc type="text" maxlength="200" autocomplete="off" data-iz-c="motiv" value="${esc(izVal('motiv'))}"></label>` : '';
// Cerut de Arthur la 31.12.2026: monetarul, procesul-verbal și folia spun pentru ce magazin și ce zi sunt; numele vine din bază, omul nu îl alege.
const izLoc = (nume, zi) => `<p class="iz-loc"><b>${esc(nume)}</b>, ${izZi(zi)}</p>`, izLocul = () => izLoc(IZ.d.nume, IZ.d.zi);
// ----- Magazinul: ziua, pas cu pas -----
const izCheie = () => `iz-${SB_USER_ID}-${IZ.d.space_id}-${IZ.d.zi}`;   // numărătoarea nu se pierde dacă telefonul se închide la mijloc
function izCiorna() { if (IZ_C.citit) return; IZ_C.citit = 1; try { for (const k of Object.keys(localStorage)) if (/^iz-.*\d{4}-\d\d-\d\d$/.test(k) && k.slice(-10) < IZ.d.azi && k !== izCheie()) localStorage.removeItem(k); for (const [k, v] of Object.entries(JSON.parse(localStorage.getItem(izCheie())) || {})) if (IZ_C[k] === undefined) IZ_C[k] = v; } catch (e) {} }
const izTine = () => { try { const c = Object.entries(IZ_C).filter(([k]) => !['citit', 'dece'].includes(k)); if (c.length) localStorage.setItem(izCheie(), JSON.stringify(Object.fromEntries(c))); else localStorage.removeItem(izCheie()); } catch (e) {} };
const izUita = (...k) => { for (const x of Object.keys(IZ_C)) if (k.some(p => x === p || x.startsWith(p + ':'))) delete IZ_C[x]; izTine(); };
const izPasul = () => IZ_PAS || (IZ.d.ziua.trimisa_la ? '' : izUrmator(IZ.d.ziua, [...IZ_SARITE], IZ.d.cupiuri));
const izOrdine = () => { const p = izPasul(), i = IZ_PASI.findIndex(([k]) => k === p); return i < 0 ? 1e3 : i * 20 + (izBaniE(p) ? (izCup(p) === 'total' ? 19 : izCupiuri(p, IZ.d.cupiuri).findIndex(v => String(v) === String(izCup(p)))) : 0); };
const izArt = x => { const p = izPasul(), pv = p === 'pv' && izPvAcum(); return `<article class="ac-bloc iz-pas" data-mv="pas" data-mv-h data-mv-v="${p}${izBaniE(p) ? '-' + izCup(p) : pv ? '-' + pv.id : ''}" ${x || ''}>`; };
function izZiua() {
  const d = IZ.d, z = d.ziua, p = izPasul(); document.getElementById('izTitlu').textContent = d.nume; document.getElementById('izSus').textContent = `Închiderea zilei, ${izZi(d.zi)}`;
  if (!d.pornit) return '<article class="ac-bloc kt-card"><h2>Nu este pornită încă</h2></article>'; if (d.inchis) return '<article class="ac-bloc kt-card"><h2>Magazinul este închis</h2></article>' + izZile();
  const trimis = !!z.trimisa_la, L = izDrum(z, d.cupiuri), i = L.findIndex(x => x.pas === p), bani = izBaniE(p), cup = bani ? izCup(p) : '', la = bani ? izAlCatelea(p, d.cupiuri, cup) : '', j = la ? +la.split(' ')[1] - 1 : 0, inPv = p === 'pv' && izPvInapoi(true), inapoi = p && (IZ_DIN || inPv || (bani && la && j > 0) || (!trimis && i > 0));
  const sus = p && (!trimis || la || inPv) ? `<div class="iz-sus" data-mv="sus">${inapoi ? '<button class="iz-leg" type="button" data-iz="inapoi">Înapoi</button>' : '<span></span>'}<p>${[trimis ? '' : `Pasul ${i + 1} din ${L.length}`, la].filter(Boolean).join(' · ')}</p><progress max="${L.length}" value="${i + (la ? j / izCupiuri(p, d.cupiuri).length : 0)}" aria-hidden="true"></progress></div>` : '';
  const ecran = { vectron: izVectron, pos: izPos, numerar: izNumerar, poza: izPozaZ, bancnote: izMonetar, monede: izMonetar, pv: izPv, gata: izPreda }[p];
  return `${sus}${p ? ecran(p) : izStarea()}${p ? izCumHtml(p) : ''}${p && p !== 'gata' && !trimis ? `<button class="iz-leg iz-mijloc" type="button" data-mv="sari" data-iz="sari" data-k="${p}" ${IZ_LUCRU ? 'disabled' : ''}>${p === 'pv' ? 'Nu știu acum' : 'Completez mai târziu'}</button>` : ''}${p && IZ_PAS && trimis ? '<button class="iz-leg iz-mijloc" type="button" data-iz="pas" data-k="">Înapoi la ziua mea</button>' : ''}${!p || (d.zi === d.azi && p === 'vectron' && z.stare === 'neinchisa') ? izZile() : ''}`;
}
const izPasHtml = (titlu, corp) => `${izArt()}<h2>${titlu}</h2>${izLocul()}${corp}</article>`;
const izSumaHtml = (pas, titlu, ajutor, v, live = '') => izPasHtml(titlu, `<p>${ajutor}</p><label class="iz-suma"><span><input class="field" type="text" inputmode="decimal" enterkeyhint="done" autocomplete="off" aria-label="${titlu}" data-iz-c="${pas}" value="${esc(izVal(pas, izCamp(v)))}"><i>lei</i></span></label>${live}${izDe()}${izDone(pas)}`);
const izVectron = () => izSumaHtml('vectron', 'Suma de card din Vectron', 'Pe casa Vectron: Funcții → Raport X. Copiază totalul plătit cu cardul.', IZ.d.ziua.card_vectron);
const izPos = () => izSumaHtml('pos', 'Suma de pe aparatul de card (POS)', 'Pe aparatul de card: Raport Totaluri → Print. Copiază totalul de pe bonul ieșit, nu suma din Vectron.', IZ.d.ziua.card_pos, `<div class="iz-dif" id="izLive" aria-live="polite">${izCardLive()}</div>`);
const izCardLive = () => { const z = IZ.d.ziua, v = izBani(z.card_vectron), p = izSuma(izVal('pos', izCamp(z.card_pos))); return v == null || p == null || Number.isNaN(p) ? '' : v === p ? mvSemafor('verde', 'Cardul bate', 'bate') : mvSemafor('galben', izMare(izDif(p - v, 'card')), 'nubate'); };
const izNumerar = () => izSumaHtml('numerar', 'Suma de numerar din Raportul Z', 'Scoate Raportul Z pe casa Vectron: Funcții → Închidere de zi. Copiază totalul încasat cash.', IZ.d.ziua.numerar_z);
// Poza ține singură ecranul: întâi butonul care deschide camera, apoi Done.
const izPozaPas = (k, cale) => cale ? `${izPozaHtml(k, '', cale, cale)}` : `${izEr()}<label class="ac-btn kt-fis iz-cam ${IZ_LUCRU ? 'ocupat' : ''}">${IZ_LUCRU === 'poza-' + k ? 'Se trimite…' : 'Fă poza'}<input type="file" accept="image/*" capture="environment" data-iz-poza="${k}" aria-label="Fă poza" ${IZ_LUCRU ? 'disabled' : ''}></label>`;
const izPozaZ = () => { const z = IZ.d.ziua; return izPasHtml('Poza Raportului Z', `<p>Pune raportul întins, cu totalurile la vedere.</p>${izPozaPas('z', z.poza_z)}${z.poza_z ? izDe() + izDone('poza') : ''}`); };
const izScris = () => { const c = IZ.d.ziua.cupiuri || {}; return Object.fromEntries(IZ.d.cupiuri.map(v => [v, izVal('c:' + v, c[v] == null ? '' : String(c[v]))])); };
// Banii: o cupiură pe ecran, câte bucăți, Done, apoi următoarea; la capăt, totalul, cu întoarcere la oricare.
const izBaniE = p => p === 'bancnote' || p === 'monede', izCup = p => izCupAcum(p, IZ.d.cupiuri, izScris(), IZ_BAN, !!IZ.d.ziua.trimisa_la);
const izCupLa = (pas, cup = '', din = false) => { IZ_PAS = cup === 'total' && izCupiuri('monede', IZ.d.cupiuri).length ? 'monede' : pas; IZ_BAN = cup; IZ_DIN = din; IZ_EROARE = ''; izDeseneaza(); if (izCup(IZ_PAS) === 'total') window.scrollTo(0, 0); };
const izN = (b, k) => b == null ? 'de stabilit' : `<i data-n="${b}" data-nk="${k}">${izLei(b)}</i>`;
const izMonLive = cup => {
  const s = izScris(), n = izNumara(IZ.d.cupiuri, s), f = izBani(IZ.d.fond), r = v => /^\d{1,5}$/.test(String(s[v]).trim()) ? izN(izBani(v) * +s[v], 'fac') : '…';
  return cup !== 'total' ? `<span>Fac <b>${r(cup)}</b></span><span>Până acum <b>${izN(n.total, 'total')}</b></span>` : `<span>Total numărat<b>${izN(n.gata ? n.total : null, 'total')}</b></span><span>Fondul rămâne în casă<b>${izLei(f)}</b></span><span class="tare">În folie<b>${izN(n.gata ? n.total - f : null, 'folie')}</b></span>`;
};
function izMonetar(pas) {
  const s = izScris(), cup = izCup(pas), C = izCupiuri(pas, IZ.d.cupiuri), live = `<div class="iz-total ${cup === 'total' ? '' : 'iz-fac'}" id="izLive" aria-live="polite">${izMonLive(cup)}</div>`;
  IZ_BAN = cup;   // cât timp scrie, omul rămâne pe cupiura de pe ecran, nu trece singur la prima nenumărată
  if (cup === 'total') return izPasHtml('Banii din sertar', `<div class="iz-cupe">${IZ.d.cupiuri.map(v => `<button type="button" data-iz="cup" data-k="${v}" aria-label="${izCupiura(v)}, ${String(s[v]).trim() || 'nenumărat'}, schimbă">${izCupiura(v)}<b>${esc(String(s[v]).trim() || '…')}</b></button>`).join('')}</div>${live}${izDe()}${izDone(pas)}`);
  return izPasHtml(`${pas === 'monede' ? 'Monede' : 'Bancnote'} de ${izCupiura(cup)}`, `<label class="iz-suma"><small>Câte bucăți sunt în sertar, nu suma lor.${pas === 'bancnote' && String(cup) === String(C[0]) ? ` Numără și cei ${izLei(izBani(IZ.d.fond))} care rămân în casă.` : ''}</small><span><input class="field" type="text" inputmode="numeric" pattern="[0-9]*" enterkeyhint="next" autocomplete="off" maxlength="5" data-iz-foc data-iz-c="c:${cup}" value="${esc(s[cup])}" aria-label="Bucăți de ${izCupiura(cup)}"><i>buc</i></span></label>${live}${izEr()}<div class="iz-act"><button class="ac-btn2" type="button" data-iz="nuam" ${IZ_LUCRU ? 'disabled' : ''}>Nu am</button><button class="ac-btn" type="button" data-iz="${pas}" ${IZ_LUCRU ? 'disabled' : ''}>${IZ_LUCRU === pas ? 'Se salvează…' : 'Done'}</button></div>${!IZ_DIN && String(cup) !== String(C[C.length - 1]) ? `<button class="iz-leg" type="button" data-iz="zero" ${IZ_LUCRU ? 'disabled' : ''}>Restul sunt 0</button>` : ''}`);
}
// ----- Procesul-verbal: se deschide singur, omul bifează motivul și, dacă o știe, suma -----
const izPvAcum = () => { const L = IZ.d.ziua.pv.filter(p => p.stare === 'deschis'); return L.find(p => String(p.id) === izVal('pv')) || izDeScris(IZ.d.ziua)[0] || L[0]; };
const izPvK = (k, v) => { const c = k + ':' + izPvAcum().id; if (v === undefined) return izVal(c); IZ_C[c] = v; };   // pm: motivul deschis, pp: al câtelea lucru al lui, pf: nu mai e altceva
const izPvUndeE = p => { const B = izBifate(p), r = izRest(p, B.filter(m => m.da).map(m => ({ ...m, suma: izCuSuma(m, p) ? izSuma(m.scris) : null })), IZ.d.ziua); return { B, r, ...izPvUnde(p, B, { ales: izPvK('pm'), pas: izPvK('pp'), gata: izPvK('pf'), rest0: !r.card && !r.numerar }) }; };
const izPvLa = x => { for (const k in x) izPvK(k, x[k]); IZ_EROARE = ''; izTine(); izDeseneaza(); const a = document.querySelector('#iz .iz-pas'); if (a && a.getBoundingClientRect().top < 0) window.scrollTo(0, 0); };
// Înapoi, în procesul-verbal: la lucrul dinainte al motivului, apoi la lista de motive. Fără sumă și fără nimic scris, motivul se debifează.
function izPvInapoi(numai) {
  const p = izPvAcum(); if (!p) return false; const u = izPvUndeE(p); if (u.m) { if (!numai) { if (!u.i && !u.m.scris && !u.m.text && !u.m.poza) IZ_C[u.m.k] = '0'; izPvLa(u.i ? { pp: u.i - 1 } : { pm: '', pp: 0, pf: '0' }); } return true; }
  if (u.fel === 'final' && izPvK('pf') === '1') { if (!numai) izPvLa({ pf: '0' }); return true; } return false;
}
function izBifate(p) {   // ce e bifat acum: întâi ce a atins omul, apoi ce știe baza
  return izMotive(IZ.d.motive, p, IZ.d.ziua).map(m => { const k = `m:${p.id}:${m.cod}`, v = p.motive.find(x => x.cod === m.cod), da = izVal(k, v ? '1' : '') === '1', ce = parte => `${k}:${parte}`, dif = p.dif_card == null ? p.dif_numerar : p.dif_card;
    return { ...m, k, da, text: izVal(ce('text'), v ? v.text : ''), scris: izVal(ce('suma'), v ? izCamp(v.suma) : ''), semn: izVal(ce('semn'), (v && v.sens) || (dif > 0 ? 'plus' : 'minus')), poza: izVal(ce('poza'), (v && v.poza) || '') }; });
}
const izRestulHtml = p => { const L = izBifate(p).filter(m => m.da).map(m => ({ ...m, suma: izCuSuma(m, p) ? izSuma(m.scris) : null })), r = izRest(p, L, IZ.d.ziua), f = L.filter(m => m.suma == null && izCuSuma(m, p)).length; if (!r.card && !r.numerar) return mvSemafor('verde', izRestText(r)).replace(/^<p|p>$/g, x => x.replace('p', 'span')); return `<b>${izRestText(r).replace(/[\d.]+(,\d\d)?(?= lei)/g, t => `<i data-n="${izSuma(t)}">${t}</i>`)}</b>${f && (r.card || r.numerar) ? `<small>${f === 1 ? 'Un motiv nu are sumă.' : `${f} motive nu au sumă.`}</small>` : ''}`; };
function izPv() {
  const p = izPvAcum(), z = IZ.d.ziua; if (!p) return `<article class="ac-bloc iz-pas"><h2>Nicio diferență deschisă</h2></article>${z.pv.map(p => izPvCitit(p)).join('')}`;
  const fapt = [p.dif_card != null && ['Vectron', p.card_vectron, 'POS', p.card_pos, izDif(izBani(p.dif_card), 'card')], p.dif_numerar != null && ['Casa', p.numerar_z, 'în folie', p.numerar_net, izDif(izBani(p.dif_numerar), 'numerar')]].filter(Boolean);
  const u = izPvUndeE(p), { B, m } = u, L = B.filter(x => x.da), gata = L.filter(x => x !== m), art = h => `${izArt(`data-pv="${p.id}"`)}<h2>${IZ_PV[p.tip]}</h2>${izLocul()}<div class="iz-fapte">${fapt.map(f => mvSemafor('galben', `${f[0]} ${izLei(izBani(f[1]))}, ${f[2]} ${izLei(izBani(f[3]))}: <b>${f[4]}</b>`)).join('')}</div>${h}</article>`;
  const scris = x => ({ ...x, suma: izCuSuma(x, p) ? izNr(izSuma(x.scris)) : null, sens: x.sens === 'inversiune' ? null : x.sens === 'ales' ? x.semn : x.sens });
  const randuri = gata.map(x => `<button class="iz-rand" type="button" data-mv="m-${x.cod}" data-mv-v="gata" data-iz="motiv" data-k="${x.cod}" ${IZ_LUCRU ? 'disabled' : ''}><span>${izMotivText(scris(x))}</span><small>Schimbă</small></button>`).join('');
  const bifa = x => `<label class="iz-bifa" data-mv="m-${x.cod}"><input type="checkbox" data-iz-b="${x.k}" ${x.da ? 'checked' : ''}><span>${esc(x.nume)}</span></label>`, rest = L.length ? `<p class="iz-rest" data-mv="rest" id="izLive" aria-live="polite">${izRestulHtml(p)}</p>` : '';
  if (u.fel === 'motive') return art(`${randuri}<div class="iz-mot" role="group" aria-label="Ce s-a întâmplat"><p data-mv="intreb" data-mv-v="${gata.length ? 1 : 0}">${gata.length ? 'Mai e ceva?' : 'Ce s-a întâmplat?'}</p>${B.filter(x => !x.da).map(bifa).join('')}</div>${rest}${L.length ? izDone('pvgata', '', u.r.card || u.r.numerar ? 'Restul nu îl știu' : 'Atât') : izEr()}`);
  if (m) return art(`${randuri}<div class="iz-mot">${bifa(m)}</div>${u.fel === 'suma' ? `<div class="iz-cond" data-mv="camp-suma-${m.cod}">${izCampHtml(m.k + ':suma', 'Cât din diferență', m.scris).replace('data-iz-c', 'data-iz-foc data-iz-c').replace('"next"', '"done"')}${m.sens === 'ales' ? `<div class="iz-semn" role="group" aria-label="Sensul">${[['plus', 'în plus'], ['minus', 'în minus']].map(([s, n]) => `<button type="button" data-iz="semn" data-k="${m.k}:semn" data-v="${s}" aria-pressed="${m.semn === s}">${n}</button>`).join('')}</div>` : ''}</div>${rest}${izDone('pvpas')}<button class="iz-leg" type="button" data-mv="farasuma" data-iz="farasuma" data-k="${m.k}:suma">Nu știu suma</button>`
    : u.fel === 'text' ? `<label class="kt-cu" data-mv="camp-text-${m.cod}">Spune într-o propoziție<input class="field" type="text" maxlength="300" autocomplete="off" enterkeyhint="done" data-iz-foc data-iz-c="${m.k}:text" value="${esc(m.text)}"></label>${izDone('pvpas')}`
    : `<div class="iz-cond" data-mv="camp-poza-${m.cod}"><p>${izCuSuma(m, p) ? `${izLei(izSuma(m.scris))}. ` : ''}Fotografiază bonul.</p>${izPozaPas(m.k + ':poza', m.poza)}</div>${m.poza ? izDone('pvpas') : ''}`}`);
  return art(`${randuri}${rest}<div class="iz-cond" data-mv="dovada">${izPozaHtml(`p:${p.id}`, 'dovada, dacă ajută', izVal('p:' + p.id, p.poza || ''), izVal('p:' + p.id, p.poza || ''))}</div>${izDone('pv', `data-id="${p.id}"`)}${B.some(x => !x.da) && !(u.r.card || u.r.numerar) ? '<button class="iz-leg" type="button" data-mv="maimult" data-iz="maimult">Mai adaug un motiv</button>' : ''}`);
}
const izMotivText = m => `${esc(m.nume)}${m.text ? `: ${esc(m.text)}` : ''}<b>${m.suma == null ? 'fără sumă' : izLei(izBani(m.suma)) + (m.sens ? m.sens === 'plus' ? ' în plus' : ' în minus' : '')}</b>`;
const izPvCitit = (p, loc = '') => `<div class="iz-citit"><h3>${IZ_PV[p.tip]}</h3>${loc}${p.dif_card != null ? `<p>Vectron ${izLei(izBani(p.card_vectron))}, POS ${izLei(izBani(p.card_pos))}: ${izDif(izBani(p.dif_card), 'card')}</p>` : ''}${p.dif_numerar != null ? `<p>Casa ${izLei(izBani(p.numerar_z))}, în folie ${izLei(izBani(p.numerar_net))}: ${izDif(izBani(p.dif_numerar), 'numerar')}</p>` : ''}
  ${p.motive.length ? `<ul>${p.motive.map(m => `<li>${izMotivText(m)}${m.poza ? `<button class="iz-leg" type="button" data-iz="vezi" data-cale="${esc(m.poza)}">Vezi bonul</button>` : ''}</li>`).join('')}</ul><p class="iz-rest"><b>${izRestText({ card: izBani(p.rest_card), numerar: izBani(p.rest_numerar) })}</b></p>` : '<p>Fără motiv încă.</p>'}${p.poza ? `<button class="iz-leg" type="button" data-iz="vezi" data-cale="${esc(p.poza)}">Vezi dovada</button>` : ''}${p.stare === 'deschis' ? '' : `<p class="iz-ok">✓ ${p.stare === 'rezolvat' ? 'Rezolvat' : 'Acceptat'} de ${esc(p.inchis_de || 'contabilitate')}: ${esc(p.nota)}</p>`}</div>`;
// ----- Predarea și starea zilei -----
const izLipsaHtml = z => izLipsa(z, IZ.d.cupiuri).filter(x => x.cod !== 'predare').map(x => `<li><button type="button" class="iz-leg" data-iz="pas" data-k="${x.pas}">${izMare(x.text)}</button></li>`).join('');
function izPreda() {
  const z = IZ.d.ziua, l = izLipsaHtml(z), da = izVal('predat', z.predat ? '1' : '') === '1';
  const gol = (z.lipsa || []).some(k => k !== 'predare'), bate = (stiut, dif, parte, da) => !stiut ? '' : dif ? mvSemafor('galben', izMare(izDif(izBani(dif), parte))) : mvSemafor('verde', da);
  return `${izArt()}<h2>Folia zilei</h2>${izLocul()}<div class="iz-fapte">${bate(z.card_vectron != null && z.card_pos != null, z.dif_card, 'card', 'Cardul bate')}${bate(z.numerar_z != null && z.numerar_gasit != null, z.dif_numerar, 'numerar', 'Numerarul bate')}</div>${l ? `<div class="kt-galben" data-mv="lipsa"><b>Rămâne de completat</b><ul class="iz-lipsa">${l}</ul></div>` : ''}<label class="iz-bifa" data-mv="predat"><input type="checkbox" data-iz-b="predat" ${da ? 'checked' : ''} ${z.predat ? 'disabled' : ''}><span>Rapoartele sunt capsate, banii sunt în folie și predați</span></label>${da || gol || z.trimisa_la ? izDone('trimite', '', izButonul(z, da)) : `${izEr()}<button class="iz-leg" type="button" data-mv="tarziu" data-iz="trimite" ${IZ_LUCRU ? 'disabled' : ''}>${IZ_LUCRU === 'trimite' ? 'Se salvează…' : 'Trimite, completez mai târziu'}</button>`}</article>`;
}
function izStarea() {
  const z = IZ.d.ziua, l = izLipsaHtml(z), des = z.pv.filter(p => p.stare === 'deschis' && p.motive.length), bun = ['verde', 'rezolvata'].includes(z.stare);
  return `${izArt()}<h2>${bun ? 'Ziua e închisă' : 'Ziua e trimisă'}</h2>${izLocul()}${mvSemafor(bun ? 'verde' : 'galben', bun ? 'Mulțumim.' : 'Mulțumim. Mai e ceva de lămurit.')}${bun ? '' : `<div class="kt-galben">${l || z.lipsa.includes('predare') ? `<b>Rămâne de completat</b><ul class="iz-lipsa">${l}${z.lipsa.includes('predare') ? '<li><button type="button" class="iz-leg" data-iz="pas" data-k="gata">Folia predată</button></li>' : ''}</ul>` : ''}${des.length ? `<b>${des.length === 1 ? 'O diferență este' : 'Diferențele sunt'} la contabilitate</b>` : ''}</div>`}</article><details class="kt-d ac-bloc" data-iz-d="corect" ${IZ_DESCHISE.has('corect') ? 'open' : ''}><summary><span class="kt-ce"><b>Corectează ceva</b></span></summary>${izDrum(z, IZ.d.cupiuri).filter(x => x.pas !== 'gata' && (x.pas !== 'monede' || !izCupiuri('bancnote', IZ.d.cupiuri).length) && (x.pas !== 'pv' || z.pv.some(p => p.stare === 'deschis'))).map(x => `<button type="button" class="iz-leg" data-iz="pas" data-k="${x.pas}">${izBaniE(x.pas) ? 'Banii din sertar' : x.nume}</button>`).join('')}</details>${z.pv.length ? `<div class="ac-bloc">${z.pv.map(p => izPvCitit(p, izLocul())).join('')}</div>` : ''}`;
}
function izZile() {
  const L = (IZ.d.zile || []).filter(x => x.zi !== IZ.d.zi), de = L.filter(x => x.lipsa.length || ['neinchisa', 'in_lucru'].includes(x.stare)), rest = L.filter(x => !de.includes(x)), r = x => `<a class="kt-pas" href="${izUrl(x.zi)}"><span class="iz-semn-zi ${['verde', 'rezolvata'].includes(x.stare) ? 'bun' : ''}" aria-hidden="true"></span><span class="kt-ce"><b>${izMare(izZi(x.zi))}</b><small>${de.includes(x) && x.stare === 'galben' ? 'de completat' : IZ_STARI[x.stare]}</small></span></a>`;
  return `${de.length ? `<section class="kt-grup"><h2>De completat</h2><div class="ac-bloc">${de.map(r).join('')}</div></section>` : ''}${rest.length ? `<details class="kt-d ac-bloc" data-iz-d="zile" ${IZ_DESCHISE.has('zile') ? 'open' : ''}><summary><span class="kt-ce"><b>Zilele trecute</b></span></summary>${rest.map(r).join('')}</details>` : ''}`;
}
// ----- Contabilitatea -----
const izG = g => !g ? '' : g.stare === 'de_stabilit' ? 'Gesto: de stabilit' : g.stare === 'egal' ? 'Gesto: același total' : `Gesto: diferență de ${izLei(izBani(g.dif))}`;
function izEcZi(x) {
  const k = `${x.space_id}-${x.zi}`, des = (x.pv || []).filter(p => p.stare === 'deschis' && p.motive.length), are = !!x.trimisa_la || x.stare === 'in_lucru';
  return `<details class="kt-d" data-iz-d="${esc(k)}" ${IZ_DESCHISE.has(k) ? 'open' : ''}><summary><span class="kt-ce"><b>${esc(x.nume)}</b><small>${izMare(izZi(x.zi))} · ${des.length ? des.map(p => IZ_PV[p.tip].toLowerCase()).join(', ') : IZ_STARI[x.stare]}</small></span></summary><div class="iz-ec">
    ${are ? `<dl><dt>Card Vectron</dt><dd>${izLei(izBani(x.card_vectron))}</dd><dt>Card POS</dt><dd>${izLei(izBani(x.card_pos))}</dd><dt>${x.z_scos ? 'Numerar Z' : 'Numerar, Raport X'}</dt><dd>${izLei(izBani(x.numerar_z))}</dd><dt>În folie</dt><dd>${izLei(izBani(x.numerar_net))}</dd></dl><p>${izG(x.gesto)}</p>` : ''}
    ${(x.lipsa || []).length ? `<p>Lipsește: ${izLipsa({ lipsa: x.lipsa }).map(l => l.text).join(', ')}.</p>` : ''}${x.poza_z ? `<div class="iz-poze"><button class="kt-b" type="button" data-iz="vezi" data-cale="${esc(x.poza_z)}">Poza Z</button></div>` : ''}
    ${(x.pv || []).map(p => izPvCitit(p, izLoc(x.nume, x.zi)) + (des.includes(p) ? `<label class="kt-cu">Cum s-a lămurit<input class="field" type="text" maxlength="300" autocomplete="off" data-iz-c="nota:${p.id}" value="${esc(izVal('nota:' + p.id))}"></label>${IZ_C.la === String(p.id) ? izEr() : ''}<div class="iz-doi">${[['rezolvat', 'Rezolvat'], ['acceptat', 'Acceptat']].map(([s, n]) => `<button class="kt-b" type="button" data-iz="inchide" data-id="${p.id}" data-v="${s}" ${IZ_LUCRU ? 'disabled' : ''}>${n}</button>`).join('')}</div>` : '')).join('')}</div></details>`;
}
function izEc() {
  const d = IZ.d, G = izGrupe(d.zile), g = (t, L) => L.length ? `<section class="kt-grup"><h2>${t}</h2><div class="ac-bloc">${L.map(izEcZi).join('')}</div></section>` : ''; document.getElementById('izSus').textContent = '';
  if (!+d.pornite) return '<article class="ac-bloc kt-card"><h2>Niciun magazin nu este pornit încă</h2></article>';
  return `${g('De lămurit', G.lamurit) || '<article class="ac-bloc kt-card"><h2>Nimic de lămurit</h2></article>'}${g('Se așteaptă magazinul', G.magazin)}${G.gata.length ? `<details class="kt-d ac-bloc" data-iz-d="gata" ${IZ_DESCHISE.has('gata') ? 'open' : ''}><summary><span class="kt-ce"><b>Închise</b></span></summary>${G.gata.map(izEcZi).join('')}</details>` : ''}`;
}
const izRandEc = () => IZ_ROL === 'EC' ? '<a class="ac-rand" href="#/inchidere"><b>Închiderile de zi ale magazinelor</b></a>' : '';
// ----- Conducerea: numai regulile -----
function izGm() {
  const d = IZ.d; document.getElementById('izSus').textContent = '';
  return `<div class="ac-bloc">${d.locatii.map(l => { const k = 's:' + l.space_id, c = (p, n, v) => izCampHtml(`${k}:${p}`, n, izCamp(v)); return `<details class="kt-d" data-iz-d="${esc(k)}" ${IZ_DESCHISE.has(k) ? 'open' : ''}><summary><span class="kt-ce"><b>${esc(l.nume)}</b><small>${l.activ_de ? 'pornită' : 'nepornită'} · fond ${izLei(izBani(l.fond))}</small></span></summary><div class="iz-ec">
    <label class="iz-bifa"><input type="checkbox" data-iz-b="${esc(k)}:pornit" ${izVal(k + ':pornit', l.activ_de ? '1' : '') === '1' ? 'checked' : ''}><span>Închiderea se face în portal</span></label>${c('fond', 'Fondul de casă', l.fond)}${c('toleranta', 'Diferență acceptată fără proces-verbal', l.toleranta)}${c('prag_inversiune', 'Cât pot să difere sumele la o inversare', l.prag_inversiune)}
    <label class="iz-bifa"><input type="checkbox" data-iz-b="${esc(k)}:vanzator" ${izVal(k + ':vanzator', l.inchide_vanzator ? '1' : '') === '1' ? 'checked' : ''}><span>Poate închide și vânzătorul de pe tură</span></label>${IZ_C.la === l.space_id ? izEr() : ''}<button class="ac-btn" type="button" data-iz="reguli" data-k="${esc(l.space_id)}" ${IZ_LUCRU ? 'disabled' : ''}>${IZ_LUCRU === 'reguli' && IZ_C.la === l.space_id ? 'Se salvează…' : 'Salvează'}</button></div></details>`; }).join('')}</div>
    <details class="kt-d ac-bloc" data-iz-d="cup" ${IZ_DESCHISE.has('cup') ? 'open' : ''}><summary><span class="kt-ce"><b>Bancnote și monede</b></span></summary><div class="iz-ec">${d.cupiuri.map(c => `<label class="iz-bifa"><input type="checkbox" data-iz-cup="${c.valoare}" ${c.activ ? 'checked' : ''} ${IZ_LUCRU ? 'disabled' : ''}><span>${izCupiura(c.valoare)}</span></label>`).join('')}</div></details>`;
}
// ----- Salvarea: butonul spune ce face; la eroare rămâne tot ce a scris omul, cu motivul lângă buton -----
// Omul vede numai motivele scrise pentru el în bază (P0001, P0002, 42501). Orice altceva e o defecțiune a noastră: îi spunem simplu ce face, iar detaliul rămâne în consolă și în jurnalul Supabase.
const izMotivEroare = e => {
  if (faraSemnal(e)) return textEroare(e); const m = (e && e.message) || '';
  if (/^(P0001|P0002|42501)$/.test((e && e.code) || '') && !/permission denied|row-level security/i.test(m)) return m;
  console.error('Închiderea zilei: nu s-a salvat', (e && e.code) || '', m); return IZ_ROL === 'RL' ? 'Nu s-a salvat. Ce ai scris a rămas aici. Mai încearcă o dată sau închide pe hârtie.' : 'Nu s-a salvat. Mai încearcă o dată.';
};
async function izFa(fel, fa, gata) {
  if (IZ_LUCRU) return false; const cine = document.getElementById('iz'), uid = SB_USER_ID; IZ_LUCRU = fel; IZ_EROARE = ''; vibreaza(); izDeseneaza(); let d = null, er = '';
  try { d = await fa(); } catch (e) { er = izMotivEroare(e); }
  if (uid !== SB_USER_ID || document.getElementById('iz') !== cine) { IZ_LUCRU = ''; return false; }
  IZ_LUCRU = ''; IZ_EROARE = er; if (d) { if (gata) gata(d); izPune(d); } else izDeseneaza(); if (er) { const x = document.querySelector('#iz .kt-err'); if (x) x.scrollIntoView({ block: 'center' }); } return !!d;
}
const izNu = t => { IZ_EROARE = t; izDeseneaza(); const x = document.querySelector('#iz .kt-err'); if (x) x.scrollIntoView({ block: 'center' }); };
const izMerge = (...k) => () => { izUita('motiv', 'dece', ...k); IZ_PAS = IZ_BAN = ''; IZ_DIN = false; window.scrollTo(0, 0); }, izZ = () => ({ p_space: IZ.d.space_id, p_zi: IZ.d.zi }), izMotivul = () => IZ.d.ziua.trimisa_la ? { p_motiv: izVal('motiv').trim() } : {};
const izCereMotiv = () => { if (IZ_C.dece) return izNu('Scrie pe scurt de ce corectezi.'); IZ_C.dece = 1; IZ_EROARE = ''; izDeseneaza(); };
const izLipsaMotiv = () => IZ.d.ziua.trimisa_la && izVal('motiv').trim().length < 3;
async function izUrca(f) {
  const cale = `${IZ.d.space_id}/${IZ.d.zi}/${crypto.randomUUID ? crypto.randomUUID() : lgCheie()}.jpg`, { error } = await cuTimp(SB.storage.from('casa').upload(cale, await livMicsoreaza(f), { contentType: 'image/jpeg', upsert: false }), 60000); if (error) throw error; return cale;
}
async function izPoza(k, f) {
  if (k === 'z') return izFa('poza-' + k, async () => cuTimp(clCheama('inchidere_poza', { ...izZ(), p_fel: k, p_cale: await izUrca(f) })));
  let cale = ''; await izFa('poza-' + k, async () => { cale = await izUrca(f); IZ_C[k] = cale; izTine(); return IZ.d; });   // poza dovezii pleacă odată cu Done
}
async function izVezi(cale) {
  const w = window.open('', '_blank'); if (w) w.opener = null; try { const { data, error } = await cuTimp(SB.storage.from('casa').createSignedUrl(cale, 60)); if (error || !data) throw new Error('Poza nu s-a deschis. Încearcă din nou.'); if (w) w.location.replace(data.signedUrl); else location.assign(data.signedUrl); } catch (e) { if (w) w.close(); toast('Poza nu s-a deschis. Încearcă din nou.', true); }
}
// Ziua neîncepută vine fără câmpuri, iar un argument „undefined” nu mai pleacă deloc și baza nu găsește funcția: ce lipsește se trimite null.
const izSalvSuma = (k, v) => () => { const z = IZ.d.ziua, m = izMotivul(); return cuTimp(k === 'numerar' ? clCheama('inchidere_z', { ...izZ(), p_numerar: izNr(v), p_scos: false, ...m }) : clCheama('inchidere_card', { ...izZ(), p_vectron: k === 'vectron' ? izNr(v) : z.card_vectron ?? null, p_pos: k === 'pos' ? izNr(v) : z.card_pos ?? null, ...m })); };
// La capătul bancnotelor pleacă numai ele (și monedele deja salvate): altfel numărătoarea s-ar închide înainte de total.
const izSalvBani = (s, k) => () => { const c = IZ.d.ziua.cupiuri || {}, v = Object.fromEntries(IZ.d.cupiuri.map(x => [x, k === 'bancnote' && +x < 1 ? c[x] : s[x]])); return cuTimp(clCheama('inchidere_monetar', { ...izZ(), p_cupiuri: Object.fromEntries(Object.entries(v).filter(([, n]) => /^\d{1,5}$/.test(String(n == null ? '' : n).trim())).map(([x, n]) => [x, +n])), ...izMotivul() })); };
function izDoneSuma(k, ce) {
  const z = IZ.d.ziua, v = izSuma(izVal(k, izCamp({ vectron: z.card_vectron, pos: z.card_pos, numerar: z.numerar_z }[k]))); if (Number.isNaN(v)) return izNu('Scrie suma cu cifre, de exemplu 1250,50.'); if (v == null) return izNu(`Scrie ${ce}. Dacă e zero, scrie 0.`);
  if (izLipsaMotiv()) return izCereMotiv(); izFa(k, izSalvSuma(k, v), izMerge(k));
}
function izDoneBani(k) {
  const s = izScris(), cup = izCup(k), C = izCupiuri(k, IZ.d.cupiuri), t = String(s[cup] == null ? '' : s[cup]).trim();
  if (cup === 'total') { const n = izNumara(IZ.d.cupiuri, s); if (n.rau.length || n.lipsa.length) return izNu(`Lipsește: ${n.rau.concat(n.lipsa).map(izCupiura).join(', ')}. Apasă pe ele și scrie câte sunt.`); if (izLipsaMotiv()) return izCereMotiv(); return izFa(k, izSalvBani(s), izMerge('c')); }
  if (!t) return izNu('Scrie câte bucăți sunt. Dacă nu ai niciuna, apasă „Nu am”.'); if (!/^\d{1,5}$/.test(t)) return izNu('Scrie câte bucăți sunt, cu număr întreg.');
  if (IZ_DIN) return izCupLa(k, 'total'); const u = C[C.findIndex(v => String(v) === String(cup)) + 1]; if (u != null) izCupLa(k, u); else izBaniGata(k);
}
function izBaniGata(k) {   // capătul bancnotelor sau al monedelor: ce s-a sărit se cere, bancnotele se salvează, apoi urmează monedele sau totalul
  const s = izScris(), C = izCupiuri(k, IZ.d.cupiuri), n = izNumara(C, s), x = n.rau.concat(n.lipsa)[0]; if (x != null) return izCupLa(k, x);
  if (k === 'monede' || !izCupiuri('monede', IZ.d.cupiuri).length) return izCupLa(k, 'total'); if (IZ.d.ziua.trimisa_la) return izCupLa('monede');
  izFa(k, izSalvBani(s, k), izMerge(...C.map(v => 'c:' + v)));
}
const IZ_FA = {
  reia: () => izIncarca(), vezi: b => izVezi(b.dataset.cale),
  pas: b => { IZ_PAS = b.dataset.k; IZ_BAN = ''; IZ_DIN = false; IZ_EROARE = ''; izDeseneaza(); window.scrollTo(0, 0); }, async sari(b) {   // ce s-a scris până aici se salvează; restul rămâne de stabilit
    const k = b.dataset.k, v = izSuma(izVal(k)), s = izScris(), gata = () => { IZ_SARITE.add(k); IZ_PAS = IZ_BAN = ''; IZ_DIN = false; IZ_EROARE = ''; window.scrollTo(0, 0); };
    const cere = ['vectron', 'pos', 'numerar'].includes(k) && v != null && !Number.isNaN(v) ? izSalvSuma(k, v) : izBaniE(k) && IZ.d.cupiuri.some(c => izVal('c:' + c)) ? izSalvBani(s, k) : null;
    if (cere && await izFa('sari', cere, gata)) return; if (!IZ || izPasul() !== k || IZ_LUCRU) return;
    gata(); izDeseneaza(); if (cere) toast('Nu s-a salvat încă. Ce ai scris a rămas în telefon.', true); },   // și fără salvare omul poate merge mai departe
  inapoi() { IZ_EROARE = ''; if (izPasul() === 'pv' && izPvInapoi()) return; const p = izPasul();
    if (izBaniE(p)) { if (IZ_DIN) return izCupLa(p, 'total'); const C = izCupiuri(p, IZ.d.cupiuri), c = izCup(p), n = c === 'total' ? C.length : C.findIndex(v => String(v) === String(c)); if (n > 0) return izCupLa(p, C[n - 1]); }
    const L = izDrum(IZ.d.ziua, IZ.d.cupiuri), i = L.findIndex(x => x.pas === izPasul()); if (i > 0) { IZ_PAS = L[i - 1].pas; IZ_BAN = ''; if (p === 'monede') IZ_BAN = izCupiuri('bancnote', IZ.d.cupiuri).pop(); izDeseneaza(); window.scrollTo(0, 0); } },
  vectron: () => izDoneSuma('vectron', 'cardul din Vectron'), pos: () => izDoneSuma('pos', 'totalul de pe POS'), numerar: () => izDoneSuma('numerar', 'numerarul de pe raport'),
  poza() { const z = IZ.d.ziua; if (!z.poza_z) return izNu('Fă întâi poza Raportului Z.'); if (izLipsaMotiv()) return izCereMotiv(); izFa('poza', () => cuTimp(clCheama('inchidere_z', { ...izZ(), p_numerar: z.numerar_z ?? null, p_scos: true, ...izMotivul() })), izMerge()); },
  bancnote: () => izDoneBani('bancnote'), monede: () => izDoneBani('monede'),
  pvpas() { const p = izPvAcum(), { fel, m, i, din } = izPvUndeE(p), n = m && izSuma(m.scris); if (!m) return;
    if (fel === 'text' && m.text.trim().length < 3) return izNu('Scrie motivul într-o propoziție.'); if (fel === 'poza' && !m.poza) return izNu('Fă și poza bonului.');
    if (fel === 'suma') { if (Number.isNaN(n) || n === 0) return izNu('Scrie suma cu cifre, mai mare ca zero.'); if (n == null) return izNu('Scrie suma sau apasă „Nu știu suma”.'); } izPvLa(i + 1 < din ? { pp: i + 1 } : { pm: '', pp: 0, pf: '' }); },
  farasuma(b) { const { i, din } = izPvUndeE(izPvAcum()); IZ_C[b.dataset.k] = ''; izPvLa(i + 1 < din ? { pp: i + 1 } : { pm: '', pp: 0, pf: '' }); },
  motiv: b => izPvLa({ pm: b.dataset.k, pp: 0 }), maimult: () => izPvLa({ pf: '0' }),
  pvgata() { const p = izPvAcum(), x = izBifate(p).find(m => m.da && izMotLipsa(m)); if (x) return izPvLa({ pm: x.cod, pp: izMotPasi(x, p).indexOf(izMotLipsa(x)) }); izPvLa({ pf: '1' }); },
  nuam() { const p = izPasul(); IZ_C['c:' + izCup(p)] = '0'; izTine(); izDoneBani(p); },
  cup: b => izCupLa(izCupiuri('bancnote', IZ.d.cupiuri).some(v => String(v) === b.dataset.k) ? 'bancnote' : 'monede', b.dataset.k, true),
  zero() { const p = izPasul(), s = izScris(); for (const v of izCupiuri(p, IZ.d.cupiuri)) if (!String(s[v]).trim()) IZ_C['c:' + v] = '0'; izTine(); izBaniGata(p); },
  semn: b => { IZ_C[b.dataset.k] = b.dataset.v; izTine(); izDeseneaza(); },
  pv(b) { const p = izPvAcum(), L = izBifate(p).filter(m => m.da), rau = L.find(m => izCuSuma(m, p) && (Number.isNaN(izSuma(m.scris)) || izSuma(m.scris) === 0)); if (!L.length) return izNu('Bifează ce s-a întâmplat.'); if (rau) return izNu('Scrie suma cu cifre, mai mare ca zero, sau las-o goală.');
    if (L.some(m => m.cere_text && m.text.trim().length < 3)) return izNu('Scrie motivul într-o propoziție.'); if (L.some(m => m.cere_poza && !m.poza)) return izNu('Fă și poza bonului.');
    izFa('pv', () => cuTimp(clCheama('inchidere_pv', { p_id: +b.dataset.id, p_motive: L.map(m => { const s = izCuSuma(m, p) ? izSuma(m.scris) : null; return { cod: m.cod, ...(s == null ? {} : { suma: izNr(s) }), ...(m.sens === 'ales' && s != null ? { sens: m.semn } : {}), ...(m.cere_text ? { text: m.text.trim() } : {}), ...(m.poza ? { poza: m.poza } : {}) }; }), ...(izVal('p:' + p.id) ? { p_poza: izVal('p:' + p.id) } : {}) })), izMerge('pv', 'pp:' + p.id, 'pm:' + p.id, 'pf:' + p.id, 'm:' + p.id, 'p:' + p.id)); },
  trimite() { izFa('trimite', () => cuTimp(clCheama('inchidere_trimite', { ...izZ(), p_predat: izVal('predat', IZ.d.ziua.predat ? '1' : '') === '1' })), izMerge('predat')); },
  inchide(b) { const id = b.dataset.id, n = izVal('nota:' + id).trim(); IZ_C.la = id; if (n.length < 3) return izNu('Scrie pe scurt cum s-a lămurit.'); izFa('inchide', () => cuTimp(clCheama('inchidere_pv_inchide', { p_id: +id, p_stare: b.dataset.v, p_nota: n })), () => { izUita('nota:' + id); toast('Done. Magazinul a fost anunțat.'); }); },
  reguli(b) { const l = IZ.d.locatii.find(x => x.space_id === b.dataset.k), k = 's:' + l.space_id, S = Object.fromEntries(['fond', 'toleranta', 'prag_inversiune'].map(p => [p, izSuma(izVal(`${k}:${p}`, izCamp(l[p])))])); IZ_C.la = l.space_id;
    if (Object.values(S).some(v => v == null || Number.isNaN(v))) return izNu('Scrie numai cifre. Pentru nicio diferență, scrie 0.'); for (const p in S) S[p] = izNr(S[p]);
    izFa('reguli', () => cuTimp(clCheama('inchidere_setari_pune', { p_space: l.space_id, p: { ...S, inchide_vanzator: izVal(k + ':vanzator', l.inchide_vanzator ? '1' : '') === '1', pornit: izVal(k + ':pornit', l.activ_de ? '1' : '') === '1' } })), () => { izUita(k); toast('Regulile sunt salvate.'); }); },
};
document.addEventListener('click', e => { const b = e.target.closest && e.target.closest('#iz [data-iz]'); if (b && !b.disabled) IZ_FA[b.dataset.iz](b); });
document.addEventListener('input', e => {
  const x = e.target, k = x.dataset && x.dataset.izC; if (!k || !x.closest('#iz')) return; IZ_C[k] = x.value; if (IZ_ROL === 'RL') { izTine(); if (IZ_EROARE) { IZ_EROARE = ''; const er = document.querySelector('#iz .kt-err'); if (er) mvPleaca(er); } } const l = document.getElementById('izLive'), p = IZ_ROL === 'RL' && izPasul(); if (!l) return;
  if (p === 'pos') mvPune(l, izCardLive()); else if (p === 'pv') mvCifre(l, izRestulHtml(izPvAcum()), izCifre); else if (izBaniE(p)) mvCifre(l, izMonLive(izCup(p)), izLei);
});
document.addEventListener('change', e => {
  const x = e.target; if (!x.closest || !x.closest('#iz')) return;
  if (x.dataset.izPoza) { const f = x.files[0]; x.value = ''; if (f) izPoza(x.dataset.izPoza, f); return; }
  if (x.dataset.izB) { IZ_C[x.dataset.izB] = x.checked ? '1' : '0'; if (IZ_ROL === 'RL') { izTine(); IZ_EROARE = ''; if (x.dataset.izB.startsWith('m:')) izPvLa({ pm: x.checked ? x.dataset.izB.split(':')[2] : '', pp: 0, pf: '' }); else if (x.dataset.izB === 'predat') izDeseneaza(); } return; }
  if (x.dataset.izCup) izFa('cup', () => cuTimp(clCheama('inchidere_cupiura', { p_valoare: +x.dataset.izCup, p_activ: x.checked })));
});
// Enter trece mai departe, ca numărătoarea să meargă fără tastatura închisă.
document.addEventListener('keydown', e => { if (e.key !== 'Enter' || !e.target.dataset || !e.target.dataset.izC || !e.target.closest('#iz')) return; if (/^c:/.test(e.target.dataset.izC)) { e.preventDefault(); if (!e.repeat) izDoneBani(izPasul()); return; } const d = e.target.closest('.iz-om .iz-pas') && document.querySelector('#iz .iz-pas .ac-btn'); if (d) { e.preventDefault(); if (!e.repeat && !d.disabled) d.click(); return; } const L = [...document.querySelectorAll('#iz [data-iz-c]')], u = L[L.indexOf(e.target) + 1]; e.preventDefault(); if (u) { u.focus(); u.select(); } else e.target.blur(); });
document.addEventListener('toggle', e => { const k = e.target.dataset && e.target.dataset.izD; if (k) IZ_DESCHISE[e.target.open ? 'add' : 'delete'](k); }, true);
document.addEventListener('visibilitychange', () => { if (!document.hidden && document.getElementById('iz') && !IZ_LUCRU) izIncarca(); });
