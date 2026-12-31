// ---------- Fișele magazinului: ce pas urmează la curățenie, la recepția pâinii și la bonul de patiserie (funcții pure: node tools/banc/test_fise.js) ----------
// Lista și produsele vin din bază (0102). Ce nu s-a răspuns rămâne „de stabilit”; 0 se scrie numai de om.
const FM_FISE = { paine: { nume: 'Recepția pâinii', ce: 'Ce pâine a venit?', ajutor: 'Alege tot ce scrie pe aviz și tot ce ai găsit în lăzi.', hartie: ['cât scrie pe aviz?', 'Avizul nu se modifică.'], gasit: ['cât ai găsit?', 'Numără-le pe cele primite.'], gasitKg: ['câte kilograme ai găsit?', 'Cifra de pe cântar.'], trimite: 'Trimiți recepția?', cap: ['aviz', 'găsit'] },
  patiserie: { nume: 'Bonul de patiserie', ce: 'Ce s-a făcut în magazin?', ajutor: 'Numai ce au terminat artizanii aici.', hartie: ['cât e pe bonul de predare?', 'De pe bonul din Gesto.'], gasit: ['cât s-a făcut?', 'Numără-le pe cele terminate.'], trimite: 'Trimiți bonul?', cap: ['bon', 'făcut'] } };
const FM_ZONE = { baie_clienti: ['Baia clienților', 'Magazinul are baie pentru clienți?'], baie_personal: ['Baia personalului', 'Magazinul are baie pentru personal?'], sala: ['Sala', 'Magazinul are sală?'], depozitare: ['Depozitarea', 'Magazinul are spațiu de depozitare?'], terasa: ['Terasa', 'Magazinul are terasă?'] };
const FM_RITM = { zilnic: '', saptamanal: 'o dată pe săptămână', lunar: 'o dată pe lună' };
const fmNr = n => String(Math.round(n * 1000) / 1000).replace('.', ','), fmDin = (p, L) => L.find(x => String(x.id) === p.slice(1));
const fmAlese = (v, L) => L.filter(x => (v.ce || []).includes(String(x.id)));
// La patiserie întâi ce s-a făcut, apoi bonul; la pâine întâi avizul, apoi ce s-a găsit. Pâinea la kilogram se și numără.
const fmPasi = (fisa, v, L) => ['ce', ...fmAlese(v, L).flatMap(x => fisa === 'paine' ? ['h' + x.id, 'g' + x.id, ...(x.unitate === 'kg' ? ['b' + x.id] : [])] : ['g' + x.id, 'h' + x.id]), 'gata'];
function fmIntreb(fisa, p, v, L) {
  const f = FM_FISE[fisa]; if (p === 'ce') return [f.ce, f.ajutor]; if (p === 'gata') { const d = fmDif(fmLinii(v, L)); return [f.trimite, d ? 'Diferență: ' + d + '. Află responsabilul.' : 'Totul se potrivește.']; }
  const x = fmDin(p, L), [t, a] = p[0] === 'h' ? f.hartie : p[0] === 'b' ? ['câte bucăți?', 'Toate pâinile se numără și se cântăresc.'] : x.unitate === 'kg' ? f.gasitKg : f.gasit; return [`${x.nume}: ${t}`, a];
}
function fmLipsa(p, v, L) {
  if (p === 'gata') return ''; if (p === 'ce') return fmAlese(v, L).length ? '' : 'Alege cel puțin un produs.';
  const n = v[p], buc = p[0] === 'b' || fmDin(p, L).unitate === 'buc'; if (n === null || n === undefined || !Number.isFinite(n) || n < 0) return 'Scrie cât. Dacă nu e nimic, scrie 0.';
  return n > 9999 ? 'Numărul este prea mare. Verifică-l.' : buc && n % 1 ? 'Bucățile se scriu întregi.' : '';
}
const fmLinii = (v, L) => fmAlese(v, L).map(x => ({ id: x.id, nume: x.nume, unitate: x.unitate, gasit: v['g' + x.id], hartie: v['h' + x.id], bucati: x.unitate === 'kg' && v['b' + x.id] !== undefined ? v['b' + x.id] : null }));
// Mai puțin decât pe hârtie = minus. Calculul de aici e numai pentru ochi; cel care rămâne îl face baza.
const fmDif = linii => linii.map(l => ({ l, d: Math.round((l.gasit - l.hartie) * 1000) / 1000 })).filter(x => x.d).map(({ l, d }) => `${l.nume} ${d > 0 ? '+' : '−'}${fmNr(Math.abs(d))} ${l.unitate}`).join(', ');
const fmTrimis = linii => linii.map(l => ({ id: l.id, gasit: l.gasit, hartie: l.hartie, bucati: l.bucati }));
// Curățenia: o zonă fără răspuns se întreabă întâi (numai responsabilul), apoi primul pas nefăcut.
function fmCurat(d) {
  const z = d.zone.find(x => x.are === null), C = d.curatenie, fac = C.filter(c => c.gata).length, x = C.find(c => !c.gata);
  if (z && d.drept === 'sef') return { fel: 'zona', zona: z.zona, nr: d.zone.filter(q => q.are !== null).length + 1, din: d.zone.length };
  if (!d.zone.length || (z && !C.length)) return { fel: 'stabilit' }; if (!C.length) return { fel: 'nimic' }; return x ? { fel: 'pas', x, nr: fac + 1, din: C.length } : { fel: 'gata', din: C.length };
}
const fmStare = (d, k) => { if (k !== 'curatenie') { const n = d.azi.filter(a => a.fisa === k).length; return !d.produse.some(p => p.fisa === k) ? 'lista de produse e de stabilit' : n === 0 ? 'nescris azi' : n === 1 ? 'scris azi' : `scris de ${n} ori azi`; } const c = fmCurat(d), f = d.curatenie.filter(x => x.gata).length; return c.fel === 'gata' ? 'totul e curat' : c.fel === 'zona' || c.fel === 'stabilit' ? 'de stabilit' : c.fel === 'nimic' ? 'nimic azi' : f ? `împreună ați făcut ${f}` : 'începe'; };
if (typeof module !== 'undefined') module.exports = { FM_FISE, FM_ZONE, fmPasi, fmIntreb, fmLipsa, fmLinii, fmDif, fmTrimis, fmCurat, fmStare };
