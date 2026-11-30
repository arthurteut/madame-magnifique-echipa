-- 0046 · Standardul Madame și „Ziua ta”
--
-- De ce: punctele (XP) erau un panou separat, ușor de ignorat. Aici progresul devine primul lucru de pe ecran
-- și are o miză de echipă, vizibilă tuturor.
--
--   Ziua ta           ce are omul de închis azi (clock-in la timp, fișele lui, standardele, agenda,
--                     încasările, clock-out). „4 din 6”, cu ce a rămas. Seria = zile lucrate închise 100% la rând.
--   Standardul Madame  fiecare magazin față de standard (100), săptămână de săptămână. Scorul (0–100) are patru părți:
--                       Ziua completă 35% · punctualitate, fișe la termen, pași, probleme rezolvate, agendă, încasări scrise
--                       Vânzări 25%       · încasările și bonul mediu față de media ultimelor 4 săptămâni, pe aceleași zile
--                       Calitate 25%      · produse în standard, nota vitrinei, semnalări urgente deschise
--                       Creștere 15%      · cursurile cerute echipei, terminate
--   Recunoaștere      luni dimineața toată echipa află magazinul săptămânii; pe 1, magazinul lunii.
-- Banii: scorul lunii se vede lângă bonus; regula prin care intră în bonus se hotărăște separat (cupa_luna).
-- Se poate rula de mai multe ori. Cere 0043.

create table if not exists public.zile_om (
  user_id uuid not null, zi date not null, space_id text, facute int not null, toate int not null,
  primary key (user_id, zi)
);
create table if not exists public.cupa_saptamani (
  luni date not null, space_id text not null references public.spaces(id) on update cascade on delete cascade,
  scor int, piloni jsonb not null default '{}', loc int,
  primary key (luni, space_id)
);
alter table public.zile_om enable row level security;
alter table public.cupa_saptamani enable row level security;
revoke all on public.zile_om, public.cupa_saptamani from anon, authenticated;
grant all on public.zile_om, public.cupa_saptamani to service_role;

-- ---------------------------------------------------------------------------
-- Scorul unui magazin pe o perioadă
-- ---------------------------------------------------------------------------
create or replace function public.cupa_scor(p_space text, p_de date, p_pana date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; pana date := least(p_pana, azi);
  ex jsonb := public.scor_locatie(p_space, p_de, least(p_pana, azi));
  ag_f int; ag_t int; inc_f int; inc_t int; executie numeric;
  v_cur numeric; v_ref numeric; b_cur numeric; b_ref numeric; vanzari numeric;
  s_ok int; s_tot int; vitrina numeric; urg int; calitate numeric;
  c_f int; c_t int; crestere numeric; total numeric;
begin
  -- 1. Ziua completă: nota de execuție de până acum + agenda zilnică + încasările scrise
  select count(*) filter (where exists (select 1 from public.agenda_bife b where b.sarcina_id = s.id and b.space_id = p_space and b.zi = z.zi)
                                 or (s.auto = 'incasari' and exists (select 1 from public.incasari_zi i where i.space_id = p_space and i.zi = z.zi))
                                 or (s.auto = 'nota' and exists (select 1 from public.nota_zilei n where n.space_id = p_space and n.zi = z.zi))), count(*)
    into ag_f, ag_t
    from public.agenda_sarcini s cross join (select d::date as zi from generate_series(p_de, pana, interval '1 day') d) z
   where s.activ and s.ritm = 'zilnic' and (s.space_id is null or s.space_id = p_space)
     and exists (select 1 from public.space_hours h where h.space_id = p_space and h.weekday = extract(isodow from z.zi));
  select count(*) filter (where exists (select 1 from public.incasari_zi i where i.space_id = p_space and i.zi = z.zi)), count(*) into inc_f, inc_t
    from (select d::date as zi from generate_series(p_de, least(pana, azi - 1), interval '1 day') d) z
   where exists (select 1 from public.space_hours h where h.space_id = p_space and h.weekday = extract(isodow from z.zi));
  select round(avg(v)) into executie from unnest(array[(ex ->> 'scor')::numeric, case when ag_t > 0 then 100.0 * ag_f / ag_t end, case when inc_t > 0 then 100.0 * inc_f / inc_t end]) v;

  -- 2. Vânzări: fiecare zi cu încasări, față de media aceleiași zile din ultimele 4 săptămâni
  select sum(i.incasari), sum(r.inc), sum(i.incasari) / nullif(sum(i.bonuri), 0), sum(r.inc) / nullif(sum(r.bon), 0) into v_cur, v_ref, b_cur, b_ref
    from public.incasari_zi i
    join lateral (select avg(x.incasari) as inc, avg(x.bonuri) as bon from public.incasari_zi x
                  where x.space_id = p_space and x.zi in (i.zi - 7, i.zi - 14, i.zi - 21, i.zi - 28)) r on r.inc is not null
   where i.space_id = p_space and i.zi between p_de and pana;
  if v_ref > 0 then
    vanzari := 0.7 * greatest(0, least(100, 50 + (v_cur / v_ref - 1) * 250))
             + 0.3 * greatest(0, least(100, 50 + (coalesce(b_cur / nullif(b_ref, 0), 1) - 1) * 250));
    vanzari := round(vanzari);
  end if;

  -- 3. Calitate: produse în standard, nota vitrinei, minus semnalările urgente rămase deschise
  select count(*) filter (where v.ok), count(*) into s_ok, s_tot from public.std_verificari v where v.space_id = p_space and v.zi between p_de and pana;
  select avg(n.nota) * 10 into vitrina from public.note_calitate n where n.space_id = p_space and n.zi between p_de and pana;
  select count(*) into urg from public.semnalari g where g.space_id = p_space and g.urgent and g.status in ('deschisa', 'in_lucru');
  select round(avg(v)) into calitate from unnest(array[case when s_tot > 0 then 100.0 * s_ok / s_tot end, vitrina]) v;
  if calitate is not null then calitate := greatest(0, calitate - 10 * urg); end if;

  -- 4. Creștere: cursurile cerute oamenilor magazinului (comune + ale rolurilor lor), terminate
  with oameni as (
    select p.user_id from public.profiles p where p.active
      and (exists (select 1 from public.profile_spaces ps where ps.user_id = p.user_id and ps.space_id = p_space)
        or exists (select 1 from public.shifts t where t.user_id = p.user_id and t.space_id = p_space and t.day between azi - 28 and azi + 7))
  ), cerute as (
    select o.user_id, k.id from oameni o join public.courses k on k.published
     where k.is_common or exists (select 1 from public.course_roles cr where cr.course_id = k.id and cr.role_code in (select public.rolurile_omului(o.user_id)))
  )
  select count(*) filter (where not exists (select 1 from public.lessons l where l.course_id = c.id
                                             and not exists (select 1 from public.lesson_progress lp where lp.lesson_id = l.id and lp.user_id = c.user_id))
                                and (not exists (select 1 from public.quiz_questions q where q.course_id = c.id)
                                     or exists (select 1 from public.quiz_attempts a where a.course_id = c.id and a.user_id = c.user_id and a.passed))), count(*)
    into c_f, c_t from cerute c;
  if c_t > 0 then crestere := round(100.0 * c_f / c_t); end if;

  select round(sum(v * w) / nullif(sum(w), 0)) into total
    from (values (executie, 35), (vanzari, 25), (calitate, 25), (crestere, 15)) x(v, w) where v is not null;
  return jsonb_build_object('scor', total, 'executie', executie, 'vanzari', vanzari, 'calitate', calitate, 'crestere', crestere,
    'detalii', jsonb_build_object('ture', (ex ->> 'ture')::int, 'ture_la_timp', (ex ->> 'ture_la_timp')::int, 'fise', (ex ->> 'fise')::int, 'fise_la_termen', (ex ->> 'fise_la_termen')::int,
      'agenda', ag_f, 'agenda_toate', ag_t, 'incasari_zile', inc_f, 'incasari_toate', inc_t,
      'vanzari_pct', case when v_ref > 0 then round((v_cur / v_ref - 1) * 100) end, 'bon_pct', case when b_ref > 0 then round((b_cur / b_ref - 1) * 100) end,
      'standard', s_ok, 'standard_toate', s_tot, 'vitrina', round(vitrina) / 10, 'urgente', urg, 'cursuri', c_f, 'cursuri_toate', c_t));
end $$;
revoke all on function public.cupa_scor(text, date, date) from public, anon, authenticated;

-- Scorul lunii unui magazin (pentru bonus): media săptămânilor închise din lună; dacă nu e niciuna, luna la zi.
create or replace function public.cupa_luna(p_space text, p_luna date)
returns int language sql stable security definer set search_path = public as $$
  select coalesce((select round(avg(c.scor))::int from public.cupa_saptamani c where c.space_id = p_space and c.scor is not null
                    and c.luni >= date_trunc('month', p_luna)::date and c.luni < (date_trunc('month', p_luna) + interval '1 month')::date),
                  (public.cupa_scor(p_space, date_trunc('month', p_luna)::date, (date_trunc('month', p_luna) + interval '1 month - 1 day')::date) ->> 'scor')::int)
$$;
revoke all on function public.cupa_luna(text, date) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Ziua unui om
-- ---------------------------------------------------------------------------
create or replace function public.ziua_omului(u uuid, p_zi date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; acum time := (now() at time zone 'Europe/Bucharest')::time;
  t public.shifts; loc text; c record; L jsonb := '[]'; n int; m int; rl boolean;
begin
  select * into t from public.shifts s where s.user_id = u and s.day = p_zi order by s.starts limit 1;
  loc := coalesce(t.space_id, public.locatia_omului(u));
  if t.id is null then return jsonb_build_object('zi', p_zi, 'space_id', loc, 'tura', false, 'puncte', '[]'::jsonb, 'facute', 0, 'toate', 0); end if;
  select k.clock_in, k.clock_out into c from public.clockings k where k.user_id = u and (k.clock_in at time zone 'Europe/Bucharest')::date = p_zi order by k.clock_in limit 1;
  rl := exists (select 1 from public.agenda_sarcini a where a.activ and a.rol in (select public.rolurile_omului(u)));
  -- clock-in la timp
  L := L || jsonb_build_object('cheie', 'clockin', 'titlu', 'Clock-in la timp', 'url', '#/tura',
    'facut', c.clock_in is not null and (c.clock_in at time zone 'Europe/Bucharest')::time <= t.starts + interval '5 minutes',
    'nota', case when c.clock_in is null then 'tura începe la ' || to_char(t.starts, 'HH24:MI')
                 when (c.clock_in at time zone 'Europe/Bucharest')::time > t.starts + interval '5 minutes' then 'ai venit la ' || to_char(c.clock_in at time zone 'Europe/Bucharest', 'HH24:MI')
                 else 'la ' || to_char(c.clock_in at time zone 'Europe/Bucharest', 'HH24:MI') end);
  -- fișele lui: deschidere / închidere, dacă e programat
  if t.opens then L := L || jsonb_build_object('cheie', 'deschidere', 'titlu', 'Fișa de deschidere', 'url', '#/tura',
    'facut', exists (select 1 from public.checklist_runs r where r.space_id = loc and r.day = p_zi and r.finished_at is not null and r.title ilike '%deschid%')); end if;
  -- standardele magazinului (treaba echipei din tură)
  select count(*) into n from public.std_produse where activ;
  if n > 0 and exists (select 1 from public.spaces where id = loc and type = 'magazin') then
    select count(distinct v.produs_id) into m from public.std_verificari v where v.space_id = loc and v.zi = p_zi;
    L := L || jsonb_build_object('cheie', 'standarde', 'titlu', 'Produsele verificate față de standard', 'url', '#/standarde', 'facut', m >= n, 'nota', m || ' din ' || n, 'echipa', true);
  end if;
  -- agenda zilnică, pentru cine are agendă
  if rl then
    select count(*) filter (where public.agenda_stare(a, loc, p_zi) ->> 'stare' = 'gata'), count(*) into m, n
      from public.agenda_sarcini a where a.activ and a.ritm = 'zilnic' and a.rol in (select public.rolurile_omului(u)) and (a.space_id is null or a.space_id = loc);
    if n > 0 then L := L || jsonb_build_object('cheie', 'agenda', 'titlu', 'Agenda zilei', 'url', '#/agenda?s=' || loc, 'facut', m >= n, 'nota', m || ' din ' || n); end if;
  end if;
  -- încasările și nota zilei: cine închide, sau responsabilul
  if (t.closes or rl) and exists (select 1 from public.spaces where id = loc and type = 'magazin') then
    L := L || jsonb_build_object('cheie', 'incasari', 'titlu', 'Încasările zilei scrise', 'url', '#/zi?s=' || loc,
      'facut', exists (select 1 from public.incasari_zi i where i.space_id = loc and i.zi = p_zi), 'echipa', true);
  end if;
  if t.closes then L := L || jsonb_build_object('cheie', 'inchidere', 'titlu', 'Fișa de închidere', 'url', '#/tura',
    'facut', exists (select 1 from public.checklist_runs r where r.space_id = loc and r.day = p_zi and r.finished_at is not null and r.title ilike '%nchid%')); end if;
  -- clock-out
  L := L || jsonb_build_object('cheie', 'clockout', 'titlu', 'Clock-out la plecare', 'url', '#/tura', 'facut', c.clock_out is not null,
    'nota', case when c.clock_out is not null then 'la ' || to_char(c.clock_out at time zone 'Europe/Bucharest', 'HH24:MI') else 'tura se termină la ' || to_char(t.ends, 'HH24:MI') end);
  return jsonb_build_object('zi', p_zi, 'space_id', loc, 'loc', public.nume_loc(loc), 'tura', true, 'program', to_char(t.starts, 'HH24:MI') || '–' || to_char(t.ends, 'HH24:MI'),
    'puncte', L, 'facute', (select count(*) from jsonb_array_elements(L) x where (x ->> 'facut')::boolean), 'toate', jsonb_array_length(L));
end $$;
revoke all on function public.ziua_omului(uuid, date) from public, anon, authenticated;

-- Seria: zile lucrate la rând închise 100% (din zile_om), plus azi dacă e deja închisă.
create or replace function public.serie_zile(u uuid)
returns int language plpgsql stable security definer set search_path = public as $$
declare r record; n int := 0;
begin
  for r in select facute, toate from public.zile_om where user_id = u and toate > 0 order by zi desc limit 60 loop
    exit when r.facute < r.toate; n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.serie_zile(uuid) from public, anon, authenticated;

create or replace function public.ziua_mea()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; z jsonb; s int;
begin
  if not public.is_member() then raise exception 'Intră în cont.'; end if;
  z := public.ziua_omului(auth.uid(), azi); s := public.serie_zile(auth.uid());
  return z || jsonb_build_object('serie', s + case when (z ->> 'toate')::int > 0 and (z ->> 'facute')::int = (z ->> 'toate')::int
                                                       and not exists (select 1 from public.zile_om where user_id = auth.uid() and zi = azi) then 1 else 0 end,
    'record', (select coalesce(max(x.n), 0) from (select count(*) as n from (select zi, facute = toate as ok, sum(case when facute < toate then 1 else 0 end) over (order by zi) as g
                                                    from public.zile_om where user_id = auth.uid() and toate > 0) q where ok group by g) x));
end $$;
revoke all on function public.ziua_mea() from public, anon;
grant execute on function public.ziua_mea() to authenticated;

-- ---------------------------------------------------------------------------
-- Standardul Madame: scorurile săptămânii, pentru toată echipa
-- ---------------------------------------------------------------------------
create or replace function public.cupa(p_luni date default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; v_luni date := date_trunc('week', coalesce(p_luni, azi))::date; cur date := date_trunc('week', azi)::date;
  eu text := coalesce((select t.space_id from public.shifts t where t.user_id = auth.uid() and t.day between azi - 14 and azi + 7 group by t.space_id order by count(*) desc limit 1), public.locatia_omului(auth.uid()));
begin
  if not public.is_member() then raise exception 'Intră în cont.'; end if;
  return jsonb_build_object('luni', v_luni, 'azi', azi, 'curenta', v_luni = cur, 'magazinul_meu', eu,
    'clasament', (select coalesce(jsonb_agg(x.r order by (x.r ->> 'scor')::int desc nulls last, x.r ->> 'nume'), '[]') from (
        select jsonb_build_object('id', s.id, 'nume', s.name) || case when v_luni = cur then public.cupa_scor(s.id, v_luni, v_luni + 6)
              else coalesce((select c.piloni || jsonb_build_object('scor', c.scor) from public.cupa_saptamani c where c.luni = v_luni and c.space_id = s.id), public.cupa_scor(s.id, v_luni, v_luni + 6)) end
            || jsonb_build_object('luna', public.cupa_luna(s.id, azi),
                 'trecuta', (select c.scor from public.cupa_saptamani c where c.luni = v_luni - 7 and c.space_id = s.id)) as r
        from public.spaces s where s.type = 'magazin') x),
    -- echipa magazinului meu: cine a închis ziua și cine nu, săptămâna asta
    'echipa', case when eu is not null then coalesce((select jsonb_agg(jsonb_build_object('nume', p.full_name, 'rol', p.role_code, 'eu', p.user_id = auth.uid(),
          'zile', (select count(*) from public.zile_om z where z.user_id = p.user_id and z.zi between v_luni and v_luni + 6 and z.toate > 0),
          'inchise', (select count(*) from public.zile_om z where z.user_id = p.user_id and z.zi between v_luni and v_luni + 6 and z.toate > 0 and z.facute = z.toate),
          'azi', case when v_luni = cur then (select jsonb_build_object('facute', q ->> 'facute', 'toate', q ->> 'toate') from public.ziua_omului(p.user_id, azi) q where (q ->> 'tura')::boolean) end,
          'serie', public.serie_zile(p.user_id)) order by p.full_name)
        from public.profiles p where p.active and exists (select 1 from public.shifts t where t.user_id = p.user_id and t.space_id = eu and t.day between v_luni and v_luni + 6)), '[]') end,
    'castigatori', coalesce((select jsonb_agg(jsonb_build_object('luni', c.luni, 'nume', s.name, 'scor', c.scor) order by c.luni desc)
        from public.cupa_saptamani c join public.spaces s on s.id = c.space_id where c.loc = 1 and c.luni >= cur - 56), '[]'));
end $$;
revoke all on function public.cupa(date) from public, anon;
grant execute on function public.cupa(date) to authenticated;

-- ---------------------------------------------------------------------------
-- Seara: se ține minte ziua fiecăruia. Luni dimineața: magazinul săptămânii. Pe 1: magazinul lunii.
-- ---------------------------------------------------------------------------
create or replace function public.cupa_tine_ziua(p_zi date)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  insert into public.zile_om (user_id, zi, space_id, facute, toate)
  select x.user_id, p_zi, z ->> 'space_id', (z ->> 'facute')::int, (z ->> 'toate')::int
  from (select distinct t.user_id from public.shifts t where t.day = p_zi) x cross join lateral public.ziua_omului(x.user_id, p_zi) z
  where (z ->> 'toate')::int > 0
  on conflict (user_id, zi) do update set facute = excluded.facute, toate = excluded.toate, space_id = excluded.space_id;
  get diagnostics n = row_count; return n;
end $$;
revoke all on function public.cupa_tine_ziua(date) from public, anon, authenticated;

create or replace function public.cupa_inchide_saptamana(p_luni date)
returns int language plpgsql security definer set search_path = public as $$
declare v_luni date := date_trunc('week', p_luni)::date; n int; castig record; txt text;
begin
  insert into public.cupa_saptamani (luni, space_id, scor, piloni)
  select v_luni, s.id, (q ->> 'scor')::int, q - 'scor' from public.spaces s cross join lateral public.cupa_scor(s.id, v_luni, v_luni + 6) q where s.type = 'magazin'
  on conflict (luni, space_id) do update set scor = excluded.scor, piloni = excluded.piloni;
  update public.cupa_saptamani c set loc = r.loc from (select space_id, rank() over (order by scor desc nulls last) as loc from public.cupa_saptamani x where x.luni = v_luni) r
   where c.luni = v_luni and c.space_id = r.space_id;
  -- fără câștigător: fiecare își vede magazinul față de standard (100), nu față de celelalte
  if not exists (select 1 from public.cupa_saptamani c where c.luni = v_luni and c.scor > 0) then return 0; end if;
  -- anunțul unei săptămâni pleacă o singură dată, oricâte rulări ar fi
  if exists (select 1 from public.notifications where kind = 'cupa' and url = '#/standardul?luni=' || v_luni) then return 0; end if;
  select string_agg(s.name || ' · ' || coalesce(c.scor::text, '—') || ' din 100', E'\n' order by s.name) into txt
    from public.cupa_saptamani c join public.spaces s on s.id = c.space_id where c.luni = v_luni;
  insert into public.notifications (user_id, kind, title, body, url)
  select p.user_id, 'cupa', case when m.scor is not null then 'Standardul Madame · ' || ms.name || ': ' || m.scor || ' din 100' else 'Standardul Madame · scorurile săptămânii' end, txt, '#/standardul?luni=' || v_luni
  from public.profiles p left join public.cupa_saptamani m on m.luni = v_luni and m.space_id = public.locatia_omului(p.user_id) left join public.spaces ms on ms.id = m.space_id
  where p.active;
  get diagnostics n = row_count; return n;
end $$;
revoke all on function public.cupa_inchide_saptamana(date) from public, anon, authenticated;

create or replace function public.cupa_anunta_luna(p_luna date)
returns int language plpgsql security definer set search_path = public as $$
declare l date := date_trunc('month', p_luna)::date; n int; txt text; primul text;
begin
  select string_agg(x.nume || ' · ' || x.scor || ' din 100', E'\n' order by x.nume) into txt
    from (select s.name as nume, public.cupa_luna(s.id, l) as scor from public.spaces s where s.type = 'magazin') x where x.scor is not null;
  if txt is null then return 0; end if;
  insert into public.notifications (user_id, kind, title, body, url)
  select p.user_id, 'cupa', 'Standardul Madame · scorurile lunii', txt, '#/standardul' from public.profiles p where p.active;
  get diagnostics n = row_count; return n;
end $$;
revoke all on function public.cupa_anunta_luna(date) from public, anon, authenticated;

create or replace function public.cupa_la_ora()
returns void language plpgsql security definer set search_path = public as $$
declare acum timestamp := now() at time zone 'Europe/Bucharest'; azi date := (now() at time zone 'Europe/Bucharest')::date;
begin
  if acum::time >= '23:30' and public.o_data('cupa:zi:' || azi) then perform public.cupa_tine_ziua(azi); end if;
  if acum::time < '06:00' and public.o_data('cupa:zi-tarziu:' || (azi - 1)) then perform public.cupa_tine_ziua(azi - 1); end if;   -- prinde și clock-out-urile de după 23:30
  if extract(isodow from azi) = 1 and acum::time >= '08:00' and acum::time < '08:30' and public.o_data('cupa:sapt:' || azi) then perform public.cupa_inchide_saptamana(azi - 7); end if;
  if extract(day from azi) = 1 and acum::time >= '08:30' and acum::time < '09:00' and public.o_data('cupa:luna:' || azi) then perform public.cupa_anunta_luna(azi - 1); end if;
end $$;
revoke all on function public.cupa_la_ora() from public, anon, authenticated;

do $$ begin
  perform cron.unschedule('cupa-magazinelor') where exists (select 1 from cron.job where jobname = 'cupa-magazinelor');
  perform cron.schedule('cupa-magazinelor', '*/5 * * * *', 'select public.cupa_la_ora()');
exception when undefined_table or undefined_function or invalid_schema_name then
  raise notice 'pg_cron nu e disponibil: cupa nu se închide singură';
end $$;

notify pgrst, 'reload schema';
