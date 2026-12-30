// Previzualizarea: o bază mică în memorie, cu date inventate, în locul Supabase. Nimic nu pleacă din pagină și nimic nu se păstrează.
(function () {
  // ----- Memorie proprie: în iframe, localStorage poate fi interzis -----
  const memorie = () => Object.create({ getItem(k) { return Object.prototype.hasOwnProperty.call(this, k) ? this[k] : null; }, setItem(k, v) { this[k] = String(v); }, removeItem(k) { delete this[k]; }, clear() { for (const k of Object.keys(this)) delete this[k]; } });
  for (const n of ['localStorage', 'sessionStorage']) { const m = memorie(); try { Object.defineProperty(window, n, { configurable: true, get: () => m }); } catch (e) {} }

  // ----- Ceasul demo: o marți inventată, care merge mai departe de la ora rolului (gestiunea și șoferul: joi, când se închide lista) -----
  const Real = Date, ZI = '2027-01-12', la = (o, z = 0) => Real.parse(`${ZI}T${o}:00+02:00`) + z * 864e5, iso = t => new Real(t).toISOString();
  let decalaj = 0;
  window.Date = new Proxy(Real, { construct: (T, a, N) => Reflect.construct(T, a.length ? a : [Real.now() + decalaj], N === window.Date ? T : N), apply: () => new Real(Real.now() + decalaj).toString(), get: (T, k) => k === 'now' ? () => Real.now() + decalaj : T[k] });
  const acum = () => Real.now() + decalaj, zi = n => iso(la('12:00', n)).slice(0, 10), puneOra = t => { decalaj = t - Real.now(); };

  // ----- Rolurile din comutator -----
  const U = n => '00000000-0000-4000-8000-00000000000' + n;
  const ROLURI = { V: [U(1), 'Vânzare', '07:20'], PPT: [U(2), 'Laborator', '05:45'], 'PP + B': [U(7), 'Artizan', '05:45'], GD: [U(8), 'Gestiune', '16:05', 2], LOG: [U(3), 'Șofer', '09:00', 2], RL: [U(4), 'Responsabil', '08:05'], GM: [U(5), 'Patron', '09:30'], AE: [U(6), 'Control', '10:00'], CB2B: [U(9), 'Coordonator B2B', '17:05'], EC: ['00000000-0000-4000-8000-000000000010', 'Contabilitate', '10:00'], DP: ['00000000-0000-4000-8000-000000000011', 'Coordonator producție', '13:20'] };
  let rol = 'V', T, F, VIT, COM, GATA, CLI;
  const ziR = () => ROLURI[rol][3] || 0;      // a câta zi e azi pentru rolul ales

  // ----- Lanțul producției: catalog, rețete și stoc, toate inventate, cu cifre rotunde -----
  const g = (semi, cantitate, fara) => ({ semi, cantitate, unitate: 'g', fara }), P = (id, nume, x = {}, sectie = 'patiserie', optiuni = '') => ({ id, nume, sectie, optiuni, ...x });
  const CATALOG = [P(1, 'Croissant cu unt', { baza: 'Croissant', simplu: true }), P(2, 'Croissant cu fistic', { baza: 'Croissant', compozitie: [g('fistic', 40)] }), P(3, 'Pain au chocolat', { baza: 'Pain au chocolat', simplu: true }),
    P(4, 'Tartă cu fructe', { baza: 'Coajă de tartă', compozitie: [g('frisca', 30)] }), P(5, 'Pâine cu maia', {}, 'brutarie'), P(6, 'Croissant cu cacao și vișine', { baza: 'Croissant bicolor', compozitie: [g('cacao', 30), g('visine', 20, 'vișine')] }, 'patiserie', 'cu sau fără vișine'),
    P(7, 'Daneză cu vanilie', { baza: 'Daneză', compozitie: [g('vanilie', 50)] }), P(8, 'Daneză cu pere și caramel', { baza: 'Daneză', compozitie: [g('caramel', 40)] }), P(9, 'Daneză cu brânză', { baza: 'Daneză' })];
  const i = (id, nume, cantitate, unitate) => ({ id, nume, cantitate, unitate }), reteta = (kg, ...ingrediente) => ({ randament: { cantitate: kg, unitate: 'kg' }, ingrediente });
  const SEMI = [
    { id: 'fistic', nume: 'Cremă de fistic', metoda: 'Fierbe laptele cu zahărul, adaugă pasta de fistic, apoi untul.', reteta: reteta(4, i('lapte', 'Lapte', 2, 'l'), i('pasta', 'Pastă de fistic', 1, 'kg'), i('zahar', 'Zahăr', 1, 'kg'), i('unt', 'Unt', 500, 'g')) },
    { id: 'cacao', nume: 'Cremă de cacao', metoda: 'Fierbe laptele, toarnă peste cacao și zahăr, amestecă până e netedă.', reteta: reteta(5, i('lapte', 'Lapte', 3, 'l'), i('zahar', 'Zahăr', 1.5, 'kg'), i('cacao', 'Cacao', 1, 'kg')) },
    { id: 'visine', nume: 'Coulis de vișine', metoda: 'Fierbe încet până scade, apoi răcește.', reteta: reteta(2, i('visine', 'Vișine congelate', 2, 'kg'), i('zahar', 'Zahăr', 500, 'g'), i('apa', 'Apă', 500, 'ml')) },
    { id: 'vanilie', nume: 'Cremă de vanilie', metoda: 'Încălzește laptele, adaugă gălbenușul și fierbe până se leagă.', stoc: { cantitate: 1, unitate: 'kg', zi: zi(0) }, reteta: reteta(3, i('lapte', 'Lapte', 2.5, 'l'), i('galbenus', 'Gălbenuș', 500, 'g'), i('zahar', 'Zahăr', 500, 'g'), i('vanilie', 'Pastă de vanilie', 50, 'g'), i('lamai', 'Lămâi', 2, 'buc')) },
    { id: 'caramel', nume: 'Caramel sărat', metoda: '', reteta: reteta(3, i('zahar', 'Zahăr', 500, 'kg'), i('unt', 'Unt', 1, 'kg')) },
    { id: 'frisca', nume: 'Frișcă bătută', local: true, metoda: 'Bate frișca rece cu zahărul, chiar înainte de umplere.', reteta: reteta(1, i('frisca', 'Frișcă lichidă', 1, 'l'), i('zahar', 'Zahăr', 100, 'g')) }];
  const stoc = (cantitate, unitate) => ({ cantitate, unitate, zi: zi(0) });
  const INGREDIENTE = [{ id: 'lapte', sursa: 'furnizor', stoc: stoc(2, 'l'), pas: { cantitate: 1, unitate: 'l' } }, { id: 'zahar', sursa: 'furnizor', stoc: stoc(50, 'kg') }, { id: 'unt', sursa: 'furnizor' }, { id: 'cacao', sursa: 'furnizor' }, { id: 'galbenus', sursa: 'furnizor' }, { id: 'frisca', sursa: 'furnizor', pas: { cantitate: 1, unitate: 'l' } },
    { id: 'visine', sursa: 'magazin', pas: { cantitate: 500, unitate: 'g' } }, { id: 'pasta', sursa: 'magazin', stoc: stoc(200, 'g') }, { id: 'lamai', sursa: 'furnizor' }, { id: 'vanilie', sursa: '' }, { id: 'apa', sursa: 'casa' }];
  // Ce primește motorul din pagină. propus: cu schimbările propuse deja puse, cum le vede cine aprobă.
  function intrare(propus) {
    const fin = l => l.schimbat ? l.schimbat.cantitate : VIT.pornit && (VIT.aprobare || propus) ? vtPropus(l) : l.fix, linii = (m, f) => m.linii.map(l => ({ produs_id: l.id, produs: l.produs, cantitate: f(l), unitate: 'buc' }));
    const scrisa = (m, z) => COM.some(c => c.fel === 'magazin' && c.stare === 'trimisa' && c.space_id === m.space_id && c.zi === z), dinTabel = VIT.magazine.flatMap(m => [0, 1].filter(z => !scrisa(m, zi(z)) && (m.trimisa || (z && m.oprita))).map(z => ({ fel: 'magazin', space_id: m.space_id, zi: zi(z), oprita: !!(z && m.oprita), linii: z && m.oprita ? [] : linii(m, z ? fin : l => l.fix) })));
    return { sectii: ['patiserie'], setari: { pierdere: 5, sarje: [{ face: 2, acopera: [3, 4, 5, 6] }, { face: 6, acopera: [7, 1, 2] }], liste: [2, 4] }, magazine: VIT.magazine.map(m => ({ space_id: m.space_id, nume: m.nume, inchis: m.space_id === 'gara' ? [zi(6)] : [] })), fixe: VIT.magazine.flatMap(m => [{ space_id: m.space_id, zi: zi(1), linii: linii(m, fin) }, { space_id: m.space_id, linii: linii(m, l => l.fix) }]),
      facute: [{ zi: zi(-3), semi: ['cacao', 'visine', 'vanilie', 'caramel', 'frisca'] }, ...(ziR() ? [{ zi: zi(0) }] : [])], comenzi: dinTabel.concat(COM), produse: CATALOG, semifabricate: SEMI, ingrediente: INGREDIENTE, surse: [{ lista: zi(2), id: 'lamai', sursa: 'magazin' }] };
  }

  // ----- Comanda magazinelor: aceeași pentru toate rolurile, ca aprobarea unuia să se vadă la celălalt -----
  function vitrina() {
    const L = (id, produs, fix, dorit, motiv, ramas7) => ({ id, produs, unitate: 'buc', fix, dorit, motiv, ramas7, schimbat: null, aprobat: null });
    const D = (...n) => n.map((x, i) => L(6 + i, CATALOG[5 + i].nume, x, x, '', x)); GATA = {};
    const linie = (id, produs, cantitate, detalii = '') => { const p = CATALOG.find(x => x.nume === produs); return { id, a_mea: true, stare: 'noua', produs, sectie: p.sectie, tarzie: false, detalii, raspuns: '', unitate: 'buc', cantitate, produs_id: p.id, modificata: false, raspuns_de: null, raspuns_la: null, gata_la: null }; };
    const locul = (linii, id) => linii.some(l => l.sectie === 'patiserie') ? { pregatit_la: id, pregatit_loc: MAGAZINE.find(m => m.id === id).nume } : { pregatit_la: null, pregatit_loc: null };
    const comanda = (id, z, client_nume, ora, livrare, linii) => ({ id, zi: zi(z), fel: 'b2b', loc: null, ora, nota: '', tura: null, a_mea: false, autor: 'Birou demo', avans: null, linii, motiv: '', stare: 'trimisa', aviz_pe: '', livrare, telefon: '', space_id: null, ...locul(linii, client_nume === 'Hotel Imaginar' ? 'parc' : 'centru'), client_id: (CLI.clienti.find(c => c.nume === client_nume) || {}).id || null, created_at: iso(la('16:00', -1)), updated_at: iso(la('16:00', -1)), client_nume, pot_schimba: false });
    clientii();
    COM = [comanda(1, 0, 'Cafenea Inventată', '11:00', 'Strada Exemplu 1', [linie(1, 'Croissant cu unt', 30), linie(2, 'Tartă cu fructe', 12), linie(4, 'Croissant cu cacao și vișine', 6, 'fără vișine')]), comanda(2, 1, 'Hotel Imaginar', '08:00', 'Strada Exemplu 2', [linie(3, 'Croissant cu unt', 60)]),
      comanda(3, 1, 'Bistro Exemplu', '08:00', 'Strada Exemplu 3', [linie(5, 'Croissant cu cacao și vișine', 8, 'fără vișine'), linie(6, 'Daneză cu vanilie', 10)]), comanda(4, 5, 'Ceainăria Fictivă', '09:00', 'Strada Exemplu 4', [linie(7, 'Croissant cu fistic', 20)]),
      ...[comanda(5, 1, 'Restaurantul Imaginat', '07:30', 'Strada Exemplu 5', [linie(8, 'Pâine cu maia', 25)]), comanda(6, 4, 'Hotel Imaginar', '08:00', 'Strada Exemplu 2', [linie(9, 'Croissant cu unt', 110)]),
        // Comenzile fixe sunt scrise pentru toată săptămâna, ca producția să le vadă din timp.
        ...[2, 3, 6].map((z, i) => comanda(10 + i, z, 'Hotel Imaginar', '08:00', 'Strada Exemplu 2', [linie(20 + i, 'Croissant cu unt', 60)])), ...[2, 3, 4, 6].map((z, i) => comanda(15 + i, z, 'Restaurantul Imaginat', '07:30', 'Strada Exemplu 5', [linie(30 + i, 'Pâine cu maia', 25)]))].map(c => ({ ...c, linii: c.linii.map(l => ({ ...l, stare: 'confirmata', raspuns_de: 'Laborator Demo', raspuns_la: iso(la('17:00', -1)) })) }))];
    VIT = { pornit: true, aprobare: null, limite: { procent: 20, bucati: 2, plina_minute: 90, la_inchidere: [[1, 'Croissant cu unt', 3], [2, 'Croissant cu fistic', 0], [3, 'Pain au chocolat', 2], [4, 'Tartă cu fructe', 0], [5, 'Pâine cu maia', 2]].map(([id, produs, bucati]) => ({ id, produs, bucati })) }, zile: {}, magazine: [
      { space_id: 'centru', nume: 'Magazin Centru', trimisa: true, oprita: null, linii: [L(1, 'Croissant cu unt', 24, 20, 'Aseară au rămas 7 din 24', 34), L(2, 'Croissant cu fistic', 10, 12, 'Aseară s-a terminat la 14:00', 2), L(3, 'Pain au chocolat', 12, 12, '', 11), L(4, 'Tartă cu fructe', 8, 8, '', 9), L(5, 'Pâine cu maia', 15, 15, '', 12), ...D(10, 12, 6, 4)] },
      { space_id: 'parc', nume: 'Magazin Parc', trimisa: true, oprita: null, linii: [L(1, 'Croissant cu unt', 16, 20, 'Târg în parc, mâine de la 10:00', 9), L(2, 'Croissant cu fistic', 8, 8, '', 10), L(3, 'Pain au chocolat', 10, 10, '', 12), L(4, 'Tartă cu fructe', 6, 4, 'Ploaie mâine, aseară au rămas 3 din 6', 17), L(5, 'Pâine cu maia', 10, 10, '', 8), ...D(8, 10, 6, 4)] },
      { space_id: 'gara', nume: 'Magazin Gară', trimisa: false, oprita: null, linii: [L(1, 'Croissant cu unt', 20, 20, '', 11), L(2, 'Croissant cu fistic', 6, 6, '', 4), L(3, 'Pain au chocolat', 8, 8, '', 6), L(4, 'Tartă cu fructe', 4, 4, '', 3), L(5, 'Pâine cu maia', 12, 12, '', 9), ...D(6, 8, 4, 4)] }],
      istoric: [{ la: iso(la('08:10', -1)), cine: 'Patron Demo', ce: 'A aprobat 3 schimbări', motiv: '' }, { la: iso(la('17:20', -4)), cine: 'Control Demo', ce: 'Vitrina plină până la: 1h → 1h30 înainte de închidere', motiv: 'vitrina arăta goală seara' }] };
  }
  // Clienții: fiecare cu comanda lui obișnuită și cu regula lui. Numele, mesajele și cifrele sunt inventate.
  const clL = (produs, cantitate, detalii = '') => { const p = CATALOG.find(x => x.nume === produs); return { produs_id: p.id, produs, sectie: p.sectie, cantitate, unitate: 'buc', detalii }; };
  function clientii() {
    const c = (id, nume, ora, fel, obisnuit, x = {}) => ({ id, nume, ora, livrare: 'Strada Exemplu ' + id, fel, obisnuit, pe_zi: { 7: null }, inchis: [], ...x });
    const m = (id, client_id, z, ziua, ora, text, fel, x = {}) => ({ id, client_id, zi: zi(z), la: iso(la(ora, ziua)), text, fel, intrebare: '', variante: [], rezolvat: null, ...x }), U1 = clL('Croissant cu unt', 10);
    CLI = { inapoi: [], clienti: [c(1, 'Cafenea Inventată', '11:00', 'propusa', [clL('Croissant cu unt', 30), clL('Tartă cu fructe', 12)]), c(2, 'Hotel Imaginar', '08:00', 'fixa', [clL('Croissant cu unt', 60)], { pe_zi: { 6: [clL('Croissant cu unt', 90)], 7: null } }),
      c(3, 'Bistro Exemplu', '08:00', 'propusa', [clL('Croissant cu cacao și vișine', 8, 'fără vișine'), clL('Daneză cu vanilie', 8)]), c(4, 'Ceainăria Fictivă', '09:00', 'cere', []), c(5, 'Restaurantul Imaginat', '07:30', 'fixa', [clL('Pâine cu maia', 25)]),
      c(6, 'Bistroul de Probă', '09:30', 'propusa', [clL('Pâine cu maia', 15)]), c(7, 'Atelierul Demo', '08:30', 'propusa', [clL('Pain au chocolat', 20)]), c(8, 'Cantina Închipuită', '10:00', 'propusa', [clL('Pâine cu maia', 40)], { inchis: [{ de: zi(-2), pana: zi(6) }] })],
      mesaje: [m(1, 3, 1, -1, '16:20', 'Bună ziua! La fel ca data trecută, dar 10 daneze. Mulțumesc!', 'comanda'), m(2, 2, 4, -1, '11:05', 'Only this Saturday 110, please. Next week as usual.', 'comanda'), m(3, 7, 1, 0, '15:40', 'Mâine nu, mulțumim!', 'nimic'),
        m(4, 1, 1, 0, '16:12', 'Bună! Pe mâine mai puneți 10 croissante, vă rog', 'neclar', { intrebare: '10 în plus față de comanda obișnuită sau numai 10?', variante: [{ et: 'Ca de obicei și încă 10', fa: 'aduna', baza: 'obisnuit', linii: [U1] }, { et: 'Numai 10', fa: 'inlocuieste', linii: [U1] }] })] };
  }
  // Numai ce ține de clientul și de ziua aceea: „Anulează” nu atinge altă comandă.
  const clStarea = (id, z) => { const f = x => x.client_id === id && x.zi === z; return { com: copie(COM.filter(f)), mes: copie(CLI.mesaje.filter(f)) }; };
  const clDate = () => ({ azi: zi(ziR()), termen: '17:00', sectii: { patiserie: 'Patiserie', brutarie: 'Brutărie' }, clienti: CLI.clienti, ultime: {}, mesaje: CLI.mesaje.filter(x => Real.parse(x.la) <= acum()), comenzi: COM.filter(c => !['magazin', 'intern'].includes(c.fel)) });
  // Un mesaj venit după ora-limită: comanda intră ca târzie și așteaptă producția.
  function clTarziu() { if (CLI.tarziu) return; CLI.tarziu = true; const c = CLI.clienti[3], linii = [clL('Croissant cu fistic', 6)]; CLI.mesaje.push({ id: 5, client_id: 4, zi: zi(1), la: iso(la('17:02')), text: 'Bună seara, se mai poate 6 croissante cu fistic pe mâine?', fel: 'comanda', intrebare: '', variante: [], rezolvat: null }); clPune(c, zi(1), linii, true); }
  function clPune(c, z, linii, tarzie) {
    const v = COM.find(x => x.client_id === c.id && x.zi === z && x.stare === 'trimisa'), vechi = v ? copie(v.linii) : [], k = l => [l.produs_id, l.detalii, l.cantitate].join('|');
    const id = RPC.cmd_salveaza({ p: { id: v && v.id, fel: 'b2b', zi: z, ora: v ? v.ora : c.ora, nota: v ? v.nota : '', tura: null, avans: null, aviz_pe: '', livrare: v ? v.livrare : c.livrare, telefon: '', space_id: null, client_id: c.id, client_nume: c.nume, linii } });
    // Ce nu s-a schimbat rămâne confirmat; restul se întoarce la producție.
    for (const l of COM.find(x => x.id === id).linii) { const w = vechi.find(x => k(x) === k(l)); if (w) Object.assign(l, w); else Object.assign(l, { tarzie, modificata: vechi.some(x => x.produs_id === l.produs_id && x.detalii === l.detalii) }); }
  }
  const vtPropus = l => { if (l.aprobat !== null) return l.aprobat; const { procent, bucati, la_inchidere } = VIT.limite, minim = (la_inchidere.find(x => x.id === l.id) || { bucati: 0 }).bucati, max = Math.max(Math.floor(l.fix * procent / 100), bucati), x = Math.min(l.fix + max, Math.max(l.fix - max, l.dorit)); return x < l.fix ? Math.min(l.fix, Math.max(x, minim)) : x; };
  const GEST = [['901', 'CROISSANT UNT 65gr', 'buc'], ['903', 'CROISSANT CU CIOCOLATA 110gr', 'buc'], ['902', 'PAINE ALBA CU MAIA 100', 'kg'], ['914', 'DANEZA CU VANILIE', 'buc'], ['905', 'TARTA CU FRUCTE 90gr', 'buc']].map(([cod, nume, unitate]) => ({ cod, nume, unitate })), REB = [], BON = [];
  const MSJ = [], mjNume = u => T.profiles.find(o => o.user_id === u).full_name, mjV = m => ({ ...m, bon: (BON.find(b => REB.some(l => l.mesaj === m.id && l.bon === b.id)) || {}).numar || null, al_meu: m.de === eu(), de_la: mjNume(m.de), de_la_id: m.de, catre: m.cui.map(mjNume), raspuns: '', facut_de: m.facut && mjNume(m.facut), pentru_mine: m.cui.includes(eu()) });
  const mjCui = p => { if (p.fel === 'neconform' && (rol === 'RL' || !/\b(ciob|metal|sarm[ae]\b|alerg[ie])|\bsticla\b/.test(p.text.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '')))) return []; const d = { vitrina: ['RL', 'PP + B'], necesar: ['RL', 'GD'] }[p.fel] || ['RL'], L = p.fel === 'om' ? T.profiles.filter(o => p.catre ? o.user_id === p.catre : o.role_code === p.rol) : T.profiles.filter(o => d.includes(o.role_code)), r = L.map(o => o.user_id).filter(u => u !== eu()); return r.length ? r : T.profiles.filter(o => o.role_code === 'GM').map(o => o.user_id); };
  const vtDif = () => !VIT.pornit || VIT.aprobare ? [] : VIT.magazine.filter(m => !m.oprita).map(m => ({ nume: m.nume, linii: m.linii.filter(l => !l.schimbat && vtPropus(l) !== l.fix).map(l => ({ produs: l.produs, fix: l.fix, propus: vtPropus(l), motiv: l.motiv })) })).filter(m => m.linii.length);
  const vtScrie = (ce, motiv = '') => VIT.istoric.unshift({ la: iso(acum()), cine: ROLURI[rol][1] + ' Demo', ce, motiv });
  const vtZi = s => VIT.zile[s] || (VIT.zile[s] = { primit_gata: false, ramas_gata: false, linii: VIT.magazine.find(m => m.space_id === s).linii.map(l => ({ id: l.id, produs: l.produs, unitate: l.unitate, comandat: l.fix, cantitate: l.fix, ramas: null })) });
  const vtDecizii = () => { const M = vtDif(), n = M.reduce((s, m) => s + m.linii.length, 0), v = GATA.aproba; return [{ org: 'demo', sursa: 'comanda', id: zi(1), eticheta: 'Comanda de mâine', titlu: n === 1 ? 'O schimbare față de comanda fixă' : n + ' schimbări față de comanda fixă', magazine: M, ora_limita: '19:00', de_verificat: [], direct: true, productie: { azi: zi(0), zi: zi(1), intrare: intrare(true), vazut: v ? v.vazut : null, gata: GATA } }]; };

  function datele() {
    const ture = [], tura = (o, s, z, a, b, x) => ture.push({ id: ture.length + 1, user_id: o, space_id: s, day: zi(z), starts: a + ':00', ends: b + ':00', opens: false, closes: false, note: '', ...x });
    tura(U(1), 'centru', 0, '07:30', '19:30', { opens: true, closes: true }); tura(U(1), 'centru', 1, '11:30', '19:30', { closes: true }); tura(U(1), 'centru', 3, '07:30', '15:30', { opens: true });
    tura(U(2), 'laborator', 0, '06:00', '14:00'); tura(U(2), 'laborator', 1, '06:00', '14:00'); tura(U(2), 'laborator', 2, '06:00', '14:00');
    for (const z of [0, 1, 4]) tura(U(7), 'laborator', z, '06:00', '14:00'); for (const z of [2, 3]) tura(U(8), 'depozit', z, '08:00', '17:00');
    tura(U(4), 'centru', 0, '08:00', '19:00'); tura(U(4), 'centru', 1, '08:00', '17:00'); tura(U(4), 'centru', 4, '09:00', '18:00');
    const doc = (id, space_id, title, sf, body) => ({ id, space_id, title, source_file: sf, body, procedure_code: null, role_code: null, module: '', pdf_path: null, position: id });
    const proc = (id, role_code, cod, title, body) => ({ ...doc(id, null, title, 'Demo_' + cod, body), procedure_code: cod, role_code });
    const task = (id, role_code, ora, text, procedure_code = null) => ({ id, process_code: 'DEMO', subprocess: '', text, role_code, minutes: 5, schedule: 'Zilnic, ' + ora, verification: '', procedure_code, field_update: '', original: '' });
    const spatiu = (id, type, title, position) => ({ id, type, name: title.replace('Magazin ', ''), title, subtitle: '', deviations_location: '', deviations_filter: {}, domains: [], deliveries_note: '', equipment_note: '', position });
    const rolD = (code, name, position, x = {}) => ({ code, name, responsibilities: 'Rol de probă.', main_processes: [], is_admin: false, sees_all: false, position, ...x });
    const agenda = (id, titlu, ora) => ({ id, ora, rol: 'RL', auto: null, date: [], plan: null, ritm: 'zilnic', unde: '', activ: true, stare: 'azi', tinta: 1, titlu, facute: 0, termen: null, ultima: null, detaliu: '', proprie: false, zi_luna: null, zi_sapt: null, creat_de: null, position: id, pot_bifa: true, bifat_azi: false, pot_sterge: false, pot_programa: false });
    const livrare = (id, fel, titlu, unde, ora, al_meu, continut) => ({ id, zi: zi(ziR()), fel, ora, nota: '', poza: '', tura: null, unde, sofer: al_meu ? 'Șofer Demo' : null, stare: 'de_facut', titlu, al_meu, aviz_pe: '', de_unde: 'laborator', detalii: '', facut_de: null, facut_la: null, problema: '', sofer_id: al_meu ? U(3) : null, space_id: null, ceruta_de: null, fara_poza: '', primit_de: '', comanda_id: null, pot_sterge: false,
      continut: continut.map(([produs, cantitate]) => ({ pentru: '', produs, detalii: '', unitate: 'buc', cantitate, confirmat: true })) });
    const eu = Object.entries(ROLURI).map(([role_code, [user_id, nume]]) => ({ user_id, username: 'demo.' + role_code.toLowerCase(), full_name: nume + ' Demo', role_code, active: true }));
    T = {
      profiles: eu, shifts: ture, clockings: [], checklist_runs: [], checklist_marks: [], notifications: [],
      roles: [rolD('GM', 'Patron', 1, { is_admin: false, sees_all: true }), rolD('AE', 'Control', 6, { sees_all: true }), rolD('RL', 'Responsabil de locație', 2), rolD('V', 'Vânzare', 3), rolD('PPT', 'Laborator', 4), rolD('PP + B', 'Artizan', 7), rolD('GD', 'Gestiune', 8), rolD('EC', 'Contabilitate', 10), rolD('DP', 'Coordonator producție', 11), rolD('CB2B', 'Coordonator B2B', 9, { responsibilities: 'Fiecare client primește exact ce a cerut, la ora lui.' }), rolD('LOG', 'Șofer', 5, { responsibilities: 'Marfa ajunge la timp, întreagă și cu semnătura celui care o primește.' })],
      role_parents: [{ role_code: 'RL', parent_code: 'GM' }, { role_code: 'V', parent_code: 'RL' }, { role_code: 'PPT', parent_code: 'GM' }, { role_code: 'PP + B', parent_code: 'GM' }, { role_code: 'GD', parent_code: 'GM' }, { role_code: 'EC', parent_code: 'GM' }, { role_code: 'DP', parent_code: 'GM' }, { role_code: 'CB2B', parent_code: 'GM' }],
      role_section_access: ['V', 'PPT', 'PP + B', 'GD', 'LOG', 'RL', 'GM', 'AE', 'CB2B', 'EC', 'DP'].map(role_code => ({ role_code, section: 'cursuri' })).concat([{ role_code: 'GM', section: 'pl' }]),
      domains: [], processes: [{ code: 'DEMO', name: 'Demo', domain_code: 'D', stake: '', lead_role: '', wave: '', position: 1 }], subprocesses: [],
      spaces: [spatiu('centru', 'magazin', 'Magazin Centru', 1), spatiu('parc', 'magazin', 'Magazin Parc', 2), spatiu('gara', 'magazin', 'Magazin Gară', 3), spatiu('laborator', 'productie', 'Laborator', 4), spatiu('depozit', 'productie', 'Depozit', 5)],
      space_processes: ['centru', 'parc', 'gara', 'laborator', 'depozit'].map(space_id => ({ space_id, process_code: 'DEMO', is_specific: false, position: 1 })),
      space_roles: [['centru', 'V'], ['centru', 'RL'], ['parc', 'V'], ['gara', 'V'], ['laborator', 'PPT'], ['laborator', 'PP + B'], ['laborator', 'DP'], ['depozit', 'GD']].map(([space_id, role_code]) => ({ space_id, role_code, position: 1 })),
      space_hours: ['centru', 'parc', 'gara'].flatMap(space_id => [1, 2, 3, 4, 5, 6, 7].map(weekday => ({ space_id, weekday, opens: '08:00:00', closes: '19:00:00' }))),
      procedure_docs: [
        doc(1, 'centru', 'Procedura de deschidere', 'Demo_Deschidere', '## Deschidere\n1. Aprinde luminile\nTemperatura vitrinei: ____ °C\n2. Recepționează marfa de la laborator\n- 40 croissante\n- 12 pâini\nEtichetele de preț sunt la locul lor: ☐ DA ☐ NU\n3. Pornește muzica'),
        doc(2, 'centru', 'Procedura de închidere', 'Demo_Inchidere', '## Închidere\n1. Strânge vitrina\nTemperatura frigiderului: ____ °C\n2. Stinge luminile'),
        doc(3, 'laborator', 'Început de zi', 'Demo_Laborator', '## Pornire\n1. Pornește cuptorul\nTemperatura camerei reci: ____ °C'),
        proc(11, 'V', 'DEMO-1', 'Vitrina de prânz', '## SCOPUL\nVitrina arată plină la ora de vârf.\n\n## PAS CU PAS\n1. Adu produsele din spate, câte o tavă.\n2. Pune în față ce a venit primul.\n3. Verifică eticheta fiecărui produs.'),
        proc(12, 'PPT', 'DEMO-2', 'Tăvile de a doua zi', '## SCOPUL\nDimineața începe cu tăvile gata.\n\n## PAS CU PAS\n1. Numără tăvile din planul de mâine.\n2. Așază hârtia de copt.\n3. Acoperă-le și pune-le în raft.')],
      tasks: [task(1, 'V', 'la prânz', 'Completează vitrina pentru prânz', 'DEMO-1'), task(2, 'V', 'după prânz', 'Curăță mesele'), task(3, 'PPT', '09:00', 'Pregătește tăvile pentru mâine', 'DEMO-2'), task(4, 'PPT', '13:00', 'Curăță masa de lucru'), task(5, 'V', 'înainte de deschidere', 'Verifică pungile și cutiile de la pult'), task(6, 'V', 'seara, cu 30 de minute înainte de închidere', 'Trimite comanda pentru mâine'), task(7, 'V', 'seara, după închidere', 'Trimite raportul zilei')],
      courses: [{ id: 1, title: 'Cum primim un oaspete', description: 'Curs de probă, cu text inventat.', is_common: true, published: true, pass_percent: 80, position: 1, category: 'vanzare-servire' }, { id: 2, title: 'Croissantul, pe scurt', description: 'Curs de probă, cu text inventat.', is_common: true, published: true, pass_percent: 80, position: 2, category: 'patiserie' }],
      lessons: [{ id: 1, course_id: 1, position: 1, title: 'Primele zece secunde', body: 'Text de probă. Salută, zâmbește și lasă omul să aleagă.', video_url: '' }, { id: 2, course_id: 2, position: 1, title: 'Straturi și unt', body: 'Text de probă. Aluatul stă rece, straturile rămân separate.', video_url: '' }],
      cmd_sectii: [{ cod: 'patiserie', nume: 'Patiserie', roluri: ['PPT', 'PP + B'], position: 1 }, { cod: 'brutarie', nume: 'Brutărie', roluri: [], position: 2 }],
      cmd_produse: CATALOG.map(({ id, nume, sectie, optiuni }) => ({ id, nume, sectie, unitate: 'buc', optiuni, activ: true, position: id })),
      cmd_clienti: CLI.clienti.map(({ nume }, i) => ({ id: i + 1, nume, livrare: 'Strada Exemplu ' + (i + 1), ora: '08:00', aviz_pe: '', nota: '', activ: true, pregatit_la: nume === 'Hotel Imaginar' ? 'parc' : 'centru' })),
      pl_books: [{ id: 1, name: 'P&L demo', year: 2026, settings: {}, position: 1 }],
      pl_months: [{ book_id: 1, month: 12, note: '', publicat: false, data: { bauturi: 40000, food: 60000, retail: 20000, faina: 14000, lapte: 9000, cafea: 6000, ambalaje: 3000, salarii: 30000, mentenanta: 2000, utilitati: 7000, software: 1000, marketing: 2000 } }],
      semnalari: [{ id: 1, text: 'Mașina de cafea curge puțin', a_mea: false, autor: 'Vânzare Demo (V)', status: 'deschisa', urgent: true, privata: false, raspuns: '', space_id: 'centru', categorie: 'echipament', created_at: iso(la('07:50')), pot_decide: true, preluat_de: null, updated_at: iso(la('07:50')), rezolvat_de: null, rezolvat_la: null }],
    };
    const numeS = id => id ? T.spaces.find(s => s.id === id).title : null;
    F = {
      livrari: [livrare(1, 'comanda', 'Cafenea Inventată', 'Strada Exemplu 1', '09:30', true, [['Croissant cu unt', 30], ['Tartă cu fructe', 12]]), livrare(2, 'comanda', 'Hotel Imaginar', 'Strada Exemplu 2', '11:00', false, [['Pâine cu maia', 20]])],
      evenimente: [{ id: 1, titlu: 'Degustare demo', client: '', zi: zi(0), ora_start: '17:00', ora_sfarsit: '19:00', loc: 'Magazin Centru', detalii: '', anulat: false, eu: rol === 'V', oameni: [{ user_id: U(1), nume: 'Vânzare Demo' }] }],
      agenda: [agenda(1, 'Verifică vitrina cu echipa', '09:00'), agenda(2, 'Trimite necesarul pentru mâine', '15:00')],
      decizii: [
        { org: 'demo', sursa: 'raport', id: '1:pret', eticheta: 'Aprovizionare', gravitate: 'alarma', titlu: 'Creștere preț unt +4,5% în SoftPro', text: 'Untul costă 31,35 lei/kg, față de 30,00 lei/kg luna trecută.', propunere: 'Cere o ofertă de la al doilea furnizor până vineri.', cauza: '', provizoriu: false, detalii: [['Preț nou', '31,35 lei/kg'], ['Preț vechi', '30,00 lei/kg'], ['Efect pe lună', '270 lei']], de_verificat: [], direct: true },
        { org: 'demo', sursa: 'pontaj', id: '3', eticheta: 'Tură de confirmat', titlu: 'Tura de ieri · Magazin Parc', text: 'în afara zonei locației', intrare: iso(la('08:02', -1)), iesire: iso(la('16:01', -1)), cere_iesire: false, de_verificat: [], direct: false }],
    };
    // Șoferii și marfa pe drum: opriri, bonuri și un semn de la mașină, toate inventate.
    const prod = L => L.map(([produs, cantitate]) => ({ produs, cantitate, unitate: 'buc' })), opr = (id, fel, catre, de_id, L, x = {}) => ({ id, fel, zi: zi(ziR()), catre, de_id, de: numeS(de_id), stare: 'de_facut', al_meu: false, ora: '', facut_la: null, tura: null, problema: '', gata_la: null, detalii: '', bonuri: [], primit: null, produse: prod(L), ...x });
    F.log = { masini: [{ id: 1, nume: 'Duba demo' }], semne: rol === 'GM' || rol === 'CB2B' ? [{ id: 1, fel: 'problema', nu_pot_pleca: false, text: 'Bec ars în spate', de: 'Șofer Demo', la: iso(la('08:10')) }] : [], chei: {},
      opriri: rol === 'LOG' ? [opr(1, 'magazin', 'Magazin Centru', 'laborator', [['Croissant cu unt', 34], ['Tartă cu fructe', 9]], { bonuri: ['4101'] }), opr(2, 'magazin', 'Magazin Parc', 'laborator', [['Croissant cu unt', 9], ['Pain au chocolat', 12]]), opr(3, 'comanda', 'Cafenea Inventată', 'laborator', [['Croissant cu unt', 30], ['Tartă cu fructe', 12]], { ora: '09:30', gata_la: '08:45', adresa: 'Strada Exemplu 1', contact: 'Recepția', telefon: '0700 000 000', detalii: 'Intrarea din spate' }), opr(4, 'transfer', 'Magazin Gară', 'parc', [], { bonuri: ['4120'] }), opr(5, 'sarcina', 'Adu lăzile goale', null, [])] : [],
      vin: { V: [{ id: 21, fel: 'transfer', de: 'Magazin Parc', sofer: 'Șofer Demo', stare: 'livrat', ajuns_la: iso(la('07:10')), bonuri: ['4090'], produse: [] }], RL: [{ id: 22, fel: 'transfer', de: 'Magazin Gară', sofer: 'Șofer Demo', stare: 'pe_drum', ajuns_la: null, bonuri: ['4091'], produse: prod([['Pâine cu maia', 6]]) }] }[rol] || [],
      dif: ['GM', 'CB2B', 'RL'].includes(rol) ? [{ id: 1, catre: 'Magazin Centru', de: 'Laborator', fel: 'lipsa', produs: 'Croissant cu unt', cantitate: 2, unitate: 'buc', motiv: '', spus_de: 'Vânzare Demo', la: iso(la('07:35')), pot_lamuri: rol !== 'GM' }] : [] };
    // Biroul: livrările de azi sunt făcute, evenimentul e al magazinului.
    if (rol === 'CB2B') { F.livrari.forEach(l => { l.stare = 'livrat'; }); F.evenimente = []; }
    if (rol === 'GD') T.clockings.push({ id: 1, user_id: U(8), space_id: 'depozit', shift_id: null, clock_in: iso(la('07:55', 2)), clock_out: null });
    // La ora la care vine responsabilul, vânzarea a făcut deja deschiderea.
    if (rol === 'RL') { const d = T.procedure_docs[0], steps = pasiDin(d.body, d.title); T.clockings.push({ id: 1, user_id: U(1), space_id: 'centru', shift_id: null, clock_in: iso(la('07:28')), clock_out: null });
      T.checklist_runs.push({ id: 1, cheie: 'doc:1', doc_id: 1, title: 'Deschidere', space_id: 'centru', day: zi(0), steps, due_at: iso(la('08:00')), started_by: U(1), started_at: iso(la('07:30')), finished_at: iso(la('07:50')), finished_by: U(1), note: '' });
      steps.forEach((x, idx) => T.checklist_marks.push({ id: idx + 1, run_id: 1, idx, status: 'facut', value: x.tip === 'valoare' ? '3,5' : x.tip === 'dans' ? 'DA' : '', note: '', marked_by: U(1), at: iso(la('07:45')) })); }
  }

  // ----- Tabelele -----
  let nr = 100, SLAB = false;      // SLAB: „semnal slab”, orice salvare eșuează după o secundă și jumătate, ca să se vadă revenirea și „Reîncearcă”
  const copie = x => x === undefined ? null : JSON.parse(JSON.stringify(x)), ras = (data, error = null) => ({ data: copie(data), error });
  const dupa = { insert(t, r) {
    if (t === 'checklist_marks' && T[t].some(m => m.run_id === r.run_id && m.idx === r.idx)) return { code: '23505', message: 'duplicate key' };
    if (t === 'checklist_runs' && T[t].some(m => m.space_id === r.space_id && m.day === r.day && m.cheie === r.cheie)) return { code: '23505', message: 'duplicate key' };
    const x = { id: ++nr, ...copie(r) }; if (t === 'checklist_marks') x.at = iso(acum()); if (t === 'checklist_runs') Object.assign(x, { started_by: ROLURI[rol][0], started_at: iso(acum()), finished_at: null, finished_by: null, note: '' });
    (T[t] = T[t] || []).push(x);
    if (t === 'checklist_marks') { const run = T.checklist_runs.find(y => y.id === x.run_id); if (run && T[t].filter(m => m.run_id === run.id).length >= run.steps.length) Object.assign(run, { finished_at: iso(acum()), finished_by: x.marked_by }); }
    return x;
  } };
  class Q {
    constructor(t) { Object.assign(this, { t, op: 'select', f: [], o: [], r: null, unul: false, p: null }); }
    select() { return this; } single() { this.unul = true; return this; } maybeSingle() { this.unul = true; return this; }
    order(c, x) { this.o.push([c, !(x && x.ascending === false)]); return this; } range(a, b) { this.r = [a, b]; return this; } limit(n) { this.r = [0, n - 1]; return this; }
    insert(p) { this.op = 'insert'; this.p = p; return this; } upsert(p) { return this.insert(p); } update(p) { this.op = 'update'; this.p = p; return this; } delete() { this.op = 'delete'; return this; }
    face() {
      let L = T[this.t] = T[this.t] || [];
      if (this.op === 'insert') { const R = []; for (const r of [].concat(this.p)) { const x = dupa.insert(this.t, r); if (x.code && x.message) return ras(null, x); R.push(x); } return ras(this.unul ? R[0] : R); }
      const alese = L.filter(x => this.f.every(g => g(x)));
      if (this.op === 'update') { alese.forEach(x => Object.assign(x, copie(this.p))); return ras(this.unul ? alese[0] : alese); }
      if (this.op === 'delete') { T[this.t] = L.filter(x => !alese.includes(x) || (this.t === 'checklist_marks' && T.checklist_runs.some(r => r.id === x.run_id && r.finished_at))); return ras(null); }
      const S = [...alese].sort((a, b) => { for (const [c, sus] of this.o) { if (a[c] === b[c]) continue; return (a[c] > b[c] ? 1 : -1) * (sus ? 1 : -1); } return 0; });
      return ras(this.unul ? S[0] || null : this.r ? S.slice(this.r[0], this.r[1] + 1) : S);
    }
    then(a, b) { return new Promise(gata => SLAB && this.op !== 'select' ? setTimeout(() => gata(ras(null, { message: 'Failed to fetch' })), 1500) : setTimeout(() => gata(this.face()), 60)).then(a, b); }
  }
  const OP = { eq: (a, b) => a === b, neq: (a, b) => a !== b, gte: (a, b) => a >= b, lte: (a, b) => a <= b, gt: (a, b) => a > b, lt: (a, b) => a < b, in: (a, b) => b.includes(a), is: (a, b) => (a === undefined ? null : a) === b };
  for (const [n, fn] of Object.entries(OP)) Q.prototype[n] = function (c, v) { this.f.push(x => fn(x[c], v)); return this; };

  // ----- Funcțiile bazei -----
  // Regulile din teren și rezultatele: cifre inventate.
  // Ecranul responsabilului: forma răspunsului rl_ecran (migrarea 0074), cu sarcini de probă.
  const rlT = (id, titlu, ritm, x = {}) => ({ id, titlu, ritm, detaliu: '', unde: '', zi_sapt: null, zi_luna: null, tinta: 1, tinta_max: null, la_cerere: false, auto: null, ora: null, de_la: null, suna: false, fel: null, dovada: null, facute: 0, bifat_azi: false, bifat_om: false, stare: ritm === 'zilnic' ? 'azi' : ritm === 'la_nevoie' ? 'la_nevoie' : 'in_curs', termen: null, date: [], plan: null, ...x }), rlD = (stare, text, lista) => ({ stare, text, ...(lista ? { lista } : {}) }), NU = rlD('de_stabilit', 'Portalul nu poate verifica încă.');
  const RLS = [rlT(101, 'Avizele de donație, în SoftPro', 'zilnic', { ora: '10:00', unde: 'SoftPro', detaliu: 'Pentru ziua precedentă.', dovada: NU }), rlT(102, 'Avizele din Vectron, verificate în SoftPro', 'zilnic', { unde: 'SoftPro', detaliu: 'Pentru ziua precedentă.', dovada: NU }), rlT(103, 'Facturile primite', 'zilnic', { unde: 'SoftPro', detaliu: 'Verificate și recepționate în SoftPro.', dovada: NU }), rlT(104, 'Tabelul de curățenie, verificat', 'zilnic', { ora: '12:00', dovada: rlD('bine', 'Fișa de deschidere, terminată la 07:50') }),
    rlT(105, 'Stocul de prăjituri și transferul', 'zilnic', { ora: '17:00', de_la: '16:00', fel: 'vitrina', detaliu: 'Numără vitrina. Dacă trimiți în alt magazin, fă întâi avizul în Vectron.', dovada: NU }), rlT(106, 'Încasările zilei, scrise', 'zilnic', { ora: '20:30', auto: 'incasari', unde: '#/zi' }),
    rlT(111, 'Comanda de prăjituri', 'saptamanal', { ora: '18:15', tinta: 3, tinta_max: 4, facute: 1, fel: 'comanda_prajituri', unde: '#/comenzi', detaliu: 'Seara, după închidere.', dovada: rlD('bine', 'Comandă trimisă din portal într-o zi') }), rlT(112, 'Comanda de biscuiți', 'saptamanal', { ora: '18:15', tinta_max: 2, la_cerere: true, fel: 'comanda_biscuiti', unde: '#/comenzi', dovada: rlD('de_stabilit', 'Nicio comandă trimisă din portal săptămâna asta') }), rlT(113, 'Comanda de pâine pentru sandvișuri', 'saptamanal', { ora: '18:15', tinta_max: 2, la_cerere: true, facute: 1, stare: 'gata', fel: 'comanda_paine', unde: '#/comenzi', dovada: rlD('bine', 'Comandă trimisă din portal într-o zi') }),
    rlT(114, 'Stocurile și comenzile către furnizori', 'saptamanal', { ora: '09:00', tinta_max: 2, detaliu: 'Dimineața.', dovada: rlD('de_stabilit', 'Lista cu minime nu este completată.') }), rlT(115, 'Pontajul săptămânii, completat', 'saptamanal', { fel: 'pontaj', dovada: rlD('de_vazut', '2 ture fără intrare sau ieșire') }), rlT(116, 'Programul personalului', 'saptamanal', { ora: '13:00', zi_sapt: 7, termen: zi(5), fel: 'program', unde: '#/echipa?tab=program', dovada: rlD('de_vazut', '5 din 7 zile deschise au tură') }), rlT(117, 'Programul artizanului', 'saptamanal', { zi_sapt: 7, termen: zi(5), fel: 'program_artizan', unde: '#/echipa?tab=program', dovada: rlD('de_vazut', '4 din 7 zile deschise au artizan') }),
    rlT(118, 'Modificare de comandă', 'la_nevoie', { unde: '#/comenzi' }), rlT(121, 'Necesarul lunar al locației', 'lunar', { ora: '10:00', zi_luna: 25, termen: zi(13), dovada: null }), rlT(122, 'Inventarul lunar', 'lunar', { ora: '18:00', zi_luna: 31, termen: zi(19), detaliu: 'După ora închiderii.', dovada: rlD('de_stabilit', 'Niciun inventar citit din Gesto luna asta') })];
  const rlPune = (id, da) => { const t = RLS.find(x => x.id === id); t.facute += da ? 1 : -1; t.bifat_azi = t.bifat_om = da; t.stare = t.facute >= t.tinta ? 'gata' : t.ritm === 'zilnic' ? 'azi' : 'in_curs'; };
  const rlDate = () => { const o = new Intl.DateTimeFormat('ro-RO', { timeZone: 'Europe/Bucharest', hour: '2-digit', minute: '2-digit' }).format(new Date()), L = RLS.map(t => ({ ...t, suna: !!t.ora && t.ora <= o })); return JSON.parse(JSON.stringify({ space_id: 'centru', nume: 'Magazin Centru', azi: zi(0), inchis: false, tab_azi: L.filter(t => t.stare === 'azi' || t.stare === 'intarziata' || t.bifat_azi), tab_saptamana: L.filter(t => t.ritm === 'saptamanal' || t.ritm === 'la_nevoie'), tab_luna: L.filter(t => t.ritm === 'lunar') })); };
  const RT = {}, rtSef = () => ['RL', 'DP', 'GM'].includes(rol), rtZi = sp => ({ space_id: sp, zi: zi(0), sef: rtSef(), stari: { ...(RT[sp] || {}) } }), cfRol = () => ({ GM: 'complet', EC: 'control', DP: 'productie' })[rol] || null;
  const cfDate = () => {
    const d = cfRol(), l = zi(0).slice(0, 8) + '01', S = (v, c, m, o, e) => ({ verificat: false, scurt: { venituri_nete: v, cogs: c, labor_cost: m, opex: o, ebitda: e } }), B = (zi, bon, n, p, nec) => ({ breakeven: { breakeven_complet_zilnic: zi, bonuri_necesare_zi: n, status_breakeven: 'complet' }, bon_mediu: { valoare: bon }, tracking: { progres_pct: p, necesar_zilnic_ajustat: nec, zile_ramase: 6 } });
    if (!d) throw { message: 'Nu ai acces.' };
    if (d === 'productie') return { drept: d, azi: zi(0), transferuri: [{ catre: 'Magazin Parc', zi: zi(0), produse: 12 }], laboratoare: [{ id: 'lab', nume: 'Laborator', rebut: [{ ce: 'Cremă exemplu', cat: 1.2, um: 'kg' }, { ce: 'Blat exemplu', cat: 2, um: 'buc' }], critic: [{ ce: 'Unt', cat: 18, um: 'kg', minim: 10, stare: 'bine' }, { ce: 'Smântână', cat: 0, um: 'l', minim: 15, stare: 'zero' }, { ce: 'Ouă', cat: 90, um: 'buc', minim: 180, stare: 'sub' }] }, { id: 'lab2', nume: 'Laborator nou', rebut: null, critic: null }] };
    if (d === 'control') return { drept: d, azi: zi(0), luna: l, luni: [l], linii: [{ unitate: 'Magazin Parc', ce: 'Utilități', stare: 'lipsa_sursa', comentariu: 'Factura nu are centru de cost' }, { unitate: 'Firma', ce: 'Cont 628', stare: 'de_stabilit', comentariu: 'Lipsește explicația' }], bonuri: [{ id: 1, unitate: 'Magazin Centru', sablon: 'NIR-uri', fisier: 'nir-exemplu.csv', de_la: l, pana_la: zi(0), randuri: ['Rândul 14: codul fiscal al furnizorului lipsește', 'Rândurile 20, 21: cantitate negativă pe o intrare; se marchează retur', 'Totalul fișierului nu este egal cu totalul de control'], inca: 2 }] };
    const L = [{ ce: 'Utilități', stare: 'lipsa_sursa', suma: null, comentariu: 'Factura nu are centru de cost' }];
    return { drept: d, azi: zi(0), luna: l, luni: [l], semnale: [{ unitate: 'Magazin Gară', mesaj: 'Ritmul este sub prag de trei zile.', zi: zi(0) }], unitati: [{ id: 'firma', nume: 'Firma', nivel: 'consolidat', pl: { verificat: false, scurt: { venituri_nete: 100000, cogs: 40000, labor_cost: 35000, opex: 15000, cheltuieli_centrale: 4000, ebitda: 6000 } }, be: B(3100, null, null, 96, 3300), linii: [...L, { categorie: 'Cheltuieli centrale', ce: 'Administrație', stare: 'ok', suma: 4000, comentariu: '' }] },
      { id: 'centru', nume: 'Magazin Centru', nivel: 'magazin', vandut: { lei: 50000, pana_la: zi(-1) }, pl: S(50000, 20000, 15000, 8000, 7000), be: { ...B(1500, 32.5, 47, 104, 1400), roi: { investitii: 1, status: 'activ', luni_ramase_amortizare: 14, procent_recuperat: 41.7 } }, linii: [] }, { id: 'parc', nume: 'Magazin Parc', nivel: 'magazin', vandut: { lei: 30000, pana_la: zi(-1) }, pl: null, be: null, linii: L }, { id: 'gara', nume: 'Magazin Gară', nivel: 'magazin', vandut: { lei: 20000, pana_la: zi(-1) }, pl: S(20000, 9000, 9000, 4000, -2000), be: B(900, 28, 33, 81, 1200), linii: [] },
      { id: 'b2b', nume: 'B2B & Evenimente', nivel: 'b2b_evenimente', vandut: null, pl: null, be: null, linii: L }, { id: 'lab', nume: 'Laborator', nivel: 'productie', vandut: null, pl: { verificat: false, scurt: { valoare_productie_livrata: 45000, materii_prime: 18000, rebuturi: 900, salarii_productie: 20000, alte_costuri_directe: null, ebitda: null } }, be: null, linii: L }] };
  };
  const MAGAZINE = [['centru', 'Magazin Centru'], ['parc', 'Magazin Parc'], ['gara', 'Magazin Gară']].map(([id, nume]) => ({ id, nume }));
  const eu = () => ROLURI[rol][0], eroare = m => { throw { message: m }; }, sef = () => rol === 'GM' || rol === 'CB2B', vedeCom = () => !['V', 'LOG', 'GD'].includes(rol), istGata = [];
  const zile = (L, f) => [...new Set(L.map(x => x.zi))].sort().map(z => f(z, L.filter(x => x.zi === z)));
  // Ghidul rolului: rânduri inventate, cu aceleași reguli ca în bază (rolul se transformă în om la citire).
  const GHX = { RL: ['V'] }, ghR = (rol, fel, text, x = {}) => ({ id: ++nr, rol, fel, text, cand: '', cat: '', verificare: '', unde: 'oriunde', catre: [], rezerva: ['GM'], urgent: false, activ: true, sursa: 'hotarat', ...x }), ghL = (cand, cat, verificare) => ({ cand, cat, verificare });
  const GHID = [
    ghR('V', 'regula', 'Întâi omul din fața mea, apoi vitrina.'), ghR('V', 'fac', 'Verific vitrina la deschidere', ghL('zilnic, 07:30', 'toate rafturile', 'fișa de deschidere')), ghR('V', 'fac', 'Notez ce am primit', ghL('la fiecare livrare', 'toate produsele', 'Done în portal')), ghR('V', 'fac', 'Curăț blatul', ghL('după fiecare val', 'tot blatul', 'șeful de tură')), ghR('V', 'raspund', 'Fiecare client primește bonul', ghL('la fiecare vânzare', 'de_stabilit', 'casa de marcat')),
    ghR('V', 'anunt', 'S-a stricat un aparat', { catre: ['RL'], unde: 'loc', urgent: true }), ghR('V', 'anunt', 'Se golește vitrina înainte de prânz', { catre: ['PP + B', 'RL'] }), ghR('V', 'anunt', 'Un client cere o comandă mare', { catre: ['CB2B'] }), ghR('V', 'anunt', 'Nu pot veni la tură', { catre: ['RL'], urgent: true }),
    ghR('RL', 'regula', 'Magazinul arată la închidere cum vreau să îl găsesc dimineața.'), ghR('RL', 'fac', 'Fac orarul echipei', ghL('joia', 'săptămâna următoare', 'orarul din portal')), ghR('RL', 'fac', 'Vorbesc 5 minute cu echipa', ghL('zilnic, la deschidere', 'un lucru bun, unul de îmbunătățit', 'Done în agendă')), ghR('RL', 'raspund', 'Inventarul magazinului', ghL('la final de lună', 'toate produsele', 'lista semnată')),
    ghR('RL', 'anunt', 'Nu se deschide magazinul la timp', { catre: ['GM'], urgent: true }), ghR('RL', 'anunt', 'Lipsește marfă de la livrare', { catre: ['GD', 'DP'] }), ghR('RL', 'anunt', 'Un document nu se potrivește', { catre: ['EC'] }), ghR('RL', 'anunt', 'Un om lipsește din tură', { catre: ['GM'] }),
    ...[['GM', 'Hotărâm repede și spunem de ce.', 'AE'], ['AE', 'Un lucru început are un termen.', 'GM'], ['CB2B', 'Clientul află de la noi, nu descoperă singur.', 'DP'], ['PPT', 'Întâi cântarul, apoi mâna.', 'DP'], ['PP + B', 'Nimic nu pleacă pe jumătate gata.', 'RL'], ['GD', 'Nimic nu iese fără bon.', 'EC'], ['LOG', 'Marfa ajunge cum a plecat.', 'RL'], ['EC', 'O cifră fără document rămâne întrebare.', 'GM'], ['DP', 'Planul se scrie înainte de cuptor.', 'GM']].flatMap(([c, regula, la]) => [ghR(c, 'regula', regula), ghR(c, 'fac', 'Citesc ziua de mâine', ghL('zilnic, seara', 'o dată', 'Done în portal')), ghR(c, 'raspund', 'Ce am început ajunge la capăt', ghL('zilnic', 'tot ce e al meu', 'lista zilei')), ghR(c, 'anunt', 'Ceva mă oprește din lucru', { catre: [la], urgent: true })]),
  ];
  const ghOameni = (catre, u) => catre.flatMap(c => T.profiles.filter(o => o.role_code === c && o.user_id !== u).map(o => ({ id: o.user_id, nume: o.full_name, cod: c, functie: T.roles.find(x => x.code === c).name, loc: c === 'RL' ? 'Magazin Centru' : '' })));
  const ghDest = (g, u) => { const L = ghOameni(g.catre, u); return { oameni: L.length ? L : ghOameni([...g.rezerva, 'GM'], u).slice(0, 1), rezerva: !L.length }; }, ghNumai = () => rol === 'GM' || eroare('Ghidul îl schimbă conducerea.');
  const ghAl = c => { const coduri = [c, ...(GHX[c] || [])], nume = k => T.roles.find(x => x.code === k).name, L = f => coduri.flatMap(k => GHID.filter(g => g.activ && g.rol === k && g.fel === f)), rand = g => ({ text: g.text, cand: g.cand, cat: g.cat, verificare: g.verificare, rol: nume(g.rol), cod: g.rol, principal: g.rol === c });
    return { nume: mjNume(ROLURI[c][0]), coduri, roluri: coduri.map(nume), regula: (L('regula')[0] || {}).text || null, fac: L('fac').map(rand), raspund: L('raspund').map(rand), anunt: L('anunt').map(g => ({ ...rand(g), daca: g.text, urgent: g.urgent, ...ghDest(g, ROLURI[c][0]) })).sort((a, b) => b.urgent - a.urgent) }; };
  const RPC = {
    ghidul_meu: () => ghAl(rol),
    ghid_editor: ({ p_rol }) => ghNumai() && ({ roluri: T.roles.map(x => ({ cod: x.code, nume: x.name, randuri: GHID.filter(g => g.activ && g.rol === x.code).length, oameni: T.profiles.filter(o => o.role_code === x.code || (GHX[o.role_code] || []).includes(x.code)).length })), randuri: GHID.filter(g => g.activ && g.rol === p_rol), atentie: ['La „Inventarul magazinului” hotărâți cine semnează.'] }),
    ghid_proba: ({ p }) => ghNumai() && ({ om: mjNume(ROLURI[p.rol][0]), oameni: ghDest(p, ROLURI[p.rol][0]).oameni }),
    ghid_salveaza: ({ p }) => { ghNumai(); if (p.id) { Object.assign(GHID.find(g => g.id === p.id), p, { sursa: 'hotarat' }); return p.id; } const g = ghR(p.rol, p.fel, p.text, p); GHID.push(g); return g.id; },
    valori_vazute: () => true, agenda_am: () => rol === 'RL', orar_sef: () => false, bonus_locatii: () => [], prezentare_rol: () => 0, wa_de_confirmat: () => [], pl_calculat: () => null, pl_evidente: () => [], std_rezumat: () => null,
    cmd_sectiile_mele: () => rol === 'PPT' || rol === 'PP + B' ? ['patiserie'] : [],
    pontaj_intrare_geo: ({ p_space }) => { if (T.clockings.some(c => c.user_id === eu() && !c.clock_out)) eroare('Ai deja o tură deschisă.'); const c = { id: ++nr, user_id: eu(), space_id: p_space, shift_id: null, clock_in: iso(acum()), clock_out: null }; T.clockings.push(c); return { ...c, geo: 'valid' }; },
    pontaj_iesire_geo: () => { const c = T.clockings.find(x => x.user_id === eu() && !x.clock_out); if (!c) eroare('Nu ești în tură.'); c.clock_out = iso(acum()); return { ...c, geo: 'valid' }; },
    cmd_zile: ({ p_de, p_pana }) => zile(vedeCom() ? COM : [], (z, L) => ({ zi: z, comenzi: L.length, refuzate: L.filter(c => c.linii.some(l => l.stare === 'refuzata')).length, de_confirmat: L.reduce((n, c) => n + c.linii.filter(l => l.stare === 'noua').length, 0) })).filter(z => z.zi >= p_de && z.zi <= p_pana),
    cmd_zi: ({ p_zi }) => ({ zi: p_zi, birou: sef(), magazine: sef() ? MAGAZINE : [], tarzie: false, comenzi: vedeCom() ? COM.filter(c => c.zi === p_zi).map(c => ({ ...c, pot_schimba: sef() && c.stare === 'trimisa' })) : [], ora_limita: '19:00', sectiile_mele: RPC.cmd_sectiile_mele() }),
    cmd_raspunde: ({ p_linii, p_stare, p_raspuns }) => { for (const c of COM) for (const l of c.linii) if (p_linii.includes(l.id)) Object.assign(l, { stare: p_stare, raspuns: p_raspuns || '', raspuns_de: 'Laborator Demo', raspuns_la: iso(acum()) }); return null; },
    // Formularul de comenzi existent: o comandă nouă sau schimbată intră în același calcul.
    cmd_salveaza: ({ p }) => { const v = p.id && COM.find(c => c.id === p.id), c = v || { id: ++nr, loc: null, a_mea: false, autor: ROLURI[rol][1] + ' Demo', motiv: '', stare: 'trimisa', created_at: iso(acum()), pot_schimba: false };
      Object.assign(c, { fel: p.fel, zi: p.zi, ora: p.ora, nota: p.nota, tura: p.tura, avans: p.avans, aviz_pe: p.aviz_pe, livrare: p.livrare, telefon: p.telefon, space_id: p.space_id, ...(p.pregatit_la ? { pregatit_la: p.pregatit_la, pregatit_loc: (MAGAZINE.find(m => m.id === p.pregatit_la) || {}).nume } : {}), client_id: p.client_id, client_nume: p.client_nume, updated_at: iso(acum()),
        linii: p.linii.map(l => { const y = CATALOG.find(q => q.id === l.produs_id); return { id: l.id || ++nr, a_mea: true, stare: 'noua', produs: y ? y.nume : l.produs_nume, sectie: y ? y.sectie : l.sectie, tarzie: false, detalii: l.detalii, raspuns: '', unitate: l.unitate, cantitate: l.cantitate, produs_id: l.produs_id, modificata: !!l.id, raspuns_de: null, raspuns_la: null }; }) });
      if (!v) COM.push(c); vtScrie(`${v ? 'Comandă schimbată' : 'Comandă nouă'}: ${p.client_nume || p.space_id}`); return c.id; },
    cmd_anuleaza: ({ p_id, p_motiv }) => { const c = COM.find(x => x.id === p_id); Object.assign(c, { stare: 'anulata', motiv: p_motiv }); vtScrie(`Comandă anulată: ${c.client_nume || c.space_id}`, p_motiv); return null; },
    productie_date: ({ p_space }) => { if (!RPC.vitrina_rol()) eroare('Nu ai acces.'); const k = ce => ce === 'local' ? 'local|' + p_space : ce; return { azi: zi(ziR()), zi: zi(1), space_id: p_space, responsabili: [U(4)], intrare: intrare(false), gata: Object.fromEntries(['urgent', 'creme', 'umplere', 'local', 'furnizor', 'magazin', ...Object.keys(GATA).filter(c => c.startsWith('lipsa|'))].filter(ce => GATA[k(ce)]).map(ce => [ce, GATA[k(ce)]])) }; },
    productie_gata: ({ p_zi, p_ce, p_space, p_vazut }) => { const k = p_ce === 'local' ? 'local|' + p_space : p_ce; istGata.push([k, GATA[k]]); GATA[k] = { zi: p_zi, vazut: p_vazut, de: ROLURI[rol][1] + ' Demo', la: iso(acum()) }; vtScrie(p_ce.startsWith('lipsa|') ? 'A rezolvat: ' + [p_vazut.nume, p_vazut.ce].filter(Boolean).join(', ') : { urgent: 'Crema care lipsea e gata', creme: 'Cremele sunt gata', umplere: 'Umplerea e gata', local: 'Preparat în magazin', furnizor: 'Comandat la furnizori', magazin: 'Cumpărat din magazine' }[p_ce]); return null; },
    productie_anuleaza: ({ p_ce, p_space }) => { const k = p_ce === 'local' ? 'local|' + p_space : p_ce, u = istGata.filter(x => x[0] === k).pop(); if (u && u[1]) GATA[k] = u[1]; else delete GATA[k]; vtScrie('A dat înapoi un Done'); return null; },
    // Șoferii și marfa: aceeași cheie nu scrie de două ori, iar nimic nu pleacă fără bon, ca în bază.
    log_ecran: () => { const o = F.log.opriri, gr = {}; for (const l of o) if (l.stare === 'de_facut' && l.fel !== 'sarcina') (gr[l.de_id] = gr[l.de_id] || { de_id: l.de_id, de: l.de, livrari: [] }).livrari.push(l);
      return JSON.parse(JSON.stringify({ zi: zi(ziR()), citit_la: iso(acum()), pe_drum: o.filter(l => l.stare === 'pe_drum' || (l.fel === 'sarcina' && l.stare === 'de_facut')), de_ridicat: Object.values(gr), gata: o.filter(l => ['livrat', 'problema'].includes(l.stare)).sort((a, b) => a.facut_la < b.facut_la ? 1 : -1), cumparaturi: [], masini: F.log.masini, masina_semne: F.log.semne })); },
    log_ridic: ({ p_livrari, p_bonuri, p_cheie, p_la }) => { if (F.log.chei[p_cheie]) return {}; for (const id of p_livrari) { const l = F.log.opriri.find(x => x.id === id), b = p_bonuri.find(x => x.livrare === id); if (b && F.log.opriri.some(x => x.bonuri.includes(b.numar))) eroare(`Bonul ${b.numar} este deja pe altă livrare.`); if (!b && !l.bonuri.length) eroare('Fără bon nu pleacă nimic.'); if (b) l.bonuri.push(b.numar); Object.assign(l, { stare: 'pe_drum', al_meu: true }); } F.log.chei[p_cheie] = p_la; return {}; },
    log_predau: ({ p_livrare, p_cheie, p_la }) => { if (!F.log.chei[p_cheie]) Object.assign(F.log.opriri.find(l => l.id === p_livrare), { stare: 'livrat', al_meu: true, facut_la: p_la, primit: p_livrare === 1 }); F.log.chei[p_cheie] = p_la; return {}; },
    log_diferenta: ({ p_livrare, p_cheie, p, p_la }) => { if (!F.log.chei[p_cheie]) F.log.dif.unshift({ id: ++nr, catre: 'Magazin Centru', de: 'Laborator', ...p, spus_de: ROLURI[rol][1] + ' Demo', la: p_la, pot_lamuri: false, livrare: p_livrare }); F.log.chei[p_cheie] = p_la; return { stare: 'scrisa' }; },
    log_masina: ({ p_fel, p_cheie, p, p_la }) => { if (!F.log.chei[p_cheie]) F.log.semne.push({ id: ++nr, fel: p_fel, nu_pot_pleca: !!p.nu_pot_pleca, text: p.text || '', de: 'Șofer Demo', la: p_la }); F.log.chei[p_cheie] = p_la; return {}; },
    log_masina_gata: ({ p_id }) => { F.log.semne = F.log.semne.filter(s => s.id !== p_id); return null; }, log_masina_deschise: () => sef() ? F.log.semne.slice() : [],
    log_de_primit: ({ p_space }) => p_space === (T.shifts.find(t => t.user_id === eu()) || {}).space_id ? F.log.vin.slice() : [],
    log_primesc: ({ p_livrare }) => { F.log.vin = F.log.vin.filter(v => v.id !== p_livrare); return {}; }, log_transfer: () => ++nr,
    log_diferente_deschise: () => F.log.dif.slice(), log_lamurit: ({ p_id }) => { F.log.dif = F.log.dif.filter(d => d.id !== p_id); return null; },
    log_livrare_date: ({ p_livrare }) => [F.log['sofer' + p_livrare] || { contact: 'Recepția', pentru_sofer: '', telefon: '', bonuri: [], primit_la: null }], log_pentru_sofer: ({ p_livrare, p_contact, p_text }) => { F.log['sofer' + p_livrare] = { contact: p_contact, pentru_sofer: p_text }; return null; },
    liv_zile: () => zile(F.livrari, (z, L) => ({ zi: z, toate: L.length, ramase: L.filter(l => l.stare !== 'livrat').length, fara_sofer: L.filter(l => !l.sofer_id).length })),
    liv_zi: ({ p_zi }) => ({ zi: p_zi, birou: sef(), sofer: rol === 'LOG', soferi: sef() ? [{ user_id: U(3), nume: 'Șofer Demo' }] : [], livrari: rol === 'LOG' || sef() ? F.livrari.filter(l => l.zi === p_zi).map(l => ({ ...l, al_meu: l.sofer_id === eu() })) : [], pot_adauga: false }),
    liv_pune_sofer: ({ p_id, p_sofer }) => { Object.assign(F.livrari.find(l => l.id === p_id), { sofer_id: p_sofer || null, sofer: p_sofer ? 'Șofer Demo' : null }); return null; },
    liv_stare: ({ p_id, p_stare, p }) => { if (rol === 'LOG') { Object.assign(F.log.opriri.find(l => l.id === p_id), p, { stare: p_stare, facut_la: iso(acum()) }); return null; } Object.assign(F.livrari.find(l => l.id === p_id), p, { stare: p_stare, facut_la: iso(acum()) }); return null; },
    evenimente_lista: ({ p_de, p_pana }) => ({ sef: false, oameni: [], evenimente: F.evenimente.filter(e => e.zi >= p_de && e.zi <= p_pana) }),
    agenda_zi: () => ({ azi: zi(0), sef: false, sarcini: rol === 'RL' ? F.agenda : [] }),
    rl_ecran: ({ p_space }) => rol === 'RL' && p_space === 'centru' ? rlDate() : eroare('Nu vezi locația asta.'), rl_done: ({ p_sarcina }) => { rlPune(p_sarcina, true); return null; },
    agenda_bifeaza: ({ p_sarcina, p_facut }) => { if (RLS.some(t => t.id === p_sarcina)) { rlPune(p_sarcina, p_facut); return null; } Object.assign(F.agenda.find(a => a.id === p_sarcina), { bifat_azi: p_facut, stare: p_facut ? 'gata' : 'azi', facute: p_facut ? 1 : 0 }); return null; },
    semnalarile: () => T.semnalari,
    // Mesajele cu drum: aceleași reguli ca în bază, pe oamenii inventați.
    mesaj_start: () => ({ loc: (T.shifts.find(t => t.user_id === eu() && t.day === zi(ziR())) || {}).space_id || null, oameni: T.profiles.filter(o => o.user_id !== eu()).map(o => ({ id: o.user_id, nume: o.full_name, rol: '' })), produse: CATALOG.map(({ id, nume }) => ({ id, nume, unitate: 'buc' })), gestiune: GEST, invatate: {}, fir: MSJ.filter(m => m.de === eu() || m.cui.includes(eu())).map(mjV) }),
    mesaj_catre_cine: ({ p }) => mjCui(p).map(id => ({ nume: T.profiles.find(o => o.user_id === id).full_name, rol: '' })),
    mesaj_trimite: ({ p }) => { const v = MSJ.find(m => m.cheie === p.cheie); if (v) return v.id; const cui = mjCui(p), lin = JSON.stringify(p.linii), a = MSJ.find(m => m.de === eu() && m.text.trim().toLowerCase() === p.text.trim().toLowerCase() && m.fel === p.fel && m.space_id === p.space_id && m.lin === lin && (p.fel !== 'om' || cui.every(c => m.cui.includes(c))) && acum() - new Date(m.la) < 9e4); if (a) return a.id; const m = { lin, id: ++nr, cheie: p.cheie, de: eu(), cui: mjCui(p), fel: p.fel, text: p.text, linii: p.linii.map(l => ({ unitate: 'buc', ...l })), space_id: p.space_id, la: iso(acum()), urgent: !!p.urgent, stare: 'nou', facut: null }; MSJ.push(m);
      if (p.fel === 'neconform') { m.linii = p.linii.map(l => { const g = GEST.find(x => x.cod === l.cod); return { cod: g ? g.cod : null, nume: g ? g.nume : l.nume, unitate: g ? g.unitate : l.unitate, cantitate: l.cantitate }; }); REB.push(...m.linii.map(l => ({ ...l, id: ++nr, mesaj: m.id, space_id: p.space_id, zi: zi(0), motiv: p.motiv || '', text: p.text, de: mjNume(eu()), bon: null }))); } return m.id; },
    mesaje_de_facut: () => ({ mie: MSJ.filter(m => m.cui.includes(eu()) && m.stare === 'nou').map(mjV), cu_drum: [] }),
    mesaj_gata: ({ p_id, p_gata = true }) => { const m = MSJ.find(x => x.id === p_id); m.stare = p_gata ? 'gata' : 'nou'; m.facut = p_gata ? eu() : null; return null; },
    rebut_anexa: () => { if (!['GM', 'GD', 'EC', 'RL'].includes(rol)) eroare('Nu ai acces.'); const f = (s, b) => REB.filter(l => l.space_id === s && l.bon === b); return [...new Set(REB.map(l => l.space_id))].map(s => ({ space_id: s, scoate: ['GM', 'GD'].includes(rol), linii: f(s, null), bonuri: BON.filter(b => b.space_id === s).map(b => ({ ...b, linii: f(s, b.id) })).reverse() })); },
    rebut_pe_bon: ({ p_space, p_numar, p_linii }) => { const b = { id: ++nr, space_id: p_space, numar: p_numar, la: iso(acum()), de: mjNume(eu()) }; BON.push(b); REB.forEach(l => { if (p_linii.includes(l.id)) l.bon = b.id; }); return b.id; },
    rebut_bon_anuleaza: ({ p_id }) => { REB.forEach(l => { if (l.bon === p_id) l.bon = null; }); BON.splice(BON.findIndex(b => b.id === p_id), 1); return null; },
    mesaj_retrage: ({ p_id }) => { REB.splice(0, REB.length, ...REB.filter(l => l.mesaj !== p_id)); MSJ.splice(MSJ.findIndex(m => m.id === p_id), 1); return null; },
    tablou_bord: () => ({ azi: zi(0), acum: '09:30', zile: [], b2b_de_confirmat: 0, locatii: [{ lipsesc: [], semnalari: { deschise: T.semnalari.filter(s => s.status === 'deschisa').length, urgente: T.semnalari.filter(s => s.status === 'deschisa').length }, comenzi: { de_confirmat: 0 } }] }),
    productie_rol: () => RPC.vitrina_rol(),
    vitrina_rol: () => ({ V: 'magazin', RL: 'magazin', GM: 'aproba', AE: 'agent', 'PP + B': 'artizan', GD: 'gestiune', LOG: 'sofer', CB2B: 'birou' })[rol] || null,
    vitrina_zi: ({ p_space }) => ({ ...vtZi(p_space), responsabili: [U(4)] }),
    vitrina_salveaza: ({ p_space, p_ce, p_linii }) => { const z = vtZi(p_space), k = p_ce === 'primit' ? 'cantitate' : 'ramas'; for (const n of p_linii) z.linii.find(l => l.id === n.id)[k] = n.cantitate; z[p_ce + '_gata'] = true;
      const nume = VIT.magazine.find(m => m.space_id === p_space).nume, s = f => z.linii.reduce((a, l) => a + f(l), 0), lipsa = z.linii.filter(l => l.cantitate !== l.comandat).map(l => `${l.produs}: ${l.cantitate} din ${l.comandat}`).join(', ');
      vtScrie(p_ce === 'primit' ? `${nume}: primit ${s(l => l.cantitate)} din ${s(l => l.comandat)}` : `${nume}: rămas ${s(l => l.ramas)} din ${s(l => l.cantitate)}`, p_ce === 'primit' ? lipsa : ''); return null; },
    vitrina_anuleaza: ({ p_space, p_ce }) => { vtZi(p_space)[p_ce + '_gata'] = false; vtScrie(`${VIT.magazine.find(m => m.space_id === p_space).nume}: a dat înapoi „${p_ce === 'primit' ? 'Ce ai primit' : 'Ce a rămas'}”`); return null; },
    comanda_agent: () => rol !== 'AE' ? eroare('Nu ai acces.') : ({ zi: zi(1), ora_limita: '19:00', pornit: VIT.pornit, aprobare: VIT.aprobare, limite: copie(VIT.limite), istoric: VIT.istoric,
      magazine: VIT.magazine.map(m => ({ space_id: m.space_id, nume: m.nume, trimisa: m.trimisa, oprita: m.oprita, linii: m.linii.map(l => ({ id: l.id, produs: l.produs, unitate: l.unitate, fix: l.fix, propus: vtPropus(l), motiv: l.motiv, schimbat: l.schimbat })) })),
      mers: VIT.magazine.map(m => ({ space_id: m.space_id, nume: m.nume, linii: m.linii.map(l => ({ produs: l.produs, intrat: l.fix * 7, vandut: l.fix * 7 - l.ramas7, ramas: l.ramas7 })) })) }),
    comanda_agent_porneste: ({ p_pornit, p_motiv }) => { VIT.pornit = p_pornit; vtScrie(p_pornit ? 'A pornit agentul' : 'A oprit agentul', p_motiv); return null; },
    comanda_agent_limite: ({ p_limite, p_motiv }) => { const v = VIT.limite, ce = []; for (const [k, et, u] of [['procent', 'Cel mult', '%'], ['bucati', 'Cel mult', ' buc'], ['plina_minute', 'Vitrina plină până la', ' min înainte de închidere']]) if (k in p_limite && p_limite[k] !== v[k]) { ce.push(`${et}: ${v[k]} → ${p_limite[k]}${u}`); v[k] = p_limite[k]; }
      for (const n of p_limite.la_inchidere || []) { const x = v.la_inchidere.find(y => y.id === n.id); if (x.bucati !== n.bucati) { ce.push(`La închidere, ${x.produs}: ${x.bucati} → ${n.bucati}`); x.bucati = n.bucati; } } if (ce.length) vtScrie(ce.join(', '), p_motiv); return null; },
    comanda_agent_schimba: ({ p_space, p_produs, p_cantitate, p_motiv }) => { const m = VIT.magazine.find(x => x.space_id === p_space), l = m.linii.find(x => x.id === p_produs), vechi = l.schimbat ? l.schimbat.cantitate : VIT.pornit && VIT.aprobare ? vtPropus(l) : l.fix; l.schimbat = { cantitate: p_cantitate, de: 'Control Demo', motiv: p_motiv }; vtScrie(`${m.nume}, ${l.produs}: ${vechi} → ${p_cantitate}`, p_motiv); return null; },
    comanda_agent_opreste: ({ p_space, p_opreste, p_motiv }) => { const m = VIT.magazine.find(x => x.space_id === p_space); m.oprita = p_opreste ? { de: 'Control Demo', motiv: p_motiv } : null; vtScrie(`${m.nume}: comanda ${p_opreste ? 'oprită' : 'pornită la loc'}`, p_motiv); return null; },
    decizii_de_luat: () => rol === 'AE' ? [] : [...vtDecizii(), ...F.decizii], decizie_ia: ({ p_sursa, p_id, p_decizie, p_date }) => {
      if (p_sursa === 'comanda') { const n = vtDif().reduce((s, m) => s + m.linii.length, 0); for (const m of VIT.magazine) for (const l of m.linii) l.aprobat = vtPropus(l); GATA.aproba = { vazut: (p_date || {}).productie || null }; vtScrie(!n ? 'A aprobat comanda de mâine' : n === 1 ? 'A aprobat o schimbare' : `A aprobat ${n} schimbări`); VIT.aprobare = { de: 'Patron Demo', la: iso(acum()) }; return { stare: 'salvat', decizie: p_decizie, anuntati: 0 }; } F.decizii = F.decizii.filter(d => d.id !== p_id); return { stare: 'salvat', decizie: p_decizie, anuntati: 1 }; },
    // Comenzile B2B: câte un exemplu pentru fiecare fel de pas. Un Done scoate pasul, ca în bază.
    cb2b_ecran: () => rol === 'CB2B' || rol === 'GM' ? cbDateDemo() : eroare('Nu ai acces.'),
    cmd_client_confirmat: ({ p_id, p_amprenta, p_avans }) => { const c = cbC(p_id); if (p_amprenta !== c.amprenta) eroare('Comanda s-a schimbat între timp. Uită-te din nou.'); const primit = c.avans.primit + (p_avans || 0); if (primit < c.avans.minim) eroare('Avansul este prea mic.'); Object.assign(c, { pas: null, etapa: 'confirmat', avans: { ...c.avans, primit, lipsa: 0, ok: true } }); return null; },
    cmd_avans_scoate: ({ p_id }) => { const c = cbC(p_id); Object.assign(c, { pas: 'confirma_clientul', etapa: 'de_confirmat_client', avans: { ...c.avans, primit: 0, lipsa: c.avans.minim, ok: false } }); return null; },
    cmd_completeaza: ({ p_id, p }) => { const c = cbC(p_id); for (const k of ['ora', 'loc', 'telefon', 'ora_predare', 'contact', 'pentru_sofer']) if (p[k]) c[k] = p[k]; Object.assign(c, { lipsa: [], pas: 'confirma_clientul', amprenta: c.amprenta + 'x' }); return null; },
    cmd_linii_gata: ({ p_linii, p_gata = true }) => { for (const c of COM) for (const l of c.linii) if (p_linii.includes(l.id)) l.gata_la = p_gata ? iso(acum()) : null; return p_linii.length; },
    cmd_pret_propune: ({ p_produs, p_client, p_unitate, p_pret, p_cota, p_de_la, p_motiv }) => { const P = { id: ++nr, produs_id: p_produs, produs: CATALOG.find(x => x.id === p_produs).nume, client_id: p_client, client: p_client ? CLI.clienti.find(x => x.id === p_client).nume : null, unitate: p_unitate, pret: p_pret, cota: p_cota, de_la: p_de_la, motiv: p_motiv, propus_de: 'Coordonator B2B Demo' }; CBX.preturi.push(P); return P.id; },
    cmd_pret_decide: ({ p_id, p_da }) => { const P = CBX.preturi.find(x => x.id === p_id); if (!P) eroare('Prețul are deja un răspuns.'); CBX.preturi = CBX.preturi.filter(x => x !== P); if (p_da) for (const c of CBX.comenzi) if (c.pas === 'cere_pret' && c.valoare.fara_pret.some(x => x.produs_id === P.produs_id)) Object.assign(c, { pas: 'confirma_clientul', valoare: { stare: 'ok', fara_tva: 100, cu_tva: 110 } }); return null; },
    cmd_urmarire_pune: ({ p_comanda }) => { cbC(p_comanda).pas = null; return null; },
    sarcina_da: ({ p }) => { CBX.sarcini.push({ id: ++nr, titlu: p.titlu, detaliu: '', termen: p.termen, de_la: 'Patron Demo' }); return nr; }, sarcina_gata: ({ p_id }) => { CBX.sarcini = CBX.sarcini.filter(x => x.id !== p_id); return null; },
    cifre_drept: () => cfRol(), cifre_date: () => cfDate(), gm_azi: () => rol === 'GM' ? gmDate() : eroare('Nu ai acces.'),
    reguli_teren: ({ p_space }) => rtZi(p_space), reguli_teren_bifa: ({ p_space, p_regula, p_stare }) => { if (!rtSef()) eroare('Regulile zilei le bifează șeful de tură.'); (RT[p_space] = RT[p_space] || {})[p_regula] = p_stare; return rtZi(p_space); },
    clienti_date: () => ['CB2B', 'GM', 'AE'].includes(rol) ? clDate() : eroare('Nu ai acces.'),
    client_comanda: ({ p_client, p_zi, p_linii, p_mesaj }) => { if (rol !== 'CB2B') eroare('Nu ai acces.'); const c = CLI.clienti.find(x => x.id === p_client), v = COM.find(x => x.client_id === c.id && x.zi === p_zi && x.stare === 'trimisa'), M = CLI.mesaje.filter(x => x.client_id === c.id && x.zi === p_zi && !x.rezolvat && (p_mesaj ? x.id === p_mesaj : true)), scris = M.filter(x => x.fel !== 'comanda').map(x => Real.parse(x.la)).sort().pop();
      const inainte = clStarea(c.id, p_zi); for (const x of M) x.rezolvat = { de: 'Coordonator B2B Demo' };
      if (p_linii.length) clPune(c, p_zi, p_linii, clTarzie({ termen: '17:00' }, p_zi, scris || acum(), { moment: (z, o) => Date.parse(laOra(z, o)) }));
      else { if (v) RPC.cmd_anuleaza({ p_id: v.id, p_motiv: 'Clientul nu mai are nevoie' }); CLI.mesaje.push({ id: ++nr, client_id: c.id, zi: p_zi, la: iso(acum()), text: '', fel: 'nimic', intrebare: '', variante: [], rezolvat: null }); vtScrie(`${c.nume}: fără comandă`); } CLI.inapoi.push({ c: p_client, z: p_zi, inainte, dupa: JSON.stringify(clStarea(c.id, p_zi)) }); return clDate(); },
    client_inapoi: ({ p_client, p_zi }) => { if (rol !== 'CB2B') eroare('Nu ai acces.'); const u = CLI.inapoi.filter(x => x.c === p_client && x.z === p_zi).pop(); if (!u) eroare('Nu mai e nimic de dat înapoi.'); if (u.dupa !== JSON.stringify(clStarea(p_client, p_zi))) eroare('Comanda s-a schimbat între timp. Deschide-o și corectează.');
      const alt = x => !(x.client_id === p_client && x.zi === p_zi); COM = COM.filter(alt).concat(u.inainte.com).sort((a, b) => a.id - b.id); CLI.mesaje = CLI.mesaje.filter(alt).concat(u.inainte.mes); CLI.inapoi = CLI.inapoi.filter(x => x !== u); vtScrie('A dat înapoi o comandă'); return clDate(); },
    orarul_meu: () => ({ azi: zi(ziR()), ture: T.shifts.filter(t => t.user_id === eu()).map(t => ({ id: t.id, zi: t.day, loc: T.spaces.find(s => s.id === t.space_id).title, starts: t.starts.slice(0, 5), ends: t.ends.slice(0, 5), note: '', opens: t.opens, closes: t.closes, colegi: [], space_id: t.space_id })) }),
    joc_eu: () => ({ contoare: { fise_terminate: 6, deschideri_la_timp: 4, clockin_la_timp: 12, fara_cusur: 3, probleme_rezolvate: 1, teste_trecute: 1 }, serie_max: 6, xp: 340, xp_azi: 12, xp_saptamana: 58, serie: 4, de_confirmat: 0, surse: { punctualitate: 40, fise: 18 }, luna: { castigat: 120, pierdut: 5, net: 115 } }), bonus_azi: () => null,
    puncte_noi: () => ({ acum: iso(acum()), evenimente: [] }),
  };
  const om = () => ({ id: eu(), email: 'demo@exemplu.invalid' });
  window.MM_CONFIG = { supabaseUrl: 'demo', supabaseAnonKey: 'demo' };
  window.supabase = { createClient: () => ({
    from: t => new Q(t),
    rpc: (n, a) => new Promise(gata => SLAB && /^(pontaj_|cmd_(salveaza|raspunde|anuleaza)|agenda_bifeaza|vitrina_(scrie|salveaza)|liv_|log_(ridic|predau|primesc|transfer|diferenta$|lamurit|masina$|masina_gata|pentru))/.test(n) && !/_zi(le)?$/.test(n) ? setTimeout(() => gata(ras(null, { message: 'Failed to fetch' })), 1500) : setTimeout(() => { if (!RPC[n]) return gata(ras(null, { code: 'DEMO', message: 'Funcția nu este în previzualizare.' })); try { gata(ras(RPC[n](a || {}))); } catch (e) { gata(ras(null, { message: e.message })); } }, 60)),
    removeChannel() {}, functions: { invoke: async () => ras(null, { message: 'Nu este în previzualizare.' }) },
    auth: { getSession: async () => ({ data: { session: { user: om() } } }), signInWithPassword: async () => ({ data: { user: om() }, error: null }), signOut: async () => ({}) },
    storage: { from: () => ({ upload: async cale => ras({ path: cale }), createSignedUrl: async () => ras(null), createSignedUrls: async () => ras([]), remove: async () => ras([]) }) },
  }) };

  let CBX = null; const cbC = id => cbStare().comenzi.find(c => c.id === id) || eroare('Comanda nu mai este activă.');
  function cbStare() {
    if (CBX) return CBX;
    const l = (id, produs, cantitate, detalii = '', raspuns = '') => ({ id, produs, cantitate, unitate: 'buc', detalii, raspuns }), s = (sectie, raspuns, ...linii) => ({ sectie, raspuns, gata: false, linii }), ok = { stare: 'ok', fara_tva: 100, cu_tva: 110 };
    const c = (id, client_id, z, ora, etapa, pas, sectii, x = {}) => ({ id, client: CLI.clienti.find(q => q.id === client_id).nume, zi: zi(z), ora, loc: 'Strada Exemplu ' + client_id, contact: 'Persoană Demo', telefon: '0700 000 00' + client_id, pentru_sofer: '', nota: '', preluata_de: 'Patron Demo', client_id, ora_predare: '07:15', eveniment_id: null, etapa, pas, lipsa: [], valoare: ok, avans: ['de_confirmat_client', 'asteapta_productia', 'refuzat'].includes(etapa) ? { pct: 20, minim: 22, primit: 0, lipsa: 22, ok: false } : { pct: 20, minim: 22, primit: 22, lipsa: 0, ok: true }, amprenta: 'a' + id, reconfirmare: false, livrare: { stare: 'de_facut', sofer: null, la: null, problema: '' }, termen_intrebare: null, sectii, ...x });
    return CBX = { preturi: [], sarcini: [{ id: 1, titlu: 'Trimite oferta pentru nunta din februarie', detaliu: '80 de porții', termen: zi(0), de_la: 'Patron Demo' }],
      comenzi: [c(1, 1, 0, '11:00', 'livrat', null, [s('artizani', 'confirmata', l(1, 'Croissant cu unt', 30), l(2, 'Tartă cu fructe', 12))], { livrare: { stare: 'livrat', sofer: 'Șofer Demo', la: iso(la('11:05')), problema: '' } }),
        c(9, 6, -1, '09:30', 'problema', 'suna_clientul', [s('brutarie', 'confirmata', l(91, 'Pâine cu maia', 15))], { livrare: { stare: 'problema', sofer: 'Șofer Demo', la: null, problema: 'Clientul era închis la 09:30.' } }),
        c(2, 2, 1, '08:00', 'de_confirmat_client', 'confirma_clientul', [s('artizani', 'confirmata', l(3, 'Croissant cu unt', 60))]), c(3, 3, 1, '08:00', 'refuzat', 'alege_altceva', [s('artizani', 'refuzata', l(5, 'Croissant cu cacao și vișine', 8, 'fără vișine'), l(6, 'Daneză cu vanilie', 10, '', 'Avem cremă numai pentru 6'))]),
        c(5, 5, 1, '07:30', 'asteapta_productia', 'intreaba_sectia', [s('brutarie', 'noua', l(8, 'Pâine cu maia', 25))]), c(4, 4, 5, '09:00', 'de_confirmat_client', 'cere_pret', [s('artizani', 'confirmata', l(7, 'Croissant cu fistic', 20))], { valoare: { stare: 'de_stabilit', fara_pret: [{ produs_id: 2, produs: 'Croissant cu fistic', unitate: 'buc' }] } }),
        c(6, 2, 4, '', 'de_confirmat_client', 'completeaza', [s('artizani', 'confirmata', l(9, 'Croissant cu unt', 110))], { contact: '', ora_predare: null, lipsa: ['contact', 'ora', 'ora_predare'], eveniment_id: 1 })] };
  }
  const cbDateDemo = () => { const X = cbStare(); return { citit_la: iso(acum()), azi: zi(0), drept: rol === 'GM' ? 'gm' : 'cb2b', ora_limita: '19:00', preturi: X.preturi, oameni: rol === 'GM' ? [{ id: U(9), nume: 'Coordonator B2B Demo' }] : [], comenzi: X.comenzi, sarcini: rol === 'GM' ? [] : X.sarcini,
    calendar: X.comenzi.filter(c => c.zi >= zi(0)).map(c => ({ zi: c.zi, ora: c.ora, fel: c.eveniment_id ? 'eveniment' : 'comanda', titlu: c.eveniment_id ? 'Mic dejun pentru o conferință' : c.client, cine: c.preluata_de, unde: 'livrare, ' + c.loc, comanda_id: c.id, stare: c.etapa })).concat({ zi: zi(12), ora: null, fel: 'program', titlu: 'Sărbătoare demo', cine: '', unde: 'Magazin Gară', comanda_id: null, stare: null }),
    incarcare: [{ zi: zi(1), sectie: 'brutarie', nume: 'Brutărie', unitate: 'buc', obisnuit: 180, zile_in_medie: 0, b2b: 25, maxim: null, stare: 'gri' }, { zi: zi(1), sectie: 'patiserie', nume: 'Patiserie', unitate: 'buc', obisnuit: 140, zile_in_medie: 0, b2b: 78, maxim: 240, stare: 'galben' }, { zi: zi(4), sectie: 'patiserie', nume: 'Patiserie', unitate: 'buc', obisnuit: 150, zile_in_medie: 4, b2b: 110, maxim: 240, stare: 'rosu' }] }; };
  // „Firma azi”: forma răspunsului gm_azi (migrarea 0071), cu un exemplu din fiecare stare.
  const gmDate = () => {
    const b = (bloc, nume, stare, x = {}) => ({ bloc, nume, magazin: false, in_orar: 0, in_tura: 0, primul: null, deschide: null, inchide: null, motiv: '', lipsesc: [], iesiri: [], stare, ...x }), m = (nume, lei, pct) => ({ nume, lei, pct, inchis: false });
    return { citit_la: iso(acum()),
      prezenta: [b('centru', 'Magazin Centru', 'galben', { magazin: true, in_orar: 3, in_tura: 2, primul: '06:55', deschide: '07:00', inchide: '20:00', lipsesc: [{ nume: 'Vânzare Doi Demo', de_la: '09:00' }] }), b('parc', 'Magazin Parc', 'verde', { magazin: true, in_orar: 2, in_tura: 2, primul: '07:50', deschide: '08:00', inchide: '18:00' }), b('gara', 'Magazin Gară', 'verde', { magazin: true, in_orar: 1, in_tura: 1, primul: '07:45', deschide: '08:00', inchide: '16:00' }), b('brutarie', 'Brutărie', 'gri'), b('patiserie', 'Patiserie', 'gri'), b('depozit', 'Depozit', 'gri')],
      vanzari: { zi: zi(-1), total: 10000, pct: 4.2, zile_in_medie: 4, fara: 0, inainte: { zi: zi(-2), total: 9000 }, magazine: [m('Magazin Centru', 5000, 8), m('Magazin Parc', 3000, 1.5), m('Magazin Gară', 2000, -2)], stare: 'info' },
      productie: [{ nume: 'Patiserie', unitate: 'buc', plan: 200, realizat: null, stare: 'gri' }, { nume: 'Brutărie', unitate: 'buc', plan: null, realizat: null, stare: 'gri' }],
      livrari: { azi: 3, livrate: 1, pe_drum: 1, probleme: [], vechi: [{ loc: 'Magazin Parc', sofer: 'Șofer Demo', zi: zi(-3) }], comanda: { mod: 'umbra', pornit: true, vizibila: false, diferente: null, ora_limita: '19:00' } },
      zile: { luna: zi(0).slice(0, 8) + '01', magazine: ['Magazin Centru', 'Magazin Parc', 'Magazin Gară'].map((nume, k) => ({ nume, deschise: 24 - k, fara_program: 0, de_confirmat: [] })), investitii: 0 },
      pnl: ['Magazin Centru', 'Magazin Parc', 'Magazin Gară', 'B2B și evenimente', 'Consolidat'].map(nume => ({ nume, pana_la: null, rezultat: null, progres: null, roi: null, stare: 'gri' })), rebut: [],
      date: { calcule: 0, de_stabilit: 0, bonuri: 0, probleme: [], zile_lipsa: [], surse_goale: ['facturi din SPV'], stare: 'gri' },
      alerte: { critice: [], nesetate: ['Stoc 0 pe ingredient critic', 'Pierdere zilnică peste prag', 'Locație închisă neanunțat'] },
      calendar: [{ zi: zi(1), ora: '10:00', fel: 'comanda', titlu: 'Cafenea Demo', cine: 'Coordonator B2B Demo', unde: 'Livrare', de_confirmat: false, id: 1 }, { zi: zi(2), ora: '16:00', fel: 'training', titlu: 'Vitrina de dimineață', cine: 'Responsabil Demo', unde: 'Magazin Centru', de_confirmat: false, id: 2 }, { zi: zi(12), ora: '18:00', fel: 'eveniment', titlu: 'Seară de degustare', cine: '', unde: 'Magazin Parc', de_confirmat: false, id: 3 }],
      repeta: [{ unde: 'Magazin Gară', fisa: 'Închidere', pas: 'Notează temperatura vitrinei', ori: 4, motiv: '' }] };
  };

  // ----- Bara „Date inventate”, codul QR simulat, paginile din afara probei -----
  const PAGINI = new Set(['acum', 'tura', 'pontaj', 's', 'calendar', 'cursuri', 'c', 'fisa', 'comenzi', 'livrari', 'orarul-meu', 'semnalari', 'scrie', 'rebut', 'pl', 'comanda-agent', 'clienti', 'cifre', 'firma', 'b2b', 'agenda', 'marfa', 'ghidul-meu', 'ghiduri']), stari = {};
  const D = window.DEMO = {
    // Legăturile se urmează prin hash: într-un iframe fără adresă proprie, replace și replaceState ar duce în altă parte.
    mergi(h) { if (location.hash !== h) location.hash = h; },
    inlocuieste(a, b, h) { try { history.replaceState(a, b, h); } catch (e) { D.mergi(h); } },
    pagina() {
      const a = location.hash.replace(/^#\/?/, '').split(/[/?]/)[0]; if (!a || PAGINI.has(a)) return false;
      acInchideFoaia(); 
      document.getElementById('view').innerHTML = '<section class="ac"><article class="ac-card"><span class="ac-et">Previzualizare</span><h1 class="ac-titlu" tabindex="-1">Pagina aceasta este doar în portal</h1><p class="ac-text">Aici se pot încerca Acum, Azi, Comenzi, Calendarul, Academia și prima pagină, din logo.</p><a class="ac-btn" href="#/acum">Înapoi la Acum</a></article></section>';
      document.getElementById('baraJosLoc').innerHTML = baraJos(''); document.body.classList.add('are-bara-jos'); document.querySelectorAll('#nav a').forEach(x => x.classList.remove('on')); return true;
    },
    qr(ce) {
      const des = T.clockings.find(c => c.user_id === eu() && !c.clock_out), t = T.shifts.find(x => x.user_id === eu() && x.day === zi(ziR())), loc = ce === 'iesire' && des ? des.space_id : t ? t.space_id : 'centru';
      const f = acFoaie('Cod QR simulat', `<div class="demo-qr" aria-hidden="true">QR</div><p class="ac-text">În portal, telefonul scanează codul de la intrare. Aici doar confirmi.</p><button class="ac-btn" type="button" data-demo-qr>Am scanat codul</button>`);
      f.el.querySelector('[data-demo-qr]').addEventListener('click', async e => { e.target.disabled = true; const ok = await pontaj(loc, 'demo', ce); f.inchide(); if (ok) { AC.scris = 0; AC.tine = null; incarcaAcum(); } });
    },
    porneste(r, deLaCapat) {
      stari[rol] = { T, F, t: acum() }; if (deLaCapat) vitrina();
      rol = r; const s = !deLaCapat && stari[r];
      if (s) { ({ T, F } = s); puneOra(s.t); } else { puneOra(la(ROLURI[r][2], ziR())); datele(); localStorage.clear(); }
      if (r === 'CB2B') clTarziu();
    },
    async schimba(r, deLaCapat) {
      acInchideFoaia(); document.querySelectorAll('.qr-modal').forEach(x => x.remove()); D.porneste(r, deLaCapat);
      AC = acNou(); AC.om = null; CD.uid = null; for (const a of CD.asteapta.values()) clearTimeout(a.h); CD.asteapta.clear(); PL = null; CMD.cat = null;
      D.inlocuieste(null, '', r === 'AE' ? '#/comanda-agent' : '#/acum'); await deschideSesiunea(om()); D.bara();
    },
    urmator() { const r = typeof AC !== 'undefined' && AC && AC.r, u = r && !r.curent && document.getElementById('acum') && r.urmatorul, t = u && (u.amanat || u.deLa); return t && t > acum() && t < la('23:59', ziR()) ? t : 0; },
    bara() {
      const b = document.getElementById('demoOra'); if (!b) return; const u = D.urmator(), o = t => new Intl.DateTimeFormat('ro-RO', { hour: '2-digit', minute: '2-digit', timeZone: 'Europe/Bucharest' }).format(new Real(t));
      const x = u ? 'Sari la ' + o(u) : o(acum()); if (b.textContent !== x) b.textContent = x; b.disabled = !u; const s = document.getElementById('demoRol'); if (s.value !== rol && document.activeElement !== s) s.value = rol;
    },
  };
  document.addEventListener('click', e => {
    const a = e.target.closest && e.target.closest('a[href]'); if (!a) return; const h = a.getAttribute('href'); e.preventDefault();
    if (h.startsWith('#')) D.mergi(h); else toast('Legăturile din afară sunt oprite în previzualizare.');
  });
  // Un iframe izolat poate opri formularele: trimiterea se face aici, cu aceleași verificări ca ale browserului.
  document.addEventListener('click', e => {
    const b = e.target.closest && e.target.closest('button, input[type=submit]'), f = b && b.type === 'submit' && !b.disabled && b.form; if (!f) return; e.preventDefault();
    if (!f.noValidate && !b.formNoValidate && !f.reportValidity()) return; f.dispatchEvent(new SubmitEvent('submit', { bubbles: true, cancelable: true, submitter: b }));
  });
  document.addEventListener('keydown', e => { if (e.key !== 'Enter' || !e.target.matches || !e.target.matches('form input:not([type=checkbox]):not([type=file])')) return; const b = e.target.form.querySelector('[type=submit]'); if (b) { e.preventDefault(); b.click(); } });
  // „Prima intrare”: cele două carduri de pe un telefon nou; instalarea și permisiunea nu se cer aici.
  let proba = [];
  document.addEventListener('DOMContentLoaded', () => {
    acTelefon = () => proba[0] || ''; acTelefonApasa = async () => { proba.shift(); acDeseneaza(true); };
    document.getElementById('demoRol').innerHTML = Object.entries(ROLURI).map(([k, [, n]]) => `<option value="${k}">${k === 'V' ? n + ' (deschide)' : n}</option>`).join('') + '<option value="prima">Prima intrare</option><option value="slab">Semnal slab: pornește</option><option value="reia">De la capăt</option>';
    document.getElementById('demoRol').addEventListener('change', e => { const v = e.target.value; e.target.blur(); if (v === 'slab') { SLAB = !SLAB; e.target.querySelector('[value=slab]').textContent = 'Semnal slab: ' + (SLAB ? 'oprește' : 'pornește'); e.target.value = rol; return toast(SLAB ? 'Semnal slab: salvările nu mai trec. Încearcă o bifă.' : 'Semnalul a revenit.'); } proba = v === 'prima' ? ['ios'] : []; if (v === 'prima') return D.schimba('V', true); D.schimba(v === 'reia' ? rol : v, v === 'reia'); });
    document.getElementById('demoOra').addEventListener('click', () => { const u = D.urmator(); if (!u) return; puneOra(u + 1000); AC.tine = null; AC.scris = 0; acDeseneaza(true); incarcaAcum(); D.bara(); });
    setInterval(D.bara, 300);
  });
  // O singură dată, înainte de prima pagină.
  puneOra(la(ROLURI.V[2])); vitrina(); datele();
})();
