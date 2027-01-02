// ---------- Prima dată pe un ecran: un contur pe locul unde apeși și o propoziție. Ce se arată hotărăște src/primul-motor.js ----------
// Nu blochează nimic: omul poate apăsa direct pe ce vede, iar ghidul merge cu el. O dată pe om și pe fel de task; se ține minte în telefon.
let GP_M = null, GP_A = null, GP_T = 0, GP_SCRIE = false;      // GP_A: ce se vede acum { g, i, t }
const gpCheie = () => 'mm-primul-' + SB_USER_ID;
function gpStare() { if (!GP_M || GP_M.om !== SB_USER_ID) { let s = {}; try { s = JSON.parse(localStorage.getItem(gpCheie()) || '{}') || {}; } catch (e) {} GP_M = { om: SB_USER_ID, s }; } return GP_M.s; }
function gpTine(x) { Object.assign(gpStare(), x); try { localStorage.setItem(gpCheie(), JSON.stringify(GP_M.s)); } catch (e) {} }
function gpCtx() {
  const { parts, params } = parseHash(), r = AC && AC.r && AC.r.curent, sub = parts[1] || '', f = document.querySelector('.ac-voal #drForm') && DR && DR.def;
  return { pag: parts[0] || '', sub, fel: params.f || '', foaie: f ? gpFel(f.cheie, SB_USER_ID) || 'alta' : document.querySelector('.ac-voal') ? 'alta' : '', pas: document.getElementById('acCorp') && r ? r.fel === 'pontaj' ? r.ce : r.fel : '', sofer: !!document.getElementById('lg'), depozit: !!document.getElementById('dp') };
}
const gpTinta = s => { const v = document.querySelector('.ac-voal'); return [...document.querySelectorAll(s)].find(x => (!v || v.contains(x)) && !x.closest('[inert], .mv-umbra, #mvLoc') && x.getClientRects().length); };
// Nu se pune peste altceva care cere atenție: scannerul, mesajul roșu necitit, o întrebare din toast. Conducerea nu face taskuri.
const gpTace = () => !ME || !D || areRol('GM') || doarBrutar() || GP_SCRIE || document.getElementById('app').classList.contains('hidden') || !!document.querySelector('.qr-modal, .pt-voal, #miAcum [data-mi-citit]') || !!document.querySelector('#toast:not([hidden]) button');
function gpScoate() { GP_A = null; for (const id of ['gp', 'gpInel']) { const x = document.getElementById(id); if (x) x.remove(); } }
function gpVezi() {
  GP_T = 0; if (gpTace()) return gpScoate();
  const a = gpAlege(gpCtx(), gpStare(), s => !!gpTinta(s)); if (!a) return gpScoate();
  const t = gpTinta(a.g.pasi[a.i][0]), gazda = document.querySelector('.ac-voal') || document.body, box = document.getElementById('gp'), nou = !GP_A || GP_A.g !== a.g || GP_A.i !== a.i || !box || box.parentNode !== gazda; GP_A = { ...a, t };
  if (nou) {
    gpScoate(); GP_A = { ...a, t }; const n = a.g.pasi.length, ult = a.i === n - 1;
    gazda.insertAdjacentHTML('beforeend', `<div class="gp-inel" id="gpInel" aria-hidden="true"></div><div class="gp" id="gp" role="status">${n > 1 ? `<small>${a.i + 1} din ${n}</small>` : ''}<p>${esc(a.g.pasi[a.i][1])}</p><div><button type="button" data-gp="da">Am înțeles</button>${ult ? '' : '<button type="button" data-gp="nu">Sar peste</button>'}</div></div>`);
    const r = t.getBoundingClientRect(), H = innerHeight; if (r.top < 70 || r.bottom > H - 80) t.scrollIntoView({ block: 'center', behavior: 'instant' });
    if (mvDa()) mvIntra(document.getElementById('gp'), 0, 8);
  }
  gpPune();
}
function gpPune() {
  const b = document.getElementById('gp'), q = document.getElementById('gpInel'); if (!b || !GP_A) return; if (!GP_A.t.isConnected) return gpCurand();
  const r = GP_A.t.getBoundingClientRect(), v = window.visualViewport || { offsetTop: 0, offsetLeft: 0, height: innerHeight, width: innerWidth }, foaie = !!b.closest('.ac-voal'), x = s => { const e = document.querySelector(s); return e && e.getClientRects().length ? e.getBoundingClientRect() : null; };
  const cap = foaie ? null : x('header.top'), bara = foaie ? null : x('.bara-jos'), e = { s: Math.max(v.offsetTop, cap ? cap.bottom : 0) + 8, j: Math.min(v.offsetTop + v.height, bara ? bara.top : 1e6) - 8, l: v.offsetLeft + 12, d: v.offsetLeft + v.width - 12 };
  const p = gpLoc(r, { w: b.offsetWidth, h: b.offsetHeight }, e, [...document.querySelectorAll(foaie ? '.ac-voal .ac-btn, .ac-voal .field, .ac-voal .q-n, .ac-voal label, .ac-voal .mj-chips button' : '#view .ac-btn, #view .field, #view .ac-rand, #view .mj-chips button, #view :is(.ac-titlu, h2)')].filter(y => y !== GP_A.t && y.getClientRects().length).map(y => y.getBoundingClientRect()));
  Object.assign(b.style, { left: p.x + 'px', top: p.y + 'px' }); Object.assign(q.style, { left: r.left - 8 + 'px', top: r.top - 5 + 'px', width: r.width + 16 + 'px', height: r.height + 10 + 'px' });
}
const gpCurand = (ms = 260) => { if (!GP_T) GP_T = setTimeout(gpVezi, ms); };
function gpReia() { const s = gpStare(); for (const k of gpAici(gpCtx())) delete s[k]; gpTine({}); gpCurand(60); }
const gpRand = () => gpAici(gpCtx()).length && !areRol('GM') ? '<button type="button" class="ac-rand" data-gp-reia><b>Arată-mi pașii de aici</b></button>' : '';
// Ecranul se schimbă: se caută din nou. Căsuța însăși nu contează ca schimbare.
new MutationObserver(L => { if (L.some(m => !m.target.closest || !m.target.closest('#gp, #gpInel'))) gpCurand(); }).observe(document.body, { childList: true, subtree: true });
for (const [x, ev] of [[window, 'scroll'], [window, 'resize'], [window.visualViewport, 'resize'], [window.visualViewport, 'scroll']]) if (x) x.addEventListener(ev, () => { if (GP_A) requestAnimationFrame(gpPune); }, { capture: true, passive: true });
// Cât scrie omul, căsuța se dă la o parte.
document.addEventListener('input', e => { if (GP_A && e.target.matches('input:not([type=radio]):not([type=checkbox]), textarea')) { const a = gpApasat(GP_A.g, GP_A.i, s => e.target.matches(s)); if (a !== null) gpTine({ [GP_A.g.cheie]: a }); GP_SCRIE = true; gpScoate(); } });
document.addEventListener('focusout', () => { if (GP_SCRIE) { GP_SCRIE = false; gpCurand(); } });
document.addEventListener('click', e => {
  const b = e.target.closest('[data-gp]'); if (!GP_A) return;
  if (b) { e.stopPropagation(); gpTine({ [GP_A.g.cheie]: b.dataset.gp === 'nu' ? 'gata' : gpDupa(GP_A.g, GP_A.i) }); gpScoate(); return gpCurand(40); }
  const a = gpApasat(GP_A.g, GP_A.i, s => !!e.target.closest(s)), buton = e.target.closest('.ac-btn');
  if (a === null && !buton) return;      // orice buton principal: a mers mai departe, deci pasul e știut
  gpTine({ [GP_A.g.cheie]: a === null ? gpDupa(GP_A.g, GP_A.i) : a }); gpScoate(); gpCurand(500);
}, true);
