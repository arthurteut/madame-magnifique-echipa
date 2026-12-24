// ---------- Calendar ----------
// O săptămână sus și lista unei zile: turele mele, agenda, evenimentele, comenzile și livrările. Fiecare rând duce la pagina lui.
// Cine ce vede hotărăsc funcțiile din bază (cmd_zi, liv_zi, evenimente_lista, agenda_zi), ca pe paginile existente.
const calUrl = zi => '#/calendar?zi=' + zi;
function viewCalendar(params) {
  const azi = ziLocala(), zi = /^\d{4}-\d{2}-\d{2}$/.test(params.zi || '') && !isNaN(new Date(params.zi + 'T12:00:00Z')) ? params.zi : azi, luni = luniDin(zi), zile = [...Array(7).keys()].map(i => plusZile(luni, i));
  setTimeout(() => incarcaCalendar(zi, zile), 0);
  return `<section class="band ac-band fara"><div class="wrap"><div><span class="eyebrow">Ture, comenzi, evenimente</span><h1 class="ac-salut">Calendar</h1></div></div></section><section class="ac cal" id="cal"><div class="cal-sus"><a href="${calUrl(plusZile(zi, -7))}" aria-label="Săptămâna dinainte">‹</a><h2>${esc(zi === azi ? 'Azi, ' + ziUman(zi) : ziUman(zi))}</h2><a href="${calUrl(plusZile(zi, 7))}" aria-label="Săptămâna următoare">›</a></div>
    <nav class="cal-zile" aria-label="Zilele săptămânii">${zile.map((z, i) => `<a href="${calUrl(z)}" data-zi="${z}" class="${z === zi ? 'on' : ''} ${z === azi ? 'azi' : ''}" ${z === zi ? 'aria-current="date"' : ''} aria-label="${esc(ziUman(z))}"><span>${ZI_SCURT[i]}</span><b>${+z.slice(8)}</b><i></i></a>`).join('')}</nav>
    ${zi !== azi ? `<p><a class="ac-btn2" href="#/calendar">Înapoi la azi</a></p>` : ''}<div id="calCorp" aria-live="polite"><p class="ac-text">Se încarcă…</p></div></section>`;
}
// Sarcinile agendei care cad în ziua aleasă. Pentru alte zile se știu doar cele programate, plus cele zilnice cu oră.
function calAgenda(sarcini, zi, azi) {
  const dow = (new Date(zi + 'T12:00:00Z').getUTCDay() + 6) % 7 + 1, nr = +zi.slice(8), ultima = +plusZile(plusZile(zi.slice(0, 8) + '01', 31).slice(0, 8) + '01', -1).slice(8);
  return (sarcini || []).filter(t => t.activ).map(t => {
    const pl = t.plan || {}, data = (t.date || []).find(d => d.zi === zi), ora = (data && data.ora) || pl.ora || t.ora || '', zl = pl.zi_luna || t.zi_luna;
    const programata = !!data || (t.ritm === 'saptamanal' && ((pl.zile || []).length ? pl.zile.includes(dow) : t.zi_sapt === dow)) || (t.ritm === 'lunar' && zl && Math.min(zl, ultima) === nr) || (t.ritm === 'zilnic' && !!ora);
    const acum = zi === azi && (t.stare === 'azi' || t.stare === 'intarziata' || t.bifat_azi);
    return programata || acum ? { t, ora, gata: zi === azi && (t.bifat_azi || t.stare === 'gata') } : null;
  }).filter(Boolean);
}
async function incarcaCalendar(zi, zile) {
  const box = document.getElementById('calCorp'); if (!box) return;
  const azi = ziLocala(), greseli = [], un = p => p.then(r => { if (r.error) throw r.error; return r.data; }).catch(e => { console.error('Calendar:', e); greseli.push(e); return null; });
  const mag = D.spatii.filter(s => s.tip === 'magazin'), loc = (mag.find(s => s.id === locCurenta()) || mag[0] || {}).id, de = zile[0], pana = zile[6];
  const [ture, ev, cmd, liv, cz, ag] = await Promise.all([un(SB.from('shifts').select('*').eq('user_id', SB_USER_ID).gte('day', de).lte('day', pana).order('day').order('starts')),
    un(SB.rpc('evenimente_lista', { p_de: de, p_pana: pana })), un(SB.rpc('cmd_zi', { p_zi: zi })), un(SB.rpc('liv_zi', { p_zi: zi })), un(SB.rpc('cmd_zile', { p_de: de, p_pana: pana })),
    AGENDA_AM && loc ? un(SB.rpc('agenda_zi', { p_space: loc })) : null]);
  if (document.getElementById('calCorp') !== box) return;
  const E = ((ev && ev.evenimente) || []).filter(x => !x.anulat), are = new Set([...(ture || []).map(t => t.day), ...E.map(x => x.zi), ...(cz || []).map(z => z.zi)]);
  document.querySelectorAll('.cal-zile [data-zi]').forEach(a => a.classList.toggle('are', are.has(a.dataset.zi)));
  const dupaOra = (a, b) => (a.ora ? 0 : 1) - (b.ora ? 0 : 1) || String(a.ora).localeCompare(String(b.ora));
  const rand = r => `<a class="ac-rand" href="${esc(r.h)}"><span class="cal-ora">${esc(r.ora || '')}</span><b>${esc(r.t)}${r.sub ? `<small>${esc(r.sub)}</small>` : ''}</b></a>`;
  const LIM = 12, grup = (titlu, l, toate) => l.length ? `<section class="cal-grup"><h2 class="ac-et">${titlu}</h2><div class="ac-lista">${l.sort(dupaOra).slice(0, LIM).map(rand).join('')}${l.length > LIM ? `<a class="ac-rand" href="${toate}"><b>Vezi toate (${l.length})</b></a>` : ''}</div></section>` : '';
  const oraScurta = x => (acOraDin(x) || (x ? String(x).slice(0, 14) : ''));
  const html = grup('Tura mea', (ture || []).filter(t => t.day === zi).map(t => ({ ora: hm(t.starts), t: `${numeLoc(t.space_id)}, până la ${hm(t.ends)}`, sub: [t.opens ? 'deschizi' : '', t.closes ? 'închizi' : '', t.note].filter(Boolean).join(' · '), h: zi === azi ? '#/tura' : '#/orarul-meu' })), '#/orarul-meu')
    + grup('Agenda', calAgenda(ag && ag.sarcini, zi, azi).map(x => ({ ora: x.ora, t: x.t.titlu, sub: x.gata ? 'făcut' : x.t.stare === 'intarziata' && zi === azi ? 'în urmă' : '', h: '#/agenda?s=' + enc(loc) })), '#/agenda?s=' + enc(loc))
    + grup('Evenimente', E.filter(x => x.zi === zi).map(x => ({ ora: x.ora_start, t: x.titlu, sub: [x.loc, x.eu ? 'ești în echipă' : ''].filter(Boolean).join(' · '), h: '#/evenimente?e=' + x.id })), '#/evenimente')
    + grup('Comenzi', ((cmd && cmd.comenzi) || []).filter(c => c.stare !== 'anulata').map(c => ({ ora: oraScurta(c.ora), t: cmdCine(c), sub: `${CMD_FEL_SCURT[c.fel]} · ${cmdStare(c)[0].toLowerCase()}`, h: cmdUrl(zi, 'comenzi', '&c=' + c.id) })), cmdUrl(zi))
    + grup('Livrări', ((liv && liv.livrari) || []).filter(l => l.stare !== 'anulata').map(l => ({ ora: oraScurta(l.ora), t: livTitlu(l), sub: [LIV_STARE[l.stare].toLowerCase(), l.sofer || (l.stare === 'de_facut' ? 'fără șofer' : '')].filter(Boolean).join(' · '), h: livUrl(zi, '&l=' + l.id) })), livUrl(zi));
  box.innerHTML = (greseli.length ? `<p class="ac-stare ac-atent">${navigator.onLine ? 'O parte din calendar nu s-a putut încărca.' : 'Fără internet: calendarul nu e complet.'}</p>` : '') + (html || (greseli.length ? '' : `<article class="ac-card"><h2 class="ac-titlu">Nimic în ziua asta</h2><p class="ac-text">Turele, evenimentele, comenzile și livrările apar aici singure.</p></article>`));
}
