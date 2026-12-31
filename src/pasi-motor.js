// ---------- Un singur pas odată: ce pas urmează la rebut și la cererea către depozit (funcții pure: node tools/banc/test_pasi.js) ----------
// Ce a ales omul stă în v. Lista pașilor se face din nou după fiecare răspuns: unitatea se întreabă numai la un produs necunoscut, termenul numai la o cerere de acum.
const PS_MOTIV = [['expirat', 'Expirat'], ['stricat', 'Stricat'], ['mucegai', 'Mucegai'], ['ars', 'Ars'], ['necopt', 'Necopt'], ['căzut', 'Căzut'], ['rupt', 'Rupt'], ['degustare', 'Degustare'], ['altul', 'Altul']];
const psPasi = (flux, v, ctx = {}) => flux === 'limita' ? [...(ctx.locuri > 1 ? ['loc'] : []), 'zile', 'ora'] : [...(ctx.locuri > 1 ? ['loc'] : []), ...(flux === 'necesar' ? ['fel'] : []), 'produs', ...(v.nume && !v.stiut ? ['unitate'] : []), 'cantitate',
  ...(flux === 'rebut' ? ['motiv', ...(v.motiv === 'altul' ? ['altul'] : [])] : [...(v.fel === 'lunar' ? [] : ['termen', ...(v.termen === 'alta' ? ['data'] : [])]), 'trimite'])];
// Ce lipsește la un pas, în cuvinte; '' = se poate merge mai departe.
function psLipsa(pas, v, ctx = {}) {
  if (pas === 'loc') return v.loc ? '' : 'Alege locul.';
  if (pas === 'zile') return v.zile ? '' : 'Alege ziua.';
  if (pas === 'ora') return /^([01]\d|2[0-3]):[0-5]\d$/.test(v.ora || '') ? '' : 'Scrie ora.';
  if (pas === 'fel') return v.fel ? '' : 'Alege pentru când.';
  if (pas === 'produs') return String(v.nume || '').trim().length >= 2 ? '' : 'Alege produsul.';
  if (pas === 'unitate') return v.unitate ? '' : 'Alege unitatea.';
  if (pas === 'cantitate') return !(v.cantitate > 0) ? 'Scrie cât.' : v.cantitate > 9999 ? 'Numărul este prea mare. Verifică-l.' : v.unitate === 'buc' && v.cantitate % 1 ? 'Bucățile se scriu întregi.' : '';
  if (pas === 'motiv') return v.motiv ? '' : 'Alege motivul.';
  if (pas === 'altul') return String(v.altul || '').trim().length >= 3 ? '' : 'Scrie motivul.';
  if (pas === 'termen') return v.termen ? '' : 'Alege până când.';
  if (pas === 'data') return !v.data ? 'Alege ziua.' : v.data < ctx.azi ? 'Ziua a trecut. Alege alta.' : '';
  return '';
}
// Produsul schimbat ia cu el unitatea și cantitatea: 2 bucăți nu devin 2 kilograme.
const psAlege = (v, p) => v.nume === p.nume && (v.cod || null) === (p.cod || null) ? v : { ...v, nume: p.nume, cod: p.cod || null, unitate: p.unitate || '', stiut: !!p.unitate, cantitate: null };
const psCurat = t => String(t || '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[^a-z0-9]+/g, ' ').trim();
// Toate cuvintele scrise trebuie să fie în nume, în orice ordine; cele care încep la fel stau primele.
const psCauta = (t, L, n = 8) => { const w = psCurat(t).split(' ').filter(Boolean); if (!w.length) return []; const x = L.map(p => ({ p, c: psCurat(p.nume) })).filter(x => w.every(k => x.c.includes(k))); return [...x.filter(x => x.c.startsWith(w[0])), ...x.filter(x => !x.c.startsWith(w[0]))].slice(0, n).map(x => x.p); };
const psExact = (t, L) => L.find(p => psCurat(p.nume) === psCurat(t)) || null;
const psNr = (n, u) => String(Math.round(n * 1000) / 1000).replace('.', ',') + ' ' + u;
const psRebutText = v => v.motiv === 'degustare' ? `Pus la degustare: ${psNr(v.cantitate, v.unitate)} ${v.nume}.` : `Am scos de la vânzare: ${psNr(v.cantitate, v.unitate)} ${v.nume}. Motivul: ${v.motiv === 'altul' ? String(v.altul).trim() : v.motiv}.`;
const psRebut = (v, loc) => ({ fel: 'neconform', space_id: loc, catre: null, rol: null, urgent: false, motiv: v.motiv === 'altul' ? '' : v.motiv, linii: [{ id: null, cod: v.cod || null, nume: v.nume, unitate: v.unitate, cantitate: v.cantitate }], text: psRebutText(v), propus: 'neconform', cuvinte: [] });
// „azi” se citește la trimitere: o cerere începută aseară nu pleacă cu ziua de ieri.
const psCerere = (v, azi, maine) => ({ nume: String(v.nume).trim(), cantitate: v.cantitate, unitate: v.unitate, pana_la: v.fel === 'lunar' ? null : v.termen === 'maine' ? maine : v.termen === 'alta' ? v.data : azi, urgent: v.fel !== 'lunar' && v.termen === 'urgent' });
if (typeof module !== 'undefined') module.exports = { PS_MOTIV, psPasi, psLipsa, psAlege, psCauta, psExact, psNr, psRebut, psCerere };
