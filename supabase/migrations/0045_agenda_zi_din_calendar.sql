-- 0045 · Agenda: programare pe o zi anume din calendar, cu oră
--
-- Pe lângă zilele săptămânii, responsabilul poate pune o sarcină într-o zi anume (de exemplu inventarul pe
-- 30 decembrie la 18:00, sau o sarcină „când e cazul” joia viitoare la 14:00). În ziua aceea sarcina apare la
-- „De făcut acum” și mementoul pleacă la ora aleasă; dacă ziua trece fără bifă, apare „în urmă”.
-- Se poate rula de mai multe ori. Cere 0043.

create table if not exists public.agenda_date (
  sarcina_id bigint not null references public.agenda_sarcini(id) on delete cascade,
  space_id   text not null references public.spaces(id) on update cascade on delete cascade,
  zi         date not null,
  ora        time,
  pus_de     uuid,
  pus_la     timestamptz not null default now(),
  primary key (sarcina_id, space_id, zi)
);
alter table public.agenda_date enable row level security;
revoke all on public.agenda_date from anon, authenticated;
grant all on public.agenda_date to service_role;

create or replace function public.agenda_stare(s public.agenda_sarcini, p_space text, p_azi date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare de_la date; pana date; facute int; bifat boolean; stare text; termen date; ramase int; pl public.agenda_plan; tinta int := s.tinta; trecute int; azi_dow int := extract(isodow from p_azi)::int; fereastra date;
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
  -- zilele din calendar alese de responsabil: în ziua aleasă sarcina e „de azi”; o zi aleasă trecută, fără nicio bifă de atunci, e „în urmă”
  if stare <> 'gata' and s.auto is null then
    fereastra := case when s.ritm = 'la_nevoie' then p_azi - 14 else de_la end;
    if not bifat and exists (select 1 from public.agenda_date d where d.sarcina_id = s.id and d.space_id = p_space and d.zi = p_azi) then stare := 'azi';
    elsif exists (select 1 from public.agenda_date d where d.sarcina_id = s.id and d.space_id = p_space and d.zi >= fereastra and d.zi < p_azi
                  and not exists (select 1 from public.agenda_bife b where b.sarcina_id = s.id and b.space_id = p_space and b.zi >= d.zi and b.zi <= p_azi)) then stare := 'intarziata';
    end if;
  end if;
  return jsonb_build_object('facute', facute, 'bifat_azi', bifat, 'stare', stare, 'termen', termen, 'auto', s.auto, 'tinta', tinta,
    'date', coalesce((select jsonb_agg(jsonb_build_object('zi', d.zi, 'ora', to_char(d.ora, 'HH24:MI'), 'de', public.nume_om(d.pus_de)) order by d.zi)
                      from public.agenda_date d where d.sarcina_id = s.id and d.space_id = p_space and d.zi >= p_azi), '[]'),
    'plan', case when pl.sarcina_id is not null then jsonb_build_object('zile', to_jsonb(pl.zile), 'zi_luna', pl.zi_luna, 'ora', to_char(pl.ora, 'HH24:MI'), 'de', public.nume_om(pl.pus_de)) end);
end $$;
revoke all on function public.agenda_stare(public.agenda_sarcini, text, date) from public, anon, authenticated;

-- Pune (sau scoate) o sarcină într-o zi din calendar, la un magazin.
create or replace function public.agenda_programeaza_data(p_sarcina bigint, p_space text, p_zi date, p_ora text default null, p_scoate boolean default false)
returns void language plpgsql security definer set search_path = public as $$
declare s public.agenda_sarcini; azi date := (now() at time zone 'Europe/Bucharest')::date; o time := nullif(trim(coalesce(p_ora, '')), '')::time;
begin
  select * into s from public.agenda_sarcini where id = p_sarcina and activ and (space_id is null or space_id = p_space);
  if not found then raise exception 'Sarcina nu mai e în listă.'; end if;
  if s.auto is not null then raise exception 'Sarcina asta se bifează singură; nu se programează.'; end if;
  if not public.agenda_al_meu(s.rol, p_space) then raise exception 'Sarcina asta o programează %.', (select name from public.roles where code = s.rol); end if;
  if p_scoate then
    delete from public.agenda_date where sarcina_id = p_sarcina and space_id = p_space and zi = p_zi;
  else
    if p_zi is null or p_zi < azi then raise exception 'Alege o zi de azi înainte.'; end if;
    if p_zi > azi + 370 then raise exception 'Alege o zi din următorul an.'; end if;
    insert into public.agenda_date (sarcina_id, space_id, zi, ora, pus_de) values (p_sarcina, p_space, p_zi, o, auth.uid())
    on conflict (sarcina_id, space_id, zi) do update set ora = excluded.ora, pus_de = excluded.pus_de, pus_la = now();
  end if;
  if to_regprocedure('public.act(uuid, text, text, text, text, boolean)') is not null then
    perform public.act(auth.uid(), p_space, 'plan', case when p_scoate then 'a scos din calendar: ' else 'a pus în calendar: ' end || s.titlu || ' · ' || to_char(p_zi, 'DD.MM.YYYY')
      || case when not p_scoate and o is not null then ' la ' || to_char(o, 'HH24:MI') else '' end, '#/agenda?s=' || p_space);
  end if;
end $$;
revoke all on function public.agenda_programeaza_data(bigint, text, date, text, boolean) from public, anon;
grant execute on function public.agenda_programeaza_data(bigint, text, date, text, boolean) to authenticated;

-- Mementoul: ora zilei din calendar are întâietate, apoi ora programării săptămânale, apoi ora sarcinii.
create or replace function public.agenda_mementouri()
returns int language plpgsql security definer set search_path = public as $$
declare acum timestamp := now() at time zone 'Europe/Bucharest'; azi date := (now() at time zone 'Europe/Bucharest')::date; r record; n int := 0; k int;
begin
  for r in select s as sarcina, l.id as loc, l.name as nume, coalesce(d.ora, pl.ora, s.ora) as ora
            from public.agenda_sarcini s join public.spaces l on l.type = 'magazin' and (s.space_id is null or s.space_id = l.id)
            left join public.agenda_plan pl on pl.sarcina_id = s.id and pl.space_id = l.id
            left join public.agenda_date d on d.sarcina_id = s.id and d.space_id = l.id and d.zi = azi
            where s.activ and (s.ritm <> 'la_nevoie' or d.zi is not null) and coalesce(d.ora, pl.ora, s.ora) is not null loop
    if acum::time >= r.ora and acum::time < r.ora + interval '30 minutes'
       and public.agenda_stare(r.sarcina, r.loc, azi) ->> 'stare' in ('azi', 'intarziata') and public.o_data('agenda:' || (r.sarcina).id || ':' || r.loc || ':' || azi) then
      insert into public.notifications (user_id, kind, title, body, url, space_id)
      select p.user_id, 'agenda', 'De făcut: ' || (r.sarcina).titlu, r.nume || ' · bifează în Agendă după ce e gata.', '#/agenda?s=' || r.loc, r.loc
      from public.profiles p where p.active and (r.sarcina).rol in (select public.rolurile_omului(p.user_id)) and public.vede_locatia(p.user_id, r.loc);
      get diagnostics k = row_count; n := n + k;
    end if;
  end loop;
  delete from public.agenda_date where zi < azi - 60;
  return n;
end $$;
revoke all on function public.agenda_mementouri() from public, anon, authenticated;

notify pgrst, 'reload schema';
