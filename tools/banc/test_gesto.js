// „Cifre” din Gesto, partea fără pagină: node tools/banc/test_gesto.js
const assert = require('assert'), M = require('../../src/gesto-motor.js'); let n = 0; const e = (a, b) => { assert.deepStrictEqual(a, b); n++; }, o = (...v) => v.map((lei, k) => ({ h: 8 + k, lei, bonuri: 1 }));
e(M.gsStare(null, true).gol, true); e(M.gsStare({ stare: 'lipsa' }, true).text, 'Nu știm încă. Gesto nu a fost citit azi.'); e(M.gsStare({ stare: 'lipsa' }).text, 'Nu știm. Ziua nu a venit din Gesto.');
e(M.gsStare({ stare: 'inchis' }), { gol: true, inchis: true, text: 'Închis' }); e(M.gsStare({ stare: 'intreaga', cu: 2, deschise: 3 }), { gol: false, text: '2 din 3 magazine' }); e(M.gsStare({ stare: 'pana_acum', cu: 3, deschise: 3 }).text, '');
e(M.gsIntervale(o(1, 9, 8, 2, 7)), [[9, 11], [12, 13]]); e(M.gsIntervale(o(5, 6, 7)), [[8, 11]]); e(M.gsIntervale([]), []); e(M.gsIntervale(null), []); e(M.gsIntervale(o(0, 4)), [[9, 10]]);
e(M.gsSpune([[9, 11], [12, 13]]), 'între 9 și 11 și între 12 și 13'); e(M.gsSpune([[9, 10], [12, 13], [15, 16]]), 'între 9 și 10, între 12 și 13 și între 15 și 16'); e(M.gsSpune([]), '');
e(M.gsOre([{ h: 9, lei: 10, bonuri: 1 }, { h: 11, lei: 5, bonuri: 1 }]).map(x => [x.h, x.pct]), [[9, 100], [10, 0], [11, 50]]); e(M.gsOre([]), []); e(M.gsOre([{ h: 9, lei: -5, bonuri: 1 }])[0].pct, 0);
e(M.gsZile([{ zi: 'azi', lei: 999 }, { zi: 'b', lei: 50 }, { zi: 'a', lei: null }, { zi: 'c', lei: 100 }]).map(x => [x.zi, x.pct]), [['c', 100], ['a', null], ['b', 50]]);
console.log(`Cifre din Gesto: ${n} probe în regulă.`);
