-- 0103: un om din echipă pune turele rolului lui (ex.: un livrator pentru livratori), fără Orarul general.
-- Dreptul stă în orar_echipe, câte un rând de om, scris numai din bază, după acordul conducerii. Migrarea nu dă dreptul nimănui.
-- Nu schimbă nicio funcție, regulă sau tabelă existentă: orar_sef rămâne fals pentru el, deci nu vede și nu schimbă turele altor roluri.
-- Dreptul ține cât omul are chiar rolul acela. Notificările și jurnalul sunt cele din Orarul general.
-- Întoarcere: supabase/revenire/0103_inapoi.sql. Fără funcțiile acestea, pagina nu arată ecranul.
begin;
-- Fără cheie străină spre profiles: a doua cale profiles–roles ar bloca admin-users (vezi 0040).
create table public.orar_echipe (user_id uuid primary key references auth.users(id) on delete cascade, rol text not null references public.roles(code), pus_la timestamptz not null default now(), nota text not null default '');
alter table public.orar_echipe enable row level security;
revoke all on public.orar_echipe from public, anon, authenticated;

create function public.orar_echipa_rol() returns text language sql stable security definer set search_path to '' as $f$
  select e.rol from public.orar_echipe e join public.profiles p on p.user_id = e.user_id and p.active and p.role_code = e.rol where e.user_id = auth.uid() $f$;

create function public.orar_echipa() returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare r text := public.orar_echipa_rol(); azi date := (now() at time zone 'Europe/Bucharest')::date;
begin
  if r is null then raise exception 'Turele le pune cine face programul echipei.' using errcode = '42501'; end if;
  return jsonb_build_object('rol', r, 'azi', azi, 'zile', (select jsonb_agg(azi + i order by i) from generate_series(0, 13) i),
    'oameni', (select jsonb_agg(jsonb_build_object('id', p.user_id, 'nume', p.full_name, 'eu', p.user_id = auth.uid()) order by p.user_id <> auth.uid(), p.full_name) from public.profiles p where p.active and p.role_code = r),
    'locatii', (select jsonb_agg(jsonb_build_object('id', s.id, 'nume', public.nume_loc(s.id)) order by s.type desc, s.position) from public.spaces s where s.type in ('magazin', 'productie')),
    'ture', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'om', t.user_id, 'nume', p.full_name, 'zi', t.day, 'de_la', to_char(t.starts, 'HH24:MI'), 'pana', to_char(t.ends, 'HH24:MI'), 'loc', public.nume_loc(t.space_id)) order by t.day, t.starts, p.full_name)
      from public.shifts t join public.profiles p on p.user_id = t.user_id where p.role_code = r and p.active and t.day between azi and azi + 13), '[]'));
end $f$;

create function public.orar_echipa_pune(p_om uuid, p_zile date[], p_de_la time, p_pana time, p_loc text) returns integer language plpgsql security definer set search_path to '' as $f$
declare r text := public.orar_echipa_rol(); azi date := (now() at time zone 'Europe/Bucharest')::date; z date; n int := 0;
begin
  if r is null then raise exception 'Turele le pune cine face programul echipei.' using errcode = '42501'; end if;
  if not exists (select 1 from public.profiles p where p.user_id = p_om and p.active and p.role_code = r) then raise exception 'Pui ture numai pentru echipa ta.' using errcode = '42501'; end if;
  if coalesce(cardinality(p_zile), 0) = 0 then raise exception 'Alege ziua.'; end if;
  if exists (select 1 from unnest(p_zile) x where x is null or x < azi or x > azi + 13) then raise exception 'Alege zile din următoarele două săptămâni.'; end if;
  if p_de_la is null or p_pana is null then raise exception 'Scrie ora.'; end if;
  if p_pana <= p_de_la then raise exception 'Ora de sfârșit trebuie să fie după cea de început.'; end if;
  if not exists (select 1 from public.spaces s where s.id = p_loc and s.type in ('magazin', 'productie')) then raise exception 'Alege locul.'; end if;
  perform pg_advisory_xact_lock(hashtext('orar_echipa' || p_om));
  perform set_config('orar.in_masa', '1', true);
  for z in select distinct x from unnest(p_zile) x order by x loop
    -- Aceeași tură trimisă încă o dată (răspuns pierdut pe drum) nu se dublează și nu dă eroare.
    continue when exists (select 1 from public.shifts t where t.user_id = p_om and t.day = z and t.space_id = p_loc and t.starts = p_de_la and t.ends = p_pana);
    if exists (select 1 from public.shifts t where t.user_id = p_om and t.day = z and t.starts < p_pana and t.ends > p_de_la) then
      raise exception '% are deja o tură care se suprapune în %.', (select p.full_name from public.profiles p where p.user_id = p_om), to_char(z, 'DD.MM'); end if;
    insert into public.shifts (user_id, space_id, day, starts, ends, created_by) values (p_om, p_loc, z, p_de_la, p_pana, auth.uid()); n := n + 1;
  end loop;
  perform set_config('orar.in_masa', '', true);
  if n > 0 then perform public.orar_notifica_masa(now(), 'a pus ture'); end if;
  return n;
end $f$;

create function public.orar_echipa_sterge(p_id bigint) returns void language plpgsql security definer set search_path to '' as $f$
declare r text := public.orar_echipa_rol(); t public.shifts;
begin
  if r is null then raise exception 'Turele le pune cine face programul echipei.' using errcode = '42501'; end if;
  select s.* into t from public.shifts s where s.id = p_id; if not found then return; end if;
  if not exists (select 1 from public.profiles p where p.user_id = t.user_id and p.role_code = r) then raise exception 'Scoți numai turele echipei tale.' using errcode = '42501'; end if;
  if t.day < (now() at time zone 'Europe/Bucharest')::date then raise exception 'Ziua a trecut. Tura rămâne în orar.'; end if;
  delete from public.shifts s where s.id = p_id;
end $f$;
revoke all on function public.orar_echipa_rol(), public.orar_echipa(), public.orar_echipa_pune(uuid, date[], time, time, text), public.orar_echipa_sterge(bigint) from public, anon;
grant execute on function public.orar_echipa_rol(), public.orar_echipa(), public.orar_echipa_pune(uuid, date[], time, time, text), public.orar_echipa_sterge(bigint) to authenticated;
commit;
