// ---------- Fabrica: ce e pe ecranul secției, cu apăsările care încă nu au ajuns la bază ----------
// Funcții pure, fără pagină și fără rețea: node tools/banc/test_fabrica.js. Sarcinile, planul și minimele vin din bază (fabrica_ecran, migrarea 0076).
const fbNr = x => Math.round(Number(x) * 1000) / 1000;
// Lista din bază rămâne neatinsă; ce s-a apăsat și se salvează se vede ca făcut. La eroare apăsarea iese din listă, iar ecranul e iar cel dinainte.
function fbAplica(d0, coada) {
  const d = JSON.parse(JSON.stringify(d0));
  for (const a of coada || []) {
    const s = d.sarcini.find(x => x.id === a.sarcina), p = d.productie.find(x => x.produs === a.produs && x.unitate === a.unitate);
    if (a.fel === 'gata' && s && !s.gata_la) Object.assign(s, { gata_de: a.de, gata_la: a.la, pot_anula: true });
    if (a.fel === 'anuleaza' && s) Object.assign(s, { gata_de: null, gata_la: null });
    if (a.fel === 'data') d.date_o_data = d.date_o_data.filter(x => x.id !== a.sarcina);
    if (a.fel === 'stoc') { const x = d.semifabricate.find(y => y.cod === a.cod); if (x) Object.assign(x, { cantitate: a.cantitate, numarat_la: a.la, numarat_de: a.de, stare: x.minim === null ? 'gri' : a.cantitate < x.minim ? 'rosu' : 'verde' }); }
    if (a.fel === 'productie') { if (p) { p.realizat = fbNr((Number(p.realizat) || 0) + a.cantitate); p.stare = p.plan === null ? 'in_plus' : p.realizat < p.plan ? 'sub_plan' : 'gata'; } else d.productie.push({ produs: a.produs, unitate: a.unitate, magazine: null, clienti: null, plan: null, realizat: a.cantitate, stare: 'in_plus' }); }
    if (a.fel === 'rebut') d.rebut.unshift({ nume: a.produs, unitate: a.unitate, cantitate: a.cantitate, motiv: a.motiv, de: a.de, la: a.la, cheie: a.cheie, pot_anula: true });
    if (a.fel === 'rebut_inapoi') d.rebut = d.rebut.filter(x => x.cheie !== a.cheie);
    if (a.fel === 'predare') d.predari.unshift({ id: null, destinatie: a.destinatie, bon: a.bon, de: a.de, la: a.la, preluat_la: null, primit_la: null, pot_anula: false });
    if (a.fel === 'predare_inapoi') d.predari = d.predari.filter(x => x.id !== a.id);
  }
  return d;
}
// Baza scrie rolul după nume („Nume (ROL)”); în secție toți se știu, deci rămâne numele.
const fbNume = n => String(n || '').replace(/\s*\([^)]*\)$/, '');
const fbCurat = d => { for (const o of d.in_tura) o.nume = fbNume(o.nume); for (const s of d.sarcini) if (s.gata_de) s.gata_de = fbNume(s.gata_de); for (const p of d.program) { p.nume = fbNume(p.nume); p.motiv = fbNume(p.motiv); } return d; };
// Pasul deschis singur: prima sarcină nefăcută a cărei oră a venit. Ce începe mai târziu așteaptă la rândul lui.
const fbInceput = (s, zi, acum, moment) => !s.de_la || moment(zi, s.de_la.slice(0, 5)) <= acum;
const fbCurent = (d, acum, moment) => d.sarcini.find(s => !s.gata_la && fbInceput(s, d.zi, acum, moment)) || null;
const fbFacute = d => { const n = d.sarcini.filter(s => s.gata_la).length; return !n ? '' : n === d.sarcini.length ? 'Tot ce era de făcut e făcut' : n === 1 ? 'O sarcină e făcută' : `${n} sarcini sunt făcute`; };
// Planul: cât a cerut fiecare parte și cât mai e de scos. Fără plan nu se inventează nimic.
const fbPlanText = p => [p.magazine ? `${fbScrie(p.magazine)} magazine` : '', p.clienti ? `${fbScrie(p.clienti)} clienți` : ''].filter(Boolean).join(', ') || (p.plan === null ? 'nu este în plan' : '');
const fbRest = p => p.plan === null ? null : Math.max(0, fbNr(p.plan - (Number(p.realizat) || 0))) || null;
const fbScrie = x => String(fbNr(x)).replace('.', ',');
const fbProgText = p => p.stare === 'orar_nefacut' ? 'orarul nu e făcut' : p.stare === 'lipseste_din_orar' ? 'nu este în orar' : p.stare === 'alta_ora' ? 'în orar ' + p.in_orar : '';
const fbBon = s => String(s || '').replace(/[\s.]/g, '');
// Ce lipsește; gol = se poate trimite.
const fbLipsa = a => a.fel === 'stoc' ? (a.cantitate === null || !(a.cantitate >= 0) ? 'Scrie cât este acum.' : '') : a.fel === 'productie' ? (a.cantitate > 0 ? '' : 'Scrie cât a ieșit.')
  : a.fel === 'rebut' ? (!(a.cantitate > 0) ? 'Scrie cât s-a pierdut.' : !a.motiv ? 'Alege motivul.' : '') : a.fel === 'predare' ? (String(a.destinatie || '').trim().length < 2 ? 'Scrie numele de pe bon.' : !a.bon ? 'Scrie numărul bonului. Fără bon nu pleacă nimic.' : !/^\d{3,20}$/.test(a.bon) ? 'Bonul are numai cifre, cel puțin trei.' : '') : '';
// Rebutul și clientul de pe bon: câte un lucru pe ecran. Pe tableta comună se alege la urmă omul.
const fbPasi = (k, id, tableta) => k === 'rebut' ? ['cat', 'motiv', ...(tableta ? ['cine'] : [])] : k === 'predare' && id === '+' ? ['dest', 'bon'] : ['tot'];
const fbPasLipsa = (pas, x) => pas === 'cat' ? (x > 0 ? '' : 'Scrie cât s-a pierdut.') : pas === 'dest' ? (String(x || '').trim().length < 2 ? 'Scrie numele de pe bon.' : '') : '';
if (typeof module !== 'undefined') module.exports = { fbNume, fbCurat, fbAplica, fbCurent, fbInceput, fbFacute, fbPlanText, fbRest, fbScrie, fbProgText, fbBon, fbLipsa, fbPasi, fbPasLipsa };
