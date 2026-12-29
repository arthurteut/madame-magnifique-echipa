// ---------- Motorul mesajelor: citește ce a scris omul și spune ce fel de mesaj e, ce produse are și cui îi e adresat ----------
// Funcții pure, fără rețea și fără model de limbaj: reguli scrise plus cuvintele învățate din confirmările echipei. Ce nu e sigur se întreabă, nu se ghicește.
// D = { produse: [{ id, nume, unitate }], oameni: [{ id, nume }], invatate: { cuvant: { fel: de câte ori } } }
const MS_FEL = {
  neconform: 'Scos de la vânzare', vitrina: 'Produse pentru vitrină', necesar: 'De cumpărat', defect: 'Ceva nu merge', client: 'Client', program: 'Program', om: 'Mesaj', altceva: 'Altceva' };
const msNorm = t => String(t || '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[^a-z0-9%.,@]+/g, ' ').replace(/[.,](?!\d)/g, ' ').replace(/\s+/g, ' ').trim();
// [expresie pe textul fără diacritice, felul, greutatea]
const MS_REGULI = [
  [/\b(am |a |au )?(scos|scoase|retras\w*|dat jos) (\w+ ){0,6}(de la vanzare|din vitrina|de pe raft)\b/, 'neconform', 6], [/\b(neconform\w*|rebut\w*|stricat\w*|mucegai\w*|expirat\w*|ars[aei]?|cazut\w*|crude?|necop\w*|nu (e|sunt|arata|au) (bun\w*|bine|crescut|copt\w*))\b/, 'neconform', 3], [/\b(scos|scoase|aruncat\w*|rupt[ei]?|turtit\w*)\b/, 'neconform', 2],
  [/\b(mai )?(am nevoie|ne trebui\w*|imi trebui\w*|trebuie|trimite\w*|aduce\w*|scoate\w*|coace\w*|vreau|vrem)\b.*\b(la |in |pentru |de )?vitrina\b/, 'vitrina', 6], [/\bvitrina (e |este |a ramas |arata )?(cam )?(goala|gol|saraca)\b/, 'vitrina', 6],
  [/\b(s a|s au|am|au|a) (terminat|vandut|epuizat)\w*\b/, 'vitrina', 2], [/\b(nu mai (am|avem|e|sunt)|raman\w* fara|ramas fara)\b/, 'vitrina', 2], [/\b(am nevoie|ne trebui\w*|imi trebui\w*|mai trebui\w*|mai trimite\w*|mai aduce\w*|mai avem nevoie|inca)\b/, 'vitrina', 2],
  [/\b(lapte\w*|cafea|zahar|faina|pung[ai]\w*|cutii\w*|servetel\w*|pahar\w*|capac\w*|manusi|detergent\w*|role|hartie|ambalaj\w*|smantana|unt|oua)\b/, 'necesar', 1], [/\b(de cumparat|cumparat\w*|comandat\w*|furnizor\w*|stoc\w*|depozit\w*)\b/, 'necesar', 3],
  [/\b(nu (mai )?(merge|functioneaza|porneste|raceste|incalzeste|se inchide|se aprinde)|defect\w*|stricat\w* (masina|cuptor\w*|frigider\w*|casa|vitrina)|s a (stricat|oprit|blocat)|curge|scurgere|pana de curent|fara (curent|internet|apa))\b/, 'defect', 6], [/\b(espressor\w*|cuptor\w*|frigider\w*|congelator\w*|masina de|casa de marcat|dospitor\w*|steamer\w*|pos ul|imprimanta|aer conditionat)\b/, 'defect', 2],
  [/\b(client\w*|reclamat\w*|reclam|nemultumit\w*|suparat\w*|oaspete\w*)\b/, 'client', 4], [/\b(tort\w*|avans|comanda speciala)\b/, 'client', 1],
  [/\b(intarzii|intarziu|intarziere|nu pot (veni|ajunge)|nu (vin|ajung)|liber\w*|concediu|bolnav\w*|racit\w*|schimb\w* (de |cu )?tur\w*|schimb tura|tura mea|invoi\w*|plec mai devreme)\b/, 'program', 6],
];
const MS_ADRESARE = /\b(spune\w*|zi|zii|anunt\w*|transmite\w*|roaga|intreab\w*|mesaj (pentru|catre)|pentru|catre)\b/;
// Cui i se poate scrie pe funcție, nu pe nume; codurile sunt rolurile din portal.
const MS_ROLURI = [[/^artizan/, 'PP + B'], [/^(sofer|livrator)/, 'LOG'], [/^(gestiun|gestionar|depozit)/, 'GD'], [/^(laborator|productie|coordonator)/, 'DP'], [/^(contabil)/, 'EC'], [/^(responsabil|sef)/, 'RL']];
const MS_NUMERE = { un: 1, o: 1, unu: 1, una: 1, doi: 2, doua: 2, trei: 3, patru: 4, cinci: 5, sase: 6, sapte: 7, opt: 8, noua: 9, zece: 10 };
const MS_GOALE = new Set('am a au ai e este sunt de la din in pe cu si sau un o unu una mai nu ca sa se s imi ne le va vom vor fi fost cel cea cei cele pentru catre va rog te multumesc buna ziua azi maine ieri acum aici acolo asta astea acest aceasta tot toate dar daca cand cum ce cine unde care lui ei lor al ale mea meu nostru foarte doar inca iar fara prea'.split(' '));
const msUrgent = t => /\b(urgent\w*|repede|imediat|acum acum)\b/.test(msNorm(t));
// Rădăcina unui cuvânt: „croissante” și „croissantul” sunt „croissant”; „danezelor” este „daneză”.
const msRad = c => { const s = c.replace(/(urilor|elor|ilor|urile|uri|ului|ele|ul|le|ii|ei|lor|e|i|a|u)$/, ''); return s.length >= 3 ? s : c; };
const msAcelasi = (a, b) => { const x = msRad(a), y = msRad(b); return x === y || (Math.min(x.length, y.length) >= 5 && (x.startsWith(y) || y.startsWith(x))); };
// Produsele: numele cel mai lung care se potrivește întreg. Un nume scris pe jumătate, care se potrivește la mai multe, rămâne cum l-a scris omul.
function msProduse(text, produse) {
  const w = msNorm(text).split(' ').filter(Boolean), P = produse.map(p => ({ p, c: msNorm(p.nume).split(' ').filter(x => x && !['cu', 'de', 'si', 'la', 'din', 'fara'].includes(x)) })).filter(x => x.c.length).sort((a, b) => b.c.length - a.c.length), luat = new Set(), out = [];
  const nr = i => { for (let j = i - 1, pas = 0; j >= 0 && pas < 3; j--, pas++) { if (luat.has(j)) break; const x = w[j]; if (/^\d+([.,]\d+)?$/.test(x)) return { n: Number(x.replace(',', '.')), j }; if (MS_NUMERE[x] && w[j] !== 'o' || (x === 'o' && j === i - 1)) return { n: MS_NUMERE[x], j }; if (!['de', 'buc', 'bucati', 'kg', 'tavi', 'tava'].includes(x)) break; } return null; };
  const pune = (i, idx, linie) => { const q = nr(i); idx.forEach(k => luat.add(k)); if (q) luat.add(q.j); out.push({ poz: i, ...linie, cantitate: q ? q.n : null }); };
  for (let i = 0; i < w.length; i++) {
    if (luat.has(i)) continue;
    const incep = P.filter(x => msAcelasi(x.c[0], w[i])); if (!incep.length || w[i].length < 3) continue;
    const intreg = x => { const idx = [i]; let j = i + 1; for (const c of x.c.slice(1)) { while (j < w.length && j <= i + x.c.length * 2 && !msAcelasi(c, w[j])) { if (/^\d/.test(w[j]) || w[j] === 'si' && !x.c.length) return null; j++; } if (j >= w.length || j > i + x.c.length * 2 || !msAcelasi(c, w[j])) return null; idx.push(j++); } return idx; };
    const g = incep.map(x => ({ x, idx: intreg(x) })).filter(y => y.idx);
    const lung = g.filter(y => y.x.c.length === (g[0] || { x: { c: [] } }).x.c.length);
    if (lung.length === 1 && (lung[0].x.c.length > 1 || incep.length === 1)) pune(i, lung[0].idx, { id: lung[0].x.p.id, nume: lung[0].x.p.nume, unitate: lung[0].x.p.unitate || 'buc' });
    else if (incep.length === 1 && incep[0].c.length > 1 && !g.length && msRad(w[i]).length >= 5) pune(i, [i], { id: incep[0].p.id, nume: incep[0].p.nume, unitate: incep[0].p.unitate || 'buc' });
    else pune(i, [i], { id: null, nume: w[i], unitate: 'buc', variante: incep.map(x => ({ id: x.p.id, nume: x.p.nume, unitate: x.p.unitate || 'buc' })) });
  }
  return out.map(({ poz, ...x }) => x);
}
// Numele, și la dativ: „lui Andrei”, „Mariei”, „Andreei”.
const msNume = (cuv, prenume) => { const p = msNorm(prenume); if (p.length < 3) return false; if (cuv === p) return true; return /a$/.test(p) && [p.slice(0, -1) + 'ei', p.slice(0, -1) + 'ii', p.slice(0, -1) + 'i', p.slice(0, -2) + 'cai'].includes(cuv); };
function msCatre(text, oameni) {
  const t = msNorm(text), w = t.replace(/@/g, ' @').split(/\s+/); let i = w.findIndex(x => /^@./.test(x)), cauta = null;
  if (i >= 0) cauta = [w[i].slice(1)]; else { const m = t.match(MS_ADRESARE); if (!m) { const lui = t.match(/^(?:lui )?([a-z]{3,})\b/); cauta = lui && /^[^.!?\n]{2,30}[,:]/.test(String(text).trim()) ? [lui[1]] : null; } else cauta = t.slice(m.index + m[0].length).trim().split(' ').slice(0, 4); }
  if (!cauta) return { oameni: [], rol: null };
  for (const c of cauta) { const g = oameni.filter(o => String(o.nume).split(/\s+/).some(n => msNume(c, n))); if (g.length) return { oameni: g, rol: null }; }
  for (const c of cauta) { const r = MS_ROLURI.find(([re]) => re.test(c)); if (r) return { oameni: [], rol: r[1] }; }
  return { oameni: [], rol: null };
}
// Cuvintele din care se învață: fără cifre, fără nume de oameni, fără cuvinte de legătură.
const msCuvinte = (text, oameni = []) => [...new Set(msNorm(text).replace(/[^a-z ]/g, ' ').split(' ').filter(c => c.length >= 3 && c.length <= 24 && !MS_GOALE.has(c) && !oameni.some(o => String(o.nume).split(/\s+/).some(n => msNume(c, n)))).map(msRad))].slice(0, 30);
function msCiteste(text, D) {
  const t = msNorm(text), linii = msProduse(text, D.produse || []), cui = msCatre(text, D.oameni || []), scor = Object.fromEntries(Object.keys(MS_FEL).map(k => [k, 0]));
  for (const [re, fel, g] of MS_REGULI) if (re.test(t)) scor[fel] += g;
  if (linii.length) { if (scor.vitrina) scor.vitrina += 2; if (scor.neconform) scor.neconform += 2; } else if (scor.necesar && scor.vitrina && !/\bvitrina\b/.test(t)) { scor.necesar += scor.vitrina + 1; }
  if (cui.oameni.length || cui.rol) scor.om += cui.oameni.length ? 7 : 5;
  // Învățarea: un cuvânt contează după cât de des și cât de curat a însemnat același lucru.
  for (const c of msCuvinte(text, D.oameni)) { const v = (D.invatate || {})[c]; if (!v) continue; const tot = Object.values(v).reduce((s, n) => s + n, 0); for (const [f, n] of Object.entries(v)) if (f in scor && n >= 2) scor[f] += Math.min(4, Math.log2(1 + n) * 1.5) * (n / tot) ** 2; }
  const ord = Object.entries(scor).filter(x => x[0] !== 'altceva').sort((a, b) => b[1] - a[1]), [prim, doi] = ord;
  const sigur = prim[1] >= 3 && prim[1] - doi[1] >= 1.5;
  return { fel: sigur ? prim[0] : null, variante: ord.filter(x => x[1] > 0).slice(0, 3).map(x => x[0]), linii, catre: cui.oameni.length === 1 ? cui.oameni[0].id : null, alege: cui.oameni.length > 1 ? cui.oameni.map(o => o.id) : [], rol: cui.rol, urgent: msUrgent(text) };
}
const msLinie = l => (l.cantitate === null || l.cantitate === undefined ? '' : String(l.cantitate).replace('.', ',') + (l.unitate && l.unitate !== 'buc' ? ' ' + l.unitate : '') + ' × ') + l.nume;
if (typeof module !== 'undefined') module.exports = { MS_FEL, msNorm, msProduse, msCatre, msCuvinte, msCiteste, msLinie };
