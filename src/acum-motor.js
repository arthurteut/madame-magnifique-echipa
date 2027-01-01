// ---------- Motorul „Următorul pas” ----------
// Funcții pure: primesc tot ce știe pagina (ctx) și „acum” (ctx.now, în milisecunde) și spun ce are omul de făcut.
// Fără DOM și fără rețea, ca să poată fi probate cu node (tools/banc/test_motor.js).
//
// ctx: { now, azi, moment(zi, ora) → ms, eu: { id, areTura }, pontaj, ture, colegi, ore: { opens, closes }, fise, runs, marks,
//        comenzi, sectii, livrari: { sofer, birou, lista }, agenda, semnalari, mesaje: { mie, cu_drum }, marfa, fabrica, evenimente, productie: { responsabili, stari }, clienti: din clHotarari, b2b, amanari, disparute, fortat }
const AC_MIN = 60000;
const AC_INAINTE = 15 * AC_MIN;         // un pas cu oră devine curent cu 15 minute înainte
const AC_TOLERANTA = 15 * AC_MIN;       // și e „în urmă” la 15 minute după ora lui
const AC_INCHIDERE = 60 * AC_MIN;       // fișa de închidere începe cu o oră înainte de închidere
const AC_VENIRE = 60 * AC_MIN;          // „Începe tura” apare cu o oră înainte de tură
const AC_UITATA = 14 * 60 * AC_MIN;     // o tură deschisă de mai mult de atât, din altă zi, e un clock-out uitat
const acZi = (d, n) => { const x = new Date(d + 'T12:00:00Z'); x.setUTCDate(x.getUTCDate() + n); return x.toISOString().slice(0, 10); };
const acMs = t => t ? new Date(t).getTime() : null;
const acOraDin = s => { const m = String(s || '').match(/(\d{1,2})[:.](\d{2})/); return m && +m[1] < 24 && +m[2] < 60 ? m[1].padStart(2, '0') + ':' + m[2] : ''; };

// Sarcinile nu au ore, ci momente ale zilei. Ora vine mereu din programul locației, deci se potrivește și sâmbăta, și duminica.
// ord: locul în zi; la: ora momentului (doar pentru calcul); deLa: de când apare; termen: abia după el e „în urmă”.
const AC_PRANZ = '11:00', AC_DUPA_PRANZ = '16:00', AC_SEARA = '18:00';
const acScade = (ora, min) => { const [h, m] = ora.split(':').map(Number), x = h * 60 + m - min; return String(Math.floor(x / 60)).padStart(2, '0') + ':' + String(x % 60).padStart(2, '0'); };
function acMoment(text, ore) {
  const s = String(text || ''), o = ore && ore.opens || '', c = ore && ore.closes || '', are = re => re.test(s);
  const m = s.match(/cu (\d{1,2}) de minute înainte de închidere/i);
  if (m) { const la = c && acScade(c, +m[1]); return { ord: 6, nume: `Cu ${m[1]} de minute înainte de închidere`, la, deLa: c && acScade(c, 60), termen: la }; }
  if (are(/înainte de deschidere/i)) return { ord: 0, nume: 'Înainte de deschidere', la: o, deLa: '', termen: o };
  if (are(/la sosirea mărfii/i)) return { ord: 1, nume: 'La sosirea mărfii', la: o, deLa: o, termen: '' };
  if (are(/după prânz/i)) { const la = !c || acScade(c, 60) > AC_DUPA_PRANZ ? AC_DUPA_PRANZ : acScade(c, 60); return { ord: 5, nume: 'După prânz', la, deLa: la, termen: '' }; }
  if (are(/la prânz/i)) return { ord: 3, nume: 'La prânz', la: AC_PRANZ, deLa: AC_PRANZ, termen: '' };
  if (are(/înainte de închidere/i)) return { ord: 7, nume: 'Înainte de închidere', la: c, deLa: c && acScade(c, 60), termen: c };
  if (are(/după închidere/i)) return { ord: 9, nume: 'După închidere', la: c, deLa: c && acScade(c, 60), termen: '' };
  return null;
}

// Tura omului: cea în care e (după pontaj) sau cea care urmează azi. O tură fără pontaj (training) stă separat, în „training”: se vede, dar nu cere nimic. O tură care trece de miezul nopții se termină a doua zi.
function acTura(c) {
  const ture = (c.ture || []).map(t => { const a = String(t.starts).slice(0, 5), b = String(t.ends).slice(0, 5);
    return { ...t, inceput: c.moment(t.day, a), sfarsit: c.moment(b <= a ? acZi(t.day, 1) : t.day, b) }; }).sort((x, y) => x.inceput - y.inceput);
  const pontaj = c.pontaj || [], deschis = pontaj.find(p => !p.clock_out) || null;
  if (deschis) {
    const la = acMs(deschis.clock_in), aici = ture.filter(t => t.space_id === deschis.space_id && t.sfarsit > la);
    const tura = ture.find(t => deschis.shift_id && t.id === deschis.shift_id) || aici.filter(t => t.inceput <= la + 3 * AC_VENIRE).pop() || null;
    return { deschis, tura, uitata: c.now - la > AC_UITATA && !(tura && c.now < tura.sfarsit) };
  }
  const facuta = t => pontaj.some(p => p.clock_out && (p.shift_id ? p.shift_id === t.id : p.space_id === t.space_id && acMs(p.clock_in) >= t.inceput - 3 * AC_VENIRE && acMs(p.clock_in) < t.sfarsit));
  const vii = ture.filter(t => t.sfarsit > c.now), azi = vii.filter(t => t.day <= c.azi && !t.fara_pontaj), tura = azi.find(t => !facuta(t)) || null;
  return { deschis: null, tura, reluata: azi.find(facuta) || null, training: ture.filter(t => t.fara_pontaj && t.day === c.azi && !facuta(t) && (t.sfarsit > c.now || !tura))[0] || null,
    incheiat: pontaj.some(p => p.clock_out && c.now - acMs(p.clock_out) < 12 * 60 * AC_MIN), urmatoarea: vii.find(t => t.day > c.azi) || null };
}

// Pașii zilei, în ordinea în care se fac. rang: 0 pontaj, .5 pericol în produs, 1 în urmă, 2 deschiderea, 3 cu termen, 4 comenzi, 5 fără oră, 6 mai puțin grabnic, 9 plecarea.
function pasiiZilei(c) {
  const T = acTura(c), out = [], now = c.now, amanari = c.amanari || {};
  const pune = p => { out.push({ gata: false, rang: 5, deLa: null, termen: null, cat: 1, facut: p.gata ? 1 : 0, tip: 'pas', ...p, ord: out.length }); };
  if (T.deschis && T.uitata) pune({ id: 'iesire', fel: 'pontaj', ce: 'iesire', uitata: true, etapa: 'Tura', rang: 0, space_id: T.deschis.space_id, titlu: 'Încheie tura' });
  if (!T.deschis && T.tura) pune({ id: 'intrare', fel: 'pontaj', ce: 'intrare', etapa: 'Tura', rang: 0, space_id: T.tura.space_id, tura: T.tura, deLa: T.tura.inceput - AC_VENIRE, ora: String(T.tura.starts).slice(0, 5), titlu: 'Începe tura' });
  if (T.deschis && !T.uitata) { acFise(c, T, pune); acVitrina(c, T, pune); acProductie(c, T, pune); acAgenda(c, pune); acComenzi(c, pune); acDeGatit(c, pune); acDeTerminat(c, pune); acSemnalari(c, pune); acMesaje(c, pune); acMarfa(c, pune); acFabrica(c, T, pune); }
  else if (c.b2b || (c.livrari && c.livrari.sofer)) acProductie(c, T, pune);   // șoferul și biroul lucrează și fără tură pusă
  acLivrari(c, pune); if (T.deschis || c.b2b) acB2B(c, pune);
  // Ce a dispărut din liste (o comandă confirmată, o livrare preluată de altul) rămâne numărat ca făcut, ca numerele să nu sară înapoi.
  for (const d of c.disparute || []) if (!out.some(p => p.id === d.id)) pune({ ...d, fel: 'disparut', gata: true, facut: d.cat || 1 });
  if (T.deschis && !T.uitata) {
    // Plecarea e mereu ultima: întâi se închid pașii rămași.
    const sf = T.tura ? T.tura.sfarsit : c.ore && c.ore.closes ? c.moment(c.azi, c.ore.closes) : null;
    pune({ id: 'iesire', fel: 'pontaj', ce: 'iesire', etapa: out.some(p => p.etapa === 'Închidere') ? 'Închidere' : 'Tura', rang: 9, space_id: T.deschis.space_id, tura: T.tura,
      deLa: sf ? sf - AC_INAINTE : Infinity, termen: sf, ora: T.tura ? String(T.tura.ends).slice(0, 5) : c.ore && c.ore.closes || '', titlu: 'Încheie tura' });
  }
  for (const p of out) {
    p.amanat = amanari[p.id] > now ? amanari[p.id] : 0;
    if (p.amanat > now + 48 * 60 * AC_MIN) { p.gata = true; p.facut = p.cat; }   // „Am văzut” / „Nu o iau eu”: gata pentru azi, nu doar amânat
    if (p.fel === 'gatit' && p.amanat) { p.gata = true; p.facut = p.cat; p.de = 'eu'; p.amanat = 0; }   // Done pe comanda clientului e lucru făcut
    p.activ = !p.gata && !p.amanat && (p.deLa === null || now >= p.deLa);
    p.intarziat = !p.gata && p.termen !== null && now > p.termen + (p.toleranta || 0);
    if (p.intarziat && p.rang > 1 && p.rang < 9) p.rang = 1;
  }
  const t = p => p.termen === null ? Infinity : p.termen;
  return out.sort((a, b) => a.rang - b.rang || (t(a) === t(b) ? 0 : t(a) - t(b)) || a.ord - b.ord);
}

function acFise(c, T, pune) {
  const now = c.now, tura = T.tura, intrare = acMs(T.deschis.clock_in), start = tura ? Math.min(intrare, tura.inceput) : intrare;
  const ore = c.ore || {}, opens = ore.opens ? c.moment(c.azi, ore.opens) : null, closes = ore.closes ? c.moment(c.azi, ore.closes) : null;
  const inchideCineva = (c.colegi || []).some(x => x.closes) || !!(tura && tura.closes);
  // Cine vine la mult timp după deschidere nu mai primește fișa ei: verificările de dimineață făcute la prânz ar fi scrise fals.
  const venitTarziu = opens !== null && start > opens + 60 * AC_MIN;
  for (const f of c.fise || []) {
    const run = (c.runs || []).find(r => r.cheie === f.cheie) || null, marks = run ? (c.marks || []).filter(m => m.run_id === run.id) : [];
    const pasi = run ? run.steps : f.pasi, M = new Map(marks.map(m => [m.idx, m])), eu = marks.some(m => m.marked_by === c.eu.id);
    const fel = f.tip === 'alta' ? (/[îi]nceput/i.test(f.titlu) ? 'inceput' : /sf[âa]r[șs]it|final/i.test(f.titlu) ? 'inchidere' : 'alta') : f.tip;
    const aRolului = !!f.doc_id && !!f.rol;      // fișa unui rol o face oricine are rolul; a locației, cine deschide sau închide
    let vad = true, baza = { rang: 5 };
    if (fel === 'deschidere' || fel === 'inceput') {
      const alMeu = aRolului || !!(tura && tura.opens);
      const intarziat = opens !== null && now > opens;
      // Ceilalți o văd doar dacă a rămas în urmă sau nu a început-o nimeni (o fișă deschisă, dar fără nicio bifă, nu e începută).
      vad = fel === 'inceput' || eu || (!!(tura && tura.opens)) || (!venitTarziu && (aRolului || intarziat || !marks.length));
      baza = { rang: alMeu || eu ? 2 : 4, termen: fel === 'deschidere' ? opens : null };
    } else if (fel === 'inchidere') {
      const alMeu = aRolului || !!(tura && tura.closes), sf = tura ? tura.sfarsit : null;
      // Cine închide o are cu o oră înainte de închidere (sau de plecarea lui, dacă e mai devreme). Fără nimeni trecut la închidere, o fac cei care rămân până atunci.
      const la = alMeu && sf !== null ? (closes === null ? sf : Math.min(closes, sf)) : closes === null ? sf : closes;
      vad = alMeu || eu || (closes !== null && now > closes) || (!inchideCineva && (sf === null || closes === null || sf >= closes - AC_INCHIDERE));
      baza = { rang: 3, termen: la, deLa: la === null ? null : la - AC_INCHIDERE };
    }
    if (!vad) continue;
    const etapa = { deschidere: 'Deschidere', inceput: 'Început de tură', zilnic: 'În timpul zilei', inchidere: 'Închidere' }[fel] || f.titlu;
    pasi.forEach((s, i) => {
      const m = M.get(i), ora = fel === 'zilnic' && /^Ora /.test(s.sec || '') ? acOraDin(s.sec) : '', mom = /^taskuri/.test(f.cheie) && !ora ? acMoment(s.sec, ore) : null;
      const ms = x => x ? c.moment(c.azi, x) : null, la = fel === 'zilnic' ? ms(ora || (mom && mom.la)) : null;
      const cand = ora ? { rang: 3, termen: la, deLa: la - AC_INAINTE, toleranta: AC_TOLERANTA, ora } : !mom || !mom.la ? {}
        : fel === 'zilnic' ? { rang: mom.termen ? 3 : 5, termen: ms(mom.termen), deLa: ms(mom.deLa), toleranta: AC_TOLERANTA } : { termen: mom.termen ? Math.min(ms(mom.termen), baza.termen ?? Infinity) : null };   // seara, fișa apare tot cu o oră înainte de închidere
      // Sarcinile cu oră din afara turei mele sunt ale celui de dinainte sau de după.
      if (la !== null && !m && (la < start - AC_INAINTE || (tura && la > tura.sfarsit))) return;
      if (la !== null && m && m.marked_by !== c.eu.id && (la < start - AC_INAINTE || (tura && la > tura.sfarsit))) return;
      pune({ ...baza, ...cand, id: `f:${f.cheie}:${i}`, fel: 'fisa', cheie: f.cheie, idx: i, run_id: run ? run.id : null,
        space_id: T.deschis.space_id, etapa, tip: s.tip, titlu: s.t, u: s.u || '', sec: ora ? '' : s.sec || '', text: s.i || '', detalii: s.d || [], fisa: f.titlu, gata: !!m, de: m ? (m.status === 'nefacut' ? 'nefacut' : m.marked_by === c.eu.id ? 'eu' : 'altul') : '', inchidere: fel === 'inchidere' });
    });
  }
}
// Secția din fabrică: sarcinile sunt ale tuturor din tură și merg în paralel, deci pe „Acum” stă un singur pas, spre ecranul secției. După ultimul Done nu mai apare.
function acFabrica(c, T, pune) {
  const f = c.fabrica; if (!f || !f.pot_apasa || T.deschis.space_id !== f.space_id) return;
  const L = f.sarcini.filter(s => !s.gata_la && (!s.de_la || c.moment(f.zi, s.de_la.slice(0, 5)) <= c.now)); if (!L.length) return;
  pune({ id: 'fab:' + f.sectie, fel: 'link', etapa: 'Secția', titlu: f.nume, text: L.map(s => s.titlu).join(', '), unde: '#/fabrica', buton: 'Deschide', auto: true, rang: 4 });
}
// Vitrina: dimineața ce a venit, seara ce a rămas. Le face responsabilul; când nu e în tură, cine deschide, respectiv cine închide.
function acVitrina(c, T, pune) {   // v.inchide: ora zilei acesteia, când diferă de programul obișnuit (31 decembrie)
  const v = c.vitrina; if (!v || !(v.linii || []).length) return;
  const tura = T.tura, ora = v.inchide || c.ore && c.ore.closes, inchide = ora ? c.moment(c.azi, ora) : tura ? tura.sfarsit : null, resp = v.responsabili || [], eu = resp.includes(c.eu.id);
  const pana = t => { const a = String(t.starts).slice(0, 5), b = String(t.ends).slice(0, 5); return c.moment(b <= a ? acZi(c.azi, 1) : c.azi, b); }, deLaInchidere = inchide === null ? null : inchide - AC_INCHIDERE;
  const altii = (c.colegi || []).filter(t => t.user_id !== c.eu.id && resp.includes(t.user_id)), pas = (ce, titlu, x) => pune({ id: 'vt:' + ce, fel: 'vitrina', ce, titlu, etapa: 'Vitrina', linii: v.linii, gata: !!v[ce + '_gata'], ...x });
  if (eu || (!altii.length && tura && tura.opens)) pas('primit', 'Ce ai primit', { rang: 2 });
  const laInchidere = sf => inchide === null || sf >= inchide;
  if (eu ? !tura || laInchidere(tura.sfarsit) : tura && tura.closes && !altii.some(t => laInchidere(pana(t)))) pas('ramas', 'Ce a rămas', { rang: 3, deLa: deLaInchidere, termen: inchide });
}
// Marfa adusă de șofer: o confirmă omul din magazin. Unde se scrie deja „Ce ai primit”, acela este singurul pas; confirmarea se leagă în bază.
function acMarfa(c, pune) {
  const scrie = c.vitrina && (c.vitrina.linii || []).length && !c.vitrina.primit_gata;
  for (const m of c.marfa || []) if (m.stare === 'livrat' && !(m.fel === 'magazin' && scrie)) pune({ id: 'marfa:' + m.id, fel: 'marfa', marfa: m, etapa: 'Marfa', titlu: 'A venit marfa', rang: 2 });
}
// Producția: artizanul umple întâi, din ce e făcut, ca vitrinele să fie pline la deschidere, apoi face cremele pentru zilele următoare; dacă îi lipsește o cremă, o face întâi pe aceea; magazinul face ce nu i se livrează; gestiunea comandă la furnizori, șoferul cumpără din magazine.
// După Done, dacă o comandă venită târziu schimbă ceva, apare încă un pas, numai cu diferența: pasul făcut rămâne făcut.
function acProductie(c, T, pune) {
  const p = c.productie; if (!p) return;
  const seara = T.tura ? T.tura.sfarsit - AC_INCHIDERE : c.moment(c.azi, AC_SEARA), resp = p.responsabili || [], tura = T.tura;
  const pas = (ce, titlu, etapa, x) => { const s = (p.stari || {})[ce]; if (!s || !(s.plin || s.gata)) return;
    pune({ id: 'pr:' + ce, fel: 'productie', ce, titlu, etapa, gata: s.gata, ...x });
    if (s.gata && s.schimbari.length) pune({ id: 'pr:' + ce + ':nou', fel: 'productie', ce, titlu: 'S-a schimbat după Done', etapa, schimbari: s.schimbari, rang: 2 }); };
  pas('urgent', 'Întâi crema care lipsește', 'Producție', { rang: 2 }); pas('umplere', 'De umplut', 'Producție', { rang: 2 });
  const deLoc = resp.includes(c.eu.id) || !!(tura && tura.opens && !(c.colegi || []).some(t => t.user_id !== c.eu.id && resp.includes(t.user_id)));
  // Ce lipsește ajunge la omul care poate repara. La magazin, la responsabil sau, fără el, la cine deschide.
  for (const q of p.probleme || []) if (!q.cui.includes('magazin') || p.rol !== 'magazin' || deLoc)
    pune({ id: 'pr:lipsa:' + q.k, fel: 'productie', ce: 'lipsa', problema: q, titlu: q.nume, etapa: 'De rezolvat', gata: !!q.rezolvat, rang: 2 });
  pas('creme', 'Cremele de azi', 'Producție', { rang: 2 });
  if (deLoc) pas('local', 'De preparat azi', 'Vitrina', { rang: 2 });
  // Lista se închide seara; dacă ziua ei a trecut și nu are Done, apare imediat.
  const lista = p.listaAzi ? { deLa: seara, moment: 'diseară' } : {};
  pas('furnizor', 'Comandă la furnizori', 'Cumpărături', { rang: 5, ...lista }); pas('magazin', 'De cumpărat din magazine', 'Cumpărături', { rang: 5, ...lista });
}
// Agenda responsabilului: ce e de azi sau în urmă. Cele care se bifează singure (încasări, nota zilei) deschid pagina lor.
function acAgenda(c, pune) {
  for (const t of c.agenda || []) {
    const deFacut = t.stare === 'azi' || t.stare === 'intarziata', azi = (t.date || []).find(d => d.zi === c.azi);
    if (!t.activ || !(deFacut || t.bifat_azi) || !(t.pot_bifa || t.auto)) continue;
    const ora = (azi && azi.ora) || (t.plan && t.plan.ora) || t.ora || '', la = ora ? c.moment(c.azi, ora) : null;
    pune({ id: 'ag:' + t.id, fel: t.auto ? 'link' : 'agenda', auto: t.auto || '', sarcina: t.id, etapa: 'Agenda', titlu: t.titlu, text: t.detaliu || '', unde: t.unde || '', ora, rang: la !== null ? 3 : t.stare === 'intarziata' ? 4 : 5,
      termen: la, deLa: la === null ? null : la - AC_INAINTE, toleranta: AC_TOLERANTA, gata: !deFacut || !!t.bifat_azi });
  }
}
// Artizanul: comanda unui client care se pregătește azi la el în magazin. O schimbare în comandă o aduce înapoi, cu lista nouă.
function acDeGatit(c, pune) {
  for (const o of c.deGatit || []) {
    const L = o.linii.filter(l => l.sectie === 'patiserie' && l.stare !== 'refuzata'), ora = acOraDin(o.ora), sdone = L.some(l => l.gata_la !== undefined), linii = L.filter(l => !l.gata_la); if (o.stare !== 'trimisa' || !L.length) continue;
    pune({ id: 'gatit:' + o.id + ':' + o.updated_at, fel: 'gatit', comanda: o, linii: linii.length ? linii : L, inBaza: sdone, gata: !linii.length, etapa: 'Comenzi', titlu: o.client_nume, ora, rang: 3, termen: ora ? c.moment(o.zi, ora) : null, toleranta: Infinity });
  }
}
// Producția: un card pentru fiecare comandă cu linii ale secțiilor mele care așteaptă răspuns.
function acComenzi(c, pune) {
  const sectii = c.sectii || []; if (!sectii.length) return;
  for (const o of c.comenzi || []) {
    if (o.stare !== 'trimisa') continue;
    const linii = o.linii.filter(l => sectii.includes(l.sectie)), noi = linii.filter(l => l.stare === 'noua'); if (!linii.length) continue;
    pune({ id: 'cmd:' + o.id, fel: 'comanda', comanda: o, linii: noi, etapa: 'Comenzi', titlu: '', rang: 4, termen: c.moment(o.zi, acOraDin(o.ora) || '00:00'), toleranta: Infinity, gata: !noi.length });
  }
}
// Secția: ce a confirmat pentru clienții de azi și de mâine și nu e gata încă. Un card pe comandă, cu Done; patiseria cu loc de pregătire o închide artizanul acelui loc.
function acDeTerminat(c, pune) {
  for (const o of c.deTerminat || []) {
    if (o.stare !== 'trimisa' || o.fel !== 'b2b') continue;
    const L = o.linii.filter(l => l.gata_la !== undefined && l.stare === 'confirmata' && (c.sectii || []).includes(l.sectie) && !(l.sectie === 'patiserie' && o.pregatit_la)), linii = L.filter(l => !l.gata_la), ora = acOraDin(o.ora); if (!L.length) continue;
    pune({ id: 'gata:' + o.id, fel: 'gatit', comanda: o, linii: linii.length ? linii : L, inBaza: true, gata: !linii.length, etapa: 'Comenzi', titlu: o.client_nume, ora, rang: 4, termen: c.moment(o.zi, ora || '00:00'), toleranta: Infinity });
  }
}
// Mesajele care mă așteaptă pe mine: ce s-a cerut, cine a scris, Done.
function acMesaje(c, pune) {
  for (const m of (c.mesaje && c.mesaje.mie) || []) {
    const linii = ['vitrina', 'necesar'].includes(m.fel) ? m.scurt || '' : '';       // la rest contează ce a scris omul
    pune({ id: 'msg:' + m.id, fel: 'mesaj', mesaj: m.id, om: m.fel === 'om', cap: m.fel === 'om' ? 'Mesaj' : m.eticheta, titlu: linii || m.text, text: [linii ? m.text : '', m.de_la, m.unde].filter(Boolean).join(' · '), etapa: 'Mesaje', rang: m.fel === 'neconform' ? .5 : m.urgent ? 2 : ['vitrina', 'defect'].includes(m.fel) ? 3 : 5 });
  }
}
function acSemnalari(c, pune) {
  const cuDrum = new Set((c.mesaje && c.mesaje.cu_drum) || []);      // au deja destinatarii lor
  for (const s of c.semnalari || []) if (s.pot_decide && !cuDrum.has(s.id) && (s.status === 'deschisa' || (s.urgent && s.status === 'in_lucru')))
    pune({ id: 'semn:' + s.id, fel: 'link', etapa: 'De rezolvat', titlu: s.text, text: (s.urgent ? 'Semnalare urgentă' : 'Semnalare') + (s.autor ? ' · ' + s.autor : ''), href: '#/semnalari?s=' + encodeURIComponent(s.space_id), buton: 'Deschide semnalarea', rang: s.urgent ? 2 : 6 });
}
// Șoferul: întâi ce e pe drum, apoi livrările lui după oră, apoi cele libere. Fiecare livrare are trei pași: preiau, am plecat, predau.
function acLivrari(c, pune) {
  const L = c.livrari; if (!L || !L.sofer) return;
  const lista = (L.lista || []).filter(l => l.zi === c.azi && l.stare !== 'anulata' && (l.al_meu || !l.sofer_id));
  for (const l of lista) {
    const ora = acOraDin(l.ora), gata = l.stare === 'livrat' || l.stare === 'problema';
    pune({ id: 'liv:' + l.id, fel: 'livrare', livrare: l, ce: l.stare === 'pe_drum' ? 'predau' : l.al_meu ? 'plec' : 'preiau', etapa: 'Livrări', titlu: '', ora, rang: l.stare === 'pe_drum' ? 2 : l.al_meu ? 3 : 4,
      termen: ora ? c.moment(c.azi, ora) : null, cat: 3, facut: gata ? 3 : l.stare === 'pe_drum' ? 2 : l.al_meu ? 1 : 0, gata });
  }
}
// Coordonatorul B2B (și cine a comandat): ce a refuzat producția, ce nu are răspuns, livrări fără șofer, evenimente.
function acB2B(c, pune) {
  // Mesajele neclare și clienții care nu au răspuns: câte un card. Restul comenzilor intră singure.
  if (c.b2b) for (const h of c.clienti || []) pune({ id: h.id, fel: 'client', ce: h.ce, hotarare: h, etapa: 'Clienți', titlu: h.client.nume, rang: 2, deLa: h.deLa });
  // Pașii comenzilor B2B vin din aceeași socoteală ca pagina lor (cbPasi); fără ea, din răspunsurile secțiilor.
  if (c.b2b && c.cb2b) for (const p of c.cb2b) {
    if (p.fel === 'sarcina') pune({ id: p.id, fel: 'sarcina', sarcina: p.sarcina, cap: p.cap, atent: p.intarziat, etapa: 'B2B', titlu: p.titlu, text: p.text, rang: p.intarziat ? 2 : 4 });
    else if (!p.asteapta) pune({ id: 'cb:' + p.id, fel: 'link', comanda: p.comanda, etapa: 'B2B', cap: p.cap, titlu: p.titlu, text: p.text, href: '#/b2b?c=' + p.comanda.id, buton: 'Deschide comanda', rang: p.rang <= 3 ? 2 : 4 });
  }
  else for (const o of c.comenzi || []) {
    if (o.stare !== 'trimisa' || o.zi < c.azi || !(c.b2b || o.a_mea)) continue;
    const ref = o.linii.filter(l => l.stare === 'refuzata'), noi = o.linii.filter(l => l.stare === 'noua'), href = `#/comenzi?zi=${o.zi}&c=${o.id}`;
    if (ref.length) pune({ id: 'ref:' + o.id + ':' + ref.map(l => l.id).join('-'), fel: 'link', comanda: o, etapa: 'B2B', titlu: 'Producția nu poate: ' + ref.map(l => l.produs).join(', '), text: ref.map(l => l.raspuns).filter(Boolean).join(' · '), href, buton: 'Vezi comanda', vazut: true, rang: 2 });
    if (c.b2b && !c.clienti && noi.length && o.zi <= acZi(c.azi, 1)) pune({ id: 'far:' + o.id, fel: 'link', comanda: o, etapa: 'B2B', titlu: noi.length === 1 ? 'Un produs fără răspuns de la producție' : `${noi.length} produse fără răspuns de la producție`, text: noi.map(l => l.produs).join(', '), href, buton: 'Vezi comanda', rang: 4 });
  }
  if (!c.b2b) return;   // cu lista clienților, răspunsul producției se vede acolo
  for (const l of (c.livrari && c.livrari.lista) || []) {
    const ora = acOraDin(l.ora);
    if (l.stare === 'problema') { if (!(c.cb2b && l.fel === 'comanda')) pune({ id: 'prob:' + l.id, fel: 'link', livrare: l, etapa: 'B2B', titlu: 'Problemă la livrare: ' + l.titlu, text: l.problema || '', href: `#/livrari?zi=${l.zi}&l=${l.id}`, buton: 'Vezi livrarea', vazut: true, rang: 2 }); }
    else if (l.stare === 'de_facut' && !l.sofer_id && l.fel !== 'transfer') pune({ id: 'sof:' + l.id, fel: 'sofer', livrare: l, etapa: 'B2B', titlu: 'Livrare fără șofer: ' + l.titlu, ora, rang: l.zi === c.azi ? 3 : 4, termen: l.zi === c.azi && ora ? c.moment(l.zi, ora) : null });
  }
  for (const e of c.evenimente || []) {
    if (e.anulat || e.zi < c.azi) continue;
    const la = c.moment(e.zi, e.ora_start), href = '#/evenimente?e=' + e.id;
    if (!(e.oameni || []).length && e.zi <= acZi(c.azi, 14)) pune({ id: 'evo:' + e.id, fel: 'link', eveniment: e, etapa: 'B2B', titlu: 'Niciun om la evenimentul „' + e.titlu + '”', text: '', href, buton: 'Alege oamenii', rang: 5 });
    if (la > c.now - 2 * AC_VENIRE) pune({ id: 'ev:' + e.id, fel: 'link', eveniment: e, zi: e.zi, ora: e.ora_start, etapa: 'B2B', titlu: e.titlu, text: e.loc || '', href, buton: 'Vezi evenimentul', vazut: true, rang: 3, deLa: la - 2 * AC_VENIRE, termen: la, toleranta: Infinity });
  }
}

// Pasul de acum. stare: 'lucru', 'la_zi' (nimic scadent), 'inainte' (tura începe mai târziu), 'training' (azi are numai o tură care nu se pontează), 'incheiat', 'liber'.
// pas / total se numără în etapa pasului (marcajele colegilor contează); pas nu trece niciodată de total.
function pasulCurent(c) {
  const P = pasiiZilei(c), T = acTura(c), ramase = P.filter(p => !p.gata), aFortat = c.fortat && ramase.find(p => p.id === c.fortat);
  const cand = p => p.amanat || p.deLa || 0, viitor = ramase.filter(p => !p.activ && cand(p) !== Infinity).sort((a, b) => cand(a) - cand(b) || a.ord - b.ord);
  // Cine e trecut azi în tură începe cu pontajul: până atunci nu primește altceva.
  const intrare = ramase.find(p => p.id === 'intrare');
  let curent = aFortat || (intrare ? (intrare.activ ? intrare : null) : ramase.find(p => p.activ)) || null;
  const general = P.reduce((g, p) => ({ gata: g.gata + p.facut, total: g.total + p.cat }), { gata: 0, total: 0 });
  const iesire = ramase.find(p => p.id === 'iesire') || null;
  const r = { curent, pas: 0, total: 0, etapa: '', urmatorul: null, stare: 'lucru', general, facute: facuteAzi(P, !!T.deschis && !T.uitata), cadran: { gata: general.gata + (T.deschis ? 1 : 0), total: general.total + (T.deschis ? 1 : 0) }, tura: T, iesire, poatePleca: !!(iesire && iesire !== curent && iesire.activ) };
  if (curent) {
    const E = P.filter(p => p.etapa === curent.etapa), gata = E.reduce((n, p) => n + p.facut, 0);
    r.etapa = curent.etapa; r.total = E.reduce((n, p) => n + p.cat, 0); r.pas = Math.min(gata + 1, r.total);
    r.urmatorul = ramase.find(p => p.activ && p !== curent) || viitor.find(p => p !== curent) || null;
    return r;
  }
  if (T.training) return { ...r, stare: 'training', urmatorul: intrare || viitor[0] || null };
  if (intrare) return { ...r, stare: 'inainte', urmatorul: intrare };
  r.urmatorul = viitor[0] || null;
  r.stare = T.deschis || !c.eu.areTura || c.b2b || (c.livrari && c.livrari.sofer) ? 'la_zi' : T.incheiat ? 'incheiat' : 'liber';
  return r;
}
// Ce s-a făcut azi, spus drept: 'eu' numără numai ce se știe sigur că a făcut omul; restul e al echipei. Un pas marcat „nefăcut” sau lăsat deoparte nu se numără.
function facuteAzi(P, inTura) {
  const L = P.filter(p => p.gata && p.fel !== 'disparut' && !p.amanat && p.de !== 'nefacut' && !(p.livrare && p.livrare.stare === 'problema'));
  const eu = L.filter(p => p.fel === 'pontaj' || p.de === 'eu' || (p.fel === 'livrare' && p.livrare.al_meu)).length, start = inTura ? 1 : 0;      // intrarea în tură e primul lucru făcut
  // Ziua e întreagă numai dacă fiecare pas e făcut cu adevărat, după aceeași măsură ca numărul de lângă ea.
  const plan = P.filter(p => p.id !== 'iesire' && p.fel !== 'disparut');
  return { eu: eu + start, total: L.length + start, pontaj: L.filter(p => p.fel === 'pontaj').length + start, din: plan.length + start, tot: plan.every(p => L.includes(p)) };
}
const facuteText = f => !f || !f.total ? '' : f.total === f.pontaj ? 'Primul pas e făcut' : f.eu === f.total ? `Ai făcut ${f.eu}` : `Împreună ați făcut ${f.total}`;
if (typeof module !== 'undefined') module.exports = { facuteAzi, facuteText, acMoment, pasiiZilei, pasulCurent, acTura, acOraDin, acMarfa, acFabrica };
