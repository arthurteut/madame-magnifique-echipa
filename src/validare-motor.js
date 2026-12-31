// ---------- Validarea datelor: partea fără pagină (probe: node tools/banc/test_validare.js) ----------
// Baza hotărăște ce trece (horeca.verif_*, migrarea 0095); aici numai se aleg cuvintele și ordinea. Nicio cifră nu se calculează.
const VL_LUNI = ['ian', 'feb', 'mar', 'apr', 'mai', 'iun', 'iul', 'aug', 'sep', 'oct', 'nov', 'dec'];
const vlZi = z => `${+z.slice(8, 10)} ${VL_LUNI[+z.slice(5, 7) - 1]}`;
const vlPerioada = b => !b.de_la ? '' : !b.pana_la || b.pana_la === b.de_la ? vlZi(b.de_la) : `${vlZi(b.de_la)} – ${vlZi(b.pana_la)}`;
const vlRand = r => typeof r === 'string' ? r : (r && (r.text || r.ce)) || '';
// Ce poate face omul cu un bon: Done numai contabilitatea; „Diferența rămâne” nu există la fișiere și la plata din casă fără poză.
function vlBon(b, d, acum) {
  const ec = d.drept === 'EC', t = b.termen && b.termen !== 'de_stabilit' ? Date.parse(b.termen) : NaN;
  return { id: b.id, titlu: [b.ce, b.unitate].filter(Boolean).join(', '), cand: vlPerioada(b), randuri: (b.randuri || []).map(vlRand).filter(Boolean).slice(0, 3), brut: b.randuri,
    inca: b.inca ? (b.inca === 1 ? 'Mai este unul după acestea.' : `Mai sunt ${b.inca} după acestea.`) : '', tarziu: t <= acum, semnalat: !!b.semnalat_la, nota: b.nota || '',
    done: ec, ramane: ec && b.din_validare && b.fel !== 'plata_casa' };
}
// Întâi ce a depășit termenul, apoi ce așteaptă o corectură, la urmă ce a fost deja semnalat.
const vlBonuri = (d, acum) => (d.bonuri || []).map((b, i) => [vlBon(b, d, acum), i]).sort(([a, i], [b, j]) => (b.tarziu - a.tarziu) || (a.semnalat - b.semnalat) || i - j).map(x => x[0]);
const vlStabilit = d => (d.de_stabilit || []).map(x => ({ titlu: x.ce, text: `${x.motiv} · ${x.n === 1 ? 'o înregistrare' : `${x.n} înregistrări`}` }));
const vlSurse = d => (d.surse || []).map(s => ({ titlu: s.ce, semn: s.stare === 'merge' ? 'gata' : s.stare === 'eroare' ? 'inceput' : 'gol', text: s.stare === 'merge' ? `până pe ${vlZi(s.pana_la)}` : s.text, rau: s.stare === 'eroare' }));
// „Nimic de corectat” se spune numai când verificarea a rulat; altfel nu se știe.
const vlGol = d => !d.citit_la ? 'Verificarea nu a pornit încă' : (d.surse || []).some(s => s.stare === 'eroare') ? 'O verificare nu a mers' : 'Nimic de corectat';
const vlRest = d => (d.surse || []).filter(s => s.stare === 'lipseste').length;
if (typeof module !== 'undefined') module.exports = { vlZi, vlPerioada, vlBon, vlBonuri, vlStabilit, vlSurse, vlGol, vlRest };
