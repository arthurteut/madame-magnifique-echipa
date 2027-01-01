// ---------- Fabrica (#/fabrica): secția pe un singur ecran: Azi, Stoc, Plan, Rebut, Predare ----------
// Sarcina este a secției: cine o face apasă Done, iar baza ține cine și când (migrarea 0076). Un rând deschis are un singur Done. Regulile: src/fabrica-motor.js.
let FB = null, FB_AM = null;      // FB_AM: secția omului; null = fără migrare sau fără drept, și atunci ecranul nu apare nicăieri
const FB_TAB = [['azi', 'Azi'], ['stoc', 'Stoc'], ['plan', 'Plan'], ['rebut', 'Rebut'], ['predare', 'Predare']], FB_MOTIV = [['ars', 'Ars'], ['necopt', 'Necopt'], ['căzut', 'Căzut'], ['rupt', 'Rupt'], ['stricat', 'Stricat'], ['expirat', 'Expirat']];
const fbVerifica = async () => { FB_AM = null; const d = await SB.rpc('fabrica_ecran', {}).then(r => r.error ? null : r.data, () => null); if (d) FB_AM = { sectie: d.sectie, nume: d.nume, space_id: d.space_id, apasa: d.pot_apasa }; };
const fbVede = () => !!ME && !!FB_AM, fbMeniu = a => fbVede() ? [[ME.vedeTot ? 'Fabrica' : FB_AM.nume, '#/fabrica', a === 'fabrica']] : [];
const fbCheie = () => crypto.randomUUID ? crypto.randomUUID() : '10000000-1000-4000-8000-100000000000'.replace(/[018]/g, c => (+c ^ crypto.getRandomValues(new Uint8Array(1))[0] & 15 >> +c / 4).toString(16));
// Tableta comună a secției: la Done se alege omul din tură. Se pornește de pe tabletă și rămâne pe ea.
const fbTableta = () => { try { return localStorage.getItem('mm-fb-tableta') === '1'; } catch (e) { return false; } };
const fbLat = () => !fbTableta() && matchMedia('(min-width: 1100px)').matches && (ME.vedeTot || !!(FB && FB.d && FB.d.pot_lista));      // șeful de producție, pe calculator: toate cele cinci deodată
const fbMom = (z, o) => Date.parse(laOra(z, o)), fbCand = t => ziLocala(new Date(t)) === ziLocala() ? oraLocala(t) : ziUman(ziLocala(new Date(t))) + ', ' + oraLocala(t);

function viewFabrica(params) {
  const sectie = params.sectie || (FB && FB.om === SB_USER_ID ? FB.sectie : '') || FB_AM.sectie;
  if (!FB || FB.om !== SB_USER_ID || FB.sectie !== sectie) FB = { om: SB_USER_ID, sectie, d: null, dif: 0, tab: 'azi', sel: null, val: {}, extra: {}, coada: [], html: '' };
  if (FB_TAB.some(t => t[0] === params.t)) FB.tab = params.t; FB.html = '';
  setTimeout(() => { if (FB && FB.d) fbDeseneaza(); fbIncarca(); }, 0);
  return `<div id="fb">${acBanda(FB.d ? FB.d.nume : 'Fabrica', '<div id="fbSus"></div>', 'h1')}<section class="ac fb-ac"><div id="fbCorp"><p class="ac-text">Se încarcă…</p></div></section></div>`;
}
async function fbIncarca() {
  clearTimeout(fbIncarca.h); if (!document.getElementById('fb')) return; const f = FB, nr = f.nr || 0;
  try {
    const [d, dif, batch] = await Promise.all([cuTimp(clCheama('fabrica_ecran', { p_sectie: f.sectie })), typeof LG_AM !== 'undefined' && LG_AM ? SB.rpc('log_diferente_deschise', {}).then(r => (r.data || []).filter(x => x.pot_lamuri).length, () => 0) : 0, btPeEcran(f.sectie) ? btDeschise() : []]);
    if (f !== FB) return; if (!f.coada.length && nr === (f.nr || 0)) { f.d = fbCurat(d); f.dif = dif; f.batch = batch; f.veche = false; }      // altfel lista e mai veche decât ultima apăsare
  } catch (e) { console.warn('Fabrica:', e.message || e); if (f !== FB) return; f.veche = true; if (!f.d) { const c = document.getElementById('fbCorp'); if (c) c.innerHTML = `<div class="ac-card"><p class="ac-text">${esc(faraSemnal(e) ? 'Semnalul e slab și secția nu s-a încărcat încă.' : e.message)}</p><button class="ac-btn" type="button" data-fb="reia">Încearcă din nou</button></div>`; } }
  fbDeseneaza(); if (!f.coada.length) fbIncarca.h = setTimeout(fbIncarca, 60000);
}

// ----- Salvarea: se vede pe loc, pleacă în ordine, iar la eroare rândul revine și se poate relua -----
const FB_RPC = {
  gata: a => ['fabrica_gata', { p_sarcina: a.sarcina, p_om: a.om }], anuleaza: a => ['fabrica_anuleaza', { p_sarcina: a.sarcina }], data: a => ['sarcina_gata', { p_id: a.sarcina }],
  stoc: a => ['fabrica_stoc', { p_semi: a.cod, p_cantitate: a.cantitate, p_om: a.om }], productie: a => ['fabrica_productie', { p_sectie: a.sectie, p_produs: a.produs, p_unitate: a.unitate, p_cantitate: a.cantitate, p_om: a.om, p_cheie: a.cheie }], productie_inapoi: a => ['fabrica_productie_inapoi', { p_sectie: a.sectie, p_produs: a.produs }],
  rebut: a => ['fabrica_rebut', { p_sectie: a.sectie, p_nume: a.produs, p_unitate: a.unitate, p_cantitate: a.cantitate, p_motiv: a.motiv, p_om: a.om, p_cheie: a.cheie }], rebut_inapoi: a => ['fabrica_rebut_inapoi', { p_cheie: a.cheie }],
  predare: a => ['fabrica_preda', { p_sectie: a.sectie, p_destinatie: a.destinatie, p_bon: a.bon, p_om: a.om }], predare_inapoi: a => ['fabrica_predare_inapoi', { p_id: a.id }] };
function fbPune(a) {
  const f = FB; a = { cheie: fbCheie(), la: new Date().toISOString(), sectie: f.d.sectie, om: null, ...a };
  if (!a.de) a.de = a.om ? (f.d.in_tura.find(o => o.id === a.om) || {}).nume : (f.d.in_tura.find(o => o.eu) || {}).nume || '';
  const rau = fbLipsa(a); if (rau) { toast(rau, true); return false; }
  f.coada.push(a); if (!/_inapoi|anuleaza/.test(a.fel)) f.pus = Date.now(); f.nr = (f.nr || 0) + 1; f.sel = null; f.val = {}; vibreaza(); const t = document.getElementById('toast'); if (t) t.hidden = true;
  fbDeseneaza(true); fbTrimite(f); return true;
}
async function fbTrimite(f) {
  if (f.merge) return; f.merge = true;
  while (f.coada.length) {
    const a = f.coada[0];
    try { if (!navigator.onLine) throw new Error('network'); const r = await cuTimp(clCheama(...FB_RPC[a.fel](a))); f.coada.shift(); if (f.d) f.d = fbAplica(f.d, [a]); if (a.fel === 'gata' && r && r.de && fbNume(r.de) !== a.de) toast(`Era deja făcut de ${fbNume(r.de)}.`); else fbInapoi(f, a, r); }
    catch (e) { console.error('Fabrica, salvare:', e); f.coada.shift(); vibreaza([40, 60, 40]); toast(textEroare(e), true, f === FB && faraSemnal(e) ? { et: 'Reîncearcă', fa: () => fbPune(a) } : undefined); if (f === FB) fbDeseneaza(); }
  }
  f.merge = false; f.nr = (f.nr || 0) + 1; if (f === FB) { fbDeseneaza(); fbIncarca(); }
}
// „Anulează” stă câteva secunde, după ce s-a salvat; mai târziu se găsește în rândul lui.
function fbInapoi(f, a, r) {
  const inv = { gata: { fel: 'anuleaza', sarcina: a.sarcina }, productie: { fel: 'productie_inapoi', produs: a.produs, unitate: a.unitate }, rebut: { fel: 'rebut_inapoi', cheie: a.cheie }, predare: { fel: 'predare_inapoi', id: r } }[a.fel]; if (!inv || f !== FB || f.coada.length) return;
  toast(({ gata: a.titlu, productie: `${a.produs}: ${fbScrie(a.cantitate)} ${a.unitate}`, rebut: `Rebut: ${a.produs}`, predare: `${a.destinatie}: șoferii află` })[a.fel], false, { et: 'Anulează', fa: () => fbPune({ ...inv, sectie: a.sectie }) });
}

// ----- Ce se vede -----
const fbDone = (d, x = '') => fbTableta() ? `<div class="fb-cine">${d.in_tura.map(o => `<button class="ac-btn" type="button" data-fb="done" data-om="${esc(o.id)}" ${x}>Done, ${esc(o.nume.split(' ')[0])}</button>`).join('')}</div>` : `<button class="ac-btn" type="button" data-fb="done" ${x}>Done</button>`;
const fbPot = d => d.pot_apasa && (fbTableta() ? d.in_tura.length > 0 : d.in_tura.some(o => o.eu));
const fbNuPot = d => !d.pot_apasa ? '' : fbTableta() ? '<p class="fb-nota">Nimeni din secție nu este în tură.</p>' : '<a class="ac-btn2" href="#/acum">Începe tura, apoi apasă aici</a>';
const fbInapoiBtn = (ce, x, et = 'Anulează') => `<button class="ac-btn2" type="button" data-fb="${ce}" ${x}>${et}</button>`;
function fbRand(k, r, d) {      // k: tab; r: { id, t, s, v, gata, rau, corp }
  const cheie = k + ':' + r.id, on = FB.sel === cheie || (!FB.sel && r.singur), corp = on ? r.corp() : '';
  return `<div class="fb-r ${on ? 'on' : ''} ${r.gata ? 'gata' : ''}"><button type="button" class="ac-rand" data-fb-r="${esc(cheie)}" aria-expanded="${on}">${k === 'azi' ? `<i class="fb-bifa">${r.gata ? ICON.check : ''}</i>` : ''}<b>${esc(r.t)}${r.s ? `<small ${r.rau ? 'class="fb-rau"' : ''}>${esc(r.s)}</small>` : ''}</b>${r.v ? `<span>${esc(r.v)}</span>` : ''}</button>${corp ? `<div class="fb-corp" data-k="${k}" data-id="${esc(r.id)}">${corp}</div>` : ''}</div>`;
}
const fbCant = (k, id, implicit, um, nume) => { const v = FB.val[k + ':' + id]; return `<div class="fb-cat">${cantHtml(v !== undefined ? v : implicit === null ? '' : fbScrie(implicit), 'name="cat"', um, nume)}<b>${esc(um)}</b></div>`; };
const fbCap = (k, d) => ({ azi: fbFacute(d), stoc: '', plan: '', rebut: '', predare: '' })[k];
// Rebutul și predarea la un client cer câte un lucru pe ecran: pasul stă în FB.val['p:' + id], pașii în fbPasi (fabrica-motor.js).
const fbPas = (k, id) => fbPasi(k, id, fbTableta())[+FB.val['p:' + id] || 0], fbMai = '<button class="ac-btn" type="button" data-fb="mai">Done</button>';
const fbPasSus = (k, id) => { const L = fbPasi(k, id, fbTableta()), i = +FB.val['p:' + id] || 0; return L.length < 2 ? '' : `<p class="fb-nota">pasul ${i + 1} din ${L.length}</p>${i ? '<button class="iz-leg" type="button" data-fb="inapoi">Înapoi</button>' : ''}`; };
function fbTabHtml(k, d) {
  const pot = fbPot(d), R = [], gol = t => `<p class="fb-gol">${t}</p>`; let jos = '';
  if (k === 'azi') {
    const c = fbCurent(d, Date.now(), fbMom), ore = s => s.de_la ? (s.pana_la ? `${s.de_la.slice(0, 5)}–${s.pana_la.slice(0, 5)}` : `de la ${s.de_la.slice(0, 5)}`) : '';
    for (const s of d.sarcini) R.push({ id: s.id, t: s.titlu, gata: !!s.gata_la, s: s.gata_la ? `${s.gata_de}, ${oraLocala(s.gata_la)}` : ore(s), singur: pot && s === c,
      corp: () => (s.detaliu ? `<p class="fb-nota">${esc(s.detaliu)}</p>` : '') + (s.gata_la ? (d.pot_apasa && s.pot_anula ? fbInapoiBtn('anuleaza', '') : '') : pot ? fbDone(d) : fbNuPot(d)) });
    for (const s of d.date_o_data) R.push({ id: 'o' + s.id, t: s.titlu, s: s.termen ? 'până ' + ziUman(s.termen) : '', corp: () => (s.detaliu ? `<p class="fb-nota">${esc(s.detaliu)}</p>` : '') + (d.pot_apasa ? '<button class="ac-btn" type="button" data-fb="done">Done</button>' : '') });
    if (!d.sarcini.length) jos = gol('Sarcinile secției nu sunt scrise încă.');
    if (btPeEcran(d.sectie)) jos += btRanduri(FB.batch); jos += qcRand(d.sectie);
  }
  if (k === 'stoc') {
    for (const s of d.semifabricate) R.push({ id: s.cod, t: s.nume, rau: s.stare === 'rosu', v: s.cantitate === null ? 'nescris' : `${fbScrie(s.cantitate)} ${s.unitate}`, s: [s.minim === null ? 'minim de stabilit' : s.stare === 'rosu' ? `sub minimul de ${fbScrie(s.minim)} ${s.unitate}` : `minim ${fbScrie(s.minim)} ${s.unitate}`, s.numarat_la ? 'numărat ' + fbCand(s.numarat_la) : ''].filter(Boolean).join(' · '),
      corp: () => (s.termen_zile ? `<p class="fb-nota">Se ține cel mult ${s.termen_zile === 1 ? 'o zi' : s.termen_zile + ' zile'}.</p>` : '') + (pot ? fbCant(k, s.cod, s.cantitate, s.unitate, s.nume) + fbDone(d) : fbNuPot(d)) });
    if (!R.length) jos = gol('Lista de semifabricate nu este scrisă încă.');
    if (d.pot_lista) jos += '<button type="button" class="ac-rand" data-fb="semi"><b>Adaugă un semifabricat</b></button>';
    if (d.pot_apasa && typeof nsVede === 'function' && nsVede()) jos += `<a class="ac-rand" href="#/necesar?s=${enc(d.space_id)}&sectie=${enc(d.sectie)}"><b>Cere la depozit</b></a>`;
  }
  if (k === 'plan' || k === 'rebut') {
    const L = k === 'plan' ? d.productie.map(p => ({ ...p, nume: p.produs })) : [...d.productie.map(p => ({ nume: p.produs, unitate: p.unitate })), ...d.semifabricate.map(s => ({ nume: s.nume, unitate: s.unitate }))], are = x => L.some(y => y.nume === x.nume && y.unitate === x.unitate);
    if (k === 'rebut') for (const r of d.rebut) if (!are(r)) L.push({ nume: r.nume, unitate: r.unitate });
    const x = FB.extra[k] && d.produse.find(p => p.nume === FB.extra[k]); if (x && !are(x)) L.push({ ...x, plan: null, realizat: null });
    for (const p of L) { const id = p.nume + '|' + p.unitate, azi = k === 'rebut' ? d.rebut.filter(r => r.nume === p.nume && r.unitate === p.unitate) : [];
      if (k === 'plan') R.push({ id, t: p.nume, gata: p.stare === 'gata', s: fbPlanText(p), v: p.realizat === null || p.realizat === undefined ? (p.plan === null ? 'nescris' : `${fbScrie(p.plan)} ${p.unitate}`) : p.plan === null ? `${fbScrie(p.realizat)} ${p.unitate}` : `${fbScrie(p.realizat)} din ${fbScrie(p.plan)}`,
        corp: () => (pot ? fbCant(k, id, fbRest(p), p.unitate, p.nume) + fbDone(d) : fbNuPot(d)) + (d.pot_apasa && p.realizat ? fbInapoiBtn('productie_inapoi', '', 'Scoate ultima cantitate') : '') });
      else R.push({ id, t: p.nume, s: azi.length ? 'azi ' + azi.map(r => `${fbScrie(r.cantitate)} ${r.unitate} ${r.motiv}`).join(', ') : '',
        corp: () => (pot ? fbPasSus(k, id) + ({ cat: () => fbCant(k, id, p.unitate === 'buc' ? 1 : null, p.unitate, p.nume) + fbMai, cine: () => fbDone(d), motiv: () => `<div class="fb-motiv" role="group" aria-label="Motivul">${FB_MOTIV.map(([v, et]) => `<button type="button" data-fb="motiv" data-v="${v}">${et}</button>`).join('')}</div>` })[fbPas(k, id)]() : fbNuPot(d))
          + azi.filter(r => r.pot_anula && d.pot_apasa).map(r => `<div class="fb-mic"><span>${fbScrie(r.cantitate)} ${esc(r.unitate)}, ${esc(r.motiv)}, ${oraLocala(r.la)}</span>${fbInapoiBtn('rebut_inapoi', `data-c="${esc(r.cheie)}"`)}</div>`).join('') }); }
    const alt = d.produse.filter(p => !are(p)); if (k === 'plan' && !d.productie.length && !x) jos = gol('Pentru azi nu este nicio comandă scrisă.');
    if (k === 'plan') jos += lpRand(d.sectie); if (k === 'plan' && d.pot_lista) jos += lmRand(d.sectie);
    if (alt.length && d.pot_apasa) jos += `<label class="ac-rand fb-alt"><b>Alt produs</b><select class="field" data-fb-alt="${k}" aria-label="Alt produs"><option value="">Alege</option>${alt.map(p => `<option>${esc(p.nume)}</option>`).join('')}</select></label>`;
  }
  if (k === 'predare') {
    const bon = p => `bon ${p.bon}, ${p.primit_la ? 'primit ' + oraLocala(p.primit_la) : p.preluat_la ? 'la șofer de la ' + oraLocala(p.preluat_la) : 'așteaptă șoferul'}`, altii = [...new Set(d.predari.map(p => p.destinatie))].filter(x => !d.destinatii.includes(x));
    const corp = id => () => { const B = d.predari.filter(p => p.destinatie === id), v = x => esc(FB.val[x + ':' + id] || '');
      return (pot ? fbPasSus(k, id) + (fbPas(k, id) === 'dest' ? `<label class="fb-camp">Numele clientului, ca pe bon<input class="field" name="dest" maxlength="120" autocomplete="off" enterkeyhint="done" value="${v('dest')}"></label>` + fbMai : `<label class="fb-camp">Numărul bonului de transfer<input class="field" name="bon" inputmode="numeric" enterkeyhint="done" maxlength="24" autocomplete="off" value="${v('bon')}"></label>` + fbDone(d)) : fbNuPot(d))
        + B.filter(p => p.pot_anula && p.id && d.pot_apasa).map(p => `<div class="fb-mic"><span>bon ${esc(p.bon)}</span>${fbInapoiBtn('predare_inapoi', `data-i="${p.id}"`, 'Retrage bonul')}</div>`).join(''); };
    for (const n of [...d.destinatii, ...altii]) R.push({ id: n, t: n, s: d.predari.filter(p => p.destinatie === n).map(bon).join(' · '), corp: corp(n) });
    if (d.pot_apasa) R.push({ id: '+', t: 'Un client', s: '', corp: corp('+') });
    if (FB.dif) jos = `<a class="ac-rand" href="#/marfa"><b>${FB.dif === 1 ? 'O diferență de lămurit' : `${FB.dif} diferențe de lămurit`}</b></a>`;
  }
  return R.map(r => fbRand(k, r, d)).join('') + jos;
}
// Săptămâna: programul-tip față de orar. Ecranul numai propune; tura o pune cine face orarul.
function fbProgram(d) {
  if (!d.program.length) return '<p class="fb-gol">Programul secției este de stabilit.</p>';
  const zile = [...new Set(d.program.map(p => p.zi))].sort(), oameni = [...new Set(d.program.map(p => p.nume))], h = t => String(t).slice(0, 5);
  return `<div class="fb-prog"><table><thead><tr><th scope="col"><span class="sr-only">Omul</span></th>${zile.map(z => `<th scope="col">${esc(new Intl.DateTimeFormat('ro-RO', { weekday: 'short', day: 'numeric', timeZone: 'UTC' }).format(new Date(z + 'T12:00:00Z')))}</th>`).join('')}</tr></thead><tbody>${oameni.map(o => `<tr><th scope="row">${esc(o)}</th>${zile.map(z => { const p = d.program.find(x => x.nume === o && x.zi === z); return `<td>${p ? `${h(p.starts)}–${p.fara_final ? 'când termină' : h(p.ends)}${[p.motiv, fbProgText(p)].filter(Boolean).map(t => `<small ${p.stare === 'alta_ora' && t !== p.motiv ? 'class="fb-galben"' : ''}>${esc(t)}</small>`).join('')}` : ''}</td>`; }).join('')}</tr>`).join('')}</tbody></table></div>`;
}
const fbScriu = () => { const e = document.activeElement; return !!document.querySelector('.ac-voal') || !!(e && e.closest && e.closest('#fbCorp') && /^(INPUT|SELECT)$/.test(e.tagName)); };
function fbDeseneaza(mutat) {
  const box = document.getElementById('fbCorp'), f = FB; if (!box || !f || !f.d || (!mutat && fbScriu())) return;
  const d = fbAplica(f.d, f.coada), lat = fbLat(), t = document.querySelector('#fb .ac-salut'); t.textContent = d.nume;
  const ziua = d.zi === ziLocala() ? '' : ' Lucrezi pentru ' + ziUman(d.zi) + '.';
  document.getElementById('fbSus').innerHTML = `<p class="ac-unde">${esc(d.in_tura.length ? 'În tură: ' + d.in_tura.map(o => o.nume).join(', ') + '.' : 'Nimeni în tură.')}${esc(ziua)}</p>${d.sectii.length > 1 ? `<div class="fb-sectii">${d.sectii.map(s => `<button type="button" data-fb="sectie" data-v="${esc(s.cod)}" aria-pressed="${s.cod === d.sectie}">${esc(s.nume)}</button>`).join('')}</div>` : ''}<p class="ac-prog-t"><small class="salv" ${f.coada.length ? '' : 'hidden'}>Se salvează</small></p>${f.veche && navigator.onLine === false ? '<p class="ac-stare ac-atent">Internetul lipsește o clipă. Lista este cea de dinainte.</p>' : ''}`;
  const bloc = (k, et) => `<section class="ac-bloc fb-bloc" ${lat ? `aria-label="${et}"` : ''}>${lat ? `<h2>${et}</h2>` : ''}${fbCap(k, d) ? `<p class="fb-nota fb-cap">${esc(fbCap(k, d))}</p>` : ''}${fbTabHtml(k, d)}</section>`;
  const html = lat ? `<div class="fb-lat">${FB_TAB.map(([k, et]) => bloc(k, k === 'azi' ? 'Sarcinile de azi' : k === 'plan' ? 'Producție față de plan' : k === 'stoc' ? 'Semifabricate' : et)).join('')}</div><section class="ac-bloc fb-bloc fb-tot" aria-label="Programul"><h2>Programul, șapte zile</h2>${fbProgram(d)}</section>`
    : `<div class="fb-taburi" role="group" aria-label="Ecranele secției">${FB_TAB.map(([k, et]) => `<button type="button" data-fb="tab" data-v="${k}" aria-pressed="${k === f.tab}">${et}</button>`).join('')}</div>${bloc(f.tab, '')}${matchMedia('(min-width: 700px)').matches && d.pot_apasa ? `<label class="fb-tab-c"><input type="checkbox" data-fb-tableta ${fbTableta() ? 'checked' : ''}>Tableta comună a secției</label>` : ''}`;
  if (html === f.html) return; f.html = html;
  const pune = () => { if (!box.isConnected || f.html !== html) return; box.innerHTML = html; }, stai = mutat ? bravo(box.querySelector('.fb-r.on')) : 0; if (stai) setTimeout(pune, stai); else pune();
}

// ----- Butoanele -----
const fbArata = () => { const r = document.querySelector('#fbCorp .fb-r.on'); if (r) r.scrollIntoView({ block: 'nearest', behavior: 'instant' }); };      // Done nu rămâne sub bara de jos
document.addEventListener('input', e => { const c = e.target.closest && e.target.closest('#fbCorp .fb-corp'); if (c) FB.val[(e.target.name === 'cat' ? c.dataset.k : e.target.name) + ':' + c.dataset.id] = e.target.value; });
document.addEventListener('change', e => {
  const c = e.target.closest && e.target.closest('#fbCorp .fb-corp'); if (c && e.target.name === 'cat') FB.val[c.dataset.k + ':' + c.dataset.id] = e.target.value;
  if (e.target.matches('[data-fb-tableta]')) { try { if (e.target.checked) localStorage.setItem('mm-fb-tableta', '1'); else localStorage.removeItem('mm-fb-tableta'); } catch (x) {} FB.sel = null; e.target.blur(); fbDeseneaza(true); }
  if (e.target.matches('[data-fb-alt]') && e.target.value) { const k = e.target.dataset.fbAlt, p = FB.d.produse.find(x => x.nume === e.target.value); FB.extra[k] = p.nume; FB.sel = k + ':' + p.nume + '|' + p.unitate; e.target.blur(); fbDeseneaza(true); fbArata(); }
});
document.addEventListener('keydown', e => { if (e.key === 'Enter' && e.target.matches && e.target.matches('#fbCorp .fb-corp input') && (!fbTableta() || e.target.closest('.fb-corp').querySelector('[data-fb=mai]'))) { e.preventDefault(); const b = e.target.closest('.fb-corp').querySelector('[data-fb=mai], [data-fb=done]'); e.target.blur(); if (b) b.click(); } });
document.addEventListener('click', e => {
  const r = e.target.closest('#fb [data-fb-r]'); if (r) { const k = r.dataset.fbR, on = r.getAttribute('aria-expanded') === 'true'; FB.sel = on ? 'nimic' : k; fbDeseneaza(true); return fbArata(); }
  const b = e.target.closest('#fb [data-fb]'); if (!b || b.disabled) return; const ce = b.dataset.fb;
  if (ce === 'reia') return fbIncarca();
  if (ce === 'tab') { Object.assign(FB, { tab: b.dataset.v, sel: null, val: {}, pus: 0 }); fbDeseneaza(true); return scrollTo({ top: 0, behavior: 'instant' }); }
  if (ce === 'sectie') { if (b.dataset.v !== FB.sectie) location.hash = '#/fabrica?sectie=' + enc(b.dataset.v); return; }
  if (ce === 'semi') return fbSemiNou();
  if (!/_inapoi|anuleaza/.test(ce) && FB.pus && Date.now() - FB.pus < 350) return;      // a doua atingere dintr-un dublu-clic nu cade pe rândul următor
  const c = b.closest('.fb-corp'), k = c.dataset.k, id = c.dataset.id, om = b.dataset.om || null, camp = n => (c.querySelector(`[name=${n}]`) || {}).value || '', [produs, unitate] = id.split('|');
  if (ce === 'anuleaza') return fbPune({ fel: 'anuleaza', sarcina: +id });
  if (ce === 'productie_inapoi') return fbPune({ fel: 'productie_inapoi', produs, unitate });
  if (ce === 'rebut_inapoi') return fbPune({ fel: 'rebut_inapoi', cheie: b.dataset.c });
  if (ce === 'predare_inapoi') return fbPune({ fel: 'predare_inapoi', id: +b.dataset.i });
  const muta = n => { FB.val['p:' + id] = (+FB.val['p:' + id] || 0) + n; FB.pus = 0; if (document.activeElement) document.activeElement.blur(); fbDeseneaza(true); fbArata(); const x = document.querySelector('#fbCorp .fb-r.on .fb-corp input'); if (x) x.focus({ preventScroll: true }); };
  if (ce === 'inapoi') return muta(-1);
  if (ce === 'mai') { FB.val[(k === 'rebut' ? k : 'dest') + ':' + id] = k === 'rebut' ? camp('cat') : camp('dest'); const rau = fbPasLipsa(fbPas(k, id), k === 'rebut' ? plNr(camp('cat')) : camp('dest')); return rau ? toast(rau, true) : muta(1); }
  if (ce === 'motiv' && fbTableta()) { FB.val['m:' + id] = b.dataset.v; return muta(1); }
  const scris = k === 'rebut' ? String(FB.val[k + ':' + id] || '') : camp('cat'), cat = plNr(scris), n = cat === null || cat === undefined || scris.trim() === '' ? null : cat;
  if (k === 'azi') return id[0] === 'o' ? fbPune({ fel: 'data', sarcina: +id.slice(1) }) : fbPune({ fel: 'gata', sarcina: +id, titlu: FB.d.sarcini.find(s => s.id === +id).titlu + ': făcut', om });
  if (k === 'stoc') return fbPune({ fel: 'stoc', cod: id, cantitate: n, om });
  if (k === 'plan') return fbPune({ fel: 'productie', produs, unitate, cantitate: n, om });
  if (k === 'rebut') return fbPune({ fel: 'rebut', produs, unitate, cantitate: n, motiv: ce === 'motiv' ? b.dataset.v : FB.val['m:' + id] || '', om });
  if (k === 'predare') return fbPune({ fel: 'predare', destinatie: id === '+' ? String(FB.val['dest:+'] || '').trim() : id, bon: fbBon(camp('bon')), om });
});
function fbSemiNou() {
  const UM = [['buc', 'bucăți'], ['kg', 'kilograme'], ['g', 'grame'], ['l', 'litri'], ['ml', 'mililitri']];
  drIncepe({ ...drFara, titlu: 'Semifabricat nou', unde: FB.d.nume, cheie: drCheie('semi', FB.d.sectie), azi: true, v0: {}, pasi: () => ['nume', 'fel', 'um'], intreb: p => ({ nume: ['Cum se numește?', 'Numele folosit în secție.'], fel: ['Ce este?', ''], um: ['Cum se numără?', ''] })[p],
    camp: (p, v) => p === 'nume' ? drUn('nume', v.nume, 'maxlength="80" enterkeyhint="done"') : p === 'fel' ? drRadio('fel', [['aluat', 'Aluat'], ['foi', 'Foi laminate'], ['baza', 'Bază'], ['crema', 'Cremă']], v.fel, true) : drRadio('um', UM, v.um),
    citeste: drText, lipsa: (p, v) => p === 'nume' ? (String(v.nume || '').length < 3 ? 'Scrie numele.' : '') : v[p] ? '' : p === 'fel' ? 'Alege ce este.' : 'Alege cum se numără.',
    trimite: async s => { const nume = s.v.nume, ok = await dpSalveaza(s.f, async () => { try { await clCheama('fabrica_semi_nou', { p_nume: nume, p_sectie: FB.d.sectie, p_fel: s.v.fel, p_unitate: s.v.um }); } catch (x) { throw x.code === '23505' ? new Error('Este deja în listă.') : x; } }, 'E pe listă. Scrie-i stocul când îl numeri.', async () => (await clCheama('fabrica_ecran', { p_sectie: FB.d.sectie })).semifabricate.some(x => x.nume === nume)); if (ok) fbIncarca(); return ok; } });
}
document.addEventListener('visibilitychange', () => { if (!document.hidden && ME && document.getElementById('fb')) fbIncarca(); });
addEventListener('resize', () => { if (document.getElementById('fb')) { clearTimeout(fbDeseneaza.h); fbDeseneaza.h = setTimeout(fbDeseneaza, 200); } });
