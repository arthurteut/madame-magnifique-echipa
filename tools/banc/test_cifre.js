// Rezultatele și regulile din teren, partea fără pagină: node tools/banc/test_cifre.js
const fs = require('fs'), path = require('path'), assert = require('assert'), src = f => fs.readFileSync(path.resolve(__dirname, '../../src', f), 'utf8');
const M = new Function('module', 'document', src('cifre-motor.js') + src('teren.js') + '; return { cfTitlu, cfVandut, cfPrag, cfRoi, cfLipsuri, cfPeUnitati, cfDeRezolvat, cfCritic, cfCant, cfLei, cfRanduri, rtSeara };')(undefined, { addEventListener() {} });
let n = 0; const e = (a, b, m) => { assert.deepStrictEqual(a, b, m); n++; };
e(M.cfLei(null), 'de stabilit'); e(M.cfLei(-1234), '−1.234 lei'); e(M.cfCant(null, 'kg'), 'necunoscut'); e(M.cfCant(1.25, 'kg'), '1,25 kg'); e(M.cfCant(0, 'l'), '0 l');
const u = (ebitda, v = null) => ({ nivel: 'magazin', pl: { scurt: { ebitda } }, vandut: v });
e(M.cfTitlu(u(-5)), { fel: 'minus', et: 'Pierdere', val: '5 lei' }); e(M.cfTitlu(u(0)).fel, 'plus'); e(M.cfTitlu(u(null)), { fel: 'gol', et: '', val: 'De stabilit' }); e(M.cfTitlu(u(null, { lei: 10 })).fel, 'vandut');
e(M.cfVandut({ unitati: [u(1, { lei: 1, pana_la: '2026-12-02' }), u(1)] }), null, 'un magazin fără vânzări: suma nu se arată'); e(M.cfVandut({ unitati: [u(1, { lei: 1, pana_la: '2026-12-02' }), u(1, { lei: 2, pana_la: '2026-12-01' })] }), { lei: 3, pana_la: '2026-12-01' });
e(M.cfPrag({ be: null }), null); e(M.cfPrag({ be: { breakeven: { breakeven_minim_zilnic: 900 } } }).minim, true); e(M.cfPrag({ be: { breakeven: { breakeven_minim_zilnic: 900, breakeven_complet_zilnic: 1200 } } }).zi, 1200);
e(M.cfRoi({ be: { roi: { investitii: 0 } } }), null); e(M.cfRoi({ be: { roi: { investitii: 1, status: 'nu_se_amortizeaza_la_ritmul_curent' } } }).nu, true);
const l = (unitate, ce, stare = 'de_stabilit') => ({ unitate, ce, stare, comentariu: '' }); e(M.cfPeUnitati([l('A', 'x'), l('B', 'y'), l('A', 'x'), l('A', 'z')]).map(g => [g.nume, g.linii.length]), [['A', 2], ['B', 1]]);
e(M.cfDeRezolvat({ bonuri: [1], linii: [l('A', 'x')] }), 'Un bon de corecție'); e(M.cfDeRezolvat({ bonuri: Array(20).fill(1) }), '20 de bonuri de corecție'); e(M.cfDeRezolvat({ bonuri: [], linii: [l('A', 'x'), l('A', 'z')] }), '2 linii de lămurit'); e(M.cfDeRezolvat({}), 'Nimic de corectat');
e(M.cfCritic([{ ce: 'a', cat: 9, um: 'kg', minim: 1, stare: 'bine' }, { ce: 'b', cat: null, um: 'kg', stare: 'necunoscut' }, { ce: 'c', cat: 0, um: 'kg', stare: 'zero' }, { ce: 'd', cat: 1, um: 'kg', minim: 2, stare: 'sub' }]).map(x => [x.ce, x.val, x.rosu, x.gol]), [['c', 'Stoc 0', true, false], ['d', '1 kg', true, false], ['b', 'necunoscut', false, true], ['a', '9 kg', false, false]]);
const h = 3600000; e(M.rtSeara(9 * h, 20 * h, NaN), false); e(M.rtSeara(19 * h, 20 * h, NaN), true); e(M.rtSeara(14 * h, 20 * h, 15 * h), true); e(M.rtSeara(9 * h, NaN, NaN), false); e(M.rtSeara(9 * h, NaN, NaN, { 1: 'facut' }), true);
const F = linii => M.cfRanduri({ nivel: 'consolidat', pl: { scurt: { venituri_nete: 9, cheltuieli_centrale: 0, ebitda: 1 } }, linii }).some(r => r.ce === 'Cheltuieli centrale'); e(F([]), false); e(F([{ categorie: 'Cheltuieli centrale' }]), true);
console.log(`cifre: ${n} probe trecute`);
