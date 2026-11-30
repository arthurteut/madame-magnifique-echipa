-- 0043 · Agenda: responsabilul își programează sarcinile și își adaugă sarcini proprii
--
--   agenda_plan            pentru o sarcină, la un magazin: în ce zile și la ce oră o face responsabilul
--   agenda_sarcini.space_id sarcină proprie a unui magazin (goală = sarcină pusă de conducere, la toate magazinele)
-- La o sarcină săptămânală programată, zilele alese devin termenele ei: „de azi” în ziua aleasă, „în urmă” dacă
-- o zi aleasă a trecut fără bifă. Mementoul pleacă la ora aleasă. Programările și sarcinile proprii intră în Activitate.
-- Se poate rula de mai multe ori. Cere 0033 și 0038.

alter table public.agenda_sarcini add column if not exists space_id text references public.spaces(id) on update cascade on delete cascade;
alter table public.agenda_sarcini add column if not exists creat_de uuid;

create table if not exists public.agenda_plan (
  sarcina_id bigint not null references public.agenda_sarcini(id) on delete cascade,
  space_id   text not null references public.spaces(id) on update cascade on delete cascade,
  zile       int[] not null default '{}',          -- 1 = luni … 7 = duminică (sarcini săptămânale)
  zi_luna    int check (zi_luna between 1 and 31), -- sarcini lunare
  ora        time,
  pus_de     uuid,
  pus_la     timestamptz not null default now(),
  primary key (sarcina_id, space_id)
);
alter table public.agenda_plan enable row level security;
revoke all on public.agenda_plan from anon, authenticated;
grant all on public.agenda_plan to service_role;

-- Starea unei sarcini, ținând cont de programarea magazinului.
create or replace function public.agenda_stare(s public.agenda_sarcini, p_space text, p_azi date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare de_la date; pana date; facute int; bifat boolean; stare text; termen date; ramase int; pl public.agenda_plan; tinta int := s.tinta; trecute int; azi_dow int := extract(isodow from p_azi)::int;
begin
  select * into pl from public.agenda_plan where sarcina_id = s.id and space_id = p_space;
  if s.ritm = 'lunar' then de_la := date_trunc('month', p_azi)::date; pana := (date_trunc('month', p_azi) + interval '1 month - 1 day')::date;
  elsif s.ritm = 'zilnic' then de_la := p_azi; pana := p_azi;
  else de_la := date_trunc('week', p_azi)::date; pana := de_la + 6; end if;
  if s.auto = 'incasari' then
    select count(*), coalesce(bool_or(i.zi = p_azi), false) into facute, bifat from public.incasari_zi i where i.space_id = p_space and i.zi between de_la and pana;
  elsif s.auto = 'nota' then
    select count(*), coalesce(bool_or(n.zi = p_azi), false) into facute, bifat from public.nota_zilei n where n.space_id = p_space and n.zi between de_la and pana;
  else
    select count(*), coalesce(bool_or(b.zi = p_azi), false) into facute, bifat from public.agenda_bife b
     where b.sarcina_id = s.id and b.space_id = p_space and b.zi between de_la and pana;
  end if;
  ramase := pana - p_azi + 1;
  if s.ritm = 'la_nevoie' then stare := 'la_nevoie';
  elsif s.ritm = 'zilnic' then stare := case when bifat then 'gata' else 'azi' end;
  elsif s.ritm = 'saptamanal' and cardinality(pl.zile) > 0 then
    -- zilele alese de responsabil sunt termenele: câte au trecut deja săptămâna asta, față de câte bife sunt
    tinta := greatest(s.tinta, cardinality(pl.zile));
    select count(*) into trecute from unnest(pl.zile) z where z < azi_dow;
    stare := case when facute >= tinta then 'gata'
                  when facute - (case when bifat then 1 else 0 end) < trecute then 'intarziata'
                  when azi_dow = any (pl.zile) and not bifat then 'azi'
                  when not bifat and ramase <= tinta - facute then 'azi'
                  else 'in_curs' end;
  elsif facute >= s.tinta then stare := 'gata';
  else
    termen := case when s.ritm = 'lunar' and coalesce(pl.zi_luna, s.zi_luna) is not null then public.agenda_zi_luna(coalesce(pl.zi_luna, s.zi_luna), p_azi)
                   when s.ritm = 'saptamanal' and s.zi_sapt is not null then de_la + s.zi_sapt - 1 end;
    stare := case when termen is not null and p_azi > termen then 'intarziata'
                  when termen = p_azi and not bifat then 'azi'
                  when termen is null and not bifat and ramase <= s.tinta - facute then 'azi'
                  else 'in_curs' end;
  end if;
  return jsonb_build_object('facute', facute, 'bifat_azi', bifat, 'stare', stare, 'termen', termen, 'auto', s.auto, 'tinta', tinta,
    'plan', case when pl.sarcina_id is not null then jsonb_build_object('zile', to_jsonb(pl.zile), 'zi_luna', pl.zi_luna, 'ora', to_char(pl.ora, 'HH24:MI'), 'de', public.nume_om(pl.pus_de)) end);
end $$;
revoke all on function public.agenda_stare(public.agenda_sarcini, text, date) from public, anon, authenticated;

-- Poate contul meu să programeze / să adauge sarcini la locația asta? (omul cu rolul sarcinii, sau biroul)
create or replace function public.agenda_al_meu(p_rol text, p_space text)
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_member() and public.can_see_space(p_space) and (public.sees_all() or p_rol in (select public.my_roles()))
$$;
revoke all on function public.agenda_al_meu(text, text) from public, anon, authenticated;

create or replace function public.agenda_zi(p_space text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; sef boolean := public.vede_echipa();
begin
  if not public.is_member() or not public.can_see_space(p_space) then raise exception 'Nu vezi locația asta.'; end if;
  if not sef and not public.agenda_am() then raise exception 'Agenda e pentru responsabilul locației și pentru șefi.'; end if;
  return jsonb_build_object('space_id', p_space, 'azi', azi, 'sef', sef, 'pot_edita', public.sees_all(),
    'pot_adauga', public.agenda_al_meu('RL', p_space) or exists (select 1 from public.agenda_sarcini x where x.activ and public.agenda_al_meu(x.rol, p_space)),
    'rolul_meu', (select r from public.my_roles() r where exists (select 1 from public.agenda_sarcini x where x.rol = r) limit 1),
    'sarcini', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'rol', s.rol, 'titlu', s.titlu, 'detaliu', s.detaliu, 'ritm', s.ritm,
        'zi_sapt', s.zi_sapt, 'zi_luna', s.zi_luna, 'ora', to_char(s.ora, 'HH24:MI'), 'unde', s.unde, 'activ', s.activ, 'position', s.position,
        'proprie', s.space_id is not null, 'creat_de', public.nume_om(s.creat_de),
        'pot_bifa', s.activ and public.agenda_al_meu(s.rol, p_space),
        'pot_programa', s.activ and s.ritm <> 'la_nevoie' and public.agenda_al_meu(s.rol, p_space),
        'pot_sterge', s.space_id is not null and (public.sees_all() or s.creat_de = auth.uid()),
        'ultima', (select jsonb_build_object('zi', b.zi, 'de', public.nume_om(b.user_id), 'la', b.la, 'nota', b.nota)
                   from public.agenda_bife b where b.sarcina_id = s.id and b.space_id = p_space order by b.zi desc limit 1))
        || public.agenda_stare(s, p_space, azi) order by s.position, s.id)
      from public.agenda_sarcini s where (s.activ or public.sees_all()) and (s.space_id is null or s.space_id = p_space)
        and (sef or s.rol in (select public.my_roles()))), '[]'));
end $$;
revoke all on function public.agenda_zi(text) from public, anon;
grant execute on function public.agenda_zi(text) to authenticated;

create or replace function public.agenda_bifeaza(p_sarcina bigint, p_space text, p_facut boolean, p_nota text default '')
returns void language plpgsql security definer set search_path = public as $$
declare s public.agenda_sarcini; azi date := (now() at time zone 'Europe/Bucharest')::date;
begin
  select * into s from public.agenda_sarcini where id = p_sarcina and activ and (space_id is null or space_id = p_space);
  if not found then raise exception 'Sarcina nu mai e în listă.'; end if;
  if not public.agenda_al_meu(s.rol, p_space) then raise exception 'Sarcina asta o bifează %.', (select name from public.roles where code = s.rol); end if;
  if p_facut then
    insert into public.agenda_bife (sarcina_id, space_id, zi, user_id, nota) values (p_sarcina, p_space, azi, auth.uid(), left(coalesce(trim(p_nota), ''), 300))
    on conflict (sarcina_id, space_id, zi) do update set nota = excluded.nota, user_id = excluded.user_id, la = now();
  else
    delete from public.agenda_bife where sarcina_id = p_sarcina and space_id = p_space and zi = azi;
  end if;
end $$;

-- Programarea: zilele (la săptămânale), ziua din lună (la lunare) și ora. Fără zile și fără oră = programarea se scoate.
create or replace function public.agenda_programeaza(p_sarcina bigint, p_space text, p_zile int[] default null, p_zi_luna int default null, p_ora text default null)
returns void language plpgsql security definer set search_path = public as $$
declare s public.agenda_sarcini; z int[] := coalesce((select array_agg(distinct x order by x) from unnest(p_zile) x where x between 1 and 7), '{}');
  o time := nullif(trim(coalesce(p_ora, '')), '')::time; nume text[] := array['luni', 'marți', 'miercuri', 'joi', 'vineri', 'sâmbătă', 'duminică']; ce text;
begin
  select * into s from public.agenda_sarcini where id = p_sarcina and activ and (space_id is null or space_id = p_space);
  if not found then raise exception 'Sarcina nu mai e în listă.'; end if;
  if s.ritm = 'la_nevoie' then raise exception 'Sarcinile „când e cazul” nu se programează.'; end if;
  if not public.agenda_al_meu(s.rol, p_space) then raise exception 'Sarcina asta o programează %.', (select name from public.roles where code = s.rol); end if;
  if s.ritm <> 'saptamanal' then z := '{}'; end if;
  if s.ritm <> 'lunar' then p_zi_luna := null; end if;
  if cardinality(z) > 0 and cardinality(z) < s.tinta then
    raise exception 'Sarcina se face de % ori pe săptămână: alege cel puțin % zile.', s.tinta, s.tinta;
  end if;
  if cardinality(z) = 0 and p_zi_luna is null and o is null then
    delete from public.agenda_plan where sarcina_id = p_sarcina and space_id = p_space;
    ce := 'a scos programarea: ' || s.titlu;
  else
    insert into public.agenda_plan (sarcina_id, space_id, zile, zi_luna, ora, pus_de) values (p_sarcina, p_space, z, p_zi_luna, o, auth.uid())
    on conflict (sarcina_id, space_id) do update set zile = excluded.zile, zi_luna = excluded.zi_luna, ora = excluded.ora, pus_de = excluded.pus_de, pus_la = now();
    ce := 'a programat: ' || s.titlu || ' · ' || concat_ws(', ',
      case when cardinality(z) > 0 then (select string_agg(nume[x], ', ' order by x) from unnest(z) x) end,
      case when p_zi_luna is not null then case when p_zi_luna >= 30 then 'ultima zi a lunii' else 'pe ' || p_zi_luna || ' ale lunii' end end,
      case when o is not null then 'la ' || to_char(o, 'HH24:MI') end);
  end if;
  if to_regprocedure('public.act(uuid, text, text, text, text, boolean)') is not null then
    perform public.act(auth.uid(), p_space, 'plan', ce, '#/agenda?s=' || p_space);
  end if;
end $$;
revoke all on function public.agenda_programeaza(bigint, text, int[], int, text) from public, anon;
grant execute on function public.agenda_programeaza(bigint, text, int[], int, text) to authenticated;

-- Sarcină proprie a magazinului: o adaugă omul cu rolul din agendă (sau biroul), doar pentru locația lui.
create or replace function public.agenda_adauga_proprie(p_space text, p jsonb)
returns bigint language plpgsql security definer set search_path = public as $$
declare v_id bigint; r text := coalesce(nullif(p ->> 'ritm', ''), 'zilnic');
  rol text := coalesce((select x from public.my_roles() x where exists (select 1 from public.agenda_sarcini a where a.rol = x) limit 1), 'RL');
begin
  if not exists (select 1 from public.spaces where id = p_space and type = 'magazin') then raise exception 'Alege un magazin.'; end if;
  if not public.agenda_al_meu(rol, p_space) then raise exception 'Sarcini proprii adaugă responsabilul magazinului.'; end if;
  insert into public.agenda_sarcini (rol, titlu, detaliu, ritm, tinta, zi_luna, ora, unde, position, space_id, creat_de)
  values (rol, trim(p ->> 'titlu'), coalesce(trim(p ->> 'detaliu'), ''), r, case when r in ('saptamanal', 'lunar') then coalesce(nullif(p ->> 'tinta', '')::int, 1) else 1 end,
          case when r = 'lunar' then nullif(p ->> 'zi_luna', '')::int end, nullif(p ->> 'ora', '')::time, '',
          (select coalesce(max(position), 0) + 10 from public.agenda_sarcini), p_space, auth.uid())
  returning id into v_id;
  if to_regprocedure('public.act(uuid, text, text, text, text, boolean)') is not null then
    perform public.act(auth.uid(), p_space, 'plan', 'a adăugat o sarcină a magazinului: ' || trim(p ->> 'titlu'), '#/agenda?s=' || p_space);
  end if;
  return v_id;
end $$;
create or replace function public.agenda_sterge_proprie(p_id bigint)
returns void language plpgsql security definer set search_path = public as $$
declare s public.agenda_sarcini;
begin
  select * into s from public.agenda_sarcini where id = p_id and space_id is not null;
  if not found then raise exception 'Doar sarcinile proprii ale magazinului se pot șterge de aici.'; end if;
  if not (public.sees_all() or s.creat_de = auth.uid()) then raise exception 'O șterge cine a adăugat-o sau biroul.'; end if;
  delete from public.agenda_sarcini where id = p_id;
  if to_regprocedure('public.act(uuid, text, text, text, text, boolean)') is not null then
    perform public.act(auth.uid(), s.space_id, 'plan', 'a șters sarcina magazinului: ' || s.titlu, '#/agenda?s=' || s.space_id);
  end if;
end $$;
revoke all on function public.agenda_adauga_proprie(text, jsonb), public.agenda_sterge_proprie(bigint) from public, anon;
grant execute on function public.agenda_adauga_proprie(text, jsonb), public.agenda_sterge_proprie(bigint) to authenticated;

-- Mementoul: la ora aleasă de responsabil (sau la ora sarcinii), doar la magazinul sarcinii.
create or replace function public.agenda_mementouri()
returns int language plpgsql security definer set search_path = public as $$
declare acum timestamp := now() at time zone 'Europe/Bucharest'; azi date := (now() at time zone 'Europe/Bucharest')::date; r record; n int := 0; k int;
begin
  for r in select s as sarcina, l.id as loc, l.name as nume, coalesce(pl.ora, s.ora) as ora
            from public.agenda_sarcini s join public.spaces l on l.type = 'magazin' and (s.space_id is null or s.space_id = l.id)
            left join public.agenda_plan pl on pl.sarcina_id = s.id and pl.space_id = l.id
            where s.activ and s.ritm <> 'la_nevoie' and coalesce(pl.ora, s.ora) is not null loop
    if acum::time >= r.ora and acum::time < r.ora + interval '30 minutes'
       and public.agenda_stare(r.sarcina, r.loc, azi) ->> 'stare' in ('azi', 'intarziata') and public.o_data('agenda:' || (r.sarcina).id || ':' || r.loc || ':' || azi) then
      insert into public.notifications (user_id, kind, title, body, url, space_id)
      select p.user_id, 'agenda', 'De făcut: ' || (r.sarcina).titlu, r.nume || ' · bifează în Agendă după ce e gata.', '#/agenda?s=' || r.loc, r.loc
      from public.profiles p where p.active and (r.sarcina).rol in (select public.rolurile_omului(p.user_id)) and public.vede_locatia(p.user_id, r.loc);
      get diagnostics k = row_count; n := n + k;
    end if;
  end loop;
  return n;
end $$;
revoke all on function public.agenda_mementouri() from public, anon, authenticated;

-- Aceleași funcții ca înainte, dar o sarcină proprie apare doar la magazinul ei.
create or replace function public.agenda_panou()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare azi date := (now() at time zone 'Europe/Bucharest')::date;
begin
  if not public.vede_echipa() then raise exception 'Panoul e pentru șefi.'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('space_id', l.id,
      'azi_gata', (select count(*) from jsonb_array_elements(l.s) x where x ->> 'ritm' = 'zilnic' and x ->> 'stare' = 'gata'),
      'azi_toate', (select count(*) from jsonb_array_elements(l.s) x where x ->> 'ritm' = 'zilnic'),
      'sapt_gata', (select coalesce(sum(least((x ->> 'facute')::int, (x ->> 'tinta')::int)), 0) from jsonb_array_elements(l.s) x where x ->> 'ritm' = 'saptamanal'),
      'sapt_toate', (select coalesce(sum((x ->> 'tinta')::int), 0) from jsonb_array_elements(l.s) x where x ->> 'ritm' = 'saptamanal'),
      'luna_gata', (select count(*) from jsonb_array_elements(l.s) x where x ->> 'ritm' = 'lunar' and x ->> 'stare' = 'gata'),
      'luna_toate', (select count(*) from jsonb_array_elements(l.s) x where x ->> 'ritm' = 'lunar'),
      'de_azi', (select coalesce(jsonb_agg(x ->> 'titlu'), '[]') from jsonb_array_elements(l.s) x where x ->> 'stare' = 'azi' and x ->> 'ritm' <> 'zilnic'),
      'intarziate', (select coalesce(jsonb_agg(x ->> 'titlu'), '[]') from jsonb_array_elements(l.s) x where x ->> 'stare' = 'intarziata')))
    from (select sp.id, (select coalesce(jsonb_agg(jsonb_build_object('titlu', s.titlu, 'ritm', s.ritm, 'tinta', s.tinta) || public.agenda_stare(s, sp.id, azi)), '[]')
                         from public.agenda_sarcini s where s.activ and (s.space_id is null or s.space_id = sp.id)) as s
          from public.spaces sp where sp.type = 'magazin' and public.can_see_space(sp.id)) l
    where jsonb_array_length(l.s) > 0), '[]');
end $$;

create or replace function public.agenda_nefacute()
returns int language plpgsql security definer set search_path = public as $$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; l record; t text; c int; n int := 0; k int;
begin
  for l in select sp.id, sp.name from public.spaces sp where sp.type = 'magazin' loop
    select count(*), string_agg(s.titlu, ' · ' order by s.position) into c, t from public.agenda_sarcini s
     where s.activ and (s.space_id is null or s.space_id = l.id) and public.agenda_stare(s, l.id, azi) ->> 'stare' in ('azi', 'intarziata');
    if c > 0 then
      insert into public.notifications (user_id, kind, title, body, url, space_id)
      select p.user_id, 'agenda', 'Agenda ' || l.name || ': ' || case when c = 1 then 'o sarcină nefăcută' else c || ' sarcini nefăcute' end || ' azi', left(t, 400), '#/agenda?s=' || l.id, l.id
      from public.profiles p join public.roles r on r.code = p.role_code
      where p.active and (r.is_admin or r.sees_all or (p.role_code in (select public.sefii('RL')) and public.vede_locatia(p.user_id, l.id)));
      get diagnostics k = row_count; n := n + k;
    end if;
  end loop;
  return n;
end $$;

create or replace function public.agenda_rol(p_rol text)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_agg(jsonb_build_object('titlu', s.titlu, 'detaliu', s.detaliu, 'ritm', s.ritm, 'tinta', s.tinta,
           'zi_sapt', s.zi_sapt, 'zi_luna', s.zi_luna, 'ora', to_char(s.ora, 'HH24:MI'), 'unde', s.unde) order by s.position, s.id)
         from public.agenda_sarcini s where s.rol = p_rol and s.activ and s.space_id is null and public.is_member() and public.can_see_role(p_rol)), '[]')
$$;

create or replace function public.bilant_date(p_zi date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; ora time := (now() at time zone 'Europe/Bucharest')::time;
begin
  return jsonb_build_object('zi', p_zi, 'azi', azi, 'acum', to_char(ora, 'HH24:MI'), 'locatii', coalesce((select jsonb_agg(x.l order by x.tip, x.pos) from (
    select s.type as tip, s.position as pos, jsonb_build_object('id', s.id, 'nume', public.nume_loc(s.id), 'tip', s.type,
      -- prezența: fiecare tură din orar, cu pontajul omului la locația asta
      'prezenta', coalesce((select jsonb_agg(jsonb_build_object('nume', p.full_name, 'rol', p.role_code, 'program', to_char(t.starts, 'HH24:MI') || '–' || to_char(t.ends, 'HH24:MI'), 'deschide', t.opens,
            'venit', to_char(c.clock_in at time zone 'Europe/Bucharest', 'HH24:MI'), 'plecat', to_char(c.clock_out at time zone 'Europe/Bucharest', 'HH24:MI'),
            'intarziere', case when c.clock_in is not null then greatest(0, round(extract(epoch from ((c.clock_in at time zone 'Europe/Bucharest')::time - t.starts)) / 60))::int end,
            'stare', case when c.clock_in is null then case when p_zi < azi or t.starts <= ora then 'lipsa' else 'urmeaza' end
                          when c.clock_out is null then case when p_zi < azi then 'fara_clockout' else 'in_tura' end else 'plecat' end) order by t.starts, p.full_name)
          from public.shifts t join public.profiles p on p.user_id = t.user_id
          left join lateral (select k.clock_in, k.clock_out from public.clockings k where k.user_id = t.user_id and k.space_id = s.id
                             and (k.clock_in at time zone 'Europe/Bucharest')::date = p_zi order by k.clock_in limit 1) c on true
          where t.space_id = s.id and t.day = p_zi), '[]'),
      'neprogramati', coalesce((select jsonb_agg(distinct p.full_name) from public.clockings k join public.profiles p on p.user_id = k.user_id
          where k.space_id = s.id and (k.clock_in at time zone 'Europe/Bucharest')::date = p_zi
            and not exists (select 1 from public.shifts t where t.user_id = k.user_id and t.day = p_zi and t.space_id = s.id)), '[]'),
      'deschis_la', (select to_char(min(k.clock_in) at time zone 'Europe/Bucharest', 'HH24:MI') from public.clockings k where k.space_id = s.id and (k.clock_in at time zone 'Europe/Bucharest')::date = p_zi),
      -- sarcinile: fișele zilei, agenda responsabilului, verificarea de standard
      'fise', coalesce((select jsonb_agg(jsonb_build_object('titlu', r.title, 'gata', r.finished_at is not null, 'la', to_char(r.finished_at at time zone 'Europe/Bucharest', 'HH24:MI'),
            'pasi', jsonb_array_length(r.steps), 'facuti', (select count(*) from public.checklist_marks m where m.run_id = r.id and m.status = 'facut'),
            'nefacuti', (select count(*) from public.checklist_marks m where m.run_id = r.id and m.status = 'nefacut')) order by r.started_at)
          from public.checklist_runs r where r.space_id = s.id and r.day = p_zi), '[]'),
      'agenda', case when s.type = 'magazin' and to_regclass('public.agenda_sarcini') is not null then (select jsonb_build_object(
            'gata', count(*) filter (where q.st ->> 'stare' = 'gata' and q.ritm = 'zilnic'), 'toate', count(*) filter (where q.ritm = 'zilnic'),
            'nefacute', coalesce(jsonb_agg(q.titlu order by q.position) filter (where q.st ->> 'stare' in ('azi', 'intarziata')), '[]'))
          from (select a.titlu, a.ritm, a.position, public.agenda_stare(a, s.id, p_zi) as st from public.agenda_sarcini a where a.activ and (a.space_id is null or a.space_id = s.id)) q) end,
      'standarde', case when to_regclass('public.std_verificari') is not null then (select jsonb_build_object('verificate', count(*), 'in_standard', count(*) filter (where v.ok),
            'sub', coalesce(jsonb_agg(pr.nume order by pr.nume) filter (where not v.ok), '[]'))
          from public.std_verificari v join public.std_produse pr on pr.id = v.produs_id where v.space_id = s.id and v.zi = p_zi) end,
      -- cifrele
      'incasari', case when s.type = 'magazin' then public.incasari_j(s.id, p_zi) end,
      'incasari_sapt', case when s.type = 'magazin' then public.incasari_j(s.id, p_zi - 7) end,
      -- problemele
      'semnalari', (select jsonb_build_object('noi', count(*) filter (where (g.created_at at time zone 'Europe/Bucharest')::date = p_zi),
            'deschise', count(*) filter (where g.status in ('deschisa', 'in_lucru')), 'urgente', count(*) filter (where g.urgent and g.status in ('deschisa', 'in_lucru')),
            'lista', coalesce(jsonb_agg(left(g.text, 120) order by g.urgent desc, g.created_at desc) filter (where (g.created_at at time zone 'Europe/Bucharest')::date = p_zi), '[]'))
          from public.semnalari g where g.space_id = s.id and not g.privata),
      'refuzate', coalesce((select jsonb_agg(l.produs_nume || coalesce(' · ' || nullif(l.raspuns, ''), '') order by l.raspuns_la)
          from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id
          where c.space_id = s.id and l.stare = 'refuzata' and (l.raspuns_la at time zone 'Europe/Bucharest')::date = p_zi), '[]'),
      'livrari_probleme', coalesce((select jsonb_agg(v.titlu || coalesce(' · ' || nullif(v.problema, ''), '') order by v.facut_la)
          from public.livrari v where v.space_id = s.id and v.zi = p_zi and v.stare = 'problema'), '[]')) as l
    from public.spaces s where s.type in ('magazin', 'productie')) x), '[]'));
end $$;

create or replace function public.act_eticheta(p_fel text, n bigint)
returns text language sql immutable as $$
  select case p_fel when 'agenda' then case when n = 1 then 'o bifă în agendă' else n || ' bife în agendă' end
    when 'plan' then case when n = 1 then 'o schimbare în agendă' else n || ' schimbări în agendă' end
    when 'incasari' then 'încasările scrise' when 'nota' then 'nota zilei scrisă' when 'stoc' then 'stocul scris'
    when 'comanda' then case when n = 1 then 'o comandă' else n || ' comenzi' end
    when 'raspuns' then case when n = 1 then 'un răspuns la comenzi' else n || ' răspunsuri la comenzi' end
    when 'livrare' then case when n = 1 then 'o livrare' else n || ' livrări' end
    when 'standard' then case when n = 1 then 'o verificare de standard' else n || ' verificări de standard' end
    when 'test' then case when n = 1 then 'un test' else n || ' teste' end
    when 'orar' then case when n = 1 then 'o schimbare în orar' else n || ' schimbări în orar' end else n || ' ' || p_fel end
$$;

notify pgrst, 'reload schema';
