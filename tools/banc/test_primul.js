// Ajutorul de la primul task, motorul: node tools/banc/test_primul.js
const assert = require('assert'), fs = require('fs'), path = require('path'), { GP, GP_FOI, gpAlege, gpDupa, gpApasat, gpAici, gpFel, gpLoc } = require('../../src/primul-motor.js');
const c = x => ({ pag: '', sub: '', fel: '', foaie: '', pas: '', sofer: false, depozit: false, ...x }), L = [{ cheie: 'a', cand: x => x.pag === 'p', pasi: [['x', '1'], ['y', '2', 'sare'], ['z', '3']] }, { cheie: 'b', cand: x => x.pag === 'p', pasi: [['w', '1']] }];
const cu = (...s) => t => s.includes(t), al = (st, ...s) => { const r = gpAlege(c({ pag: 'p' }), st, cu(...s), L); return r && r.g.cheie + r.i; };
assert.equal(al({}, 'x', 'w'), 'a0'); assert.equal(al({}, 'z'), null, 'nu sare peste un pas care așteaptă'); assert.equal(al({ a: 1 }, 'z'), 'a2', 'sare peste ce poate lipsi'); assert.equal(al({ a: 1 }, 'y', 'z'), 'a1');
assert.equal(al({ a: 2 }, 'w'), 'b0', 'un ghid care așteaptă nu îl ține pe altul'); assert.equal(al({ a: 'gata', b: 'gata' }, 'x', 'w'), null, 'o singură dată'); assert.equal(gpAlege(c({ pag: 'q' }), {}, () => true, L), null);
assert.equal(gpDupa(L[0], 0), 1); assert.equal(gpDupa(L[0], 2), 'gata'); assert.equal(gpApasat(L[0], 0, cu('z')), 'gata', 'a apăsat deja ultimul loc'); assert.equal(gpApasat(L[0], 1, cu('x')), null, 'un pas trecut nu dă înapoi'); assert.deepEqual(gpAici(c({ pag: 'p' }), L), ['a', 'b']);
const om = '00000000-0000-4000-8000-000000000001'; assert.equal(gpFel(`mm-rec-${om}-12`, om), 'rec'); assert.equal(gpFel(`mm-necesar-om-${om}`, om), 'necesar-om'); assert.equal(gpFel(null, om), ''); assert.equal(gpFel('altceva', om), '');
// Un ghid al fiecărui ecran, fiecare cu cheia lui.
assert.equal(new Set(GP.map(g => g.cheie)).size, GP.length); const prim = x => { const r = gpAlege(c(x), { pasi: 'gata' }, () => true); return r && r.g.cheie; };
for (const [x, k] of [[{ pag: 'acum', pas: 'intrare' }, 'pontaj'], [{ pag: 'acum', pas: 'iesire' }, 'iesire'], [{ pag: 'acum', pas: 'fisa' }, 'acum'], [{ pag: 'acum' }, null], [{ pag: 'acum', pas: 'mesaj' }, null], [{ pag: 'acum', depozit: true }, 'depozit'], [{ pag: 'acum', sofer: true }, 'sofer'], [{ pag: 'jurnal' }, 'batch-nou'], [{ pag: 'jurnal', sub: '2' }, 'batch'], [{ pag: 'fise-magazin' }, 'fise-magazin'], [{ pag: 'fise-magazin', fel: 'curatenie' }, 'curatenie'], [{ pag: 'acum', depozit: true, foaie: 'rec' }, 'foaie-rec'], [{ pag: 'acum', sofer: true, foaie: 'client' }, 'foaie-client'], [{ pag: 'b2b', foaie: 'client' }, null], [{ pag: 'acum', pas: 'fisa', foaie: 'alta' }, null]]) assert.equal(prim(x), k, JSON.stringify(x));
// Textele: o propoziție sau două, scurte, fără coduri de rol, fără nume, fără liniuțe lungi. Foile chiar există.
const S = fs.readdirSync(path.resolve(__dirname, '../../src')).filter(f => f.endsWith('.js') && !f.startsWith('primul')).map(f => fs.readFileSync(path.resolve(__dirname, '../../src', f), 'utf8')).join('\n');
for (const g of GP) { assert.ok(g.pasi.length <= 5, g.cheie); for (const [s, t] of g.pasi) { assert.ok(s && t.length <= 96 && /[.?]$/.test(t), `${g.cheie}: ${t}`); assert.ok(!/[—–]|\b(RL|SP|GM|GD|EC|ADM|LOG|CB2B|PPT|BRT)\b/.test(t), t); } }
for (const k of Object.keys(GP_FOI)) assert.ok(S.includes(`drCheie('${k}'`), 'nu există foaia ' + k);
// Locul căsuței: nu stă pe țintă și nici pe butonul principal, dacă are unde.
const r = (l, t, w, h) => ({ left: l, top: t, right: l + w, bottom: t + h }), e = { s: 66, j: 780, l: 12, d: 378 }, b = { w: 340, h: 130 }, sub = gpLoc(r(20, 200, 350, 50), b, e); assert.equal(sub.y, 262);
const p = gpLoc(r(20, 300, 350, 50), b, e, [r(20, 380, 350, 56)]); assert.ok(p.y + 130 <= 300, 'deasupra, ca să nu acopere Done'); const jos = gpLoc(r(20, 720, 350, 50), b, e); assert.ok(jos.y + 130 <= 720);
const lat = gpLoc(r(400, 70, 480, 700), b, { s: 66, j: 790, l: 12, d: 1268 }); assert.ok(lat.x >= 880 || lat.x + 340 <= 400, 'alături, pe calculator');
console.log('Ajutorul de la primul task: toate probele trecute');
