// ---------- Pașii foilor echipei: comanda, semnalarea, standardele, agenda, stocul laboratorului, tura, testul ----------
// Funcții pure, fără pagină și fără rețea: node tools/banc/test_foi.js. Un pas = un singur lucru pe ecran; ce e condiționat apare numai când e nevoie.
// Comanda pusă la magazin. O linie se scrie odată („i”), apoi lista („mai”); o precizare, altă unitate sau o notă apar numai dacă le cere omul.
const FO_PLUS = { client: ['nota'], magazin: ['ora', 'tura', 'nota'], intern: ['ora', 'nota'] }, FO_CE = { client: ['client', 'produse', 'zi', 'ora', 'telefon', 'loc', 'avans', 'nota'], magazin: ['produse', 'zi', 'loc', 'ora', 'tura', 'nota'], intern: ['produse', 'zi', 'loc', 'ora', 'nota'] };
const foLinie = v => v.i === null || v.i === undefined ? null : v.linii[v.i] || null;
const foLiniePasi = l => !l ? [] : ['p', ...(l.liber ? ['s', 'u'] : l.alta ? ['u'] : []), 'q', ...(l.prec ? ['d'] : [])];
function foComandaPasi(v, o = {}) {
  const prod = [...foLiniePasi(foLinie(v)), 'mai'], avans = v.fel === 'client' ? ['avans', ...(v.avans === 'nu' ? ['motiv'] : [])] : [], plus = ['plus', ...(FO_PLUS[v.fel] || []).filter(x => (v.plus || []).includes(x))];
  if (o.edit) return ['ce', ...FO_CE[v.fel].filter(x => (v.ce || []).includes(x) || x === 'avans' && v.fel === 'client' && !v.avans).flatMap(x => x === 'produse' ? prod : x === 'avans' ? avans : [x])];
  if (o.repeta) return ['zi', ...prod, ...avans, ...plus];
  return [...(o.feluri ? ['fel'] : []), ...(o.locuri ? ['loc'] : []), ...(v.fel === 'client' ? ['client', 'zi', 'ora', 'telefon'] : ['zi']), ...prod, ...avans, ...plus];
}
function foComandaLipsa(p, v, azi, o = {}) {
  const l = foLinie(v) || {};
  if (p === 'fel') return v.fel ? '' : 'Alege felul comenzii.'; if (p === 'loc') return v.space_id ? '' : 'Alege locația.'; if (p === 'ce') return (v.ce || []).length ? '' : 'Alege ce schimbi.';
  if (p === 'client') return String(v.client_nume || '').trim().length < 2 ? 'Scrie numele clientului.' : ''; if (p === 'zi') return !v.zi ? 'Alege ziua.' : v.zi < azi ? 'Ziua a trecut. Alege alta.' : '';
  if (p === 'ora' || p === 'telefon') return v[p] || o.edit || v.fel !== 'client' || (v.fara || []).includes(p) ? '' : p === 'ora' ? 'Scrie ora sau apasă „Nu știu acum”.' : 'Scrie telefonul sau apasă „Nu știu acum”.';
  if (p === 'p') return l.produs_id || l.liber && l.produs ? '' : 'Alege produsul din listă.'; if (p === 's') return l.sectie ? '' : 'Alege cine îl face.'; if (p === 'u') return l.unitate ? '' : 'Alege unitatea.'; if (p === 'q') return l.cantitate > 0 ? '' : 'Scrie cât.';
  if (p === 'mai') return !v.linii.length ? 'Adaugă cel puțin un produs.' : (x => x ? `Scrie cantitatea pentru „${x.produs || 'produs'}”.` : '')(v.linii.find(x => !(x.cantitate > 0)));
  if (p === 'avans') return v.avans ? '' : 'Spune dacă ai luat avans de 20%.'; if (p === 'motiv') return String(v.motiv || '').trim() ? '' : 'Scrie de ce nu ai luat avans.'; return '';
}
// Ce caută omul: întâi produsele care încep așa, apoi cele care conțin textul.
function foCauta(L, q, norm, n = 6) { const t = norm(q || '').trim(); if (t.length < 2) return []; const k = L.map(x => ({ x, i: norm(x.nume).indexOf(t) })).filter(y => y.i >= 0); return k.sort((a, b) => (a.i > 0) - (b.i > 0)).slice(0, n).map(y => y.x); }

const foSemnPasi = locuri => [...(locuri > 1 ? ['loc'] : []), 'fel', 'text', 'urgent', 'vede'];
const foSemnLipsa = (p, v) => p === 'text' ? (String(v.text || '').trim().length < 3 ? 'Scrie pe scurt ce s-a întâmplat.' : '') : v[p] ? '' : 'Alege un răspuns.';

// Standardul: o poză cu toate (sau motivul), care au o problemă, apoi numai la acelea ce și cum.
const foStdPasi = v => [v.fara ? 'motiv' : 'poza', 'care', ...(v.rele || []).flatMap(id => ['c-' + id, 'n-' + id])];
const foStdLipsa = (p, v, poza) => p === 'poza' ? (poza ? '' : 'Fă o poză sau apasă „Nu pot face poză”.') : p === 'motiv' ? (String(v.motiv || '').trim().length < 3 ? 'Scrie de ce nu poți face poza.' : '') : p === 'care' ? ((v.rele || []).length || v.bine ? '' : 'Alege produsele sau apasă „Toate sunt în regulă”.')
  : p[0] === 'c' ? ((v.c[p.slice(2)] || []).length ? '' : 'Alege ce nu e în regulă.') : String(v.n[p.slice(2)] || '').trim().length < 3 ? 'Scrie pe scurt ce vezi.' : '';
const foStdProduse = (P, v) => P.map(p => { const rau = (v.rele || []).includes(String(p.id)); return { id: p.id, criterii: Object.fromEntries(p.criterii.map((c, i) => [c, !(rau && (v.c[p.id] || []).includes(String(i)))])), nota: rau ? String(v.n[p.id]).trim() : '' }; });

const foPlanPasi = (v, ritm, date) => { const mereu = ritm !== 'la_nevoie'; return [...(mereu || date ? ['cum'] : []), ...(mereu && v.cum !== 'data' ? [...(ritm === 'saptamanal' ? ['zile'] : ritm === 'lunar' ? ['ziluna'] : []), 'ora'] : ['zi', 'ora'])]; };
const foPlanLipsa = (p, v, ritm) => p === 'cum' ? (v.cum ? '' : 'Alege când.') : p === 'zile' ? ((v.zile || []).length || v.oricand ? '' : 'Alege zilele sau apasă „Fără zile fixe”.') : p === 'ziluna' ? (v.oricand || +v.zi_luna >= 1 && +v.zi_luna <= 31 && Number.isInteger(+v.zi_luna) ? '' : 'Scrie ziua din lună, de la 1 la 31.') : p === 'zi' ? (v.zi ? '' : 'Alege ziua.') : v.ora || v.faraOra ? '' : ritm === 'zilnic' && v.cum !== 'data' ? 'Alege ora.' : 'Alege ora sau apasă „Fără oră”.';
const foSarcinaPasi = (v, birou) => ['titlu', 'ritm', ...(['saptamanal', 'lunar'].includes(v.ritm) ? ['tinta'] : []), ...(birou && v.ritm === 'saptamanal' ? ['zi_sapt'] : []), ...(birou && v.ritm === 'lunar' ? ['zi_luna'] : []), 'ora', ...(birou ? ['plus', ...['detaliu', 'unde'].filter(x => (v.plus || []).includes(x))] : [])];
const foSarcinaLipsa = (p, v) => p === 'titlu' ? (String(v.titlu || '').trim().length < 3 ? 'Scrie ce e de făcut.' : '') : p === 'ritm' ? (v.ritm ? '' : 'Alege cât de des.') : p === 'tinta' ? (+v.tinta >= 1 && +v.tinta <= 7 && Number.isInteger(+v.tinta) ? '' : 'Scrie un număr de la 1 la 7.') : p === 'zi_luna' ? (v.zi_luna === '' || v.zi_luna === undefined || +v.zi_luna >= 1 && +v.zi_luna <= 31 ? '' : 'Ziua din lună este între 1 și 31.') : p === 'ora' ? (v.ora || v.faraOra ? '' : 'Alege ora sau apasă „Fără oră”.') : '';

// Tura: orele obișnuite sunt propuse; „Alte ore” deschide cele două întrebări.
const foOrePasi = (v, are) => !are ? ['de', 'pana'] : ['ore', ...(v.ora === 'alta' ? ['de', 'pana'] : [])];
const foTuraPasi = (v, o = {}) => o.edit ? ['ce', ...['loc', 'ore', 'rol', 'nota'].filter(x => (v.ce || []).includes(x)).flatMap(x => x === 'ore' ? foOrePasi(v, o.ore) : [x])] : [...(o.om ? ['om'] : []), ...(o.locuri ? ['loc'] : []), ...foOrePasi(v, o.ore), 'rol', ...(o.zile ? ['zile'] : []), ...(v.cuNota ? ['nota'] : [])];
const foTuraLipsa = (p, v) => ({ ce: () => (v.ce || []).length ? '' : 'Alege ce schimbi.', om: () => v.om ? '' : 'Alege omul.', loc: () => v.space_id ? '' : 'Alege locația.', ore: () => v.ora ? '' : 'Alege orele.', de: () => v.starts ? '' : 'Pune ora de început.', pana: () => !v.ends ? 'Pune ora de sfârșit.' : v.ends <= v.starts ? 'Ora de sfârșit trebuie să fie după cea de început.' : '', rol: () => v.rol ? '' : 'Alege un răspuns.' }[p] || (() => ''))();
const foRol = (d, i) => d && i ? 'ambele' : d ? 'deschide' : i ? 'inchide' : 'niciuna';
const foNecesarLipsa = (p, v) => p === 'zi' ? (v.zi !== undefined && v.zi !== '' ? '' : 'Alege ziua.') : p === 'oameni' ? (Number.isInteger(+v.oameni) && +v.oameni >= 1 && +v.oameni <= 20 ? '' : 'Scrie câți oameni trebuie, între 1 și 20.') : foTuraLipsa(p, v);
if (typeof module !== 'undefined') module.exports = { foComandaPasi, foComandaLipsa, foCauta, foSemnPasi, foSemnLipsa, foStdPasi, foStdLipsa, foStdProduse, foPlanPasi, foPlanLipsa, foSarcinaPasi, foSarcinaLipsa, foTuraPasi, foTuraLipsa, foRol, foNecesarLipsa };
