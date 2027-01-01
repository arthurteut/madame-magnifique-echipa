// ---------- Planificatorul laboratorului: pasul următor și cuvintele (funcții pure: node tools/banc/test_plan_lab.js) ----------
// Ordinea, stocul, capacitatea și propunerile le socotește baza (0099). Aici se alege numai ce i se arată șefului de secție acum. null = de stabilit, niciodată 0 și niciodată „încape”.
const lpNumar = n => String(Math.round(+n * 100) / 100).replace('.', ','), lpCat = (n, u) => `${lpNumar(n)} ${u}`;
const lpClasa = x => ({ 1: `${x.b2b ? 'B2B' : 'client'}, livrare în 24 de ore`, 2: `${x.b2b ? 'B2B' : 'client'}, livrare mai târziu`, 3: 'eveniment', 4: 'magazine', 5: 'magazine, se poate muta' })[x.clasa] || '';
const lpSingur = x => ['lipsa', 'bon', 'eveniment', 'zi', 'maia'].includes(x.conflict);      // aici se hotărăște pe rând, cu motiv; „nu știm” se verifică dintr-o dată, pe raft
// Ce are de hotărât șeful, în ordine. Comanda târzie nu ține planul: se răspunde în Comenzi și intră când are răspuns.
function lpPasi(plan) {
  const cap = (plan.capacitate || []).filter(c => c.peste !== null && c.peste !== undefined).map(c => ({ fel: 'peste', c, gata: c.lasat })), unul = plan.sarje.filter(lpSingur).map(x => ({ fel: 'unul', x, gata: x.raspuns !== null })), R = plan.sarje.filter(x => x.conflict === 'necunoscut'), rest = R.filter(x => x.raspuns === null);
  const T = [...unul, ...(R.length ? [{ fel: 'raft', L: rest, gata: !rest.length }] : []), ...cap], n = T.length + 1, i = T.findIndex(t => !t.gata), ok = !!(plan.accept && plan.accept.bun);
  if (!plan.sarje.length) return { fel: 'gol', nr: 0, din: 0 }; if (i >= 0) return { ...T[i], nr: T.filter(t => t.gata).length + 1, din: n };
  return !plan.sarje.some(lpIntra) ? { fel: 'nimic', nr: 0, din: 0 } : { fel: ok ? 'acceptat' : 'accept', nr: n, din: n };
}
const lpIntra = x => x.conflict === null || x.raspuns === 'true';
const lpStare = x => x.conflict === 'tarzie' ? 'comandă târzie, răspunde în Comenzi' : x.raspuns === 'false' ? 'scoasă din plan' : x.conflict === null ? '' : x.raspuns === 'true' ? (x.conflict === 'necunoscut' ? 'stoc verificat pe raft' : 'intră în plan, cu motiv') : ({ zi: 'nu se face în ziua asta', maia: 'maiaua nu e gata', lipsa: 'nu ajunge materialul', bon: 'bon de corecție deschis', eveniment: 'eveniment neverificat', necunoscut: 'stoc: de stabilit' })[x.conflict];
const lpObservat = (o, u) => o ? `În ultimele 6 săptămâni: de obicei ${lpCat(o.obisnuit, u)}, cel mult ${lpNumar(o.maxim)}.` : '';
// Ce nu poate spune planificatorul, în cuvinte. Fără rând = se știe.
function lpNestiut(d) {
  const p = d.plan, L = [], st = p.sarje.filter(x => x.conflict === 'necunoscut'), pr = d.proceduri.filter(x => lpProcLipsa(x).length);
  for (const c of p.capacitate) if (c.maxim === null || c.maxim === undefined) L.push({ k: 'capacitate', u: c.unitate, t: `Cât poate secția pe zi, în ${c.unitate}`, s: 'de stabilit, deci nu știu dacă încape' });
  if (st.length) { const m = [...new Set(st.map(x => x.motiv))]; L.push({ k: 'stoc', t: `Stocul pentru ${st.length === 1 ? 'o șarjă' : st.length + ' șarje'}`, s: m.length === 1 ? m[0] : 'de stabilit' }); }
  if (p.comenzi_neverificate) L.push({ k: 'plata', t: 'Plata clienților B2B', s: 'neverificată, comenzile trec', galben: true });
  if (d.fara_minim > 0) L.push({ k: 'minim', t: 'Minimul de vitrină', s: `lipsește la ${d.fara_minim === 1 ? 'un rând' : d.fara_minim + ' rânduri'}, nu propun mutarea lor` });
  if (pr.length || !d.proceduri.length) L.push({ k: 'proceduri', t: 'Procedurile secției', s: d.proceduri.length ? `${d.proceduri.length - pr.length} din ${d.proceduri.length} complete` : 'nescrise' });
  return L;
}
// ----- Procedura: zece câmpuri, câte unul pe ecran -----
const LP_CAMPURI = ['declansator', 'pasi', 'criteriu', 'minute', 'statie', 'oameni', 'echipament', 'exceptie', 'dependente', 'produse'];
const LP_NUME = { declansator: 'Când se începe', pasi: 'Pașii', criteriu: 'Când e gata', minute: 'Cât durează', statie: 'Unde se lucrează', oameni: 'Câți oameni', echipament: 'Echipamentul', exceptie: 'Excepția', dependente: 'Ce trebuie făcut înainte', produse: 'Ce produse ies' };
const lpAre = (p, k) => k === 'produse' ? p.produse.length > 0 : p[k] !== null && p[k] !== undefined, lpProcLipsa = p => LP_CAMPURI.filter(k => !lpAre(p, k));
function lpValoare(p, k, proceduri, produse) {
  if (!lpAre(p, k)) return 'de stabilit'; const v = p[k], nume = (L, ids) => ids.map(i => (L.find(x => x.id === i) || {}).nume).filter(Boolean).join(', ');
  return k === 'pasi' ? (v.length === 1 ? 'un pas' : v.length + ' pași') : k === 'minute' ? v + ' minute' : k === 'oameni' ? (v === 1 ? 'un om' : v + ' oameni') : k === 'exceptie' ? (v.peste ? `peste ${lpCat(v.peste, v.unitate)}: ${v.echipament}` : 'fără') : k === 'dependente' ? (v.length ? nume(proceduri, v) : 'nimic') : k === 'produse' ? nume(produse, v) : v;
}
// Zilele în care se poate muta o linie: mai devreme oricând; mai târziu numai magazinul, când minimul de vitrină rămâne acoperit.
function lpZileMutare(l, zi, azi, plus) {
  const L = []; for (let n = -5; n <= 7; n++) { const z = plus(zi, n); if (n && z >= azi && (n < 0 || (l.magazin && l.mutabil > 0))) L.push(z); } return L;
}
const lpMaxim = (l, zi, inZi) => inZi > zi ? Math.min(l.cantitate, l.mutabil || 0) : l.cantitate;
if (typeof module !== 'undefined') module.exports = { lpNumar, lpCat, lpClasa, lpPasi, lpIntra, lpStare, lpObservat, lpNestiut, LP_CAMPURI, lpProcLipsa, lpValoare, lpZileMutare, lpMaxim };
