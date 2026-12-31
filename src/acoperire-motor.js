// ---------- Câți oameni pe oră: ce spune ecranul ----------
// Funcții pure: node tools/banc/test_acoperire.js. Baza numără (acoperire, migrarea 0033): câți sunt puși în orar la ora aceea și câți trebuie,
// după intervalele scrise de șefi. Fără interval scris, „câți trebuie” este de stabilit; pragul nu se ghicește.
// Orele care contează: programul locației, orele cu ture și orele cu necesar scris. „nimeni” = deschis, fără niciun om în orar.
function acpOre(ore, deschide, inchide) {
  const min = s => { const [a, b] = s.split(':'); return +a * 60 + +b; }, areTure = ore.some(o => o.pusi);
  const R = ore.map(o => { const deschis = !!(deschide && inchide) && min(deschide) < (o.h + 1) * 60 && min(inchide) > o.h * 60, trebuie = o.necesar || null;
    return { h: o.h, sunt: o.pusi, trebuie, deschis, lipsa: trebuie ? Math.max(0, trebuie - o.pusi) : 0, nimeni: !trebuie && deschis && areTure && !o.pusi }; });
  const bun = r => r.sunt || r.trebuie || r.deschis, a = R.findIndex(bun); return a < 0 ? [] : R.slice(a, R.length - [...R].reverse().findIndex(bun));
}
// Orele descoperite, legate în intervale: 8, 9 cu un om lipsă = „între 8 și 10”.
function acpGoluri(R) {
  const G = [];
  for (const r of R) { if (!r.lipsa && !r.nimeni) continue; const u = G[G.length - 1];
    if (u && u.pana === r.h && u.lipsa === r.lipsa && u.nimeni === r.nimeni) u.pana++; else G.push({ de: r.h, pana: r.h + 1, lipsa: r.lipsa, nimeni: r.nimeni }); }
  return G;
}
// Răspunsul de sus. stare: rau (roșu), bine, nestiut.
function acpRaspuns(R) {
  if (!R.some(r => r.sunt)) return { stare: R.some(r => r.trebuie) ? 'rau' : 'nestiut', text: ['Nicio tură pusă în ziua asta.'] };
  const G = acpGoluri(R), program = R.some(r => r.deschis), fara = R.some(r => !r.trebuie && (program ? r.deschis : r.sunt));
  if (G.length) return { stare: 'rau', text: G.map(g => `Între ${g.de} și ${g.pana} ${g.nimeni ? 'nu e nimeni în orar' : g.lipsa === 1 ? 'ai un om prea puțin' : `ai ${g.lipsa} oameni prea puțini`}.`) };
  if (!R.some(r => r.trebuie)) return { stare: 'nestiut', text: ['Nu știm dacă sunt destui oameni.'] };
  return fara ? { stare: 'bine', text: ['Ai destui oameni la orele la care e scris câți trebuie.'] } : { stare: 'bine', text: ['Ai destui oameni toată ziua.'] };
}
// Semnul zilei din bara de zile.
const acpSemn = R => !R.some(r => r.sunt) && !R.some(r => r.trebuie) ? '–' : { rau: '!', bine: '✓', nestiut: '?' }[acpRaspuns(R).stare];
if (typeof module !== 'undefined') module.exports = { acpOre, acpGoluri, acpRaspuns, acpSemn };
