// ---------- Batch-ul de croissant: etapele, câmpurile și pașii ----------
// Funcții pure, fără pagină și fără rețea: node tools/banc/test_batch.js. Un câmp = un singur lucru pe ecran.
// Câmpul: [cheie, etichetă, unitate, fel (num | text | select | area | time | check | scor | zi), variante sau exemplu]
const JC = [
  { id: 'reteta', t: 'Rețeta', grupuri: [
    ['Batch-ul', [['name', 'Numele batch-ului', '', 'text', 'T65 + unt 84%'], ['day', 'Data', '', 'zi']]],
    ['Condițiile de lucru', [['tempAmbient', 'Temperatura în laborator', '°C', 'num'], ['umiditateMediu', 'Umiditatea', '%', 'num']]],
    ['Ingredientele détrempe-ului', [['flourType', 'Tipul făinii', '', 'text', 'T65, T55, amestec'], ['flourWeight', 'Făină', 'g', 'num'],
      ['milkWeight', 'Lapte', 'g', 'num'], ['waterWeight', 'Apă', 'g', 'num'], ['eggWeight', 'Ouă', 'g', 'num'],
      ['sugarWeight', 'Zahăr', 'g', 'num'], ['saltWeight', 'Sare', 'g', 'num'],
      ['yeastWeight', 'Drojdie', 'g', 'num'], ['yeastType', 'Tipul drojdiei', '', 'select', ['proaspătă', 'instant', 'uscată activă']],
      ['butterWeight', 'Unt în aluat', 'g', 'num'], ['butterType', 'Tipul untului din aluat', '', 'text', '82% grăsime']]],
    ['Untul de laminare', [['butterTourageWeight', 'Unt de tourage', 'g', 'num'], ['butterTourageType', 'Tipul untului de tourage', '', 'text', 'foi 84%']]],
  ] },
  { id: 'detrempe', t: 'Détrempe', grupuri: [
    ['Frământarea', [['detrempeMethod', 'Metoda', '', 'select', ['spirală', 'planetară', 'manuală', 'autoliză + frământare']],
      ['detrempeMixTime', 'Timp de frământare', 'min', 'num'], ['detrempeTempFinala', 'Temperatura finală a aluatului', '°C', 'num'],
      ['detrempeConsistenta', 'Consistența aluatului', '', 'area', 'neted, elastic, ușor lipicios']]],
    ['Fermentarea la temperatura camerei', [['detrempeFermentareTimpAmb', 'Durata', 'min', 'num'], ['detrempeFermentareTempAmb', 'Temperatura', '°C', 'num']]],
    ['Odihna la frigider', [['detrempeFermentareTimpFrig', 'Durata', 'ore', 'num'], ['detrempeFermentareTempFrig', 'Temperatura', '°C', 'num']]],
  ] },
  { id: 'tourage', t: 'Tourage', grupuri: [
    ['Laminarea', [['tourageMethod', 'Metoda', '', 'select', ['simplu', 'dublu', 'mixt']],
      ['tourageNrTururi', 'Tururile', '', 'select', ['3 simple', '2 simple', '1 dublu + 1 simplu', '2 duble', '2 simple + 1 dublu', 'altfel (scrie la observații)']],
      ['tourageTempUntAmbalare', 'Temperatura untului la închidere', '°C', 'num'], ['tourageGrosimeUnt', 'Grosimea plăcii de unt', 'mm', 'num']]],
    ['Turul 1', [['tourageTur1Timp', 'Ora', '', 'time'], ['tourageTur1TempAluat', 'Temperatura aluatului', '°C', 'num'],
      ['tourageTur1Obs', 'Observații', '', 'area', 'untul s-a fisurat, aluatul trage înapoi'], ['touragePauza1', 'Pauza la frigider după tur', 'min', 'num']]],
    ['Turul 2', [['tourageTur2Timp', 'Ora', '', 'time'], ['tourageTur2TempAluat', 'Temperatura aluatului', '°C', 'num'],
      ['tourageTur2Obs', 'Observații', '', 'area', 'se simte untul prin aluat, straturi vizibile'], ['touragePauza2', 'Pauza la frigider după tur', 'min', 'num']]],
    ['Turul 3', [['tourageTur3Timp', 'Ora', '', 'time'], ['tourageTur3TempAluat', 'Temperatura aluatului', '°C', 'num'],
      ['tourageTur3Obs', 'Observații', '', 'area', 'aluat neted, straturi definite']]],
  ] },
  { id: 'modelare', t: 'Modelarea', grupuri: [
    ['Laminarea finală și tăierea', [['grosimeLaminare', 'Grosimea finală', 'mm', 'num'], ['dimensiuneTriunghi', 'Triunghiul', '', 'text', '10 × 25 cm'],
      ['greutatePerBuc', 'Greutatea pe bucată', 'g', 'num'], ['nrBucati', 'Bucăți obținute', 'buc', 'num']]],
  ] },
  { id: 'dospire', t: 'Dospirea', grupuri: [
    ['Dospitorul', [['dospireTempCam', 'Temperatura', '°C', 'num'], ['dospireUmiditate', 'Umiditatea', '%', 'num'], ['dospireDurata', 'Durata', 'min', 'num'],
      ['dospireAspect', 'Cum arată la final', '', 'area', 'volum dublu, tremură la atingere, straturi vizibile']]],
  ] },
  { id: 'coacere', t: 'Coacerea', grupuri: [
    ['Cuptorul', [['coacereTempCuptor', 'Temperatura', '°C', 'num'], ['coacereDurata', 'Durata', 'min', 'num'],
      ['coacereAbur', 'Abur la început', '', 'check'], ['coacereDurataAbur', 'Durata aburului', 'sec', 'num'],
      ['coacereEggWash', 'Dorura', '', 'select', ['ou + lapte', 'ou întreg', 'gălbenuș + smântână', 'doar gălbenuș', 'fără', 'alta']]]],
  ] },
  { id: 'rezultat', t: 'Rezultatul', grupuri: [
    ['Cum a ieșit', [['score', 'Scorul batch-ului', '', 'scor'], ['rezultatCuloare', 'Culoarea', '', 'select', ['prea deschisă', 'aurie deschisă', 'aurie, corectă', 'aurie închisă', 'prea închisă']],
      ['rezultatVolum', 'Volumul', '', 'select', ['subdezvoltat', 'acceptabil', 'bun', 'excelent', 'excesiv']],
      ['rezultatStraturi', 'Straturile', '', 'select', ['inexistente', 'puțin vizibile', 'vizibile', 'bine definite', 'excepționale']],
      ['rezultatTextura', 'Interiorul (fagurele)', '', 'select', ['dens, neaerisit', 'parțial aerisit', 'aerisit uniform', 'fagure corect', 'goluri mari']],
      ['rezultatGust', 'Gustul', '', 'area', 'echilibru dulce-sărat, gust de unt, aromă de fermentare']]],
  ] },
  { id: 'note', t: 'Concluzii', grupuri: [
    ['Ce reții din batch', [['notes', 'Note generale', '', 'area', ''],
      ['probleme', 'Ce nu a mers', '', 'area', 'untul a ieșit prin aluat la turul 2, dospire insuficientă'],
      ['imbunatatiri', 'Ce schimbi data viitoare', '', 'area', 'aluatul cu 2 °C mai rece, pauza dintre tururi mai lungă']]],
  ] },
];
// Ce apare numai dacă alt răspuns o cere, ce poate fi „Nu pun” și ce se socotește pe loc, cât scrii greutatea.
const jcTururi = v => /^(2 simple|1 dublu \+ 1 simplu|2 duble)$/.test(v.tourageNrTururi || '') ? 2 : 3;
const JC_DACA = { yeastType: v => jcNr(v.yeastWeight) > 0 || !jcGol(v.yeastType) && jcGol(v.yeastWeight), butterType: v => jcNr(v.butterWeight) > 0 || !jcGol(v.butterType) && jcGol(v.butterWeight), coacereDurataAbur: v => v.coacereAbur === 'da' };
const JC_ZERO = ['milkWeight', 'waterWeight', 'eggWeight', 'sugarWeight', 'saltWeight', 'yeastWeight', 'butterWeight'];
const JC_VIU = { milkWeight: 'Hidratare', waterWeight: 'Hidratare', eggWeight: 'Hidratare', sugarWeight: 'Zahăr', saltWeight: 'Sare', yeastWeight: 'Drojdie', butterTourageWeight: 'Unt de tourage / făină' };
const jcGol = x => x === undefined || x === null || x === '';
const jcNr = v => { const x = parseFloat(String(v ?? '').replace(',', '.')); return Number.isFinite(x) ? x : 0; };
const jcProc = x => (Math.round(x * 10) / 10).toLocaleString('ro-RO') + '%';
// Rapoartele de brutar ale rețetei: hidratarea, untul de laminare față de făină și de détrempe. Ce se adună dintr-o greutate nescrisă nu se arată: lipsa nu este zero.
function jcRapoarte(d) {
  const f = jcNr(d.flourWeight), stiu = (...L) => L.every(k => !jcGol(d[k])); if (!f) return [];
  const lichid = jcNr(d.milkWeight) + jcNr(d.waterWeight) + jcNr(d.eggWeight);
  const detrempe = f + lichid + jcNr(d.sugarWeight) + jcNr(d.saltWeight) + jcNr(d.yeastWeight) + jcNr(d.butterWeight);
  const t = jcNr(d.butterTourageWeight), out = [];
  if (lichid && stiu('milkWeight', 'waterWeight', 'eggWeight')) out.push(['Hidratare (lichide / făină)', jcProc(lichid / f * 100)]);
  if (jcNr(d.sugarWeight)) out.push(['Zahăr', jcProc(jcNr(d.sugarWeight) / f * 100)]);
  if (jcNr(d.saltWeight)) out.push(['Sare', jcProc(jcNr(d.saltWeight) / f * 100)]);
  if (jcNr(d.yeastWeight)) out.push(['Drojdie', jcProc(jcNr(d.yeastWeight) / f * 100)]);
  if (t) out.push(['Unt de tourage / făină', jcProc(t / f * 100)]);
  if (!stiu(...JC_ZERO)) return out; if (t) out.push(['Unt de tourage / détrempe', jcProc(t / detrempe * 100)]);
  out.push(['Détrempe total', Math.round(detrempe).toLocaleString('ro-RO') + ' g']);
  if (t) out.push(['Aluat laminat total', Math.round(detrempe + t).toLocaleString('ro-RO') + ' g']);
  return out;
}

const JC_TOATE = JC.flatMap(e => e.grupuri.flatMap(([grup, L]) => L.map(([k, et, unit, fel, x]) => ({ k, et, unit, fel, x, grup, etapa: e.id }))));
const jcCamp = k => JC_TOATE.find(c => c.k === k), jcAre = (v, n, k) => (v[n] || []).includes(k);
const jcSeVede = (c, v) => JC_DACA[c.k] ? JC_DACA[c.k](v) : /^tourageTur3/.test(c.k) ? jcTururi(v) >= 3 || !jcGol(v[c.k]) : true;
const jcVede = (etapa, v) => JC_TOATE.filter(c => c.etapa === etapa && jcSeVede(c, v));
const jcLipseste = (c, v) => jcGol(v[c.k]) && !jcAre(v, 'sarite', c.k), jcDeScris = (etapa, v) => jcVede(etapa, v).filter(c => jcLipseste(c, v)).map(c => c.k);
// Pașii unei reluări: ce e scris la început rămâne cu „Înapoi”, apoi numai ce lipsește. Lista se hotărăște la deschidere, ca pasul să nu dispară cât scrii.
function jcPasi(etapa, v0, v) {
  const gol = jcDeScris(etapa, v0), A = jcVede(etapa, v0).map(c => c.k), inainte = A.slice(0, A.indexOf(gol[0])), vechi = new Set(A);
  return jcVede(etapa, v).map(c => c.k).filter(k => gol.includes(k) || inainte.includes(k) || !vechi.has(k));
}
// O corectură: numai câmpul ales și ce apare din cauza lui.
const jcPasiUnul = (k, v0, v) => { const e = jcCamp(k).etapa, era = new Set(jcVede(e, v0).map(c => c.k)); return [k, ...jcVede(e, v).map(c => c.k).filter(x => x !== k && !era.has(x) && jcLipseste(jcCamp(x), v0))]; };
const jcStare = (etapa, v) => { const V = jcVede(etapa, v), scris = V.filter(c => !jcLipseste(c, v)).length - (etapa === 'reteta' ? 1 : 0); return !jcDeScris(etapa, v).length ? 'gata' : scris > 0 ? 'inceputa' : 'nou'; };
const jcUrmeaza = v => (JC.find(e => jcDeScris(e.id, v).length) || {}).id || null;
// 1.000 înseamnă o mie, 7,5 și 7.5 înseamnă șapte și jumătate. Gol = null, greșit = NaN. Numai temperatura poate fi sub zero.
function jcNumar(t, minus) {
  let s = String(jcGol(t) ? '' : t).trim().replace(/\s/g, '').replace('−', '-'); if (!s) return null; if (/^\d{1,3}(\.\d{3})+(,\d+)?$/.test(s)) s = s.replace(/\./g, '');
  s = s.replace(',', '.'); return (minus ? /^-?\d+(\.\d+)?$/ : /^\d+(\.\d+)?$/).test(s) ? +s : NaN;
}
const jcGresit = (c, x) => { if (c.fel !== 'num') return ''; const n = jcNumar(x, c.unit === '°C'); return Number.isNaN(n) ? `Scrie un număr${c.unit ? ', în ' + c.unit : ''}.` : c.unit === '%' && n > 100 ? 'Umiditatea este cel mult 100%.' : ''; };
const JC_CERE = { num: 'Scrie valoarea', text: 'Scrie răspunsul', area: 'Scrie răspunsul', select: 'Alege un răspuns', check: 'Alege un răspuns', scor: 'Alege scorul', time: 'Scrie ora' };
const jcSar = c => c.k === 'name' ? 'Fără nume' : c.etapa === 'note' ? 'Nimic de scris' : 'Nu știu acum';
const jcLipsa = (k, v) => { const c = jcCamp(k); return k === 'day' ? jcGol(v.day) ? 'Alege data.' : '' : jcLipseste(c, v) ? `${JC_CERE[c.fel]} sau apasă „${jcSar(c)}”.` : jcGresit(c, v[k]); };
const jcArata = (c, v) => { const x = v[c.k]; if (jcGol(x)) return jcAre(v, 'sarite', c.k) ? c.etapa === 'note' ? 'nimic' : c.k === 'name' ? 'fără nume' : 'nu știu' : jcGol((v.copiate || {})[c.k]) ? '' : jcArata(c, { [c.k]: v.copiate[c.k] }) + ', de confirmat'; return c.fel === 'check' ? (x === 'da' ? 'da' : 'nu') : c.fel === 'scor' ? x + ' din 10' : c.fel === 'num' ? String(x).replace('.', ',') + (c.unit === '%' ? '%' : ' ' + c.unit) : String(x); };
const jcViu = (k, v) => { const r = JC_VIU[k] && !jcGol(v[k]) && !jcGresit(jcCamp(k), v[k]) && jcRapoarte(jcIes(v)).find(x => x[0].startsWith(JC_VIU[k])); return r ? `${r[0]}: ${r[1]}` : ''; };
// Din rândul bazei în foaie și înapoi. Un număr pe jumătate scris nu pleacă: rămâne cel dinainte.
const jcIntra = b => { const v = { ...b.data, name: b.name || '', day: b.day, score: b.score ? String(b.score) : '' }; if (typeof v.coacereAbur === 'boolean') v.coacereAbur = v.coacereAbur ? 'da' : 'nu'; return v; };
function jcIes(v) {
  const o = {}; for (const c of JC_TOATE) { const x = v[c.k]; if (c.fel === 'num') { const n = jcNumar(x, c.unit === '°C'); if (!Number.isNaN(n)) o[c.k] = n === null ? '' : String(n); } else if (c.fel === 'check') { if (!jcGol(x)) o[c.k] = x === 'da'; } else o[c.k] = c.fel === 'scor' ? jcGol(x) ? null : +x : typeof x === 'string' ? x.trim() : jcGol(x) ? '' : x; }
  o.sarite = (v.sarite || []).filter(k => jcGol(v[k])); o.copiate = Object.fromEntries(Object.entries(v.copiate || {}).filter(([k]) => jcLipseste(jcCamp(k), v))); return o;
}
// Ce s-a schimbat față de ultima dată; numai atât pleacă, ca doi oameni pe același batch să nu se șteargă unul pe altul.
const jcSchimbat = (inainte, acum) => Object.fromEntries(Object.entries(acum).filter(([k, x]) => JSON.stringify(x) !== JSON.stringify(inainte[k]) && !(jcGol(x) && jcGol(inainte[k])) && !(x && typeof x === 'object' && !Object.keys(x).length && !inainte[k])));
function jcRand(b, camp) { const { name, day, score, ...d } = camp, data = { ...b.data, ...d }; for (const k of Object.keys(data)) if (jcGol(data[k]) || typeof data[k] === 'object' && !Object.keys(data[k]).length) delete data[k]; return { day: day || b.day, name: name === undefined ? b.name || '' : name, score: score === undefined ? b.score || null : score, data }; }
// Un batch pornit de la altul: rețeta se păstrează; temperaturile și timpii se propun și se confirmă pe rând, pentru că sunt ale zilei. Observațiile și rezultatul nu trec.
function jcDin(vechi, zi) {
  const v = { name: '', day: zi, score: '', copiate: {} }, d = jcIntra({ data: vechi || {} });
  for (const c of JC_TOATE) if (!jcGol(d[c.k]) && !['name', 'day', 'score'].includes(c.k) && !['rezultat', 'note'].includes(c.etapa) && !['area', 'time'].includes(c.fel)) { if (c.etapa === 'reteta' && !/^(tempAmbient|umiditateMediu)$/.test(c.k)) v[c.k] = d[c.k]; else v.copiate[c.k] = d[c.k]; }
  return v;
}
if (typeof module !== 'undefined') module.exports = { JC, JC_TOATE, jcCamp, jcVede, jcDeScris, jcPasi, jcPasiUnul, jcStare, jcUrmeaza, jcNumar, jcLipsa, jcArata, jcViu, jcIntra, jcIes, jcSchimbat, jcRand, jcDin, jcRapoarte };
