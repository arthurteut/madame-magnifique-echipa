-- 0052 · Pontajul pe zile și pe oameni; notificările care „sunt pornite și nu vin”
--
-- 1. pontaj_raport(de, până): pentru fiecare tură și fiecare pontaj din interval, ora de intrare și de ieșire,
--    întârzierea, plecarea devreme, orele lucrate și ce lipsește (tură fără pontaj, ieșire uitată).
--    Conducerea vede pe toată lumea; un șef vede echipa lui, în locațiile lui; fiecare om se vede pe sine.
-- 2. push_inscrie(): telefonul se (re)înscrie la notificări și trece pe contul care e logat acum. Până acum un telefon
--    înscris întâi pe alt cont rămânea al aceluia, iar înscrierea nouă era refuzată.
-- 3. push_test(): o notificare de probă către mine, ca omul să vadă pe telefonul lui dacă ajunge.

create or replace function public.pontaj_raport(p_de date, p_pana date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare eu uuid := auth.uid(); tot boolean := public.sees_all(); rez jsonb;
begin
  if not public.is_member() then raise exception 'Nu ai acces.'; end if;
  if p_pana < p_de or p_pana - p_de > 62 then raise exception 'Interval greșit (cel mult două luni).'; end if;
  with ture as (
    select s.id, s.user_id, s.space_id, s.day, s.starts, s.ends, public.tura_start(s) as st, public.tura_sfarsit(s) as sf
    from public.shifts s
    where s.day between p_de and p_pana and (s.user_id = eu or tot or (public.poate_conduce(s.user_id) and public.can_see_space(s.space_id)))
  ), pont as (
    select c.id, c.user_id, c.space_id, c.shift_id, c.clock_in, c.clock_out, (c.clock_in at time zone 'Europe/Bucharest')::date as zi
    from public.clockings c
    where (c.clock_in at time zone 'Europe/Bucharest')::date between p_de - 1 and p_pana + 1
      and (c.user_id = eu or tot or (public.poate_conduce(c.user_id) and public.can_see_space(c.space_id)))
  ), leg as (   -- fiecare pontaj la tura lui: cea notată la clock-in sau tura din aceeași zi și locație
    select p.*, coalesce((select t.id from ture t where t.id = p.shift_id),
      (select t.id from ture t where p.shift_id is null and t.user_id = p.user_id and t.space_id = p.space_id and t.day = p.zi order by abs(extract(epoch from p.clock_in - t.st)) limit 1)) as tura
    from pont p
  ), pe_tura as (
    select t.*, min(l.clock_in) as intrare, case when bool_or(l.clock_in is not null and l.clock_out is null) then null else max(l.clock_out) end as iesire,
      count(l.id) as n, coalesce(sum(extract(epoch from coalesce(l.clock_out, l.clock_in) - l.clock_in)), 0) / 3600.0 as ore
    from ture t left join leg l on l.tura = t.id group by t.id, t.user_id, t.space_id, t.day, t.starts, t.ends, t.st, t.sf
  ), randuri as (
    select user_id, space_id, day as zi, to_char(starts, 'HH24:MI') as prog_de, to_char(ends, 'HH24:MI') as prog_pana, intrare, iesire, ore,
      extract(epoch from sf - st) / 3600.0 as ore_prog,
      case when intrare is not null then greatest(0, round(extract(epoch from intrare - st) / 60.0)) end as intarziere,
      case when iesire is not null then greatest(0, round(extract(epoch from sf - iesire) / 60.0)) end as devreme,
      case when n = 0 then case when sf < now() then 'fara_pontaj' when st <= now() then 'neinceputa' else 'urmeaza' end
           when iesire is null then case when now() > sf + interval '3 hours' then 'fara_iesire' else 'in_tura' end
           else 'ok' end as stare
    from pe_tura
    union all
    select l.user_id, l.space_id, l.zi, null, null, l.clock_in, l.clock_out, extract(epoch from coalesce(l.clock_out, l.clock_in) - l.clock_in) / 3600.0, null, null, null,
      case when l.clock_out is not null then 'fara_tura' when now() > l.clock_in + interval '16 hours' then 'fara_iesire' else 'in_tura' end
    from leg l where l.tura is null and l.zi between p_de and p_pana
  )
  select jsonb_build_object(
    'oameni', coalesce((select jsonb_agg(jsonb_build_object('id', p.user_id, 'nume', p.full_name, 'rol', p.role_code) order by p.full_name)
                        from public.profiles p where p.user_id in (select user_id from randuri)), '[]'::jsonb),
    'randuri', coalesce((select jsonb_agg(jsonb_build_object('u', r.user_id, 'zi', r.zi, 'loc', public.nume_loc(r.space_id), 'prog_de', r.prog_de, 'prog_pana', r.prog_pana,
        'intrare', to_char(r.intrare at time zone 'Europe/Bucharest', 'HH24:MI'), 'iesire', to_char(r.iesire at time zone 'Europe/Bucharest', 'HH24:MI'),
        'iesire_alta_zi', r.iesire is not null and (r.iesire at time zone 'Europe/Bucharest')::date <> (r.intrare at time zone 'Europe/Bucharest')::date,
        'intarziere', r.intarziere, 'devreme', r.devreme, 'ore', round(r.ore::numeric, 2), 'ore_prog', round(r.ore_prog::numeric, 2), 'stare', r.stare)
        order by r.zi desc, r.prog_de nulls last, r.intrare) from randuri r), '[]'::jsonb),
    'tot', tot) into rez;
  return rez;
end $$;
revoke all on function public.pontaj_raport(date, date) from public, anon;
grant execute on function public.pontaj_raport(date, date) to authenticated;

-- Telefonul trece pe contul logat acum, oricine l-a înscris înainte.
create or replace function public.push_inscrie(p_endpoint text, p_p256dh text, p_auth text, p_ua text)
returns int language plpgsql security definer set search_path = public as $$
declare eu uuid := auth.uid();
begin
  if not public.is_member() then raise exception 'Nu ai acces.'; end if;
  if coalesce(p_endpoint, '') !~ '^https://' or coalesce(p_p256dh, '') = '' or coalesce(p_auth, '') = '' then raise exception 'Înscriere incompletă.'; end if;
  delete from public.push_subscriptions where endpoint = p_endpoint and user_id <> eu;
  insert into public.push_subscriptions (endpoint, user_id, p256dh, auth, user_agent) values (p_endpoint, eu, p_p256dh, p_auth, left(coalesce(p_ua, ''), 200))
  on conflict (endpoint) do update set p256dh = excluded.p256dh, auth = excluded.auth, user_agent = excluded.user_agent;
  return (select count(*) from public.push_subscriptions where user_id = eu);
end $$;
revoke all on function public.push_inscrie(text, text, text, text) from public, anon;
grant execute on function public.push_inscrie(text, text, text, text) to authenticated;

-- O notificare de probă către mine (cel mult una la 20 de secunde).
create or replace function public.push_test()
returns jsonb language plpgsql security definer set search_path = public as $$
declare eu uuid := auth.uid(); nid bigint; c public.push_config;
begin
  if not public.is_member() then raise exception 'Nu ai acces.'; end if;
  if exists (select 1 from public.notifications where user_id = eu and kind = 'test' and created_at > now() - interval '20 seconds') then raise exception 'Abia ai trimis o probă. Mai așteaptă câteva secunde.'; end if;
  select * into c from public.push_config where id = 1;
  insert into public.notifications (user_id, kind, title, body, url) values (eu, 'test', 'Probă: notificările merg', 'Dacă vezi mesajul acesta pe telefon, totul e în regulă.', '#/tablou') returning id into nid;
  return jsonb_build_object('id', nid, 'telefoane', (select count(*) from public.push_subscriptions where user_id = eu),
    'server', coalesce(c.function_url, '') <> '' and coalesce(c.vapid_private, '') <> '');
end $$;
revoke all on function public.push_test() from public, anon;
grant execute on function public.push_test() to authenticated;
