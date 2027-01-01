// ---------- Pașii foilor de birou și conducere ----------
// Funcții pure, fără pagină și fără rețea: node tools/banc/test_birou.js. O foaie este o listă de câmpuri; un câmp = un singur lucru pe ecran.
// Câmpul: { n: numele, t: întrebarea, et: numele scurt, cere: eroarea când lipsește, bun(val, v): eroarea când e greșit, daca(v): apare numai atunci, gol: textul ieșirii („Nu știu acum”), plus: 'textul din „Mai trebuie spus ceva?”', mereu: apare și la o schimbare, când „daca” o cere }.
const boGol = x => x === undefined || x === null || x === '' || Array.isArray(x) && !x.length;
const boVede = (C, v) => C.filter(c => !c.daca || c.daca(v)), boAre = (v, k, n) => (v[k] || []).includes(n);
const boCere = (c, v) => typeof c.cere === 'function' ? c.cere(v) : c.cere || '';
// La o schimbare, ce lipsește deja se cere oricum. Se socotește o singură dată, ca pasul să nu dispară în timp ce omul scrie.
const boCer = (C, v) => boVede(C, v).filter(c => boCere(c, v) && boGol(v[c.n])).map(c => c.n);
// o.ce: întâi „Ce schimbi?”, apoi numai ce a bifat. „intai” stă înaintea listei (ex.: accept sau resping), iar „ceDaca” o ascunde.
function boPasi(C, v, o = {}) {
  const A = boVede(C, v), P = A.filter(c => c.plus), n = L => L.map(c => c.n);
  if (o.ce) return [...n(A.filter(c => c.intai)), ...(o.ceDaca && !o.ceDaca(v) ? [] : ['ce']), ...n(A.filter(c => !c.intai && (c.mereu || boAre(v, 'ce', c.n) || boAre(v, 'cer', c.n))))];
  return [...n(A.filter(c => !c.plus)), ...(P.length ? ['plus', ...n(P.filter(c => boAre(v, 'plus', c.n)))] : [])];
}
function boLipsa(C, p, v) {
  if (p === 'ce') return (v.ce || []).length || (v.cer || []).length || boAre(v, 'fara', 'ce') ? '' : 'Alege ce schimbi.'; if (p === 'plus') return '';
  const c = C.find(x => x.n === p); if (!c) return ''; const val = v[p]; return boGol(val) ? boAre(v, 'fara', p) ? '' : boCere(c, v) : c.bun ? c.bun(val, v) || '' : '';
}
// O sumă sau un număr scris de om: 12.500,50 sau 12500,5. Gol = null, greșit = NaN.
function boNr(t) {
  let s = String(t === undefined || t === null ? '' : t).trim().replace(/\s/g, '').replace(/lei|%/gi, ''); if (!s) return null;
  if (/^\d{1,3}(\.\d{3})+(,\d+)?$/.test(s)) s = s.replace(/\./g, ''); s = s.replace(',', '.'); return /^\d+(\.\d+)?$/.test(s) ? +s : NaN;
}
const boPoz = (min, max, m) => t => { const x = boNr(t); return x === null || x >= min && x <= max ? '' : m; };      // NaN pică la comparație
const boIntreg = (min, max, m) => t => { const x = boNr(t); return Number.isInteger(x) && x >= min && x <= max ? '' : m; };
const boText = (min, m) => t => String(t).trim().length < min ? m : '';
// Comanda B2B: ce știe deja fișa clientului (adresa, ora, locul de pregătire) nu se mai întreabă; se schimbă din „Mai trebuie spus ceva?”. Locul apare numai când comanda are patiserie.
const boCmdLoc = (v, o) => v.fel === 'b2b' && !!o.magazine && v.linii.some(l => l.sectie === o.laMagazin);
const boCmdPlus = (v, o = {}) => { const s = v.stie || {}; return [...(o.repeta || s.livrare ? [['livrare', 'La altă adresă']] : []), ...(o.repeta || s.ora ? [['ora', 'La altă oră']] : []), ...(boCmdLoc(v, o) && s.pregatit ? [['pregatit', 'Se pregătește în alt magazin']] : []), ['tura', 'Pentru o anumită tură'], ['aviz', 'Avizul e pe alt nume'], ['nota', 'O notă pentru producție']]; };
const boCmdCe = (v, o = {}) => v.fel === 'b2b' ? ['firma', 'produse', 'zi', 'livrare', 'ora', ...(boCmdLoc(v, o) ? ['pregatit'] : []), 'tura', 'aviz', 'nota'] : [...(v.fel === 'client' ? ['client'] : []), 'produse', 'zi', 'loc', 'ora', ...(v.fel === 'client' ? ['telefon'] : v.fel === 'magazin' ? ['tura'] : []), 'nota'];
function boComandaPasi(v, prod, o = {}) {
  const s = v.stie || {}, loc = boCmdLoc(v, o), plus = boCmdPlus(v, o).map(x => x[0]).filter(x => boAre(v, 'plus', x));
  if (o.edit || o.wa) {
    if (o.raspuns && v.raspuns === 'nu') return ['raspuns'];
    const ales = x => boAre(v, 'ce', x) || boAre(v, 'cer', x) || x === 'pregatit' && !s.pregatit; return [...(o.raspuns ? ['raspuns'] : []), 'ce', ...boCmdCe(v, o).filter(ales).flatMap(x => x === 'produse' ? prod : [x]), ...(o.avans && v.fel === 'client' ? ['avans', ...(v.avans === 'nu' ? ['motiv'] : [])] : []), ...(o.verif ? ['verif'] : [])];
  }
  const cere = loc && !s.pregatit ? ['pregatit'] : []; if (o.repeta) return ['zi', ...prod, ...cere, 'plus', ...plus];
  return ['firma', 'zi', ...(s.livrare ? [] : ['livrare']), ...(s.ora ? [] : ['ora']), ...prod, ...cere, 'plus', ...plus];
}
// Criteriile de bonus: unul pe ecran. Motivul se cere la „neîndeplinit” și când verdictul contrazice fișele, ca în bază.
const boContra = (k, r) => k.auto === 'proceduri' && typeof k.propunere === 'boolean' && (r === '1') !== k.propunere;
const boCriterii = L => L.flatMap(k => { const r = v => v['k:' + k.cheie]; return [{ n: 'k:' + k.cheie, k, t: k.nume, fel: 'radio', L: [['1', 'Îndeplinit'], ['0', 'Neîndeplinit']], gol: 'Nu evaluez acum', cere: 'Alege un răspuns.' },
  { n: 'n:' + k.cheie, t: v => r(v) === '0' ? 'De ce nu este îndeplinit?' : 'De ce este îndeplinit?', aj: k.nume + '. Omul vede motivul.', x: 'maxlength="500"', daca: v => !!r(v) && (r(v) === '0' || boContra(k, r(v))), cere: 'Scrie motivul.', bun: t => t.trim().length < 5 ? 'Scrie motivul într-o propoziție.' : '' }]; });
const boCriteriiValori = (L, v) => Object.fromEntries(L.filter(k => v['k:' + k.cheie]).map(k => { const r = v['k:' + k.cheie]; return [k.cheie, { ok: r === '1', nota: r === '0' || boContra(k, r) ? v['n:' + k.cheie] || '' : k.ok === true ? k.nota || '' : '' }]; }));
if (typeof module !== 'undefined') module.exports = { boPasi, boLipsa, boCer, boNr, boPoz, boIntreg, boText, boCmdPlus, boCmdCe, boComandaPasi, boContra, boCriterii, boCriteriiValori };
