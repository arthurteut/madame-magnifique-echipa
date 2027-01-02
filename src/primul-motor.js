// ---------- Prima dată: ce se arată la primul task de un fel, pe ecranul lui. Funcții pure (probe: node tools/banc/test_primul.js) ----------
// Un ghid = { cheie, cand(c), pasi: [[țintă, propoziție, 'sare'?]] }. Ținta e ceva ce se vede pe ecran. „sare”: dacă ținta nu e acolo, se trece mai departe; altfel ghidul tace până apare.
// Aici stă numai drumul prin aplicație (unde apeși, cum te întorci). Ce are omul de făcut și cum se face rămâne în sarcini și în proceduri.
const GP_ACASA = ['.bara-jos a[href="#/acum"], #nav a[data-nav="acum"]', 'Te-ai pierdut? „Acum” te aduce mereu înapoi la lucrul tău.'];
const gpPag = (...p) => c => !c.foaie && p.includes(c.pag);
// Foile care se deschid peste pagină: o propoziție la prima de felul ei. Cheia e cea a ciornei (drCheie).
const GP_FOI = {
  rec: 'Întâi numeri produsele, unul câte unul. Apoi scrii documentul, rând cu rând de pe hârtie.',
  doc: 'Ține documentul lângă tine. Scrii câte un rând de pe el, iar la sfârșit îi faci poză.',
  bon: 'Ține bonul lângă tine. Scrii câte un rând de pe el, iar la sfârșit îi faci poză.',
  preda: 'Scrii cât pleacă din fiecare. Numărul bonului de transfer vine la sfârșit.',
  dinstoc: 'Alegi unde merge, apoi ce și cât. Numărul bonului de transfer vine la sfârșit.',
  numara: 'Câte un produs pe ecran. Te poți opri oricând: pleacă numai ce ai numărat.',
  stoc: 'Câte un produs pe ecran. Te poți opri oricând: pleacă numai ce ai numărat.',
  imparte: 'Alegi pentru fiecare produs de unde vine: de la furnizor sau cu șoferul.',
  comanda: 'Alegi furnizorul, apoi verifici cantitățile, una câte una.',
  aloca: 'Alegi ce se cumpără, apoi șoferul și ziua.',
  cmd: 'Comanda se face pe rând. Pleacă abia după ultimul Done.',
  semn: 'Spui pe rând ce s-a întâmplat. Semnalarea pleacă după ultimul Done.',
  std: 'Te uiți la vitrină și răspunzi pe rând, pentru fiecare produs.',
  tura: 'Alegi pe rând când începe, când termină și în ce zile.',
  ridic: 'Fiecare loc are bonul lui. Scrii numărul de pe bonul de transfer.',
  cumpar: 'Scrii cât ai cumpărat din fiecare. La sfârșit faci poza bonului.',
  client: 'Scrii cine a primit, apoi faci poza predării.',
  dif: 'Spui ce nu se potrivește: produsul, cât și de ce.',
  trimit: 'Alegi unde merge marfa, apoi scrii numărul bonului de transfer.',
  masina: 'Spui pe rând ce are mașina și dacă poți pleca cu ea.'
};
const GP = [
  // Foile și formularele pas cu pas: felul în care se merge prin ele se spune o singură dată, la primul.
  { cheie: 'pasi', cand: c => !!c.foaie || ['rebut', 'necesar', 'limita-b2b', 'fise-magazin'].includes(c.pag), pasi: [
    ['#drTitlu, #psForm #psTitlu', 'Câte o întrebare pe ecran. Răspunzi, apoi apeși Done și vine următoarea.'],
    ['#drForm [data-dr=inapoi], #psForm [data-ps=inapoi]', 'Ai greșit? „Înapoi” te duce la întrebarea dinainte. Ce ai scris rămâne.'],
    ['.ac-foaie:has(#dr) [data-inchide]', 'X închide foaia și te întoarce unde erai.', 'sare']] },
  ...Object.entries(GP_FOI).map(([k, t]) => ({ cheie: 'foaie-' + k, cand: c => c.foaie === k && (k !== 'client' || c.sofer), pasi: [['#drTitlu', t]] })),
  { cheie: 'pontaj', cand: c => gpPag('acum')(c) && c.pas === 'intrare', pasi: [['#acCorp [data-ac=da]', 'Aici începe tura. Apasă și ține camera spre codul QR de la intrare.']] },
  { cheie: 'iesire', cand: c => gpPag('acum')(c) && c.pas === 'iesire', pasi: [['#acCorp [data-ac=da]', 'Tura se încheie la fel: scanezi din nou codul QR de la intrare.']] },
  { cheie: 'acum', cand: c => gpPag('acum')(c) && ['fisa', 'agenda', 'comanda', 'productie', 'vitrina', 'marfa'].includes(c.pas), pasi: [
    ['#acCorp .ac-titlu', 'Aici stă un singur lucru: cel de făcut acum.'],
    ['#acCorp .ac-proc', 'Nu știi cum? Pașii sunt aici, la „Cum se face”.', 'sare'],
    ['#acCorp .ac-btn', 'Întâi faci lucrul, apoi apeși aici. Următorul apare singur.'],
    ['#acZi summary', 'Restul zilei e aici, dacă vrei să te uiți înainte.', 'sare'],
    GP_ACASA] },
  { cheie: 'rebut', cand: c => gpPag('rebut')(c), pasi: [
    ['#ps [data-ps=retrage]', 'E scris și a plecat. Dacă ai greșit, îl scoți de aici.'],
    ['.bara-jos a[href="#/acum"], #nav a[data-nav="acum"]', 'Gata cu rebutul? „Acum” te duce înapoi la lucrul tău.']] },
  { cheie: 'necesar', cand: gpPag('necesar'), pasi: [
    ['#psForm[data-pas=trimite] .ac-btn', 'Cererea pleacă la depozit abia când apeși aici.'],
    ['.bara-jos a[href="#/acum"], #nav a[data-nav="acum"]', 'Cererea a plecat? „Acum” te duce înapoi la lucrul tău.']] },
  { cheie: 'inchidere', cand: gpPag('inchidere'), pasi: [
    ['.iz-pas h2', 'Câte o sumă pe ecran. O copiezi de pe hârtie, apoi Done.'],
    ['#izCorp [data-iz=sari]', 'Nu ai cifra acum? Treci mai departe de aici și o scrii mai târziu.', 'sare']] },
  { cheie: 'fise-magazin', cand: c => gpPag('fise-magazin')(c) && !c.fel, pasi: [
    ['#fm .ac-bloc', 'Atingi fișa pe care o completezi.'],
    GP_ACASA] },
  { cheie: 'curatenie', cand: c => gpPag('fise-magazin')(c) && c.fel === 'curatenie', pasi: [['#fm .ac-btn', 'Faci curățenia, apoi apeși aici. Zona următoare apare singură.']] },
  { cheie: 'comenzi', cand: gpPag('comenzi'), pasi: [
    ['.zb.on', 'Întâi alegi ziua pentru care comanzi.'],
    ['[data-cmd-nou]', 'Apoi apeși aici și răspunzi pe rând.']] },
  { cheie: 'marfa', cand: gpPag('marfa'), pasi: [
    ['[data-mf=primesc]', 'Numeri marfa. Dacă se potrivește cu bonul, apeși Done.'],
    ['[data-mf=dif]', 'Lipsește ceva sau e stricat? Apasă aici, nu Done.']] },
  { cheie: 'scrie', cand: gpPag('scrie'), pasi: [
    ['#mjText', 'Scrii aici ce s-a întâmplat, cu cuvintele tale.'],
    ['#mjForm button[type=submit]', 'Apoi apeși aici. Vezi întâi cui pleacă mesajul.']] },
  { cheie: 'semnalari', cand: gpPag('semnalari'), pasi: [['[data-nou]', 'De aici spui o problemă nouă.']] },
  { cheie: 'standarde', cand: gpPag('standarde'), pasi: [['[data-std-fa]', 'Alegi grupa și te uiți la produsele din vitrină.']] },
  { cheie: 'agenda', cand: gpPag('agenda'), pasi: [
    ['[data-rl-tab=azi]', 'Aici e ce ai de făcut azi. Alături sunt săptămâna și luna.', 'sare'],
    ['[data-rl-done]', 'Întâi faci lucrul, apoi apeși aici.']] },
  { cheie: 'recomandari', cand: gpPag('recomandari'), pasi: [
    ['[data-rc-stdone]', 'Întâi scrii câte sunt în magazin, un produs pe rând.'],
    ['[data-rc-stsari]', 'Nu ai numărat? Alege „Nu știu acum”, nu scrie 0.']] },
  { cheie: 'fabrica', cand: gpPag('fabrica'), pasi: [
    ['[data-fb=tab][data-v=azi]', 'Aici sunt listele secției. Începi cu „Azi”.', 'sare'],
    ['[data-fb=done]', 'Atingi un rând și se deschide. Faci lucrul, apoi apeși Done.'],
    ['[data-fb=tab][data-v=rebut]', 'Ce se aruncă se scrie aici, pe loc.', 'sare'],
    ['[data-fb=tab][data-v=predare]', 'Ce pleacă din secție se scrie aici, cu bonul de transfer.', 'sare']] },
  { cheie: 'calitate', cand: gpPag('calitate'), pasi: [
    ['#ps #psTitlu', 'Câte un punct de control pe rând.'],
    ['#ps .ac-btn', 'Verifici, apoi apeși aici. Punctul următor apare singur.'],
    ['#cq .lp-lista button[data-cq=rand]', 'Poți atinge alt punct din listă, dacă îl faci înainte.', 'sare']] },
  { cheie: 'batch-nou', cand: c => gpPag('jurnal')(c) && !c.sub, pasi: [['a[href="#/jurnal/nou"]', 'Aici începi un batch nou.']] },
  { cheie: 'batch', cand: c => gpPag('jurnal')(c) && !!c.sub, pasi: [
    ['[data-bt-cont]', 'Butonul acesta te duce mereu la primul lucru nescris.'],
    ['[data-bt-et]', 'Etapele sunt aici. Poți pleca oricând: fiecare răspuns se salvează singur.']] },
  { cheie: 'planificator', cand: gpPag('planificator'), pasi: [['[data-lp=unul], [data-lp=accept]', 'Ordinea e propusă. De aici hotărăști tu.']] },
  { cheie: 'depozit', cand: c => gpPag('acum')(c) && c.depozit, pasi: [
    ['#dpCorp button.ac-rand', 'Fiecare rând e un lucru de făcut. Îl atingi și răspunzi pe rând.'],
    ['#dpCorp .dp-rosu', 'Cele cu roșu se fac întâi.', 'sare'],
    GP_ACASA] },
  { cheie: 'sofer', cand: c => gpPag('acum')(c) && c.sofer, pasi: [
    ['#lgCorp .ac-titlu', 'Aici stă oprirea de acum.'],
    ['#lgCorp .ac-btn', 'Apeși Done când ai marfa în mașină sau ai predat-o.'],
    ['#lgRand button.ac-rand', 'Celelalte opriri sunt aici. Atingi una ca să o faci înainte.', 'sare'],
    GP_ACASA] },
  { cheie: 'turele-echipei', cand: gpPag('turele-echipei'), pasi: [['[data-te=pune]', 'De aici pui turele, pe rând: omul, orele, zilele.']] },
  { cheie: 'orar', cand: gpPag('orar'), pasi: [
    ['.ot-zile', 'Întâi alegi ziua.'],
    ['[data-ot-om], [data-ot-alt]', 'Apoi atingi omul căruia îi pui tura.'],
    ['[data-ot-tura]', 'O tură pusă se schimbă dacă o atingi.']] },
  { cheie: 'b2b', cand: gpPag('b2b'), pasi: [
    ['#view .ac-btn', 'Sus stă comanda care te așteaptă acum.'],
    ['#view a.ac-rand[href^="#/b2b?c="]', 'Celelalte comenzi sunt aici. Atingi una ca să o deschizi.']] },
  { cheie: 'contabilitate', cand: gpPag('contabilitate'), pasi: [
    ['.kt-taburi', 'Trei locuri: ce e de făcut azi, închiderea lunii și documentele.'],
    ['#ctCorp a.ac-btn', 'Butonul acesta te duce la primul pas rămas.', 'sare']] },
  { cheie: 'documente', cand: gpPag('documente'), pasi: [['[data-dc-b=doc]', 'Atingi un document ca să îl deschizi.']] }
];
// Ce se arată acum. stare: { cheie: pasul la care a rămas, sau 'gata' }; vede(țintă): se vede pe ecran?
function gpAlege(c, stare, vede, L = GP) {
  for (const g of L) {
    if (stare[g.cheie] === 'gata' || !g.cand(c)) continue;
    for (let i = stare[g.cheie] || 0; i < g.pasi.length; i++) { if (vede(g.pasi[i][0])) return { g, i }; if (g.pasi[i][2] !== 'sare') break; }
  }
  return null;
}
// După pasul i: următorul sau gata. Pașii de la coadă care pot lipsi nu țin ghidul deschis la nesfârșit.
const gpDupa = (g, i) => i + 1 < g.pasi.length ? i + 1 : 'gata';
// Omul a apăsat ceva: pasul cu ținta aceea e știut, cu tot ce era înaintea lui. La un titlu, orice buton principal înseamnă „am înțeles”.
function gpApasat(g, i, e) { for (let k = g.pasi.length - 1; k >= i; k--) if (e(g.pasi[k][0])) return gpDupa(g, k); return null; }
// Ghidurile ecranului deschis, pentru „Arată-mi pașii de aici”.
const gpAici = (c, L = GP) => L.filter(g => g.cand(c)).map(g => g.cheie);
// Felul foii, din cheia ciornei: mm-<fel>-<omul>[-…].
const gpFel = (cheie, om) => { const s = String(cheie || ''), i = s.indexOf('-' + om); return s.startsWith('mm-') && i > 3 ? s.slice(3, i) : ''; };
// Unde stă căsuța: sub țintă, deasupra ei, jos, sus sau alături; câștigă locul care acoperă cel mai puțin ținta și butoanele principale.
function gpLoc(t, b, e, feri = []) {   // t: ținta, b: { w, h } căsuța, e: { s, j, l, d } marginile libere
  const x = Math.max(e.l, Math.min((t.left + t.right) / 2 - b.w / 2, e.d - b.w)), sus = (y, x1 = x) => ({ x: x1, y });
  const L = [sus(t.bottom + 12), sus(t.top - 12 - b.h), sus(e.j - b.h), sus(e.s), sus(Math.max(e.s, Math.min(t.top, e.j - b.h)), t.right + 16), sus(Math.max(e.s, Math.min(t.top, e.j - b.h)), t.left - 16 - b.w)].filter(p => p.y >= e.s - 1 && p.y + b.h <= e.j + 1 && p.x >= e.l - 1 && p.x + b.w <= e.d + 1);
  const peste = (p, r) => Math.max(0, Math.min(p.x + b.w, r.right) - Math.max(p.x, r.left)) * Math.max(0, Math.min(p.y + b.h, r.bottom) - Math.max(p.y, r.top));
  const cost = p => peste(p, t) * 20 + feri.reduce((s, r) => s + peste(p, r), 0); return (L.length ? L : [sus(e.s)]).reduce((a, p) => cost(p) < cost(a) ? p : a);
}
if (typeof module !== 'undefined') module.exports = { GP, GP_FOI, gpAlege, gpDupa, gpApasat, gpAici, gpFel, gpLoc };
