// ===== Done cu poză (migrarea 0092) =====
// Baza spune care pași cer poză. La ei, Done deschide camera, iar bifa pleacă împreună cu poza; nu apare încă un buton.
// Poza rămâne în telefon până se salvează: la reluare nu se face din nou. Fără migrare sau cu regula oprită, nimic nu se schimbă.
const PZ = { da: new Set(), stiut: new Set(), poze: new Map() };
async function pzAfla(texte) {
  const noi = [...new Set(texte)].filter(t => t && !PZ.stiut.has(t)); if (!noi.length) return;
  try { const { data, error } = await SB.rpc('pasi_cu_poza', { p_texte: noi }); if (error) throw error; noi.forEach(t => PZ.stiut.add(t)); (data || []).forEach(t => PZ.da.add(t)); }
  catch (e) { if (!faraSemnal(e)) noi.forEach(t => PZ.stiut.add(t)); }
}
const pzCere = t => PZ.da.has(t);
const pzAlege = () => new Promise(gata => {
  const i = document.createElement('input'); i.type = 'file'; i.accept = 'image/*'; i.capture = 'environment'; i.hidden = true; i.dataset.pz = '';
  const inchide = f => { i.remove(); gata(f || null); };
  i.addEventListener('change', () => inchide(i.files[0])); i.addEventListener('cancel', () => inchide(null)); document.querySelectorAll('[data-pz]').forEach(x => x.remove()); document.body.appendChild(i); i.click();
});
// Se cheamă direct din atingere, altfel telefonul nu deschide camera.
async function pzCuPoza(cheie, text, fa) {
  if (!pzCere(text)) return fa();
  if (!PZ.poze.has(cheie)) { const f = await pzAlege(); if (!f) return; PZ.poze.set(cheie, { f, cale: '' }); }
  return fa(cheie);
}
// Întoarce calea pozei. Încărcată o dată, nu se mai încarcă la reluare.
async function pzUrca(cheie, loc) { const p = PZ.poze.get(cheie); if (!p) return ''; if (!p.cale) p.cale = await stdUrca(p.f, `pasi/${loc}`, lgCheie()); return p.cale; }
const pzGata = cheie => PZ.poze.delete(cheie);
// Regula pornită cât pagina era deschisă: baza refuză, iar la apăsarea următoare se deschide camera.
const pzRefuz = (e, text, cheie) => { if (/cere o poză/.test((e && e.message) || '')) { PZ.da.add(text); PZ.poze.delete(cheie); } };
