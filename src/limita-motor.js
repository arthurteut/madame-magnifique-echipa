// ---------- Ora-limită B2B pe secție: cuvintele (funcții pure: node tools/banc/test_limita.js) ----------
// Ora o ține baza (0098). Fără o oră aprobată secția e „de stabilit”, iar comenzile merg ca înainte.
const lmCand = (zile, ora) => `${+zile === 0 ? 'în ziua livrării' : +zile === 1 ? 'cu o zi înainte' : `cu ${zile} zile înainte`}, la ${ora}`;
const lmText = x => [x.ora ? lmCand(x.zile, x.ora) : 'de stabilit', x.propunere ? `la aprobat: ${lmCand(x.propunere.zile, x.propunere.ora)}` : ''].filter(Boolean).join(' · ');
const lmZi = (zi, n) => { const d = new Date(zi + 'T12:00:00Z'); d.setUTCDate(d.getUTCDate() - n); return d.toISOString().slice(0, 10); };
// Formularul comenzii: ce secții sunt deja închise pentru ziua aleasă și, dacă niciuna, până când se mai poate schimba. null = nicio secție din comandă nu are oră proprie.
function lmForm(limite, sectii, zi, comuna, acum, mom) {
  const L = [...new Set(sectii)].map(s => (limite || []).find(x => x.sectie === s) || { sectie: s, nume: s, ora: null }); if (!zi || !L.some(x => x.ora)) return null;
  const T = L.map(x => { const z = lmZi(zi, x.ora ? +x.zile : 1), ora = x.ora || comuna; return { nume: x.nume, zi: z, ora, la: mom(z, ora) }; }), inchise = T.filter(t => acum >= t.la);
  return { inchise: inchise.map(t => t.nume), pana: inchise.length ? null : T.reduce((a, b) => b.la < a.la ? b : a) };
}
if (typeof module !== 'undefined') module.exports = { lmCand, lmText, lmForm };
