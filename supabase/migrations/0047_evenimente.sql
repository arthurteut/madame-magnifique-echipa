-- 0047 · Calendarul de evenimente (B2B)
--
-- Responsabilul B2B trece aici evenimentele contractate și alege oamenii din echipă care trebuie să știe de ele.
--   - fiecare om adăugat e anunțat pe loc; la fel când se schimbă data, ora sau locul, când e scos și când evenimentul e anulat
--   - în seara dinaintea evenimentului (de la 18:00) fiecare om primește un memento
--   - conducerea și B2B văd tot; ceilalți văd doar evenimentele la care au fost adăugați
--   - evenimentele ajung în Google Calendar printr-un flux iCalendar cu adresă secretă (funcția Edge `calendar-evenimente`)

create table if not exists public.evenimente (
  id          bigint generated always as identity primary key,
  titlu       text not null check (length(trim(titlu)) > 0),
  client      text not null default '',
  zi          date not null,
  ora_start   time not null,
  ora_sfarsit time,
  loc         text not null default '',
  detalii     text not null default '',
  anulat      boolean not null default false,
  versiune    int not null default 0,
  creat_de    uuid default auth.uid(),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index if not exists evenimente_zi on public.evenimente (zi);
create table if not exists public.evenimente_oameni (
  eveniment_id bigint not null references public.evenimente (id) on delete cascade,
  user_id      uuid not null references public.profiles (user_id) on delete cascade,
  adaugat_la   timestamptz not null default now(),
  primary key (eveniment_id, user_id)
);
create index if not exists evenimente_oameni_om on public.evenimente_oameni (user_id);
-- Adresa fluxului pentru Google Calendar: cine o are vede evenimentele, deci e secretă și se poate schimba.
create table if not exists public.evenimente_flux (
  id    int primary key default 1 check (id = 1),
  cheie text not null default replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
);
-- Tabelele se citesc și se scriu doar prin funcțiile de mai jos.
alter table public.evenimente enable row level security;
alter table public.evenimente_oameni enable row level security;
alter table public.evenimente_flux enable row level security;

-- Cine ține calendarul: conducerea și coordonatorul B2B (rolul CB2B).
create or replace function public.evenimente_sef()
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_member() and (public.sees_all() or exists (select 1 from public.my_roles() r where r = 'CB2B'))
$$;
revoke all on function public.evenimente_sef() from public, anon;
grant execute on function public.evenimente_sef() to authenticated;

-- „joi, 12 decembrie · 14:00–18:00 · Hotel X”
create or replace function public.eveniment_cand(e public.evenimente)
returns text language sql stable as $$
  select (array['luni','marți','miercuri','joi','vineri','sâmbătă','duminică'])[extract(isodow from e.zi)::int] || ', ' || extract(day from e.zi)::int || ' '
      || (array['ianuarie','februarie','martie','aprilie','mai','iunie','iulie','august','septembrie','octombrie','noiembrie','decembrie'])[extract(month from e.zi)::int]
      || ' · ' || to_char(e.ora_start, 'HH24:MI') || coalesce('–' || to_char(e.ora_sfarsit, 'HH24:MI'), '')
      || case when trim(e.loc) <> '' then ' · ' || trim(e.loc) else '' end
$$;

create or replace function public.eveniment_json(e public.evenimente)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', e.id, 'titlu', e.titlu, 'client', e.client, 'zi', e.zi, 'ora_start', to_char(e.ora_start, 'HH24:MI'),
    'ora_sfarsit', to_char(e.ora_sfarsit, 'HH24:MI'), 'loc', e.loc, 'detalii', e.detalii, 'anulat', e.anulat, 'cand', public.eveniment_cand(e),
    'eu', exists (select 1 from public.evenimente_oameni o where o.eveniment_id = e.id and o.user_id = auth.uid()),
    'oameni', coalesce((select jsonb_agg(jsonb_build_object('id', p.user_id, 'nume', p.full_name, 'rol', p.role_code) order by p.full_name)
                        from public.evenimente_oameni o join public.profiles p on p.user_id = o.user_id where o.eveniment_id = e.id), '[]'::jsonb))
$$;
revoke all on function public.eveniment_json(public.evenimente) from public, anon, authenticated;

-- Evenimentele dintr-un interval: toate pentru cine ține calendarul, ale mele pentru ceilalți.
create or replace function public.evenimente_lista(p_de date, p_pana date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare sef boolean := public.evenimente_sef();
begin
  if not public.is_member() then raise exception 'Nu ai acces.'; end if;
  return jsonb_build_object('sef', sef,
    'evenimente', coalesce((select jsonb_agg(public.eveniment_json(e) order by e.zi, e.ora_start, e.id) from public.evenimente e
      where e.zi between p_de and p_pana
        and (sef or exists (select 1 from public.evenimente_oameni o where o.eveniment_id = e.id and o.user_id = auth.uid()))), '[]'::jsonb),
    'oameni', case when sef then coalesce((select jsonb_agg(jsonb_build_object('id', p.user_id, 'nume', p.full_name, 'rol', p.role_code) order by p.full_name)
                                           from public.profiles p where p.active), '[]'::jsonb) else '[]'::jsonb end);
end $$;
revoke all on function public.evenimente_lista(date, date) from public, anon;
grant execute on function public.evenimente_lista(date, date) to authenticated;

-- Pune sau schimbă un eveniment și anunță pe fiecare om atins de schimbare, o singură dată.
create or replace function public.eveniment_pune(p_id bigint, p_titlu text, p_client text, p_zi date, p_ora_start time, p_ora_sfarsit time,
  p_loc text, p_detalii text, p_oameni uuid[])
returns jsonb language plpgsql security definer set search_path = public as $$
declare e public.evenimente; vechi public.evenimente; eu uuid := auth.uid(); nou boolean := p_id is null; mutat boolean := false; refacut boolean := false;
  alesi uuid[]; cand text; rezumat text;
begin
  if not public.evenimente_sef() then raise exception 'Doar B2B și conducerea pot ține calendarul de evenimente.'; end if;
  if length(trim(coalesce(p_titlu, ''))) = 0 then raise exception 'Scrie numele evenimentului.'; end if;
  if p_zi is null or p_ora_start is null then raise exception 'Alege ziua și ora de început.'; end if;
  select coalesce(array_agg(distinct p.user_id), '{}') into alesi from public.profiles p where p.active and p.user_id = any(coalesce(p_oameni, '{}'));
  if nou then
    insert into public.evenimente (titlu, client, zi, ora_start, ora_sfarsit, loc, detalii)
    values (trim(p_titlu), trim(coalesce(p_client, '')), p_zi, p_ora_start, p_ora_sfarsit, trim(coalesce(p_loc, '')), trim(coalesce(p_detalii, ''))) returning * into e;
  else
    select * into vechi from public.evenimente where id = p_id for update;
    if not found then raise exception 'Evenimentul nu mai există.'; end if;
    mutat := (vechi.zi, vechi.ora_start, vechi.ora_sfarsit, vechi.loc) is distinct from (p_zi, p_ora_start, p_ora_sfarsit, trim(coalesce(p_loc, '')));
    refacut := vechi.anulat;
    update public.evenimente set titlu = trim(p_titlu), client = trim(coalesce(p_client, '')), zi = p_zi, ora_start = p_ora_start, ora_sfarsit = p_ora_sfarsit,
      loc = trim(coalesce(p_loc, '')), detalii = trim(coalesce(p_detalii, '')), anulat = false, versiune = versiune + 1, updated_at = now()
    where id = p_id returning * into e;
  end if;
  cand := public.eveniment_cand(e);
  rezumat := cand || case when e.client <> '' then E'\nClient: ' || e.client else '' end || case when e.detalii <> '' then E'\n' || e.detalii else '' end;
  -- scoși
  insert into public.notifications (user_id, kind, title, body, url)
  select o.user_id, 'eveniment', 'Nu mai ești la evenimentul: ' || e.titlu, cand, '#/evenimente'
  from public.evenimente_oameni o where o.eveniment_id = e.id and not (o.user_id = any(alesi)) and o.user_id is distinct from eu;
  -- rămași, dacă s-a mutat sau a fost repus după anulare
  insert into public.notifications (user_id, kind, title, body, url)
  select o.user_id, 'eveniment', case when refacut then 'Evenimentul are loc din nou: ' else 'S-a schimbat evenimentul: ' end || e.titlu, left(rezumat, 400), '#/evenimente?e=' || e.id
  from public.evenimente_oameni o where o.eveniment_id = e.id and o.user_id = any(alesi) and (mutat or refacut) and o.user_id is distinct from eu;
  -- adăugați
  insert into public.notifications (user_id, kind, title, body, url)
  select u, 'eveniment', 'Ești la evenimentul: ' || e.titlu, left(rezumat, 400), '#/evenimente?e=' || e.id
  from unnest(alesi) u where not exists (select 1 from public.evenimente_oameni o where o.eveniment_id = e.id and o.user_id = u) and u is distinct from eu;
  delete from public.evenimente_oameni o where o.eveniment_id = e.id and not (o.user_id = any(alesi));
  insert into public.evenimente_oameni (eveniment_id, user_id) select e.id, u from unnest(alesi) u on conflict do nothing;
  perform public.act(eu, null, 'eveniment', case when nou then 'a pus evenimentul: ' else 'a schimbat evenimentul: ' end || e.titlu || ' (' || cand || ')', '#/evenimente?e=' || e.id);
  return public.eveniment_json(e);
end $$;
revoke all on function public.eveniment_pune(bigint, text, text, date, time, time, text, text, uuid[]) from public, anon;
grant execute on function public.eveniment_pune(bigint, text, text, date, time, time, text, text, uuid[]) to authenticated;

create or replace function public.eveniment_anuleaza(p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare e public.evenimente; eu uuid := auth.uid();
begin
  if not public.evenimente_sef() then raise exception 'Doar B2B și conducerea pot ține calendarul de evenimente.'; end if;
  update public.evenimente set anulat = true, versiune = versiune + 1, updated_at = now() where id = p_id and not anulat returning * into e;
  if not found then raise exception 'Evenimentul nu există sau e deja anulat.'; end if;
  insert into public.notifications (user_id, kind, title, body, url)
  select o.user_id, 'eveniment', 'Eveniment anulat: ' || e.titlu, public.eveniment_cand(e), '#/evenimente?e=' || e.id
  from public.evenimente_oameni o where o.eveniment_id = e.id and o.user_id is distinct from eu;
  perform public.act(eu, null, 'eveniment', 'a anulat evenimentul: ' || e.titlu || ' (' || public.eveniment_cand(e) || ')', '#/evenimente?e=' || e.id);
  return public.eveniment_json(e);
end $$;
revoke all on function public.eveniment_anuleaza(bigint) from public, anon;
grant execute on function public.eveniment_anuleaza(bigint) to authenticated;

-- Mementoul din seara dinainte (18:00–21:00), o dată de om și eveniment. Cine a fost adăugat în ultimele 3 ore abia a aflat.
create or replace function public.evenimente_mementouri()
returns int language plpgsql security definer set search_path = public as $$
declare acum timestamp := now() at time zone 'Europe/Bucharest'; r record; n int := 0;
begin
  if acum::time < '18:00' or acum::time >= '21:00' then return 0; end if;
  for r in select e.*, o.user_id as om from public.evenimente e join public.evenimente_oameni o on o.eveniment_id = e.id join public.profiles p on p.user_id = o.user_id
           where e.zi = acum::date + 1 and not e.anulat and p.active and o.adaugat_la < now() - interval '3 hours' loop
    if public.o_data('eveniment:maine:' || r.id || ':' || r.om || ':' || r.zi) then
      insert into public.notifications (user_id, kind, title, body, url)
      values (r.om, 'memento', 'Mâine: ' || r.titlu, to_char(r.ora_start, 'HH24:MI') || coalesce('–' || to_char(r.ora_sfarsit, 'HH24:MI'), '')
        || case when r.loc <> '' then ' · ' || r.loc else '' end || case when r.detalii <> '' then E'\n' || left(r.detalii, 300) else '' end, '#/evenimente?e=' || r.id);
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;
revoke all on function public.evenimente_mementouri() from public, anon, authenticated;

-- Adresa secretă a fluxului, pentru cine ține calendarul; „schimbă” o înlocuiește (cea veche nu mai merge).
create or replace function public.evenimente_flux_cheie(p_schimba boolean default false)
returns text language plpgsql security definer set search_path = public as $$
declare k text;
begin
  if not public.evenimente_sef() then raise exception 'Nu ai acces.'; end if;
  insert into public.evenimente_flux (id) values (1) on conflict (id) do nothing;
  if p_schimba then update public.evenimente_flux set cheie = replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '') where id = 1; end if;
  select cheie into k from public.evenimente_flux where id = 1;
  return k;
end $$;
revoke all on function public.evenimente_flux_cheie(boolean) from public, anon;
grant execute on function public.evenimente_flux_cheie(boolean) to authenticated;

-- Fluxul iCalendar. Îl cere funcția Edge cu cheia din adresă; fără cheia bună nu întoarce nimic.
create or replace function public.ics_text(t text)
returns text language sql immutable as $$
  select replace(replace(replace(replace(replace(coalesce(t, ''), E'\\', E'\\\\'), ';', E'\;'), ',', E'\\,'), E'\r', ''), E'\n', E'\\n')
$$;
create or replace function public.evenimente_ics(p_cheie text)
returns text language plpgsql stable security definer set search_path = public as $$
declare rez text; fmt constant text := 'YYYYMMDD"T"HH24MISS"Z"';
begin
  if p_cheie is null or length(p_cheie) < 32 or not exists (select 1 from public.evenimente_flux f where f.cheie = p_cheie) then return null; end if;
  select string_agg(
    E'BEGIN:VEVENT\r\nUID:eveniment-' || e.id || E'@echipa.madamemagnifique.ro\r\nSEQUENCE:' || e.versiune
    || E'\r\nDTSTAMP:' || to_char(e.updated_at at time zone 'UTC', fmt)
    || E'\r\nDTSTART:' || to_char(x.de at time zone 'UTC', fmt) || E'\r\nDTEND:' || to_char(x.pana at time zone 'UTC', fmt)
    || E'\r\nSUMMARY:' || public.ics_text(case when e.anulat then 'ANULAT: ' else '' end || e.titlu || case when e.client <> '' then ' · ' || e.client else '' end)
    || case when e.loc <> '' then E'\r\nLOCATION:' || public.ics_text(e.loc) else '' end
    || E'\r\nDESCRIPTION:' || public.ics_text(concat_ws(E'\n', nullif(e.detalii, ''),
         'Echipa: ' || coalesce((select string_agg(p.full_name, ', ' order by p.full_name) from public.evenimente_oameni o join public.profiles p on p.user_id = o.user_id where o.eveniment_id = e.id), 'nimeni încă'),
         'https://echipa.madamemagnifique.ro/#/evenimente?e=' || e.id))
    || E'\r\nSTATUS:' || case when e.anulat then 'CANCELLED' else 'CONFIRMED' end || E'\r\nEND:VEVENT', E'\r\n' order by e.zi, e.ora_start, e.id)
  into rez
  from public.evenimente e
  cross join lateral (select (e.zi + e.ora_start) at time zone 'Europe/Bucharest' as de,
    case when e.ora_sfarsit is null then (e.zi + e.ora_start + interval '2 hours') at time zone 'Europe/Bucharest'
         when e.ora_sfarsit <= e.ora_start then (e.zi + 1 + e.ora_sfarsit) at time zone 'Europe/Bucharest'
         else (e.zi + e.ora_sfarsit) at time zone 'Europe/Bucharest' end as pana) x
  where e.zi >= current_date - 90;
  return E'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Madame Magnifique//Evenimente//RO\r\nCALSCALE:GREGORIAN\r\nMETHOD:PUBLISH\r\nX-WR-CALNAME:Evenimente Madame\r\nX-WR-TIMEZONE:Europe/Bucharest\r\n'
    || coalesce(rez || E'\r\n', '') || E'END:VCALENDAR\r\n';
end $$;
revoke all on function public.evenimente_ics(text) from public;
grant execute on function public.evenimente_ics(text) to anon, authenticated;

do $$ begin
  perform cron.unschedule('evenimente-mementouri') where exists (select 1 from cron.job where jobname = 'evenimente-mementouri');
  perform cron.schedule('evenimente-mementouri', '*/5 * * * *', 'select public.evenimente_mementouri()');
exception when undefined_table or undefined_function or invalid_schema_name then
  raise notice 'pg_cron nu e disponibil: mementourile de evenimente nu pleacă singure';
end $$;
