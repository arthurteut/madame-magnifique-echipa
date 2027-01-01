// ---------- Șoferii: ce vine acum, ce lipsește ca să plece marfa și coada fără semnal ----------
// Funcții pure, fără pagină și fără rețea: node tools/banc/test_log.js. Ce e al cui și ce e gata hotărăște baza (log_ecran, migrarea 0075).
const lgCopie = x => JSON.parse(JSON.stringify(x));
const lgOra = s => { const m = String(s || '').match(/(\d{1,2})[:.](\d{2})/); return m && +m[1] < 24 && +m[2] < 60 ? m[1].padStart(2, '0') + ':' + m[2] : ''; };
const lgBon = s => String(s || '').replace(/[\s.]/g, ''), lgBonBun = s => /^\d{3,20}$/.test(lgBon(s));
const lgLivrari = d => [...d.pe_drum, ...d.de_ridicat.flatMap(g => g.livrari), ...d.gata];

// Ce s-a apăsat și încă nu a ajuns la bază se vede ca făcut. Lista citită din bază rămâne neatinsă.
function lgAplica(d0, coada) {
  const d = lgCopie(d0), scoate = id => { for (const k of ['pe_drum', 'gata']) { const i = d[k].findIndex(l => l.id === id); if (i >= 0) return d[k].splice(i, 1)[0]; } for (const g of d.de_ridicat) { const i = g.livrari.findIndex(l => l.id === id); if (i >= 0) return { ...g.livrari.splice(i, 1)[0], de: g.de }; } return null; };
  for (const a of coada || []) {
    if (a.fel === 'ridic') for (const id of a.livrari) { const l = scoate(id), b = (a.bonuri || []).find(x => x.livrare === id); if (l) d[l.stare === 'livrat' ? 'gata' : 'pe_drum'].push({ ...l, al_meu: true, stare: l.stare === 'livrat' ? 'livrat' : 'pe_drum', bonuri: b ? [...l.bonuri, b.numar] : l.bonuri }); }
    if (a.fel === 'predau' || a.fel === 'problema') { const l = scoate(a.livrare); if (l) d.gata.unshift({ ...l, stare: a.fel === 'predau' ? 'livrat' : 'problema', problema: a.text || '', facut_la: a.la, primit: false }); }
    if (a.fel === 'reiau') { const l = scoate(a.livrare); if (l) { let g = d.de_ridicat.find(x => x.de === l.de); if (!g) d.de_ridicat.push(g = { de_id: a.de_id || null, de: l.de, livrari: [] }); g.livrari.push({ ...l, stare: 'de_facut', problema: '' }); } }
    if (a.fel === 'cumpar') d.cumparaturi = (d.cumparaturi || []).flatMap(l => { const x = a.linii.find(y => y.linie === l.linie); return !x ? [l] : x.cantitate ? [{ ...l, stare: 'cumparat', cantitate: x.cantitate }] : []; });
    if (a.fel === 'masina') d.masina_semne.push({ fel: a.p.ce, nu_pot_pleca: !!a.p.nu_pot_pleca, text: a.p.text || '', la: a.la });
  }
  d.de_ridicat = d.de_ridicat.filter(g => g.livrari.length);
  return d;
}
// Pașii: întâi ce e în mașină, după oră, apoi ce e de ridicat, apoi cumpărăturile, la urmă drumurile fără marfă. Un magazin de cumpărături sau un loc de ridicare este un singur pas, oricâte opriri pleacă de acolo.
function lgPasi(d) {
  const opriri = d.pe_drum.map(l => ({ id: 'p' + l.id, fel: l.fel === 'sarcina' ? 'sarcina' : l.fel === 'comanda' ? 'client' : 'magazin', l, ora: lgOra(l.ora), titlu: l.fel === 'sarcina' ? l.catre : 'La ' + l.catre })).sort((a, b) => (a.ora || '99') < (b.ora || '99') ? -1 : (a.ora || '99') > (b.ora || '99') ? 1 : 0);
  const mag = [...new Set((d.cumparaturi || []).filter(l => l.stare === 'alocat').map(l => l.de_unde || ''))].map(m => ({ id: 'c' + m, fel: 'cumpar', linii: d.cumparaturi.filter(l => l.stare === 'alocat' && (l.de_unde || '') === m), ora: '', titlu: m ? 'De cumpărat de la ' + m : 'De cumpărat' }));
  return [...opriri.filter(p => p.fel !== 'sarcina'), ...d.de_ridicat.map(g => ({ id: 'r' + (g.de_id || '?'), fel: 'ridic', g, ora: g.livrari.map(l => lgOra(l.ora)).filter(Boolean).sort()[0] || '', titlu: g.de ? 'De ridicat de la ' + g.de : 'De ridicat' })), ...mag, ...opriri.filter(p => p.fel === 'sarcina')];
}
const lgCurent = (P, ales) => P.find(p => p.id === ales) || P[0] || null;
// Ce lipsește la ridicare; gol = poate pleca. „Niciun produs nu pleacă fără bon de transfer.”
function lgLipsaRidic(g, alese, numere, loc) {
  if (!alese.length) return 'Alege ce iei.';
  if (!g.de_id && !loc) return 'Alege de unde iei marfa.';
  const vazute = new Set();
  for (const l of g.livrari.filter(x => alese.includes(x.id) && !x.bonuri.length)) {
    if (!lgBon(numere[l.id])) return `Scrie numărul bonului pentru ${l.catre}. Fără bon nu pleacă nimic.`;
    if (!lgBonBun(numere[l.id])) return `Bonul pentru ${l.catre} are numai cifre, cel puțin trei.`;
    if (vazute.has(lgBon(numere[l.id]))) return 'Același număr de bon apare de două ori.'; vazute.add(lgBon(numere[l.id]));
  }
  return '';
}
// Pașii foilor șoferului: numai ce lipsește, câte un lucru pe ecran.
const lgRidicPasi = (g, alese) => [...(g.de_id ? [] : ['loc']), ...g.livrari.filter(l => alese.includes(l.id) && !l.bonuri.length).map(l => 'b-' + l.id)];
const lgNumere = v => Object.fromEntries(Object.entries(v.q).filter(([k]) => k.startsWith('b-')).map(([k, x]) => [k.slice(2), x]));
function lgRidicLipsa(pas, v, g, alese) {
  if (pas === 'loc') return v.loc ? '' : 'Alege de unde iei marfa.'; const A = lgRidicPasi(g, alese), pana = A.slice(0, A.indexOf(pas) + 1).map(x => +x.slice(2));
  return lgLipsaRidic({ de_id: '-', livrari: g.livrari.filter(l => pana.includes(l.id)) }, pana, lgNumere(v));
}
const lgClientPasi = v => ['cine', v.fara ? 'fara' : 'poza'], lgClientLipsa = (pas, v, poza) => lgLipsaClient({ primit_de: pas === 'cine' ? v.primit_de : 'xx', poza: pas === 'cine' || !v.fara && poza, fara: v.fara, fara_poza: v.fara_poza });
const lgDifPasi = (v, cuPoza) => ['fel', 'produs', 'cat', ...(v.fel === 'rebut' ? ['motiv'] : []), ...(cuPoza ? ['poza'] : [])];
const lgDifLipsa = (pas, v, poza) => pas === 'poza' ? (poza || v.fara ? '' : 'Fă o poză sau apasă „Fără poză”.') : lgLipsaDif({ fel: 'rebut', produs: 'x', cantitate: 1, motiv: 'x', ...(pas === 'cat' ? { cantitate: v.cantitate } : { [pas]: v[pas] }) });
const lgMasinaPasi = (v, n) => [...(n > 1 ? ['masina'] : []), 'ce', 'stop', 'text', ...(v.ce === 'problema' ? ['poza'] : [])];
const lgMasinaLipsa = (pas, v, poza) => ({ masina: () => v.masina ? '' : 'Alege mașina.', ce: () => v.ce ? '' : 'Alege ce are mașina.', stop: () => v.stop ? '' : 'Alege dacă poți pleca.', text: () => v.text || v.nimic ? '' : 'Scrie pe scurt sau apasă „Nimic de adăugat”.', poza: () => poza || v.fara ? '' : 'Fă o poză sau apasă „Fără poză”.' })[pas]();
const lgBonuri = (g, alese, numere) => g.livrari.filter(l => alese.includes(l.id) && !l.bonuri.length).map(l => ({ livrare: l.id, numar: lgBon(numere[l.id]) }));
// Se trimite numai ce a bifat omul; restul rămâne pe listă până îl găsește sau spune că nu este.
const lgLipsaCumpar = linii => !linii.length ? 'Bifează ce ai cumpărat.' : (l => l ? `Scrie cât ai cumpărat: ${l.nume}.` : '')(linii.find(l => !(l.cantitate > 0)));
const lgLipsaClient = v => String(v.primit_de || '').trim().length < 2 ? 'Scrie cine a primit marfa.' : !v.poza && !v.fara ? 'Fă o poză sau apasă „Nu pot face poză”.' : !v.poza && String(v.fara_poza || '').trim().length < 3 ? 'Scrie de ce nu se poate face poza.' : '';
const lgLipsaDif = v => !v.fel ? 'Alege ce s-a întâmplat.' : !v.produs ? 'Alege produsul.' : !(v.cantitate > 0) ? 'Scrie cât.' : v.fel === 'rebut' && !v.motiv ? 'Alege motivul.' : '';
// Ce atinge o apăsare; după un refuz, apăsările următoare pentru aceeași oprire nu mai au rost.
const lgAtinge = a => a.livrari || (a.livrare ? [a.livrare] : []);
const LG_MUTA = ['ridic', 'predau', 'problema', 'reiau'];
function lgDupaRefuz(coada, a) { const ale = LG_MUTA.includes(a.fel) ? lgAtinge(a) : []; return coada.filter(x => x !== a && !(LG_MUTA.includes(x.fel) && lgAtinge(x).some(i => ale.includes(i)))); }
// Fără semnal se încearcă din nou; un refuz al bazei se arată omului.
const lgSemnal = e => /fetch|network|timeout|load failed|gateway|jwt expired/i.test((e && e.message) || '') || [502, 503, 504, 429].includes(e && +e.status);
const lgStareGata = l => l.stare === 'problema' ? 'nepredat: ' + l.problema : l.fel === 'comanda' || l.fel === 'sarcina' ? 'gata' : l.primit ? 'magazinul a confirmat' : 'magazinul nu a confirmat încă';
const lgUnit = u => ['kg', 'l'].includes(u) ? u : 'buc';
const lgDifText = d => `${({ lipsa: 'Lipsă', in_plus: 'În plus', rebut: 'Rebut' })[d.fel]}: ${String(d.cantitate).replace('.', ',')} ${d.unitate} ${d.produs}${d.motiv ? ' (' + d.motiv + ')' : ''}`;
if (typeof module !== 'undefined') module.exports = { lgOra, lgBon, lgRidicPasi, lgRidicLipsa, lgNumere, lgClientPasi, lgClientLipsa, lgDifPasi, lgDifLipsa, lgMasinaPasi, lgMasinaLipsa, lgAplica, lgPasi, lgCurent, lgLipsaRidic, lgBonuri, lgLipsaCumpar, lgLipsaClient, lgLipsaDif, lgDupaRefuz, lgSemnal, lgStareGata, lgLivrari, lgDifText, lgUnit };
