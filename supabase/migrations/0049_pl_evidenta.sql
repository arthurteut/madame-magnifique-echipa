-- 0049 · Evidența operațională a responsabilului
--
-- Pe lângă P&L-ul din contabilitate, fiecare responsabil (RL pe magazinul lui, CB2B pe B2B) ține lunar evidența lui,
-- din Gesto și din facturi: vânzările, marfa primită, consumabilele. Cele două nu se amestecă; pagina le pune alături.
--   - pe 1 ale lunii primește sarcina pentru luna încheiată; pe 4, un memento dacă n-a trimis
--   - termenul e 5; pe 6 conducerea află cine nu a trimis
--   - „Trimite luna” o închide și anunță conducerea; „Redeschide” o face din nou de scris

create table if not exists public.pl_evidenta (
  book_id    bigint not null references public.pl_books (id) on delete cascade,
  month      int not null check (month between 1 and 12),
  data       jsonb not null default '{}' check (jsonb_typeof(data) = 'object'),
  note       text not null default '',
  trimis_la  timestamptz,
  trimis_de  uuid,
  updated_at timestamptz not null default now(),
  updated_by uuid,
  primary key (book_id, month)
);
alter table public.pl_evidenta enable row level security;   -- doar prin funcțiile de mai jos

create or replace function public.pl_luna_text(p_luna int, p_an int)
returns text language sql immutable as $$
  select (array['ianuarie','februarie','martie','aprilie','mai','iunie','iulie','august','septembrie','octombrie','noiembrie','decembrie'])[p_luna] || ' ' || p_an
$$;

-- E al meu P&L-ul acesta?
create or replace function public.pl_e_al_meu(p_book bigint)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.pl_books b where b.id = p_book and b.settings ->> 'bucata' in (select public.pl_bucatile_omului(auth.uid())))
$$;
revoke all on function public.pl_e_al_meu(bigint) from public, anon, authenticated;

-- Evidențele: ale mele, sau toate pentru conducere.
create or replace function public.pl_evidente()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare sef boolean := public.can_use_pl();
begin
  if not public.is_member() then raise exception 'Nu ai acces.'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('book_id', e.book_id, 'month', e.month, 'data', e.data, 'note', e.note, 'trimis_la', e.trimis_la,
      'trimis_de', (select full_name from public.profiles where user_id = e.trimis_de), 'updated_at', e.updated_at) order by e.book_id, e.month)
    from public.pl_evidenta e where sef or public.pl_e_al_meu(e.book_id)), '[]'::jsonb);
end $$;
revoke all on function public.pl_evidente() from public, anon;
grant execute on function public.pl_evidente() to authenticated;

-- Responsabilul scrie: doar sume, doar pe liniile lui, doar cât luna nu e trimisă și nu e din viitor.
create or replace function public.pl_evidenta_scrie(p_book bigint, p_month int, p_data jsonb, p_note text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare eu uuid := auth.uid(); b public.pl_books; curat jsonb; azi date := (now() at time zone 'Europe/Bucharest')::date;
  chei constant text[] := array['bauturi','food','retail','altev','retururi','laborator','cafea','ambalaje','cost_retail','alte_cogs','curatenie','mentenanta','birou','alte_controlabile',
    'b2b_horeca','b2b_firme','b2b_evenimente','b2b_magazine','b2b_transport','b2b_ambalaje','b2b_comisioane'];
begin
  select * into b from public.pl_books where id = p_book;
  if not found or not public.pl_e_al_meu(p_book) then raise exception 'Poți completa doar evidența ta.'; end if;
  if p_month not between 1 and 12 or make_date(b.year, p_month, 1) > azi then raise exception 'Luna aceasta nu a început încă.'; end if;
  if exists (select 1 from public.pl_evidenta where book_id = p_book and month = p_month and trimis_la is not null) then raise exception 'Luna e trimisă. Redeschide-o ca să o schimbi.'; end if;
  select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) into curat from jsonb_each(coalesce(p_data, '{}'::jsonb)) e (k, v) where k = any(chei) and jsonb_typeof(v) = 'number' and (v #>> '{}')::numeric >= 0;
  insert into public.pl_evidenta (book_id, month, data, note, updated_at, updated_by) values (p_book, p_month, curat, left(coalesce(p_note, ''), 2000), now(), eu)
  on conflict (book_id, month) do update set data = excluded.data, note = excluded.note, updated_at = now(), updated_by = eu;
  return curat;
end $$;
revoke all on function public.pl_evidenta_scrie(bigint, int, jsonb, text) from public, anon;
grant execute on function public.pl_evidenta_scrie(bigint, int, jsonb, text) to authenticated;

-- Trimite luna (o închide și anunță conducerea) sau o redeschide.
create or replace function public.pl_evidenta_trimite(p_book bigint, p_month int, p_trimite boolean, p_rezumat text default '')
returns jsonb language plpgsql security definer set search_path = public as $$
declare eu uuid := auth.uid(); b public.pl_books; e public.pl_evidenta; luna text; nume text := (select full_name from public.profiles where user_id = auth.uid());
begin
  select * into b from public.pl_books where id = p_book;
  if not found or not public.pl_e_al_meu(p_book) then raise exception 'Poți trimite doar evidența ta.'; end if;
  select * into e from public.pl_evidenta where book_id = p_book and month = p_month for update;
  if not found or e.data = '{}'::jsonb then raise exception 'Completează întâi luna.'; end if;
  luna := public.pl_luna_text(p_month, b.year);
  if p_trimite and e.trimis_la is null then
    update public.pl_evidenta set trimis_la = now(), trimis_de = eu where book_id = p_book and month = p_month;
    perform public.anunta_conducerea(eu, 'Evidența lunii trimisă: ' || b.name || ', ' || luna, nume || ' a trimis evidența. ' || left(coalesce(p_rezumat, ''), 300), '#/pl?b=' || p_book || '&tab=luna&m=' || p_month, null);
    perform public.act(eu, null, 'pl', 'a trimis evidența pe ' || luna || ' (' || b.name || ')', '#/pl-meu?b=' || p_book || '&tab=evidenta&m=' || p_month);
  elsif not p_trimite and e.trimis_la is not null then
    update public.pl_evidenta set trimis_la = null, trimis_de = null where book_id = p_book and month = p_month;
    perform public.anunta_conducerea(eu, 'Evidența lunii redeschisă: ' || b.name || ', ' || luna, nume || ' a redeschis evidența ca să o corecteze.', '#/pl?b=' || p_book || '&tab=luna&m=' || p_month, null);
    perform public.act(eu, null, 'pl', 'a redeschis evidența pe ' || luna || ' (' || b.name || ')', '#/pl-meu?b=' || p_book || '&tab=evidenta&m=' || p_month);
  end if;
  return jsonb_build_object('trimis_la', (select trimis_la from public.pl_evidenta where book_id = p_book and month = p_month));
end $$;
revoke all on function public.pl_evidenta_trimite(bigint, int, boolean, text) from public, anon;
grant execute on function public.pl_evidenta_trimite(bigint, int, boolean, text) to authenticated;

-- Sarcina de pe 1, mementoul de pe 4 și lista de pe 6 pentru conducere. Fiecare o singură dată.
create or replace function public.pl_evidenta_mementouri(p_azi date default null)
returns int language plpgsql security definer set search_path = public as $$
declare acum timestamp := now() at time zone 'Europe/Bucharest'; azi date := coalesce(p_azi, (now() at time zone 'Europe/Bucharest')::date);
  l date := (date_trunc('month', coalesce(p_azi, (now() at time zone 'Europe/Bucharest')::date)) - interval '1 month')::date;
  an int := extract(year from l)::int; lu int := extract(month from l)::int; luna text := public.pl_luna_text(lu, an); zi int := extract(day from azi)::int; r record; n int := 0; lipsa text;
begin
  if p_azi is null and (acum::time < '09:00' or acum::time >= '12:00') then return 0; end if;
  if zi not in (1, 4, 6) then return 0; end if;
  if zi = 6 then
    select string_agg(b.name, ', ' order by b.name) into lipsa from public.pl_books b
    where b.year = an and b.settings ? 'bucata' and not exists (select 1 from public.pl_evidenta e where e.book_id = b.id and e.month = lu and e.trimis_la is not null);
    if lipsa is not null and public.o_data('pl:evidenta:lipsa:' || l) then
      perform public.anunta_conducerea(null, 'Evidența pe ' || luna || ' nu e trimisă', 'Termenul a fost 5. Lipsesc: ' || lipsa || '.', '#/pl?b=t' || an || '&tab=raport', null);
      n := 1;
    end if;
    return n;
  end if;
  for r in select b.id, b.name, p.user_id from public.pl_books b join public.profiles p on p.active and exists (select 1 from public.pl_bucatile_omului(p.user_id) x where x = b.settings ->> 'bucata')
           where b.year = an and b.settings ? 'bucata' and not exists (select 1 from public.pl_evidenta e where e.book_id = b.id and e.month = lu and e.trimis_la is not null) loop
    if public.o_data('pl:evidenta:' || zi || ':' || r.id || ':' || r.user_id || ':' || l) then
      insert into public.notifications (user_id, kind, title, body, url)
      values (r.user_id, case when zi = 1 then 'pl' else 'memento' end,
        case when zi = 1 then 'De completat: evidența pe ' || luna || ' · ' || r.name else 'Mâine e termenul: evidența pe ' || luna || ' · ' || r.name end,
        case when zi = 1 then 'Treci vânzările din Gesto și cheltuielile din facturi, apoi apasă „Trimite luna”. Termen: 5 ale lunii.' else 'Evidența lunii nu e încă trimisă. Termenul e 5 ale lunii.' end,
        '#/pl-meu?b=' || r.id || '&tab=evidenta&m=' || lu);
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;
revoke all on function public.pl_evidenta_mementouri(date) from public, anon, authenticated;

do $$ begin
  perform cron.unschedule('pl-evidenta') where exists (select 1 from cron.job where jobname = 'pl-evidenta');
  perform cron.schedule('pl-evidenta', '*/15 * * * *', 'select public.pl_evidenta_mementouri()');
exception when undefined_table or undefined_function or invalid_schema_name then
  raise notice 'pg_cron nu e disponibil: mementourile de evidență nu pleacă singure';
end $$;
