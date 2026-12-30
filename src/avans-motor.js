// ---------- Avansul la comanda unui client din magazin ----------
// Funcții pure, probate cu node tools/banc/test_avans.js. Procentul vine din bază (cmd_zi.avans_pct); baza verifică din nou la salvare (cmd_avans_verifica).
const avBani = v => Math.round(v * 100);
const avMinim = (total, pct) => Math.ceil(avBani(total) * pct / 100 - 1e-6) / 100;
const avLei = v => v.toLocaleString('ro-RO', { minimumFractionDigits: 2, maximumFractionDigits: 2, useGrouping: 'always' }) + ' lei';
// Întoarce câmpul greșit și ce urmează, sau null. Fără procent din bază, regula nu este încă pornită.
function avGresit(total, avans, pct) {
  if (!pct) return null;
  if (!(total > 0)) return { camp: 'total', text: 'Scrie totalul spus clientului, în lei.' };
  const m = avMinim(total, pct), a = avans || 0;
  if (avBani(a) < avBani(m)) return { camp: 'avans', text: a ? `Avansul minim este ${avLei(m)}. Mai trebuie ${avLei(m - a)}.` : `Scrie avansul plătit: minim ${avLei(m)}.` };
  if (avBani(a) > avBani(total)) return { camp: 'avans', text: 'Avansul e mai mare decât totalul comenzii. Verifică sumele.' };
  return null;
}
if (typeof module !== 'undefined') module.exports = { avMinim, avGresit };
