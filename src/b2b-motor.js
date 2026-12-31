// ---------- Comenzile B2B (#/b2b): ce e de făcut acum și cu ce cuvinte ----------
// Funcții pure, probate cu node tools/banc/test_b2b.js. Starea, valoarea și pasul fiecărei comenzi vin gata din bază (cb2b_ecran); aici se aleg numai ordinea și cuvintele.
// Ce lipsește se spune: un preț neaprobat rămâne „de stabilit”, o secție fără maxim rămâne necunoscută.
if (typeof module !== 'undefined') globalThis.lmCand = require('./limita-motor.js').lmCand;      // numai în probe; în pagină vine din limita-motor.js
const CB_STARI = { asteapta_productia: 'Așteaptă producția', refuzat: 'Producția nu poate', de_confirmat_client: 'De confirmat cu clientul', confirmat: 'Confirmată', in_productie: 'În producție', pregatit: 'Pregătită', in_livrare: 'În livrare', livrat: 'Livrată', problema: 'Problemă la livrare', anulat: 'Anulată' };
const CB_ROSU = new Set(['refuzat', 'problema']), CB_GALBEN = new Set(['asteapta_productia', 'de_confirmat_client']);
const cbTon = s => CB_ROSU.has(s) ? 'rosu' : CB_GALBEN.has(s) ? 'galben' : '';
const CB_LIPSA = { contact: 'Persoana de contact', telefon: 'Telefonul', loc: 'Adresa', ora: 'Ora la client', ora_predare: 'Ora la care pleacă șoferul' };
const cbNr = v => v === null || v === undefined || v === '' || !isFinite(+v) ? null : +v;
const cbN = (v, z = 2) => (+v).toLocaleString('ro-RO', { maximumFractionDigits: z, useGrouping: 'always' });
const cbLei = v => cbNr(v) === null ? 'de stabilit' : (+v).toLocaleString('ro-RO', { minimumFractionDigits: 2, maximumFractionDigits: 2, useGrouping: 'always' }) + ' lei';
const cbPlus = (zi, n) => { const d = new Date(zi + 'T12:00:00Z'); d.setUTCDate(d.getUTCDate() + n); return d.toISOString().slice(0, 10); };
const cbZiLunga = zi => new Intl.DateTimeFormat('ro-RO', { weekday: 'long', day: 'numeric', month: 'long', timeZone: 'UTC' }).format(new Date(zi + 'T12:00:00Z'));
const cbZi = (zi, azi) => zi === azi ? 'azi' : zi === cbPlus(azi, 1) ? 'mâine' : zi === cbPlus(azi, 2) ? 'poimâine' : zi === cbPlus(azi, -1) ? 'ieri' : cbZiLunga(zi);
const cbMare = t => t.charAt(0).toUpperCase() + t.slice(1);
const cbCate = (n, unu, multe) => n === 1 ? unu : `${n}${n % 100 === 0 || n % 100 > 19 ? ' de' : ''} ${multe}`;
const cbSectie = (s, nume = {}) => s === 'artizani' ? 'Artizanii' : nume[s] || s.charAt(0).toUpperCase() + s.slice(1);
const cbLinii = c => (c.sectii || []).flatMap(s => s.linii || []);
const cbLinie = l => `${cbN(l.cantitate, 3)} ${l.unitate} ${l.produs}${l.detalii ? ', ' + l.detalii : ''}`;
// Prețurile care lipsesc și nu au fost încă propuse. O propunere pentru alt client nu ajută comanda aceasta.
const cbFaraPret = (c, preturi) => ((c.valoare || {}).fara_pret || []).filter(x => !(preturi || []).some(p => p.produs_id === x.produs_id && p.unitate === x.unitate && (p.client_id === null || p.client_id === c.client_id)));

const CB_ORDINE = ['suna_clientul', 'alege_altceva', 'lamureste_livrarea', 'intreaba_sectia', 'completeaza', 'spune_conditii', 'cere_pret', 'confirma_clientul', 'intreaba_cum_a_fost'];
// Pașii, în ordinea în care ard. asteapta: nu are nimic de apăsat acum, altcineva trebuie să răspundă.
function cbPasi(d, nume = {}) {
  const acum = Date.parse(d.citit_la), out = [];
  if (d.drept === 'gm') return (d.limite || []).filter(x => x.propunere).map(x => ({ id: 'limita:' + x.propunere.id, fel: 'aproba_limita', limita: x, cap: 'Oră-limită B2B de aprobat', titlu: x.nume, text: cbMare(lmCand(x.propunere.zile, x.propunere.ora)) })).concat((d.preturi || []).map(p => ({ id: 'pret:' + p.id, fel: 'aproba_pret', pret: p, cap: 'Preț de aprobat', titlu: p.produs, text: p.client || 'preț standard, pentru toți clienții' })));
  for (const c of d.comenzi || []) {
    if (!c.pas) continue;
    const L = cbLinii(c), cand = `${cbZi(c.zi, d.azi)}${c.ora ? ', ora ' + c.ora : ''}`, p = { id: `${c.pas}:${c.id}:${c.amprenta || ''}`, fel: c.pas, comanda: c, cap: c.client + ' · ' + cand, text: '', rang: c.pas === 'cere_tarziu' ? 2.8 : CB_ORDINE.indexOf(c.pas) };
    if (c.pas === 'suna_clientul') Object.assign(p, { titlu: 'Sună la ' + c.client, text: (c.livrare || {}).problema || 'Livrarea a avut o problemă.' });
    else if (c.pas === 'alege_altceva') { const r = (c.sectii || []).filter(s => s.raspuns === 'refuzata'); Object.assign(p, { titlu: r.map(s => cbSectie(s.sectie, nume)).join(', ') + (r.length === 1 && r[0].sectie !== 'artizani' ? ' nu poate comanda întreagă' : ' nu pot comanda întreagă'), text: [...new Set(L.map(l => l.raspuns).filter(Boolean))].join(' · ') }); }
    else if (c.pas === 'lamureste_livrarea') Object.assign(p, { titlu: 'Livrarea nu e închisă', text: 'Întreabă șoferul dacă a ajuns la client.' });
    else if (c.pas === 'intreaba_sectia') { const r = (c.sectii || []).filter(s => s.raspuns === 'noua'); Object.assign(p, { titlu: 'Întreabă: ' + r.map(s => cbSectie(s.sectie, nume)).join(', '), text: 'Încă nu a răspuns: ' + r.flatMap(s => s.linii).map(cbLinie).join('; ') }); }
    else if (c.pas === 'cere_tarziu') Object.assign(p, { titlu: 'Întreabă producția dacă mai poate', text: 'Planul s-a închis înainte de răspunsul clientului.' });
    else if (c.pas === 'completeaza') Object.assign(p, { titlu: 'Completează comanda', text: '' });
    else if (c.pas === 'spune_conditii') Object.assign(p, { titlu: 'Ce fel de client este ' + c.client + '?', text: '' });
    else if (c.pas === 'cere_pret') { const f = cbFaraPret(c, d.preturi); Object.assign(p, f.length ? { titlu: 'Propune prețul: ' + f[0].produs, text: '', produs: f[0] } : { titlu: 'Prețul e la aprobat', text: '', asteapta: true }); if (f.length) p.id += ':' + f[0].produs_id + ':' + f[0].unitate; }
    else if (c.pas === 'confirma_clientul') Object.assign(p, { titlu: (c.reconfirmare ? 'Confirmă din nou cu ' : 'Confirmă cu ') + c.client, text: '' });
    else if (c.pas === 'intreaba_cum_a_fost') { const t = Date.parse(c.termen_intrebare); Object.assign(p, { titlu: 'Întreabă cum a fost', text: '' }); if (acum > t) { p.rang = 2.5; p.intarziat = true; } }
    else continue;
    out.push(p);
  }
  for (const s of d.sarcini || []) out.push({ id: 'sarcina:' + s.id, fel: 'sarcina', sarcina: s, cap: s.termen < d.azi ? 'Era pentru ' + cbZi(s.termen, d.azi) : 'Până ' + cbZi(s.termen, d.azi), intarziat: s.termen < d.azi, titlu: s.titlu, text: [s.detaliu, s.de_la].filter(Boolean).join(' · '), rang: s.termen < d.azi ? 2.6 : s.termen === d.azi ? 4.5 : 8 });
  const k = p => p.comanda ? p.comanda.zi + (p.comanda.ora || '99') : p.sarcina.termen;
  return out.map((p, i) => ({ ...p, i })).sort((a, b) => !!a.asteapta - !!b.asteapta || a.rang - b.rang || (k(a) < k(b) ? -1 : k(a) > k(b) ? 1 : a.i - b.i));
}
// Ce intră în ziua de azi și în următoarele 48 de ore, pe zile. Restul comenzilor deschise, dedesubt.
function cbZile(d) {
  const L = (d.comenzi || []).filter(c => c.zi >= d.azi), lim = cbPlus(d.azi, 2), g = {};
  for (const c of L) (g[c.zi <= lim ? c.zi : 'apoi'] = g[c.zi <= lim ? c.zi : 'apoi'] || []).push(c);
  return Object.keys(g).sort((a, b) => a === 'apoi' ? 1 : b === 'apoi' ? -1 : a < b ? -1 : 1).map(z => ({ zi: z, titlu: z === 'apoi' ? 'Mai târziu' : cbMare(cbZi(z, d.azi)), comenzi: g[z].sort((a, b) => a.zi + (a.ora || '99') < b.zi + (b.ora || '99') ? -1 : 1) }));
}
const cbVerdict = (d, P) => { const n = P.filter(p => !p.asteapta).length, L = (d.comenzi || []).filter(c => c.zi === d.azi).length, a = P.length - n; return { titlu: n ? cbCate(n, 'Un lucru de făcut', 'lucruri de făcut') : 'Ești la zi', sub: [L ? cbCate(L, 'O comandă azi', 'comenzi azi') : 'Nicio comandă azi', a ? cbCate(a, 'un preț e la aprobat', 'prețuri sunt la aprobat') : ''].filter(Boolean).join(', ') + '.' }; };

// Avansul: minimul și ce s-a primit vin din bază.
const cbAvansMesaj = a => a.scutit && !(+a.primit > 0) ? '' : a.ok ? `Avansul de ${cbLei(a.primit)} este primit.` : +a.primit > 0 ? `Am primit ${cbLei(a.primit)} avans. Pentru confirmare mai este nevoie de ${cbLei(a.lipsa)}.` : `Pentru confirmare este nevoie de un avans de minim ${cbN(a.pct)}%, adică ${cbLei(a.minim)}.`;
const cbAvansText = a => a.intreaba ? '' : a.scutit && !(+a.primit > 0) ? 'nu se cere, are contract și program zilnic' : +a.primit > 0 ? cbLei(a.primit) + (a.ok || cbNr(a.minim) === null ? '' : `, mai trebuie ${cbLei(a.lipsa)}`) : cbNr(a.minim) === null ? '' : `neprimit, minim ${cbLei(a.minim)}`;
// Contractul și programul zilnic ale clientului, așa cum le-a scris B2B.
const cbConditii = a => { const k = a.conditii || {}; return k.contract && k.program_zilnic ? 'Are contract și program zilnic' : k.contract ? 'Are contract, fără program zilnic' : k.program_zilnic ? 'Are program zilnic, fără contract' : 'Fără contract și fără program zilnic'; };
// Suma scrisă acum: null = nu e o sumă; mic = nu ajunge la minim.
const cbAvans = (v, a) => { const x = cbPret(v), s = x && Math.round(x * 100) / 100; return !s ? { suma: null } : { suma: s, mic: Math.round(s * 100) < Math.round(+a.lipsa * 100) }; };
// Mesajul pentru client. Numai ce e scris pe comandă; ora până la care se mai schimbă ceva vine din setări.
function cbMesaj(c, d) {
  const I = c.inchide_la && Object.fromEntries(new Intl.DateTimeFormat('en-CA', { timeZone: 'Europe/Bucharest', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' }).formatToParts(new Date(c.inchide_la)).map(x => [x.type, x.value]));      // ora secției care se închide prima
  const inainte = I ? `${I.year}-${I.month}-${I.day}` : cbPlus(c.zi, -1), ora = I ? `${I.hour}:${I.minute}` : d.ora_limita, deschis = ora && inainte >= d.azi && !(inainte === d.azi && d.ora >= ora);
  return [`Bună ziua${c.contact ? ', ' + c.contact : ''}!`, `${c.reconfirmare ? 'Am schimbat comanda. Acum este așa' : 'Am notat comanda dumneavoastră'} pentru ${cbZiLunga(c.zi)}, la ora ${c.ora}, la ${c.loc}:\n${cbLinii(c).map(l => '• ' + cbLinie(l)).join('\n')}`,
    `Colegii din producție au confirmat-o. În total: ${cbLei((c.valoare || {}).cu_tva)}, cu TVA.`, cbAvansMesaj(c.avans || {}),
    deschis ? `Dacă vreți să schimbați ceva, scrieți-ne până ${cbZiLunga(inainte)}, la ora ${ora}. După aceea se închide planul de producție.` : 'Planul de producție pentru ziua aceasta este deja închis, așa că nu mai putem schimba cantitățile.',
    'Este bine așa?\nMadame Magnifique'].filter(Boolean).join('\n\n');
}
// Calendarul: 7 zile la vedere, restul până la 30. Încărcarea se spune numai când cere atenție.
function cbCalendar(d, nume = {}) {
  const E = {}, pune = z => E[z] = E[z] || { zi: z, titlu: cbMare(cbZi(z, d.azi)), evenimente: [], incarcare: [] };
  for (const e of d.calendar || []) pune(e.zi).evenimente.push(e);
  const fara = new Set();
  for (const i of d.incarcare || []) {
    const n = i.nume || cbSectie(i.sectie, nume), cere = `${cbN((+i.obisnuit || 0) + +i.b2b)} din ${cbN(i.maxim)} ${i.unitate}`;
    if (i.stare === 'rosu') pune(i.zi).incarcare.push({ ton: 'rosu', text: `${n} peste maxim: ${cere}` });
    else if (i.stare === 'galben') pune(i.zi).incarcare.push({ ton: 'galben', text: `${n} aproape plină: ${cere}` });
    else if (i.stare === 'gri') fara.add(cbNr(i.maxim) === null ? n + ', maximul pe zi' : n + ', producția obișnuită');
  }
  const Z = Object.values(E).sort((a, b) => a.zi < b.zi ? -1 : 1), lim = cbPlus(d.azi, 6);
  return { aproape: Z.filter(z => z.zi <= lim), apoi: Z.filter(z => z.zi > lim), necunoscut: [...fara].sort() };
}
// Ce mai lipsește pentru o comandă, verificat înainte de trimitere. Întoarce câmpurile greșite.
const cbLipsuri = (c, v) => (c.lipsa || []).filter(k => !String(v[k] || '').trim());
const cbPret = v => { const x = String(v || '').trim().replace(/\s/g, '').replace(',', '.'); return /^\d{1,6}(\.\d{1,4})?$/.test(x) ? +x : null; };
if (typeof module !== 'undefined') module.exports = { CB_STARI, CB_LIPSA, cbTon, cbPasi, cbZile, cbVerdict, cbMesaj, cbCalendar, cbLipsuri, cbPret, cbAvans, cbAvansText, cbConditii, cbFaraPret, cbLei, cbZi, cbLinie, cbLinii, cbSectie };
