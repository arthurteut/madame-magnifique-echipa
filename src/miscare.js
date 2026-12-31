// ---------- Mișcarea portalului: un singur loc pentru felul în care apar, pleacă și se schimbă lucrurile pe ecran ----------
// Ecranul nou e în pagină și se poate apăsa din prima clipă; animația numai îl arată. Ce pleacă e o umbră care nu se poate atinge, deci nimic nu așteaptă și nimic nu se pierde.
// Folosește animațiile browserului (fără bibliotecă). Cu „mișcare redusă” în telefon, totul se schimbă pe loc.
// data-mv: cheia unei bucăți · data-mv-v: versiunea ei (alta = pas nou) · data-mv-h: înălțimea crește lin · data-n: o cifră care curge.
const MV = { intra: 240, iese: 130, cifra: 260, curba: 'cubic-bezier(.2, .85, .25, 1)' };
const mvDa = () => !!Element.prototype.animate && !document.hidden && !matchMedia('(prefers-reduced-motion: reduce)').matches;
const mvIntra = (x, dx = 0, dy = 10) => x.animate([{ opacity: 0, transform: `translate(${dx}px, ${dy}px)` }, { opacity: 1, transform: 'none' }], { duration: MV.intra, easing: MV.curba });
// Umbrele stau în afara paginii, într-o cutie cu aceleași clase, ca să arate la fel, dar să nu fie găsite sau citite ca ecran.
function mvLoc(gazda) { let l = document.getElementById('mvLoc'); const unde = gazda.closest('.ac-voal') || document.body; if (!l) { l = document.createElement('div'); l.id = 'mvLoc'; } if (l.parentNode !== unde) unde.append(l); l.className = gazda.className; return l; }
function mvUmbra(gazda, x, r, dx, dy) {   // ce pleacă: rămâne o clipă unde era, fără chei, fără atingere
  const p = x.parentElement; for (const e of [x, ...x.querySelectorAll('*')]) for (const a of [...e.attributes]) if (/^(id|name|for|role|aria-|data-)/.test(a.name)) e.removeAttribute(a.name);
  const u = p && !x.matches('.ac-bloc') ? p.cloneNode(false) : null; if (u) { for (const a of [...u.attributes]) if (a.name !== 'class') u.removeAttribute(a.name); u.append(x); }
  const s = u || x; s.classList.add('mv-umbra'); s.inert = true; s.setAttribute('aria-hidden', 'true'); Object.assign(s.style, { left: r.left + 'px', top: r.top + 'px', width: r.width + 'px', height: r.height + 'px' }); mvLoc(gazda).append(s);
  s.animate([{ opacity: 1 }, { opacity: 0, transform: `translate(${dx}px, ${dy}px)` }], { duration: MV.iese, easing: 'ease-in', fill: 'forwards' }).finished.then(() => s.remove(), () => s.remove());
}
// Pune ecranul nou în locul celui vechi. sens: 1 înainte, -1 înapoi. gazda: unde stau umbrele, ca să-și păstreze stilul.
function mvPune(c, html, sens = 1, gazda = c.closest('.kt, .ac') || c.parentElement) {
  { const l = document.getElementById('mvLoc'); if (l) l.textContent = ''; } if (!mvDa()) { c.innerHTML = html; return; }
  const vechi = new Map(), afara = document.createElement('div'), bara = c.querySelector('progress'), de = bara && bara.value;
  for (const x of c.querySelectorAll('[data-mv]')) { const r = x.getBoundingClientRect(); if (r.height) vechi.set(x.dataset.mv, { x, r, v: x.dataset.mvV || '', sus: x.parentElement.closest('[data-mv]') }); }
  afara.append(...c.childNodes); c.innerHTML = html; const noi = [...c.querySelectorAll('[data-mv]')], stare = new Map(), chei = new Map(noi.map(x => [x.dataset.mv, x.dataset.mvV || '']));
  if (!vechi.size) { noi.filter(x => !x.parentElement.closest('[data-mv]')).forEach(x => mvIntra(x)); return; }
  // Întâi înălțimile, ca restul să se măsoare de unde pornește. Cardul care crește nu taie și nu lasă nimic peste Done.
  for (const x of noi) { const o = vechi.get(x.dataset.mv), h = x.dataset.mvH !== undefined && o && x.getBoundingClientRect().height; if (h && Math.abs(h - o.r.height) > 1) x.animate({ height: [o.r.height + 'px', h + 'px'], overflow: ['visible', 'visible'], zIndex: [1, 1] }, { duration: MV.intra, easing: MV.curba }); }
  for (const x of noi) { const o = vechi.get(x.dataset.mv), t = stare.get(x.parentElement.closest('[data-mv]')), r = x.getBoundingClientRect(); stare.set(x, { o, t, dy: o ? o.r.top - r.top : 0, alt: !!o && o.v !== (x.dataset.mvV || ''), mut: !!t && (t.mut || t.alt || !t.o) }); }
  for (const [x, s] of stare) {
    if (s.mut) continue; if (!s.o) { mvIntra(x, 0, 8); continue; } if (s.alt) { for (const e of x.children) mvIntra(e, 22 * sens, 0); continue; }
    const dy = s.dy - (s.t ? s.t.dy : 0); if (Math.abs(dy) > 1) x.animate([{ transform: `translateY(${dy}px)` }, { transform: 'none' }], { duration: MV.intra, easing: MV.curba });
  }
  const pleaca = new Set([...vechi].filter(([k, o]) => !chei.has(k) || chei.get(k) !== o.v).map(([, o]) => o.x));
  for (const [k, o] of vechi) { if (!pleaca.has(o.x)) continue; let t = o.sus; while (t && !pleaca.has(t)) t = t.parentElement && t.parentElement.closest('[data-mv]'); if (!t) mvUmbra(gazda, o.x, o.r, chei.has(k) ? -22 * sens : 0, chei.has(k) ? 0 : -6); }
  const b = c.querySelector('progress'); if (b && de != null && de !== b.value) { const la = b.value; mvCurge(b, de, la, v => { b.value = v; }); }
}
// O bucată care pleacă singură, fără să se redeseneze ecranul sub degetele omului (un avertisment, de exemplu).
function mvPleaca(x) { if (!mvDa()) return x.remove(); const s = getComputedStyle(x); x.style.overflow = 'clip'; x.animate([{ height: s.height, opacity: 1 }, { height: '0px', paddingTop: 0, paddingBottom: 0, marginTop: 0, marginBottom: 0, opacity: 0 }], { duration: 200, easing: MV.curba }).finished.then(() => x.remove(), () => x.remove()); }
function mvCurge(x, de, la, pune) {   // de la o cifră la alta; ultima valoare e mereu cea adevărată
  const t0 = performance.now(), pas = t => { if (!x.isConnected || x.mvLa !== la) return; const k = Math.min((t - t0) / MV.cifra, 1); pune(k === 1 ? la : de + (la - de) * (1 - (1 - k) ** 3), k === 1); if (k < 1) requestAnimationFrame(pas); }; x.mvLa = la; pune(de, false); requestAnimationFrame(pas);
}
// Cifre care curg: html are <b data-n="valoarea">textul</b>. Se compară cu cifra cu aceeași cheie (data-nk) sau de pe același loc, chiar dacă era încă în drum.
function mvCifre(el, html, scrie) { const v = mvCifreTine(el); el.innerHTML = html; mvCifrePorneste(el, v, scrie); }
// Aceleași cifre, când ecranul îl pune altcineva (mvPune): întâi se țin, apoi pornesc.
const mvNk = (x, i) => x.dataset.nk || String(i), mvCifreTine = el => new Map([...el.querySelectorAll('[data-n]')].map((x, i) => [mvNk(x, i), x.mvV ?? +x.dataset.n]));
function mvCifrePorneste(el, v, scrie) {
  if (!mvDa()) return; let merg = 0;
  [...el.querySelectorAll('[data-n]')].forEach((x, i) => { const la = +x.dataset.n, t = x.textContent, de = v.get(mvNk(x, i)); if (de == null || Number.isNaN(de) || de === la) return; merg++; el.setAttribute('aria-busy', 'true');
    mvCurge(x, de, la, (n, gata) => { x.mvV = n; x.textContent = gata ? t : scrie(Math.round(n)); if (gata && !--merg) el.removeAttribute('aria-busy'); }); });
}
// Pagina nouă urcă lin; aceeași pagină reîncărcată rămâne pe loc.
let MV_PAG = ''; function mvPagina(a) { const alta = MV_PAG !== a; MV_PAG = a; if (!alta || !mvDa()) return; const m = document.querySelector('#view .meniu-cont') || document.querySelector('#view'); for (const x of m.children) if (!x.matches('.band')) mvIntra(x); }
// Semaforul: un punct și cuvântul lui. Culoarea nu spune niciodată singură ceva.
const mvSemafor = (stare, text, cheie = '') => `<p class="smf" data-s="${stare}" ${cheie ? `data-mv="${cheie}"` : ''}><i aria-hidden="true"></i><span>${text}</span></p>`;
