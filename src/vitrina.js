// ---------- Comanda magazinelor ----------
// Trei locuri, după dreptul dat de baza de date (vitrina_rol): magazinul scrie ce a primit și ce a rămas (cardul din „Acum”),
// cine aprobă are un card în coada de decizii, iar cine conduce agentul are pagina #/comanda-agent.
// Fără funcția vitrina_rol în bază, VT_ROL rămâne gol și nimic din toate acestea nu se vede. Regulile de calcul stau în bază, nu aici.
let VT_ROL = '', VT = null;
const vtNr = x => cmdNr(x), vtProcent = (a, b) => b > 0 ? Math.round(a / b * 100) + '%' : '—';
const vtSuma = (L, f) => L.reduce((s, x) => s + (+f(x) || 0), 0);

// ----- Magazinul: cardul din „Acum” -----
function vtCard(p) {
  const primit = p.ce === 'primit', camp = l => { const v = primit ? l.cantitate : l.ramas;
    return `<label class="ac-rand vt-camp"><b>${esc(l.produs)}${primit ? '' : `<small>primit ${vtNr(l.cantitate)}</small>`}</b><input class="field vt-nr" data-id="${esc(l.id)}" type="text" inputmode="decimal" autocomplete="off" aria-label="${esc(l.produs)}, ${esc(l.unitate)}" value="${v === null || v === undefined ? '' : esc(vtNr(v))}"></label>`; };
  return acCap(p, primit ? 'Marfa de azi' : 'Înainte de închidere', p.titlu, primit ? 'Schimbă doar ce nu se potrivește cu ce ai în față.' : 'Numără fiecare produs. Dacă nu a rămas nimic, scrie 0.')
    + `<form data-ac-form novalidate><div class="ac-lista">${p.linii.map(camp).join('')}</div><button class="ac-btn" type="submit" data-ac="da">Done</button></form>`;
}
function vtSalveaza(p) {
  const linii = []; let gresit = null, pesteCat = null;
  for (const i of document.querySelectorAll('#acCorp .vt-nr')) {
    const x = i.value.trim().replace(',', '.'), l = p.linii.find(y => String(y.id) === i.dataset.id), ok = /^\d{1,4}(\.\d{1,2})?$/.test(x);
    i.setAttribute('aria-invalid', String(!ok)); if (!ok) { gresit = gresit || i; continue; }
    if (p.ce === 'ramas' && +x > +l.cantitate) pesteCat = pesteCat || i;
    linii.push({ id: l.id, cantitate: +x });
  }
  if (gresit) { toast('Scrie un număr la fiecare produs.', true); gresit.focus(); return; }
  // Mai mult decât a intrat e aproape mereu o greșeală de scris; dacă e adevărat, al doilea Done trece.
  if (pesteCat && pesteCat.dataset.vazut !== pesteCat.value) { pesteCat.dataset.vazut = pesteCat.value; pesteCat.setAttribute('aria-invalid', 'true'); toast('La un produs a rămas mai mult decât ai primit. Verifică și apasă din nou Done.', true); pesteCat.focus(); return; }
  if (document.activeElement) document.activeElement.blur();
  const loc = AC.s.loc, camp = p.ce === 'primit' ? 'cantitate' : 'ramas';
  return acSalveaza(() => acRpc('vitrina_salveaza', { p_space: loc, p_ce: p.ce, p_linii: linii }), () => {
    const v = AC.s.vitrina; for (const n of linii) { const l = v.linii.find(y => y.id === n.id); if (l) l[camp] = n.cantitate; } v[p.ce + '_gata'] = true; acSpune('Salvat.');
    acInapoi({ et: 'Salvat', fa: async () => { await acRpc('vitrina_anuleaza', { p_space: loc, p_ce: p.ce }); AC.s.vitrina[p.ce + '_gata'] = false; AC.fortat = p.id; } });
  });
}

// ----- Cine aprobă: numai diferențele față de comanda fixă -----
const vtSchimbare = l => `<div class="ac-rand vt-dif"><b>${esc(l.produs)}<small>${esc(l.motiv)}</small></b><span>${vtNr(l.fix)} → <strong>${vtNr(l.propus)}</strong></span></div>`;
const vtDecizie = x => `${x.magazine.map(m => `<h3 class="ac-et vt-mag">${esc(m.nume)}</h3><div class="ac-lista">${m.linii.map(vtSchimbare).join('')}</div>`).join('')}
  <p class="ac-text">Restul rămâne ca în comanda fixă. Fără Done până la ${esc(x.ora_limita)}, pleacă comanda fixă.</p>`;

// ----- Pagina agentului -----
// Ce pleacă la producție pentru un produs: hotărârea omului, apoi propunerea aprobată, apoi comanda fixă.
function vtFinal(d, m, l) {
  if (m.oprita) return 0;
  if (l.schimbat) return l.schimbat.cantitate;
  return d.pornit && d.aprobare ? l.propus : l.fix;
}
function viewComandaAgent() {
  setTimeout(() => vtIncarca(), 0);
  return `${acBanda('Comanda magazinelor', '', 'paine-cos', 'h1')}<div class="ac vt" id="vtCorp">${VT ? vtHtml(VT) : '<p class="ac-text">Se încarcă…</p>'}</div>`;
}
async function vtIncarca() {
  let r; try { [r] = await Promise.all([SB.rpc('comanda_agent', {}), oreLocatii()]); } catch (e) { r = { error: e }; }
  const el = document.getElementById('vtCorp'); if (!el) return;
  if (r.error) { console.error('Comanda magazinelor:', r.error); el.innerHTML = '<div class="ac-card"><div class="ac-stare ac-atent">Comanda nu s-a putut încărca.</div><button class="ac-btn2" type="button" data-vt="reia">Încearcă din nou</button></div>'; return; }
  VT = r.data; const deschise = [...el.querySelectorAll('details[open]')].map(x => x.dataset.d); el.innerHTML = vtHtml(VT);
  for (const k of deschise) { const x = el.querySelector(`details[data-d="${k}"]`); if (x) x.open = true; }
}
function vtHtml(d) {
  const stare = !d.pornit ? ['Agentul e oprit', 'Mâine pleacă comanda fixă, cu schimbările făcute de tine.'] : d.aprobare ? ['Aprobat pentru mâine', `${d.aprobare.de}, la ${oraLocala(d.aprobare.la)}.`]
    : ['Așteaptă aprobarea', `Fără Done până la ${d.ora_limita}, pleacă comanda fixă.`];
  return `<article class="ac-card vt-stare"><span class="ac-et">${d.pornit ? 'Agentul e pornit' : 'Agentul'}</span><h2 class="ac-titlu">${esc(stare[0])}</h2><p class="ac-text">${esc(stare[1])}</p>
      <button class="ac-btn ${d.pornit ? 'ac-nu' : ''}" type="button" data-vt="comuta">${d.pornit ? 'Oprește agentul' : 'Pornește agentul'}</button></article>
    <h2 class="ac-et vt-t">Comanda pentru ${esc(ziUman(d.zi))}</h2>${d.magazine.map(m => vtMagazin(d, m)).join('')}
    <h2 class="ac-et vt-t">Limitele agentului</h2><div class="ac-lista vt-limite">${vtLimite(d)}</div>
    <h2 class="ac-et vt-t">Ultimele 7 zile</h2>${d.mers.map(vtMers).join('')}
    <h2 class="ac-et vt-t">Istoric</h2><div class="ac-lista">${d.istoric.length ? d.istoric.map(h => `<div class="ac-rand vt-ist"><b>${esc(h.ce)}<small>${esc(h.cine)}${h.motiv ? ' · ' + esc(h.motiv) : ''}</small></b><span>${esc(vtCand(h.la))}</span></div>`).join('') : '<p class="ac-text vt-gol">Nicio schimbare încă.</p>'}</div>`;
}
const vtCand = t => ziLocala(new Date(t)) === ziLocala() ? oraLocala(t) : `${cdZiua(t)}, ${oraLocala(t)}`;
function vtMagazin(d, m) {
  const f = l => vtFinal(d, m, l), rand = l => { const x = l.schimbat, difera = l.propus !== l.fix, nota = x ? `${x.de}: ${x.motiv}` : difera ? l.motiv : '';
    return `<button type="button" class="vt-rand ${difera || x ? 'vt-alt' : ''}" data-vt="produs" data-s="${esc(m.space_id)}" data-p="${esc(l.id)}" ${m.oprita ? 'disabled' : ''}><b>${esc(l.produs)}${nota ? `<small>${esc(nota)}</small>` : ''}</b><i>${vtNr(l.fix)}</i><i>${d.pornit ? vtNr(l.propus) : '—'}</i><i class="vt-f">${vtNr(f(l))}</i></button>`; };
  return `<section class="vt-tabel" aria-label="${esc(m.nume)}"><div class="vt-rand vt-cap"><b>${esc(m.nume)}</b><i>Fix</i><i>Propus</i><i>Pleacă</i></div>${m.linii.map(rand).join('')}
    <div class="vt-rand vt-total"><b>Total</b><i>${vtNr(vtSuma(m.linii, l => l.fix))}</i><i>${d.pornit ? vtNr(vtSuma(m.linii, l => l.propus)) : '—'}</i><i class="vt-f">${vtNr(vtSuma(m.linii, f))}</i></div>
    ${m.oprita ? `<p class="vt-oprit">Comanda e oprită de ${esc(m.oprita.de)}: ${esc(m.oprita.motiv)}</p>` : ''}
    <button class="ac-btn2" type="button" data-vt="opreste" data-s="${esc(m.space_id)}">${m.oprita ? 'Pornește comanda la loc' : 'Oprește comanda'}</button></section>`;
}
function vtMers(m) {
  const S = k => vtSuma(m.linii, l => l[k]), rand = (nume, x, c = '') => `<div class="vt-rand ${c}"><b>${esc(nume)}</b><i>${vtNr(x.intrat)}</i><i>${vtNr(x.vandut)}</i><i class="vt-f">${vtNr(x.ramas)}<small>${vtProcent(x.ramas, x.intrat)}</small></i></div>`;
  return `<details class="vt-tabel" data-d="${esc(m.space_id)}"><summary><div class="vt-rand vt-cap"><b>${esc(m.nume)}</b><i>Intrat</i><i>Vândut</i><i>Rămas</i></div>${rand('Total', { intrat: S('intrat'), vandut: S('vandut'), ramas: S('ramas') }, 'vt-sum')}<span class="ac-btn2 vt-mai">Pe produse</span></summary>${m.linii.map(l => rand(l.produs, l)).join('')}</details>`;
}
async function vtFa(nume, args, gata) {
  try { await acRpc(nume, args); toast(gata); } catch (e) { console.error(nume, e); toast(acEroare(e), true); return; }
  await vtIncarca();
}
function vtFoaieProdus(m, l) {
  const f = acFoaie(l.produs, `<form class="frm"><p class="ac-text">${esc(m.nume)} · fix ${vtNr(l.fix)}, propus ${vtNr(l.propus)}</p><label>Cât pleacă<input class="field" name="cantitate" inputmode="decimal" autocomplete="off" value="${esc(vtNr(vtFinal(VT, m, l)))}"></label>
    <label>De ce<input class="field" name="motiv" maxlength="200" autocomplete="off"></label><p class="err" role="alert"></p><button class="ac-btn" type="submit">Salvează</button></form>`);
  f.el.querySelector('form').addEventListener('submit', e => { e.preventDefault(); const el = e.target.elements, x = el.cantitate.value.trim().replace(',', '.'), n = el.motiv.value.trim(), er = f.el.querySelector('.err');
    if (!/^\d{1,4}(\.\d{1,2})?$/.test(x)) { er.textContent = 'Scrie un număr.'; return; } if (n.length < 3) { er.textContent = 'Scrie motivul, ca să rămână în istoric.'; return; }
    f.inchide(); vtFa('comanda_agent_schimba', { p_space: m.space_id, p_produs: l.id, p_cantitate: +x, p_motiv: n }, 'Cantitatea e schimbată.'); });
}
const vtDurata = n => `${n >= 60 ? Math.floor(n / 60) + 'h' : ''}${n % 60 ? (n >= 60 ? String(n % 60).padStart(2, '0') : n % 60 + ' min') : ''}`;
// Ora până la care vitrina stă plină, din programul fiecărui magazin. Aceeași peste tot: o singură oră.
function vtPlinaPana(d) {
  const L = d.magazine.map(m => { const c = oraLocatie(m.space_id, d.zi, 'closes'); if (!c) return [m.nume, 'fără program']; const n = +c.slice(0, 2) * 60 + +c.slice(3, 5) - d.limite.plina_minute; return [m.nume, `${String(Math.floor(n / 60)).padStart(2, '0')}:${String(n % 60).padStart(2, '0')}`]; });
  return new Set(L.map(x => x[1])).size === 1 ? 'Mâine, ora ' + L[0][1] : L.map(x => x.join(' ')).join(' · ');
}
function vtLimite(d) {
  const L = d.limite, raman = L.la_inchidere.filter(x => x.bucati > 0), rand = (ce, et, val, sub) => `<button type="button" class="ac-rand" data-vt="limite" data-l="${ce}"><b>${et}<small>${sub}</small></b><span>${val}</span></button>`;
  return rand('maxim', 'Cel mult pe produs, pe zi', `${vtNr(L.procent)}% sau ${vtNr(L.bucati)} buc`, 'se ia valoarea mai mare')
    + rand('plina', 'Vitrina plină până la', esc(vtDurata(L.plina_minute)), `înainte de închidere · ${esc(vtPlinaPana(d))}`)
    + rand('inchidere', 'La închidere rămân', raman.length ? `${vtNr(vtSuma(raman, x => x.bucati))} buc` : 'nimic', `doar cele mai vândute${raman.length ? ': ' + raman.map(x => `${esc(x.produs)} ${vtNr(x.bucati)}`).join(', ') : ''}`);
}
function vtFoaieLimite(ce) {
  const L = VT.limite, camp = (et, n, v) => `<label>${et}<input class="field" name="${n}" inputmode="numeric" autocomplete="off" value="${esc(v)}"></label>`;
  const [titlu, text, corp, ia] = {
    maxim: ['Cel mult pe produs, pe zi', 'Agentul nu poate schimba singur mai mult de atât. Se ia valoarea mai mare.', camp('În procente', 'procent', L.procent) + camp('În bucăți', 'bucati', L.bucati), v => ({ procent: v('procent'), bucati: v('bucati') })],
    plina: ['Vitrina plină până la', 'Până la ora asta vitrina nu arată goală. După ea, marfa poate scădea.', camp('Minute înainte de închidere', 'plina_minute', L.plina_minute), v => ({ plina_minute: v('plina_minute') })],
    inchidere: ['La închidere rămân', 'Doar cele mai vândute, câte bucăți din fiecare. La restul rămâne 0.', `<div class="ac-lista">${L.la_inchidere.map(x => `<label class="ac-rand vt-camp"><b>${esc(x.produs)}</b><input class="field vt-nr" name="p${esc(x.id)}" inputmode="numeric" autocomplete="off" value="${esc(x.bucati)}"></label>`).join('')}</div>`, v => ({ la_inchidere: L.la_inchidere.map(x => ({ id: x.id, bucati: v('p' + x.id) })) })],
  }[ce];
  const f = acFoaie(titlu, `<form class="frm"><p class="ac-text">${text}</p>${corp}<label>De ce<input class="field" name="motiv" maxlength="200" autocomplete="off"></label><p class="err" role="alert"></p><button class="ac-btn" type="submit">Salvează</button></form>`);
  f.el.querySelector('form').addEventListener('submit', e => { e.preventDefault(); const el = e.target.elements, er = f.el.querySelector('.err'), n = el.motiv.value.trim(); let bun = true;
    const p = ia(k => { const x = el[k].value.trim(); if (!/^\d{1,3}$/.test(x)) bun = false; return +x; });
    if (!bun || p.procent > 100) { er.textContent = 'Scrie numere întregi' + (ce === 'maxim' ? '; procentul, cel mult 100.' : '.'); return; } if (n.length < 3) { er.textContent = 'Scrie motivul, ca să rămână în istoric.'; return; }
    f.inchide(); vtFa('comanda_agent_limite', { p_limite: p, p_motiv: n }, 'Limita e schimbată.'); });
}
document.addEventListener('click', async e => {
  const b = e.target.closest('#vtCorp [data-vt]'); if (!b || b.disabled) return; const ce = b.dataset.vt; if (ce === 'reia') return vtIncarca();
  if (!VT) return; const m = VT.magazine.find(x => x.space_id === b.dataset.s);
  if (ce === 'produs') return vtFoaieProdus(m, m.linii.find(l => String(l.id) === b.dataset.p));
  if (ce === 'limite') return vtFoaieLimite(b.dataset.l);
  const motiv = (titlu, text, buton) => intreaba(titlu, { text, loc: 'Motivul rămâne în istoric.', obligatoriu: true, buton });
  if (ce === 'comuta') { const pe = !VT.pornit, n = await motiv(pe ? 'Pornești agentul?' : 'Oprești agentul?', pe ? 'Propune din nou schimbări față de comanda fixă.' : 'Până îl pornești la loc, magazinele primesc comanda fixă.', pe ? 'Pornește' : 'Oprește');
    if (n) vtFa('comanda_agent_porneste', { p_pornit: pe, p_motiv: n }, pe ? 'Agentul e pornit.' : 'Agentul e oprit.'); return; }
  if (ce === 'opreste') { const op = !m.oprita, n = await motiv(op ? `Oprești comanda pentru ${m.nume}?` : `Pornești comanda pentru ${m.nume}?`, op ? 'Mâine magazinul nu primește marfă din această comandă.' : 'Comanda pleacă din nou, cu cantitățile din tabel.', op ? 'Oprește' : 'Pornește');
    if (n) vtFa('comanda_agent_opreste', { p_space: m.space_id, p_opreste: op, p_motiv: n }, op ? 'Comanda e oprită.' : 'Comanda e pornită.'); }
});
