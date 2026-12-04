-- 0050 · P&L-ul responsabilului e al lui, întreg
--
-- Responsabilul (RL pe magazin, CB2B pe B2B) își completează singur tot P&L-ul lunii: vânzările din Gesto,
-- cheltuielile din facturi și cheltuielile fixe pe care i le comunică conducerea. Nu are legătură cu P&L-ul
-- din contabilitate și nu are nevoie de vreo aprobare: scrie, trimite, redeschide singur.
-- Schimbă ce linii se pot scrie (toate) și textele sarcinii și ale anunțurilor.

create or replace function public.pl_evidenta_scrie(p_book bigint, p_month int, p_data jsonb, p_note text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare eu uuid := auth.uid(); b public.pl_books; curat jsonb; azi date := (now() at time zone 'Europe/Bucharest')::date;
begin
  select * into b from public.pl_books where id = p_book;
  if not found or not public.pl_e_al_meu(p_book) then raise exception 'Poți completa doar P&L-ul tău.'; end if;
  if p_month not between 1 and 12 or make_date(b.year, p_month, 1) > azi then raise exception 'Luna aceasta nu a început încă.'; end if;
  if exists (select 1 from public.pl_evidenta where book_id = p_book and month = p_month and trimis_la is not null) then raise exception 'Luna e trimisă. Redeschide-o ca să o schimbi.'; end if;
  -- orice linie a P&L-ului: sume, pe chei fără „_”; minus doar unde are sens
  select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) into curat from jsonb_each(coalesce(p_data, '{}'::jsonb)) e (k, v)
  where k ~ '^[a-z][a-z0-9_]{1,40}$' and jsonb_typeof(v) = 'number' and ((v #>> '{}')::numeric >= 0 or k in ('nerecurente', 'var_stoc'));
  insert into public.pl_evidenta (book_id, month, data, note, updated_at, updated_by) values (p_book, p_month, curat, left(coalesce(p_note, ''), 2000), now(), eu)
  on conflict (book_id, month) do update set data = excluded.data, note = excluded.note, updated_at = now(), updated_by = eu;
  return curat;
end $$;
revoke all on function public.pl_evidenta_scrie(bigint, int, jsonb, text) from public, anon;
grant execute on function public.pl_evidenta_scrie(bigint, int, jsonb, text) to authenticated;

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
      perform public.anunta_conducerea(null, 'P&L-ul pe ' || luna || ' nu e trimis', 'Termenul a fost 5. Lipsesc: ' || lipsa || '.', '#/pl?b=t' || an || '&tab=raport', null);
      n := 1;
    end if;
    return n;
  end if;
  for r in select b.id, b.name, p.user_id from public.pl_books b join public.profiles p on p.active and exists (select 1 from public.pl_bucatile_omului(p.user_id) x where x = b.settings ->> 'bucata')
           where b.year = an and b.settings ? 'bucata' and not exists (select 1 from public.pl_evidenta e where e.book_id = b.id and e.month = lu and e.trimis_la is not null) loop
    if public.o_data('pl:evidenta:' || zi || ':' || r.id || ':' || r.user_id || ':' || l) then
      insert into public.notifications (user_id, kind, title, body, url)
      values (r.user_id, case when zi = 1 then 'pl' else 'memento' end,
        case when zi = 1 then 'De completat: P&L-ul pe ' || luna || ' · ' || r.name else 'Mâine e termenul: P&L-ul pe ' || luna || ' · ' || r.name end,
        case when zi = 1 then 'Treci vânzările din Gesto, cheltuielile din facturi și cheltuielile fixe comunicate de conducere, apoi apasă „Trimite luna”. Termen: 5 ale lunii.' else 'P&L-ul lunii nu e încă trimis. Termenul e 5 ale lunii.' end,
        '#/pl-meu?b=' || r.id || '&tab=luna&m=' || lu);
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;
revoke all on function public.pl_evidenta_mementouri(date) from public, anon, authenticated;

-- Trimite luna sau o redeschide: o face singur, conducerea doar află.
create or replace function public.pl_evidenta_trimite(p_book bigint, p_month int, p_trimite boolean, p_rezumat text default '')
returns jsonb language plpgsql security definer set search_path = public as $$
declare eu uuid := auth.uid(); b public.pl_books; e public.pl_evidenta; luna text; nume text := (select full_name from public.profiles where user_id = auth.uid());
begin
  select * into b from public.pl_books where id = p_book;
  if not found or not public.pl_e_al_meu(p_book) then raise exception 'Poți trimite doar P&L-ul tău.'; end if;
  select * into e from public.pl_evidenta where book_id = p_book and month = p_month for update;
  if not found or e.data = '{}'::jsonb then raise exception 'Completează întâi luna.'; end if;
  luna := public.pl_luna_text(p_month, b.year);
  if p_trimite and e.trimis_la is null then
    update public.pl_evidenta set trimis_la = now(), trimis_de = eu where book_id = p_book and month = p_month;
    perform public.anunta_conducerea(eu, 'P&L-ul lunii trimis: ' || b.name || ', ' || luna, nume || ' și-a trimis P&L-ul. ' || left(coalesce(p_rezumat, ''), 300), '#/pl?b=' || p_book || '&tab=luna&m=' || p_month, null);
    perform public.act(eu, null, 'pl', 'a trimis P&L-ul pe ' || luna || ' (' || b.name || ')', '#/pl-meu?b=' || p_book || '&tab=luna&m=' || p_month);
  elsif not p_trimite and e.trimis_la is not null then
    update public.pl_evidenta set trimis_la = null, trimis_de = null where book_id = p_book and month = p_month;
    perform public.anunta_conducerea(eu, 'P&L-ul lunii redeschis: ' || b.name || ', ' || luna, nume || ' și-a redeschis P&L-ul ca să îl corecteze.', '#/pl?b=' || p_book || '&tab=luna&m=' || p_month, null);
    perform public.act(eu, null, 'pl', 'a redeschis P&L-ul pe ' || luna || ' (' || b.name || ')', '#/pl-meu?b=' || p_book || '&tab=luna&m=' || p_month);
  end if;
  return jsonb_build_object('trimis_la', (select trimis_la from public.pl_evidenta where book_id = p_book and month = p_month));
end $$;
revoke all on function public.pl_evidenta_trimite(bigint, int, boolean, text) from public, anon;
grant execute on function public.pl_evidenta_trimite(bigint, int, boolean, text) to authenticated;
