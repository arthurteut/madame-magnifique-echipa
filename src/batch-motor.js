// ---------- Batch-ul de croissant: etapele, câmpurile și pașii ----------
// Funcții pure, fără pagină și fără rețea: node tools/banc/test_batch.js. Un câmp = un singur lucru pe ecran.
// Câmpul: [cheie, etichetă, unitate, fel (num | text | select | area | time | check | scor | zi | fisa | lista | bife), variante sau exemplu]
const JC = [
  { id: 'reteta', t: 'Rețeta', grupuri: [
    ['Batch-ul', [['fisa', 'Ce batch faci', '', 'fisa'], ['name', 'Numele batch-ului', '', 'text', 'T65 + unt 84%'], ['day', 'Data', '', 'zi']]],
    ['Condițiile de lucru', [['tempAmbient', 'Temperatura în laborator', '°C', 'num'], ['umiditateMediu', 'Umiditatea', '%', 'num']]],
    ['Ingredientele détrempe-ului', [['cantitati', 'Cantitățile din fișă', '', 'lista'], ['schimbate', 'Ce ai schimbat', '', 'bife'], ['flourType', 'Tipul făinii', '', 'text', 'T65, T55, amestec'], ['flourWeight', 'Făină', 'g', 'num'],
      ['milkWeight', 'Lapte', 'g', 'num'], ['waterWeight', 'Apă', 'g', 'num'], ['eggWeight', 'Ouă', 'g', 'num'], ['levainWeight', 'Maia', 'g', 'num'], ['maiaHranita', 'Acum câte ore a fost hrănită maiaua', 'ore', 'num'], ['pateWeight', 'Pâte fermentée', 'g', 'num'],
      ['sugarWeight', 'Zahăr', 'g', 'num'], ['saltWeight', 'Sare', 'g', 'num'],
      ['yeastWeight', 'Drojdie', 'g', 'num'], ['yeastType', 'Tipul drojdiei', '', 'select', ['proaspătă', 'instant', 'uscată activă']],
      ['butterWeight', 'Unt în aluat', 'g', 'num'], ['butterType', 'Tipul untului din aluat', '', 'text', '82% grăsime']]],
    ['Untul de laminare', [['butterTourageWeight', 'Unt de tourage', 'g', 'num'], ['butterTourageType', 'Tipul untului de tourage', '', 'text', 'foi 84%']]],
  ] },
  { id: 'detrempe', t: 'Détrempe', grupuri: [
    ['Frământarea', [['detrempeMethod', 'Metoda', '', 'select', ['spirală', 'planetară', 'manuală', 'autoliză + frământare']],
      ['detrempeMixTime', 'Timp de frământare', 'min', 'num'], ['detrempeV1', 'Viteza 1', 'min', 'num'], ['detrempeV2', 'Viteza 2', 'min', 'num'], ['detrempeTempFinala', 'Temperatura finală a aluatului', '°C', 'num'],
      ['testFoita', 'Testul foiță a ieșit', '', 'check'], ['detrempeConsistenta', 'Consistența aluatului', '', 'area', 'neted, elastic, ușor lipicios']]],
    ['Fermentarea la temperatura camerei', [['detrempeFermentareTimpAmb', 'Durata', 'min', 'num'], ['detrempeFermentareTempAmb', 'Temperatura', '°C', 'num']]],
    ['Blast chiller', [['blast', 'Aluatul a stat în blast chiller', '', 'check'], ['blastTimp', 'Durata', 'ore', 'num'], ['blastTemp', 'Temperatura', '°C', 'num']]],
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
      ['greutatePerBuc', 'Greutatea pe bucată', 'g', 'num'], ['nrBucati', 'Bucăți obținute', 'buc', 'num'], ['rebutFormare', 'Rebut la formare', 'g', 'num'], ['rebutMotiv', 'De ce', '', 'text', 'margini tăiate, aluat rupt']]],
    ['Congelatorul', [['congelat', 'Croissantele merg la congelator', '', 'check'], ['congelatZi', 'Puse la congelator', '', 'zi'], ['congelatOra', 'Ora intrării în congelator', '', 'time']]],
  ] },
  { id: 'dospire', t: 'Dospirea', grupuri: [
    ['Decongelarea', [['scosZi', 'Scoase din congelator', '', 'zi'], ['decongelareTimp', 'Durata la frigider', 'ore', 'num']]],
    ['Dospitorul', [['dospireTempCam', 'Temperatura', '°C', 'num'], ['dospireUmiditate', 'Umiditatea', '%', 'num'], ['dospireDurata', 'Durata', 'min', 'num'],
      ['dospireAspect', 'Cum arată la final', '', 'area', 'volum dublu, tremură la atingere, straturi vizibile']]],
  ] },
  { id: 'coacere', t: 'Coacerea', grupuri: [
    ['Cuptorul', [['coacereTempCuptor', 'Temperatura', '°C', 'num'], ['coacereDurata', 'Durata', 'min', 'num'],
      ['coacereAbur', 'Abur la început', '', 'check'], ['coacereDurataAbur', 'Durata aburului', 'sec', 'num'],
      ['coacereEggWash', 'Dorura', '', 'select', ['ou + lapte', 'ou întreg', 'gălbenuș + smântână', 'doar gălbenuș', 'fără', 'alta']]]],
    ['Scoaterea din cuptor', [['pozaCuptor', 'Poza tăvii', '', 'poza']]],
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
const JC_DACA = { yeastType: v => jcNr(v.yeastWeight) > 0 || !jcGol(v.yeastType) && jcGol(v.yeastWeight), butterType: v => jcNr(v.butterWeight) > 0 || !jcGol(v.butterType) && jcGol(v.butterWeight), coacereDurataAbur: v => v.coacereAbur === 'da',
  maiaHranita: v => jcNr(v.levainWeight) > 0, detrempeMixTime: v => v.detrempeMethod === 'manuală' || !jcGol(v.detrempeMixTime), detrempeV1: v => v.detrempeMethod !== 'manuală', detrempeV2: v => v.detrempeMethod !== 'manuală', testFoita: v => !!jcFisa(v), blastTimp: v => v.blast === 'da', blastTemp: v => v.blast === 'da', congelatZi: v => v.congelat === 'da', congelatOra: v => v.congelat === 'da', rebutMotiv: v => jcNr(v.rebutFormare) > 0, scosZi: v => v.congelat === 'da', decongelareTimp: v => v.congelat === 'da',
  fisa: v => !jcGol(v.fisa) || jcGol(v.flourWeight) && jcFiseleDeAles().length > 0, cantitati: v => !!jcFisa(v), schimbate: v => !!jcFisa(v) && v.cantitati === 'nu' };
const JC_ZERO = ['milkWeight', 'waterWeight', 'eggWeight', 'levainWeight', 'pateWeight', 'sugarWeight', 'saltWeight', 'yeastWeight', 'butterWeight'];
const JC_VIU = { milkWeight: 'Hidratare', waterWeight: 'Hidratare', eggWeight: 'Hidratare', sugarWeight: 'Zahăr', saltWeight: 'Sare', yeastWeight: 'Drojdie', butterTourageWeight: 'Unt de tourage / făină' };
const jcGol = x => x === undefined || x === null || x === '';
const jcNr = v => { const x = parseFloat(String(v ?? '').replace(',', '.')); return Number.isFinite(x) ? x : 0; };
const jcProc = x => (Math.round(x * 10) / 10).toLocaleString('ro-RO') + '%';
// Rapoartele de brutar ale rețetei: hidratarea, untul de laminare față de făină și de détrempe. Ce se adună dintr-o greutate nescrisă nu se arată: lipsa nu este zero.
function jcRapoarte(d) {
  const f = jcNr(d.flourWeight), fisa = jcFisa(d), stiu = (...L) => L.every(k => !jcGol(d[k]) || fisa && !(k in fisa.cantitati)); if (!f) return [];
  const lichid = jcNr(d.milkWeight) + jcNr(d.waterWeight) + jcNr(d.eggWeight);
  const detrempe = f + lichid + jcNr(d.sugarWeight) + jcNr(d.saltWeight) + jcNr(d.yeastWeight) + jcNr(d.butterWeight) + jcNr(d.levainWeight) + jcNr(d.pateWeight);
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

// ----- Fișa de lucru (tabela croissant_fise, migrarea 0105): cantități, repere și limite. Stă numai în bază; fără ea, batch-ul se scrie liber. -----
// O fișă: { id, nume, activa, termene: { cheie: zile, din prod_semi }, data: { marimi: [{ id, nume, cantitati: { cheie: valoare }, repere }], temperaturi: { cheie: text }, repere: { cheie: { t, min, max, semi } }, dinFisa: { cheie: valoare }, fara: [chei], cum: { grupa: text } } }. În batch rămâne „id:mărime”.
let JC_FISE = []; const jcPuneFise = L => { JC_FISE = L || []; }, jcFiseleDeAles = () => JC_FISE.filter(f => f.activa).flatMap(f => f.data.marimi.map(m => [f.id + ':' + m.id, m.nume]));
function jcFisa(v) { const [id, m] = String(v.fisa || '').split(':'), f = m && JC_FISE.find(x => x.id === id), x = f && f.data.marimi.find(y => y.id === m); return x ? { ...f.data, termene: f.termene || {}, nume: x.nume, cantitati: x.cantitati, repere: { ...f.data.repere, ...x.repere } } : null; }
const jcDinFisa = (v, k) => { const f = jcFisa(v); return f ? (f.dinFisa || {})[k] : undefined; };
const jcReper = (k, v) => { const f = jcFisa(v), r = f && (f.repere || {})[k]; return !r ? null : r.semi ? { ...r, zile: f.termene[k] || null, t: f.termene[k] ? `cel mult ${f.termene[k]} zile la congelator.` : 'termenul este de stabilit.' } : r; };
// Ce e în afara fișei se spune, nu se blochează: se scrie ce s-a măsurat.
function jcPeste(k, v) {
  const r = jcReper(k, v), c = jcCamp(k); if (!r || jcGol(v[k])) return ''; if (r.semi) { if (!r.zile || jcGol(v.congelatZi)) return ''; const z = (Date.parse(v[k]) - Date.parse(v.congelatZi)) / 864e5; return z > r.zile ? `${z} zile la congelator; fișa spune cel mult ${r.zile}.` : ''; }
  const n = jcNumar(v[k], c.unit === '°C'); if (n === null || Number.isNaN(n)) return ''; const u = c.unit === '°C' ? '°C' : ' ' + c.unit, s = x => String(x).replace('.', ',') + u; return r.max !== undefined && n > r.max ? `Peste fișă: cel mult ${s(r.max)}.` : r.min !== undefined && n < r.min ? `Sub fișă: cel puțin ${s(r.min)}.` : '';
}
// După Done la mărime, la „Exact ca în fișă” sau la ce s-a schimbat: cantitățile din fișă intră singure, cele schimbate se întreabă.
function jcAplica(k, v) {
  const f = jcFisa(v); if (!['fisa', 'cantitati', 'schimbate'].includes(k)) return;
  if (k === 'fisa') { if (v.fisa_pusa === v.fisa) return; if (v.fisa_pusa && v.fisa_pusa !== 'alta') for (const c of JC_TOATE) if (c.etapa === 'reteta' && !['fisa', 'name', 'day', 'tempAmbient', 'umiditateMediu', 'maiaHranita'].includes(c.k)) v[c.k] = ''; v.fisa_pusa = v.fisa; if (f && (jcGol(v.name) || /^Batch [SML]$/.test(v.name))) v.name = 'Batch ' + v.fisa.split(':')[1]; return; }
  if (!f || jcGol(v.cantitati) || v.cantitati === 'nu' && !(v.schimbate || []).length) return; const S = v.cantitati === 'nu' ? v.schimbate : []; if (v.cantitati === 'da') v.schimbate = [];
  for (const [q, x] of Object.entries(f.cantitati)) if (!S.includes(q)) v[q] = String(x); else if (String(v[q]) === String(x)) v[q] = '';
}

const JC_TOATE = JC.flatMap(e => e.grupuri.flatMap(([grup, L]) => L.map(([k, et, unit, fel, x]) => ({ k, et, unit, fel, x, grup, etapa: e.id }))));
const jcCamp = k => JC_TOATE.find(c => c.k === k), jcAre = (v, n, k) => (v[n] || []).includes(k);
const jcIngredient = c => ['Ingredientele détrempe-ului', 'Untul de laminare'].includes(c.grup) && !['cantitati', 'schimbate', 'maiaHranita'].includes(c.k);      // cu fișă, rețeta vine numai din ea
const jcSeVede = (c, v) => { const f = jcFisa(v); return f && ((f.fara || []).includes(c.k) && jcGol(v[c.k]) || jcIngredient(c) && jcGol(v[c.k]) && !(v.cantitati === 'nu' && jcAre(v, 'schimbate', c.k))) ? false : jcSeCere(c, v); };
const jcSeCere = (c, v) => JC_DACA[c.k] ? JC_DACA[c.k](v) : /^tourageTur3/.test(c.k) ? jcTururi(v) >= 3 || !jcGol(v[c.k]) : true;
const jcVede = (etapa, v) => JC_TOATE.filter(c => c.etapa === etapa && jcSeVede(c, v));
const jcLipseste = (c, v) => (jcGol(v[c.k]) || Array.isArray(v[c.k]) && !v[c.k].length) && !jcAre(v, 'sarite', c.k), jcDeScris = (etapa, v) => jcVede(etapa, v).filter(c => jcLipseste(c, v)).map(c => c.k);
// Pașii unei reluări: ce e scris la început rămâne cu „Înapoi”, apoi numai ce lipsește. Lista se hotărăște la deschidere, ca pasul să nu dispară cât scrii.
function jcPasi(etapa, v0, v) {
  const gol = jcDeScris(etapa, v0), A = jcVede(etapa, v0).map(c => c.k), inainte = A.slice(0, A.indexOf(gol[0])), vechi = new Set(A);
  const f = jcFisa(v), dinFisa = k => f && (k === 'name' || jcIngredient(jcCamp(k)) && !jcAre(v, 'schimbate', k));      // ce vine din fișă nu se întreabă
  return jcVede(etapa, v).map(c => c.k).filter(k => inainte.includes(k) || !dinFisa(k) && (gol.includes(k) || !vechi.has(k)));
}
// O corectură: numai câmpul ales și ce apare din cauza lui.
const jcPasiUnul = (k, v0, v) => { const e = jcCamp(k).etapa, era = new Set(jcVede(e, v0).map(c => c.k)); const f = jcFisa(v), dinFisa = x => f && jcIngredient(jcCamp(x)) && !jcAre(v, 'schimbate', x); return [k, ...jcVede(e, v).map(c => c.k).filter(x => x !== k && !dinFisa(x) && (k === 'cantitati' && jcAre(v, 'schimbate', x) || !era.has(x) && jcLipseste(jcCamp(x), v0)))]; };
const jcStare = (etapa, v) => { const V = jcVede(etapa, v), scris = V.filter(c => !jcLipseste(c, v)).length - (etapa === 'reteta' ? 1 : 0); return !jcDeScris(etapa, v).length ? 'gata' : scris > 0 ? 'inceputa' : 'nou'; };
const jcUrmeaza = v => (JC.find(e => jcDeScris(e.id, v).length) || {}).id || null;
// 1.000 înseamnă o mie, 7,5 și 7.5 înseamnă șapte și jumătate. Gol = null, greșit = NaN. Numai temperatura poate fi sub zero.
function jcNumar(t, minus) {
  let s = String(jcGol(t) ? '' : t).trim().replace(/\s/g, '').replace('−', '-'); if (!s) return null; if (/^\d{1,3}(\.\d{3})+(,\d+)?$/.test(s)) s = s.replace(/\./g, '');
  s = s.replace(',', '.'); return (minus ? /^-?\d+(\.\d+)?$/ : /^\d+(\.\d+)?$/).test(s) ? +s : NaN;
}
const jcGresit = (c, x) => { if (c.fel !== 'num') return ''; const n = jcNumar(x, c.unit === '°C'); return Number.isNaN(n) ? `Scrie un număr${c.unit ? ', în ' + c.unit : ''}.` : c.unit === '%' && n > 100 ? 'Umiditatea este cel mult 100%.' : ''; };
const JC_CERE = { num: 'Scrie valoarea', text: 'Scrie răspunsul', area: 'Scrie răspunsul', select: 'Alege un răspuns', check: 'Alege un răspuns', scor: 'Alege scorul', time: 'Scrie ora', zi: 'Alege data', poza: 'Fă poza' };
const jcSar = c => c.k === 'name' ? 'Fără nume' : c.fel === 'poza' ? 'Nu am poza' : c.etapa === 'note' ? 'Nimic de scris' : 'Nu știu acum';
const jcLipsa = (k, v) => { const c = jcCamp(k); return ['fisa', 'cantitati', 'schimbate'].includes(k) ? !jcLipseste(c, v) ? '' : { fisa: 'Alege batch-ul.', cantitati: 'Alege un răspuns.', schimbate: 'Alege ce ai schimbat.' }[k] : k === 'day' ? jcGol(v.day) ? 'Alege data.' : '' : jcLipseste(c, v) ? `${JC_CERE[c.fel]} sau apasă „${jcSar(c)}”.` : jcGresit(c, v[k]); };
const jcArata = (c, v) => { const x = v[c.k]; if (jcGol(x)) return jcAre(v, 'sarite', c.k) ? c.etapa === 'note' ? 'nimic' : c.k === 'name' ? 'fără nume' : c.fel === 'poza' ? 'nu am poza' : 'nu știu' : jcGol((v.copiate || {})[c.k]) ? '' : jcArata(c, { [c.k]: v.copiate[c.k] }) + ', de confirmat'; return c.fel === 'poza' ? 'făcută' : c.fel === 'fisa' ? x === 'alta' ? 'altă rețetă' : (jcFisa(v) || { nume: 'după fișă' }).nume : c.fel === 'lista' ? x === 'da' ? 'exact ca în fișă' : 'cu schimbări' : c.fel === 'bife' ? x.map(k => jcCamp(k).et.toLowerCase()).join(', ') : c.fel === 'zi' ? x.slice(8, 10) + '.' + x.slice(5, 7) : c.fel === 'check' ? (x === 'da' ? 'da' : 'nu') : c.fel === 'scor' ? x + ' din 10' : c.fel === 'num' ? (c.unit === 'g' ? jcNr(x).toLocaleString('ro-RO') : String(x).replace('.', ',')) + (c.unit === '%' ? '%' : ' ' + c.unit) : String(x); };
const jcViu = (k, v) => { const r = JC_VIU[k] && !jcGol(v[k]) && !jcGresit(jcCamp(k), v[k]) && jcRapoarte(jcIes(v)).find(x => x[0].startsWith(JC_VIU[k])); return r ? `${r[0]}: ${r[1]}` : ''; };
// Din rândul bazei în foaie și înapoi. Un număr pe jumătate scris nu pleacă: rămâne cel dinainte.
const jcIntra = b => { const v = { ...b.data, name: b.name || '', day: b.day, score: b.score ? String(b.score) : '' }; for (const c of JC_TOATE) if (c.fel === 'check' && typeof v[c.k] === 'boolean') v[c.k] = v[c.k] ? 'da' : 'nu'; return v; };
function jcIes(v) {
  const o = {}; for (const c of JC_TOATE) { const x = v[c.k]; if (c.fel === 'num') { const n = jcNumar(x, c.unit === '°C'); if (!Number.isNaN(n)) o[c.k] = n === null ? '' : String(n); } else if (c.fel === 'check') { if (!jcGol(x)) o[c.k] = x === 'da'; } else o[c.k] = c.fel === 'scor' ? jcGol(x) ? null : +x : typeof x === 'string' ? x.trim() : jcGol(x) ? '' : x; }
  o.fisa_pusa = v.fisa_pusa || ''; o.sarite = (v.sarite || []).filter(k => jcGol(v[k])); o.copiate = Object.fromEntries(Object.entries(v.copiate || {}).filter(([k]) => jcLipseste(jcCamp(k), v))); return o;
}
// Ce s-a schimbat față de ultima dată; numai atât pleacă, ca doi oameni pe același batch să nu se șteargă unul pe altul.
const jcSchimbat = (inainte, acum) => Object.fromEntries(Object.entries(acum).filter(([k, x]) => JSON.stringify(x) !== JSON.stringify(inainte[k]) && !(jcGol(x) && jcGol(inainte[k])) && !(x && typeof x === 'object' && !Object.keys(x).length && !inainte[k])));
function jcRand(b, camp) { const { name, day, score, ...d } = camp, data = { ...b.data, ...d }; for (const k of Object.keys(data)) if (jcGol(data[k]) || typeof data[k] === 'object' && !Object.keys(data[k]).length) delete data[k]; return { day: day || b.day, name: name === undefined ? b.name || '' : name, score: score === undefined ? b.score || null : score, data }; }
// Un batch pornit de la altul: rețeta se păstrează; temperaturile și timpii se propun și se confirmă pe rând, pentru că sunt ale zilei. Observațiile și rezultatul nu trec.
function jcDin(vechi, zi) {
  const v = { name: '', day: zi, score: '', copiate: {} }, d = jcIntra({ data: vechi || {} });
  for (const c of JC_TOATE) if (!jcGol(d[c.k]) && !['name', 'day', 'score'].includes(c.k) && !['rezultat', 'note'].includes(c.etapa) && !['area', 'time', 'zi', 'poza'].includes(c.fel) && !['maiaHranita', 'nrBucati', 'rebutFormare', 'rebutMotiv', 'congelat'].includes(c.k)) { if (c.etapa === 'reteta' && !/^(tempAmbient|umiditateMediu)$/.test(c.k)) v[c.k] = d[c.k]; else v.copiate[c.k] = d[c.k]; }
  if (v.fisa) v.fisa_pusa = v.fisa; return v;
}
if (typeof module !== 'undefined') module.exports = { JC, JC_TOATE, jcCamp, jcVede, jcDeScris, jcPasi, jcPasiUnul, jcStare, jcUrmeaza, jcNumar, jcLipsa, jcArata, jcViu, jcIntra, jcIes, jcSchimbat, jcRand, jcDin, jcRapoarte, jcPuneFise, jcAplica, jcPeste, jcReper, jcFisa };
