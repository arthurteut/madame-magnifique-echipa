// ---------- Comenzile clienților: ecranele ----------
// Coordonatorul primește în „Acum” numai ce nu a putut intra singur, câte un card. Pagina #/clienti arată toată ziua: cine, ce, în ce stare.
// Socoteala stă în clienti-motor.js; comenzile rămân cele din cmd_comenzi. Fără clienti_date în bază, nimic din toate acestea nu apare.
let CL = null, CL_ARE = false;      // CL_ARE: baza are clienti_date; altfel nici legătura, nici pagina nu se arată
const clTimp = () => ({ now: Date.now(), moment: (zi, ora) => Date.parse(laOra(zi, ora)) });
const clRol = () => ['birou', 'aproba', 'agent'].includes(VT_ROL), clVede = () => CL_ARE && clRol(), clScrieComenzi = () => VT_ROL === 'birou';
const clNr = l => `${vtNr(l.cantitate)} ${l.unitate && l.unitate !== 'buc' ? l.unitate + ' ' : ''}${l.produs}${l.detalii ? ' (' + l.detalii + ')' : ''}`;
const clText = L => L.length ? L.map(clNr).join(', ') : 'fără comandă';
const clSumeText = L => clSume(L).map(s => s.unitate === 'buc' ? prBucati(s.n) : `${vtNr(s.n)} ${s.unitate}`).join(' · ');
const clZiua = z => z === ziLocala() ? 'azi' : z === plusZile(ziLocala(), 1) ? 'mâine' : ziUman(z);
const clLa = t => ziLocala(new Date(t)) === ziLocala() ? oraLocala(t) : `${cdZiua(t)}, ${oraLocala(t)}`;
const clCheama = async (nume, args) => { const { data, error } = await SB.rpc(nume, args); if (error) throw error; return data; };

// O dată, la intrare. Numai lipsa funcției ascunde pagina; la o rețea căzută legătura rămâne, iar pagina spune ce nu a mers.
const clVerifica = async () => { CL_ARE = false; if (clRol()) CL_ARE = await SB.rpc('clienti_date', {}).then(r => !(r.error && cdLipsaMigrare(r.error)), () => true); };

const clFaraMesaj = () => { const t = document.getElementById('toast'); if (t) t.hidden = true; };      // avertismentul nu rămâne peste „Anulează”
// ----- Cardul din „Acum” -----
function clCard(p) {
  const h = p.hotarare, V = h.variante, tacut = h.ce === 'tacut', renunta = h.ce === 'renunta';
  return acCap(p, tacut ? 'Nu a răspuns' : renunta ? 'Nu mai are nevoie' : 'Comandă neclară', h.client.nume, `Pentru ${esc(clZiua(h.zi))}. ${tacut ? 'L-am întrebat și i-am reamintit. Fără răspuns, nu pleacă nimic.' : ''}`)
    + (h.mesaj ? `<p class="ac-text cd-mesaj"><q>${esc(h.mesaj.text)}</q></p>${h.intrebare ? `<p class="ac-text"><b>${esc(h.intrebare)}</b></p>` : ''}` : '') + (h.lipsa ? '<p class="ac-text">Nu am putut socoti toate variantele. Dacă nu e nici una de mai jos, scrie comanda.</p>' : '')
    + `<form data-ac-form novalidate>${V.length ? `<div class="ac-lista" role="radiogroup" aria-label="Ce a cerut clientul">${V.map((v, i) => `<label class="ac-rand vt-alege"><input type="radio" name="varianta" value="${i}"><b>${esc(v.et)}${v.linii.length ? `<small>${esc(clText(v.linii))}</small>` : ''}</b></label>`).join('')}</div>` : ''}
      <button class="ac-btn" type="${V.length ? 'submit' : 'button'}" data-ac="${V.length ? 'da' : 'altceva'}">${V.length ? 'Done' : 'Scrie comanda'}</button></form>${V.length ? acPeste('altceva', 'Altă comandă') : ''}`;
}
function clApasa(p, ce) {
  clFaraMesaj(); const h = p.hotarare, trimite = linii => acSalveaza(() => clCheama('client_comanda', { p_client: h.client.id, p_zi: h.zi, p_linii: linii, p_mesaj: h.mesaj ? h.mesaj.id : null }), d => {
    AC.s.clienti = d; acSpune('Salvat.');
    acInapoi({ et: 'Salvat', fa: async () => { AC.s.clienti = await clCheama('client_inapoi', { p_client: h.client.id, p_zi: h.zi }); AC.vazute.delete(p.id); AC.fortat = p.id; } });
  });
  if (ce === 'altceva') return clFoaie(h.client, h.zi, (h.variante[0] || {}).linii || [], trimite);
  const ales = document.querySelector('#acCorp [name=varianta]:checked'); if (!ales) return toast('Alege ce a cerut clientul.', true);
  return trimite(h.variante[+ales.value].linii);
}

// ----- Foaia de jos: comanda scrisă de om -----
async function clFoaie(c, zi, linii, gata, nimic) {
  let cat; try { cat = await cmdCatalog(); } catch (e) { console.error(e); return toast('Produsele nu s-au putut încărca. Verifică internetul și apasă din nou.', true); }
  const L = (linii.length ? linii : [{ cantitate: '' }]).map(l => ({ ...l, brut: l.cantitate === '' ? '' : String(l.cantitate).replace('.', ',') })), produs = id => cat.produse.find(y => y.id === +id);
  const rand = (l, i) => { const y = produs(l.produs_id), optiuni = (y && y.optiuni) || '';
    return `<div class="cd-linie" data-i="${i}"><label>Produs<select class="field" data-c="produs"><option value="">Alege produsul</option>${cat.produse.filter(q => q.activ || q.id === +l.produs_id).map(q => `<option value="${q.id}" ${q.id === +l.produs_id ? 'selected' : ''}>${esc(q.nume)}</option>`).join('')}</select></label>
      <label>${l.unitate && l.unitate !== 'buc' ? esc(l.unitate) : 'Bucăți'}<input class="field" data-c="cantitate" inputmode="decimal" autocomplete="off" value="${esc(l.brut || '')}"></label><button type="button" class="ac-inchide" data-scoate="${i}" aria-label="Scoate produsul">×</button></div>${optiuni || l.detalii ? `<label class="vt-det">Detalii<input class="field" data-d="${i}" maxlength="120" autocomplete="off" placeholder="${esc(optiuni)}" value="${esc(l.detalii || '')}"></label>` : ''}`; };
  const f = acFoaie(c.nume, `<form class="frm" novalidate><p class="ac-text">Comanda întreagă pentru ${esc(clZiua(zi))}.</p><div data-linii></div><button type="button" class="ac-btn2" data-adauga>Adaugă un produs</button><p class="err" role="alert"></p><button class="ac-btn" type="submit">Salvează</button>${nimic ? `<button class="ac-btn2 cd-nu" type="button" data-nimic>Nimic ${esc(clZiua(zi))}</button>` : ''}</form>`);
  const box = f.el.querySelector('[data-linii]'), er = f.el.querySelector('.err'), pune = () => { box.innerHTML = L.map(rand).join(''); };
  const citeste = () => { for (const x of box.querySelectorAll('[data-i]')) { const l = L[+x.dataset.i], y = produs(x.querySelector('[data-c=produs]').value), n = x.querySelector('[data-c=cantitate]').value.trim(), d = box.querySelector(`[data-d="${x.dataset.i}"]`);
    if (d) l.detalii = d.value.trim(); if (!y) l.produs_id = null; else if (y.id !== l.produs_id) Object.assign(l, { produs_id: y.id, produs: y.nume, sectie: y.sectie, unitate: y.unitate, detalii: '' });
    l.brut = n; l.cantitate = clCantitate(n, l.unitate); } };
  // Foaia se închide numai după ce s-a salvat: altfel, fără internet, s-ar pierde ce a scris omul.
  const trimite = async linii => { const B = [...f.el.querySelectorAll('form button')]; B.forEach(b => { b.disabled = true; }); er.textContent = ''; const ok = await gata(linii); if (ok) return f.inchide(); B.forEach(b => { b.disabled = false; }); er.textContent = 'Nu s-a salvat. Ce ai scris a rămas aici; apasă din nou.'; er.scrollIntoView({ block: 'nearest' }); };
  pune();
  box.addEventListener('change', e => { if (e.target.matches('[data-c=produs]')) { citeste(); pune(); } });
  f.el.addEventListener('click', e => { const s = e.target.closest('[data-scoate]');
    if (s) { citeste(); L.splice(+s.dataset.scoate, 1); pune(); } else if (e.target.closest('[data-adauga]')) { citeste(); L.push({ brut: '' }); pune(); [...box.querySelectorAll('select')].pop().focus(); } else if (e.target.closest('[data-nimic]')) trimite([]); });
  f.el.querySelector('form').addEventListener('submit', e => { e.preventDefault(); citeste();
    const linii = L.map(l => ({ produs_id: l.produs_id, produs: l.produs, sectie: l.sectie, unitate: l.unitate, detalii: l.detalii || '', cantitate: l.cantitate }));
    er.textContent = !L.length ? 'Adaugă cel puțin un produs.' : L.some(l => !l.produs_id) ? 'Alege fiecare produs din listă.' : L.some(l => !l.brut) ? 'Fiecare produs are nevoie de o cantitate.' : L.some(l => l.cantitate === null) ? (L.find(l => l.cantitate === null).unitate === 'buc' ? 'Scrie bucățile ca număr întreg, de exemplu 10.' : 'Scrie cantitatea cu virgulă, de exemplu 1,5.') : clAplica(null, { fa: 'inlocuieste', linii }) ? '' : 'Același produs apare de două ori.';
    if (er.textContent) { const g = L.findIndex(l => l.cantitate === null); if (g >= 0) { const c = box.querySelector(`[data-i="${g}"] [data-c=cantitate]`); c.setAttribute('aria-invalid', 'true'); c.focus(); } return er.scrollIntoView({ block: 'nearest' }); } trimite(linii); });
}

// ----- Pagina: toată ziua -----
function viewClienti(params) {
  const zi = /^\d{4}-\d{2}-\d{2}$/.test(params.zi || '') && !isNaN(Date.parse(params.zi)) ? params.zi : plusZile(ziLocala(), 1);
  setTimeout(() => clIncarca(zi), 0);
  return `${acBanda('Comenzile clienților', '', 'franzela', 'h1')}<div class="ac vt" id="clCorp" data-zi="${zi}">${CL ? clHtml(CL, zi) : '<p class="ac-text">Se încarcă…</p>'}</div><div id="clUndo"></div>`;
}
async function clIncarca(zi, d) {
  if (!d) try { d = await clCheama('clienti_date', {}); } catch (e) { console.error('Comenzile clienților:', e); }
  const el = document.getElementById('clCorp'); if (!el || el.dataset.zi !== zi) return;
  if (!d) { el.innerHTML = '<div class="ac-card"><div class="ac-stare ac-atent">Comenzile nu s-au putut încărca.</div><button class="ac-btn2" type="button" data-cl="reia">Încearcă din nou</button></div>'; return; }
  CL = d; const deschise = [...el.querySelectorAll('details[open]')].map(x => x.dataset.d); el.innerHTML = clHtml(CL, zi);
  for (const k of deschise) { const x = el.querySelector(`details[data-d="${k}"]`); if (x) x.open = true; }
}
const CL_GRUP = [['De lămurit', ['neclar', 'renunta', 'tacut']], ['Așteaptă răspuns', ['asteapta', 'urmeaza']], ['Comenzi', ['comanda', 'fixa']], ['Fără comandă', ['nimic', 'anulata', 'inchis', 'fara']]];
function clStare(r) {
  const linii = r.comenzi.flatMap(x => x.linii), o = linii.length > 0, ref = linii.filter(l => l.stare === 'refuzata');
  if (r.stare === 'neclar') return ['mesaj neclar', 'ac-atent'];
  if (r.stare === 'renunta') return ['a renunțat, comanda e la producție', 'ac-atent'];
  if (r.stare === 'fixa') return ['comanda fixă nu a intrat încă', 'ac-atent'];
  if (r.stare === 'tacut') return ['nu a răspuns', 'ac-atent'];
  if (r.inchis && o) return ['are comandă, dar e închis', 'ac-atent'];
  if (ref.length) return ['producția nu poate: ' + ref.map(l => l.produs).join(', '), 'ac-atent'];
  if (o) { const noi = linii.filter(l => l.stare === 'noua'); return [(noi.length ? (noi.some(l => l.tarzie) ? 'comandă târzie, așteaptă producția' : 'trimisă la producție') : 'confirmată de producție') + (r.comenzi.length > 1 ? ` · ${r.comenzi.length} comenzi` : ''), '']; }
  return [{ anulata: 'comandă anulată', asteapta: 'întrebat, așteptăm răspunsul', urmeaza: 'îl întrebăm cu o zi înainte', nimic: 'nu are nevoie', inchis: r.inchis ? 'închis până ' + ziUman(r.inchis.pana) : '', fara: r.client.fel === 'cere' ? 'comandă când are nevoie' : 'nicio comandă' }[r.stare], ''];
}
const CL_REGULA = { fixa: 'Intră singură, până scrie altceva', propusa: 'Îi propunem, pleacă doar dacă răspunde', cere: 'Comandă când are nevoie' };
function clRandHtml(r) {
  const c = r.client, [stare, clasa] = clStare(r), L = r.comenzi.flatMap(o => o.linii), ob = clObisnuit(c, r.zi), poate = clScrieComenzi() && r.zi > ziLocala(), alta = c.strain || r.comenzi.length > 1, info = (et, v) => v ? `<div class="ac-rand vt-pr vt-pt"><b><small>${et}</small>${v}</b></div>` : '';
  return `<details class="vt-tabel vt-lant" data-d="cl-${esc(c.id)}"><summary>${prRand(c.nume, stare, r.linii.length ? clSumeText(r.linii) : '', clasa ? 'vt-rosu' : '')}</summary>
    ${L.map(l => prRand(l.produs, [l.detalii, l.stare === 'refuzata' ? 'nu se poate' + (l.raspuns ? ': ' + l.raspuns : '') : ''].filter(Boolean).join(' · '), `${vtNr(l.cantitate)} ${l.unitate || 'buc'}`)).join('')}
    ${r.propus ? info(r.stare === 'fixa' ? 'Comanda fixă' : r.stare === 'urmeaza' ? 'Ce îi vom propune' : 'Ce i-am propus', esc(clText(r.propus))) : ''}
    ${r.mesaje.map(m => info('A scris, ' + esc(clLa(m.la)), `<q>${esc(m.text)}</q>`)).join('')}
    ${info('Livrare', esc([(r.comanda || c).livrare, (r.comanda || c).ora].filter(Boolean).join(' · ')))}
    ${c.strain ? '' : info(CL_REGULA[c.fel], ob && !r.propus ? 'De obicei: ' + esc(clText(ob)) : c.fel === 'cere' ? '' : esc(r.propus ? 'Comanda obișnuită' : 'În ziua aceasta nu ia nimic'))}
    ${!poate ? '' : alta ? `<a class="ac-btn2" href="#/comenzi?zi=${r.zi}">Deschide în Comenzi</a>` : `<button class="ac-btn2" type="button" data-cl="schimba" data-c="${esc(c.id)}">${r.comanda ? 'Schimbă comanda' : 'Scrie o comandă'}</button>`}</details>`;
}
function clHtml(d, zi) {
  const t = clTimp(), R = clZi(d, zi, t), T = clTotal(R), n = S => R.filter(r => S.includes(r.stare)).length, lamurit = n(['neclar', 'renunta', 'tacut']), comenzi = n(['comanda', 'fixa']), azi = ziLocala();
  const zile = [...Array(7).keys()].map(i => plusZile(azi, i)), are = z => clZi(d, z, t).some(r => r.linii.length), sz = z => new Intl.DateTimeFormat('ro-RO', { weekday: 'short', timeZone: 'UTC' }).format(new Date(z + 'T12:00:00Z'));
  return `<nav class="cal-zile" aria-label="Ziua">${zile.map(z => `<a href="#/clienti?zi=${z}" class="${[z === azi ? 'azi' : '', z === zi ? 'on' : '', are(z) ? 'are' : ''].filter(Boolean).join(' ')}" ${z === zi ? 'aria-current="date"' : ''}>${esc(sz(z))}<b>${+z.slice(8)}</b><i></i></a>`).join('')}</nav>
    <article class="ac-card vt-stare"><span class="ac-et ${lamurit ? 'ac-atent' : ''}">${esc(ziUman(zi))}</span><h2 class="ac-titlu">${lamurit ? (lamurit === 1 ? 'Un client de lămurit' : `${lamurit}${prDe(lamurit)} clienți de lămurit`) : comenzi ? (comenzi === 1 ? 'O comandă' : `${comenzi}${prDe(comenzi)} comenzi`) : 'Nicio comandă'}</h2>
      <p class="ac-text">${lamurit && comenzi ? `${comenzi === 1 ? 'O comandă a intrat' : `${comenzi}${prDe(comenzi)} comenzi au intrat`} deja. ` : ''}${zi > azi ? `Ora-limită: ${esc(d.termen)}, cu o zi înainte.` : ''}</p>${lamurit && clScrieComenzi() ? '<a class="ac-btn" href="#/acum">Lămurește acum</a>' : ''}</article>
    ${CL_GRUP.map(([et, S]) => { const L = R.filter(r => S.includes(r.stare)); return L.length ? `<h2 class="ac-et vt-t">${et}</h2>${L.map(clRandHtml).join('')}` : ''; }).join('')}
    ${T.length ? `<h2 class="ac-et vt-t">De produs pentru clienți</h2>${T.map(s => `<details class="vt-tabel vt-lant" data-d="cl-s-${esc(s.sectie)}"><summary>${prRand((d.sectii || {})[s.sectie] || s.sectie, '', clSumeText(s.produse))}</summary>${s.produse.map(p => prRand(p.produs, [p.detalii, p.clienti > 1 ? p.clienti + ' clienți' : ''].filter(Boolean).join(' · '), `${vtNr(p.n)} ${p.unitate}`)).join('')}</details>`).join('')}` : ''}`;
}
// Salvarea de pe pagină: întoarce true numai dacă baza a primit-o. „Anulează” stă 7 secunde, ca în „Acum”.
async function clSalveaza(zi, nume, args, undo) {
  let d; try { d = await clCheama(nume, args); } catch (x) { console.error('Comanda clientului:', x); toast(acEroare(x), true); return false; }
  clFaraMesaj(); clearTimeout(clSalveaza.h); const u = document.getElementById('clUndo'), el = document.getElementById('clCorp'); if (!el || el.dataset.zi !== zi) return true;
  if (u) { u.innerHTML = undo ? `<div class="ac-undo" role="status"><span>Salvat</span><button type="button" data-cl="inapoi" data-c="${esc(args.p_client)}">Anulează</button></div>` : ''; if (undo) clSalveaza.h = setTimeout(() => { u.innerHTML = ''; }, 7000); }
  await clIncarca(zi, d); return true;
}
document.addEventListener('click', e => {
  const b = e.target.closest('[data-cl]'), el = document.getElementById('clCorp'); if (!b || !el) return; const zi = el.dataset.zi;
  if (b.dataset.cl === 'reia') return clIncarca(zi);
  if (b.dataset.cl === 'inapoi') { b.disabled = true; return clSalveaza(zi, 'client_inapoi', { p_client: +b.dataset.c, p_zi: zi }, false); }
  const c = CL.clienti.find(x => String(x.id) === b.dataset.c), r = clRand(CL, c, zi, clTimp()), h = clHotarari(CL, clTimp()).find(x => x.client.id === c.id && x.zi === zi && x.variante.length);
  // Comanda întreagă scrisă aici răspunde la tot ce a scris clientul pentru ziua aceea: p_mesaj gol.
  clFoaie(c, zi, r.comanda ? r.comanda.linii : (h && h.variante[0].linii) || r.propus || clObisnuit(c, zi) || [], linii => clSalveaza(zi, 'client_comanda', { p_client: c.id, p_zi: zi, p_linii: linii, p_mesaj: null }, true), true);
});
document.addEventListener('change', e => { if (e.target.matches('#acCorp [name=varianta]')) clFaraMesaj(); });
// Un mesaj sau un răspuns al producției venit între timp apare singur, dar nu peste o foaie deschisă.
const clReia = () => { const el = document.getElementById('clCorp'); if (el && document.visibilityState === 'visible' && !document.querySelector('.ac-voal')) clIncarca(el.dataset.zi); };
setInterval(clReia, 60000); document.addEventListener('visibilitychange', clReia);
