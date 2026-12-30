// ---------- Comanda magazinului (#/recomandari): cuvintele și ordinea ----------
// Funcții pure, fără pagină: node tools/banc/test_recom.js. Cantitatea o calculează baza (recomandari, migrarea 0083); aici nu se socotește și nu se completează nimic.
const RC_FACTORI = { aceeasi_zi: 'Aceeași zi', trend: 'Ultimele 4 săptămâni', wow: 'Săptămâna trecută', yoy: 'Anul trecut', meteo: 'Vremea', evenimente: 'Evenimentele' };
const RC_SARCINI = { comanda_prajituri: 'cofetarie', comanda_paine: 'brutarie' };   // sarcina din agendă → secția la care duce
const rcNr = n => n === null || n === undefined || n === 'de_stabilit' ? 'de stabilit' : String(Math.round(+n * 100) / 100).replace('.', ',');
const rcCu = (n, um) => `${rcNr(n)}${um && um !== 'buc' && n !== null ? ' ' + um : ''}`;
const rcZi = (z, lung) => new Intl.DateTimeFormat('ro-RO', { weekday: 'long', day: 'numeric', ...(lung ? { month: 'long' } : {}), timeZone: 'UTC' }).format(new Date(z + 'T12:00:00Z'));
// Un câmp scris de om: gol = nimic, altfel număr ≥ 0. Ce nu se poate citi se întoarce ca NaN, nu ca 0.
const rcCit = v => { const t = String(v === null || v === undefined ? '' : v).trim().replace(',', '.'); return t === '' ? null : /^\d+(\.\d+)?$/.test(t) ? +t : NaN; };
const rcLipsa = l => l.stoc === null || l.tranzit === null;
// Starea unui produs: hotărât, gata de aprobat, sau ce lipsește.
const rcStare = l => l.decizie ? (l.in_plan && l.in_plan.stare === 'refuzata' ? 'refuzat' : l.decizie.ce === 'respins' ? 'respins' : 'hotarat') : rcLipsa(l) ? 'stoc' : l.recomandat === null ? 'prognoza' : 'aproba';
const rcCifra = l => { const s = rcStare(l); return s === 'respins' ? 'respins' : s === 'hotarat' || s === 'refuzat' ? rcCu(l.decizie.cantitate, l.unitate) : l.recomandat === null ? 'de stabilit' : rcCu(l.recomandat, l.unitate); };
function rcSub(l) {
  const s = rcStare(l), b = [];
  if (s === 'refuzat') return `Secția nu poate: ${l.in_plan.raspuns}`;
  if (s === 'respins' || s === 'hotarat' && l.decizie.ce === 'modificat') return `${s === 'respins' ? 'Respins' : l.recomandat === null ? 'Fără recomandare' : `Recomandat ${rcNr(l.recomandat)}`}: ${l.decizie.motiv}`;
  b.push(l.prognoza === null || l.prognoza === undefined ? 'fără prognoză' : `prognoză ${rcNr(l.prognoza)}`);
  if (+l.buffer > 0) b.push(`buffer ${rcNr(l.buffer)}`);
  b.push(l.stoc === null ? 'stoc nescris' : `stoc ${rcNr(l.stoc)}`); if (l.tranzit === null) b.push('pe drum nescris'); else if (+l.tranzit > 0) b.push(`pe drum ${rcNr(l.tranzit)}`);
  // minimul se spune numai când el dă cantitatea
  if (!rcLipsa(l) && l.necesar_vitrina !== null && l.recomandat !== null && +l.necesar_vitrina > 0 && +l.necesar_vitrina >= +l.cantitate_baza + +l.buffer - l.stoc - l.tranzit) b.push(`minim în vitrină ${rcNr(l.minim_vitrina)}`);
  return b.join(' · ');
}
const rcDeAprobat = d => d.linii.filter(l => rcStare(l) === 'aproba').map(l => ({ id: l.id, ce: 'aprobat', recomandat: l.recomandat }));
// Pasul: întâi livrarea, apoi stocul (dacă nu e scris la niciun produs), apoi hotărârea.
function rcPas(d) {
  if (!d.pana_la) return 'livrare'; if (!d.linii.length) return 'gol';
  if (d.rol !== 'rl' || !d.deschis) return 'vede';
  if (d.linii.every(l => rcLipsa(l) && !l.decizie)) return 'stoc';
  return d.linii.every(l => l.decizie && rcStare(l) !== 'refuzat') ? 'gata' : 'hotaraste';
}
const rcFactori = l => (l.zile || []).map(z => ({ zi: z.zi, prognoza: rcNr(z.prognoza), intra: Object.entries(z.ponderi || {}).map(([k, p]) => `${RC_FACTORI[k]}: ${rcNr(z[k])} (${rcNr(p)}%)`), lipsesc: (z.de_stabilit || []).map(k => RC_FACTORI[k]) }));
// Formularul unui produs → ce se trimite. Întoarce { eroare } sau { linie }.
function rcForma(l, ce, v) {
  const n = rcCit(v.cantitate), motiv = (v.motiv || '').trim(), intreg = l.unitate === 'buc' && n !== null && n % 1 !== 0;
  if (ce === 'minim') return Number.isNaN(n) || intreg ? { eroare: 'Scrie minimul în cifre.' } : { linie: { id: l.id, minim: n } };
  if (ce !== 'respins' && (n === null || Number.isNaN(n) || (intreg && v.fel !== 'procent') || ce === 'buffer' && !n)) return { eroare: ce === 'buffer' ? 'Scrie cât adaugi, în cifre.' : 'Scrie cantitatea în cifre.' };
  if (motiv.length < 3) return { eroare: 'Scrie motivul.' };
  if (ce === 'buffer') return { linie: { id: l.id, activ: true, fel: v.fel, valoare: n, motiv } };
  return { linie: { id: l.id, ce, recomandat: l.recomandat, motiv, ...(ce === 'modificat' ? { cantitate: n } : {}) } };
}
if (typeof module !== 'undefined') module.exports = { rcNr, rcCit, rcStare, rcCifra, rcSub, rcDeAprobat, rcPas, rcFactori, rcForma, rcZi, RC_SARCINI };
