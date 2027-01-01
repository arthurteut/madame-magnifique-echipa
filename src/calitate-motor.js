// ---------- Controlul calității în laborator: pasul următor și cuvintele (funcții pure: node tools/banc/test_calitate.js) ----------
// Ce se verifică, limitele și starea zilei vin din bază (0106). null = de stabilit, niciodată 0 și niciodată „în regulă”.
const qcNr = n => String(Math.round(+n * 100) / 100).replace('.', ',').replace('-', '−'), qcGrade = n => qcNr(n) + ' °C', qcOra = t => String(t || '').slice(0, 5);
const qcAreLim = l => !!l && ((l.min !== null && l.min !== undefined) || (l.max !== null && l.max !== undefined));
const qcLim = (l, um) => { if (!qcAreLim(l)) return 'limita este de stabilit'; const a = l.min, b = l.max, x = v => v !== null && v !== undefined; return x(a) && x(b) ? `între ${qcNr(a)} și ${qcNr(b)} ${um}` : x(b) ? `cel mult ${qcNr(b)} ${um}` : `cel puțin ${qcNr(a)} ${um}`; };
// Un rând pentru fiecare lucru de făcut: frigiderele se despart, câte unul. Fără listă de frigidere, punctul rămâne și cere șeful secției.
function qcRanduri(d) {
  const R = [];
  for (const p of d.puncte) {
    const r = (x, s) => R.push({ cheie: p.id + (x.aparat ? ':' + x.aparat : ''), p, titlu: p.titlu, fel: p.fel, lim: (d.limite || {})[p.cod] || null, scrise: s, gata: s.length > 0, rau: s.some(v => v.rau), ...x });
    if (p.fel !== 'aparate') r({}, p.scrise); else if (!d.aparate.length) r({ blocat: true }, []); else for (const a of d.aparate) r({ aparat: a.id, titlu: a.nume, lim: a.limita }, p.scrise.filter(v => v.aparat === a.id));
  }
  return R;
}
// Întâi pasul critic cu ora cea mai apropiată, apoi ordinea listei.
const qcUrm = R => R.filter(r => !r.gata && !r.blocat).sort((a, b) => (b.p.critic && b.p.pana_la ? 1 : 0) - (a.p.critic && a.p.pana_la ? 1 : 0) || (a.p.critic && b.p.critic ? String(a.p.pana_la).localeCompare(String(b.p.pana_la)) : 0))[0] || null;
const qcValoare = v => [v.produs, v.valoare !== null && v.valoare !== undefined ? qcGrade(v.valoare) : '', v.ora ? 'ora ' + qcOra(v.ora) : ''].filter(Boolean).join(', ');
const qcMic = r => r.blocat ? 'lista frigiderelor o scrie șeful secției' : r.gata ? r.scrise.map(v => [qcValoare(v), v.de].filter(Boolean).join(' · ')).join(' | ') : r.p.pana_la ? 'până la ' + qcOra(r.p.pana_la) : '';
// Culoarea are mereu cuvântul ei. Verde numai când baza a spus verde.
const qcStare = s => ({ verde: ['verde', 'Verde'], abateri: ['rosu', s.abateri === 1 ? 'O abatere de lămurit' : s.abateri + ' abateri de lămurit'], in_lucru: ['galben', 'În lucru'] })[s.stare] || ['galben', 'De stabilit'];
// Rândurile pe care le scrie portalul singur. Numai ce cere ceva.
function qcAuto(d) {
  const L = d.stare.nestiut.map(t => ({ t, s: '' })); if (d.stoc.length) L.push({ t: 'Sub minim: ' + d.stoc.join(', '), s: '' });
  if (d.rebut_neoperat > 0) L.push({ t: 'Rebut fără bon de consum', s: d.rebut_neoperat === 1 ? 'un rând' : d.rebut_neoperat + ' rânduri' }); return L;
}
// ----- Batch-ul brutăriei: un câmp pe ecran -----
const QC_CAMP = {
  maia: ['Aluatul are maia?', '', 'alege'], maiaOra: ['La ce oră a fost hrănită maiaua?', '', 'ora'], maiaTemp: ['Ce temperatură are maiaua?', '', 'grade', 'maia'], framantareOra: ['La ce oră a început frământarea?', '', 'ora'], tempAluat: ['Ce temperatură are aluatul?', 'După frământare.', 'grade', 'aluat'],
  dospireStart: ['La ce oră a intrat la dospit?', '', 'ora'], dospireStop: ['La ce oră a ieșit de la dospit?', '', 'ora'], rebutFormare: ['Câte bucăți s-au pierdut la formare?', '0 dacă nu s-a pierdut nimic.', 'numar'], rebutMotiv: ['De ce s-au pierdut?', '', 'text'], coacereOra: ['La ce oră a intrat în cuptor?', '', 'ora'], tempMiez: ['Ce temperatură are miezul?', '', 'grade'], bucati: ['Câte bucăți au ieșit?', '', 'numar'] };
const QC_NUME = { maia: 'Cu maia', maiaOra: 'Maia hrănită', maiaTemp: 'Maiaua la utilizare', framantareOra: 'Frământare', tempAluat: 'Aluatul', dospireStart: 'Dospire, început', dospireStop: 'Dospire, sfârșit', rebutFormare: 'Rebut la formare', rebutMotiv: 'Motivul rebutului', coacereOra: 'Coacere', tempMiez: 'Miezul', bucati: 'Bucăți ieșite' };
const qcCampuri = v => ['maia', ...(v.maia === 'da' ? ['maiaOra', 'maiaTemp'] : []), 'framantareOra', 'tempAluat', 'dospireStart', 'dospireStop', 'rebutFormare', ...(+v.rebutFormare > 0 ? ['rebutMotiv'] : []), 'coacereOra', 'tempMiez', 'bucati'];
const qcAre = (v, k) => v[k] !== undefined && v[k] !== null && v[k] !== '', qcBatchUrm = (v, sarite = []) => qcCampuri(v).find(k => !qcAre(v, k) && !sarite.includes(k)) || null;
const qcCampText = (v, k) => !qcAre(v, k) ? 'nescris' : k === 'maia' ? (v.maia === 'da' ? 'da' : 'nu') : QC_CAMP[k][2] === 'grade' ? qcGrade(String(v[k]).replace(',', '.')) : ['bucati', 'rebutFormare'].includes(k) ? v[k] + ' buc' : v[k];
function qcLipsa(fel, v) {
  if (fel === 'grade') return typeof v === 'number' && !isNaN(v) ? (v < -60 || v > 320 ? 'Verifică temperatura.' : '') : 'Scrie temperatura.'; if (fel === 'numar') return v === 0 || v > 0 ? (v % 1 ? 'Bucățile se scriu întregi.' : '') : 'Scrie câte.';
  return fel === 'ora' ? (/^\d\d:\d\d/.test(v || '') ? '' : 'Scrie ora.') : fel === 'alege' ? (v ? '' : 'Alege una.') : String(v || '').trim().length >= 3 ? '' : 'Scrie pe scurt.';
}
// Regulile pe care le scrie șeful secției: fiecare limită și fiecare oră, pe rând. lipsa = de stabilit.
function qcReguli(d) {
  const L = []; for (const a of d.aparate) L.push({ ce: 'aparat:' + a.id, t: a.nume, um: '°C', lim: a.limita, scos: a.id }); for (const p of d.puncte.filter(x => ['miez', 'grade'].includes(x.fel))) L.push({ ce: 'punct:' + p.id, t: p.titlu, um: '°C', lim: (d.limite || {})[p.cod] || null });
  for (const p of d.proceduri) for (const [k, t, um] of [['aluat', 'temperatura aluatului', '°C'], ['dospire', 'dospirea', 'min'], ['maia', 'maiaua la utilizare', '°C'], ['fermentare', 'fermentarea în total', 'min']]) L.push({ ce: `procedura:${p.id}:${k}`, t: `${p.nume}: ${t}`, um, lim: (p.limite || {})[k] || null }); return L;
}
if (typeof module !== 'undefined') module.exports = { qcNr, qcGrade, qcLim, qcRanduri, qcUrm, qcValoare, qcMic, qcStare, qcAuto, qcCampuri, qcBatchUrm, qcCampText, qcLipsa, qcReguli, QC_CAMP, QC_NUME };
