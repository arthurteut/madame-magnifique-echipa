// ---------- Închiderea zilei: partea fără pagină (probe: node tools/banc/test_inchidere.js) ----------
// Baza socotește și hotărăște starea; aici se citesc sumele scrise de om (în bani, numere întregi), se alege pasul și se aleg cuvintele.
// Un singur lucru pe ecran (cerut de Arthur la 31.12.2026): fiecare sumă, poza, bancnotele și monedele sunt pași separați.
const IZ_PASI = [['vectron', 'Cardul din Vectron'], ['pos', 'Cardul de pe POS'], ['numerar', 'Numerarul din Raportul Z'], ['poza', 'Poza Raportului Z'], ['bancnote', 'Bancnotele'], ['monede', 'Monedele'], ['pv', 'Diferența'], ['gata', 'Folia']];
const IZ_STARI = { neinchisa: 'neînchisă', in_lucru: 'neterminată', galben: 'de lămurit', verde: 'în regulă', rezolvata: 'lămurită' };
const IZ_LIPSA = { card_vectron: 'cardul din Vectron', card_pos: 'cardul de pe POS', numerar_z: 'numerarul din casă', monetar: 'numărătoarea banilor', z_nescos: 'Raportul Z', poza_z: 'poza Raportului Z', predare: 'folia predată', motiv_pv: 'motivul diferenței' };
const IZ_LA = { card_vectron: 'vectron', card_pos: 'pos', numerar_z: 'numerar', z_nescos: 'poza', poza_z: 'poza', monetar: 'bancnote', motiv_pv: 'pv', predare: 'gata' };
const IZ_PV = { card: 'Cardul nu bate', numerar: 'Numerarul nu bate', inversiune: 'Card și numerar inversate' };
// „1.234,50”, „1234.5”, „80” → bani. Gol = null (de stabilit, nu zero). Ce nu e sumă = NaN.
function izSuma(t) {
  let x = String(t == null ? '' : t).replace(/\s|lei/gi, ''); if (!x) return null;
  x = x.replace(/(\d)[.,]$/, '$1'); if (/^\d{1,3}(,\d{3})+\.\d{1,2}$/.test(x)) x = x.replace(/,/g, '');   // „1250,” și „1,250.50”, cum le scriu unele tastaturi și aparate
  if (x.includes(',')) { if (!/^(\d+|\d{1,3}(\.\d{3})+),\d{1,2}$/.test(x)) return NaN; x = x.replace(/\./g, '').replace(',', '.'); } else if (/^\d{1,3}(\.\d{3})+$/.test(x)) x = x.replace(/\./g, '');
  return /^\d{1,8}(\.\d{1,2})?$/.test(x) ? Math.round(+x * 100) : NaN;
}
const izBani = v => v == null ? null : Math.round(+v * 100), izNr = b => b == null ? null : b / 100;
const izCifre = b => { const a = Math.abs(b), l = String(Math.floor(a / 100)).replace(/\B(?=(\d{3})+$)/g, '.'); return l + (a % 100 ? ',' + String(a % 100).padStart(2, '0') : ''); };
const izLei = b => b == null ? 'de stabilit' : `${b < 0 ? '−' : ''}${izCifre(b)} lei`;
const izCamp = v => v == null ? '' : izCifre(izBani(v)).replace(/\./g, '');
const izCupiura = v => +v >= 1 ? `${+v} ${+v === 1 ? 'leu' : 'lei'}` : `${Math.round(v * 100)} ${Math.round(v * 100) === 1 ? 'ban' : 'bani'}`;
// Diferența, în cuvinte: mereu „ce ai găsit” față de „ce spune casa”.
const izDif = (b, parte) => !b ? 'bate' : parte === 'card' ? `pe POS sunt ${izCifre(b)} lei în ${b > 0 ? 'plus' : 'minus'}` : `în sertar sunt ${izCifre(b)} lei în ${b > 0 ? 'plus' : 'minus'}`;
// Numărătoarea: o cupiură lăsată goală rămâne nenumărată și totalul nu se dă.
function izNumara(cupiuri, scris) {
  let total = 0; const lipsa = [], rau = [];
  for (const v of cupiuri) { const t = String(scris[v] == null ? '' : scris[v]).trim(); if (!t) lipsa.push(v); else if (!/^\d{1,5}$/.test(t)) rau.push(v); else total += izBani(v) * +t; }
  return { total, lipsa, rau, gata: !lipsa.length && !rau.length };
}
// Bancnotele sunt de la 1 leu în sus, restul sunt monede; lista vine din bază (cupiuri).
const izCupiuri = (pas, C) => (C || []).filter(v => (+v >= 1) === (pas === 'bancnote'));
// Numărătoarea merge cupiură cu cupiură (cerut de Arthur la 31.12.2026). Ce e pe ecran: cea aleasă, altfel prima nenumărată, altfel totalul.
// „total” e la capătul ultimului pas de numărat; după trimitere se corectează tot de acolo.
const izCupAcum = (pas, C, scris, ales, trimis) => {
  const L = izCupiuri(pas, C), t = pas === 'monede' || !izCupiuri('monede', C).length; if (ales === 'total' || L.some(v => String(v) === String(ales))) return ales;
  const gol = L.find(v => !String(scris[v] == null ? '' : scris[v]).trim()); return gol != null ? gol : t || trimis || !L.length ? 'total' : L[L.length - 1];
};
const izAlCatelea = (pas, C, cup) => { const L = izCupiuri(pas, C), i = L.findIndex(v => String(v) === String(cup)); return i < 0 ? '' : `${pas === 'monede' ? 'moneda' : 'bancnota'} ${i + 1} din ${L.length}`; };
// Un pas e gata când are tot ce ține de el. C: bancnotele și monedele pornite.
function izGata(z, pas, C) {
  const are = k => z[k] != null, n = z.cupiuri || {};
  return pas === 'vectron' ? are('card_vectron') : pas === 'pos' ? are('card_pos') : pas === 'numerar' ? are('numerar_z') : pas === 'poza' ? !!z.z_scos && !!z.poza_z
    : pas === 'bancnote' || pas === 'monede' ? are('numerar_gasit') || izCupiuri(pas, C).every(v => n[v] != null) : pas === 'pv' ? !izDeScris(z).length : !!z.trimisa_la && !!z.predat;
}
const izDeScris = z => (z.pv || []).filter(p => p.stare === 'deschis' && !p.completat_de);
const izUrmator = (z, sarite = [], C = []) => (IZ_PASI.find(([p]) => p === 'gata' || (!sarite.includes(p) && !izGata(z, p, C))) || [])[0];
// Pașii zilei: „Diferența” apare numai când există una, iar monedele numai dacă se numără.
const izDrum = (z, C = []) => IZ_PASI.filter(([p]) => p === 'pv' ? (z.pv || []).length : !['bancnote', 'monede'].includes(p) || izCupiuri(p, C).length).map(([p, nume]) => ({ pas: p, nume, gata: izGata(z, p, C) }));
// Procesul-verbal, un motiv odată: omul îl bifează, celelalte se strâng, iar motivul își cere pe rând suma, propoziția și poza. Apoi rămâne neexplicatul.
const izMotPasi = (m, pv) => [izCuSuma(m, pv) && 'suma', m.cere_text && 'text', m.cere_poza && 'poza'].filter(Boolean);
const izMotLipsa = m => m.cere_text && String(m.text || '').trim().length < 3 ? 'text' : m.cere_poza && !m.poza ? 'poza' : '';
// B: motivele, cu ce e bifat. ales: motivul deschis; pas: al câtelea lucru al lui; gata: '1' omul nu mai știe altceva, '0' mai adaugă; rest0: diferența e explicată toată.
function izPvUnde(pv, B, { ales = '', pas = 0, gata = '', rest0 = false } = {}) {
  const m = B.find(x => x.da && x.cod === ales), S = m ? izMotPasi(m, pv) : [], L = B.filter(x => x.da); if (S.length) { const i = Math.min(+pas || 0, S.length - 1); return { fel: S[i], m, i, din: S.length }; }
  return { fel: L.length && !L.some(izMotLipsa) && (gata === '1' || (rest0 && gata !== '0')) ? 'final' : 'motive' };
}
const izDiferente = z => (z.pv || []).some(p => p.stare === 'deschis');
// Done există numai când nu lipsește nimic; altfel omul poate trimite, dar butonul spune ce face.
const izButonul = (z, predat) => predat && !(z.lipsa || []).some(k => k !== 'predare') ? izDiferente(z) ? 'Done' : 'Confirmă și închide ziua' : z.trimisa_la ? 'Salvează' : 'Trimite, completez mai târziu';
// „Cum se face”: partea pasului, luată din procedura casei așa cum e scrisă. Rândurile de completat cu pixul nu intră.
const IZ_CUM = { vectron: /^verificare card/i, pos: /^verificare card/i, numerar: /raportul z/i, poza: /raportul z/i, bancnote: /^verificare numerar/i, monede: /^verificare numerar/i, gata: /^dosarul/i };
function izCum(body, pas) {
  const re = IZ_CUM[pas]; if (!re) return []; const L = []; let da = false;
  for (const r of String(body || '').split('\n')) { const x = r.trim(); if (/^## /.test(x)) { da = re.test(x.slice(3)); continue; } if (!da || !x || /____|^Document intern|^MADAME MAGNIFIQUE/.test(x)) continue; L.push(...x.replace(/^(\d+\.|-)\s+/, '').split('☐').map(t => t.trim()).filter(Boolean)); }
  return L;
}
const izLipsa = (z, C = []) => (z.lipsa || []).map(k => ({ cod: k, text: IZ_LIPSA[k] || k, pas: k === 'monetar' && izGata(z, 'bancnote', C) ? 'monede' : IZ_LA[k] || 'gata' }));
// Motivele unui proces-verbal: numai cele ale diferenței lui. La inversiune, direcția o spune semnul.
function izMotive(motive, pv, z) {
  const alt = (z.pv || []).find(p => p.tip === 'numerar' && p.stare !== 'retras'), opus = pv.tip === 'card' && alt && Math.sign(alt.dif_numerar) === -Math.sign(pv.dif_card), drept = pv.dif_card > 0 ? 'cash_nu_card' : 'card_nu_cash';
  return motive.filter(m => m.sens === 'inversiune' ? (pv.tip === 'inversiune' || opus) && m.cod === drept : m.tipuri.includes(pv.tip)).sort((a, b) => (a.sens === 'inversiune' && pv.tip !== 'inversiune') - (b.sens === 'inversiune' && pv.tip !== 'inversiune') || 0);
}
const izCuSuma = (m, pv) => pv.tip !== 'inversiune' || m.sens === 'inversiune';
// Ce rămâne neexplicat. L: motivele bifate [{ cod, sens (din listă), suma în bani sau null, semn: 'plus' | 'minus' }]. Un motiv fără sumă nu explică nimic.
function izRest(pv, L, z) {
  const ef = (m, parte) => m.suma == null || Number.isNaN(m.suma) ? 0 : m.sens === 'inversiune' ? ((m.cod === 'cash_nu_card') === (parte === 'card') ? m.suma : -m.suma) : (m.sens === 'plus' || (m.sens === 'ales' && m.semn === 'plus')) ? m.suma : -m.suma;
  const card = pv.tip === 'numerar' ? (z.pv || []).filter(p => p.tip === 'card' && p.stare !== 'retras').flatMap(p => p.motive).filter(m => ['cash_nu_card', 'card_nu_cash'].includes(m.cod)).map(m => ({ cod: m.cod, sens: 'inversiune', suma: izBani(m.suma) })) : [];
  const r = (parte, dif) => dif == null ? null : izBani(dif) - L.concat(card).reduce((s, m) => s + ef(m, parte), 0);
  return { card: pv.tip === 'numerar' ? null : r('card', pv.dif_card), numerar: pv.tip === 'card' ? null : r('numerar', pv.dif_numerar), fara: L.filter(m => m.suma == null).length };
}
const izRestText = r => { const p = [['pe card', r.card], ['în numerar', r.numerar]].filter(([, v]) => v), sigur = r.card == null || r.numerar == null; return p.length ? 'Rămân neexplicați: ' + p.map(([n, v]) => `${izCifre(v)} lei în ${v > 0 ? 'plus' : 'minus'}${sigur ? '' : ' ' + n}`).join(', ') : 'Diferența e explicată toată'; };
// Contabilitatea: cine are mingea.
function izGrupe(zile) {
  const des = x => (x.pv || []).some(p => p.stare === 'deschis' && p.motive.length), bun = x => ['verde', 'rezolvata'].includes(x.stare);
  return { lamurit: zile.filter(x => x.trimisa_la && des(x)), magazin: zile.filter(x => !bun(x) && !(x.trimisa_la && des(x))), gata: zile.filter(bun) };
}
if (typeof module !== 'undefined') module.exports = { IZ_PASI, izSuma, izBani, izCifre, izLei, izCamp, izCupiura, izDif, izNumara, izCupiuri, izCupAcum, izAlCatelea, izMotPasi, izMotLipsa, izPvUnde, izDiferente, izGata, izUrmator, izDrum, izButonul, izCum, izLipsa, izMotive, izCuSuma, izRest, izRestText, izGrupe };
