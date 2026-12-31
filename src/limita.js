// ---------- Ora-limită B2B (#/limita-b2b): șeful secției sau biroul B2B propune, conducerea aprobă la #/b2b ----------
let LM = [];      // secțiile pentru care omul poate propune; gol = fără migrarea 0098 sau fără drept
const lmVerifica = async () => { LM = await SB.rpc('cmd_limite_mele', {}).then(r => (r.error || !Array.isArray(r.data) ? [] : r.data), () => []); };
const lmVede = () => !!ME && LM.length > 0, lmInapoi = () => fbVede() && !cbVede() ? '#/fabrica?t=plan' : '#/b2b';
const lmRand = sectie => { const x = LM.find(s => s.sectie === sectie); return x ? `<a class="ac-rand" href="#/limita-b2b?s=${enc(sectie)}"><b>Ora-limită B2B<small>${esc(lmText(x))}</small></b></a>` : ''; };
function viewLimita(params) {
  const x = LM.find(s => s.sectie === params.s), L = (x ? [x] : LM).map(s => ({ id: s.sectie, nume: s.nume })); psIncepe('limita', { locuri: L, loc: L[0].id }); setTimeout(() => psArata(), 0);
  return `${acBanda('Ora-limită B2B', '<p class="ac-unde" id="psSus"></p>', 'h1')}<div class="ac"><div class="ac-bloc" id="ps"></div></div>`;
}
async function lmTrimite(s) {
  await cuTimp(clCheama('cmd_limita_propune', { p_sectie: s.v.loc || s.loc, p_zile: +s.v.zile, p_ora: s.v.ora })); psUita('limita'); s.v = {}; toast('Ora a plecat la aprobat.'); await lmVerifica(); if (PS === s && document.getElementById('ps')) location.hash = lmInapoi();
}
