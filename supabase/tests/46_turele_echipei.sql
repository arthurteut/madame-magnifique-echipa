-- Turele echipei (0103): dreptul e al unui singur om, numai pe rolul lui. Totul se dă înapoi. Conturile: tools/banc/fixture_conturi.sql.
\set ON_ERROR_STOP 1
begin;
create function pg_temp.eu(u uuid) returns void language sql as $f$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true), set_config('request.jwt.claim.sub', u::text, true) $f$;
create function pg_temp.refuz(q text, ce text) returns void language plpgsql as $f$ begin begin execute q; exception when others then if sqlerrm !~ ce then raise exception 'GREȘIT: % a dat „%”', q, sqlerrm; end if; return; end; raise exception 'GREȘIT: a mers %', q; end $f$;
do $p$ declare azi date := (now() at time zone 'Europe/Bucharest')::date; d jsonb; n int; x bigint; v bigint;
  s uuid := '00000000-0000-0000-0000-0000000000a4'; c uuid := '00000000-0000-0000-0000-0000000000a5'; alt uuid := '00000000-0000-0000-0000-0000000000e2';
  pune text := 'select public.orar_echipa_pune(%L, %L::date[], %L, %L, %L)';
begin
  delete from public.shifts where user_id in (s, c, alt); insert into public.shifts (user_id, space_id, day, starts, ends) values (alt, 'porumbescu', azi + 1, '08:00', '16:00') returning id into v;
  perform pg_temp.eu(s); if public.orar_echipa_rol() is not null then raise exception 'GREȘIT: drept fără rând'; end if;
  perform pg_temp.refuz('select public.orar_echipa()', 'face programul'), pg_temp.refuz(format(pune, s, array[azi + 1], '06:00', '14:00', 'porumbescu'), 'face programul'), pg_temp.refuz('select public.orar_echipa_sterge(' || v || ')', 'face programul');
  insert into public.orar_echipe (user_id, rol) values (s, 'LOG');
  d := public.orar_echipa(); if jsonb_array_length(d -> 'oameni') <> 2 or not (d #>> '{oameni,0,eu}')::boolean or jsonb_array_length(d -> 'zile') <> 14 or d -> 'ture' <> '[]' then raise exception 'GREȘIT: ecranul %', d; end if;
  if public.orar_sef() then raise exception 'GREȘIT: a devenit șef pe orar'; end if;
  delete from public.notifications where kind = 'orar';
  n := public.orar_echipa_pune(c, array[azi + 1, azi + 2, azi + 2], '06:00', '14:00', 'porumbescu'); if n <> 2 then raise exception 'GREȘIT: ture %', n; end if;
  if (select count(*) from public.notifications where user_id = c and kind = 'orar') <> 1 then raise exception 'GREȘIT: un singur mesaj la mai multe zile'; end if;
  n := public.orar_echipa_pune(c, array[azi + 1], '06:00', '14:00', 'porumbescu'); if n <> 0 then raise exception 'GREȘIT: s-a dublat'; end if;
  if public.orar_echipa_pune(s, array[azi], '06:00', '14:00', 'porumbescu') <> 1 then raise exception 'GREȘIT: pentru el'; end if;
  if (select count(*) from public.shifts where user_id in (s, c) and created_by = s) <> 3 then raise exception 'GREȘIT: cine a pus'; end if;
  perform pg_temp.refuz(format(pune, c, array[azi + 1], '10:00', '18:00', 'porumbescu'), 'suprapune'), pg_temp.refuz(format(pune, alt, array[azi + 3], '06:00', '14:00', 'porumbescu'), 'echipa ta'), pg_temp.refuz(format(pune, c, array[azi - 1], '06:00', '14:00', 'porumbescu'), 'două săptămâni'),
    pg_temp.refuz(format(pune, c, array[azi + 14], '06:00', '14:00', 'porumbescu'), 'două săptămâni'), pg_temp.refuz(format(pune, c, '{}', '06:00', '14:00', 'porumbescu'), 'ziua'), pg_temp.refuz(format(pune, c, array[azi + 4], '14:00', '06:00', 'porumbescu'), 'sfârșit'), pg_temp.refuz(format(pune, c, array[azi + 4], '06:00', '14:00', 'nicaieri'), 'locul');
  -- Una care nu merge le oprește pe toate.
  perform pg_temp.refuz(format(pune, c, array[azi + 5, azi + 1], '13:00', '15:00', 'porumbescu'), 'suprapune'); if exists (select 1 from public.shifts where user_id = c and day = azi + 5) then raise exception 'GREȘIT: pe jumătate'; end if;
  perform pg_temp.refuz('select public.orar_echipa_sterge(' || v || ')', 'echipei tale'); if not exists (select 1 from public.shifts where id = v) then raise exception 'GREȘIT: a scos tura altui rol'; end if;
  -- Căile dinainte rămân închise pentru el.
  perform pg_temp.refuz(format('select public.orar_sterge(%s)', v), 'Orarul general'), pg_temp.refuz('select public.orar_saptamana()', 'Orarul general');
  select id into x from public.shifts where user_id = c and day = azi + 1; perform public.orar_echipa_sterge(x), public.orar_echipa_sterge(x); if exists (select 1 from public.shifts where id = x) then raise exception 'GREȘIT: nu s-a scos'; end if;
  if not exists (select 1 from public.notifications where user_id = c and title = 'Tura ta a fost scoasă') then raise exception 'GREȘIT: fără mesaj la scoatere'; end if;
  -- Colegul nu are dreptul, iar un om care își schimbă rolul îl pierde.
  perform pg_temp.eu(c); perform pg_temp.refuz('select public.orar_echipa()', 'face programul');
  update public.profiles set role_code = 'V' where user_id = s; perform pg_temp.eu(s); if public.orar_echipa_rol() is not null then raise exception 'GREȘIT: dreptul a rămas după schimbarea rolului'; end if;
  if has_function_privilege('anon', 'public.orar_echipa()', 'execute') or has_table_privilege('authenticated', 'public.orar_echipe', 'select') or has_table_privilege('authenticated', 'public.orar_echipe', 'insert') then raise exception 'GREȘIT: drepturi prea largi'; end if;
end $p$;
set local role authenticated; select pg_temp.eu('00000000-0000-0000-0000-0000000000a4');
do $p$ begin perform 1 from public.shifts where user_id = '00000000-0000-0000-0000-0000000000e2'; if found then raise exception 'GREȘIT: vede tura altui rol'; end if; end $p$;
select 'TOATE PROBELE AU TRECUT';
rollback;
