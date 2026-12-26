// Previzualizarea: o bază mică în memorie, cu date inventate, în locul Supabase. Nimic nu pleacă din pagină și nimic nu se păstrează.
(function () {
  // ----- Memorie proprie: în iframe, localStorage poate fi interzis -----
  const memorie = () => Object.create({ getItem(k) { return Object.prototype.hasOwnProperty.call(this, k) ? this[k] : null; }, setItem(k, v) { this[k] = String(v); }, removeItem(k) { delete this[k]; }, clear() { for (const k of Object.keys(this)) delete this[k]; } });
  for (const n of ['localStorage', 'sessionStorage']) { const m = memorie(); try { Object.defineProperty(window, n, { configurable: true, get: () => m }); } catch (e) {} }

  // ----- Ceasul demo: o marți inventată, care merge mai departe de la ora rolului -----
  const Real = Date, ZI = '2027-01-12', la = (o, z = 0) => Real.parse(`${ZI}T${o}:00+02:00`) + z * 864e5, iso = t => new Real(t).toISOString();
  let decalaj = 0;
  window.Date = new Proxy(Real, { construct: (T, a, N) => Reflect.construct(T, a.length ? a : [Real.now() + decalaj], N === window.Date ? T : N), apply: () => new Real(Real.now() + decalaj).toString(), get: (T, k) => k === 'now' ? () => Real.now() + decalaj : T[k] });
  const acum = () => Real.now() + decalaj, zi = n => iso(la('12:00', n)).slice(0, 10), puneOra = t => { decalaj = t - Real.now(); };

  // ----- Rolurile din comutator -----
  const U = n => '00000000-0000-4000-8000-00000000000' + n;
  const ROLURI = { V: [U(1), 'Vânzare', '07:20'], PPT: [U(2), 'Laborator', '05:45'], LOG: [U(3), 'Șofer', '09:00'], RL: [U(4), 'Responsabil', '08:05'], GM: [U(5), 'Patron', '09:30'] };
  let rol = 'V', T, F;

  function datele() {
    const ture = [], tura = (o, s, z, a, b, x) => ture.push({ id: ture.length + 1, user_id: o, space_id: s, day: zi(z), starts: a + ':00', ends: b + ':00', opens: false, closes: false, note: '', ...x });
    tura(U(1), 'centru', 0, '07:30', '19:30', { opens: true, closes: true }); tura(U(1), 'centru', 1, '11:30', '19:30', { closes: true }); tura(U(1), 'centru', 3, '07:30', '15:30', { opens: true });
    tura(U(2), 'laborator', 0, '06:00', '14:00'); tura(U(2), 'laborator', 1, '06:00', '14:00'); tura(U(2), 'laborator', 2, '06:00', '14:00');
    tura(U(4), 'centru', 0, '08:00', '17:00'); tura(U(4), 'centru', 1, '08:00', '17:00'); tura(U(4), 'centru', 4, '09:00', '18:00');
    const doc = (id, space_id, title, sf, body) => ({ id, space_id, title, source_file: sf, body, procedure_code: null, role_code: null, module: '', pdf_path: null, position: id });
    const proc = (id, role_code, cod, title, body) => ({ ...doc(id, null, title, 'Demo_' + cod, body), procedure_code: cod, role_code });
    const task = (id, role_code, ora, text, procedure_code = null) => ({ id, process_code: 'DEMO', subprocess: '', text, role_code, minutes: 5, schedule: 'Zilnic, ' + ora, verification: '', procedure_code, field_update: '', original: '' });
    const spatiu = (id, type, title, position) => ({ id, type, name: title.replace('Magazin ', ''), title, subtitle: '', deviations_location: '', deviations_filter: {}, domains: [], deliveries_note: '', equipment_note: '', position });
    const rolD = (code, name, position, x = {}) => ({ code, name, responsibilities: 'Rol de probă.', main_processes: [], is_admin: false, sees_all: false, position, ...x });
    const agenda = (id, titlu, ora) => ({ id, ora, rol: 'RL', auto: null, date: [], plan: null, ritm: 'zilnic', unde: '', activ: true, stare: 'azi', tinta: 1, titlu, facute: 0, termen: null, ultima: null, detaliu: '', proprie: false, zi_luna: null, zi_sapt: null, creat_de: null, position: id, pot_bifa: true, bifat_azi: false, pot_sterge: false, pot_programa: false });
    const linie = (id, produs, cantitate, unitate = 'buc', stare = 'noua') => ({ id, a_mea: true, stare, produs, sectie: 'patiserie', tarzie: false, detalii: '', raspuns: '', unitate, cantitate, produs_id: null, modificata: false, raspuns_de: null, raspuns_la: null });
    const comanda = (id, z, client_nume, ora, livrare, linii) => ({ id, zi: zi(z), fel: 'b2b', loc: null, ora, nota: '', tura: null, a_mea: false, autor: 'Birou demo', avans: null, linii, motiv: '', stare: 'trimisa', aviz_pe: '', livrare, telefon: '', space_id: null, client_id: null, created_at: iso(la('16:00', -1)), updated_at: iso(la('16:00', -1)), client_nume, pot_schimba: false });
    const livrare = (id, fel, titlu, unde, ora, al_meu, continut) => ({ id, zi: zi(0), fel, ora, nota: '', poza: '', tura: null, unde, sofer: al_meu ? 'Șofer Demo' : null, stare: 'de_facut', titlu, al_meu, aviz_pe: '', de_unde: 'laborator', detalii: '', facut_de: null, facut_la: null, problema: '', sofer_id: al_meu ? U(3) : null, space_id: null, ceruta_de: null, fara_poza: '', primit_de: '', comanda_id: null, pot_sterge: false,
      continut: continut.map(([produs, cantitate]) => ({ pentru: '', produs, detalii: '', unitate: 'buc', cantitate, confirmat: true })) });
    const eu = Object.entries(ROLURI).map(([role_code, [user_id, nume]]) => ({ user_id, username: 'demo.' + role_code.toLowerCase(), full_name: nume + ' Demo', role_code, active: true }));
    T = {
      profiles: eu, shifts: ture, clockings: [], checklist_runs: [], checklist_marks: [], notifications: [],
      roles: [rolD('GM', 'Patron', 1, { is_admin: false, sees_all: true }), rolD('RL', 'Responsabil de locație', 2), rolD('V', 'Vânzare', 3), rolD('PPT', 'Laborator', 4), rolD('LOG', 'Șofer', 5, { responsibilities: 'Marfa ajunge la timp, întreagă și cu semnătura celui care o primește.' })],
      role_parents: [{ role_code: 'RL', parent_code: 'GM' }, { role_code: 'V', parent_code: 'RL' }, { role_code: 'PPT', parent_code: 'GM' }],
      role_section_access: ['V', 'PPT', 'LOG', 'RL', 'GM'].map(role_code => ({ role_code, section: 'cursuri' })).concat([{ role_code: 'GM', section: 'pl' }]),
      domains: [], processes: [{ code: 'DEMO', name: 'Demo', domain_code: 'D', stake: '', lead_role: '', wave: '', position: 1 }], subprocesses: [],
      spaces: [spatiu('centru', 'magazin', 'Magazin Centru', 1), spatiu('parc', 'magazin', 'Magazin Parc', 2), spatiu('laborator', 'productie', 'Laborator', 3)],
      space_processes: ['centru', 'parc', 'laborator'].map(space_id => ({ space_id, process_code: 'DEMO', is_specific: false, position: 1 })),
      space_roles: [['centru', 'V'], ['centru', 'RL'], ['parc', 'V'], ['laborator', 'PPT']].map(([space_id, role_code]) => ({ space_id, role_code, position: 1 })),
      space_hours: ['centru', 'parc'].flatMap(space_id => [1, 2, 3, 4, 5, 6, 7].map(weekday => ({ space_id, weekday, opens: '08:00:00', closes: '19:00:00' }))),
      procedure_docs: [
        doc(1, 'centru', 'Procedura de deschidere', 'Demo_Deschidere', '## Deschidere\n1. Aprinde luminile\nTemperatura vitrinei: ____ °C\n2. Recepționează marfa de la laborator\n- 40 croissante\n- 12 pâini\nEtichetele de preț sunt la locul lor: ☐ DA ☐ NU\n3. Pornește muzica'),
        doc(2, 'centru', 'Procedura de închidere', 'Demo_Inchidere', '## Închidere\n1. Strânge vitrina\nTemperatura frigiderului: ____ °C\n2. Stinge luminile'),
        doc(3, 'laborator', 'Început de zi', 'Demo_Laborator', '## Pornire\n1. Pornește cuptorul\nTemperatura camerei reci: ____ °C'),
        proc(11, 'V', 'DEMO-1', 'Vitrina de prânz', '## SCOPUL\nVitrina arată plină la ora de vârf.\n\n## PAS CU PAS\n1. Adu produsele din spate, câte o tavă.\n2. Pune în față ce a venit primul.\n3. Verifică eticheta fiecărui produs.'),
        proc(12, 'PPT', 'DEMO-2', 'Tăvile de a doua zi', '## SCOPUL\nDimineața începe cu tăvile gata.\n\n## PAS CU PAS\n1. Numără tăvile din planul de mâine.\n2. Așază hârtia de copt.\n3. Acoperă-le și pune-le în raft.')],
      tasks: [task(1, 'V', 'la prânz', 'Completează vitrina pentru prânz', 'DEMO-1'), task(2, 'V', 'după prânz', 'Curăță mesele'), task(3, 'PPT', '09:00', 'Pregătește tăvile pentru mâine', 'DEMO-2'), task(4, 'PPT', '13:00', 'Curăță masa de lucru'), task(5, 'V', 'înainte de deschidere', 'Verifică pungile și cutiile de la pult'), task(6, 'V', 'seara, cu 30 de minute înainte de închidere', 'Trimite comanda pentru mâine'), task(7, 'V', 'seara, după închidere', 'Trimite raportul zilei')],
      courses: [{ id: 1, title: 'Cum primim un oaspete', description: 'Curs de probă, cu text inventat.', is_common: true, published: true, pass_percent: 80, position: 1, category: 'vanzare-servire' }, { id: 2, title: 'Croissantul, pe scurt', description: 'Curs de probă, cu text inventat.', is_common: true, published: true, pass_percent: 80, position: 2, category: 'patiserie' }],
      lessons: [{ id: 1, course_id: 1, position: 1, title: 'Primele zece secunde', body: 'Text de probă. Salută, zâmbește și lasă omul să aleagă.', video_url: '' }, { id: 2, course_id: 2, position: 1, title: 'Straturi și unt', body: 'Text de probă. Aluatul stă rece, straturile rămân separate.', video_url: '' }],
      cmd_sectii: [{ cod: 'patiserie', nume: 'Patiserie', roluri: ['PPT'], position: 1 }, { cod: 'brutarie', nume: 'Brutărie', roluri: [], position: 2 }],
      cmd_produse: [[1, 'Croissant cu unt', 'patiserie'], [2, 'Tartă cu fructe', 'patiserie'], [3, 'Pâine cu maia', 'brutarie']].map(([id, nume, sectie]) => ({ id, nume, sectie, unitate: 'buc', optiuni: '', activ: true, position: id })),
      pl_books: [{ id: 1, name: 'P&L demo', year: 2026, settings: {}, position: 1 }],
      pl_months: [{ book_id: 1, month: 12, note: '', publicat: false, data: { bauturi: 40000, food: 60000, retail: 20000, faina: 14000, lapte: 9000, cafea: 6000, ambalaje: 3000, salarii: 30000, mentenanta: 2000, utilitati: 7000, software: 1000, marketing: 2000 } }],
      semnalari: [{ id: 1, text: 'Mașina de cafea curge puțin', a_mea: false, autor: 'Vânzare Demo (V)', status: 'deschisa', urgent: true, privata: false, raspuns: '', space_id: 'centru', categorie: 'echipament', created_at: iso(la('07:50')), pot_decide: true, preluat_de: null, updated_at: iso(la('07:50')), rezolvat_de: null, rezolvat_la: null }],
    };
    F = {
      comenzi: [comanda(1, 0, 'Cafenea Inventată', '11:00', 'Strada Exemplu 1', [linie(1, 'Croissant cu unt', 30), linie(2, 'Tartă cu fructe', 12)]), comanda(2, 1, 'Hotel Imaginar', '08:00', 'Strada Exemplu 2', [linie(3, 'Croissant cu unt', 60)])],
      livrari: [livrare(1, 'comanda', 'Cafenea Inventată', 'Strada Exemplu 1', '09:30', true, [['Croissant cu unt', 30], ['Tartă cu fructe', 12]]), livrare(2, 'comanda', 'Hotel Imaginar', 'Strada Exemplu 2', '11:00', false, [['Pâine cu maia', 20]])],
      evenimente: [{ id: 1, titlu: 'Degustare demo', client: '', zi: zi(0), ora_start: '17:00', ora_sfarsit: '19:00', loc: 'Magazin Centru', detalii: '', anulat: false, eu: rol === 'V', oameni: [{ user_id: U(1), nume: 'Vânzare Demo' }] }],
      agenda: [agenda(1, 'Verifică vitrina cu echipa', '09:00'), agenda(2, 'Trimite necesarul pentru mâine', '15:00')],
      decizii: [
        { org: 'demo', sursa: 'raport', id: '1:pret', eticheta: 'Aprovizionare', gravitate: 'alarma', titlu: 'Creștere preț unt +4,5% în SoftPro', text: 'Untul costă 31,35 lei/kg, față de 30,00 lei/kg luna trecută.', propunere: 'Cere o ofertă de la al doilea furnizor până vineri.', cauza: '', provizoriu: false, detalii: [['Preț nou', '31,35 lei/kg'], ['Preț vechi', '30,00 lei/kg'], ['Efect pe lună', '270 lei']], de_verificat: [], direct: true },
        { org: 'demo', sursa: 'whatsapp', id: '2', eticheta: 'Comandă din WhatsApp', titlu: 'Comandă nouă: Cafenea Inventată', text: 'Bună! 40 de croissante pentru joi la 8, mulțumesc.', conversatie: 'Cafenea Inventată', actiune: 'comanda_noua', poze: 0, de_verificat: [], direct: true,
          propunere: { fel: 'b2b', client_id: 1, client_nume: 'Cafenea Inventată', zi: zi(2), ora: '08:00', livrare: 'Strada Exemplu 1', linii: [{ produs_id: 1, produs_nume: 'Croissant cu unt', sectie: 'patiserie', cantitate: 40, unitate: 'buc' }] } },
        { org: 'demo', sursa: 'pontaj', id: '3', eticheta: 'Tură de confirmat', titlu: 'Tura de ieri · Magazin Parc', text: 'în afara zonei locației', intrare: iso(la('08:02', -1)), iesire: iso(la('16:01', -1)), cere_iesire: false, de_verificat: [], direct: false }],
    };
    // La ora la care vine responsabilul, vânzarea a făcut deja deschiderea.
    if (rol === 'RL') { const d = T.procedure_docs[0], steps = pasiDin(d.body, d.title); T.clockings.push({ id: 1, user_id: U(1), space_id: 'centru', shift_id: null, clock_in: iso(la('07:28')), clock_out: null });
      T.checklist_runs.push({ id: 1, cheie: 'doc:1', doc_id: 1, title: 'Deschidere', space_id: 'centru', day: zi(0), steps, due_at: iso(la('08:00')), started_by: U(1), started_at: iso(la('07:30')), finished_at: iso(la('07:50')), finished_by: U(1), note: '' });
      steps.forEach((x, idx) => T.checklist_marks.push({ id: idx + 1, run_id: 1, idx, status: 'facut', value: x.tip === 'valoare' ? '3,5' : x.tip === 'dans' ? 'DA' : '', note: '', marked_by: U(1), at: iso(la('07:45')) })); }
  }

  // ----- Tabelele -----
  let nr = 100;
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
    then(a, b) { return new Promise(gata => setTimeout(() => gata(this.face()), 60)).then(a, b); }
  }
  const OP = { eq: (a, b) => a === b, neq: (a, b) => a !== b, gte: (a, b) => a >= b, lte: (a, b) => a <= b, gt: (a, b) => a > b, lt: (a, b) => a < b, in: (a, b) => b.includes(a), is: (a, b) => (a === undefined ? null : a) === b };
  for (const [n, fn] of Object.entries(OP)) Q.prototype[n] = function (c, v) { this.f.push(x => fn(x[c], v)); return this; };

  // ----- Funcțiile bazei -----
  const eu = () => ROLURI[rol][0], eroare = m => { throw { message: m }; }, sef = () => rol === 'GM';
  const zile = (L, f) => [...new Set(L.map(x => x.zi))].sort().map(z => f(z, L.filter(x => x.zi === z)));
  const RPC = {
    valori_vazute: () => true, agenda_am: () => rol === 'RL', orar_sef: () => false, bonus_locatii: () => [], prezentare_rol: () => 0, wa_de_confirmat: () => [], pl_calculat: () => null, pl_evidente: () => [], std_rezumat: () => null,
    cmd_sectiile_mele: () => rol === 'PPT' ? ['patiserie'] : [],
    pontaj_intrare_geo: ({ p_space }) => { if (T.clockings.some(c => c.user_id === eu() && !c.clock_out)) eroare('Ai deja o tură deschisă.'); const c = { id: ++nr, user_id: eu(), space_id: p_space, shift_id: null, clock_in: iso(acum()), clock_out: null }; T.clockings.push(c); return { ...c, geo: 'valid' }; },
    pontaj_iesire_geo: () => { const c = T.clockings.find(x => x.user_id === eu() && !x.clock_out); if (!c) eroare('Nu ești în tură.'); c.clock_out = iso(acum()); return { ...c, geo: 'valid' }; },
    cmd_zile: ({ p_de, p_pana }) => zile(rol === 'V' || rol === 'LOG' ? [] : F.comenzi, (z, L) => ({ zi: z, comenzi: L.length, refuzate: L.filter(c => c.linii.some(l => l.stare === 'refuzata')).length, de_confirmat: L.reduce((n, c) => n + c.linii.filter(l => l.stare === 'noua').length, 0) })).filter(z => z.zi >= p_de && z.zi <= p_pana),
    cmd_zi: ({ p_zi }) => ({ zi: p_zi, birou: sef(), tarzie: false, comenzi: rol === 'V' || rol === 'LOG' ? [] : F.comenzi.filter(c => c.zi === p_zi), ora_limita: '19:00', sectiile_mele: RPC.cmd_sectiile_mele() }),
    cmd_raspunde: ({ p_linii, p_stare, p_raspuns }) => { for (const c of F.comenzi) for (const l of c.linii) if (p_linii.includes(l.id)) Object.assign(l, { stare: p_stare, raspuns: p_raspuns || '', raspuns_de: 'Laborator Demo', raspuns_la: iso(acum()) }); return null; },
    liv_zile: () => zile(F.livrari, (z, L) => ({ zi: z, toate: L.length, ramase: L.filter(l => l.stare !== 'livrat').length, fara_sofer: L.filter(l => !l.sofer_id).length })),
    liv_zi: ({ p_zi }) => ({ zi: p_zi, birou: sef(), sofer: rol === 'LOG', soferi: sef() ? [{ user_id: U(3), nume: 'Șofer Demo' }] : [], livrari: rol === 'LOG' || sef() ? F.livrari.filter(l => l.zi === p_zi).map(l => ({ ...l, al_meu: l.sofer_id === eu() })) : [], pot_adauga: false }),
    liv_pune_sofer: ({ p_id, p_sofer }) => { Object.assign(F.livrari.find(l => l.id === p_id), { sofer_id: p_sofer || null, sofer: p_sofer ? 'Șofer Demo' : null }); return null; },
    liv_stare: ({ p_id, p_stare, p }) => { Object.assign(F.livrari.find(l => l.id === p_id), p, { stare: p_stare, facut_la: iso(acum()) }); return null; },
    evenimente_lista: ({ p_de, p_pana }) => ({ sef: false, oameni: [], evenimente: F.evenimente.filter(e => e.zi >= p_de && e.zi <= p_pana) }),
    agenda_zi: () => ({ azi: zi(0), sef: false, sarcini: rol === 'RL' ? F.agenda : [] }),
    agenda_bifeaza: ({ p_sarcina, p_facut }) => { Object.assign(F.agenda.find(a => a.id === p_sarcina), { bifat_azi: p_facut, stare: p_facut ? 'gata' : 'azi', facute: p_facut ? 1 : 0 }); return null; },
    semnalarile: () => T.semnalari,
    tablou_bord: () => ({ azi: zi(0), acum: '09:30', zile: [], b2b_de_confirmat: 0, locatii: [{ lipsesc: [], semnalari: { deschise: T.semnalari.filter(s => s.status === 'deschisa').length, urgente: T.semnalari.filter(s => s.status === 'deschisa').length }, comenzi: { de_confirmat: 0 } }] }),
    decizii_de_luat: () => F.decizii, decizie_ia: ({ p_id, p_decizie }) => { F.decizii = F.decizii.filter(d => d.id !== p_id); return { stare: 'salvat', decizie: p_decizie, anuntati: 1 }; },
    orarul_meu: () => ({ azi: zi(0), ture: T.shifts.filter(t => t.user_id === eu()).map(t => ({ id: t.id, zi: t.day, loc: T.spaces.find(s => s.id === t.space_id).title, starts: t.starts.slice(0, 5), ends: t.ends.slice(0, 5), note: '', opens: t.opens, closes: t.closes, colegi: [], space_id: t.space_id })) }),
    puncte_noi: () => ({ acum: iso(acum()), evenimente: [] }),
  };
  const om = () => ({ id: eu(), email: 'demo@exemplu.invalid' });
  window.MM_CONFIG = { supabaseUrl: 'demo', supabaseAnonKey: 'demo' };
  window.supabase = { createClient: () => ({
    from: t => new Q(t),
    rpc: (n, a) => new Promise(gata => setTimeout(() => { if (!RPC[n]) return gata(ras(null, { code: 'DEMO', message: 'Funcția nu este în previzualizare.' })); try { gata(ras(RPC[n](a || {}))); } catch (e) { gata(ras(null, { message: e.message })); } }, 60)),
    removeChannel() {}, functions: { invoke: async () => ras(null, { message: 'Nu este în previzualizare.' }) },
    auth: { getSession: async () => ({ data: { session: { user: om() } } }), signInWithPassword: async () => ({ data: { user: om() }, error: null }), signOut: async () => ({}) },
    storage: { from: () => ({ upload: async cale => ras({ path: cale }), createSignedUrl: async () => ras(null), createSignedUrls: async () => ras([]), remove: async () => ras([]) }) },
  }) };

  // ----- Bara „Date inventate”, codul QR simulat, paginile din afara probei -----
  const PAGINI = new Set(['acum', 's', 'calendar', 'cursuri', 'c', 'fisa', 'comenzi', 'livrari', 'orarul-meu', 'semnalari', 'pl']), stari = {};
  const D = window.DEMO = {
    // Legăturile se urmează prin hash: într-un iframe fără adresă proprie, replace și replaceState ar duce în altă parte.
    mergi(h) { if (location.hash !== h) location.hash = h; },
    inlocuieste(a, b, h) { try { history.replaceState(a, b, h); } catch (e) { D.mergi(h); } },
    pagina() {
      const a = location.hash.replace(/^#\/?/, '').split(/[/?]/)[0]; if (!a || PAGINI.has(a)) return false;
      acInchideFoaia(); 
      document.getElementById('view').innerHTML = '<section class="ac"><article class="ac-card"><span class="ac-et">Previzualizare</span><h1 class="ac-titlu" tabindex="-1">Pagina aceasta este doar în portal</h1><p class="ac-text">Aici se pot încerca Acum, Calendarul, Academia și prima pagină, din logo.</p><a class="ac-btn" href="#/acum">Înapoi la Acum</a></article></section>';
      document.getElementById('baraJosLoc').innerHTML = baraJos(''); document.body.classList.add('are-bara-jos'); document.querySelectorAll('#nav a').forEach(x => x.classList.remove('on')); return true;
    },
    qr(ce) {
      const des = T.clockings.find(c => c.user_id === eu() && !c.clock_out), t = T.shifts.find(x => x.user_id === eu() && x.day === zi(0)), loc = ce === 'iesire' && des ? des.space_id : t ? t.space_id : 'centru';
      const f = acFoaie('Cod QR simulat', `<div class="demo-qr" aria-hidden="true">QR</div><p class="ac-text">În portal, telefonul scanează codul de la intrare. Aici doar confirmi.</p><button class="ac-btn" type="button" data-demo-qr>Am scanat codul</button>`);
      f.el.querySelector('[data-demo-qr]').addEventListener('click', async e => { e.target.disabled = true; const ok = await pontaj(loc, 'demo', ce); f.inchide(); if (ok) { AC.scris = 0; AC.tine = null; incarcaAcum(); } });
    },
    porneste(r, deLaCapat) {
      stari[rol] = { T, F, t: acum() };
      rol = r; const s = !deLaCapat && stari[r];
      if (s) { ({ T, F } = s); puneOra(s.t); } else { puneOra(la(ROLURI[r][2])); datele(); localStorage.clear(); }
    },
    async schimba(r, deLaCapat) {
      acInchideFoaia(); document.querySelectorAll('.qr-modal').forEach(x => x.remove()); D.porneste(r, deLaCapat);
      AC = acNou(); AC.om = null; CD.uid = null; for (const a of CD.asteapta.values()) clearTimeout(a.h); CD.asteapta.clear(); PL = null; CMD.cat = null;
      D.inlocuieste(null, '', '#/acum'); await deschideSesiunea(om()); D.bara();
    },
    urmator() { const r = typeof AC !== 'undefined' && AC && AC.r, u = r && !r.curent && document.getElementById('acum') && r.urmatorul, t = u && (u.amanat || u.deLa); return t && t > acum() && t < la('23:59') ? t : 0; },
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
    document.getElementById('demoRol').innerHTML = Object.entries(ROLURI).map(([k, [, n]]) => `<option value="${k}">${k === 'V' ? n + ' (deschide)' : n}</option>`).join('') + '<option value="prima">Prima intrare</option><option value="reia">De la capăt</option>';
    document.getElementById('demoRol').addEventListener('change', e => { const v = e.target.value; e.target.blur(); proba = v === 'prima' ? ['ios', 'push'] : []; if (v === 'prima') return D.schimba('V', true); D.schimba(v === 'reia' ? rol : v, v === 'reia'); });
    document.getElementById('demoOra').addEventListener('click', () => { const u = D.urmator(); if (!u) return; puneOra(u + 1000); AC.tine = null; AC.scris = 0; acDeseneaza(true); incarcaAcum(); D.bara(); });
    setInterval(D.bara, 300);
  });
  // O singură dată, înainte de prima pagină.
  puneOra(la(ROLURI.V[2])); datele();
})();
