-- 0074: ecranul responsabilului de locație, etapa 1 (Azi, Săptămâna, Lună) și regulile agendei.
-- Vine după 0057-0073 (nu depinde de 0071-0073; păstrează filtrele puse de 0073). O singură ușă: public.rl_ecran(magazin); cine nu răspunde de magazin primește refuz. Nicio valoare în lei.
-- Tabelele pentru Gesto rămân goale până la etapa de citire; până atunci ecranul scrie „nu se poate verifica încă”, nu zero.
begin;

-- ===== 1. Patru coloane noi pe sarcină =====
alter table public.agenda_sarcini
  add column tinta_max int check (tinta_max between 1 and 7),            -- „de 3-4 ori”: tinta = 3, tinta_max = 4
  add column la_cerere boolean not null default false,                   -- „în funcție de cerere”: nu devine niciodată restanță
  add column inainte_inchidere int check (inainte_inchidere between -120 and 240), -- minute înainte de închidere (minus = după); ora din sarcină rămâne limita de sus
  add column dovada text check (dovada in ('avize_donatie','avize_vectron','facturi','fisa_deschidere','vitrina','comanda_prajituri','comanda_biscuiti','comanda_paine',
    'predare','stoc_minim','quiz','program','program_artizan','pontaj','inventar'));   -- ce știe deja portalul despre ea
alter table public.agenda_sarcini add check (tinta_max is null or tinta_max >= tinta);

-- ===== 2. Ce se citește din Gesto, numai citire, fără nicio valoare în lei =====
create table horeca.gesto_documente (
  organization_id uuid not null references horeca.organizations(id) on delete cascade,
  id_gesto bigint not null, locatie_id text not null, tip text not null check (tip in ('aviz','receptie','inventar')),
  fel text not null default 'de_stabilit' check (fel in ('donatie','transfer','client','furnizor','laborator','inventar','de_stabilit')),  -- după lista de destinații, nu ghicit
  numar text not null default '', partener text not null default '', facut_la timestamptz not null, data_document date not null, linii int not null default 0,
  pereche_id bigint, citit_la timestamptz not null default now(),        -- recepția pereche a unui transfer
  primary key (organization_id, id_gesto), foreign key (organization_id, locatie_id) references horeca.locatii(organization_id, id));
create index on horeca.gesto_documente (organization_id, locatie_id, tip, facut_la);
-- Ziua citită până la capăt. Fără rând aici, „zero avize” înseamnă „nu știm”, nu „nu sunt”.
create table horeca.gesto_documente_zile (organization_id uuid not null references horeca.organizations(id) on delete cascade, locatie_id text not null, zi date not null, gata_la timestamptz not null default now(), primary key (organization_id, locatie_id, zi));
create table horeca.stoc_vitrina (
  organization_id uuid not null references horeca.organizations(id) on delete cascade, locatie_id text not null, citit_la timestamptz not null, cod text not null,
  denumire text not null, um text not null default 'buc', cantitate numeric not null, primary key (organization_id, locatie_id, citit_la, cod),
  foreign key (organization_id, locatie_id) references horeca.locatii(organization_id, id));
do $$ declare t text; begin
  foreach t in array array['horeca.gesto_documente','horeca.gesto_documente_zile','horeca.stoc_vitrina'] loop
    execute format('alter table %s enable row level security', t); execute format('revoke all on %s from public, anon, authenticated', t);  -- fără politici: se intră numai prin funcția ecranului
    execute format('grant select, insert, update, delete on %s to service_role', t);
  end loop; end $$;

-- ===== 3. Zile deschise și ore =====
create function public.agenda_zi_inchisa(p_space text, p_zi date) returns boolean language plpgsql stable security definer set search_path to '' as $f$
declare v text;
begin
  select z.stare into v from horeca.locatii l join horeca.zile_program z on z.organization_id = l.organization_id and (z.locatie_id is null or z.locatie_id = l.id)
   where l.portal_space_id = p_space and z.zi = p_zi and z.stare in ('inchis','deschis') order by z.locatie_id nulls last limit 1;
  if v is not null then return v = 'inchis'; end if;                      -- ziua hotărâtă de conducere are întâietate
  return exists (select 1 from public.space_hours where space_id = p_space) and not exists (select 1 from public.space_hours where space_id = p_space and weekday = extract(isodow from p_zi)::int);
end $f$;
-- Ziua cerută sau ultima zi deschisă dinaintea ei: 25 decembrie devine 24, duminica devine sâmbătă la Fructus.
create function public.agenda_zi_deschisa(p_space text, p_zi date, p_de_la date) returns date language sql stable security definer set search_path to '' as $f$
  select coalesce((select d::date from generate_series(p_de_la, p_zi, interval '1 day') d where not public.agenda_zi_inchisa(p_space, d::date) order by d desc limit 1), p_zi)
$f$;
create function public.agenda_ultima_zi_deschisa(p_space text, p_azi date) returns date language sql stable security definer set search_path to '' as $f$
  select d::date from generate_series(p_azi - 21, p_azi - 1, interval '1 day') d where not public.agenda_zi_inchisa(p_space, d::date) order by d desc limit 1
$f$;
-- Ora sarcinii în ziua aceea. 17:00 rămâne 17:00 de luni până vineri; sâmbăta și duminica vine cu o oră înainte de închidere.
create function public.agenda_ora(s public.agenda_sarcini, p_space text, p_zi date) returns time language sql stable security definer set search_path to '' as $f$
  select coalesce((select d.ora from public.agenda_date d where d.sarcina_id = s.id and d.space_id = p_space and d.zi = p_zi),
    (select p.ora from public.agenda_plan p where p.sarcina_id = s.id and p.space_id = p_space),
    case when s.inainte_inchidere is null then s.ora else least(s.ora, coalesce(
      (select z.inchide from horeca.locatii l join horeca.zile_program z on z.organization_id = l.organization_id and z.locatie_id = l.id where l.portal_space_id = p_space and z.zi = p_zi and z.stare = 'deschis'),
      (select h.closes from public.space_hours h where h.space_id = p_space and h.weekday = extract(isodow from p_zi)::int)) - make_interval(mins => s.inainte_inchidere)) end)
$f$;

-- ===== 4. Zilele în care lucrul s-a făcut sigur, chiar fără bifă: comanda a plecat din portal, inventarul este în Gesto =====
create function public.agenda_fapte(s public.agenda_sarcini, p_space text, p_de date, p_pana date) returns setof date language sql stable security definer set search_path to '' as $f$
  select distinct (c.created_at at time zone 'Europe/Bucharest')::date from public.cmd_comenzi c join public.cmd_linii l on l.comanda_id = c.id left join public.cmd_produse p on p.id = l.produs_id
   where s.dovada in ('comanda_prajituri','comanda_biscuiti','comanda_paine') and c.fel = 'magazin' and c.space_id = p_space and c.stare = 'trimisa'
     and (c.created_at at time zone 'Europe/Bucharest')::date between p_de and p_pana
     and case s.dovada when 'comanda_prajituri' then l.sectie = 'cofetarie' when 'comanda_paine' then l.sectie = 'brutarie' else coalesce(p.nume, l.produs_nume) ilike 'biscui%' end
  union
  select (g.facut_la at time zone 'Europe/Bucharest')::date from horeca.gesto_documente g join horeca.locatii l on l.organization_id = g.organization_id and l.id = g.locatie_id
   where s.dovada = 'inventar' and l.portal_space_id = p_space and g.tip = 'inventar' and (g.facut_la at time zone 'Europe/Bucharest')::date between p_de and p_pana
$f$;

-- ===== 5. Starea sarcinii: funcția live, cu cinci schimbări marcate NOU =====
create or replace function public.agenda_stare(s public.agenda_sarcini, p_space text, p_azi date) returns jsonb language plpgsql stable security definer set search_path to 'public' as $f$
declare de_la date; pana date; facute int; bifat boolean; stare text; termen date; ramase int; pl public.agenda_plan; tinta int := s.tinta; trecute int; azi_dow int := extract(isodow from p_azi)::int; fereastra date;
begin
  select * into pl from public.agenda_plan where sarcina_id = s.id and space_id = p_space;
  if s.ritm = 'lunar' then de_la := date_trunc('month', p_azi)::date; pana := (date_trunc('month', p_azi) + interval '1 month - 1 day')::date;
  elsif s.ritm = 'zilnic' then de_la := p_azi; pana := p_azi;
  else de_la := date_trunc('week', p_azi)::date; pana := de_la + 6; end if;
  if s.auto = 'incasari' then
    select count(*), coalesce(bool_or(i.zi = p_azi), false) into facute, bifat from public.incasari_zi i where i.space_id = p_space and i.zi between de_la and pana;
  elsif s.auto = 'nota' then
    select count(*), coalesce(bool_or(n.zi = p_azi), false) into facute, bifat from public.nota_zilei n where n.space_id = p_space and n.zi between de_la and pana;
  else                                                                    -- NOU 1: bifa sau fapta, numărate o singură dată pe zi
    select count(*), coalesce(bool_or(x.zi = p_azi), false) into facute, bifat from (select b.zi from public.agenda_bife b where b.sarcina_id = s.id and b.space_id = p_space and b.zi between de_la and pana
      union select f from public.agenda_fapte(s, p_space, de_la, pana) f) x(zi);
  end if;
  select count(*) into ramase from generate_series(p_azi, pana, interval '1 day') d where not public.agenda_zi_inchisa(p_space, d::date);   -- NOU 2: numai zilele deschise
  if s.ritm = 'la_nevoie' then stare := 'la_nevoie';
  elsif s.la_cerere then stare := case when facute >= s.tinta then 'gata' else 'in_curs' end;   -- NOU 3: după cerere, deci fără alarmă
  elsif s.ritm = 'zilnic' then stare := case when bifat then 'gata' else 'azi' end;
  elsif s.ritm = 'saptamanal' and cardinality(pl.zile) > 0 then
    tinta := greatest(s.tinta, cardinality(pl.zile));
    select count(*) into trecute from unnest(pl.zile) z where z < azi_dow and not public.agenda_zi_inchisa(p_space, de_la + z - 1);   -- NOU 4: o zi aleasă în care era închis nu este restanță
    stare := case when facute >= tinta then 'gata'
                  when facute - (case when bifat then 1 else 0 end) < trecute then 'intarziata'
                  when azi_dow = any (pl.zile) and not bifat then 'azi'
                  when not bifat and ramase > 0 and ramase <= tinta - facute then 'azi'
                  else 'in_curs' end;
  elsif facute >= s.tinta then stare := 'gata';
  else                                                                    -- NOU 5: termenul cade în ultima zi deschisă
    termen := case when s.ritm = 'lunar' and coalesce(pl.zi_luna, s.zi_luna) is not null then public.agenda_zi_deschisa(p_space, public.agenda_zi_luna(coalesce(pl.zi_luna, s.zi_luna), p_azi), de_la)
                   when s.ritm = 'saptamanal' and s.zi_sapt is not null then public.agenda_zi_deschisa(p_space, de_la + s.zi_sapt - 1, de_la) end;
    stare := case when termen is not null and p_azi > termen then 'intarziata'
                  when termen = p_azi and not bifat then 'azi'
                  when termen is null and not bifat and ramase > 0 and ramase <= s.tinta - facute then 'azi'
                  else 'in_curs' end;
  end if;
  if stare <> 'gata' and s.auto is null then
    fereastra := case when s.ritm = 'la_nevoie' then p_azi - 14 else de_la end;
    if not bifat and exists (select 1 from public.agenda_date d where d.sarcina_id = s.id and d.space_id = p_space and d.zi = p_azi) then stare := 'azi';
    elsif exists (select 1 from public.agenda_date d where d.sarcina_id = s.id and d.space_id = p_space and d.zi >= fereastra and d.zi < p_azi
                  and not exists (select 1 from public.agenda_bife b where b.sarcina_id = s.id and b.space_id = p_space and b.zi >= d.zi and b.zi <= p_azi)
                  and not exists (select 1 from public.agenda_fapte(s, p_space, d.zi, p_azi))) then stare := 'intarziata';
    end if;
  end if;
  return jsonb_build_object('facute', facute, 'bifat_azi', bifat, 'stare', stare, 'termen', termen, 'auto', s.auto, 'tinta', tinta,
    'date', coalesce((select jsonb_agg(jsonb_build_object('zi', d.zi, 'ora', to_char(d.ora, 'HH24:MI'), 'de', public.nume_om(d.pus_de)) order by d.zi)
                      from public.agenda_date d where d.sarcina_id = s.id and d.space_id = p_space and d.zi >= p_azi), '[]'),
    'plan', case when pl.sarcina_id is not null then jsonb_build_object('zile', to_jsonb(pl.zile), 'zi_luna', pl.zi_luna, 'ora', to_char(pl.ora, 'HH24:MI'), 'de', public.nume_om(pl.pus_de)) end);
end $f$;

-- Mementoul și lista de seară țin cont de ziua închisă din săptămână, iar mementoul de ora calculată. Restul funcțiilor live rămâne neatins.
do $$ declare a text := pg_get_functiondef('public.agenda_mementouri()'::regprocedure); b text := pg_get_functiondef('public.agenda_nefacute()'::regprocedure); a2 text; b2 text; c text := pg_get_functiondef('public.agenda_zi(text)'::regprocedure); c2 text; begin
  a2 := replace(replace(a, 'public.agenda_inchis(', 'public.agenda_zi_inchisa('), 'coalesce(d.ora, pl.ora, s.ora)', 'public.agenda_ora(s, l.id, azi)');
  b2 := replace(b, 'public.agenda_inchis(', 'public.agenda_zi_inchisa(');
  c2 := replace(c, $q$'ora', to_char(s.ora, 'HH24:MI')$q$, $q$'ora', to_char(public.agenda_ora(s, p_space, azi), 'HH24:MI')$q$);   -- „Acum” și calendarul arată aceeași oră ca mementoul
  if a2 = a or b2 = b or c2 = c or position('coalesce(d.ora' in a2) > 0 then raise exception 'Funcțiile agendei s-au schimbat între timp. Se verifică înainte de rulare.'; end if;
  execute a2; execute b2; execute c2; end $$;

-- ===== 6. Ce știe portalul despre sarcină. Nu calculează bani și nu bifează în locul omului. =====
-- stare: bine | de_vazut | de_stabilit
create function public.rl_dovada(s public.agenda_sarcini, p_space text, p_azi date) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare o uuid; loc text; ieri date := public.agenda_ultima_zi_deschisa(p_space, p_azi); luni date := date_trunc('week', p_azi)::date; n int; m int; t text; la timestamptz; j jsonb;
  nu constant jsonb := jsonb_build_object('stare', 'de_stabilit', 'text', 'Portalul nu poate verifica încă.');
begin
  if s.dovada is null then return null; end if;
  select l.organization_id, l.id into o, loc from horeca.locatii l where l.portal_space_id = p_space and l.tip = 'magazin'; if not found then return nu; end if;
  case s.dovada
  when 'avize_donatie', 'avize_vectron' then
    if ieri is null or not exists (select 1 from horeca.gesto_documente_zile z where z.organization_id = o and z.locatie_id = loc and z.zi = ieri) then return nu; end if;
    select count(*), coalesce(jsonb_agg(jsonb_build_object('numar', g.numar, 'catre', g.partener, 'linii', g.linii) order by g.facut_la), '[]') into n, j from horeca.gesto_documente g
     where g.organization_id = o and g.locatie_id = loc and g.tip = 'aviz' and (g.facut_la at time zone 'Europe/Bucharest')::date = ieri and (s.dovada = 'avize_vectron' or g.fel = 'donatie');
    return jsonb_build_object('stare', case when n = 0 then 'bine' else 'de_vazut' end, 'zi', ieri, 'lista', j, 'text', case n when 0 then 'Niciun aviz în Gesto pentru ' when 1 then '1 aviz în Gesto pentru ' else n || ' avize în Gesto pentru ' end || to_char(ieri, 'DD.MM'));
  when 'facturi' then
    if not coalesce((select pornita from public.rec_setari limit 1), false) then return nu; end if;
    select count(*) into n from public.rec_facturi f where f.space_id = p_space and f.inchisa_la is null and f.introdusa_la is null;
    return jsonb_build_object('stare', case when n = 0 then 'bine' else 'de_vazut' end, 'text', case n when 0 then 'Nicio factură deschisă' when 1 then '1 factură neintrodusă' else n || ' facturi neintroduse' end);
  when 'fisa_deschidere' then
    select r.finished_at into la from public.checklist_runs r where r.space_id = p_space and r.day = p_azi and r.title ilike 'Deschidere%Loca%' order by r.finished_at nulls last limit 1;
    return case when not found then jsonb_build_object('stare', 'de_vazut', 'text', 'Fișa de deschidere nu a fost începută') when la is null then jsonb_build_object('stare', 'de_vazut', 'text', 'Fișa de deschidere nu este terminată')
      else jsonb_build_object('stare', 'bine', 'text', 'Fișa de deschidere, terminată la ' || to_char(la at time zone 'Europe/Bucharest', 'HH24:MI')) end;
  when 'vitrina' then
    select max(v.citit_la) into la from horeca.stoc_vitrina v where v.organization_id = o and v.locatie_id = loc and (v.citit_la at time zone 'Europe/Bucharest')::date = p_azi; if la is null then return nu; end if;
    select jsonb_agg(jsonb_build_object('ce', v.denumire, 'cat', v.cantitate, 'um', v.um) order by v.cantitate, v.denumire), count(*) filter (where v.cantitate <= 0) into j, n from horeca.stoc_vitrina v where v.organization_id = o and v.locatie_id = loc and v.citit_la = la;
    return jsonb_build_object('stare', case when n > 0 then 'de_vazut' else 'bine' end, 'lista', j, 'text', case n when 0 then 'Stoc citit la ' else n || ' la zero sau sub zero, citit la ' end || to_char(la at time zone 'Europe/Bucharest', 'HH24:MI'));
  when 'comanda_prajituri', 'comanda_biscuiti', 'comanda_paine' then
    select count(*) into n from public.agenda_fapte(s, p_space, luni, luni + 6);
    return jsonb_build_object('stare', case when n > 0 then 'bine' else 'de_stabilit' end, 'text', case n when 0 then 'Nicio comandă trimisă din portal săptămâna asta' when 1 then 'Comandă trimisă din portal într-o zi' else 'Comenzi trimise din portal în ' || n || ' zile' end);
  when 'predare' then
    if ieri is null or not exists (select 1 from horeca.gesto_documente_zile z where z.organization_id = o and z.locatie_id = loc and z.zi = ieri) then return nu; end if;
    select count(*), count(*) filter (where g.pereche_id is null) into n, m from horeca.gesto_documente g where g.organization_id = o and g.locatie_id = loc and g.tip = 'receptie' and g.fel = 'laborator' and (g.facut_la at time zone 'Europe/Bucharest')::date between luni and p_azi;
    return jsonb_build_object('stare', case when m > 0 then 'de_vazut' else 'bine' end, 'text', n || case n when 1 then ' predare' else ' predări' end || ' de la laborator, ' || m || ' fără aviz pereche');
  when 'stoc_minim' then
    select count(*), count(*) filter (where z.cantitate < p.minim) into n, m from public.stoc_produse p left join lateral (select x.cantitate from public.stoc_zi x where x.produs_id = p.id and x.zi >= p_azi - 7 order by x.zi desc limit 1) z on true where p.space_id = p_space and p.activ and p.minim is not null;
    if n = 0 then return nu || jsonb_build_object('text', 'Lista cu minime nu este completată.'); end if;
    return jsonb_build_object('stare', case when m > 0 then 'de_vazut' else 'bine' end, 'text', m || ' din ' || n || ' produse sub minim');
  when 'quiz' then
    select count(distinct q.user_id) into n from public.quiz_attempts q join public.profile_spaces ps on ps.user_id = q.user_id and ps.space_id = p_space where (q.created_at at time zone 'Europe/Bucharest')::date between luni and p_azi;
    return jsonb_build_object('stare', case when n > 0 then 'bine' else 'de_vazut' end, 'text', case n when 1 then '1 coleg a făcut un test săptămâna asta' else n || ' colegi au făcut un test săptămâna asta' end);
  when 'program', 'program_artizan' then
    select count(*), count(*) filter (where exists (select 1 from public.shifts h join public.profiles p on p.user_id = h.user_id where h.space_id = p_space and h.day = d::date and (s.dovada = 'program' or 'PP + B' in (select public.rolurile_omului(p.user_id)))))
      into n, m from generate_series(luni + 7, luni + 13, interval '1 day') d where not public.agenda_zi_inchisa(p_space, d::date);
    return jsonb_build_object('stare', case when m = n then 'bine' else 'de_vazut' end, 'text', m || ' din ' || n || ' zile deschise au ' || case s.dovada when 'program' then 'tură' else 'artizan' end);
  when 'pontaj' then   -- numai excepțiile: tură trecută fără intrare, sau intrare fără ieșire
    select count(*) into n from public.shifts h where h.space_id = p_space and h.day between luni and p_azi - 1 and not h.fara_pontaj and not exists (select 1 from public.clockings c where c.user_id = h.user_id and c.space_id = h.space_id and (c.clock_in at time zone 'Europe/Bucharest')::date = h.day and c.clock_out is not null);
    return jsonb_build_object('stare', case when n > 0 then 'de_vazut' else 'bine' end, 'text', case n when 0 then 'Toate turele au intrare și ieșire' when 1 then '1 tură fără intrare sau ieșire' else n || ' ture fără intrare sau ieșire' end);
  when 'inventar' then
    select max((g.facut_la at time zone 'Europe/Bucharest')::date) into ieri from horeca.gesto_documente g where g.organization_id = o and g.locatie_id = loc and g.tip = 'inventar' and (g.facut_la at time zone 'Europe/Bucharest')::date between date_trunc('month', p_azi)::date and p_azi;
    return case when ieri is null then nu || jsonb_build_object('text', 'Niciun inventar citit din Gesto luna asta') else jsonb_build_object('stare', 'bine', 'text', 'Inventarul este în Gesto, din ' || to_char(ieri, 'DD.MM')) end;
  end case;
end $f$;

-- ===== 7. Ecranul. O singură intrare, o singură locație. =====
create function public.rl_ecran_la(p_space text, p_acum timestamptz) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare azi date := (p_acum at time zone 'Europe/Bucharest')::date; acum time := (p_acum at time zone 'Europe/Bucharest')::time; inchis boolean := public.agenda_zi_inchisa(p_space, azi); t jsonb;
begin
  select coalesce(jsonb_agg(x.j order by x.o nulls last, x.position, x.id), '[]') into t from (
    select s.id, s.position, public.agenda_ora(s, p_space, azi) o, jsonb_build_object('id', s.id, 'titlu', s.titlu, 'detaliu', s.detaliu, 'ritm', s.ritm, 'unde', s.unde, 'zi_sapt', s.zi_sapt, 'zi_luna', s.zi_luna, 'tinta_max', s.tinta_max, 'la_cerere', s.la_cerere, 'tinta', s.tinta, 'auto', s.auto, 'fel', s.dovada, 'bifat_om', exists (select 1 from public.agenda_bife b where b.sarcina_id = s.id and b.space_id = p_space and b.zi = azi),
      'ora', to_char(public.agenda_ora(s, p_space, azi), 'HH24:MI'), 'de_la', case when s.inainte_inchidere > 0 then to_char(public.agenda_ora(s, p_space, azi) - interval '60 minutes', 'HH24:MI') end, 'suna', coalesce(public.agenda_ora(s, p_space, azi) <= acum, false), 'dovada', public.rl_dovada(s, p_space, azi)) || public.agenda_stare(s, p_space, azi) j
    from public.agenda_sarcini s where s.activ and s.rol = 'RL' and s.ritm in ('zilnic','saptamanal','lunar','la_nevoie') and (s.space_id is null or s.space_id = p_space)) x;
  return jsonb_build_object('space_id', p_space, 'nume', public.nume_loc(p_space), 'azi', azi, 'inchis', inchis,
    'tab_azi', case when inchis then '[]'::jsonb else (select coalesce(jsonb_agg(x), '[]') from jsonb_array_elements(t) x where x->>'stare' in ('azi','intarziata') or (x->>'bifat_azi')::boolean) end,
    'tab_saptamana', (select coalesce(jsonb_agg(x), '[]') from jsonb_array_elements(t) x where x->>'ritm' in ('saptamanal','la_nevoie')),
    'tab_luna', (select coalesce(jsonb_agg(x order by x->>'termen'), '[]') from jsonb_array_elements(t) x where x->>'ritm' = 'lunar'));
end $f$;
create function public.rl_ecran(p_space text) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
begin
  if not public.is_member() or not public.can_see_space(p_space) or not (public.sees_all() or 'RL' in (select public.my_roles())) then raise exception 'Nu vezi locația asta.' using errcode = '42501'; end if;
  return public.rl_ecran_la(p_space, now());
end $f$;

-- Done: ca azi, plus două reguli. Stocul de seară nu se bifează dimineața, iar într-o zi închisă nu se bifează lucrurile zilnice.
create function public.rl_done(p_sarcina bigint, p_space text, p_nota text default '') returns void language plpgsql security definer set search_path to '' as $f$
declare s public.agenda_sarcini; acum timestamp := now() at time zone 'Europe/Bucharest'; o time;
begin
  select * into s from public.agenda_sarcini where id = p_sarcina and rol = 'RL' and activ; if not found then raise exception 'Sarcina nu mai e în listă.'; end if;
  if s.ritm = 'zilnic' and public.agenda_zi_inchisa(p_space, acum::date) then raise exception 'Magazinul este închis azi.'; end if;
  o := public.agenda_ora(s, p_space, acum::date);
  if s.inainte_inchidere > 0 and o is not null and acum::time < o - interval '60 minutes' then raise exception 'Se verifică seara, de la %.', to_char(o - interval '60 minutes', 'HH24:MI'); end if;
  perform public.agenda_bifeaza(p_sarcina, p_space, true, p_nota);        -- verifică dreptul pe locație și pe rol, ca azi
end $f$;

-- ===== 8. Ce trimite RL spre ecranul GM. Fără drept direct: o cheamă numai gm_overview(). =====
create function public.rl_pentru_gm(p_acum timestamptz) returns jsonb language sql stable security definer set search_path to '' as $f$
  select coalesce(jsonb_agg(jsonb_build_object('space_id', e.id, 'inchis', (e.r->>'inchis')::boolean, 'toate', jsonb_array_length(e.r->'tab_azi'),
      'gata', (select count(*) from jsonb_array_elements(e.r->'tab_azi') x where x->>'stare' not in ('azi','intarziata')),
      'restante', (select coalesce(jsonb_agg(x->>'titlu'), '[]') from jsonb_array_elements(e.r->'tab_azi') x where x->>'stare' = 'intarziata'),
      'diferente_deschise', (select count(*) from public.cmag_diferente((p_acum at time zone 'Europe/Bucharest')::date + 1) d where d.space_id = e.id)) order by e.id), '[]')
  from (select s.id, public.rl_ecran_la(s.id, p_acum) r from public.spaces s where s.type = 'magazin') e
$f$;

-- ===== 9. Programul: responsabilul schimbă numai turele din magazinul lui, inclusiv ale artizanilor de acolo =====
-- Hotărât de conducere. Vederea rămâne pe toate locațiile. Șefii de producție și conducerea lucrează ca înainte.
create function public.orar_al_meu(s text) returns boolean language sql stable security definer set search_path to '' as $f$
  select public.is_member() and (public.sees_all() or public.my_role() is distinct from 'RL' or public.vede_locatia(auth.uid(), s))
$f$;
do $$ declare q text; w text; f text; r record; begin
  select qual, with_check into strict q, w from pg_policies where schemaname = 'public' and tablename = 'shifts' and policyname = 'șefii fac programul';
  execute format('alter policy %I on public.shifts using ((%s) and public.orar_al_meu(space_id)) with check ((%s) and public.orar_al_meu(space_id))', 'șefii fac programul', q, coalesce(w, q));
  for r in select * from (values
    ('public.orar_pune(jsonb)', $q$  if b <= a then raise exception$q$, $q$  if not public.orar_al_meu(s) or exists (select 1 from public.shifts t where t.id = v_id and not public.orar_al_meu(t.space_id)) then raise exception 'Schimbi numai turele din magazinul tău.' using errcode = '42501'; end if;
  if b <= a then raise exception$q$),
    ('public.orar_sterge(bigint)', $q$  delete from public.shifts where id = p_id;$q$, $q$  if exists (select 1 from public.shifts t where t.id = p_id and not public.orar_al_meu(t.space_id)) then raise exception 'Schimbi numai turele din magazinul tău.' using errcode = '42501'; end if;
  delete from public.shifts where id = p_id;$q$),
    ('public.orar_copiaza(date)', 'and public.orar_om(t.user_id)', 'and public.orar_om(t.user_id) and public.orar_al_meu(t.space_id)'),
    ('public.orar_saptamana(date)', $q$'tip', s.type) order by s.type, s.position)$q$, $q$'tip', s.type, 'al_meu', public.orar_al_meu(s.id)) order by s.type, s.position)$q$)) v(fn, vechi, nou) loop
    f := pg_get_functiondef(r.fn::regprocedure);
    if (length(f) - length(replace(f, r.vechi, ''))) <> length(r.vechi) then raise exception '% s-a schimbat între timp. Se verifică înainte de rulare.', r.fn; end if;
    execute replace(f, r.vechi, r.nou); end loop; end $$;

-- ===== 10. Drepturi =====
do $$ declare f regprocedure; begin
  foreach f in array array['public.agenda_zi_inchisa(text,date)','public.agenda_zi_deschisa(text,date,date)','public.agenda_ultima_zi_deschisa(text,date)','public.agenda_ora(public.agenda_sarcini,text,date)','public.agenda_fapte(public.agenda_sarcini,text,date,date)',
    'public.agenda_stare(public.agenda_sarcini,text,date)','public.rl_dovada(public.agenda_sarcini,text,date)','public.rl_ecran_la(text,timestamptz)','public.rl_pentru_gm(timestamptz)','public.rl_ecran(text)','public.rl_done(bigint,text,text)']::regprocedure[] loop
    execute format('revoke all on function %s from public, anon, authenticated', f); end loop;
  revoke all on function public.orar_al_meu(text) from public, anon;
  grant execute on function public.rl_ecran(text), public.rl_done(bigint, text, text), public.orar_al_meu(text) to authenticated;
end $$;
-- Rândurile brute de vânzare au și o coloană de cost, goală azi. Dacă se umple, RL ar vedea marja. Portalul nu folosește accesul direct, deci se închide.
drop policy if exists managerul_citeste on horeca.vanzari;

-- ===== 11. Lista de lucru, pusă pe sarcinile existente. Se caută după titlu și ritm, ca să nu depindă de numere. =====
do $$ declare r record; n int; begin
  for r in select * from (values
    ('Avizele de donație%', 'avize_donatie', null::int, false, null::int), ('Avizele trimise din Vectron%', 'avize_vectron', null, false, null), ('Facturile primite%', 'facturi', null, false, null),
    ('Tabelul de curățenie%', 'fisa_deschidere', null, false, null), ('Stocul de prăjitură%', 'vitrina', null, false, 60), ('Comanda de prăjituri%', 'comanda_prajituri', 4, false, -15),
    ('Bonurile de predare%', 'predare', 4, false, null), ('Comanda de biscuiți%', 'comanda_biscuiti', 2, true, -15), ('Comanda de pâine%', 'comanda_paine', 2, true, -15),
    ('Stocurile și comenzile către furnizori%', 'stoc_minim', 2, false, null), ('Stocul de consumabile%', 'stoc_minim', 2, false, null), ('Verificarea de cunoștințe%', 'quiz', 2, false, null),
    ('Programul personalului%', 'program', null, false, null), ('Programul artizanului%', 'program_artizan', null, false, null), ('Pontajul săptămânii%', 'pontaj', null, false, null), ('Inventarul lunar%', 'inventar', null, false, -15)) v(t, d, mx, c, i) loop
    update public.agenda_sarcini set dovada = r.d, tinta_max = r.mx, la_cerere = r.c, inainte_inchidere = r.i where rol = 'RL' and titlu like r.t; get diagnostics n = row_count;
    if n <> 1 then raise exception 'Sarcina „%” are % rânduri, trebuia unul.', r.t, n; end if;
  end loop; end $$;
-- Comanda de seară: imediat după închidere, înainte de limita de 19:00. Poza vitrinei merge după aceeași oră ca stocul.
update public.agenda_sarcini set ora = '18:15' where dovada in ('comanda_prajituri','comanda_biscuiti','comanda_paine');
update public.agenda_sarcini set inainte_inchidere = 60 where rol = 'RL' and activ and ritm = 'zilnic' and ora = '17:00' and inainte_inchidere is null;
notify pgrst, 'reload schema';
commit;
