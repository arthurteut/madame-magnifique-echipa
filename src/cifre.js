// ---------- Rezultatele (#/cifre): conducerea, contabila, șeful de laborator ----------
// Baza hotărăște ce primește fiecare (cifre_date); ecranul numai arată. Fără butoane de făcut: aici se citește.
let CF = null, CF_DREPT = null;
const cfVerifica = async () => { CF = null; CF_DREPT = await SB.rpc('cifre_drept').then(r => r.error ? null : r.data || null, () => null); };
const CF_NUME = { complet: 'Rezultatele', control: 'De corectat', productie: 'Laboratorul azi' };
const cfMeniu = a => CF_DREPT ? [[CF_NUME[CF_DREPT], '#/cifre', a === 'cifre']] : [];
const cfUrl = (l, u) => '#/cifre' + (l || u ? '?' + [l && 'l=' + l, u && 'u=' + enc(u)].filter(Boolean).join('&') : '');

function viewCifre(params) {
  const l = /^\d{4}-\d\d-01$/.test(params.l || '') ? params.l : '';
  setTimeout(() => cfIncarca(), 0);
  return `${acBanda(CF_NUME[CF_DREPT], '<p class="ac-unde" id="cfLuna"></p>', '', 'h1')}<section class="ac cf" id="cfCorp" data-l="${l}" data-u="${esc(params.u || '')}"><p class="ac-text">Se încarcă…</p></section>`;
}
async function cfIncarca() {
  const inainte = document.getElementById('cfCorp'); if (!inainte) return; const l = inainte.dataset.l; if (CF && (!l || CF.luna === l) && CF.cerut === l) cfDeseneaza();
  let d = null; try { d = await clCheama('cifre_date', l ? { p_luna: l } : {}); } catch (e) { console.error('Rezultatele:', e); }
  const el = document.getElementById('cfCorp'); if (!el || el.dataset.l !== l) return;
  // Luna deja arătată rămâne pe ecran; orice altă cerere căzută se spune, cu o cale de reluare.
  if (!d) { if (CF && CF.cerut === l) return; if (CF && CF.luni) cfAlegeLuna(l); el.innerHTML = '<article class="ac-card"><h2 class="ac-titlu" tabindex="-1">Cifrele nu s-au putut încărca</h2><p class="ac-text">Verifică internetul și încearcă din nou.</p><button class="ac-btn" type="button" data-cf="reia">Încearcă din nou</button></article>'; return; }
  CF = { ...d, cerut: l }; cfDeseneaza();
}
const cfTabel = R => R.length ? `<div class="cf-tabel">${R.map(r => `<div class="cf-rand ${r.total ? 'cf-total' : ''} ${r.gol ? 'cf-gol' : ''} ${r.rosu ? 'cf-rosu' : ''}"><span>${esc(r.ce)}</span><b>${esc(r.val)}</b></div>`).join('')}</div>` : '';
const cfGrup = (t, h) => h ? `<h2 class="ac-et vt-t">${t}</h2><div class="ac-lista">${h}</div>` : '';
const cfLipsa = (L, t = 'Ce lipsește') => L.length ? `<details class="ac-detalii cf-lipsa"><summary>${t} · ${L.length}</summary><ul>${L.map(l => `<li><b>${esc(l.ce)}</b> ${esc(l.stare)}${l.suma !== null ? ` · ${cfLei(l.suma)}` : ''}${l.text ? `<small>${esc(l.text)}</small>` : ''}</li>`).join('')}</ul></details>` : '';
const cfNota = pl => pl && !pl.verificat ? '<p class="cf-nota">Calculat automat. Încă neverificat.</p>' : '';

const cfAlegeLuna = aleasa => { document.getElementById('cfLuna').innerHTML = CF.drept === 'productie' ? '' : `<label class="cf-luna"><span class="sr-only">Luna</span><select id="cfAlege">${CF.luni.map(l => `<option value="${l}" ${l === (aleasa || CF.luni[0]) ? 'selected' : ''}>${esc(cfLuna(l))}</option>`).join('')}</select></label>`; };
function cfDeseneaza() {
  const el = document.getElementById('cfCorp'); if (!el || !CF) return; const u = CF.drept === 'complet' && el.dataset.u ? CF.unitati.find(x => x.id === el.dataset.u) : null;
  cfAlegeLuna(CF.luna);
  el.innerHTML = CF.drept === 'control' ? cfContabila() : CF.drept === 'productie' ? cfLaborator() : u ? cfUnitate(u) : cfFirma();
}
// ----- Conducerea: firma, apoi fiecare unitate -----
function cfFirma() {
  const F = CF.unitati.find(u => u.nivel === 'consolidat'), v = cfVandut(CF), t = cfTitlu(F, v), p = cfPrag(F), rand = u => { const x = cfTitlu(u); return `<a class="ac-rand rc-f" href="${cfUrl(CF.luna, u.id)}"><b>${esc(u.nume)}${x.et ? `<small>${x.et}</small>` : ''}</b><span class="${x.fel === 'minus' ? 'cf-minus' : x.fel === 'gol' ? 'cf-stins' : ''}">${x.fel === 'minus' ? '−' : ''}${esc(x.val)}</span></a>`; };
  return `<article class="ac-card"><span class="ac-et">${t.fel === 'vandut' && v ? 'Vândut în magazine' : t.fel === 'gol' ? esc(F.nume) : t.et}</span><h2 class="ac-titlu cf-mare" tabindex="-1">${esc(t.val)}</h2>
    <p class="ac-text">${t.fel === 'vandut' && v ? `Fără TVA, până pe ${cfZi(v.pana_la)}.` : t.fel === 'gol' ? 'Luna nu are încă cifre întregi.' : t.fel === 'venituri' ? 'Rezultatul operațional: de stabilit.' : 'Rezultatul operațional al firmei.'}</p>${cfBara(p)}
    ${cfTabel(cfRanduri(F))}${cfNota(F.pl)}${cfLipsa(cfLipsuri(F.linii))}</article>
    ${cfGrup('Magazine', CF.unitati.filter(u => u.nivel === 'magazin').map(rand).join(''))}${cfGrup('Clienți și evenimente', CF.unitati.filter(u => u.nivel === 'b2b_evenimente').map(rand).join(''))}
    ${cfGrup('Producție, cost intern', CF.unitati.filter(u => u.nivel === 'productie').map(rand).join(''))}
    ${cfGrup('De văzut', CF.semnale.map(s => `<div class="ac-rand rc-f"><b>${esc(s.unitate)}<small>${esc(s.mesaj)}</small></b><span>${esc(cfZi(s.zi))}</span></div>`).join(''))}`;
}
const cfBara = p => p && p.progres !== null ? `<div class="ac-prog cf-prog" role="img" aria-label="${cfProc(p.progres)} din ținta de până azi"><i style="width:${Math.max(0, Math.min(100, p.progres))}%"></i></div><p class="ac-text">${cfProc(p.progres)} din ținta de până azi${p.necesar !== null && p.zile ? `. De acum, ${cfLei(p.necesar)} pe zi` : ''}.</p>` : '';
function cfUnitate(u) {
  const t = cfTitlu(u), p = cfPrag(u), r = cfRoi(u), b = p ? [{ ce: p.minim ? 'Prag minim pe zi' : 'Prag pe zi', val: cfLei(p.zi), gol: p.zi === null, total: true }, ...(p.bon !== null ? [{ ce: 'Bonul mediu', val: cfLei(p.bon, 2) }] : []), ...(p.bonuri !== null ? [{ ce: 'Bonuri de făcut pe zi', val: String(p.bonuri) }] : [])] : [];
  return `<article class="ac-card"><span class="ac-et">${esc(u.nume)}${t.et ? ' · ' + t.et : ''}</span><h2 class="ac-titlu cf-mare" tabindex="-1">${esc(t.val)}</h2>
    ${t.fel === 'vandut' && u.vandut ? `<p class="ac-text">Fără TVA, până pe ${cfZi(u.vandut.pana_la)}.</p>` : t.fel === 'gol' ? '<p class="ac-text">Luna nu are încă cifre întregi.</p>' : ''}${cfBara(p)}${cfTabel(cfRanduri(u))}${cfNota(u.pl)}${cfLipsa(cfLipsuri(u.linii))}</article>
    ${b.length && u.nivel !== 'productie' ? `<h2 class="ac-et vt-t">Pragul de rentabilitate</h2><article class="ac-card cf-card2">${cfTabel(b)}${p.zi === null ? `<p class="cf-nota">Pragul apare când sunt toate costurile locației.</p>` : p.estimat ? '<p class="cf-nota">Utilitățile sunt estimate din ultimele trei luni.</p>' : ''}</article>` : ''}
    ${r ? `<h2 class="ac-et vt-t">Investiția</h2><article class="ac-card cf-card2">${cfTabel([{ ce: 'Recuperat', val: cfProc(r.recuperat) }, { ce: 'Mai durează', val: r.nu ? 'nu se recuperează în ritmul de acum' : r.luni === null ? 'de stabilit' : r.luni.toLocaleString('ro-RO') + ' luni', rosu: r.nu }])}</article>` : ''}
    <a class="ac-btn2" href="${cfUrl(CF.luna)}">Înapoi la firmă</a>`;
}
// ----- Contabila: ce are de reparat, fără nicio valoare de P&L -----
function cfContabila() {
  const G = cfPeUnitati(CF.linii), zi = z => cfZi(z), per = b => b.de_la === b.pana_la ? zi(b.de_la) : `${zi(b.de_la)} – ${zi(b.pana_la)}`;
  return `<article class="ac-card"><span class="ac-et">De corectat</span><h2 class="ac-titlu" tabindex="-1">${esc(cfDeRezolvat(CF))}</h2>${(CF.bonuri || []).length ? '<p class="ac-text">Repară în programul din care vine fișierul, apoi exportă din nou. Bonul se închide singur.</p>' : ''}</article>
    ${(CF.bonuri || []).map(b => `<article class="ac-card cf-card2 cf-bon"><h3>${esc(b.sablon)} · ${esc(b.unitate)}</h3><p class="cf-nota">${esc(per(b))} · ${esc(b.fisier)}</p><ol>${b.randuri.map(r => `<li>${esc(r)}</li>`).join('')}</ol>${b.inca ? `<p class="cf-nota">După acestea, ${b.inca === 1 ? 'mai este o problemă' : `mai sunt ${b.inca} probleme`}.</p>` : ''}</article>`).join('')}
    ${G.length ? `<h2 class="ac-et vt-t">Linii fără sursă clară</h2><div class="ac-card cf-card2">${G.map(g => cfLipsa(g.linii, esc(g.nume))).join('')}</div>` : ''}`;
}
// ----- Șeful de laborator: rebutul zilei, transferurile deschise, stocul critic; în cantități, fără lei -----
const cfRandN = r => `<div class="cf-rand ${r.gol ? 'cf-gol' : ''} ${r.rosu ? 'cf-rosu' : ''}"><span>${esc(r.ce)}${r.nota ? `<small>${esc(r.nota)}</small>` : ''}</span><b>${esc(r.val)}</b></div>`;
function cfLaborator() {
  const T = CF.transferuri, bloc = (t, R, gol) => `<h3 class="ac-et">${t}</h3>${R && R.length ? `<div class="cf-tabel">${R.map(cfRandN).join('')}</div>` : `<p class="cf-nota">${gol}</p>`}`;
  return CF.laboratoare.map(l => `<article class="ac-card cf-lab"><h2 class="ac-titlu" tabindex="-1">${esc(l.nume)}</h2>
    ${bloc('Rebut azi', (l.rebut || []).map(r => ({ ce: r.ce, val: cfCant(r.cat, r.um) })), l.rebut ? 'Niciun rebut azi.' : 'De stabilit: rebutul de azi nu a ajuns încă aici.')}
    ${bloc('Stoc critic', cfCritic(l.critic), 'De stabilit: lista ingredientelor critice nu este făcută.')}</article>`).join('') + `<article class="ac-card cf-lab">${bloc('Trimis și neconfirmat', (T || []).map(t => ({ ce: t.catre, nota: cfZi(t.zi), val: cfNumar(t.produse, 'un produs', 'produse') })), T ? 'Tot ce a plecat a fost primit.' : 'De stabilit: apare după ce pornesc comenzile în platformă.')}</article>`;
}
document.addEventListener('click', e => { if (e.target.closest('[data-cf=reia]')) cfIncarca(); });
document.addEventListener('change', e => { if (e.target.id === 'cfAlege') location.hash = cfUrl(e.target.value, document.getElementById('cfCorp').dataset.u); });
