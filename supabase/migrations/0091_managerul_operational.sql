-- 0091 · Managerul operațional: rutina la ora ei, abaterile care se repetă, fiecare lucru dus la capăt, progresul pe rol.
-- Aplicată pe live la 31.12.2026, oprită. Pornește singură la 07.01.2027 (horeca.parametri, urmarire_pornita, valabil_de_la); se oprește cu valoarea 0.
-- Nu ține o a doua stare: fiecare modul își închide singur lucrul, aici doar se citește, se amintește și se urcă la conducere.
-- Termenele (termen_ore.*) și pragurile de culoare (progres_verde_pct, progres_galben_pct) lipsesc intenționat: fără valoare, răspunsul este „de_stabilit”.
begin;

-- ===== 1. Singura tabelă nouă: jurnalul. Numai se adaugă. Blocat, deblocat, urcat la conducere. =====
create table horeca.urmarire_jurnal (
  id bigint generated always as identity primary key,
  organization_id uuid not null references horeca.organizations(id),
  fel text not null, sursa_id text not null,
  fapta text not null check (fapta in ('blocat', 'deblocat', 'escaladat_termen', 'escaladat_blocat', 'escaladat_abatere')),
  motiv text not null default '', de uuid references public.profiles(user_id), la timestamptz not null default now(),
  check (fapta <> 'blocat' or length(btrim(motiv)) >= 3));
create index urmarire_jurnal_lucru on horeca.urmarire_jurnal (organization_id, fel, sursa_id, id desc);
alter table horeca.urmarire_jurnal enable row level security;   -- fără politici: se citește și se scrie numai prin funcții
revoke all on horeca.urmarire_jurnal from public, anon, authenticated;

create function horeca.urmarire_pornita(p_org uuid) returns boolean language sql stable security definer set search_path to '' as $f$
  select horeca.parametru(p_org, 'urmarire_pornita', (now() at time zone 'Europe/Bucharest')::date, 0) = 1 $f$;
-- Fără valoare confirmată întoarce null, iar lucrul nu se declară depășit.
create function horeca.termen_ore(p_org uuid, p_fel text, p_de timestamptz) returns timestamptz language sql stable security definer set search_path to '' as $f$
  select p_de + make_interval(mins => (60 * horeca.parametru(p_org, 'termen_ore.' || p_fel, (now() at time zone 'Europe/Bucharest')::date, null))::int) $f$;

-- ===== 2. Pașii săriți sau întârziați, azi. Locațiile închise nu apar (checklist_pasi le scoate). Închiderea are o oră după program, ca în verifica_ture: se face după ce pleacă ultimul client. =====
create function horeca.pasi_in_urma(p_org uuid, p_acum timestamptz default now())
returns table (locatie_id text, space_id text, zi date, cheie text, fel text, rol text, titlu text, idx int, pas text, termen timestamptz, sarit boolean, intarziat boolean)
language sql stable security definer set search_path to '' as $f$
  with p as materialized (select * from horeca.checklist_pasi(p_org, p_acum)),
  x as (select p.*, exists (select 1 from p q where q.locatie_id = p.locatie_id and q.cheie = p.cheie and q.idx > p.idx and q.status is not null and q.termen is not distinct from p.termen) as s,
      coalesce(p_acum > p.termen + make_interval(mins => case when p.fel = 'inchidere' and p.termen = p.termen_fisa then 60 else horeca.parametru(p_org, 'alerta_prag_min', p.zi, 15)::int end), false) as i from p where p.status is null)
  select x.locatie_id, x.space_id, x.zi, x.cheie, x.fel, x.rol, x.titlu, x.idx, x.t, x.termen, x.s, x.i from x where x.s or x.i $f$;

-- Cine este în tură și ține fișa: rolul ei; la fișa locației, cine deschide sau închide, altfel toți cei pontați. Aceeași regulă ca la mementoul dinainte de termen.
create function horeca.fisa_cui(p_space text, p_zi date, p_fel text, p_rol text, p_acum timestamptz) returns uuid[] language sql stable security definer set search_path to '' as $f$
  with c as (select distinct k.user_id from public.clockings k join public.profiles p on p.user_id = k.user_id and p.active
    where k.space_id = p_space and k.clock_in >= p_zi::timestamp at time zone 'Europe/Bucharest' and k.clock_in <= p_acum and (k.clock_out is null or k.clock_out > p_acum))
  select case when p_rol <> '' then (select array_agg(user_id) from c where p_rol in (select public.rolurile_omului(c.user_id)))
    else coalesce((select array_agg(user_id) from c where p_fel in ('deschidere', 'inchidere') and exists (select 1 from public.shifts t where t.user_id = c.user_id and t.space_id = p_space and t.day = p_zi and case p_fel when 'deschidere' then t.opens else t.closes end)),
      (select array_agg(user_id) from c)) end $f$;

-- Un singur mesaj pe fișă și pe zi, după termen, numai celor în tură. Conducerea nu primește nimic de aici.
create function horeca.memento_in_urma(p_org uuid, p_acum timestamptz default now()) returns int language plpgsql security definer set search_path to '' as $f$
declare f record; oameni uuid[]; n int := 0;
begin
  for f in select x.space_id, x.zi, x.cheie, x.fel, x.rol, x.titlu, count(*)::int cati, (array_agg(x.pas order by x.termen, x.idx))[1] pas from horeca.pasi_in_urma(p_org, p_acum) x
      where x.intarziat and x.termen > p_acum - interval '3 hours' group by 1, 2, 3, 4, 5, 6 loop
    oameni := horeca.fisa_cui(f.space_id, f.zi, f.fel, f.rol, p_acum);
    if oameni is null or not public.o_data('pas-in-urma:' || f.space_id || ':' || f.cheie || ':' || f.zi) then continue; end if;
    insert into public.notifications (user_id, kind, title, body, url, space_id)
      select o, 'memento', public.nume_loc(f.space_id) || ': ' || case when f.cati = 1 then 'un pas așteaptă' else f.cati || ' pași așteaptă' end || ' · ' || f.titlu,
        'Urmează: „' || left(f.pas, 140) || '”. Bifează ce e deja făcut, iar dacă ceva nu se poate, apasă „!”.', '#/acum', f.space_id from unnest(oameni) o;
    n := n + cardinality(oameni);
  end loop;
  return n;
end $f$;

-- ===== 3. Abaterile care se repetă: pași „nu”, pași săriți, produse sub standard. Regula de azi, 3 ori în 14 zile, rămâne și se poate schimba din parametri. =====
create function horeca.abateri_repetate(p_org uuid, p_acum timestamptz default now())
returns table (space_id text, fel text, rol text, fisa text, pas text, ori int, ultima date, motiv text) language sql stable security definer set search_path to '' as $f$
  with p as (select (p_acum at time zone 'Europe/Bucharest')::date azi), k as (select azi, azi - horeca.parametru(p_org, 'abatere_zile', azi, 14)::int de, horeca.parametru(p_org, 'abatere_ori', azi, 3)::int ori from p),
  r as (select r.* from public.checklist_runs r, k where r.day > k.de and r.day <= k.azi and exists (select 1 from horeca.locatii l where l.organization_id = p_org and l.portal_space_id = r.space_id)),
  toate as (
    select r.space_id, 'pas_nefacut'::text fel, coalesce((select d.role_code from public.procedure_docs d where d.id = r.doc_id), case when r.cheie like 'taskuri%' then split_part(r.cheie, ':', 2) end, '') rol, r.title fisa, r.steps -> m.idx ->> 't' pas, r.day zi, m.note nota from r join public.checklist_marks m on m.run_id = r.id and m.status = 'nefacut'
    union all   -- numai zile încheiate: azi, un pas nebifat încă nu este sărit
    select r.space_id, 'pas_sarit', coalesce((select d.role_code from public.procedure_docs d where d.id = r.doc_id), case when r.cheie like 'taskuri%' then split_part(r.cheie, ':', 2) end, ''), r.title, s.j ->> 't', r.day, '' from r cross join lateral jsonb_array_elements(r.steps) with ordinality s(j, nr), k
      where r.day < k.azi and not public.agenda_zi_inchisa(r.space_id, r.day) and not exists (select 1 from public.checklist_marks m where m.run_id = r.id and m.idx = s.nr - 1)
    union all
    select v.space_id, 'standard', '', 'Standardul produsului', d.nume, v.zi, coalesce(v.nota, '') from public.std_verificari v join public.std_produse d on d.id = v.produs_id, k where not v.ok and v.zi > k.de and v.zi <= k.azi
      and exists (select 1 from horeca.locatii l where l.organization_id = p_org and l.portal_space_id = v.space_id))
  select t.space_id, t.fel, min(t.rol), t.fisa, t.pas, count(*)::int, max(t.zi), (array_agg(t.nota order by t.zi desc) filter (where t.nota <> ''))[1]
  from toate t, k group by t.space_id, t.fel, t.fisa, t.pas, k.ori having count(*) >= k.ori $f$;

-- „Firma azi” citește de aici, ca să fie o singură regulă. Răspunsul rămâne același: numai pașii marcați „nu”.
create or replace function horeca.gm_se_repeta(p_org uuid, p_acum timestamptz default now()) returns jsonb language sql stable security definer set search_path to '' as $f$
  select coalesce(jsonb_agg(jsonb_build_object('unde', s.name, 'fisa', a.fisa, 'pas', a.pas, 'ori', a.ori, 'motiv', a.motiv) order by a.ori desc, s.name, a.pas), '[]')
  from horeca.abateri_repetate(p_org, p_acum) a join public.spaces s on s.id = a.space_id where a.fel = 'pas_nefacut' $f$;

-- ===== 4. Ce a rămas deschis, din toate modulele, cu cine are mingea. Când dispare de aici, e închis cu adevărat la sursă. =====
create function horeca.urmarire_deschise(p_org uuid, p_acum timestamptz default now())
returns table (fel text, sursa_id text, space_id text, sectie text, rol text, om uuid, titlu text, deschis_la timestamptz, termen timestamptz, depasit boolean, blocat text, url text)
language plpgsql stable security definer set search_path to '' as $f$
declare azi date := (p_acum at time zone 'Europe/Bucharest')::date;
begin
  return query with loc as (select l.portal_space_id s, l.tip from horeca.locatii l where l.organization_id = p_org and l.portal_space_id is not null),
  brut (fel, sursa_id, space_id, sectie, rol, om, titlu, deschis_la, termen, sigur, url) as (
    -- sarcina cu termen: termenul este sfârșitul zilei hotărâte la dare; ziua din care e deschisă nu se ține în agendă
    select 'sarcina', a.id::text, a.space_id, a.sectie, a.rol, a.pentru, a.titlu, null::timestamptz, (a.termen + 1)::timestamp at time zone 'Europe/Bucharest', false, '#/acum'
      from public.agenda_sarcini a where a.activ and a.ritm = 'o_data' and a.space_id in (select s from loc) and not exists (select 1 from public.agenda_bife b where b.sarcina_id = a.id)
    union all   -- săptămânalul și lunarul magazinului, numai când agenda însăși le spune întârziate
    select 'agenda', a.id || ':' || l.s || ':' || case a.ritm when 'lunar' then to_char(azi, 'YYYY-MM') else to_char(azi, 'IYYY-IW') end, l.s, null, a.rol, null, a.titlu, null, (((public.agenda_stare(a, l.s, azi) ->> 'termen')::date) + 1)::timestamp at time zone 'Europe/Bucharest', true, '#/agenda?s=' || l.s
      from public.agenda_sarcini a join loc l on l.tip = 'magazin' and (a.space_id is null or a.space_id = l.s) where a.activ and a.sectie is null and a.ritm in ('saptamanal', 'lunar') and public.agenda_stare(a, l.s, azi) ->> 'stare' = 'intarziata'
    union all
    select 'semnalare', g.id::text, g.space_id, null, case l.tip when 'laborator' then 'SP' else 'RL' end, null, case when g.privata then 'Semnalare privată' else left(g.text, 120) end, g.created_at,
        horeca.termen_ore(p_org, case when g.urgent then 'semnalare_urgenta' else 'semnalare' end, g.created_at), false, '#/semnalari'
      from public.semnalari g join loc l on l.s = g.space_id where g.status in ('deschisa', 'in_lucru')
    union all   -- pasul marcat „nu”, până când cineva scrie că s-a rezolvat
    select 'pas', r.id || ':' || m.idx, r.space_id, null, case l.tip when 'laborator' then 'SP' else 'RL' end, null, left(r.steps -> m.idx ->> 't', 120), m.at, horeca.termen_ore(p_org, 'pas', m.at), false, '#/echipa'
      from public.checklist_marks m join public.checklist_runs r on r.id = m.run_id join loc l on l.s = r.space_id where m.status = 'nefacut' and r.day > azi - 30
        and not exists (select 1 from public.probleme_rezolvate z where z.run_id = m.run_id and z.idx = m.idx)
    union all
    select 'standard', v.id::text, v.space_id, null, 'RL', null, 'Produs sub standard: ' || d.nume, v.created_at, horeca.termen_ore(p_org, 'standard', v.created_at), false, '#/standarde'
      from public.std_verificari v join public.std_produse d on d.id = v.produs_id join loc l on l.s = v.space_id where not v.ok and v.decizie is null
    union all
    select 'diferenta', x.id::text, l.space_id, null, 'RL', null, 'Diferență la marfă: ' || coalesce(x.produs, x.fel), x.la, horeca.termen_ore(p_org, 'diferenta', x.la), false, '#/marfa'
      from public.log_diferente x join public.livrari l on l.id = x.livrare_id where x.organization_id = p_org and x.lamurit_la is null
    union all
    select 'bon_corectie', b.id::text, o.portal_space_id, null, 'EC', null, 'Bon de corecție: ' || b.raport, b.creat_la, horeca.termen_ore(p_org, 'bon_corectie', b.creat_la), false, '#/contabilitate'
      from horeca.bonuri_corectie b left join horeca.locatii o on o.organization_id = p_org and o.id = b.locatie_id where b.organization_id = p_org and b.rezolvat_la is null
    union all
    select 'alerta', c.id::text, o.portal_space_id, null, case o.tip when 'laborator' then 'SP' else 'RL' end, null, left(c.titlu, 120), c.detectata_la, horeca.termen_ore(p_org, 'alerta', c.detectata_la), false, '#/acum'
      from horeca.alerte_checklist c join horeca.locatii o on o.organization_id = p_org and o.id = c.locatie_id where c.organization_id = p_org and c.rezolvata_la is null)
  select b.fel, b.sursa_id, b.space_id, b.sectie, b.rol, b.om, b.titlu, b.deschis_la, b.termen, b.sigur or coalesce(p_acum >= b.termen, false), j.motiv, b.url from brut b
    left join lateral (select case when x.fapta = 'blocat' then x.motiv end motiv from horeca.urmarire_jurnal x where x.organization_id = p_org and x.fel = b.fel and x.sursa_id = b.sursa_id and x.fapta in ('blocat', 'deblocat') order by x.id desc limit 1) j on true;
  -- închiderea de zi (0090), dacă există: starea și termenul sunt ale ei; de aici nu iese nicio sumă și niciun motiv
  if to_regprocedure('horeca.casa_deschise(uuid)') is not null then
    return query execute $q$ select 'casa_' || c.fel, c.id::text, c.space_id, null::text, c.rol, null::uuid,
        case c.fel when 'pv' then 'Proces-verbal la închiderea zilei ' else 'Închiderea zilei ' end || to_char(c.zi, 'DD.MM'), c.deschis_la::timestamptz, c.termen::timestamptz, coalesce(c.depasit, false),
        (select case when x.fapta = 'blocat' then x.motiv end from horeca.urmarire_jurnal x where x.organization_id = $1 and x.fel = 'casa_' || c.fel and x.sursa_id = c.id::text and x.fapta in ('blocat', 'deblocat') order by x.id desc limit 1),
        case c.rol when 'EC' then '#/contabilitate' else '#/agenda' end from horeca.casa_deschise($1) c $q$ using p_org;
  end if;
end $f$;

-- Cine poate închide lucrul: omul numit, altfel rolul, în magazinul sau secția lui.
create function horeca.urmarire_cui(p_rol text, p_space text, p_sectie text, p_om uuid) returns setof uuid language sql stable security definer set search_path to '' as $f$
  select p.user_id from public.profiles p where p.active and case when p_om is not null then p.user_id = p_om
    when p_sectie is not null then p.role_code = 'SP' and p_sectie = any (public.cmd_sectiile_omului(p.user_id))
    when p_rol = 'RL' then p.role_code = 'RL' and exists (select 1 from public.profile_spaces s where s.user_id = p.user_id and s.space_id = p_space)
    when p_rol = 'SP' then p.role_code = 'SP' and exists (select 1 from public.cmd_sectii c where c.space_id = p_space and c.cod = any (public.cmd_sectiile_omului(p.user_id)))
    else p.role_code = p_rol end $f$;

-- Liber azi? Cine are ture în orar: fără tură și fără pontaj azi; trainingul nu e tură de lucru. Cine are tipar în fabrică: zilele lui. Restul (birou): sâmbătă, duminică și zilele în care firma e închisă.
create function horeca.e_liber(p_om uuid, p_zi date) returns boolean language sql stable security definer set search_path to '' as $f$
  select case when exists (select 1 from public.clockings c where c.user_id = p_om and (c.clock_in at time zone 'Europe/Bucharest')::date = p_zi) then false
    when exists (select 1 from public.shifts t where t.user_id = p_om and t.day between p_zi - 30 and p_zi + 7) then not exists (select 1 from public.shifts t where t.user_id = p_om and t.day = p_zi and not t.fara_pontaj)
    when exists (select 1 from public.fabrica_tipar f where f.user_id = p_om) then not exists (select 1 from public.fabrica_tipar f where f.user_id = p_om and extract(isodow from p_zi)::int = any (f.zile))
    else extract(isodow from p_zi) > 5 or exists (select 1 from horeca.zile_program z where z.zi = p_zi and z.locatie_id is null and z.stare = 'inchis') end $f$;

-- Un singur mesaj de om pe zi, cu tot ce a trecut de termen la el.
create function horeca.memento_termene(p_org uuid, p_acum timestamptz default now()) returns int language plpgsql security definer set search_path to '' as $f$
declare azi date := (p_acum at time zone 'Europe/Bucharest')::date; r record; n int := 0;
begin
  for r in select u.id, count(*)::int cate, (array_agg(d.titlu order by d.termen nulls last))[1] prima, (array_agg(d.url order by d.termen nulls last))[1] url
      from horeca.urmarire_deschise(p_org, p_acum) d cross join lateral horeca.urmarire_cui(d.rol, d.space_id, d.sectie, d.om) u(id) where d.depasit and d.blocat is null group by u.id loop
    if horeca.e_liber(r.id, azi) or not public.o_data('termene:' || r.id || ':' || azi) then continue; end if;
    insert into public.notifications (user_id, kind, title, body, url) values (r.id, 'memento', case when r.cate = 1 then 'Un lucru a trecut de termen' else r.cate || ' lucruri au trecut de termen' end,
      '„' || left(r.prima, 140) || '”. Închide-l sau scrie ce te blochează.', r.url);
    n := n + 1;
  end loop;
  return n;
end $f$;

-- ===== 5. La conducere: un rând de locație în digestul de la 18:00, numai cu ce e nou. Niciodată roșu: motivele roșii rămân cele trei din horeca.motiv_rosu. =====
create function horeca.urmarire_escaladeaza(p_org uuid, p_acum timestamptz default now()) returns int language plpgsql security definer set search_path to '' as $f$
declare azi date := (p_acum at time zone 'Europe/Bucharest')::date; r record; n int := 0;
begin
  perform pg_advisory_xact_lock(hashtextextended('urmarire:' || p_org, 0));
  for r in
    with nou as (
      select coalesce(c.nume, public.nume_loc(d.space_id), 'Birou') unde, d.fel, d.sursa_id, k.fapta, d.titlu, d.termen from horeca.urmarire_deschise(p_org, p_acum) d left join public.cmd_sectii c on c.cod = d.sectie
        cross join lateral (values ('escaladat_termen', d.depasit), ('escaladat_blocat', d.blocat is not null)) k(fapta, da) where k.da
      union all select public.nume_loc(a.space_id), 'abatere', md5(concat_ws('|', a.space_id, a.fel, a.fisa, a.pas)) || ':' || to_char(azi, 'IYYY-IW'), 'escaladat_abatere', a.pas, null from horeca.abateri_repetate(p_org, p_acum) a),
    ramas as (select * from nou where not exists (select 1 from horeca.urmarire_jurnal j where j.organization_id = p_org and j.fel = nou.fel and j.sursa_id = nou.sursa_id and j.fapta = nou.fapta
        and not (nou.fapta = 'escaladat_blocat' and exists (select 1 from horeca.urmarire_jurnal q where q.organization_id = p_org and q.fel = nou.fel and q.sursa_id = nou.sursa_id and q.fapta = 'blocat' and q.id > j.id)))),   -- blocat din nou = noutate
    scris as (insert into horeca.urmarire_jurnal (organization_id, fel, sursa_id, fapta, la) select distinct p_org, fel, sursa_id, fapta, p_acum from ramas returning 1)
    select unde, count(*) filter (where fapta = 'escaladat_termen')::int t, count(*) filter (where fapta = 'escaladat_blocat')::int b, count(*) filter (where fapta = 'escaladat_abatere')::int a,
      (array_agg(titlu order by fapta = 'escaladat_abatere', fapta, termen nulls last))[1] prima, (select count(*) from scris) from ramas group by unde
  loop
    perform horeca.semnal(p_org, 'warning', r.unde, 'urmarire', azi::text, concat_ws(', ', case when r.t > 0 then r.t || ' peste termen' end, case when r.b > 0 then r.b || case when r.b = 1 then ' blocat' else ' blocate' end end,
      case when r.a > 0 then r.a || case when r.a = 1 then ' abatere repetată' else ' abateri repetate' end end) || '. Prima: „' || left(r.prima, 120) || '”.', p_acum);
    n := n + 1;
  end loop;
  return n;
end $f$;

create function public.urmarire_la_ora(p_acum timestamptz default now()) returns void language plpgsql security definer set search_path to '' as $f$
declare ora time := (p_acum at time zone 'Europe/Bucharest')::time; azi date := (p_acum at time zone 'Europe/Bucharest')::date; o record;
begin
  for o in select id from horeca.organizations where activa and horeca.are_portal(id) and horeca.urmarire_pornita(id) loop
    begin   -- o greșeală aici nu oprește restul
      perform horeca.memento_in_urma(o.id, p_acum);
      if ora >= '10:00' and ora < '20:00' then perform horeca.memento_termene(o.id, p_acum); end if;
      if ora >= '17:45' and ora < '18:00' and public.o_data('urmarire:' || o.id || ':' || azi) then perform horeca.urmarire_escaladeaza(o.id, p_acum); end if;
    exception when others then raise warning 'urmarire_la_ora %: %', o.id, sqlerrm; end;
  end loop;
end $f$;

-- Cu gm_fara_pasi = 1, conducerea nu mai primește pe loc fiecare pas nefăcut și fiecare întârziere; ce contează ajunge în digest. Fără parametru, totul rămâne ca azi.
do $$ declare f text := pg_get_functiondef('public.notificari_conducere()'::regprocedure); v text := '  if new.kind in (''fisa_gata'',';
begin
  if (length(f) - length(replace(f, v, ''))) <> length(v) then raise exception 'notificari_conducere s-a schimbat între timp. Se verifică înainte de rulare.'; end if;
  execute replace(f, v, '  if new.kind in (''pas_nefacut'', ''problema'', ''intarziere'') and horeca.parametru(public.cmag_org(), ''gm_fara_pasi'', current_date, 0) = 1 then return null; end if;' || chr(10) || v);
end $$;

-- ===== 6. Ce vede fiecare din urmărire. GM: numai depășit sau blocat. Ceilalți: numai ce au ei de închis. =====
create function public.urmarirea_mea() returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare o uuid := public.cmag_org(); gm boolean := public.my_role() = 'GM';
begin
  if not public.is_member() then raise exception 'Contul nu este activ.' using errcode = '42501'; end if;
  return jsonb_build_object('pornita', horeca.urmarire_pornita(o), 'lucruri', coalesce((select jsonb_agg(jsonb_build_object('fel', d.fel, 'id', d.sursa_id, 'unde', coalesce(c.nume, public.nume_loc(d.space_id)), 'rol', d.rol, 'titlu', d.titlu, 'deschis_la', d.deschis_la,
      'termen', coalesce(to_jsonb(d.termen), case when d.depasit then 'null' else '"de_stabilit"' end::jsonb), 'depasit', d.depasit, 'blocat', case when gm and d.fel like 'casa_%' and d.blocat is not null then 'blocat' else d.blocat end, 'url', d.url) order by d.depasit desc, d.termen nulls last, d.deschis_la)
    from horeca.urmarire_deschise(o) d left join public.cmd_sectii c on c.cod = d.sectie
    where case when gm then d.depasit or d.blocat is not null else auth.uid() in (select horeca.urmarire_cui(d.rol, d.space_id, d.sectie, d.om)) end), '[]'));
end $f$;

create function public.urmarire_blocat(p_fel text, p_id text, p_blocat boolean, p_motiv text default '') returns void language plpgsql security definer set search_path to '' as $f$
declare o uuid := public.cmag_org(); d record;
begin
  perform pg_advisory_xact_lock(hashtextextended('urmarire:' || o, 0));
  select * into d from horeca.urmarire_deschise(o) x where x.fel = p_fel and x.sursa_id = p_id;
  if not found then raise exception 'Lucrul acesta este deja închis.'; end if;
  if not public.is_member() or not auth.uid() in (select horeca.urmarire_cui(d.rol, d.space_id, d.sectie, d.om)) then raise exception 'Lucrul acesta îl ține alt coleg.' using errcode = '42501'; end if;
  if p_blocat and length(btrim(coalesce(p_motiv, ''))) < 3 then raise exception 'Scrie pe scurt ce te blochează.'; end if;
  if p_blocat = (d.blocat is not null) and (not p_blocat or d.blocat = btrim(p_motiv)) then return; end if;   -- a doua apăsare nu schimbă nimic
  insert into horeca.urmarire_jurnal (organization_id, fel, sursa_id, fapta, motiv, de) values (o, p_fel, p_id, case when p_blocat then 'blocat' else 'deblocat' end, left(btrim(coalesce(p_motiv, '')), 200), auth.uid());
  if p_fel not like 'casa_%' then perform public.act(auth.uid(), d.space_id, 'sarcina', case when p_blocat then 'a scris că este blocat: ' else 'a deblocat: ' end || d.titlu, d.url); end if;   -- închiderea de zi nu intră în jurnalul citit de alții
end $f$;

-- ===== 7. Progresul săptămânii. Fără notă unică inventată: fiecare parte are făcut / total, iar culoarea apare numai cu praguri confirmate. =====
create function horeca.progres_culoare(p_org uuid, p_fapte jsonb) returns text language sql stable security definer set search_path to '' as $f$
  with p as (select horeca.parametru(p_org, 'progres_verde_pct', current_date, null) v, horeca.parametru(p_org, 'progres_galben_pct', current_date, null) g),
  x as (select min(100.0 * (e.value ->> 'facut')::numeric / (e.value ->> 'total')::numeric) m from jsonb_each(p_fapte) e where jsonb_typeof(e.value) = 'object' and (e.value ->> 'total')::int > 0)
  select case when x.m is null then 'fara_date' when p.v is null or p.g is null then 'de_stabilit' when x.m >= p.v then 'verde' when x.m >= p.g then 'galben' else 'rosu' end from p, x $f$;

-- Rutina: fișa de deschidere sau închidere a zilelor în care omul era trecut să o facă, gata la termen (închiderea, în ora de după program). Zilele închise și turele fără pontaj nu se numără.
create function horeca.progres_rutina(p_de date, p_acum timestamptz) returns table (user_id uuid, space_id text, zi date, tip text, la_timp boolean) language sql stable security definer set search_path to '' as $f$
  select t.user_id, t.space_id, t.day, k.tip, r.finished_at is not null and (r.due_at is null or r.finished_at <= r.due_at + case k.tip when 'inchidere' then interval '60 minutes' else interval '0' end)
  from public.shifts t cross join (values ('deschidere'), ('inchidere')) k(tip)
  join lateral (select d.id from public.procedure_docs d where d.space_id = t.space_id and d.procedure_code is null and d.role_code is null and d.source_file ilike 'Procedura_' || k.tip || '%' order by d.id limit 1) d on true
  left join public.checklist_runs r on r.space_id = t.space_id and r.day = t.day and r.doc_id = d.id
  where case k.tip when 'deschidere' then t.opens else t.closes end and not t.fara_pontaj and t.day between p_de and (p_acum at time zone 'Europe/Bucharest')::date and not public.agenda_zi_inchisa(t.space_id, t.day)
    and (r.finished_at is not null or p_acum > coalesce(r.due_at + case k.tip when 'inchidere' then interval '60 minutes' else interval '0' end, (t.day + 1)::timestamp at time zone 'Europe/Bucharest')) $f$;

create function horeca.progres_om(p_org uuid, p_om uuid, p_acum timestamptz default now()) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare azi date := (p_acum at time zone 'Europe/Bucharest')::date; de date := date_trunc('week', p_acum at time zone 'Europe/Bucharest')::date; f jsonb;
begin
  select jsonb_build_object(
    'rutina', (select jsonb_build_object('facut', count(*) filter (where la_timp), 'total', count(*)) from horeca.progres_rutina(de, p_acum) x where x.user_id = p_om),
    'sarcini', (select jsonb_build_object('facut', count(*) filter (where b.zi <= a.termen), 'total', count(*)) from public.agenda_sarcini a left join lateral (select min(q.zi) zi from public.agenda_bife q where q.sarcina_id = a.id) b on true
      where a.activ and a.ritm = 'o_data' and a.pentru = p_om and a.termen >= de and (b.zi is not null or a.termen < azi)))
    into f;
  return f || jsonb_build_object('stare', horeca.progres_culoare(p_org, f),
    'lectii', (select count(*) from public.lesson_progress l where l.user_id = p_om and (l.done_at at time zone 'Europe/Bucharest')::date between de and azi),
    'teste', (select count(*) from public.quiz_attempts q where q.user_id = p_om and q.passed and (q.created_at at time zone 'Europe/Bucharest')::date between de and azi));
end $f$;

create function public.progresul_meu() returns jsonb language plpgsql stable security definer set search_path to '' as $f$
begin
  if not public.is_member() then raise exception 'Contul nu este activ.' using errcode = '42501'; end if;
  return horeca.progres_om(public.cmag_org(), auth.uid());
end $f$;

-- RL: oamenii cu tură în magazinul lui în ultimele 30 de zile sau legați de el. SP: oamenii secției lui. Nimeni altcineva nu are echipă aici, nici GM.
create function horeca.echipa_mea(p_sef uuid) returns setof uuid language sql stable security definer set search_path to '' as $f$
  select o.user_id from public.profiles s join public.profiles o on o.active and o.user_id <> s.user_id where s.user_id = p_sef and s.active and case s.role_code
    when 'RL' then o.role_code in (select public.subordonatii('RL')) and exists (select 1 from public.profile_spaces m where m.user_id = s.user_id
      and (exists (select 1 from public.profile_spaces x where x.user_id = o.user_id and x.space_id = m.space_id) or exists (select 1 from public.shifts t where t.user_id = o.user_id and t.space_id = m.space_id and t.day between current_date - 30 and current_date + 7)))
    when 'SP' then exists (select 1 from public.cmd_sectii c where c.cod = any (public.cmd_sectiile_omului(s.user_id)) and c.cod = any (public.cmd_sectiile_omului(o.user_id)) and o.role_code = any (c.roluri))
    else false end $f$;

create function public.progresul_echipei() returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare o uuid := public.cmag_org(); r text := public.my_role();
begin
  if not public.is_member() or r is null or r not in ('RL', 'SP') then raise exception 'Progresul echipei îl vede numai șeful ei.' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('user_id', p.user_id, 'nume', p.full_name, 'liber', horeca.e_liber(p.user_id, (now() at time zone 'Europe/Bucharest')::date)) || horeca.progres_om(o, p.user_id) order by p.full_name)
    from public.profiles p where p.user_id in (select horeca.echipa_mea(auth.uid()))), '[]');
end $f$;

-- GM: un rând de magazin și de secție, fără oameni. Galben vine și din fapte (peste termen, blocat); verde și roșu, numai din praguri.
create function horeca.progres_ansamblu(p_org uuid, p_acum timestamptz default now()) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare azi date := (p_acum at time zone 'Europe/Bucharest')::date; de date := date_trunc('week', p_acum at time zone 'Europe/Bucharest')::date; r jsonb;
begin
  with d as materialized (select * from horeca.urmarire_deschise(p_org, p_acum)), a as materialized (select * from horeca.abateri_repetate(p_org, p_acum)), ru as materialized (select distinct on (x.space_id, x.zi, x.tip) x.* from horeca.progres_rutina(de, p_acum) x),
  u as (select s.position ord, s.id cod, s.name nume, public.agenda_zi_inchisa(s.id, azi) inchis,
      jsonb_build_object('rutina', (select jsonb_build_object('facut', count(*) filter (where la_timp), 'total', count(*)) from ru where ru.space_id = s.id),
        'standarde', (select jsonb_build_object('facut', count(*) filter (where v.ok), 'total', count(*)) from public.std_verificari v where v.space_id = s.id and v.zi between de and azi)) f,
      (select count(*) from d where d.space_id = s.id and d.depasit) dep, (select count(*) from d where d.space_id = s.id and d.blocat is not null) blo, (select count(*) from a where a.space_id = s.id) aba
    from public.spaces s join horeca.locatii l on l.organization_id = p_org and l.portal_space_id = s.id where s.type = 'magazin'
    union all
    select 100 + c.position, c.cod, c.nume, public.agenda_zi_inchisa(c.space_id, azi),
      jsonb_build_object('rutina', (select jsonb_build_object('facut', count(b.zi), 'total', count(*)) from public.agenda_sarcini x cross join generate_series(de, azi - 1, interval '1 day') g(z)
        left join lateral (select q.zi from public.agenda_bife q where q.sarcina_id = x.id and q.zi = g.z::date limit 1) b on true
        where x.activ and x.ritm = 'zilnic' and x.sectie = c.cod and (x.zile is null or extract(isodow from g.z)::int = any (x.zile)) and not public.agenda_zi_inchisa(c.space_id, g.z::date))),
      (select count(*) from d where d.sectie = c.cod and d.depasit), (select count(*) from d where d.sectie = c.cod and d.blocat is not null), 0 from public.cmd_sectii c)
  select jsonb_agg(jsonb_build_object('cod', u.cod, 'nume', u.nume, 'peste_termen', u.dep, 'blocate', u.blo, 'abateri', u.aba,
    'stare', case when u.inchis then 'inchis' when horeca.progres_culoare(p_org, u.f) = 'rosu' then 'rosu' when u.dep + u.blo > 0 then 'galben' else horeca.progres_culoare(p_org, u.f) end) || u.f order by u.ord) into r from u;
  return coalesce(r, '[]');
end $f$;
create function public.progresul_firmei() returns jsonb language plpgsql stable security definer set search_path to '' as $f$
begin
  if not public.is_member() or public.my_role() is distinct from 'GM' then raise exception 'Pagina este numai pentru conducere.' using errcode = '42501'; end if;
  return horeca.progres_ansamblu(public.cmag_org());
end $f$;

-- ===== 8. Drepturi și programare =====
do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where (n.nspname, p.proname) in (('horeca','urmarire_pornita'),('horeca','termen_ore'),('horeca','pasi_in_urma'),('horeca','fisa_cui'),('horeca','memento_in_urma'),('horeca','abateri_repetate'),('horeca','gm_se_repeta'),
      ('horeca','urmarire_deschise'),('horeca','urmarire_cui'),('horeca','e_liber'),('horeca','memento_termene'),('horeca','urmarire_escaladeaza'),('horeca','progres_culoare'),('horeca','progres_rutina'),('horeca','progres_om'),('horeca','echipa_mea'),('horeca','progres_ansamblu'),
      ('public','urmarire_la_ora'),('public','urmarirea_mea'),('public','urmarire_blocat'),('public','progresul_meu'),('public','progresul_echipei'),('public','progresul_firmei')) loop
    execute format('revoke all on function %s from public, anon, authenticated', f); end loop;
end $$;
grant execute on function public.urmarirea_mea(), public.urmarire_blocat(text, text, boolean, text), public.progresul_meu(), public.progresul_echipei(), public.progresul_firmei() to authenticated;
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then perform cron.schedule('managerul-operational', '*/5 * * * *', 'select public.urmarire_la_ora()'); end if;
end $$;
notify pgrst, 'reload schema';
commit;
