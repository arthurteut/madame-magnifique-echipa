-- 0087 · Academia pe „Acum”, la conducere: cine a intrat, ce lecții a deschis și a terminat, ce teste a dat. Cere 0086 (horeca.doar_conducerea).
-- Lecția terminată și testul se scriu deja (lesson_progress, quiz_attempts). Aici se adaugă numai intrarea: un rând pe om și zi, cu prima oră și lecțiile deschise.
begin;
create table public.academie_zile (
  user_id uuid not null references public.profiles (user_id) on delete cascade, zi date not null, prima_la timestamptz not null default now(), lectii bigint[] not null default '{}', primary key (user_id, zi));
alter table public.academie_zile enable row level security;
revoke all on public.academie_zile from public, anon, authenticated;

-- Omul scrie numai pentru el și numai azi. O lecție se ține dacă are voie să vadă cursul ei.
create function public.academie_intrare(p_lectie bigint default null) returns void language plpgsql security definer set search_path to '' as $f$
declare l bigint := (select x.id from public.lessons x where x.id = p_lectie and public.can_see_course(x.course_id));
begin
  if not public.is_member() then return; end if;
  insert into public.academie_zile as a (user_id, zi, lectii) values (auth.uid(), (now() at time zone 'Europe/Bucharest')::date, case when l is null then '{}' else array[l] end)
  on conflict (user_id, zi) do update set lectii = case when l is null or l = any (a.lectii) then a.lectii else a.lectii || l end;
end $f$;

-- Ultimele 7 zile, om cu om. „din” = prima zi din care intrările se înregistrează; pentru zilele dinainte pagina spune că nu se înregistrau, nu că n-a intrat nimeni.
do $$ begin execute format($q$create function public.academie_conducere() returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare azi date := (now() at time zone 'Europe/Bucharest')::date;
begin
  perform horeca.doar_conducerea();
  return jsonb_build_object('azi', azi, 'din', %L::date, 'oameni', coalesce((with
    t as (select g.user_id, (g.done_at at time zone 'Europe/Bucharest')::date zi, g.done_at la, 'lectie' fel, l.title titlu, c.title curs, null::int scor, null::int din, null::boolean trecut from public.lesson_progress g join public.lessons l on l.id = g.lesson_id join public.courses c on c.id = l.course_id where g.done_at >= (azi - 6)::timestamp at time zone 'Europe/Bucharest'
      union all select q.user_id, (q.created_at at time zone 'Europe/Bucharest')::date, q.created_at, 'test', c.title, c.title, q.score, q.total, q.passed from public.quiz_attempts q join public.courses c on c.id = q.course_id where q.created_at >= (azi - 6)::timestamp at time zone 'Europe/Bucharest'),
    z as (select user_id, zi from t union select user_id, zi from public.academie_zile where zi >= azi - 6)
    select jsonb_agg(jsonb_build_object('user_id', z.user_id, 'nume', p.full_name, 'rol', p.role_code, 'zi', z.zi, 'intrat', a.prima_la,
        'deschise', coalesce((select jsonb_agg(jsonb_build_object('titlu', l.title, 'curs', c.title) order by array_position(a.lectii, l.id)) from public.lessons l join public.courses c on c.id = l.course_id where l.id = any (a.lectii)
                              and not exists (select 1 from public.lesson_progress g where g.user_id = z.user_id and g.lesson_id = l.id)), '[]'),
        'terminate', coalesce((select jsonb_agg(jsonb_build_object('titlu', t.titlu, 'curs', t.curs) order by t.la) from t where t.user_id = z.user_id and t.zi = z.zi and t.fel = 'lectie'), '[]'),
        'teste', coalesce((select jsonb_agg(jsonb_build_object('curs', t.curs, 'scor', t.scor, 'din', t.din, 'trecut', t.trecut) order by t.la) from t where t.user_id = z.user_id and t.zi = z.zi and t.fel = 'test'), '[]')) order by z.zi desc, p.full_name)
    from z join public.profiles p on p.user_id = z.user_id and p.role_code <> 'GM' left join public.academie_zile a on a.user_id = z.user_id and a.zi = z.zi), '[]'));
end $f$ $q$, (now() at time zone 'Europe/Bucharest')::date); end $$;
revoke all on function public.academie_intrare(bigint), public.academie_conducere() from public, anon, authenticated;
grant execute on function public.academie_intrare(bigint), public.academie_conducere() to authenticated;
commit;
