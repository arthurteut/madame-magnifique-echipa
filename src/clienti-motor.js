// ---------- Comenzile clienților, pe zi ----------
// Funcții pure, fără DOM și fără rețea (probe: node tools/banc/test_clienti.js). Mesajul îl citește baza: spune ce fel de cerere e și ce produse numește.
// Socoteala se face numai aici, ca „încă 10” sau „la fel, dar 8” să dea mereu același total. Ce nu iese clar nu devine comandă, ci întrebare.
//
// d: { azi, termen: 'HH:MM' (cu o zi înainte), clienti: [{ id, nume, ora, livrare, fel: 'fixa' | 'propusa' | 'cere', obisnuit: linii, pe_zi: { 6: linii, 7: null }, inchis: [{ de, pana }] }],
//      comenzi: cele din cmd_comenzi, fără magazine, cu client_id (comanda fixă o scrie baza, pentru toată săptămâna, ca producția să o vadă din timp), ultime: { client_id: linii },
//      mesaje: [{ id, client_id, zi, la, text, fel: 'comanda' | 'nimic' | 'neclar', intrebare, variante: [{ et, fa, baza, linii }], rezolvat: null | { de } }] }
// o linie: { produs_id, produs, sectie, cantitate, unitate, detalii }; t: { now, moment(zi, ora) → ms }
const clZiPlus = (z, n) => { const x = new Date(z + 'T12:00:00Z'); x.setUTCDate(x.getUTCDate() + n); return x.toISOString().slice(0, 10); };
const clZiSapt = z => new Date(z + 'T12:00:00Z').getUTCDay() || 7;
const clCheie = l => [l.produs_id, l.unitate || 'buc', String(l.detalii || '').trim().toLowerCase()].join('|');
const clRotund = n => Math.round(n * 1000) / 1000;

// Ce iese dintr-o cerere. fa: 'inlocuieste' (numai ce scrie în mesaj), 'schimba' (cele numite iau cantitatea nouă, restul rămân; 0 scoate produsul), 'aduna' (în plus sau în minus), 'nimic'.
// Întoarce liniile comenzii întregi sau null, când nu se poate socoti fără să ghicim.
function clAplica(baza, r) {
  if (r.fa === 'nimic') return [];
  const cere = r.linii || [], cunoscut = l => !!l.produs_id && typeof l.cantitate === 'number' && isFinite(l.cantitate);
  if (!cere.every(cunoscut) || new Set(cere.map(clCheie)).size !== cere.length) return null;
  if (r.fa === 'inlocuieste') return cere.length && cere.every(l => l.cantitate > 0) ? cere.map(l => ({ ...l })) : null;
  if (!['schimba', 'aduna'].includes(r.fa) || !baza || !baza.length || !baza.every(cunoscut)) return null;
  const out = []; for (const l of baza) { const x = out.find(y => clCheie(y) === clCheie(l)); if (x) x.cantitate = clRotund(x.cantitate + l.cantitate); else out.push({ ...l }); }   // același produs pe două rânduri e o singură cantitate
  for (const l of cere) {
    const i = out.findIndex(x => clCheie(x) === clCheie(l)), n = r.fa === 'aduna' ? clRotund((i < 0 ? 0 : out[i].cantitate) + l.cantitate) : l.cantitate;
    if (n < 0 || (i < 0 && n === 0)) return null;
    if (i < 0) out.push({ ...l, cantitate: n }); else if (n === 0) out.splice(i, 1); else out[i].cantitate = n;
  }
  return out.length ? out : null;
}
// Comanda obișnuită pentru ziua aceea. null: în ziua aceea clientul nu ia nimic.
const clObisnuit = (c, zi) => { const k = clZiSapt(zi), p = c.pe_zi || {}; return k in p ? (p[k] && p[k].length ? p[k] : null) : c.obisnuit && c.obisnuit.length ? c.obisnuit : null; };
const clInchis = (c, zi) => (c.inchis || []).find(x => x.de <= zi && zi <= x.pana) || null;
const clComenzi = (d, id, zi) => d.comenzi.filter(o => o.client_id === id && o.zi === zi && o.stare === 'trimisa');
const clMesaje = (d, id, zi) => d.mesaje.filter(m => m.client_id === id && m.zi === zi).sort((a, b) => a.la < b.la ? -1 : a.la > b.la ? 1 : 0);
// Baza unei schimbări: comanda dată; la clientul cu comandă fixă, și cea obișnuită, fiindcă ea e deja în vigoare.
const clBaza = (d, c, zi, care) => { if (care === 'obisnuit') return clObisnuit(c, zi); if (care === 'ultima') return (d.ultime || {})[c.id] || null; const O = clComenzi(d, c.id, zi); return O.length > 1 ? null : O.length ? O[0].linii : c.fel === 'fixa' ? clObisnuit(c, zi) : null; };

// Un client într-o zi. stare: neclar, renunta (a scris „nu” după ce comanda era dată), comanda, anulata, inchis, nimic, fixa (n-a fost încă scrisă de bază), asteapta (întrebat, nu a răspuns), tacut (a trecut ora), urmeaza (încă nu l-am întrebat), fara.
// linii: exact ce are producția, adică numai comenzi scrise în cmd_comenzi. propus: ce urmează sau ce i s-a trimis spre confirmare; nu se produce și nu intră în total.
function clRand(d, c, zi, t) {
  const O = clComenzi(d, c.id, zi), M = clMesaje(d, c.id, zi), ob = clObisnuit(c, zi), inchis = clInchis(c, zi), ultim = M[M.length - 1] || null, neclare = M.filter(m => m.fel === 'neclar' && !m.rezolvat);
  const r = { client: c, zi, comenzi: O, comanda: O.length === 1 ? O[0] : null, mesaje: neclare.length ? neclare : ultim && ultim.text ? [ultim] : [], inchis, linii: O.flatMap(o => o.linii.filter(l => l.stare !== 'refuzata')), propus: null };
  if (neclare.length) return { ...r, stare: 'neclar' };
  if (O.length) return { ...r, stare: ultim && ultim.fel === 'nimic' && !ultim.rezolvat && O.every(o => Date.parse(ultim.la) > Date.parse(o.updated_at)) ? 'renunta' : 'comanda' };
  if (ultim && ultim.fel === 'nimic') return { ...r, stare: 'nimic' };
  if (d.comenzi.some(o => o.client_id === c.id && o.zi === zi && o.stare === 'anulata')) return { ...r, stare: 'anulata' };
  if (inchis) return { ...r, stare: 'inchis' };
  if (c.fel === 'cere' || !ob || zi <= d.azi) return { ...r, stare: 'fara' };
  if (c.fel === 'fixa') return { ...r, stare: 'fixa', propus: ob };
  if (zi !== clZiPlus(d.azi, 1)) return { ...r, stare: 'urmeaza', propus: ob };
  return { ...r, stare: t.now < t.moment(d.azi, d.termen) ? 'asteapta' : 'tacut', propus: ob };
}
// Toți clienții, plus comenzile scrise pentru cineva care nu e în listă: altfel totalul ar fi mai mic decât ce are producția.
function clZi(d, zi, t) {
  const stiuti = new Set(d.clienti.map(c => c.id));
  return d.clienti.map(c => clRand(d, c, zi, t)).concat(d.comenzi.filter(o => o.zi === zi && o.stare === 'trimisa' && !stiuti.has(o.client_id)).map(o => ({ client: { id: 'o' + o.id, nume: o.client_nume, ora: o.ora, livrare: o.livrare, fel: 'cere', obisnuit: [], strain: true }, zi, comenzi: [o], comanda: o, mesaje: [], inchis: null, linii: o.linii.filter(l => l.stare !== 'refuzata'), propus: null, stare: 'comanda' })));
}

// Ce are de hotărât coordonatorul: mesajele neclare, cine a renunțat după ce comanda era dată și, după ora-limită, cine nu a răspuns. Fiecare variantă arată comanda întreagă, gata socotită.
// lipsa: câte variante nu s-au putut socoti; cardul o spune, ca varianta rămasă să nu pară singura.
function clHotarari(d, t) {
  const out = [], maine = clZiPlus(d.azi, 1), C = new Map(d.clienti.map(c => [c.id, c]));
  for (const m of [...d.mesaje].sort((a, b) => a.zi === b.zi ? (a.la < b.la ? -1 : 1) : a.zi < b.zi ? -1 : 1)) {
    const c = C.get(m.client_id); if (!c || m.rezolvat || m.zi < d.azi) continue;
    if (m.fel === 'neclar') { const V = (m.variante || []).map(v => ({ et: v.et, linii: clAplica(clBaza(d, c, m.zi, v.baza), v) })), bune = V.filter(v => v.linii); out.push({ id: 'cl:m' + m.id, ce: 'neclar', client: c, zi: m.zi, mesaj: m, intrebare: m.intrebare || '', deLa: null, variante: bune, lipsa: V.length - bune.length }); }
    else if (m.fel === 'nimic') { const r = clRand(d, c, m.zi, t); if (r.stare === 'renunta' && r.mesaje[0] === m && r.comanda) out.push({ id: 'cl:m' + m.id, ce: 'renunta', client: c, zi: m.zi, mesaj: m, intrebare: 'Comanda e deja la producție.', deLa: null, lipsa: 0, variante: [{ et: 'Anulează comanda', linii: [] }, { et: 'Rămâne comanda', linii: r.comanda.linii }] }); }
  }
  const termen = t.moment(d.azi, d.termen);
  for (const r of d.clienti.map(c => clRand(d, c, maine, t))) if (r.stare === 'asteapta' || r.stare === 'tacut')
    out.push({ id: `cl:t${r.client.id}:${maine}`, ce: 'tacut', client: r.client, zi: maine, mesaj: null, intrebare: '', deLa: termen, lipsa: 0, variante: [{ et: 'Ca de obicei', linii: r.propus }, { et: 'Nimic', linii: [] }] });
  return out;
}
// Totalul de produs, pe secții. Intră doar comenzile sigure; propunerile fără răspuns nu.
function clTotal(randuri) {
  const S = new Map();
  for (const r of randuri) for (const l of r.linii) {
    if (!S.has(l.sectie)) S.set(l.sectie, new Map()); const P = S.get(l.sectie), k = clCheie(l);
    const x = P.get(k) || P.set(k, { produs: l.produs, detalii: l.detalii || '', unitate: l.unitate || 'buc', n: 0, clienti: 0 }).get(k); x.n = clRotund(x.n + l.cantitate); x.clienti++;
  }
  return [...S].map(([sectie, P]) => ({ sectie, produse: [...P.values()].sort((a, b) => a.produs.localeCompare(b.produs, 'ro') || a.detalii.localeCompare(b.detalii, 'ro')) })).sort((a, b) => a.sectie.localeCompare(b.sectie, 'ro'));
}
// O cantitate scrisă de mână. La bucăți, „1.500” e o mie cinci sute; la kg nu se știe, deci nu se primește. null: nu e un număr bun.
function clCantitate(text, unitate) {
  const x = String(text === undefined || text === null ? '' : text).trim(), buc = !unitate || unitate === 'buc'; let n = null;
  if (/^\d{1,5}$/.test(x)) n = +x; else if (buc && /^\d{1,2}\.\d{3}$/.test(x)) n = +x.replace('.', ''); else if (!buc && /^\d{1,5}(,\d{1,3}|\.\d{1,2})$/.test(x)) n = +x.replace(',', '.');
  return n > 0 ? n : null;
}
// Suma pe fiecare unitate: bucățile nu se adună cu kilogramele.
function clSume(linii) { const S = new Map(); for (const l of linii) { const u = l.unitate || 'buc'; S.set(u, clRotund((S.get(u) || 0) + (l.n === undefined ? l.cantitate : l.n))); } return [...S].map(([unitate, n]) => ({ unitate, n })); }
// O comandă e târzie după ora la care a scris clientul; dacă a spus-o la telefon, după ora la care se scrie.
const clTarzie = (d, zi, la, t) => la > t.moment(clZiPlus(zi, -1), d.termen);

if (typeof module !== 'undefined') module.exports = { clZiPlus, clAplica, clObisnuit, clInchis, clRand, clZi, clHotarari, clTotal, clSume, clTarzie, clCantitate };
