// ---------- Ecranul responsabilului de locație: ordinea, grupele și cuvintele ----------
// Funcții pure, fără pagină: node tools/banc/test_rl.js. Ce e gata, de azi sau în urmă hotărăște baza (rl_ecran, migrarea 0074); aici numai se aranjează.
const RL_ZILE = ['', 'luni', 'marți', 'miercuri', 'joi', 'vineri', 'sâmbătă', 'duminică'], RL_COMENZI = ['comanda_prajituri', 'comanda_biscuiti', 'comanda_paine'], RL_PROGRAM = ['program', 'program_artizan'];
const rlZi = z => new Intl.DateTimeFormat('ro-RO', { weekday: 'long', day: 'numeric', month: 'long', timeZone: 'UTC' }).format(new Date(z + 'T12:00:00Z'));
const rlDeAzi = t => t.stare === 'azi' || t.stare === 'intarziata', rlOri = t => t.tinta_max > t.tinta ? `${t.tinta}-${t.tinta_max} ori` : t.tinta > 1 ? `${t.tinta} ori` : 'o dată';
// Ordinea zilei: vitrina când îi vine ora, apoi ce e în urmă, ce a sunat, ce nu are oră și la urmă ce vine mai târziu.
const rlRang = t => t.suna && t.dovada && t.de_la ? 0 : t.stare === 'intarziata' ? 1 : t.suna ? 2 : !t.ora ? 3 : 4;
function rlAziLista(d) {
  const L = (d.tab_azi || []).filter(rlDeAzi).map((t, i) => [t, i]).sort(([a, i], [b, j]) => rlRang(a) - rlRang(b) || (a.ora || '').localeCompare(b.ora || '') || i - j).map(x => x[0]);
  const acum = L[0] && rlRang(L[0]) < 4 ? L[0] : null;
  return { acum, alarma: !!acum && rlRang(acum) === 0, apoi: acum ? L.slice(1) : L, facute: (d.tab_azi || []).filter(t => !rlDeAzi(t)) };
}
// Când se face, pe scurt.
function rlCand(t, azi) {
  const pus = (t.date || []).find(x => x.zi >= azi), zile = (t.plan && t.plan.zile) || [];
  if (pus) return `${pus.zi === azi ? 'azi' : rlZi(pus.zi)}${pus.ora ? ', ' + pus.ora : ''}`;
  if (t.ritm === 'zilnic') return t.ora ? `la ${t.ora}` : 'în fiecare zi';
  if (t.ritm === 'la_nevoie') return 'când se schimbă ceva';
  if (t.termen) return rlZi(t.termen);
  if (t.ritm === 'lunar') return 'o dată pe lună';
  if (zile.length) return zile.map(z => RL_ZILE[z]).join(', ');
  return `${t.la_cerere ? 'după cerere, ' : ''}${rlOri(t)} pe săptămână`;
}
// Semnul din dreapta: numai starea din bază. „După cerere” nu are restanță.
function rlSemn(t) {
  if (t.stare === 'gata') return ['gata', 'gata']; if (t.stare === 'intarziata') return ['în urmă', 'rau']; if (t.stare === 'azi') return ['azi', 'azi'];
  if (t.ritm === 'la_nevoie') return t.bifat_azi ? ['gata', 'gata'] : ['', '']; if (t.ritm === 'saptamanal' && t.tinta > 1) return [`${Math.min(t.facute, t.tinta)} din ${t.tinta}`, ''];
  return ['', ''];
}
const rlDovada = t => !t.dovada || typeof t.dovada !== 'object' ? null : { text: t.dovada.text, stare: t.dovada.stare, lista: (t.dovada.lista || []).map(x => 'ce' in x ? { ce: x.ce, val: `${String(x.cat).replace('.', ',')} ${x.um}`, rau: x.cat <= 0 } : { ce: `${x.numar || 'fără număr'}${x.catre ? ', ' + x.catre : ''}`, val: x.linii === 1 ? '1 produs' : `${x.linii} produse` }) };
function rlSaptamana(d) {
  const L = d.tab_saptamana || [], comanda = t => RL_COMENZI.includes(t.fel) || t.ritm === 'la_nevoie' && t.unde === '#/comenzi', program = t => RL_PROGRAM.includes(t.fel);
  return [['Comenzi, seara', L.filter(comanda)], ['Verificări', L.filter(t => !comanda(t) && !program(t))], ['Programul de săptămâna viitoare', L.filter(program)]].filter(g => g[1].length);
}
// Ce se poate apăsa: Done, legătura (bifa vine singură) sau nimic, cu motivul.
function rlApasa(t, acum) {
  if (t.auto) return { fel: 'leg', text: 'Deschide' };
  if (t.bifat_azi) return { fel: 'facut' };
  if (t.stare === 'gata' && t.ritm !== 'saptamanal') return { fel: 'facut' };
  if (t.de_la && acum < t.de_la) return { fel: 'nu', text: `Se verifică de la ${t.de_la}.` };
  return { fel: 'done' };
}
if (typeof module !== 'undefined') module.exports = { rlZi, rlRang, rlAziLista, rlCand, rlSemn, rlDovada, rlSaptamana, rlApasa };
