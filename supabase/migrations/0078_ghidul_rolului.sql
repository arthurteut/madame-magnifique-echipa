-- 0078 · Ghidul rolului meu și Pe cine anunț (#/ghidul-meu, #/ghiduri).
-- Merge peste 0001–0070; nu depinde de migrările celorlalte ecrane. Se aplică înainte de publicarea paginii.
-- Textele ghidului nu sunt aici: depozitul e public, ele stau numai în bază.
-- Fără nume de oameni în text: ghidul ține roluri, iar numele se află din conturi, la fiecare citire.
begin;

-- ============ 1. Un singur tabel: un rând = o propoziție din ghid ============
create table public.ghid_randuri (
  id          bigint generated always as identity primary key,
  rol         text not null references public.roles (code) on update cascade on delete cascade,
  fel         text not null check (fel in ('regula', 'fac', 'raspund', 'anunt')),   -- regula de aur · R · A · C/I
  cheie       text not null check (cheie ~ '^[A-Za-z0-9-]{2,40}$'),                 -- ce subiect e; leagă rândurile între roluri (P10-casa, defect)
  text        text not null check (char_length(btrim(text)) between 5 and 110),     -- CE, sau „Dacă apare...”
  cand        text not null default '' check (char_length(cand) <= 60),             -- CÂND
  cat         text not null default '' check (char_length(cat) <= 60),              -- CÂT
  verificare  text not null default '' check (char_length(verificare) <= 80),       -- CUM SE VERIFICĂ
  unde        text not null default 'oriunde' check (unde in ('eu', 'loc', 'sectie', 'oriunde')), -- aria: munca mea, locul meu, secția mea, firma
  catre       text[] not null default '{}',                                         -- pe cine anunț: roluri, nu oameni
  rezerva     text[] not null default '{GM}',                                       -- dacă nu e nimeni sau dacă acela sunt chiar eu
  mesaj       text not null default 'altceva',                                      -- felul cu care se deschide „Scrie un mesaj”
  urgent      boolean not null default false,
  pozitie     int not null default 0,
  activ       boolean not null default true,
  sursa       text not null default 'hotarat' check (sursa in ('raci', 'hotarat', 'propunere')),
  schimbat_de uuid,                                                                  -- fără cheie străină spre profiles (vezi 0040)
  schimbat_la timestamptz not null default now(),
  check ((fel = 'anunt') = (cardinality(catre) > 0)),
  check (fel <> 'raspund' or (cand <> '' and cat <> '' and verificare <> '')),
  check (fel <> 'fac' or (cand <> '' and cat <> '' and verificare <> '')),
  check (text || cand || cat || verificare !~* 'consultan')
);
create unique index ghid_un_singur_a on public.ghid_randuri (lower(cheie)) where fel = 'raspund' and activ;   -- un singur A pe responsabilitate
create unique index ghid_o_regula on public.ghid_randuri (rol) where fel = 'regula' and activ;
create unique index ghid_fara_dublura on public.ghid_randuri (rol, fel, lower(cheie)) where activ;

create table public.ghid_istoric (id bigint generated always as identity primary key, rand_id bigint not null, rol text not null, inainte jsonb, dupa jsonb, de uuid, la timestamptz not null default now());

alter table public.ghid_randuri enable row level security;
alter table public.ghid_istoric enable row level security;
revoke all on public.ghid_randuri, public.ghid_istoric from public, anon, authenticated;   -- nimeni nu le atinge direct; doar prin funcțiile de mai jos
grant all on public.ghid_randuri, public.ghid_istoric to service_role;

create function public.ghid_pazeste() returns trigger language plpgsql security definer set search_path to '' as $f$
declare x text;
begin
  if tg_op = 'DELETE' then
    if exists (select 1 from public.roles where code = old.rol) then raise exception 'Rândurile din ghid se opresc, nu se șterg.'; end if; return old; end if;
  select r into x from unnest(new.catre || new.rezerva) r where not exists (select 1 from public.roles where code = r) limit 1;
  if x is not null then raise exception 'Rolul % nu există.', x; end if;
  if new.activ and new.fel <> 'regula' and (select count(*) from public.ghid_randuri g where g.rol = new.rol and g.fel = new.fel and g.activ and g.id <> new.id) >= (case new.fel when 'anunt' then 7 else 5 end) then
    raise exception 'Ghidul e scurt: cel mult % rânduri aici. Oprește unul mai întâi.', case new.fel when 'anunt' then 7 else 5 end; end if;
  new.schimbat_la := now(); new.schimbat_de := auth.uid(); return new;
end $f$;
create function public.ghid_tine_istoric() returns trigger language plpgsql security definer set search_path to '' as $f$
begin
  insert into public.ghid_istoric (rand_id, rol, inainte, dupa, de) values (new.id, new.rol, case when tg_op = 'UPDATE' then to_jsonb(old) end, to_jsonb(new), auth.uid()); return null;
end $f$;
create trigger ghid_pazeste before insert or update or delete on public.ghid_randuri for each row execute function public.ghid_pazeste();
create trigger ghid_tine_istoric after insert or update on public.ghid_randuri for each row execute function public.ghid_tine_istoric();

-- ============ 2. De la rol la om ============
-- Locul de acum: pontajul deschis, apoi tura de azi, apoi regula existentă (locația din profil sau ultimul pontaj).
create function public.ghid_locul(u uuid) returns text language sql stable security definer set search_path to '' as $f$
  select coalesce(
    (select space_id from public.clockings where user_id = u and clock_out is null and clock_in > now() - interval '18 hours' order by clock_in desc limit 1),
    (select space_id from public.shifts where user_id = u and day = (now() at time zone 'Europe/Bucharest')::date order by starts limit 1),
    public.locatia_omului(u)) $f$;

create function public.ghid_cine(u uuid, p_rol text, p_unde text) returns uuid[] language sql stable security definer set search_path to '' as $f$
  with eu as (select public.ghid_locul(u) loc, public.cmd_sectiile_omului(u) sectii), oameni as (
    select p.user_id from public.profiles p where p.active and p.user_id <> u and p_rol in (select public.rolurile_omului(p.user_id)))
  select coalesce(array_agg(o.user_id), '{}') from oameni o, eu where case
    when p_unde = 'loc' and eu.loc is not null and p_rol = 'RL' then exists (select 1 from public.raspunde_de r where r.user_id = o.user_id and r.space_id = eu.loc)
    when p_unde = 'loc' and eu.loc is not null then public.ghid_locul(o.user_id) = eu.loc
      and (exists (select 1 from public.clockings c where c.user_id = o.user_id and c.clock_out is null and c.clock_in > now() - interval '18 hours')
        or exists (select 1 from public.shifts s where s.user_id = o.user_id and s.day = (now() at time zone 'Europe/Bucharest')::date))
    when p_unde = 'sectie' and cardinality(eu.sectii) > 0 then public.cmd_sectiile_omului(o.user_id) && eu.sectii
    else true end $f$;

-- Un om, cu funcția și cu magazinul sau secția lui, ca să știi pe care îl alegi.
create function public.ghid_om(u uuid, p_rol text) returns jsonb language sql stable security definer set search_path to '' as $f$
  select jsonb_build_object('id', p.user_id, 'nume', p.full_name, 'cod', p_rol, 'functie', (select name from public.roles where code = p_rol), 'loc', coalesce(case
    when p_rol = 'RL' then (select string_agg(s.name, ', ' order by s.name) from public.raspunde_de r join public.spaces s on s.id = r.space_id where r.user_id = u)
    when p_rol in ('SP', 'DP') then (select string_agg(s.nume, ', ' order by s.position) from public.cmd_sectii_oameni o join public.cmd_sectii s on s.cod = o.sectie where o.user_id = u) end, ''))
  from public.profiles p where p.user_id = u $f$;

create function public.ghid_destinatari(u uuid, g public.ghid_randuri) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare r text; o uuid; vazut uuid[] := '{}'; j jsonb := '[]'; din_rezerva boolean := false;
begin
  foreach r in array g.catre loop
    foreach o in array public.ghid_cine(u, r, g.unde) loop if o <> all (vazut) then vazut := vazut || o; j := j || public.ghid_om(o, r); end if; end loop; end loop;
  if j = '[]' then din_rezerva := true;                      -- nu e nimeni: rezerva, apoi conducerea. Niciodată gol.
    foreach r in array g.rezerva || array['GM'] loop exit when j <> '[]';
      foreach o in array case when r = 'RL' and g.unde = 'loc' then public.ghid_cine(u, r, 'loc') else public.ghid_cine(u, r, 'oriunde') end loop   -- la magazin, rezerva e tot de la magazinul meu
        j := j || public.ghid_om(o, r); end loop; end loop; end if;
  return jsonb_build_object('oameni', j, 'rezerva', din_rezerva);
end $f$;

-- ============ 3. Ghidul unui om: rolurile lui unite, fără repetări ============
create function public.ghid_al_omului(u uuid) returns jsonb language sql stable security definer set search_path to '' as $f$
  with mine as (select r.code, r.name, (r.code = p.role_code) as principal, r.position from public.profiles p, public.roles r where p.user_id = u and p.active and r.code in (select public.rolurile_omului(u))),
  toate as (select g, m.principal, m.position, m.name, m.code,
      (g.fel = 'anunt' and g.catre <@ array(select code from mine)) as la_mine from public.ghid_randuri g join mine m on m.code = g.rol where g.activ),
  unice as (select distinct on ((g).fel, lower((g).cheie)) * from toate                -- aceeași situație în două roluri: rămâne rândul care nu mă trimite la mine
    order by (g).fel, lower((g).cheie), la_mine, principal desc, position),
  bune as (select * from unice x where not ((g).fel = 'fac' and exists (select 1 from unice y where (y.g).fel = 'raspund' and lower((y.g).cheie) = lower((x.g).cheie))))
  select jsonb_build_object(
    'nume', (select full_name from public.profiles where user_id = u),
    'roluri', coalesce((select jsonb_agg(name order by principal desc, position) from mine), '[]'),
    'coduri', coalesce((select jsonb_agg(code order by principal desc, position) from mine), '[]'),
    'regula', (select (g).text from toate where (g).fel = 'regula' order by principal desc, position limit 1),
    'fac', coalesce((select jsonb_agg(jsonb_build_object('text', (g).text, 'cand', (g).cand, 'cat', (g).cat, 'verificare', (g).verificare, 'rol', name, 'cod', code, 'principal', principal) order by principal desc, position, (g).pozitie, (g).id) from bune where (g).fel = 'fac'), '[]'),
    'raspund', coalesce((select jsonb_agg(jsonb_build_object('text', (g).text, 'cand', (g).cand, 'cat', (g).cat, 'verificare', (g).verificare, 'rol', name, 'cod', code, 'principal', principal) order by principal desc, position, (g).pozitie, (g).id) from bune where (g).fel = 'raspund'), '[]'),
    'anunt', coalesce((select jsonb_agg(jsonb_build_object('daca', (g).text, 'urgent', (g).urgent, 'mesaj', (g).mesaj, 'rol', name, 'cod', code, 'principal', principal) || public.ghid_destinatari(u, g) order by (g).urgent desc, principal desc, position, (g).pozitie, (g).id) from bune where (g).fel = 'anunt'), '[]')) $f$;

create function public.ghidul_meu() returns jsonb language plpgsql stable security definer set search_path to '' as $f$
begin
  if not public.is_member() then raise exception 'Intră în cont.' using errcode = '42501'; end if;
  return public.ghid_al_omului(auth.uid());
end $f$;

-- ============ 4. Editarea, numai GM ============
-- Regula cere rolul GM, nu „administrator”: un cont tehnic sau alt rol cu drepturi de administrator nu schimbă ghidul.
create function public.ghid_pot_edita() returns boolean language sql stable security definer set search_path to '' as $f$ select public.is_member() and 'GM' in (select public.my_roles()) $f$;

create function public.ghid_editor(p_rol text default null) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
begin
  if not public.ghid_pot_edita() then raise exception 'Ghidul îl schimbă conducerea.' using errcode = '42501'; end if;
  return jsonb_build_object(
    'roluri', (select jsonb_agg(jsonb_build_object('cod', r.code, 'nume', r.name, 'randuri', (select count(*) from public.ghid_randuri g where g.rol = r.code and g.activ),
      'oameni', (select count(*) from public.profiles p where p.active and r.code in (select public.rolurile_omului(p.user_id)))) order by r.position, r.code) from public.roles r),
    'randuri', coalesce((select jsonb_agg(to_jsonb(g) order by array_position(array['regula','fac','raspund','anunt'], g.fel), g.pozitie, g.id) from public.ghid_randuri g where g.rol = p_rol and g.activ), '[]'),
    'atentie', coalesce((select jsonb_agg(t) from (
      select 'Rolul ' || r.name || ' are oameni, dar nu are ghid.' t from public.roles r where not exists (select 1 from public.ghid_randuri g where g.rol = r.code and g.activ) and exists (select 1 from public.profiles p where p.active and r.code in (select public.rolurile_omului(p.user_id)))
      union all select 'La „' || g.text || '” răspund ' || n || ' oameni (' || (select name from public.roles where code = g.rol) || '), nu unul singur.' from public.ghid_randuri g, lateral (select count(*) n from public.profiles p where p.active and g.rol in (select public.rolurile_omului(p.user_id))) c where g.activ and g.fel = 'raspund' and g.unde = 'oriunde' and g.rol <> 'GM' and n > 1
      union all select 'Conducerea are ' || count(*) || ' oameni: hotărâți cine semnează fiecare aprobare.' from public.profiles p where p.active and 'GM' in (select public.rolurile_omului(p.user_id)) having count(*) > 1
      union all select 'La „' || g.text || '” nu răspunde nimeni: rolul ' || (select name from public.roles where code = g.rol) || ' nu are niciun om.' from public.ghid_randuri g where g.activ and g.fel = 'raspund' and not exists (select 1 from public.profiles p where p.active and g.rol in (select public.rolurile_omului(p.user_id)))
      union all select 'Situația „' || g.text || '” (' || (select name from public.roles where code = g.rol) || ') trimite la ' || (select name from public.roles where code = x) || ', unde nu e niciun om.' from public.ghid_randuri g, unnest(g.catre) x where g.activ and not exists (select 1 from public.profiles p where p.active and x in (select public.rolurile_omului(p.user_id)))) a), '[]'));
end $f$;

create function public.ghid_ca_om(p_om uuid) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
begin
  if not public.ghid_pot_edita() then raise exception 'Ghidul altui om îl vede conducerea.' using errcode = '42501'; end if;
  return public.ghid_al_omului(p_om);
end $f$;

-- Pe cine ar vedea un om cu rolul acesta, înainte ca rândul să fie salvat. Nu scrie nimic.
create function public.ghid_proba(p jsonb) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare u uuid; g public.ghid_randuri;
begin
  if not public.ghid_pot_edita() then raise exception 'Ghidul îl schimbă conducerea.' using errcode = '42501'; end if;
  select x.user_id into u from public.profiles x where x.active and p->>'rol' in (select public.rolurile_omului(x.user_id)) order by (x.role_code = p->>'rol') desc, x.full_name limit 1;
  if u is null then return jsonb_build_object('om', null, 'oameni', '[]'::jsonb); end if;
  g := jsonb_populate_record(null::public.ghid_randuri, '{"unde":"oriunde","catre":[],"rezerva":["GM"]}'::jsonb || (p - 'id'));
  return jsonb_build_object('om', (select full_name from public.profiles where user_id = u)) || public.ghid_destinatari(u, g);
end $f$;

-- Un rând nou (fără id) sau schimbarea unuia. Trimite doar câmpurile schimbate; „activ”: false îl scoate din ghid.
create function public.ghid_salveaza(p jsonb) returns bigint language plpgsql security definer set search_path to '' as $f$
declare v public.ghid_randuri; n public.ghid_randuri; ce text;
begin
  if not public.ghid_pot_edita() then raise exception 'Ghidul îl schimbă conducerea.' using errcode = '42501'; end if;
  if p ? 'id' then
    select * into v from public.ghid_randuri where id = (p->>'id')::bigint for update; if v.id is null then raise exception 'Rândul nu mai există.'; end if;
    n := jsonb_populate_record(v, p - array['id', 'rol', 'fel', 'sursa', 'schimbat_de', 'schimbat_la']);
    if to_jsonb(n) = to_jsonb(v) then return v.id; end if;
    update public.ghid_randuri set cheie = n.cheie, text = btrim(n.text), cand = n.cand, cat = n.cat, verificare = n.verificare, unde = n.unde, catre = n.catre, rezerva = n.rezerva, mesaj = n.mesaj, urgent = n.urgent, pozitie = n.pozitie, activ = n.activ, sursa = 'hotarat' where id = v.id;
  else
    n := jsonb_populate_record(null::public.ghid_randuri, '{"cand":"","cat":"","verificare":"","unde":"oriunde","catre":[],"rezerva":["GM"],"mesaj":"altceva","urgent":false,"pozitie":99}'::jsonb || p);
    insert into public.ghid_randuri (rol, fel, cheie, text, cand, cat, verificare, unde, catre, rezerva, mesaj, urgent, pozitie) values (n.rol, n.fel, coalesce(n.cheie, 'r-' || extract(epoch from clock_timestamp())::bigint || '-' || floor(random() * 1000)::int), btrim(n.text), n.cand, n.cat, n.verificare, n.unde, n.catre, n.rezerva, n.mesaj, n.urgent, n.pozitie) returning * into v;
  end if;
  ce := 'Ghidul rolului tău s-a schimbat';                    -- un singur anunț pe zi pentru fiecare om, oricâte rânduri se schimbă
  insert into public.notifications (user_id, kind, title, body, url) select p2.user_id, 'ghid', ce, 'Deschide Ghidul meu.', '#/ghidul-meu' from public.profiles p2
    where p2.active and p2.user_id <> auth.uid() and v.rol in (select public.rolurile_omului(p2.user_id))
      and not exists (select 1 from public.notifications x where x.user_id = p2.user_id and x.kind = 'ghid' and (x.created_at at time zone 'Europe/Bucharest')::date = (now() at time zone 'Europe/Bucharest')::date);
  perform public.act(auth.uid(), null, 'ghid', 'a schimbat ghidul rolului ' || v.rol, '#/ghidul-meu', true);
  return v.id;
exception when check_violation then
  raise exception '%', case when n.fel = 'anunt' and cardinality(coalesce(n.catre, '{}')) = 0 then 'Alege pe cine anunță.' when n.fel in ('fac', 'raspund') and '' in (n.cand, n.cat, n.verificare) then 'Completează când, cât și cum se verifică.' else 'Text prea lung, prea scurt sau nepotrivit.' end;
when unique_violation then
  raise exception '%', case when n.fel = 'raspund' then 'Răspunde deja ' || coalesce((select name from public.roles r join public.ghid_randuri g on g.rol = r.code where g.activ and g.fel = 'raspund' and lower(g.cheie) = lower(n.cheie) limit 1), 'altcineva') || '. Un singur rol răspunde de o responsabilitate.' when n.fel = 'regula' then 'Rolul are deja o regulă de aur. Schimb-o pe aceea.' else 'Rândul acesta există deja la rol.' end;
end $f$;

do $$ declare f regprocedure; begin
  for f in select oid from pg_proc where pronamespace = 'public'::regnamespace and (proname like 'ghid\_%' or proname = 'ghidul_meu') loop execute format('revoke all on function %s from public, anon, authenticated', f); end loop;
end $$;
grant execute on function public.ghidul_meu(), public.ghid_pot_edita(), public.ghid_editor(text), public.ghid_ca_om(uuid), public.ghid_proba(jsonb), public.ghid_salveaza(jsonb) to authenticated, service_role;
commit;
