-- 0097 · Mesajul important. Se rulează într-o tranzacție întoarsă; oamenii se aleg după rol, din conturile active.
begin;
do $t$ declare gm uuid; rl uuid; v uuid; ae uuid; i bigint; d jsonb; n int; u uuid; f1 text; f2 text;
begin
  select user_id into gm from public.profiles where active and role_code = 'GM' order by username limit 1; select user_id into rl from public.profiles where active and role_code = 'RL' order by username limit 1;
  select user_id into v from public.profiles where active and role_code = 'V' order by username limit 1; select user_id into ae from public.profiles where active and role_code = 'AE' order by username limit 1;
  -- numai conducerea trimite
  foreach u in array array[rl, v, ae] loop
    perform set_config('request.jwt.claims', jsonb_build_object('sub', u, 'role', 'authenticated')::text, true), set_config('request.jwt.claim.sub', u::text, true); set local role authenticated;
    begin insert into public.anunturi (title, important, tinta, catre) values ('Nu are voie', true, 'alesi', array[v]); raise exception 'PROBA: a trimis cineva din afara conducerii'; exception when insufficient_privilege then null; end;
    begin perform public.anunt_oameni(); raise exception 'PROBA: lista e deschisă'; exception when insufficient_privilege then null; end; reset role;
  end loop;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', gm, 'role', 'authenticated')::text, true), set_config('request.jwt.claim.sub', gm::text, true); set local role authenticated;
  begin insert into public.anunturi (title, important, tinta) values ('Fără nimeni', true, 'alesi'); raise exception 'PROBA: fără destinatari'; exception when check_violation then null; end;
  insert into public.anunturi (title, body, pasi, important, tinta, catre, roluri) values ('Proba mesajului', 'Text', 'Pasul 1', true, 'alesi', array[v], array['RL']); reset role;
  select max(id) into i from public.anunturi; select count(*) into n from public.anunturi_citiri where anunt_id = i;
  if n <> 1 + (select count(*) from public.profiles p where p.active and p.user_id <> v and (p.role_code = 'RL' or exists (select 1 from public.profile_roles x where x.user_id = p.user_id and x.role_code = 'RL'))) then raise exception 'PROBA: destinatari %', n; end if;
  if (select count(*) from public.notifications where kind = 'anunt' and title = 'Important: Proba mesajului' and url = '#/acum') <> n then raise exception 'PROBA: notificări'; end if;
  -- fiecare vede numai ale lui; confirmarea e a lui și rămâne
  for u in select user_id from public.profiles where active loop
    perform set_config('request.jwt.claims', jsonb_build_object('sub', u, 'role', 'authenticated')::text, true), set_config('request.jwt.claim.sub', u::text, true); set local role authenticated;
    d := public.mesaje_importante(); select count(*) into n from public.anunturi where id = i;
    if (d -> 'ale_mele' @> jsonb_build_array(jsonb_build_object('id', i))) is distinct from exists (select 1 from public.anunturi_citiri where anunt_id = i and user_id = u) then raise exception 'PROBA: ale mele %', u; end if;
    if (jsonb_typeof(d -> 'urmarite') = 'array') is distinct from public.is_admin() then raise exception 'PROBA: urmărirea %', u; end if;
    if (n = 1) is distinct from (public.is_admin() or public.anunt_pentru_mine(i)) then raise exception 'PROBA: se vede altcuiva %', u; end if; perform public.mesajele_mele(); reset role;
  end loop;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', v, 'role', 'authenticated')::text, true), set_config('request.jwt.claim.sub', v::text, true); set local role authenticated;
  update public.anunturi_citiri set read_at = now() where anunt_id = i; if public.mesaje_importante() -> 'ale_mele' @> jsonb_build_array(jsonb_build_object('id', i)) then raise exception 'PROBA: nu a dispărut'; end if; reset role;
  if (select count(*) from public.anunturi_citiri where anunt_id = i and read_at is not null) <> 1 then raise exception 'PROBA: a confirmat și pentru altcineva'; end if;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', gm, 'role', 'authenticated')::text, true), set_config('request.jwt.claim.sub', gm::text, true); set local role authenticated; d := public.mesaje_importante() #> '{urmarite,0}'; reset role;
  if (d ->> 'id')::bigint <> i or jsonb_array_length(d -> 'da') <> 1 or jsonb_array_length(d -> 'nu') = 0 then raise exception 'PROBA: conducerea %', d; end if;
  -- un anunț obișnuit merge ca înainte; punctele se pierd numai la el
  set local role authenticated; insert into public.anunturi (title) values ('Anunț obișnuit'); reset role;
  if not exists (select 1 from public.notifications where title = 'Anunț: Anunț obișnuit' and url = '#/mesaje') then raise exception 'PROBA: anunțul obișnuit'; end if;
  update public.anunturi set created_at = now() - interval '3 days' where id >= i;
  if exists (select 1 from public.xp_evenimente(current_date - 5, current_date, null) where cheie = 'anunt:' || i) then raise exception 'PROBA: puncte pierdute'; end if;
  if not exists (select 1 from public.xp_evenimente(current_date - 5, current_date, null) where cheie = 'anunt:' || (i + 1)) then raise exception 'PROBA: punctele anunțurilor'; end if;
end $t$;
rollback;
