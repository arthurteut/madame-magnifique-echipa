// ---------- Motorul producției: comenzi → total → creme → cumpărături → fișa artizanului ----------
// Funcții pure, fără DOM și fără rețea, probate cu node tools/banc/test_productie.js. Rețetele, gramajele, stocul și setările vin din bază; aici sunt numai regulile.
//
// intrare: { sectii: ['patiserie'], setari: { sarje, sarje_zile, liste, sosire, pierdere },     sarje_zile: [{ face: zi, zile: [zile] }], ce se face la o dată anume, în locul ritmului obișnuit
//   magazine: [{ space_id, nume, inchis: [zile] }], fixe: [{ space_id, zi (sau fără, pentru orice zi), linii }],
//   comenzi: [{ fel, zi, stare, space_id, client_nume, oprita, din_fixe, linii: [{ produs_id, produs, sectie, cantitate, unitate, detalii, stare, rest }] }],
//   produse: [{ id, nume, sectie, baza, simplu, compozitie: [{ semi, cantitate, unitate, fara, variante: [{ fara: semi, cantitate, unitate }] }] }],     simplu: nu se umple; fara: ce se scoate la „fără …”; variante: cât se pune din crema aceasta când lipsește cealaltă
//   semifabricate: [{ id, nume, local, direct, metoda, stoc, reteta: { randament, ingrediente: [{ id, nume, cantitate, unitate }] } }],     local: se face în fiecare magazin, nu se livrează; direct: se pune pe produs așa cum e (fructe, brânză), deci numai se cumpără
//   ingrediente: [{ id, nume, sursa, stoc, pas }],     sursa: 'furnizor' (livrează), 'magazin' (se cumpără) sau 'casa' (apa); stoc: { cantitate, unitate, zi }
//   facute: [{ zi, semi: [id] }],     ce creme s-au făcut la fiecare șarjă, din Done; fără semi, toate; fără facute, nu știm și nu ne plângem
//   surse: [{ lista, id, sursa }],     altă sursă decât cea obișnuită, numai pentru lista închisă în ziua aceea
//   netrimise: [{ space_id, zi, motiv }] }     avarie: comanda magazinului trebuia să plece singură și nu a plecat; în zilele obișnuite, nimic
//
// Rotunjirea e mereu în sus: crema la 100 g (în magazin la 10 g), cântărirea la 1 g, cumpărăturile la „pas” (implicit 100 g, 100 ml sau o bucată).
const PR_CREMA = 100, PR_LOCAL = 10, PR_PAS = { g: 100, ml: 100, buc: 1 };
const PR_BUCATA = 300;      // peste atâtea grame de cremă pe bucată, unitatea e aproape sigur greșită
const PR_RANDAMENT = 0.5;   // o rețetă din care iese sub jumătate din ce intră are aproape sigur o unitate greșită
// Ritmul casei vine din bază, nu din cod: sarje [{ face, acopera: [zile] }] și liste [zile] (1 = luni … 7 = duminică). Aici sunt doar cele două valori obișnuite.
const PR_SETARI = { sarje: [], liste: [], sosire: 1, pierdere: 5 };   // sosire: după câte zile vine marfa; pierdere: în %
const PR_UNITATI = { g: ['g', 1], kg: ['g', 1000], ml: ['ml', 1], l: ['ml', 1000], buc: ['buc', 1] };
const prNorm = s => String(s || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ').trim();
const PR_CREME = ['creme', 'local', 'urgent'];      // listele care se cântăresc
const prPentru = R => ({ produse: [...new Set(R.map(r => r.nume))], locuri: [...new Set(R.map(r => r.unde))], spatii: [...new Set(R.filter(r => r.dest.startsWith('m:')).map(r => r.dest.slice(2)))] });
const prSus = (n, pas) => Math.ceil(n / pas - 1e-9) * pas;
const prZi = (d, n) => { const x = new Date(d + 'T12:00:00Z'); x.setUTCDate(x.getUTCDate() + n); return x.toISOString().slice(0, 10); };
const prSapt = d => new Date(d + 'T12:00:00Z').getUTCDay() || 7;
const prZile = (de, pana) => { const L = []; for (let d = de; d <= pana; d = prZi(d, 1)) L.push(d); return L; };
const prSetari = x => ({ ...PR_SETARI, ...((x && x.setari) || {}) });
// O măsură în unitatea de bază (g, ml, buc) sau null, dacă lipsește unitatea ori cantitatea.
function prMasura(x) {
  const u = x && PR_UNITATI[prNorm(x.unitate)], n = x && x.cantitate !== null && x.cantitate !== '' ? Number(x.cantitate) : NaN;
  return u && Number.isFinite(n) && n >= 0 ? { fel: u[0], n: n * u[1] } : null;
}
// Ce se scoate dintr-un produs, după textul liniei: „fără vișine”. neclar: scrie „fără …”, dar rețeta nu știe ce să scoată.
function prVarianta(detalii, produs) {
  const t = prNorm(detalii), C = (produs && produs.compozitie) || [];
  if (/cu sau fara/.test(t)) return { fara: [], neclar: true };
  const bucati = t.match(/\bfara [^,;.]*?(?= cu |[,;.]|$)/g) || [];
  const fara = C.filter(c => c.fara && bucati.some(b => b.includes(prNorm(c.fara).slice(0, -1)))).map(c => c.semi);
  return { fara, neclar: bucati.length > 0 && C.length > 0 && !fara.length };
}
// Rețeta se poate folosi? Cantitățile se scalează după randament (cât iese), nu după suma ingredientelor: ce se pierde la gătit e deja în el.
function prReteta(semi) {
  const r = semi && semi.reteta, L = (r && r.ingrediente) || []; if (!L.length) return { lipsa: 'rețeta lipsește' };
  const iese = prMasura(r.randament); if (!iese || iese.fel !== 'g' || !iese.n) return { lipsa: 'randamentul lipsește sau nu e în kg ori g' };
  const ing = L.map(i => ({ id: i.id, nume: i.nume, ...prMasura(i) })), rau = ing.find(i => !(i.n > 0)); if (rau) return { lipsa: `${rau.nume}: lipsește cantitatea sau unitatea` };
  const intra = ing.reduce((s, i) => s + (i.fel === 'buc' ? 0 : i.n), 0), bucati = ing.some(i => i.fel === 'buc');
  if ((!bucati && iese.n > intra * 1.02) || iese.n < intra * PR_RANDAMENT) return { lipsa: 'o unitate din rețetă pare greșită' };
  return { iese: iese.n, ing };
}
const prCantareste = (R, n) => R.ing.map(i => ({ ...i, n: prSus(i.n * n / R.iese, 1) }));

// ----- Calendarul: șarjele de creme și listele de cumpărături -----
// Șarjele făcute între două zile, cu zilele din calendar pe care le acoperă. Zilele închise ies abia la calcul, după comenzi.
// O dată anume (sarje_zile) trece înaintea ritmului: înlocuiește șarja din ziua ei, iar zilele pe care le acoperă nu mai intră în nicio șarjă obișnuită. Fără zile: în ziua aceea nu se fac creme.
const prAreRitm = x => { const S = prSetari(x); return S.sarje.length > 0 || (S.sarje_zile || []).length > 0; };
function prSarje(x, de, pana) {
  const S = prSetari(x), E = S.sarje_zile || [], luate = E.flatMap(e => e.zile);
  return prZile(de, pana).flatMap(d => { const e = E.find(y => y.face === d); if (e) return [{ face: d, zile: e.zile.filter(z => z > d).sort() }];
    return S.sarje.filter(s => s.face === prSapt(d)).map(s => ({ face: d, zile: prZile(prZi(d, 1), prZi(d, 7)).filter(z => s.acopera.includes(prSapt(z)) && !luate.includes(z)) })); }).filter(s => s.zile.length);
}
// O listă ține de când vine marfa ei până în ajunul zilei în care vine marfa listei următoare.
function prLista(x, inchisa) {
  const S = prSetari(x); if (!inchisa || !S.liste.length) return null; let u = prZi(inchisa, 1); while (!S.liste.includes(prSapt(u))) u = prZi(u, 1);
  const de = prZi(inchisa, S.sosire), pana = prZi(u, S.sosire - 1); return { lista: inchisa, de, pana, urmatoarea: u, zile: prZile(de, pana), sarje: prSarje(x, de, pana) };
}
const prUltimaLista = (x, azi) => { const L = prSetari(x).liste; if (!L.length) return null; let d = azi; for (let i = 0; i < 7 && !L.includes(prSapt(d)); i++) d = prZi(d, -1); return d; };
// Cele patru feluri în care se privește același calcul: artizanul (azi), patronul (mâine), lista de cumpărături, magazinul (azi).
const prPlanAzi = (x, azi) => ({ ...prPlan({ ...x, zi: azi, sarje: prSarje(x, azi, azi), locale: [] }), urgent: prLipsesc(x, azi, azi) });
const prPlanMaine = (x, zi) => prPlan({ ...x, zi, sarje: prSarje(x, prZi(zi, -7), prZi(zi, -1)).filter(s => s.zile.includes(zi)), locale: [] });
const prPlanLista = (x, inchisa) => { const L = prLista(x, inchisa); return L && { ...prPlan({ ...x, zi: null, sarje: L.sarje, locale: L.zile, lista: inchisa }), lista: L }; };

// Umplerea de dimineață folosește ce e făcut deja. Aici sunt cremele pe care ziua le cere și care nu există: nici din șarjele dinainte, nici în stoc.
// Privit din ajun, șarja care se face azi e bună; ce are rețeta greșită se raportează separat.
function prLipsesc(x, zi, azi) {
  if (!prAreRitm(x)) return [];
  const S = prSarje(x, prZi(zi, -7), prZi(zi, -1)).filter(s => s.zile.includes(zi)), facuta = (s, id) => s.face >= azi || !x.facute || x.facute.some(f => f.zi === s.face && (!f.semi || f.semi.map(String).includes(String(id))));
  return prPlan({ ...x, zi, sarje: [{ face: zi, zile: [zi] }], locale: [] }).creme.filter(c => c.n > 0 && !c.lipsa && !S.some(s => facuta(s, c.id)));
}

// ----- Ce lipsește și cine poate repara -----
// Fiecare problemă ajunge la omul care o poate rezolva; patronul o vede doar ca informație. Pleacă de la toți când unul apasă Done sau când datele sunt bune.
// Rezultat: [{ k, fel, nume, ce, produse, locuri, spatii, cui: ['artizan', 'gestiune', 'magazin', 'birou'], pana: { zi, parte }, rezolvat: { de, la } | null }]
const PR_CUI = { crema: ['artizan', 'magazin'], reteta: ['artizan'], gramaj: ['artizan'], baza: ['artizan'], setare: ['artizan'], stoc: ['artizan'], sursa: ['gestiune'], stocIng: ['gestiune'], netrimisa: ['magazin'], comanda: ['magazin'] };
// Problemele unei linii de comandă: fiecare linie e a magazinului ei sau, dacă e a unui client, a biroului. Starea lor o ține baza, pe linie (productie_date.neclare).
const PR_LINII = ['produs', 'unitate', 'varianta', 'client', 'cantitate'];
function prProbleme(x, azi, gata) {
  const maine = prZi(azi, 1), M = new Map(), G = gata || {}, u = prUltimaLista(x, azi), L1 = prLista(x, u), planMaine = prPlanMaine(x, maine);
  const adauga = (p, pana) => {
    const v = M.get(p.k); if (!v) return M.set(p.k, { ...p, produse: [...p.produse], locuri: [...p.locuri], spatii: [...p.spatii], pana });
    for (const c of ['produse', 'locuri', 'spatii']) v[c] = [...new Set([...v[c], ...p[c]])];
    v.clienti = v.clienti || p.clienti;
    if (pana.zi + (pana.parte === 'seara') < v.pana.zi + (v.pana.parte === 'seara')) v.pana = pana;
  };
  const dinPlan = (P, lista) => { for (const l of P.lipsuri) {
    if (PR_LINII.includes(l.fel) && l.zile.length && !l.zile.some(z => z >= azi)) continue;      // livrată deja
    const face = P.creme.filter(c => c.id === l.semi && c.face >= azi).map(c => c.face).sort()[0], zi = l.zile.filter(z => z >= azi).sort()[0] || azi;
    adauga(l, l.fel === 'sursa' || l.fel === 'stocIng' ? { zi: lista && lista > azi ? lista : azi, parte: 'seara' } : l.fel === 'comanda' ? { zi: azi, parte: 'seara' } : { zi: l.semi ? face || azi : zi, parte: 'dimineața' });
  } };
  for (const zi of [azi, maine]) for (const c of prLipsesc(x, zi, azi)) adauga({ k: `crema|${c.id}|${zi}`, fel: 'crema', nume: c.nume, ce: 'nu e făcută', zi, ...c.pentru }, { zi, parte: 'dimineața' });
  for (const f of x.netrimise || []) if (f.zi === maine) { const nume = ((x.magazine || []).find(m => m.space_id === f.space_id) || {}).nume || f.space_id; adauga({ k: `netrimisa|${f.space_id}|${maine}`, fel: 'netrimisa', nume, ce: 'comanda de mâine nu a plecat' + (f.motiv ? ': ' + f.motiv : ''), zi: maine, produse: [], locuri: [nume], spatii: [f.space_id] }, { zi: azi, parte: 'seara' }); }
  dinPlan(prPlanAzi(x, azi)); dinPlan(planMaine); if (L1) for (const l of [u, L1.urmatoarea]) dinPlan(prPlanLista(x, l), l);
  return [...M.values()].map(p => {
    const g = G['lipsa|' + p.k], facut = p.fel === 'crema' && p.zi === azi && G.urgent && G.urgent.zi === azi ? G.urgent : null;
    // Un Done pe ceva legat de o zi rămâne; pe o rețetă sau o sursă ține numai ziua aceea: dacă datele tot lipsesc, a doua zi apare din nou.
    const r = facut || (g && (p.zi || g.zi === azi) ? g : null), cui = (PR_CUI[p.fel] || ['magazin', ...(p.clienti || !p.spatii.length ? ['birou'] : [])]).filter(c => c !== 'magazin' || p.spatii.length);
    return { ...p, cui, rezolvat: r ? { de: r.de || '', la: r.la || '' } : null };
  }).sort(prDupaTermen);
}
const prDupaTermen = (a, b) => a.pana.zi.localeCompare(b.pana.zi) || (a.pana.parte === 'seara') - (b.pana.parte === 'seara');
// Ce are de rezolvat un om. Pe artizan, crema care lipsește chiar azi îl așteaptă deja ca primă sarcină.
const prAleMele = (L, rol, space, azi) => L.filter(p => p.cui.includes(rol) && (rol !== 'magazin' || p.spatii.includes(space)) && !(rol === 'artizan' && p.fel === 'crema' && p.zi === azi));
// Pentru un om, din productie_date: cardurile de comenzi vin din bază, cu lista liniilor lor (chei), numai cele încă deschise. Dacă baza nu le-a putut citi, se văd cele calculate aici, fără listă: Done pe ele cere încă o citire.
const prDeFacut = (d, rol) => { const L = prAleMele(prProbleme(d.intrare, d.azi, d.gata), rol, d.space_id, d.azi); if (!Array.isArray(d.neclare)) return L;
  return [...L.filter(p => !PR_LINII.includes(p.fel)), ...d.neclare.filter(p => p.cui.includes(rol)).map(p => ({ ...p, rezolvat: p.rezolvat ? { de: '', la: '' } : null }))].sort(prDupaTermen); };
// Ajunge la patron ca alarmă numai ce nu a rezolvat nimeni până seara.
const prNerezolvate = (L, eSeara) => eSeara ? L.filter(p => !p.rezolvat) : [];

// Calculul. zi: ziua de umplut și de livrat; sarje: cremele de făcut și zilele lor; locale: zilele pentru care se cumpără și ce se face în magazine.
function prPlan(x) {
  const sarje = x.sarje || [], locale = x.locale || [], zile = [...new Set([x.zi, ...locale, ...sarje.flatMap(s => s.zile)].filter(Boolean))].sort(), pierdere = 1 + prSetari(x).pierdere / 100;
  const sectii = x.sectii || null, lipsuri = [], randuri = [], fixe = [];
  // Fiecare lipsă știe pentru ce produse și ce locuri contează; k o ține aceeași de la un calcul la altul.
  const lipsa = (fel, text, d = {}) => { let l = lipsuri.find(y => y.text === text); const i = text.indexOf(': ');
    if (!l) lipsuri.push(l = { fel, text, k: fel + '|' + text, nume: i < 0 ? text : text.slice(0, i), ce: i < 0 ? '' : text.slice(i + 2), semi: typeof d.semi === 'string' ? d.semi : '', produse: [], locuri: [], spatii: [], zile: [] });
    if (d.dest && !d.dest.startsWith('m:')) l.clienti = true;
    for (const r of d.randuri || (d.unde ? [d] : [])) for (const [c, v] of [['produse', r.nume], ['locuri', r.unde], ['spatii', r.dest && r.dest.startsWith('m:') ? r.dest.slice(2) : ''], ['zile', r.zi]]) if (v && !l[c].includes(v)) l[c].push(v); };
  const cuSemi = ids => randuri.filter(r => (r.semi || []).some(s => ids.includes(s)));
  const dupaId = new Map((x.produse || []).map(p => [String(p.id), p])), dupaNume = new Map((x.produse || []).map(p => [prNorm(p.nume), p]));
  const produsul = l => dupaId.get(String(l.produs_id)) || dupaNume.get(prNorm(l.produs)) || null;
  const aici = l => { const s = (produsul(l) || l).sectie; return !sectii || !s || sectii.includes(s); };
  const linie = (l, d) => {
    const p = produsul(l), nume = p ? p.nume : String(l.produs || 'Produs fără nume'), n = Number(l.cantitate), unitate = l.unitate || 'buc', v = prVarianta(l.detalii, p);
    if (!Number.isFinite(n) || n < 0 || l.cantitate === null || l.cantitate === '') return lipsa('cantitate', `${nume}, ${d.unde}: cantitatea lipsește`, { ...d, nume });
    if (!n) return;
    if (!p) lipsa('produs', `${nume}: nu e în catalog`, { ...d, nume });
    if (unitate !== 'buc' && !(p && p.simplu)) lipsa('unitate', `${nume}, ${d.unde}: comandat în ${unitate}, nu în bucăți`, { ...d, nume });
    if (v.neclar) lipsa('varianta', `${nume}, ${d.unde}: „${l.detalii}” nu e în rețetă`, { ...d, nume });
    const k = [d.zi, d.dest, p ? p.id : prNorm(nume), unitate, prNorm(l.detalii)].join('|'), r = randuri.find(y => y.k === k);
    if (r) r.n += n; else randuri.push({ k, ...d, produs: p, nume, n, unitate, varianta: String(l.detalii || '').trim(), fara: v.fara });
  };

  // Comenzile primite. Un magazin e „fără comandă” dacă nu a trimis nimic din secțiile acestea; o comandă oprită de un om rămâne zero.
  const trimis = new Set();
  for (const c of x.comenzi || []) {
    if (c.stare === 'anulata' || !zile.includes(c.zi)) continue;
    const L = (c.linii || []).filter(aici), mag = c.fel === 'magazin', nume = mag || c.fel === 'intern' ? ((x.magazine || []).find(m => m.space_id === c.space_id) || {}).nume || c.loc || c.space_id : String(c.client_nume || '').trim();
    if (mag && (L.length || c.oprita)) trimis.add(c.zi + '|' + c.space_id);
    if (!L.length) continue;
    if (!nume) lipsa('client', 'O comandă nu are numele clientului');
    const d = { zi: c.zi, dest: mag ? 'm:' + c.space_id : (c.fel === 'intern' ? 'i:' : 'c:') + prNorm(nume), unde: nume || 'Client fără nume', grup: mag || c.fel === 'intern' ? 'magazine' : 'clienti', fixa: false };
    // „din_fixe”: restul comenzii fixe al unui magazin care a comandat și de mână. Cantitatea e cea din „fixe”, afară de linia care e deja numai diferența.
    const F = c.din_fixe ? ((x.fixe || []).find(f => f.space_id === c.space_id && f.zi === c.zi) || {}).linii || [] : [];
    for (const l of L) if (l.stare !== 'refuzata') linie({ ...l, cantitate: l.rest ? l.cantitate : (F.find(f => String(f.produs_id) === String(l.produs_id) && f.produs === l.produs) || l).cantitate }, d);
  }
  for (const zi of zile) for (const m of x.magazine || []) {
    if (trimis.has(zi + '|' + m.space_id) || (m.inchis || []).includes(zi)) continue;
    const F = (x.fixe || []).filter(f => f.space_id === m.space_id), f = F.find(y => y.zi === zi) || F.find(y => !y.zi), L = f ? f.linii.filter(aici) : [];
    if (!L.length) { lipsa('comanda', `${m.nume}: nicio comandă și nicio comandă fixă`, { zi, dest: 'm:' + m.space_id, unde: m.nume }); continue; }
    fixe.push({ zi, space_id: m.space_id, nume: m.nume }); for (const l of L) linie(l, { zi, dest: 'm:' + m.space_id, unde: m.nume, grup: 'magazine', fixa: true });
  }

  // Totalul pe produs și bazele neumplute, pe zile; apoi câtă cremă cere fiecare zi, central și în fiecare magazin.
  const totaluri = [], baze = [], cere = new Map(), inMagazin = new Map(), S = new Map((x.semifabricate || []).map(s => [String(s.id), s]));
  for (const r of randuri) {
    let t = totaluri.find(y => y.zi === r.zi && y.nume === r.nume && y.unitate === r.unitate); if (!t) totaluri.push(t = { zi: r.zi, nume: r.nume, unitate: r.unitate, total: 0, magazine: 0, clienti: 0, variante: {} });
    t.total += r.n; t[r.grup] += r.n; if (r.varianta) t.variante[r.varianta] = (t.variante[r.varianta] || 0) + r.n;
    const p = r.produs; r.umpleri = []; r.semi = []; r.simplu = !!(p && p.simplu); r.faraReteta = !!p && !p.simplu && !(p.compozitie || []).length;
    if (!p || r.unitate !== 'buc') continue;
    if (p.baza) { let b = baze.find(y => y.zi === r.zi && y.nume === p.baza); if (!b) baze.push(b = { zi: r.zi, nume: p.baza, n: 0 }); b.n += r.n; } else lipsa('baza', `${p.nume}: lipsește baza de trimis`, r);
    if (r.faraReteta) lipsa('reteta', `${p.nume}: lipsește rețeta de umplere`, r);
    for (const c of p.simplu ? [] : p.compozitie || []) {
      if (r.fara.includes(c.semi)) continue;
      const s = S.get(String(c.semi)), g = prMasura((c.variante || []).find(v => r.fara.includes(v.fara)) || c), nume = s ? s.nume : String(c.semi), bun = g && g.fel === 'g' && g.n >= 1 && g.n <= PR_BUCATA;
      if (!bun) lipsa('gramaj', `${p.nume}: gramajul de ${nume.toLowerCase()} lipsește sau pare greșit`, r);
      // Ce se face în magazin nu intră în cremele centrale. Pentru un client nu are cine să o facă în altă parte, deci rămâne centrală.
      const direct = !!(s && s.direct), local = !!(s && s.local) && !direct && r.dest.startsWith('m:'), k = String(c.semi), M = local || direct ? inMagazin : cere, kk = local || direct ? [r.zi, r.dest, k].join('|') : k;
      r.semi.push(k); r.umpleri.push({ nume, g: bun ? g.n : null, local });
      if (!M.has(kk)) M.set(kk, { id: k, nume, zi: r.zi, dest: r.dest, unde: r.unde, peZi: {}, neclar: false });
      const q = M.get(kk); if (bun) q.peZi[r.zi] = (q.peZi[r.zi] || 0) + r.n * g.n; else q.neclar = true;
    }
  }
  if (cere.size && !prAreRitm(x) && !sarje.length) lipsa('setare', 'Nu știm în ce zile se fac cremele');
  const creme = [], local = [], nevoie = new Map();
  const cumpara = (ing, semi) => { for (const i of ing) { const k = i.id + '|' + i.fel; if (!nevoie.has(k)) nevoie.set(k, { k, id: i.id, nume: i.nume, fel: i.fel, necesar: 0, semi: [] }); const v = nevoie.get(k); v.necesar += i.n; if (!v.semi.includes(semi)) v.semi.push(semi); } };
  for (const q of cere.values()) {
    const s = S.get(q.id), st = s && s.stoc ? prMasura(s.stoc) : null, R = prReteta(s), inceput = sarje.length ? sarje[0].zile[0] : null;
    if (s && s.stoc && (!st || st.fel !== 'g')) lipsa('stoc', `${q.nume}: stocul nu e în kg ori g`, { semi: q.id, randuri: cuSemi([q.id]) });
    // Din crema rămasă se scoate întâi ce se umple azi; abia restul scade din șarja nouă.
    let stoc = Math.max(0, (st && st.fel === 'g' ? st.n : 0) - (x.zi && inceput && x.zi < inceput ? (q.peZi[x.zi] || 0) * pierdere : 0));
    for (const j of sarje) {
      const acopera = j.zile.filter(z => q.peZi[z] > 0), necesar = acopera.reduce((n, z) => n + q.peZi[z], 0) * pierdere; if (!necesar && !q.neclar) continue;
      const n = prSus(Math.max(0, necesar - stoc), PR_CREMA), rau = R.lipsa || (q.neclar ? 'un gramaj pe bucată lipsește' : ''), ing = rau || !n ? [] : prCantareste(R, n);
      if (R.lipsa) lipsa('reteta', `${q.nume}: ${R.lipsa}`, { semi: q.id, randuri: cuSemi([q.id]) });
      creme.push({ k: q.id + '|' + j.face, id: q.id, nume: q.nume, face: j.face, zile: acopera, peZi: q.peZi, necesar, stoc, n, pas: PR_CREMA, ing, metoda: (s && s.metoda) || '', lipsa: rau, pentru: prPentru(cuSemi([q.id]).filter(r => acopera.includes(r.zi))) });
      stoc = Math.max(0, stoc - necesar); cumpara(ing, q.id);
    }
  }
  for (const q of inMagazin.values()) {
    if (q.zi !== x.zi && !locale.includes(q.zi)) continue;      // se face în ziua ei, nu odată cu șarja centrală
    const s = S.get(q.id), R = prReteta(s), necesar = (q.peZi[q.zi] || 0) * pierdere, n = s.direct ? necesar : prSus(necesar, PR_LOCAL), rau = R.lipsa || (q.neclar ? 'un gramaj pe bucată lipsește' : ''), ing = rau || !n ? [] : prCantareste(R, n);
    if (R.lipsa) lipsa('reteta', `${q.nume}: ${R.lipsa}`, { semi: q.id, randuri: cuSemi([q.id]) });
    if (!s.direct) local.push({ k: [q.zi, q.dest, q.id].join('|'), id: q.id, nume: q.nume, zi: q.zi, zile: [q.zi], dest: q.dest, unde: q.unde, necesar, stoc: 0, n, pas: PR_LOCAL, ing, metoda: s.metoda || '', lipsa: rau });
    if (locale.includes(q.zi)) cumpara(ing, q.id);
  }

  // Cumpărăturile, după stoc, pe două liste: ce livrează furnizorii și ce se ia din magazine. Fără sursă, ingredientul nu dispare: se raportează.
  const I = new Map((x.ingrediente || []).map(i => [String(i.id), i])), ingrediente = [];
  for (const v of nevoie.values()) {
    const i = I.get(String(v.id)) || {}, st = i.stoc ? prMasura(i.stoc) : null, p = i.pas ? prMasura(i.pas) : null, alta = (x.surse || []).find(s => s.lista === x.lista && String(s.id) === String(v.id));
    const cautata = alta ? alta.sursa : i.sursa, sursa = ['furnizor', 'magazin', 'casa'].includes(cautata) ? cautata : '';
    if (i.stoc && (!st || st.fel !== v.fel)) lipsa('stocIng', `${v.nume}: stocul e în altă unitate decât rețeta, nu l-am scăzut`, { randuri: cuSemi(v.semi) });
    const stoc = st && st.fel === v.fel ? st.n : 0, pas = p && p.fel === v.fel && p.n > 0 ? p.n : PR_PAS[v.fel], n = sursa === 'casa' ? 0 : prSus(Math.max(0, v.necesar - stoc), pas);
    if (!sursa && n) lipsa('sursa', `${v.nume}: nu știm de unde se ia`, { randuri: cuSemi(v.semi) });
    ingrediente.push({ ...v, nume: i.nume || v.nume, sursa, schimbata: !!alta, stoc, stocZi: (stoc && i.stoc.zi) || '', pas, n });
  }
  const lista = s => ingrediente.filter(i => i.sursa === s && i.n > 0);
  const umplere = []; for (const r of randuri) { let d = umplere.find(y => y.zi === r.zi && y.dest === r.dest); if (!d) umplere.push(d = { zi: r.zi, dest: r.dest, nume: r.unde, grup: r.grup, fixa: r.fixa, linii: [] }); d.linii.push(r); }
  umplere.sort((a, b) => a.zi.localeCompare(b.zi) || (a.grup === b.grup ? 0 : a.grup === 'magazine' ? -1 : 1));
  return { zi: x.zi || null, zile: zile.filter(z => randuri.some(r => r.zi === z)), totaluri, baze, creme, local, ingrediente, furnizor: lista('furnizor'), magazin: lista('magazin'), faraSursa: lista(''),
    dinStoc: ingrediente.filter(i => i.sursa !== 'casa' && i.stoc > 0 && !i.n), umplere, fixe, lipsuri };
}

// ----- Ce a văzut omul când a apăsat Done și ce s-a schimbat de atunci -----
// ce: 'urgent' (crema fără de care nu se poate umple azi), 'creme', 'umplere', 'local', 'furnizor', 'magazin' sau 'aproba'. Stocul rămâne cel de la Done: marfa abia cumpărată nu apare drept schimbare.
function prAmprenta(plan, ce, vazut) {
  const V = new Map((vazut || []).map(v => [v.k, v]));
  if (ce === 'umplere' || ce === 'aproba') return plan.umplere.filter(d => d.zi === plan.zi).flatMap(d => d.linii.filter(l => ce === 'aproba' || !l.simplu).map(l => ({ k: l.k, nume: l.nume + (l.varianta ? ', ' + l.varianta : ''), unde: d.nume, fel: l.unitate, n: l.n })));
  const L = PR_CREME.includes(ce) ? (plan[ce] || []).filter(c => !c.lipsa).map(c => ({ ...c, fel: 'g' })) : plan.ingrediente.filter(i => i.sursa === ce);
  return L.map(i => { const stoc = V.has(i.k) ? V.get(i.k).stoc : i.stoc; return { k: i.k, nume: i.nume, fel: i.fel, stoc, n: prSus(Math.max(0, i.necesar - stoc), i.pas) }; });
}
function prSchimbari(plan, ce, vazut) {
  if (!vazut) return [];
  // O cremă fără rețetă bună sau un ingredient rămas fără sursă e o lipsă, nu un „nu mai trebuie”.
  const A = new Map(prAmprenta(plan, ce, vazut).map(a => [a.k, a])), V = new Map(vazut.map(v => [v.k, v])), neclar = new Set([...plan.creme, ...plan.local, ...(plan.urgent || [])].filter(c => c.lipsa).map(c => c.k).concat(plan.ingrediente.filter(i => !i.sursa).map(i => i.k)));
  return [...new Set([...V.keys(), ...A.keys()])].filter(k => !neclar.has(k)).map(k => { const a = A.get(k), v = V.get(k), y = a || v, vechi = v ? v.n : 0, nou = a ? a.n : 0; return { k, nume: y.nume, unde: y.unde || '', fel: y.fel, vechi, nou, plus: nou - vechi }; }).filter(s => ce === 'urgent' ? s.plus > 0 : s.plus);      // crema făcută de urgență intră în stoc: nu e „în minus”
}
// Cardul unui om: plin (are ce arăta), gata (a apăsat Done), schimbari (numai diferența de după Done).
function prStare(plan, ce, vazut) {
  const plin = PR_CREME.includes(ce) ? (plan[ce] || []).some(c => c.n > 0 || c.lipsa) : prAmprenta(plan, ce).some(a => a.n > 0);
  return { plin, gata: !!vazut, schimbari: prSchimbari(plan, ce, vazut) };
}
// Cât se cântărește pentru ce s-a adăugat după Done, cu aceeași rețetă.
const prParte = (x, id, n) => { const R = prReteta((x.semifabricate || []).find(s => String(s.id) === String(id))); return R.lipsa ? [] : prCantareste(R, n); };
if (typeof module !== 'undefined') module.exports = { prNorm, prSus, prMasura, prVarianta, prReteta, prSarje, prLista, prUltimaLista, prPlan, prPlanAzi, prPlanMaine, prPlanLista, prAmprenta, prSchimbari, prStare, prParte, prLipsesc, prDeFacut, PR_LINII, prProbleme, prAleMele, prNerezolvate };
