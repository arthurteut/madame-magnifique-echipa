// ---------- Rezultatele: socoteala ecranului ----------
// Numai ce se arată. P&L-ul, pragurile și ROI-ul le calculează programele; aici nu se adună și nu se estimează nimic. Ce lipsește se spune, nu devine zero.
const cfNr = v => typeof v === 'number' && isFinite(v) ? v : null;
const cfLei = (v, z = 0) => cfNr(v) === null ? 'de stabilit' : v.toLocaleString('ro-RO', { minimumFractionDigits: z, maximumFractionDigits: z, useGrouping: 'always' }).replace('-', '−') + ' lei';
const cfProc = v => cfNr(v) === null ? 'de stabilit' : v.toLocaleString('ro-RO', { maximumFractionDigits: 1 }).replace('-', '−') + '%';
const cfLuna = l => new Intl.DateTimeFormat('ro-RO', { month: 'long', year: 'numeric', timeZone: 'UTC' }).format(new Date(l + 'T00:00:00Z'));
const cfZi = z => new Intl.DateTimeFormat('ro-RO', { day: 'numeric', month: 'long', timeZone: 'UTC' }).format(new Date(z + 'T00:00:00Z'));
const cfS = u => (u.pl || {}).scurt || {};
// Rezultatul operațional: la producție, ce rămâne din producția livrată intern.
const cfRezultat = u => cfNr(cfS(u).ebitda);
// Vânzările la zi ale firmei: numai când toate magazinele au cifre; altfel suma ar părea întreagă.
function cfVandut(d) { const M = d.unitati.filter(u => u.nivel === 'magazin'); return M.length && M.every(u => u.vandut) ? { lei: M.reduce((s, u) => s + u.vandut.lei, 0), pana_la: M.map(u => u.vandut.pana_la).sort()[0] } : null; }
// Titlul unui rând sau al unui card: rezultatul dacă se știe, altfel vânzările, altfel ce lipsește.
function cfTitlu(u, vandut = u.vandut) {
  const r = cfRezultat(u); if (r !== null) return { fel: r < 0 ? 'minus' : 'plus', et: r < 0 ? 'Pierdere' : 'Câștig', val: cfLei(Math.abs(r)) };
  if (vandut) return { fel: 'vandut', et: 'Vândut', val: cfLei(vandut.lei) };
  // Suma confirmată fără venitul întreg este parțială: la firmă ar arăta magazinele drept toată firma, la o unitate se numește ca atare.
  const s = cfS(u), intreg = cfNr(s.venituri_nete) !== null, v = u.nivel === 'productie' || (u.nivel === 'consolidat' && !intreg) ? null : cfNr(s.venituri_nete_confirmate);
  return v ? { fel: 'venituri', et: intreg ? 'Venituri' : 'Venituri confirmate', val: cfLei(v) } : { fel: 'gol', et: '', val: 'De stabilit' };
}
// Balanța nu separă cheltuielile centrale: fără nicio linie a lor, rândul nu apare, pentru că o listă goală nu înseamnă zero.
const cfRanduri = u => { const s = cfS(u); if (!u.pl) return []; return (u.nivel === 'productie'
  ? [['Producție livrată', s.valoare_productie_livrata], ['Materii prime', s.materii_prime], ['Rebuturi', s.rebuturi], ['Salarii', s.salarii_productie], ['Alte costuri', s.alte_costuri_directe], ['Rezultat', s.ebitda, 1]]
  : [['Venituri nete', s.venituri_nete], ['Costul mărfii', s.cogs], ['Munca', s.labor_cost], ['Cheltuieli', s.opex], ...(u.nivel === 'consolidat' && (u.linii || []).some(l => l.categorie === 'Cheltuieli centrale') ? [['Cheltuieli centrale', s.cheltuieli_centrale]] : []), ['Rezultat operațional', s.ebitda, 1]])
  .map(([ce, v, total]) => ({ ce, val: cfLei(v), gol: cfNr(v) === null, total: !!total })); };
// Pragul zilei: cel complet dacă există, altfel cel minim, spus ca atare.
function cfPrag(u) {
  const b = u.be; if (!b) return null; const p = b.breakeven || {}, t = b.tracking || {}, m = b.bon_mediu || {}, zi = cfNr(p.breakeven_complet_zilnic) ?? cfNr(p.breakeven_minim_zilnic);
  return { zi, minim: cfNr(p.breakeven_complet_zilnic) === null && zi !== null, estimat: p.status_breakeven === 'provizoriu_utilitati_estimate', bon: cfNr(m.valoare), bonuri: cfNr(p.bonuri_necesare_zi), progres: cfNr(t.progres_pct), necesar: cfNr(t.necesar_zilnic_ajustat), zile: cfNr(t.zile_ramase) };
}
function cfRoi(u) { const r = (u.be || {}).roi; return r && r.investitii ? { nu: r.status === 'nu_se_amortizeaza_la_ritmul_curent', luni: cfNr(r.luni_ramase_amortizare), recuperat: cfNr(r.procent_recuperat) } : null; }
// Ce lipsește, pe înțeles; aceeași linie apare o dată.
const CF_STARE = { de_stabilit: 'de stabilit', lipsa_sursa: 'nu are sursă', discrepanta_analitica: 'nu se leagă' };
const cfLipsuri = L => { const v = new Set(); return (L || []).filter(l => l.stare !== 'ok' && !v.has(l.ce + l.stare + l.comentariu) && v.add(l.ce + l.stare + l.comentariu)).map(l => ({ ce: l.ce, stare: CF_STARE[l.stare] || 'de lămurit', suma: cfNr(l.suma), text: l.comentariu || '' })); };
const cfPeUnitati = L => { const G = []; for (const l of L || []) { let g = G.find(x => x.nume === l.unitate); if (!g) G.push(g = { nume: l.unitate, linii: [] }); g.linii.push(l); } return G.map(g => ({ nume: g.nume, linii: cfLipsuri(g.linii) })); };
// Contabila: câte bonuri și câte linii are de rezolvat. Fără nicio valoare.
const cfNumar = (n, unu, multe) => n === 1 ? unu : `${n}${n % 100 === 0 || n % 100 > 19 ? ' de' : ''} ${multe}`;
function cfDeRezolvat(d) { const b = (d.bonuri || []).length, l = cfPeUnitati(d.linii).reduce((s, g) => s + g.linii.length, 0); return b ? cfNumar(b, 'Un bon de corecție', 'bonuri de corecție') : l ? cfNumar(l, 'O linie de lămurit', 'linii de lămurit') : 'Nimic de corectat'; }
// Laboratorul: cantități, fără lei. „null” înseamnă că nu există sursă, nu zero.
const cfCant = (v, um) => cfNr(v) === null ? 'necunoscut' : `${v.toLocaleString('ro-RO', { maximumFractionDigits: 3 })} ${um}`;
const CF_CRITIC = { zero: 0, sub: 1, necunoscut: 2, de_stabilit: 3, bine: 4 };
const cfCritic = L => (L || []).slice().sort((a, b) => CF_CRITIC[a.stare] - CF_CRITIC[b.stare]).map(x => ({ ce: x.ce, val: x.stare === 'zero' ? 'Stoc 0' : cfCant(x.cat, x.um), nota: x.stare === 'sub' ? `sub minimul de ${cfCant(x.minim, x.um)}` : x.stare === 'de_stabilit' ? 'minim de stabilit' : '', rosu: x.stare === 'zero' || x.stare === 'sub', gol: x.stare === 'necunoscut' }));
if (typeof module !== 'undefined') module.exports = { cfNr, cfLei, cfProc, cfLuna, cfTitlu, cfVandut, cfRanduri, cfPrag, cfRoi, cfLipsuri, cfPeUnitati, cfDeRezolvat, cfCritic, cfCant, cfRezultat };
