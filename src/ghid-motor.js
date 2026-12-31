// ---------- Ghidul rolului: cuvintele și grupele ----------
// Funcții pure, fără pagină: node tools/banc/test_ghid.js. Textele, rolurile și oamenii vin din bază (ghidul_meu, migrarea 0078); aici numai se aranjează.
const GH_ROL = { GM: 'Conducere', AE: 'Asistent executiv', CB2B: 'B2B și evenimente', RL: 'Responsabil de locație', SP: 'Șef de secție', DP: 'Coordonator producție', GD: 'Depozit', LOG: 'Logistică', EC: 'Contabilitate', ADM: 'Administrativ', V: 'Vânzător', BAR: 'Barista', 'PP + B': 'Artizan', BRT: 'Brutar' };
const GH_FEL = [['regula', 'Regula de aur', 1], ['fac', 'Ce fac', 5], ['raspund', 'Răspund de', 5], ['anunt', 'Pe cine anunț', 7]], GH_PLIN = 7;
const ghRol = (cod, nume) => GH_ROL[cod] || nume || cod, ghUnic = L => [...new Set(L.filter(Boolean))];
const ghCrede = x => String(x || '').replace(/de_stabilit/g, 'de stabilit');
const ghSau = L => L.length < 2 ? L.join('') : L.slice(0, -1).join(', ') + ' sau ' + L[L.length - 1];
// Doi oameni cu aceeași funcție, fără loc: ajunge unul. Altfel se văd toți, fiecare cu locul lui.
function ghNume(oameni) {
  const n = oameni.map(o => String(o.nume || '').split(' ')[0] + (o.loc ? ` (${o.loc})` : ''));
  return new Set(oameni.map(o => o.cod)).size === 1 && !oameni.some(o => o.loc) ? ghSau(n) : n.join(', ');
}
const ghFunctii = oameni => ghUnic(oameni.map(o => ghRol(o.cod, o.functie))).join(' · ');
const ghCand = x => [x.cand, x.cat].filter(Boolean).map(ghCrede).join(' · ');
// Lista lungă ține la vedere rolul de bază; restul stă strâns la „Când lucrez ca…”.
function ghGrupe(L) {
  const sus = L.filter(x => x.principal), alt = L.filter(x => !x.principal);
  if (!alt.length || !sus.length || L.length <= GH_PLIN) return { sus: L, alt: [], titlu: '' };
  return { sus, alt, titlu: 'Când lucrez ca ' + ghSau(ghUnic(alt.map(x => { const r = ghRol(x.cod, x.rol); return /^B2B/.test(r) ? r : r.toLocaleLowerCase('ro'); }))) };
}
// Rândul scris de conducere, înainte să plece: ce lipsește, spus pe scurt.
function ghLipsa(r) {
  if (String(r.text || '').trim().length < 5) return r.fel === 'anunt' ? 'Scrie situația.' : 'Scrie textul.';
  if ((r.fel === 'fac' || r.fel === 'raspund') && [r.cand, r.cat, r.verificare].some(x => !String(x || '').trim())) return 'Completează când, cât și cum se verifică.';
  if (r.fel === 'anunt' && !(r.catre || []).length) return 'Alege pe cine anunță.';
  return '';
}
if (typeof module !== 'undefined') module.exports = { ghRol, ghNume, ghFunctii, ghCand, ghGrupe, ghLipsa };
