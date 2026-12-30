// Câți oameni pe oră, partea fără pagină: node tools/banc/test_acoperire.js
const assert = require('assert'), M = require('../../src/acoperire-motor.js'); let n = 0; const e = (a, b) => { assert.deepStrictEqual(a, b); n++; };
const zi = (pusi, nec, d = '07:00', i = '12:00') => M.acpOre(pusi.map((p, k) => ({ h: 6 + k, pusi: p, necesar: nec ? nec[k] : null })), d, i), r = (...a) => { const x = M.acpRaspuns(zi(...a)); return [x.stare, ...x.text, M.acpSemn(zi(...a))]; };
e(zi([0, 1, 2, 2, 1, 1, 0]).map(x => x.h), [7, 8, 9, 10, 11]); e(zi([1, 1, 0, 0, 0, 0, 0], null, '', '').map(x => x.h), [6, 7]); e(zi([0, 0, 0, 0, 0, 0, 0], null, '', ''), []);
e(r([0, 1, 1, 1, 2, 2, 0], [null, 1, 2, 2, 2, 2, null]), ['rau', 'Între 8 și 10 ai un om prea puțin.', '!']);
e(r([0, 1, 1, 1, 2, 2, 0], [null, 1, 3, 2, 2, 2, null]), ['rau', 'Între 8 și 9 ai 2 oameni prea puțini.', 'Între 9 și 10 ai un om prea puțin.', '!']);
e(r([0, 2, 2, 2, 2, 2, 0], [null, 1, 2, 2, 2, 2, null]), ['bine', 'Ai destui oameni toată ziua.', '✓']);
e(r([0, 2, 2, 2, 2, 2, 0], [null, null, 2, 2, null, null, null]), ['bine', 'Ai destui oameni la orele la care e scris câți trebuie.', '✓']);
// Fără necesar scris nu se spune că e bine; o oră deschisă fără nimeni se vede oricum.
e(r([0, 2, 2, 2, 2, 2, 0]), ['nestiut', 'Nu știm dacă sunt destui oameni.', '?']); e(r([0, 0, 2, 2, 2, 2, 0]), ['rau', 'Între 7 și 8 nu e nimeni în orar.', '!']);
// O zi fără nicio tură poate fi închisă: se spune, nu se strigă. Cu necesar scris, e o lipsă.
e(r([0, 0, 0, 0, 0, 0, 0]), ['nestiut', 'Nicio tură pusă în ziua asta.', '–']); e(r([0, 0, 0, 0, 0, 0, 0], [null, 1, 1, 1, 1, 1, null]), ['rau', 'Nicio tură pusă în ziua asta.', '!']);
e(zi([0, 1, 0, 0, 0, 0, 0], null, '07:30', '08:30').map(x => [x.h, x.deschis, x.nimeni]), [[7, true, false], [8, true, true]]);
console.log(`Câți oameni pe oră: ${n} probe în regulă.`);
