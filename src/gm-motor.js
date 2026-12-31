// ---------- „Firma azi” (#/firma): socoteala ecranului ----------
// Funcții pure, probate cu node tools/banc/test_gm.js. Cifrele vin gata din bază (gm_azi); aici se aleg numai cuvintele, ordinea și ce cere atenție.
// Ce lipsește este „gri”, cu motivul scris; niciodată verde și niciodată 0.
const GM_STARI = { verde: 'În regulă', galben: 'De văzut', rosu: 'Acum', gri: 'Nu știm', urmeaza: 'Urmează', inchis: 'Închis', info: '' };
const gmNr = v => v === null || v === undefined || v === '' || !isFinite(+v) ? null : +v;
const gmN = (v, z = 2) => gmNr(v) === null ? 'de stabilit' : (+v).toLocaleString('ro-RO', { maximumFractionDigits: z, useGrouping: 'always' }).replace('-', '−');
const gmLei = v => gmNr(v) === null ? 'de stabilit' : gmN(v, 0) + ' lei';
const gmCate = (n, unu, multe) => n === 1 ? unu : `${n}${n % 100 === 0 || n % 100 > 19 ? ' de' : ''} ${multe}`;
const gmZi = (z, f = { day: 'numeric', month: 'long' }) => new Intl.DateTimeFormat('ro-RO', { ...f, timeZone: 'UTC' }).format(new Date(z + 'T00:00:00Z'));
const gmFata = p => gmNr(p) === null ? '' : +p === 0 ? 'cât media' : `cu ${gmN(Math.abs(p), 1)}% ${p > 0 ? 'peste' : 'sub'} medie`;
const GM_RANG = { rosu: 0, galben: 1, gri: 2, info: 3, urmeaza: 3, inchis: 3, verde: 4 };
const gmCeaMaiGrea = L => L.reduce((a, b) => GM_RANG[b] < GM_RANG[a] ? b : a, 'verde');

// ----- Ce cere atenție: cine, unde, de ce și unde se rezolvă -----
function gmExceptii(d) {
  const E = [], pune = (cheie, stare, titlu, cine, unde, dece, href = '') => E.push({ cheie, stare, titlu, cine, unde, dece, href });
  ((d.alerte || {}).critice || []).slice(0, 3).forEach((a, i) => pune('critic' + i, 'rosu', a.ce, '', a.unde, `alertă de la ${a.la}`));
  for (const b of d.prezenta || []) {
    const href = b.magazin ? '#/echipa?tab=azi&s=' + b.bloc : '#/pontaje', cine = b.lipsesc.map(o => `${o.nume} (${o.de_la})`).join(', ');
    if (b.stare === 'rosu') pune('inchis-' + b.bloc, 'rosu', `${b.nume}: niciun pontaj la deschidere`, cine || 'nimeni în orar', b.nume, `programul a început la ${b.deschide}`, href);
    else if (b.lipsesc.length) pune('lipsa-' + b.bloc, 'galben', `${b.nume}: ${b.lipsesc.length === 1 ? 'un om nepontat' : gmCate(b.lipsesc.length, '', 'oameni nepontați')}`, cine, b.nume, 'tura a început și nu există pontaj', href);
    else if (b.stare === 'galben' && !b.iesiri.length && !b.in_orar) pune('orar-' + b.bloc, 'galben', `${b.nume}: nimeni în orarul de azi`, 'de stabilit', b.nume, b.primul ? `magazinul e deschis; primul pontaj la ${b.primul}` : 'magazinul e deschis, dar nu are ture scrise', '#/orar');
    else if (b.stare === 'galben' && !b.iesiri.length && b.primul > b.deschide) pune('tarziu-' + b.bloc, 'galben', `${b.nume}: deschis mai târziu`, '', b.nume, `program de la ${b.deschide}, primul pontaj la ${b.primul}`, href);
    if (b.iesiri.length) pune('iesire-' + b.bloc, 'galben', `${b.nume}: ${b.iesiri.length === 1 ? 'o ieșire nepontată' : gmCate(b.iesiri.length, '', 'ieșiri nepontate')}`, b.iesiri.map(o => `${o.nume} (din ${o.de_la})`).join(', '), b.nume, 'pontajul a rămas deschis peste 14 ore', '#/pontaje');
  }
  const l = d.livrari || {}, soferi = L => [...new Set(L.map(x => x.sofer || 'fără șofer'))].join(', '), locuri = L => [...new Set(L.map(x => x.loc))].join(', ');
  if ((l.probleme || []).length) pune('liv-azi', 'rosu', l.probleme.length === 1 ? 'O livrare de azi are o problemă' : `${gmCate(l.probleme.length, '', 'livrări')} de azi au probleme`, soferi(l.probleme), locuri(l.probleme), l.probleme.map(x => x.ce).filter(Boolean).join('; ') || 'motivul nu e scris', '#/livrari');
  if ((l.vechi || []).length) pune('liv-vechi', 'galben', l.vechi.length === 1 ? 'O livrare veche a rămas deschisă' : `${gmCate(l.vechi.length, '', 'livrări')} vechi au rămas deschise`, soferi(l.vechi), locuri(l.vechi), `fără Done, cea mai veche din ${gmZi(l.vechi[0].zi)}`, '#/livrari?zi=' + l.vechi[0].zi);
  const c = l.comanda || {}; if (gmNr(c.diferente) > 0) pune('comanda', 'galben', `Comanda de mâine: ${gmCate(+c.diferente, 'o diferență de aprobat', 'diferențe de aprobat')}`, 'Conducerea', 'Comanda magazinelor', `se închide la ${c.ora_limita}`, '#/acum');
  if ((d.vanzari || {}).stare === 'galben') pune('vanzari', 'galben', `Vânzări ${gmFata(d.vanzari.pct)}`, '', d.vanzari.magazine.filter(m => gmNr(m.pct) < 0).map(m => `${m.nume}, ${gmFata(m.pct)}`).join('; '), `${gmZi(d.vanzari.zi)}, față de ultimele zile la fel`);
  const g = d.date || {};
  for (const z of g.zile_lipsa || []) pune('zile-' + z.nume, 'rosu', `${z.nume}: ${gmCate(z.zile, 'o zi fără vânzări citite', 'zile fără vânzări citite')}`, '', z.nume, 'citirea din Gesto nu a adus ziua întreagă');
  (g.probleme || []).forEach((p, i) => pune('date' + i, 'galben', p.titlu, '', p.zi ? gmZi(p.zi) : '', p.text));
  // Peste 48 de ore la contabilitate: roșu, un singur rând de fel, cu locul și cine are mingea. Fără sume.
  const T = d.termene || [], CINE = { EC: 'Contabilitatea', RL: 'Responsabilul de magazin', SP: 'Șeful de secție', ADM: 'Administrativ' };
  for (const [fel, unu, multe, dece] of [['casa_pv', 'Un proces-verbal de casă a trecut de termen', 'procese-verbale de casă au trecut de termen', 'închiderea zilei nu este lămurită'], ['bon_corectie', 'Un bon de corecție a trecut de termen', 'bonuri de corecție au trecut de termen', 'datele nu sunt reparate']]) {
    const L = T.filter(t => t.fel === fel); if (L.length) pune('termen-' + fel, 'rosu', gmCate(L.length, unu, multe), [...new Set(L.map(t => CINE[t.rol] || 'de stabilit'))].join(', '), [...new Set(L.map(t => t.unde).filter(Boolean))].join(', '), `${dece}; ${L.length === 1 ? L[0].titlu : 'cel mai vechi: ' + L[0].titlu}`);
  }
  const bonuri = (g.bonuri || 0) - T.filter(t => t.fel === 'bon_corectie').length;
  if (bonuri > 0) pune('bonuri', 'galben', gmCate(bonuri, 'Un bon de corecție deschis', 'bonuri de corecție deschise'), 'Contabilitatea', '', 'fișierele trebuie reparate și trimise din nou', '#/cifre');
  return E.map((e, i) => [e, i]).sort((a, b) => GM_RANG[a[0].stare] - GM_RANG[b[0].stare] || a[1] - b[1]).map(x => x[0]);
}

// ----- Cele patru blocuri: rândurile cu date și, separat, ce nu se știe încă -----
function gmBlocuri(d) {
  const bloc = titlu => ({ titlu, randuri: [], gri: [] }), P = bloc('Pulsul de azi'), B = bloc('Sănătatea financiară'), O = bloc('Comenzi, evenimente și echipă');
  const rand = (b, cheie, ce, sub, stare, linii = [], href = '') => b.randuri.push({ cheie, ce, sub, stare, linii, href }), gri = (b, ce, dece) => b.gri.push({ ce, dece }), li = (ce, val, stare = 'info', href = '') => ({ ce, val, stare, href });
  // Prezența: blocurile fără date stau la „nu știm”, ca restul să poată fi verde.
  const pr = d.prezenta || [], st = pr.filter(b => b.stare !== 'gri'), fara = pr.filter(b => b.stare === 'gri' && b.bloc !== 'de_stabilit'), sec = pr.find(b => b.bloc === 'de_stabilit'), inT = pr.reduce((n, b) => n + b.in_tura, 0);
  if (st.length) rand(P, 'prezenta', 'Prezență', `${inT ? gmCate(inT, 'un om', 'oameni') : 'Nimeni'} în tură acum`, gmCeaMaiGrea(st.map(b => b.stare)), st.map(b => li(b.nume, b.stare === 'inchis' ? b.motiv || '' : b.stare === 'urmeaza' ? (b.deschide ? 'de la ' + b.deschide : gmCate(b.in_orar, 'un om în orar', 'oameni în orar')) : b.in_orar ? `${b.in_orar - b.lipsesc.length} din ${b.in_orar} veniți` : `${b.in_tura} în tură, fără orar`, b.stare)), '#/echipa?tab=toate');
  if (fara.length) gri(P, 'Prezența: ' + fara.map(b => b.nume).join(', '), 'fără ture scrise și fără niciun pontaj azi');
  if (sec) gri(P, `Secția: ${gmCate(sec.in_tura || sec.in_orar, 'un om', 'oameni')} în tură`, 'șeful de producție nu are secția trecută');
  const v = d.vanzari || {};
  if (gmNr(v.total) !== null) rand(P, 'vanzari', `Vânzări, ${gmZi(v.zi, { weekday: 'long', day: 'numeric', month: 'long' })}`, `${gmLei(v.total)} cu TVA${gmFata(v.pct) ? ', ' + gmFata(v.pct) : ''}`, v.stare, [...v.magazine.map(m => li(m.nume, m.lei === null || m.lei === undefined ? (m.inchis ? 'închis' : 'de stabilit') : gmLei(m.lei) + (gmFata(m.pct) ? ` · ${gmFata(m.pct)}` : ''))), ...(v.inainte ? [li(`Înainte, ${gmZi(v.inainte.zi)}`, gmLei(v.inainte.total))] : [])]);
  else gri(P, 'Vânzări, ziua încheiată', v.zi ? `${gmCate(v.fara, 'un magazin nu are', 'magazine nu au')} vânzări citite pe ${gmZi(v.zi)}` : 'nicio vânzare citită din Gesto');
  gri(P, 'Vânzări, azi pe oră', 'Gesto se citește o singură dată, noaptea');
  const pd = d.productie || [], cu = pd.filter(x => gmNr(x.plan) !== null), stiut = cu.filter(x => x.stare !== 'gri');
  if (cu.length) rand(P, 'productie', 'Producție', stiut.length === cu.length ? 'planul și ce a plecat' : 'planul de azi; realizatul nu se știe', stiut.length === cu.length ? gmCeaMaiGrea(cu.map(x => x.stare)) : 'gri', cu.map(x => li(x.nume, gmNr(x.realizat) !== null ? `${gmN(x.realizat)} din ${gmN(x.plan)} ${x.unitate}` : `plan ${gmN(x.plan)} ${x.unitate}`, x.stare === 'gri' ? 'info' : x.stare)));
  const fp = pd.filter(x => gmNr(x.plan) === null).map(x => x.nume); if (fp.length) gri(P, 'Producție: ' + fp.join(', '), 'niciun plan pentru azi');
  gri(P, 'Stocul de semifabricate', 'nu sunt numărate și nu au minim stabilit');
  const l = d.livrari || {}, c = l.comanda || {};
  if (l.azi || (l.vechi || []).length) rand(P, 'livrari', 'Livrări', l.azi ? `${l.livrate} din ${l.azi} livrate` : 'nicio livrare azi', (l.probleme || []).length ? 'rosu' : (l.vechi || []).length ? 'galben' : 'verde', [li('Pe drum', String(l.pe_drum || 0)), li('Rămase din urmă', String((l.vechi || []).length))], '#/livrari');
  else gri(P, 'Livrări', 'nicio livrare scrisă pentru azi');
  if (c.vizibila) rand(P, 'comanda', 'Comanda de mâine', +c.diferente ? `${gmCate(+c.diferente, 'o diferență', 'diferențe')}, până la ${c.ora_limita}` : 'fără diferențe', +c.diferente ? 'galben' : 'verde', [], '#/acum'); else gri(P, 'Comanda de mâine, diferențe', 'propunerea rulează în probă, fără să fie arătată');

  gri(B, 'De plătit', 'facturile și scadențele nu se introduc încă');
  const z = d.zile || {}, zm = z.magazine || [], conf = [...new Set(zm.flatMap(m => m.de_confirmat))].sort();
  if (zm.length && zm.every(m => !m.fara_program)) rand(B, 'zile', `Zile deschise în ${gmZi(z.luna, { month: 'long' })}`, zm.map(m => `${m.nume} ${m.deschise}`).join(', '), conf.length ? 'galben' : 'info', conf.map(q => li(gmZi(q), 'deschis sau închis?')));
  else if (zm.length) gri(B, 'Zile deschise', 'un magazin nu are programul scris');
  const pl = d.pnl || [], cun = pl.filter(x => x.stare !== 'gri');
  if (cun.length) rand(B, 'pnl', 'P&L 4 + 1', cun.length === pl.length ? 'luna aceasta' : `${cun.length} din ${pl.length} calculate`, cun.length === pl.length ? gmCeaMaiGrea(pl.map(x => x.stare)) : 'gri', pl.map(x => li(x.nume, x.stare === 'gri' ? 'de stabilit' : gmLei(x.rezultat) + (gmNr(x.progres) !== null ? ` · ${gmN(x.progres, 0)}% din prag` : ''), x.stare === 'gri' ? 'info' : x.stare)), '#/cifre'); else gri(B, 'P&L 4 + 1 și pragul de rentabilitate', 'lipsesc costurile, deci calculul nu a rulat');
  if (!z.investitii) gri(B, 'ROI', 'nicio investiție trecută'); else if (!pl.some(x => gmNr(x.roi) !== null)) gri(B, 'ROI', 'apare după primul calcul complet');
  const rb = d.rebut || []; if (rb.length) rand(B, 'rebut', 'Rebut azi', `${gmCate(rb.length, 'un produs', 'produse')}; valoarea e de stabilit, lipsește costul`, 'gri', rb.map(x => li(`${x.ce}, ${x.loc}`, `${gmN(x.cantitate, 3)} ${x.unitate}`)), '#/rebut'); else gri(B, 'Rebut azi', 'nimic înregistrat; nu înseamnă că nu a fost');
  const g = d.date || {}, dl = (g.probleme || []).length + (g.bonuri || 0) + (g.zile_lipsa || []).length;
  if (dl || g.stare === 'verde') rand(B, 'date', 'Starea datelor', dl ? gmCate(dl, 'un lucru de lămurit', 'lucruri de lămurit') : 'tot ce a venit se leagă', g.stare, []);
  if ((g.surse_goale || []).length) gri(B, 'Surse care nu au trimis nimic', g.surse_goale.join('; '));

  const C = d.calendar || [], azi = (d.citit_zi || ''), in7 = C.filter(x => gmPeste(azi, x.zi) <= 7), CE = { eveniment: 'Eveniment', comanda: 'Comandă', training: 'Training', program: 'Program' };
  rand(O, 'calendar', 'Următoarele 7 zile', in7.length ? gmCate(in7.length, 'un lucru programat', 'lucruri programate') : 'nimic programat', C.some(x => x.de_confirmat) ? 'galben' : 'info', C.map(x => ({ ...li(`${gmZi(x.zi, { weekday: 'short', day: 'numeric', month: 'short' })}${x.ora ? ', ' + x.ora : ''} · ${x.fel === 'program' ? '' : CE[x.fel] + ': '}${x.titlu}`, [x.unde, x.fel === 'comanda' && x.cine ? 'preluată de ' + x.cine : x.cine].filter(Boolean).join(' · '), x.de_confirmat ? 'galben' : 'info', x.fel === 'comanda' ? `#/comenzi?zi=${x.zi}&c=${x.id}` : ''), tarziu: gmPeste(azi, x.zi) > 7 })), '#/evenimente');
  gri(O, 'Valoarea comenzilor și capacitatea', 'nu se introduc încă'); gri(O, 'Evaluările la 30 și 90 de zile', 'nu există data angajării');
  const r = d.repeta || []; if (r.length) rand(O, 'repeta', 'Se repetă', gmCate(r.length, 'un pas nefăcut de cel puțin 3 ori în 14 zile', 'pași nefăcuți de cel puțin 3 ori în 14 zile'), 'info', r.map(x => li(`${x.unde}: ${x.pas}`, `de ${x.ori} ori${x.motiv ? ' · ' + x.motiv : ''}`)), '#/activitate');
  return [P, B, O];
}
const gmPeste = (a, b) => Math.round((Date.parse(b) - Date.parse(a)) / 864e5);

// Verdictul de sus. „Totul e în regulă” apare numai când nu e nimic de văzut și nimic necunoscut.
function gmVerdict(E, blocuri, alerte) {
  const nec = blocuri.reduce((n, b) => n + b.gri.length + b.randuri.filter(r => r.stare === 'gri').length, 0) + ((alerte || {}).nesetate || []).length, r = E.filter(e => e.stare === 'rosu').length;
  const rest = nec ? `${gmCate(nec, 'Un lucru nu se știe', 'lucruri nu se știu')} încă.` : 'Restul e în regulă.';
  if (E.length) return { stare: r ? 'rosu' : 'galben', titlu: E.length === 1 ? 'Un lucru cere atenția' : `${gmCate(E.length, '', 'lucruri')} cer atenția`, sub: rest };
  return nec ? { stare: 'gri', titlu: 'Nimic de rezolvat acum', sub: rest } : { stare: 'verde', titlu: 'Totul e în regulă', sub: 'Poți închide pagina.' };
}
function gmPagina(d) { const exceptii = gmExceptii(d), blocuri = gmBlocuri(d); return { exceptii, blocuri, nesetate: (d.alerte || {}).nesetate || [], verdict: gmVerdict(exceptii, blocuri, d.alerte) }; }
if (typeof module !== 'undefined') module.exports = { gmPagina, gmExceptii, gmBlocuri, gmVerdict, gmCate, gmLei, gmFata };
