// Ghidul rolului, funcțiile pure: node tools/banc/test_ghid.js
const assert = require('assert'), { ghRol, faraCod, ghNume, ghFunctii, ghCand, ghGrupe, ghLipsa } = require('../../src/ghid-motor.js');
const o = (nume, cod, loc = '') => ({ nume, cod, loc, functie: 'Funcția ' + cod });
assert.equal(ghRol('RL', 'Altceva'), 'Responsabil magazin'); assert.equal(ghRol('NOU', 'Rol nou'), 'Rol nou'); assert.equal(ghRol('NOU'), 'NOU');
assert.equal(faraCod('Centru: Ana Pop (RL) a început tura'), 'Centru: Ana Pop a început tura'); assert.equal(faraCod('neterminate: Task-urile de seară · V, Task-urile zilei · RL'), 'neterminate: Task-urile de seară · Vânzător, Task-urile zilei · Responsabil magazin'); assert.equal(faraCod('Artizan Demo (PP + B)'), 'Artizan Demo'); assert.equal(faraCod(null), '');
assert.equal(ghNume([o('Vera Demo', 'V')]), 'Vera'); assert.equal(ghNume([o('Vera Demo', 'GM'), o('Dan Demo', 'GM')]), 'Vera sau Dan');
assert.equal(ghNume([o('Vera Demo', 'RL', 'Centru'), o('Dan Demo', 'RL', 'Parc')]), 'Vera (Centru), Dan (Parc)'); assert.equal(ghNume([o('Vera Demo', 'EC'), o('Dan Demo', 'ADM')]), 'Vera, Dan'); assert.equal(ghNume([]), '');
assert.equal(ghFunctii([o('A', 'EC'), o('B', 'EC'), o('C', 'NOU')]), 'Contabilitate · Funcția NOU');
assert.equal(ghCand({ cand: 'zilnic', cat: 'de_stabilit' }), 'zilnic · de stabilit'); assert.equal(ghCand({ cand: '', cat: '' }), '');
const L = (n, cod, principal) => Array.from({ length: n }, (_, i) => ({ text: cod + i, cod, principal }));
assert.deepEqual(ghGrupe([...L(4, 'RL', true), ...L(3, 'V', false)]).alt, []); assert.equal(ghGrupe(L(9, 'V', false)).sus.length, 9);
const g = ghGrupe([...L(5, 'AE', true), ...L(2, 'V', false), ...L(2, 'CB2B', false)]); assert.equal(g.sus.length, 5); assert.equal(g.alt.length, 4); assert.equal(g.titlu, 'În celelalte roluri: Vânzător, Comenzi B2B');
assert.equal(ghLipsa({ fel: 'regula', text: 'Scurt și clar' }), ''); assert.match(ghLipsa({ fel: 'regula', text: ' a ' }), /textul/); assert.match(ghLipsa({ fel: 'anunt', text: '' }), /situația/);
assert.match(ghLipsa({ fel: 'fac', text: 'Fac ceva', cand: 'zilnic', cat: ' ', verificare: 'Done' }), /când, cât/); assert.equal(ghLipsa({ fel: 'fac', text: 'Fac ceva', cand: 'zilnic', cat: 'unu', verificare: 'Done' }), '');
assert.match(ghLipsa({ fel: 'anunt', text: 'Apare ceva', catre: [] }), /pe cine/); assert.equal(ghLipsa({ fel: 'anunt', text: 'Apare ceva', catre: ['RL'] }), '');
console.log('ghidul: toate probele trecute');
