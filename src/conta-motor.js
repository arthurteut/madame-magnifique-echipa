// ---------- Contabilitatea: partea fără pagină (probe: node tools/banc/test_conta.js) ----------
// Baza hotărăște cine vede, ce lipsește și ce e gata (conta_ecran); aici numai se aranjează. Nicio cifră nu se calculează.
const CT_PASI = { balanta: ['Balanța de verificare', 'balanța'], extrase: ['Extrase de cont', 'extrasele de cont'], salarii: ['Salarii și D112', 'salariile și D112'], inventare: ['Inventare', 'inventarele'], inchisa: ['Luna închisă', 'închiderea lunii'] };
const CT_STARI = { lipseste: 'Lipsește', incarcat: 'Încărcat', in_verificare: 'În verificare', validat: 'Validat', inlocuit: 'Înlocuit' };
const CT_SURSE = { softpro: 'SoftPro', banca: 'bancă', spv: 'SPV', gesto: 'Gesto', alta: '' };
const CT_RITM = { lunar: 'lunar', trimestrial: 'trimestrial', anual: 'anual', la_nevoie: 'când e cazul' };
const CT_FAPTE = { incarcat: 'Încărcat', deschis: 'Deschis', validat: 'Validat', inlocuit: 'Înlocuit', pas_gata: 'Pas gata', pas_redeschis: 'Pas redeschis', luna_inchisa: 'Lună închisă', redeschidere_ceruta: 'Redeschidere cerută', luna_redeschisa: 'Lună redeschisă', lista_schimbata: 'Listă schimbată' };
const CT_TIP = { pdf: 'application/pdf', xlsx: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', xls: 'application/vnd.ms-excel', csv: 'text/csv', xml: 'application/xml' };
const CT_LUNI = ['ianuarie', 'februarie', 'martie', 'aprilie', 'mai', 'iunie', 'iulie', 'august', 'septembrie', 'octombrie', 'noiembrie', 'decembrie'];
const ctLuna = l => `${CT_LUNI[+l.slice(5, 7) - 1]} ${l.slice(0, 4)}`, ctZi = z => `${+z.slice(8, 10)} ${CT_LUNI[+z.slice(5, 7) - 1]}`;
const ctLunaBuna = (l, azi) => /^20\d\d-(0[1-9]|1[0-2])-01$/.test(l || '') && l >= '2020-01-01' && l <= azi;
const ctAni = azi => { const a = +azi.slice(0, 4); return [a, a - 1, a - 2]; };
// Fișierul se verifică înainte de drum: tip, mărime, gol.
const ctFisier = (nume, marime) => { const e = (/\.([A-Za-z]+)$/.exec(nume || '') || [])[1]; return !e || !CT_TIP[e.toLowerCase()] ? { rau: 'Se primesc PDF, Excel, CSV și XML.' } : !marime ? { rau: 'Fișierul este gol.' } : marime > 52428800 ? { rau: 'Fișierul are peste 50 MB.' } : { tip: CT_TIP[e.toLowerCase()], nume: nume.length > 180 ? nume.slice(0, 170) + '.' + e : nume }; };
const ctPas = p => ({ ...p, nume: CT_PASI[p.pas][0], scurt: CT_PASI[p.pas][1], stare: p.gata ? 'gata' : p.validate ? 'inceput' : 'gol', text: p.pas === 'inchisa' ? '' : !p.cer ? 'nu se cere luna asta' : `${p.validate} din ${p.cer} validate` });
const ctPasi = d => (d.pasi || []).map(ctPas);
// Pasul de făcut acum: primul neterminat la care omul are acces. Luna se închide numai după ceilalți patru.
const ctUrmator = d => { if (d.inchisa) return null; const P = ctPasi(d), a = P.find(p => !p.gata && p.acces && p.pas !== 'inchisa'); return a || (P.every(p => p.gata || p.pas === 'inchisa') ? P.find(p => p.pas === 'inchisa') : null); };
// Rândurile unui pas: un loc = un document cerut. Locurile la care omul nu are acces se strâng într-un singur rând, fără nume de fișier sau cont.
function ctLocuri(d, alege) {
  const out = [], ascuns = {};
  for (const z of (d.locuri || []).filter(alege)) {
    if (!z.acces) { const a = ascuns[z.fel]; if (a) { a.toate++; a.gata += z.stare === 'validat' ? 1 : 0; continue; } out.push(ascuns[z.fel] = { fel: z.fel, nume: z.nume, inchis: true, toate: 1, gata: z.stare === 'validat' ? 1 : 0, stare: z.stare, documente: [] }); continue; }
    if (z.pe === 'cont' && z.cont === null) continue;
    out.push({ ...z, cheie: [z.fel, z.cont || '', z.magazin || ''].join('|'), titlu: z.eticheta || z.nume, documente: (d.istoric || []).filter(k => k.fel === z.fel && k.stare !== 'inlocuit' && (k.cont || null) === (z.cont || null) && (k.magazin || null) === (z.magazin || null)) });
  }
  return out;
}
const ctStareaInchis = r => r.toate > 1 ? `${r.gata} din ${r.toate} validate` : CT_STARI[r.stare];
// Done: se poate numai când totul e validat; altfel se spune ce mai trebuie.
function ctDone(d, pas) {
  const p = ctPasi(d).find(x => x.pas === pas); if (!p || p.gata || d.inchisa) return { fel: 'gata' };
  if (d.drept !== 'EC') return { fel: 'nu', text: '' };
  if (!p.acces) return { fel: 'nu', text: 'Pasul îl termină cine are acces la documentele lui.' };
  if (d.azi < ctUrmatoarea(d.luna)) return { fel: 'nu', text: `Se închide după ce se termină luna ${ctLuna(d.luna)}.` };
  if (pas === 'inchisa') { const r = ctPasi(d).filter(x => !x.gata && x.pas !== 'inchisa'), n = ctNeclare(d); return r.length ? { fel: 'nu', text: `Mai trebuie: ${r.map(x => x.scurt).join(', ')}.` } : n ? { fel: 'nu', text: n === 1 ? 'Mai este un rând de lămurit.' : `Mai sunt ${n} rânduri de lămurit.` } : { fel: 'done' }; }
  if (pas === 'extrase' && !(d.conturi || []).length) return { fel: 'nu', text: 'Adaugă întâi conturile bancare.' };
  const L = ctLocuri(d, z => z.pas === pas && z.stare !== 'validat'); return L.length ? { fel: 'nu', text: `Mai trebuie validat: ${L.map(x => x.titlu).join(', ')}.` } : { fel: 'done' };
}
const ctUrmatoarea = l => { const a = +l.slice(0, 4), m = +l.slice(5, 7); return m === 12 ? `${a + 1}-01-01` : `${a}-${String(m + 1).padStart(2, '0')}-01`; };
const ctNeclare = d => { const g = d.gatekeeper || {}; return (g.linii || 0) + (g.bonuri || 0) + (g.documente || 0); };
const ctGate = d => { const n = ctNeclare(d); return n ? [n === 1 ? 'Un rând de lămurit' : `${n} rânduri de lămurit`, 'rau'] : (d.gatekeeper || {}).stare === 'curat' ? ['Gatekeeper-ul este curat', 'gata'] : ['P&L-ul lunii nu a trecut încă prin Gatekeeper', 'galben']; };
// Termenele: numai ce nu e validat; întâi cele cu dată, apoi cele de stabilit. Întârziat = termenul a trecut.
const ctTermene = d => { const v = new Set(); return (d.locuri || []).filter(z => z.stare !== 'validat' && ['spv', 'banca', 'softpro'].includes(z.sursa) && z.pe === 'firma' && !v.has(z.fel) && v.add(z.fel)).filter(z => z.termen !== 'de_stabilit' || z.sursa === 'spv').map(z => ({ fel: z.fel, nume: z.nume, termen: z.termen === 'de_stabilit' ? null : z.termen, tarziu: z.termen !== 'de_stabilit' && z.termen < d.azi })).sort((a, b) => (a.termen || '9').localeCompare(b.termen || '9')); };
if (typeof module !== 'undefined') module.exports = { ctLuna, ctZi, ctLunaBuna, ctAni, ctFisier, ctPasi, ctUrmator, ctLocuri, ctStareaInchis, ctDone, ctUrmatoarea, ctNeclare, ctGate, ctTermene };
