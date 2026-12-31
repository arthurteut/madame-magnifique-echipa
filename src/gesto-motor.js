// ---------- „Cifre” din Gesto, partea fără pagină (probe: node tools/banc/test_gesto.js) ----------
// Baza dă sumele (cifre_gesto, migrarea 0085). Aici se aleg numai cuvintele și intervalele. Ce lipsește nu devine zero.
const gsMag = (cu, din) => cu < din ? `${cu} din ${din} magazine` : '';
// Ce scrie sub o zi: închis, necitit, din câte magazine. {gol} = nu există sumă de arătat.
function gsStare(z, azi) {
  if (!z || z.stare === 'lipsa') return { gol: true, text: azi ? 'Nu știm încă. Gesto nu a fost citit azi.' : 'Nu știm. Ziua nu a venit din Gesto.' };
  if (z.stare === 'inchis') return { gol: true, inchis: true, text: 'Închis' };
  return { gol: false, text: gsMag(z.cu, z.deschise) };
}
// Cele mai bune trei ore, lipite în intervale: [[10, 12], [15, 16]].
function gsIntervale(ore) {
  const top = [...(ore || [])].filter(x => x.lei > 0).sort((a, b) => b.lei - a.lei || a.h - b.h).slice(0, 3).map(x => x.h).sort((a, b) => a - b), r = [];
  for (const h of top) { const u = r[r.length - 1]; if (u && u[1] === h) u[1] = h + 1; else r.push([h, h + 1]); }
  return r;
}
const gsSpune = L => { const t = L.map(([a, b]) => `între ${a} și ${b}`); return t.length < 2 ? t.join('') : t.slice(0, -1).join(', ') + ' și ' + t[t.length - 1]; };
// Orele fără nicio vânzare din mijlocul zilei se văd ca bară goală; marginile zilei nu se întind.
function gsOre(ore) {
  const L = ore || []; if (!L.length) return [];
  const a = Math.min(...L.map(x => x.h)), b = Math.max(...L.map(x => x.h)), max = Math.max(...L.map(x => +x.lei), 1);
  return Array.from({ length: b - a + 1 }, (_, k) => { const x = L.find(y => y.h === a + k) || { h: a + k, lei: 0, bonuri: 0 }; return { ...x, pct: Math.max(0, Math.round(x.lei / max * 100)) }; });
}
function gsZile(zile) {   // cele 7 zile încheiate, de la cea mai veche
  const L = (zile || []).slice(1).reverse(), max = Math.max(...L.map(z => +z.lei || 0), 1);
  return L.map(z => ({ ...z, pct: z.lei == null ? null : Math.max(0, Math.round(z.lei / max * 100)) }));
}
if (typeof module !== 'undefined') module.exports = { gsMag, gsStare, gsIntervale, gsSpune, gsOre, gsZile };
