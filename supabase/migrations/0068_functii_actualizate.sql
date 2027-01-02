-- Funcții din 0001-0056 a căror variantă live este mai nouă
-- Reconstituită din structura bazei live (citire, 29 decembrie 2026). Conține doar structură, fără date.
-- ATENȚIE: pe baza live aceste obiecte există deja. Fișierul se rulează numai pe o bază nouă, după 0056.
do $garda$ begin
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    if exists (select 1 from supabase_migrations.schema_migrations where version = '20261224010304') then
      raise exception 'Structura din 0068_functii_actualizate există deja în această bază. Nu se rulează aici.';
    end if;
  end if;
end $garda$;
set check_function_bodies = off;
set search_path = public, extensions;

CREATE OR REPLACE FUNCTION public.agenda_mementouri()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare acum timestamp := now() at time zone 'Europe/Bucharest'; azi date := (now() at time zone 'Europe/Bucharest')::date; r record; n int := 0; k int;
begin
  for r in select s as sarcina, l.id as loc, l.name as nume, coalesce(d.ora, pl.ora, s.ora) as ora
            from public.agenda_sarcini s join public.spaces l on l.type = 'magazin' and (s.space_id is null or s.space_id = l.id)
            left join public.agenda_plan pl on pl.sarcina_id = s.id and pl.space_id = l.id
            left join public.agenda_date d on d.sarcina_id = s.id and d.space_id = l.id and d.zi = azi
            where s.activ and (s.ritm <> 'la_nevoie' or d.zi is not null) and coalesce(d.ora, pl.ora, s.ora) is not null loop
    if acum::time >= r.ora and acum::time < r.ora + interval '30 minutes' and not public.agenda_inchis(r.loc, azi)
       and public.agenda_stare(r.sarcina, r.loc, azi) ->> 'stare' in ('azi', 'intarziata') and public.o_data('agenda:' || (r.sarcina).id || ':' || r.loc || ':' || azi) then
      insert into public.notifications (user_id, kind, title, body, url, space_id)
      select p.user_id, 'agenda', 'De făcut: ' || (r.sarcina).titlu, r.nume || ' · bifează în Agendă după ce e gata.', '#/agenda?s=' || r.loc, r.loc
      from public.profiles p where p.active and (r.sarcina).rol in (select public.rolurile_omului(p.user_id)) and public.vede_locatia(p.user_id, r.loc);
      get diagnostics k = row_count; n := n + k;
    end if;
  end loop;
  delete from public.agenda_date where zi < azi - 60;
  return n;
end $function$;
revoke all on function public.agenda_mementouri() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.agenda_nefacute()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; l record; t text; c int; n int := 0; k int;
begin
  for l in select sp.id, sp.name from public.spaces sp where sp.type = 'magazin' and not public.agenda_inchis(sp.id, azi) loop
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
end $function$;
revoke all on function public.agenda_nefacute() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.bilant_date(p_zi date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
          where t.space_id = s.id and t.day = p_zi and not t.fara_pontaj), '[]'),
      'fara_pontaj', coalesce((select jsonb_agg(jsonb_build_object('nota', y.note, 'program', y.program, 'oameni', y.oameni) order by y.program, y.note) from (
          select t.note, to_char(t.starts, 'HH24:MI') || '–' || to_char(t.ends, 'HH24:MI') as program, count(*) as oameni
          from public.shifts t where t.space_id = s.id and t.day = p_zi and t.fara_pontaj group by 1, 2) y), '[]'),
      'neprogramati', coalesce((select jsonb_agg(distinct p.full_name) from public.clockings k join public.profiles p on p.user_id = k.user_id
          where k.space_id = s.id and (k.clock_in at time zone 'Europe/Bucharest')::date = p_zi
            and not exists (select 1 from public.shifts t where t.user_id = k.user_id and t.day = p_zi and t.space_id = s.id)), '[]'),
      'deschis_la', (select to_char(min(k.clock_in) at time zone 'Europe/Bucharest', 'HH24:MI') from public.clockings k where k.space_id = s.id and (k.clock_in at time zone 'Europe/Bucharest')::date = p_zi
          and not exists (select 1 from public.shifts f where f.id = k.shift_id and f.fara_pontaj)),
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
end $function$;
revoke all on function public.bilant_date(p_zi date) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.bonus_proceduri(p_space text, p_de date, p_pana date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with zile as (
    select distinct x.d as zi from (
      select s.day as d from public.shifts s where s.space_id = p_space and not s.fara_pontaj and s.day between p_de and p_pana
      union
      select (c.clock_in at time zone 'Europe/Bucharest')::date from public.clockings c
      where c.space_id = p_space and (c.clock_in at time zone 'Europe/Bucharest')::date between p_de and p_pana
        and not exists (select 1 from public.shifts t where t.id = c.shift_id and t.fara_pontaj)) x
    where now() > ((x.d + 1)::timestamp + interval '3 hours') at time zone 'Europe/Bucharest'
  ), tipuri as (
    select k.tip from (values ('deschidere'), ('inchidere')) k (tip)
    where exists (select 1 from public.procedure_docs d where d.space_id = p_space and d.procedure_code is null
                  and d.role_code is null and d.source_file ilike 'Procedura_' || k.tip || '%')
  ), st as (
    select z.zi, t.tip, f.gata_la, f.la_termen,
           exists (select 1 from public.contestatii c join public.shifts s on s.id = split_part(c.cheie, ':', 2)::bigint
                   where c.status = 'admisa' and c.cheie like 'fisa-lipsa:%' and s.space_id = p_space and s.day = z.zi
                     and split_part(c.cheie, ':', 3) = left(t.tip, 1)) as scuzata
    from zile z cross join tipuri t
    cross join lateral (
      select min(r.finished_at) as gata_la, coalesce(bool_or(r.due_at is null or r.finished_at <= r.due_at), false) as la_termen
      from public.checklist_runs r join public.procedure_docs d on d.id = r.doc_id
      where r.space_id = p_space and r.day = z.zi and r.finished_at <= ((z.zi + 1)::timestamp + interval '3 hours') at time zone 'Europe/Bucharest'
        and d.procedure_code is null and d.role_code is null and d.source_file ilike 'Procedura_' || t.tip || '%') f
  ), pe_tip as (
    select tip, jsonb_build_object('asteptate', count(*), 'facute', count(gata_la), 'la_termen', count(*) filter (where gata_la is not null and la_termen),
             'scuzate', count(*) filter (where gata_la is null and scuzata)) as j from st group by tip
  )
  select jsonb_build_object(
    'zile', (select count(*) from zile),
    'deschideri', (select j from pe_tip where tip = 'deschidere'),
    'inchideri', (select j from pe_tip where tip = 'inchidere'),
    'procent', case when (select count(*) from st) > 0
                 then round(100.0 * (select count(*) from st where gata_la is not null or scuzata) / (select count(*) from st), 1) end,
    'lipsa', (select coalesce(jsonb_agg(jsonb_build_object('zi', zi, 'tip', tip) order by zi, tip), '[]') from st where gata_la is null and not scuzata),
    'ture', (select count(*) from public.shifts s where s.space_id = p_space and not s.fara_pontaj and s.day between p_de and p_pana
               and public.tura_start(s) < now() - interval '10 minutes'),
    'ture_la_timp', (select count(*) from public.shifts s where s.space_id = p_space and not s.fara_pontaj and s.day between p_de and p_pana
               and exists (select 1 from public.clockings c where c.shift_id = s.id and c.clock_in <= public.tura_start(s) + interval '5 minutes')))
$function$;
revoke all on function public.bonus_proceduri(p_space text, p_de date, p_pana date) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.can_use_pl()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.is_member() and public.my_role() = 'GM' and public.can_see_section('pl')
$function$;
revoke all on function public.can_use_pl() from public, anon, authenticated, service_role;
grant execute on function public.can_use_pl() to authenticated;

CREATE OR REPLACE FUNCTION public.cmd_anuleaza(p_id bigint, p_motiv text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.cmd_comenzi; sectii text[];
begin
  select * into c from public.cmd_comenzi where id = p_id for update;
  if c.id is null then raise exception 'Comanda nu există.'; end if;
  if c.created_by is distinct from auth.uid() and not public.cmd_birou() and not (c.fel = 'b2b' and public.cmd_paine()) then raise exception 'Comanda o anulează cine a pus-o sau biroul.'; end if;
  if c.stare = 'anulata' then return; end if;
  if c.fel = 'b2b' and public.cmd_paine() then perform public.cmd_paine_verifica(p_id, null); end if;
  if length(trim(coalesce(p_motiv, ''))) < 3 then raise exception 'Scrie de ce se anulează.'; end if;
  update public.cmd_comenzi set stare = 'anulata', motiv = trim(p_motiv), updated_at = now() where id = p_id;
  select coalesce(array_agg(distinct sectie), '{}') into sectii from public.cmd_linii where comanda_id = p_id;
  insert into public.notifications (user_id, kind, title, body, url)
  select u, 'comanda', 'Comandă anulată · ' || public.cmd_zi_text(c.zi), c.client_nume || ': ' || trim(p_motiv), '#/comenzi?zi=' || c.zi || '&c=' || p_id
  from public.cmd_oamenii_locului(c.pregatit_la, c.zi) u where c.pregatit_la is not null and u is distinct from auth.uid();
  perform public.cmd_anunta_sectii(sectii, 'Comandă anulată · ' || public.cmd_zi_text(c.zi),
    coalesce(nullif(c.client_nume, ''), 'Comanda') || ': ' || trim(p_motiv), '#/comenzi?zi=' || c.zi || '&v=foaie');
  if c.fel = 'b2b' and public.cmd_paine() then perform public.cmd_paine_anunta(p_id, 'comandă anulată'); end if;
end $function$;
revoke all on function public.cmd_anuleaza(p_id bigint, p_motiv text) from public, anon, authenticated, service_role;
grant execute on function public.cmd_anuleaza(p_id bigint, p_motiv text) to authenticated;

CREATE OR REPLACE FUNCTION public.cmd_raspunde(p_linii bigint[], p_stare text, p_raspuns text DEFAULT ''::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare ale_mele text[] := public.cmd_sectiile_mele(); n int; r record; v_rasp text := trim(coalesce(p_raspuns, ''));
begin
  if cardinality(ale_mele) = 0 then raise exception 'Liniile le confirmă producția.'; end if;
  if p_stare not in ('confirmata', 'refuzata') then raise exception 'Răspuns necunoscut.'; end if;
  if p_stare = 'refuzata' and length(v_rasp) < 3 then raise exception 'Scrie de ce nu se poate.'; end if;
  if exists (select 1 from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id
             where l.id = any (p_linii) and (l.sectie <> all (ale_mele) or c.stare = 'anulata')) then
    raise exception 'Poți răspunde doar la liniile secției tale, din comenzi active.';
  end if;
  update public.cmd_linii set stare = p_stare, raspuns = v_rasp, raspuns_de = auth.uid(), raspuns_la = now()
  where id = any (p_linii) and (stare <> p_stare or raspuns <> v_rasp);
  get diagnostics n = row_count;
  if p_stare = 'refuzata' then
    insert into public.notifications (user_id, kind, title, body, url)
    select u, 'comanda', 'Producția nu poate · ' || public.cmd_zi_text(o.zi), o.client_nume || ': ' || o.produse || ' · ' || v_rasp, '#/comenzi?zi=' || o.zi || '&c=' || o.id
    from (select c.id, c.zi, c.client_nume, c.pregatit_la, c.created_by, string_agg(l.produs_nume, ', ' order by l.id) as produse from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id
          where l.id = any (p_linii) and l.sectie = 'patiserie' and l.raspuns_de = auth.uid() and l.raspuns_la = now() and c.pregatit_la is not null group by c.id) o, public.cmd_oamenii_locului(o.pregatit_la, o.zi) u
    where u is distinct from auth.uid() and u is distinct from o.created_by;
  end if;
  -- cine a comandat află o dată pe comandă
  for r in select c.id, c.created_by, c.zi, c.fel, c.client_nume, count(*) as cate, string_agg(l.produs_nume, ', ' order by l.id) as produse
           from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id
           where l.id = any (p_linii) and l.raspuns_de = auth.uid() and l.raspuns_la = now() and c.created_by is distinct from auth.uid() and c.created_by is not null
           group by c.id loop
    insert into public.notifications (user_id, kind, title, body, url)
    values (r.created_by, 'comanda',
      case p_stare when 'confirmata' then 'Comandă confirmată' else 'Producția nu poate' end || ' · ' || public.cmd_zi_text(r.zi),
      coalesce(nullif(r.client_nume, '') || ': ', '') || case p_stare when 'confirmata' then r.cate || ' linii confirmate' else r.produse || ' · ' || v_rasp end,
      '#/comenzi?zi=' || r.zi || '&c=' || r.id);
  end loop;
  return n;
end $function$;
revoke all on function public.cmd_raspunde(p_linii bigint[], p_stare text, p_raspuns text) from public, anon, authenticated, service_role;
grant execute on function public.cmd_raspunde(p_linii bigint[], p_stare text, p_raspuns text) to authenticated;

CREATE OR REPLACE FUNCTION public.cmd_salveaza(p jsonb)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  azi date := (now() at time zone 'Europe/Bucharest')::date;
  v_id bigint := nullif(p ->> 'id', '')::bigint; c public.cmd_comenzi; cl public.cmd_clienti;
  v_fel text := p ->> 'fel'; v_zi date := (p ->> 'zi')::date; v_space text := nullif(p ->> 'space_id', '');
  v_nume text := trim(coalesce(p ->> 'client_nume', '')); v_client bigint := nullif(p ->> 'client_id', '')::bigint;
  l jsonb; pr public.cmd_produse; v_lid bigint; v_pnume text; v_sectie text; v_unit text; v_cant numeric; v_det text;
  v_tarzie boolean; pastrate bigint[] := '{}'; atinse text[] := '{}'; ex public.cmd_linii; nou boolean := v_id is null; cine text;
begin
  if not public.is_member() then raise exception 'Nu ai acces.'; end if;
  if v_zi is null then raise exception 'Alege ziua livrării.'; end if;
  if v_zi < azi then raise exception 'Ziua livrării a trecut.'; end if;
  if jsonb_typeof(p -> 'linii') is distinct from 'array' or jsonb_array_length(p -> 'linii') = 0 then raise exception 'Adaugă cel puțin un produs.'; end if;
  if nou then
    if v_fel is null or v_fel not in ('b2b', 'client', 'magazin', 'intern') then raise exception 'Alege felul comenzii.'; end if;
  else
    select * into c from public.cmd_comenzi where id = v_id for update;
    if c.id is null then raise exception 'Comanda nu există.'; end if;
    if c.created_by is distinct from auth.uid() and not public.cmd_birou() and not (c.fel = 'b2b' and public.cmd_paine()) then raise exception 'Comanda o schimbă cine a pus-o sau biroul.'; end if;
    if c.stare = 'anulata' then raise exception 'Comanda e anulată.'; end if;
    if c.zi < azi then raise exception 'Comanda e din trecut.'; end if;
    v_fel := c.fel;
  end if;
  if v_fel = 'b2b' and public.cmd_paine() then perform public.cmd_paine_verifica(v_id, p);
  elsif v_fel = 'b2b' and not public.cmd_birou() then raise exception 'Comenzile B2B le pune biroul.'; end if;
  if v_fel in ('client', 'magazin', 'intern') then
    if v_space is null then raise exception 'Alege locația.'; end if;
    if not public.can_see_space(v_space) then raise exception 'Nu lucrezi la locația asta.'; end if;
  end if;
  if v_client is not null then
    select * into cl from public.cmd_clienti where id = v_client;
    if cl.id is null then raise exception 'Clientul nu mai e în listă.'; end if;
    v_nume := cl.nume;
  end if;
  if v_fel in ('b2b', 'client') and v_nume = '' then raise exception 'Scrie clientul.'; end if;
  v_tarzie := public.cmd_tarzie(v_zi);

  if nou then
    insert into public.cmd_comenzi (fel, client_id, client_nume, telefon, avans, space_id, zi, tura, ora, livrare, aviz_pe, nota, pregatit_la)
    values (v_fel, v_client, v_nume, trim(coalesce(p ->> 'telefon', '')), nullif(p ->> 'avans', '')::numeric, v_space, v_zi,
            nullif(p ->> 'tura', '')::int, trim(coalesce(p ->> 'ora', '')), trim(coalesce(p ->> 'livrare', '')), trim(coalesce(p ->> 'aviz_pe', '')), trim(coalesce(p ->> 'nota', '')),
            case when v_fel = 'b2b' then public.cmd_locul(p, c, v_client, v_nume) end)
    returning id into v_id;
  else
    update public.cmd_comenzi set client_id = v_client, client_nume = v_nume, telefon = case when c.created_by is distinct from auth.uid() and public.cmd_paine() then c.telefon else trim(coalesce(p ->> 'telefon', '')) end, avans = nullif(p ->> 'avans', '')::numeric,
      pregatit_la = case when v_fel = 'b2b' then public.cmd_locul(p, c, v_client, v_nume) end, space_id = v_space, zi = v_zi, tura = nullif(p ->> 'tura', '')::int, ora = trim(coalesce(p ->> 'ora', '')), livrare = trim(coalesce(p ->> 'livrare', '')),
      aviz_pe = trim(coalesce(p ->> 'aviz_pe', '')), nota = trim(coalesce(p ->> 'nota', '')), updated_at = now()
    where id = v_id;
    -- ziua s-a schimbat: toate liniile se confirmă din nou
    if c.zi <> v_zi then
      update public.cmd_linii set stare = 'noua', modificata = true, tarzie = v_tarzie, raspuns = '', raspuns_de = null, raspuns_la = null where comanda_id = v_id;
      select coalesce(array_agg(distinct sectie), '{}') into atinse from public.cmd_linii where comanda_id = v_id;
    end if;
  end if;

  for l in select * from jsonb_array_elements(p -> 'linii') loop
    v_lid := nullif(l ->> 'id', '')::bigint; v_cant := nullif(l ->> 'cantitate', '')::numeric; v_det := trim(coalesce(l ->> 'detalii', ''));
    if v_cant is null or v_cant <= 0 then raise exception 'Fiecare produs are nevoie de o cantitate.'; end if;
    if nullif(l ->> 'produs_id', '') is not null then
      select * into pr from public.cmd_produse where id = (l ->> 'produs_id')::bigint;
      if pr.id is null then raise exception 'Un produs nu mai e în catalog.'; end if;
      v_pnume := pr.nume; v_sectie := pr.sectie; v_unit := coalesce(nullif(l ->> 'unitate', ''), pr.unitate);
    else
      pr := null; v_pnume := trim(coalesce(l ->> 'produs_nume', '')); v_sectie := l ->> 'sectie'; v_unit := coalesce(nullif(l ->> 'unitate', ''), 'buc');
      if v_pnume = '' then raise exception 'Scrie produsul.'; end if;
      if not exists (select 1 from public.cmd_sectii where cod = v_sectie) then raise exception 'Alege secția pentru „%”.', v_pnume; end if;
    end if;
    if v_lid is null then
      insert into public.cmd_linii (comanda_id, produs_id, produs_nume, sectie, cantitate, unitate, detalii, tarzie, modificata)
      values (v_id, pr.id, v_pnume, v_sectie, v_cant, v_unit, v_det, v_tarzie, not nou) returning id into v_lid;
      atinse := atinse || v_sectie;
    else
      select * into ex from public.cmd_linii where id = v_lid and comanda_id = v_id;
      if ex.id is null then raise exception 'O linie nu ține de comanda asta.'; end if;
      if ex.produs_nume <> v_pnume or ex.cantitate <> v_cant or ex.unitate <> v_unit or ex.detalii <> v_det or ex.sectie <> v_sectie then
        update public.cmd_linii set produs_id = pr.id, produs_nume = v_pnume, sectie = v_sectie, cantitate = v_cant, unitate = v_unit, detalii = v_det,
          stare = 'noua', modificata = true, tarzie = v_tarzie, raspuns = '', raspuns_de = null, raspuns_la = null where id = v_lid;
        atinse := atinse || v_sectie || ex.sectie;
      end if;
    end if;
    pastrate := pastrate || v_lid;
  end loop;
  -- liniile scoase din comandă
  with scoase as (delete from public.cmd_linii where comanda_id = v_id and id <> all (pastrate) returning sectie)
  select atinse || coalesce(array_agg(sectie), '{}') into atinse from scoase;

  if cardinality(atinse) > 0 then
    cine := case v_fel when 'magazin' then 'Necesar ' || coalesce((select name from public.spaces where id = v_space), '')
                       when 'intern' then 'Creme și materii prime, ' || coalesce((select name from public.spaces where id = v_space), '')
                       else v_nume end;
    perform public.cmd_anunta_sectii(atinse,
      case when v_tarzie then 'Comandă târzie' when nou then 'Comandă nouă' else 'Comandă schimbată' end || ' · ' || public.cmd_zi_text(v_zi),
      cine || ': ' || (select count(*) from public.cmd_linii where comanda_id = v_id and sectie = any (atinse)) || ' linii de confirmat'
        || case when v_tarzie then ' (după ora-limită)' else '' end,
      '#/comenzi?zi=' || v_zi || '&v=foaie');
  end if;
  if v_fel = 'b2b' then perform public.cmd_locul_afla(v_id, c, atinse); end if;
  if v_fel = 'b2b' and public.cmd_paine() and (nou or cardinality(atinse) > 0 or exists (select 1 from public.cmd_comenzi x where x.id = v_id
      and (x.zi, x.client_id, x.livrare, x.ora, x.tura, x.aviz_pe, x.nota, x.avans) is distinct from (c.zi, c.client_id, c.livrare, c.ora, c.tura, c.aviz_pe, c.nota, c.avans))) then
    perform public.cmd_paine_anunta(v_id, case when nou then 'comandă nouă' else 'comandă schimbată' end); end if;
  return v_id;
end $function$;
revoke all on function public.cmd_salveaza(p jsonb) from public, anon, authenticated, service_role;
grant execute on function public.cmd_salveaza(p jsonb) to authenticated;

CREATE OR REPLACE FUNCTION public.cmd_tine_minte_clientul()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_id bigint;
begin
  if new.fel <> 'b2b' or trim(new.client_nume) = '' or public.cmd_paine() then return new; end if;
  if new.client_id is null then
    select id into v_id from public.cmd_clienti where lower(trim(nume)) = lower(trim(new.client_nume)) limit 1;
    if v_id is null then
      insert into public.cmd_clienti (nume, livrare, ora, aviz_pe) values (trim(new.client_nume), new.livrare, new.ora, new.aviz_pe)
      on conflict (nume) do update set activ = true returning id into v_id;
    end if;
    new.client_id := v_id;
  end if;
  update public.cmd_clienti set activ = true,
    livrare = case when new.livrare <> '' then new.livrare else livrare end,
    ora = case when new.ora <> '' then new.ora else ora end,
    aviz_pe = case when new.aviz_pe <> '' then new.aviz_pe else aviz_pe end,
    pregatit_la = case when new.pregatit_la is null then pregatit_la when pregatit_la is null then new.pregatit_la
      when (select count(*) from (select o.pregatit_la as loc from public.cmd_comenzi o where o.client_id = new.client_id and o.fel = 'b2b' and o.stare = 'trimisa' and o.pregatit_la is not null and o.id <> new.id order by o.zi desc, o.id desc limit 4) u where u.loc = new.pregatit_la) >= 3 then new.pregatit_la else pregatit_la end
  where id = new.client_id;
  if new.livrare <> '' then
    insert into public.cmd_adrese (client_id, adresa) values (new.client_id, new.livrare)
    on conflict (client_id, adresa) do update set folosita = now();
  end if;
  return new;
end $function$;
revoke all on function public.cmd_tine_minte_clientul() from public, anon, authenticated, service_role;
grant execute on function public.cmd_tine_minte_clientul() to public;

CREATE OR REPLACE FUNCTION public.cmd_vede(c cmd_comenzi)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.is_member() and (public.cmd_birou() or cardinality(public.cmd_sectiile_mele()) > 0 or c.created_by = auth.uid()
    or (c.space_id is not null and public.can_see_space(c.space_id))
    or (c.pregatit_la is not null and array['PP + B', 'RL'] && array(select public.rolurile_omului(auth.uid())) and public.vede_locatia(auth.uid(), c.pregatit_la))
    or (c.pregatit_la is not null and 'PP + B' in (select public.rolurile_omului(auth.uid())) and exists (select 1 from public.shifts s where s.user_id = auth.uid() and s.space_id = c.pregatit_la and s.day = c.zi and not s.fara_pontaj)))
$function$;
revoke all on function public.cmd_vede(c cmd_comenzi) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmd_zi(p_zi date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare ale_mele text[] := public.cmd_sectiile_mele(); birou boolean := public.cmd_birou();
begin
  if not public.is_member() then raise exception 'Nu ai acces.'; end if;
  return case when public.cmd_paine() then '{"paine": "brutarie"}'::jsonb else '{}' end || jsonb_build_object('zi', p_zi, 'tarzie', public.cmd_tarzie(p_zi), 'ora_limita', (select to_char(ora_limita, 'HH24:MI') from public.cmd_setari where id = 1),
    'sectiile_mele', to_jsonb(ale_mele), 'birou', birou, 'magazine', case when birou then (select jsonb_agg(jsonb_build_object('id', s.id, 'nume', s.name) order by s.position) from public.spaces s where s.type = 'magazin') else '[]' end,
    'comenzi', coalesce((select jsonb_agg(x.j order by x.ord, x.id) from (
      select c.id, case c.stare when 'anulata' then 1 else 0 end as ord, jsonb_build_object(
        'id', c.id, 'fel', c.fel, 'client_id', c.client_id, 'client_nume', c.client_nume, 'pregatit_la', c.pregatit_la, 'pregatit_loc', (select name from public.spaces where id = c.pregatit_la), 'space_id', c.space_id, 'loc', (select name from public.spaces where id = c.space_id), 'zi', c.zi, 'tura', c.tura, 'ora', c.ora,
        'livrare', c.livrare, 'aviz_pe', c.aviz_pe, 'nota', c.nota, 'stare', c.stare, 'motiv', c.motiv, 'avans', c.avans,
        -- telefonul îl vede biroul, cine a pus comanda și magazinul; producția nu
        'telefon', case when birou or c.created_by = auth.uid() or (c.space_id is not null and public.can_see_space(c.space_id) and cardinality(ale_mele) = 0) then c.telefon else '' end,
        'autor', public.nume_om(c.created_by), 'a_mea', c.created_by = auth.uid(), 'pot_schimba', (case when c.fel = 'b2b' and public.cmd_paine() then not exists (select 1 from public.cmd_linii x where x.comanda_id = c.id and x.sectie <> 'brutarie') else c.created_by = auth.uid() or birou end) and c.stare = 'trimisa',
        'created_at', c.created_at, 'updated_at', c.updated_at,
        'linii', coalesce((select jsonb_agg(jsonb_build_object('id', l.id, 'produs_id', l.produs_id, 'produs', l.produs_nume, 'sectie', l.sectie, 'cantitate', l.cantitate,
            'unitate', l.unitate, 'detalii', l.detalii, 'stare', l.stare, 'tarzie', l.tarzie, 'modificata', l.modificata, 'raspuns', l.raspuns,
            'raspuns_de', public.nume_om(l.raspuns_de), 'raspuns_la', l.raspuns_la, 'a_mea', l.sectie = any (ale_mele)) order by l.id)
          from public.cmd_linii l where l.comanda_id = c.id), '[]')) as j
      from public.cmd_comenzi c where c.zi = p_zi and public.cmd_vede(c)) x), '[]'));
end $function$;
revoke all on function public.cmd_zi(p_zi date) from public, anon, authenticated, service_role;
grant execute on function public.cmd_zi(p_zi date) to authenticated;

CREATE OR REPLACE FUNCTION public.cupa(p_luni date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; v_luni date := date_trunc('week', coalesce(p_luni, azi))::date; cur date := date_trunc('week', azi)::date;
  eu text := coalesce((select t.space_id from public.shifts t where t.user_id = auth.uid() and not t.fara_pontaj and t.day between azi - 14 and azi + 7 group by t.space_id order by count(*) desc limit 1), public.locatia_omului(auth.uid()));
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
        from public.profiles p where p.active and exists (select 1 from public.shifts t where t.user_id = p.user_id and t.space_id = eu and not t.fara_pontaj and t.day between v_luni and v_luni + 6)), '[]') end,
    'castigatori', coalesce((select jsonb_agg(jsonb_build_object('luni', c.luni, 'nume', s.name, 'scor', c.scor) order by c.luni desc)
        from public.cupa_saptamani c join public.spaces s on s.id = c.space_id where c.loc = 1 and c.luni >= cur - 56), '[]'));
end $function$;
revoke all on function public.cupa(p_luni date) from public, anon, authenticated, service_role;
grant execute on function public.cupa(p_luni date) to authenticated;

CREATE OR REPLACE FUNCTION public.cupa_scor(p_space text, p_de date, p_pana date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
        or exists (select 1 from public.shifts t where t.user_id = p.user_id and t.space_id = p_space and not t.fara_pontaj and t.day between azi - 28 and azi + 7))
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
end $function$;
revoke all on function public.cupa_scor(p_space text, p_de date, p_pana date) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.inchide_luna(p_luna date)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare l date := date_trunc('month', p_luna)::date; sf date; n int;
        nume_luna text[] := array['ianuarie','februarie','martie','aprilie','mai','iunie','iulie','august','septembrie','octombrie','noiembrie','decembrie'];
begin
  if not public.sees_all() then raise exception 'Luna o închide GM sau AE.'; end if;
  sf := (l + interval '1 month')::date - 1;
  if now() < ((sf + 1)::timestamp + interval '3 hours') at time zone 'Europe/Bucharest' then
    raise exception 'Luna se poate închide din % ora 03:00.', to_char(sf + 1, 'DD.MM.YYYY'); end if;
  if public.luna_inchisa(l) then raise exception 'Luna e deja închisă.'; end if;
  select count(*) into n from public.contestatii where status = 'deschisa' and zi between l and sf;
  if n > 0 then raise exception 'Mai sunt % contestații nedecise pentru luna asta. Decide-le întâi.', n; end if;
  insert into public.luni_inchise (luna, inchis_de) values (l, auth.uid());
  with ev as (select * from public.xp_evenimente(l, sf)),
       tot as (select user_id, coalesce(sum(puncte) filter (where puncte > 0), 0) as c,
                      coalesce(-sum(puncte) filter (where puncte < 0), 0) as p, coalesce(sum(puncte), 0) as net from ev group by user_id),
       srs as (select user_id, jsonb_object_agg(sursa, jsonb_build_object('plus', plus, 'minus', minus)) as j from (
                 select user_id, sursa, coalesce(sum(puncte) filter (where puncte > 0), 0) as plus,
                        coalesce(-sum(puncte) filter (where puncte < 0), 0) as minus from ev group by user_id, sursa) x group by user_id),
       prd as (select user_id, jsonb_agg(jsonb_build_object('zi', zi, 'puncte', puncte, 'detaliu', detaliu) order by la) as j
               from ev where puncte < 0 group by user_id)
  insert into public.puncte_luna (luna, user_id, nume, rol, locatie, castigat, pierdut, net, surse, pierderi, ture, ture_la_timp)
  select l, t.user_id, coalesce(pr.full_name, '—'), coalesce(pr.role_code, ''), public.locatia_omului(t.user_id),
         t.c, t.p, t.net, coalesce(s.j, '{}'), coalesce(d.j, '[]'),
         (select count(*) from public.shifts h where h.user_id = t.user_id and not h.fara_pontaj and h.day between l and sf),
         (select count(*) from public.shifts h where h.user_id = t.user_id and not h.fara_pontaj and h.day between l and sf
            and exists (select 1 from public.clockings k where k.shift_id = h.id and k.clock_in <= public.tura_start(h) + interval '5 minutes'))
  from tot t left join srs s on s.user_id = t.user_id left join prd d on d.user_id = t.user_id
  left join public.profiles pr on pr.user_id = t.user_id;
  get diagnostics n = row_count;
  insert into public.notifications (user_id, kind, title, body, url)
  select pl.user_id, 'luna', 'Luna ' || nume_luna[extract(month from l)::int] || ' s-a închis: ' || pl.net || ' XP',
         'Câștigate ' || pl.castigat || ', pierdute ' || pl.pierdut || '. Punctele lunii rămân înghețate.', '#/progres'
  from public.puncte_luna pl join public.profiles p on p.user_id = pl.user_id and p.active where pl.luna = l;
  return n;
end $function$;
revoke all on function public.inchide_luna(p_luna date) from public, anon, authenticated, service_role;
grant execute on function public.inchide_luna(p_luna date) to authenticated;

CREATE OR REPLACE FUNCTION public.joc_raport(p_luna date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; l date; sf date; li public.luni_inchise; oameni jsonb; r jsonb;
begin
  if not public.vede_echipa() then raise exception 'Raportul îl văd șefii.'; end if;
  l := date_trunc('month', coalesce(p_luna, azi))::date; sf := (l + interval '1 month')::date - 1;
  select * into li from public.luni_inchise where luna = l;
  if li.luna is not null then
    select coalesce(jsonb_agg(jsonb_build_object('user_id', pl.user_id, 'nume', pl.nume, 'rol', pl.rol, 'locatie', pl.locatie,
             'castigat', pl.castigat, 'pierdut', pl.pierdut, 'net', pl.net, 'surse', pl.surse, 'pierderi', pl.pierderi,
             'ture', pl.ture, 'ture_la_timp', pl.ture_la_timp, 'il_conduc', pl.user_id <> auth.uid(),
             'xp_total', (select coalesce(sum(puncte), 0) from public.xp_evenimente('2000-01-01', azi, pl.user_id))) order by pl.net desc, pl.nume), '[]')
    into oameni from public.puncte_luna pl
    where pl.luna = l and (pl.user_id = auth.uid() or public.conduce_omul(pl.user_id));
  else
    with cine as (select p.user_id, p.full_name, p.role_code from public.profiles p
                  where p.active and (p.user_id = auth.uid() or public.conduce_omul(p.user_id))),
         ev as (select * from public.xp_evenimente(l, least(sf, azi))),
         toate as (select user_id, sum(puncte) as xp from public.xp_evenimente('2000-01-01', azi) group by user_id)
    select coalesce(jsonb_agg(x.j order by (x.j ->> 'net')::int desc, x.j ->> 'nume'), '[]') into oameni from (
      select jsonb_build_object('user_id', c.user_id, 'nume', c.full_name, 'rol', c.role_code, 'locatie', public.locatia_omului(c.user_id),
        'castigat', (select coalesce(sum(puncte) filter (where puncte > 0), 0) from ev where ev.user_id = c.user_id),
        'pierdut', (select coalesce(-sum(puncte) filter (where puncte < 0), 0) from ev where ev.user_id = c.user_id),
        'net', (select coalesce(sum(puncte), 0) from ev where ev.user_id = c.user_id),
        'surse', (select coalesce(jsonb_object_agg(sursa, jsonb_build_object('plus', plus, 'minus', minus)), '{}') from (
                    select sursa, coalesce(sum(puncte) filter (where puncte > 0), 0) as plus, coalesce(-sum(puncte) filter (where puncte < 0), 0) as minus
                    from ev where ev.user_id = c.user_id group by sursa) s),
        'pierderi', (select coalesce(jsonb_agg(jsonb_build_object('zi', zi, 'puncte', puncte, 'detaliu', detaliu) order by la), '[]')
                     from ev where ev.user_id = c.user_id and puncte < 0),
        'xp_total', coalesce((select xp from toate t where t.user_id = c.user_id), 0),
        'ture', (select count(*) from public.shifts s where s.user_id = c.user_id and not s.fara_pontaj and s.day between l and least(sf, azi) and public.tura_start(s) < now() - interval '10 minutes'),
        'ture_la_timp', (select count(*) from public.shifts s where s.user_id = c.user_id and not s.fara_pontaj and s.day between l and least(sf, azi)
                          and exists (select 1 from public.clockings k where k.shift_id = s.id and k.clock_in <= public.tura_start(s) + interval '5 minutes')),
        'il_conduc', c.user_id <> auth.uid()) as j
      from cine c) x;
  end if;
  select jsonb_build_object(
    'luna', l, 'inchisa', case when li.luna is null then null else
        jsonb_build_object('la', li.inchis_la, 'de', public.nume_om(li.inchis_de)) end,
    'pot_inchide', public.sees_all() and li.luna is null and now() >= ((sf + 1)::timestamp + interval '3 hours') at time zone 'Europe/Bucharest',
    'pot_redeschide', public.is_admin() and li.luna is not null,
    'oameni', oameni,
    'contestatii', (select coalesce(jsonb_agg(x order by x.created_at), '[]') from (
        select c.id, c.user_id, public.nume_om(c.user_id) as nume, c.cheie, c.zi, c.puncte, c.detaliu, c.motiv, c.created_at,
               not (c.cheie like 'feedback:%' and not public.is_admin() and exists (
                 select 1 from public.feedback f where f.id = split_part(c.cheie, ':', 2)::bigint
                   and f.from_user is not null and not public.conduce_omul(f.from_user))) as pot_decide
        from public.contestatii c where c.status = 'deschisa' and public.conduce_omul(c.user_id)) x),
    'luni', (select jsonb_agg(jsonb_build_object('luna', m::date, 'inchisa', public.luna_inchisa(m::date)) order by m desc)
             from (select date_trunc('month', azi)::date - (k || ' months')::interval as m from generate_series(0, 5) k) y))
  into r;
  return r;
end $function$;
revoke all on function public.joc_raport(p_luna date) from public, anon, authenticated, service_role;
grant execute on function public.joc_raport(p_luna date) to authenticated;

CREATE OR REPLACE FUNCTION public.orar_acum()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; ora time := (now() at time zone 'Europe/Bucharest')::time;
begin
  if not public.orar_sef() and not public.vede_echipa() then raise exception 'Vederea e pentru șefi.'; end if;
  return jsonb_build_object('azi', azi, 'acum', to_char(ora, 'HH24:MI'), 'locatii', coalesce((select jsonb_agg(l order by l ->> 'tip', (l ->> 'pos')::int) from (
    select jsonb_build_object('id', s.id, 'nume', public.nume_loc(s.id), 'tip', s.type, 'pos', s.position, 'fara_pontaj', public.ture_fara_pontaj(s.id, azi),
      'in_tura', coalesce((select jsonb_agg(jsonb_build_object('nume', p.full_name, 'rol', p.role_code, 'de_la', to_char(c.clock_in at time zone 'Europe/Bucharest', 'HH24:MI'),
            'program', (select to_char(t.starts, 'HH24:MI') || '–' || to_char(t.ends, 'HH24:MI') from public.shifts t where t.user_id = c.user_id and t.day = azi and t.space_id = s.id order by t.starts limit 1),
            'intarziere', (select greatest(0, round(extract(epoch from ((c.clock_in at time zone 'Europe/Bucharest')::time - t.starts)) / 60))::int from public.shifts t
                           where t.user_id = c.user_id and t.day = azi and t.space_id = s.id and not t.fara_pontaj order by t.starts limit 1)) order by c.clock_in)
          from public.clockings c join public.profiles p on p.user_id = c.user_id
          where c.space_id = s.id and c.clock_out is null and c.clock_in > now() - interval '18 hours'), '[]'),
      'lipsesc', coalesce((select jsonb_agg(jsonb_build_object('nume', p.full_name, 'rol', p.role_code, 'program', to_char(t.starts, 'HH24:MI') || '–' || to_char(t.ends, 'HH24:MI'),
            'minute', round(extract(epoch from (ora - t.starts)) / 60)::int) order by t.starts)
          from public.shifts t join public.profiles p on p.user_id = t.user_id
          where t.space_id = s.id and t.day = azi and not t.fara_pontaj and t.starts <= ora and t.ends > ora
            and not exists (select 1 from public.clockings c where c.user_id = t.user_id and (c.clock_in at time zone 'Europe/Bucharest')::date = azi)), '[]'),
      'plecati', coalesce((select jsonb_agg(jsonb_build_object('nume', p.full_name, 'rol', p.role_code, 'de_la', to_char(c.clock_in at time zone 'Europe/Bucharest', 'HH24:MI'),
            'pana', to_char(c.clock_out at time zone 'Europe/Bucharest', 'HH24:MI'), 'minute', round(extract(epoch from (c.clock_out - c.clock_in)) / 60)::int,
            'program', (select to_char(t.starts, 'HH24:MI') || '–' || to_char(t.ends, 'HH24:MI') from public.shifts t where t.user_id = c.user_id and t.day = azi and t.space_id = s.id order by t.starts limit 1)) order by c.clock_out)
          from public.clockings c join public.profiles p on p.user_id = c.user_id
          where c.space_id = s.id and c.clock_out is not null and (c.clock_in at time zone 'Europe/Bucharest')::date = azi), '[]'),
      'urmeaza', coalesce((select jsonb_agg(jsonb_build_object('nume', p.full_name, 'rol', p.role_code, 'program', to_char(t.starts, 'HH24:MI') || '–' || to_char(t.ends, 'HH24:MI')) order by t.starts)
          from public.shifts t join public.profiles p on p.user_id = t.user_id
          where t.space_id = s.id and t.day = azi and t.starts > ora
            and not exists (select 1 from public.clockings c where c.user_id = t.user_id and c.space_id = s.id and (c.clock_in at time zone 'Europe/Bucharest')::date = azi)), '[]')) as l
    from public.spaces s where s.type in ('magazin', 'productie') and (public.orar_sef() or public.can_see_space(s.id))) q), '[]'));
end $function$;
revoke all on function public.orar_acum() from public, anon, authenticated, service_role;
grant execute on function public.orar_acum() to authenticated;

CREATE OR REPLACE FUNCTION public.orar_saptamana(p_luni date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; luni date := date_trunc('week', coalesce(p_luni, azi))::date;
begin
  if not public.orar_sef() then raise exception 'Orarul general îl lucrează responsabilii de locație și șefii de producție.'; end if;
  return jsonb_build_object('luni', luni, 'azi', azi, 'acum', to_char(now() at time zone 'Europe/Bucharest', 'HH24:MI'),
    'locatii', (select jsonb_agg(jsonb_build_object('id', s.id, 'nume', public.nume_loc(s.id), 'tip', s.type) order by s.type, s.position) from public.spaces s where s.type in ('magazin', 'productie')),
    'oameni', coalesce((select jsonb_agg(jsonb_build_object('user_id', p.user_id, 'nume', p.full_name, 'rol', p.role_code, 'rol_nume', r.name,
        'acasa', coalesce((select ps.space_id from public.profile_spaces ps where ps.user_id = p.user_id order by ps.space_id limit 1),
                          (select t.space_id from public.shifts t where t.user_id = p.user_id and t.day >= luni - 28 group by t.space_id order by count(*) desc limit 1)))
        order by r.position, p.full_name)
      from public.profiles p join public.roles r on r.code = p.role_code where p.active and not r.is_admin and not r.sees_all
        and (exists (select 1 from public.role_space_access a join public.spaces s on s.id = a.space_id where a.role_code = p.role_code and s.type in ('magazin', 'productie'))
             or exists (select 1 from public.shifts t where t.user_id = p.user_id and t.day between luni and luni + 6))), '[]'),
    'ture', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'user_id', t.user_id, 'space_id', t.space_id, 'day', t.day, 'starts', to_char(t.starts, 'HH24:MI'), 'ends', to_char(t.ends, 'HH24:MI'),
        'opens', t.opens, 'closes', t.closes, 'note', t.note, 'fara_pontaj', t.fara_pontaj, 'de', public.nume_om(t.created_by)) order by t.day, t.starts)
      from public.shifts t where t.day between luni and luni + 6), '[]'),
    'pontaj', coalesce((select jsonb_agg(jsonb_build_object('user_id', c.user_id, 'space_id', c.space_id, 'day', (c.clock_in at time zone 'Europe/Bucharest')::date,
        'in', to_char(c.clock_in at time zone 'Europe/Bucharest', 'HH24:MI'), 'out', to_char(c.clock_out at time zone 'Europe/Bucharest', 'HH24:MI')) order by c.clock_in)
      from public.clockings c where (c.clock_in at time zone 'Europe/Bucharest')::date between luni and luni + 6), '[]'));
end $function$;
revoke all on function public.orar_saptamana(p_luni date) from public, anon, authenticated, service_role;
grant execute on function public.orar_saptamana(p_luni date) to authenticated;

CREATE OR REPLACE FUNCTION public.panou_sefi()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; acum timestamp := now() at time zone 'Europe/Bucharest';
  luni date := (date_trunc('week', (now() at time zone 'Europe/Bucharest')))::date;
begin
  if not public.vede_echipa() then raise exception 'Panoul e pentru șefi.'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
    'space_id', s.id, 'nume', s.name, 'fara_pontaj', public.ture_fara_pontaj(s.id, azi),
    -- cine e acum în tură
    'in_tura', coalesce((select jsonb_agg(jsonb_build_object('nume', p.full_name, 'rol', p.role_code, 'de_la', c.clock_in) order by c.clock_in)
       from public.clockings c join public.profiles p on p.user_id = c.user_id where c.space_id = s.id and c.clock_out is null), '[]'),
    -- programul de azi: cine a venit, cine întârzie
    'program', coalesce((select jsonb_agg(jsonb_build_object('nume', p.full_name, 'rol', p.role_code, 'de_la', to_char(h.starts, 'HH24:MI'), 'pana_la', to_char(h.ends, 'HH24:MI'),
          'deschide', h.opens, 'inchide', h.closes,
          'venit_la', (select min(c.clock_in) from public.clockings c where c.user_id = h.user_id and c.space_id = s.id and (c.clock_in at time zone 'Europe/Bucharest')::date = azi),
          'plecat', exists (select 1 from public.clockings c where c.user_id = h.user_id and c.space_id = s.id and (c.clock_in at time zone 'Europe/Bucharest')::date = azi and c.clock_out is not null)
            and not exists (select 1 from public.clockings c where c.user_id = h.user_id and c.space_id = s.id and c.clock_out is null),
          'lipseste', (azi + h.starts) + interval '10 minutes' < acum and not exists (select 1 from public.clockings c where c.user_id = h.user_id and c.space_id = s.id and (c.clock_in at time zone 'Europe/Bucharest')::date = azi))
        order by h.starts, p.full_name)
       from public.shifts h join public.profiles p on p.user_id = h.user_id where h.space_id = s.id and h.day = azi and not h.fara_pontaj), '[]'),
    'deschis_la', (select min(c.clock_in) from public.clockings c where c.space_id = s.id and (c.clock_in at time zone 'Europe/Bucharest')::date = azi),
    -- fișele zilei
    'fise', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'titlu', r.title, 'pasi', jsonb_array_length(r.steps),
          'facuti', (select count(*) from public.checklist_marks m where m.run_id = r.id and m.status = 'facut'),
          'nefacuti', (select count(*) from public.checklist_marks m where m.run_id = r.id and m.status = 'nefacut'),
          'gata_la', r.finished_at, 'termen', r.due_at, 'nota', r.note) order by r.started_at)
       from public.checklist_runs r where r.space_id = s.id and r.day = azi), '[]'),
    'semnalari', (select count(*) from public.semnalari x where x.space_id = s.id and x.status in ('deschisa', 'in_lucru')),
    'urgente', (select count(*) from public.semnalari x where x.space_id = s.id and x.status in ('deschisa', 'in_lucru') and x.urgent),
    -- nota vitrinei, dată de cine vinde
    'vitrina', (select jsonb_build_object('nota', round(avg(n.nota), 1), 'cate', count(*), 'observatii', coalesce(jsonb_agg(n.comentariu) filter (where n.comentariu <> ''), '[]'))
       from public.note_calitate n where n.space_id = s.id and n.zi = azi having count(*) > 0),
    'incasari', public.incasari_j(s.id, azi), 'incasari_ieri', public.incasari_j(s.id, azi - 1), 'incasari_sapt', public.incasari_j(s.id, azi - 7),
    'nota_zilei', (select jsonb_build_object('text', n.text, 'de', public.nume_om(n.scris_de), 'la', n.scris_la, 'zi', n.zi) from public.nota_zilei n
       where n.space_id = s.id and n.zi >= azi - 1 order by n.zi desc limit 1),
    -- feedbackul dat săptămâna asta de șefii locației
    'feedback', (select jsonb_build_object('aprecieri', count(*) filter (where f.fel = 'apreciere'), 'imbunatatiri', count(*) filter (where f.fel = 'imbunatatire'),
          'ultimul', (select jsonb_build_object('fel', f2.fel, 'text', f2.text, 'de', public.nume_om(f2.from_user), 'catre', (select full_name from public.profiles where user_id = f2.to_user), 'la', f2.created_at)
                      from public.feedback f2 where f2.created_at >= luni and public.vede_locatia(f2.to_user, s.id) and exists (select 1 from public.profile_spaces ps where ps.user_id = f2.to_user and ps.space_id = s.id)
                      order by f2.created_at desc limit 1))
       from public.feedback f where f.created_at >= luni and exists (select 1 from public.profile_spaces ps where ps.user_id = f.to_user and ps.space_id = s.id)),
    -- marfa de azi pentru magazin și comenzile de mâine
    'livrari', (select jsonb_build_object('toate', count(*), 'livrate', count(*) filter (where l.stare = 'livrat'), 'probleme', count(*) filter (where l.stare = 'problema'))
       from public.livrari l where l.zi = azi and l.space_id = s.id and l.stare <> 'anulata' and (l.stare <> 'de_facut' or jsonb_array_length(public.liv_continut(l)) > 0)),
    'stoc', coalesce((select jsonb_agg(jsonb_build_object('nume', p.nume, 'grupa', p.grupa, 'unitate', p.unitate, 'minim', p.minim, 'cantitate', z.cantitate, 'zi', z.zi) order by p.grupa, p.position, p.nume)
       from public.stoc_produse p left join lateral (select z1.cantitate, z1.zi from public.stoc_zi z1 where z1.produs_id = p.id order by z1.zi desc limit 1) z on true
       where p.space_id = s.id and p.activ), '[]')
  ) order by s.position) from public.spaces s where public.can_see_space(s.id)), '[]');
end $function$;
revoke all on function public.panou_sefi() from public, anon, authenticated, service_role;
grant execute on function public.panou_sefi() to authenticated;

CREATE OR REPLACE FUNCTION public.pl_bucatile_omului(u uuid)
 RETURNS SETOF text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select null::text where false
$function$;
revoke all on function public.pl_bucatile_omului(u uuid) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.pontaj_iesire(p_space text, p_token text)
 RETURNS clockings
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.clockings; neterminate text;
begin
  if not public.is_member() then raise exception 'Contul nu e activ.'; end if;
  if not exists (select 1 from public.space_qr where space_id = p_space and token = p_token) then
    raise exception 'Codul QR nu e valid pentru locația asta. Scanează codul de la intrare.';
  end if;
  update public.clockings set clock_out = now()
   where id = (select id from public.clockings where user_id = auth.uid() and space_id = p_space and clock_out is null
               order by clock_in desc limit 1)
  returning * into c;
  if not found then raise exception 'Nu ai tura deschisă la %.', public.nume_loc(p_space); end if;
  if exists (select 1 from public.shifts t where t.id = c.shift_id and t.fara_pontaj) then return c; end if;      -- la training pontajul e la alegere: fără mesaj la conducere
  -- fișele pornite azi la locație și neterminate
  select string_agg(title, ', ') into neterminate from public.checklist_runs
   where space_id = p_space and day = (c.clock_in at time zone 'Europe/Bucharest')::date and finished_at is null;
  perform public.notifica_sefii(auth.uid(), p_space, 'clock_out',
    public.nume_loc(p_space) || ': ' || public.nume_om(auth.uid()) || ' a încheiat tura',
    'Clock-out la ' || public.ora(c.clock_out) || ' · ' ||
      to_char(c.clock_out - c.clock_in, 'HH24"h"MI') || ' în tură' || coalesce(' · neterminate: ' || neterminate, ''),
    '#/echipa');
  return c;
end $function$;
revoke all on function public.pontaj_iesire(p_space text, p_token text) from public, anon, authenticated, service_role;
grant execute on function public.pontaj_iesire(p_space text, p_token text) to authenticated;

CREATE OR REPLACE FUNCTION public.pontaj_intrare(p_space text, p_token text)
 RETURNS clockings
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.clockings; t public.shifts; deschis public.clockings;
begin
  if not public.is_member() then raise exception 'Contul nu e activ.'; end if;
  if not exists (select 1 from public.space_qr where space_id = p_space and token = p_token) then
    raise exception 'Codul QR nu e valid pentru locația asta. Scanează codul de la intrare.';
  end if;
  select * into deschis from public.clockings where user_id = auth.uid() and clock_out is null order by clock_in desc limit 1;
  if found then
    if deschis.space_id = p_space then return deschis; end if;
    raise exception 'Ai tura deschisă la %. Fă întâi clock-out acolo.', public.nume_loc(deschis.space_id);
  end if;
  -- tura din program cea mai apropiată de acum (azi sau o tură de noapte începută ieri)
  select * into t from public.shifts s
   where s.user_id = auth.uid() and s.space_id = p_space and s.day between current_date - 1 and current_date + 1
     and now() between public.tura_start(s) - interval '3 hours' and public.tura_sfarsit(s)
   order by abs(extract(epoch from now() - public.tura_start(s))) limit 1;
  insert into public.clockings (user_id, space_id, shift_id) values (auth.uid(), p_space, t.id) returning * into c;
  if t.fara_pontaj then return c; end if;      -- la training pontajul e la alegere: fără mesaj la conducere
  perform public.notifica_sefii(auth.uid(), p_space, 'clock_in',
    public.nume_loc(p_space) || ': ' || public.nume_om(auth.uid()) || ' a început tura',
    'Clock-in la ' || public.ora(c.clock_in) || coalesce(' · programat(ă) la ' || to_char(t.starts, 'HH24:MI'), ' · fără tură în program')
      || case when t.id is not null and c.clock_in > public.tura_start(t) + interval '5 minutes'
              then ' · întârziere ' || ceil(extract(epoch from c.clock_in - public.tura_start(t)) / 60)::int || ' min' else '' end,
    '#/echipa');
  return c;
end $function$;
revoke all on function public.pontaj_intrare(p_space text, p_token text) from public, anon, authenticated, service_role;
grant execute on function public.pontaj_intrare(p_space text, p_token text) to authenticated;

CREATE OR REPLACE FUNCTION public.pontaj_raport(p_de date, p_pana date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare eu uuid := auth.uid(); tot boolean := public.sees_all(); rez jsonb;
begin
  if not public.is_member() then raise exception 'Nu ai acces.'; end if;
  if p_pana < p_de or p_pana - p_de > 62 then raise exception 'Interval greșit (cel mult două luni).'; end if;
  with ture as (
    select s.id, s.user_id, s.space_id, s.day, s.starts, s.ends, s.fara_pontaj, public.tura_start(s) as st, public.tura_sfarsit(s) as sf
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
    from ture t left join leg l on l.tura = t.id group by t.id, t.user_id, t.space_id, t.day, t.starts, t.ends, t.fara_pontaj, t.st, t.sf
  ), randuri as (
    select user_id, space_id, day as zi, to_char(starts, 'HH24:MI') as prog_de, to_char(ends, 'HH24:MI') as prog_pana, intrare, iesire, ore,
      extract(epoch from sf - st) / 3600.0 as ore_prog,
      case when intrare is not null and not fara_pontaj then greatest(0, round(extract(epoch from intrare - st) / 60.0)) end as intarziere,
      case when iesire is not null and not fara_pontaj then greatest(0, round(extract(epoch from sf - iesire) / 60.0)) end as devreme,
      case when n = 0 then case when fara_pontaj and st <= now() then 'nu_se_ponteaza' when sf < now() then 'fara_pontaj' when st <= now() then 'neinceputa' else 'urmeaza' end
           when iesire is null then case when now() > sf + interval '3 hours' then 'fara_iesire' else 'in_tura' end
           else 'ok' end as stare, fara_pontaj
    from pe_tura
    union all
    select l.user_id, l.space_id, l.zi, null, null, l.clock_in, l.clock_out, extract(epoch from coalesce(l.clock_out, l.clock_in) - l.clock_in) / 3600.0, null, null, null,
      case when l.clock_out is not null then 'fara_tura' when now() > l.clock_in + interval '16 hours' then 'fara_iesire' else 'in_tura' end, false
    from leg l where l.tura is null and l.zi between p_de and p_pana
  )
  select jsonb_build_object(
    'oameni', coalesce((select jsonb_agg(jsonb_build_object('id', p.user_id, 'nume', p.full_name, 'rol', p.role_code) order by p.full_name)
                        from public.profiles p where p.user_id in (select user_id from randuri)), '[]'::jsonb),
    'randuri', coalesce((select jsonb_agg(jsonb_build_object('u', r.user_id, 'zi', r.zi, 'loc', public.nume_loc(r.space_id), 'prog_de', r.prog_de, 'prog_pana', r.prog_pana,
        'intrare', to_char(r.intrare at time zone 'Europe/Bucharest', 'HH24:MI'), 'iesire', to_char(r.iesire at time zone 'Europe/Bucharest', 'HH24:MI'),
        'iesire_alta_zi', r.iesire is not null and (r.iesire at time zone 'Europe/Bucharest')::date <> (r.intrare at time zone 'Europe/Bucharest')::date,
        'intarziere', r.intarziere, 'devreme', r.devreme, 'ore', round(r.ore::numeric, 2), 'ore_prog', round(r.ore_prog::numeric, 2), 'stare', r.stare, 'fara_pontaj', r.fara_pontaj)
        order by r.zi desc, r.prog_de nulls last, r.intrare) from randuri r), '[]'::jsonb),
    'tot', tot) into rez;
  return rez;
end $function$;
revoke all on function public.pontaj_raport(p_de date, p_pana date) from public, anon, authenticated, service_role;
grant execute on function public.pontaj_raport(p_de date, p_pana date) to authenticated;

CREATE OR REPLACE FUNCTION public.scor_locatie(p_space text, p_de date, p_pana date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with ture as (
    select s.*, exists (select 1 from public.clockings c where c.shift_id = s.id
                        and c.clock_in <= public.tura_start(s) + interval '5 minutes') as la_timp
    from public.shifts s where s.space_id = p_space and not s.fara_pontaj and s.day between p_de and p_pana
      and public.tura_start(s) < now() - interval '10 minutes'
  ), fise as (
    select r.* from public.checklist_runs r where r.space_id = p_space and r.day between p_de and p_pana
      and r.due_at is not null and (r.finished_at is not null or r.due_at < now())
  ), pasi as (
    select m.status from public.checklist_marks m join public.checklist_runs r on r.id = m.run_id
    where r.space_id = p_space and r.day between p_de and p_pana
  ), semnalate as (
    select r.id as run_id, m.idx from public.checklist_marks m join public.checklist_runs r on r.id = m.run_id
    where r.space_id = p_space and r.day between p_de and p_pana and (m.status = 'nefacut' or m.note <> '')
    union all
    select r.id, null::int from public.checklist_runs r where r.space_id = p_space and r.day between p_de and p_pana and r.note <> ''
  ), semn as (
    select g.status from public.semnalari g where g.space_id = p_space and g.status <> 'respinsa'
      and (g.created_at at time zone 'Europe/Bucharest')::date between p_de and p_pana
  ), c as (
    select (select count(*) from ture) as ture, (select count(*) filter (where la_timp) from ture) as ture_la_timp,
           (select count(*) from fise) as fise, (select count(*) filter (where finished_at <= due_at) from fise) as fise_la_termen,
           (select count(*) from pasi) as pasi, (select count(*) filter (where status = 'facut') from pasi) as pasi_facuti,
           (select count(*) from semnalate) + (select count(*) from semn) as probleme,
           (select count(*) from semnalate s where exists (select 1 from public.probleme_rezolvate pr
              where pr.run_id = s.run_id and coalesce(pr.idx, -1) = coalesce(s.idx, -1)))
             + (select count(*) from semn where status = 'rezolvata') as rezolvate,
           (select coalesce(sum(puncte), 0) from public.xp_evenimente(p_de, p_pana) e where e.space_id = p_space) as xp
  )
  select jsonb_build_object(
    'ture', ture, 'ture_la_timp', ture_la_timp, 'fise', fise, 'fise_la_termen', fise_la_termen,
    'pasi', pasi, 'pasi_facuti', pasi_facuti, 'probleme', probleme, 'rezolvate', rezolvate, 'xp', xp,
    'scor', (select round(avg(v)) from unnest(array[
        case when ture > 0 then 100.0 * ture_la_timp / ture end,
        case when fise > 0 then 100.0 * fise_la_termen / fise end,
        case when pasi > 0 then 100.0 * pasi_facuti / pasi end,
        case when probleme > 0 then 100.0 * rezolvate / probleme end]) v))
  from c
$function$;
revoke all on function public.scor_locatie(p_space text, p_de date, p_pana date) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.serie_punctualitate(u uuid)
 RETURNS TABLE(curenta integer, maxima integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with t as (
    select s.id, row_number() over (order by public.tura_start(s)) as nr,
           exists (select 1 from public.clockings c where c.shift_id = s.id
                   and c.clock_in <= public.tura_start(s) + interval '5 minutes') as ok
    from public.shifts s where s.user_id = u and not s.fara_pontaj and public.tura_start(s) < now() - interval '10 minutes'
  ), g as (
    select ok, nr - row_number() over (partition by ok order by nr) as grup, nr from t
  ), serii as (
    select grup, count(*) as lung, max(nr) as ultima from g where ok group by grup
  )
  select coalesce((select lung from serii where ultima = (select max(nr) from t)), 0)::int,
         coalesce((select max(lung) from serii), 0)::int
$function$;
revoke all on function public.serie_punctualitate(u uuid) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.tablou_bord(p_space text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; ora time := (now() at time zone 'Europe/Bucharest')::time; L text[];
begin
  if not public.vede_echipa() then raise exception 'Tabloul cu cifre e pentru șefi.'; end if;
  select coalesce(array_agg(s.id order by s.type, s.position), '{}') into L from public.spaces s
   where s.type in ('magazin', 'productie') and (p_space is null or s.id = p_space) and public.can_see_space(s.id)
     and (p_space is not null or public.anunta_la(auth.uid(), s.id));
  return jsonb_build_object('azi', azi, 'acum', to_char(ora, 'HH24:MI'),
    'locatii', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'nume', public.nume_loc(s.id), 'tip', s.type, 'fara_pontaj', public.ture_fara_pontaj(s.id, azi),
        'incasari', case when s.type = 'magazin' then public.incasari_j(s.id, azi) end,
        'incasari_ieri', case when s.type = 'magazin' then public.incasari_j(s.id, azi - 1) end,
        'incasari_sapt', case when s.type = 'magazin' then public.incasari_j(s.id, azi - 7) end,
        'incasari_ieri_sapt', case when s.type = 'magazin' then public.incasari_j(s.id, azi - 8) end,
        'in_tura', coalesce((select jsonb_agg(p.full_name order by c.clock_in) from public.clockings c join public.profiles p on p.user_id = c.user_id
            where c.space_id = s.id and c.clock_out is null and c.clock_in > now() - interval '18 hours'), '[]'),
        'lipsesc', coalesce((select jsonb_agg(p.full_name || ' (' || to_char(t.starts, 'HH24:MI') || ')' order by t.starts) from public.shifts t join public.profiles p on p.user_id = t.user_id
            where t.space_id = s.id and t.day = azi and not t.fara_pontaj and t.starts <= ora and t.ends > ora
              and not exists (select 1 from public.clockings c where c.user_id = t.user_id and (c.clock_in at time zone 'Europe/Bucharest')::date = azi)), '[]'),
        'urmeaza', coalesce((select jsonb_agg(p.full_name || ' ' || to_char(t.starts, 'HH24:MI') order by t.starts) from public.shifts t join public.profiles p on p.user_id = t.user_id
            where t.space_id = s.id and t.day = azi and t.starts > ora), '[]'),
        'semnalari', (select jsonb_build_object('deschise', count(*), 'urgente', count(*) filter (where g.urgent)) from public.semnalari g
            where g.space_id = s.id and not g.privata and g.status in ('deschisa', 'in_lucru')),
        'comenzi', (select jsonb_build_object('de_confirmat', count(*) filter (where l.stare = 'noua'),
              'refuzate', count(*) filter (where l.stare = 'refuzata' and (l.raspuns_la at time zone 'Europe/Bucharest')::date = azi))
            from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id where c.space_id = s.id and c.stare = 'trimisa' and c.zi >= azi),
        'livrari', (select jsonb_build_object('toate', count(*), 'livrate', count(*) filter (where v.stare = 'livrat'), 'probleme', count(*) filter (where v.stare = 'problema'))
            from public.livrari v where v.space_id = s.id and v.zi = azi and v.stare <> 'anulata')) order by s.type, s.position)
      from public.spaces s where s.id = any (L)), '[]'),
    -- comenzile fără locație (B2B), doar când se văd toate locațiile
    'b2b_de_confirmat', case when p_space is null then (select count(*) from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id
        where c.space_id is null and c.stare = 'trimisa' and c.zi >= azi and l.stare = 'noua') end,
    'zile', (select jsonb_agg(jsonb_build_object('zi', z.zi, 'incasari', (select sum(i.incasari) from public.incasari_zi i where i.zi = z.zi and i.space_id = any (L)),
          'bonuri', (select sum(i.bonuri) from public.incasari_zi i where i.zi = z.zi and i.space_id = any (L)),
          'magazine', (select count(*) from public.incasari_zi i where i.zi = z.zi and i.space_id = any (L))) order by z.zi)
      from (select (azi - d)::date as zi from generate_series(0, 6) d) z));
end $function$;
revoke all on function public.tablou_bord(p_space text) from public, anon, authenticated, service_role;
grant execute on function public.tablou_bord(p_space text) to authenticated;

CREATE OR REPLACE FUNCTION public.verifica_ture()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s record; f record; acum timestamptz := now(); azi date := (now() at time zone 'Europe/Bucharest')::date;
begin
  for s in select t.*, public.tura_start(t) as st, public.tura_sfarsit(t) as sf from public.shifts t
            where t.day between azi - 1 and azi + 1 loop
    -- 1. cu 15 minute înainte de tură: memento să scaneze QR-ul la sosire
    if not s.fara_pontaj and acum between s.st - interval '20 minutes' and s.st and public.o_data('memento-start:' || s.id) then
      insert into public.notifications (user_id, kind, title, body, url, space_id) values (s.user_id, 'memento',
        case when s.opens then 'Deschizi ' else 'Tura ta la ' end || public.nume_loc(s.space_id) || ' începe la ' || to_char(s.starts, 'HH24:MI'),
        'Când ajungi, scanează codul QR de la intrare (clock-in)'
          || case when s.opens then ', apoi deschide fișa de deschidere și bifează pașii.' else '.' end, '#/tura', s.space_id);
    end if;
    -- 2. la 10 minute după începutul turei, fără clock-in: anunță șefii
    if not s.fara_pontaj and acum between s.st + interval '10 minutes' and s.sf
       and not exists (select 1 from public.clockings c where c.user_id = s.user_id and c.space_id = s.space_id
                       and c.clock_in > s.st - interval '3 hours')
       and public.o_data('fara-clock-in:' || s.id) then
      perform public.notifica_sefii(s.user_id, s.space_id, 'intarziere',
        public.nume_loc(s.space_id) || ': ' || public.nume_om(s.user_id) || ' nu a făcut clock-in',
        'Tura începea la ' || to_char(s.starts, 'HH24:MI') || case when s.opens then ' și deschide locația' else '' end || '.', '#/echipa');
    end if;
    -- 3. la sfârșitul turei: memento pentru clock-out (și pentru fișa de închidere, la cine închide)
    if acum between s.sf - interval '5 minutes' and s.sf + interval '15 minutes'
       and exists (select 1 from public.clockings c where c.user_id = s.user_id and c.space_id = s.space_id and c.clock_out is null)
       and public.o_data('memento-final:' || s.id) then
      insert into public.notifications (user_id, kind, title, body, url, space_id) values (s.user_id, 'memento',
        'Tura ta la ' || public.nume_loc(s.space_id) || ' se termină la ' || to_char(s.ends, 'HH24:MI'),
        case when s.closes then 'Termină fișa de închidere, apoi ' else '' end || 'scanează codul QR la plecare (clock-out).', '#/tura', s.space_id);
    end if;
  end loop;

  -- 4. fișele de deschidere / închidere neterminate la termen (doar la locațiile cu program și cu om programat să deschidă / închidă)
  for f in
    select h.space_id, k.tip, (azi + case when k.tip = 'deschidere' then h.opens else h.closes end) at time zone 'Europe/Bucharest'
             + case when k.tip = 'inchidere' then interval '60 minutes' else interval '0' end as termen
    from public.space_hours h cross join (values ('deschidere'), ('inchidere')) k (tip)
    where h.weekday = extract(isodow from azi)
  loop
    if acum between f.termen and f.termen + interval '3 hours'
       and exists (select 1 from public.shifts t where t.space_id = f.space_id and t.day = azi
                   and ((f.tip = 'deschidere' and t.opens) or (f.tip = 'inchidere' and t.closes)))
       and not exists (select 1 from public.checklist_runs r join public.procedure_docs d on d.id = r.doc_id
                       where r.space_id = f.space_id and r.day = azi and r.finished_at is not null
                         and d.procedure_code is null and d.role_code is null
                         and d.source_file ilike 'Procedura_' || f.tip || '%')
       and public.o_data('fisa-termen:' || f.tip || ':' || f.space_id || ':' || azi) then
      -- anunță șefii celor programați să deschidă / închidă (o singură dată pe șef)
      insert into public.notifications (user_id, kind, title, body, url, space_id)
      select distinct p.user_id, 'intarziere',
             public.nume_loc(f.space_id) || ': fișa de ' || case when f.tip = 'deschidere' then 'deschidere' else 'închidere' end || ' nu e gata',
             'Termenul era ' || public.ora(f.termen) || '.', '#/echipa', f.space_id
      from public.shifts t
      join public.profiles om on om.user_id = t.user_id
      join public.roles r on true
      join public.profiles p on p.active and p.role_code = r.code and (r.code in (select public.sefii(om.role_code)) or r.sees_all)
      where t.space_id = f.space_id and t.day = azi and ((f.tip = 'deschidere' and t.opens) or (f.tip = 'inchidere' and t.closes))
        and (r.is_admin or r.sees_all or public.vede_locatia(p.user_id, f.space_id));
    end if;
  end loop;
  delete from public.notificari_trimise where at < now() - interval '3 days';
end $function$;
revoke all on function public.verifica_ture() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.xp_evenimente(p_de date, p_pana date, p_user uuid DEFAULT NULL::uuid)
 RETURNS TABLE(user_id uuid, space_id text, zi date, sursa text, puncte integer, detaliu text, la timestamp with time zone, cheie text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with brut as (
    -- clock-in: doar primul scan al turei (sau primul din zi, fără tură în program)
    select c.user_id, c.space_id, (c.clock_in at time zone 'Europe/Bucharest')::date as zi, 'punctualitate'::text as sursa,
           case when s.id is null then 2
                when c.clock_in <= public.tura_start(s) + interval '5 minutes' then 10
                when c.clock_in <= public.tura_start(s) + interval '15 minutes' then 3 else -5 end as puncte,
           case when s.id is null then 'Clock-in fără tură în program'
                when c.clock_in <= public.tura_start(s) + interval '5 minutes' then 'Clock-in la timp'
                else 'Clock-in cu ' || ceil(extract(epoch from c.clock_in - public.tura_start(s)) / 60)::int || ' min întârziere'
                     || case when c.clock_in > public.tura_start(s) + interval '15 minutes' then ' (peste 15)' else '' end end as detaliu,
           c.clock_in as la, 'pontaj:' || c.id as cheie, null::text as grup
    from (select k.*, row_number() over (partition by k.user_id,
                   coalesce('t' || k.shift_id, 'z' || (k.clock_in at time zone 'Europe/Bucharest')::date::text) order by k.clock_in) as nr
          from public.clockings k where p_user is null or k.user_id = p_user) c
    left join public.shifts s on s.id = c.shift_id
    where c.nr = 1 and s.fara_pontaj is not true and (c.clock_in at time zone 'Europe/Bucharest')::date between p_de and p_pana
    union all
    -- pași făcuți
    select m.marked_by, r.space_id, r.day, 'fise', 2, 'Pas făcut · ' || r.title, m.at, 'pas:' || m.run_id || ':' || m.idx, null
    from public.checklist_marks m join public.checklist_runs r on r.id = m.run_id
    where m.status = 'facut' and m.marked_by is not null and r.day between p_de and p_pana and (p_user is null or m.marked_by = p_user)
    union all
    -- fișe terminate: +15 la termen (+5 după), +10 dacă niciun pas nu a rămas nefăcut
    select r.finished_by, r.space_id, r.day, 'fise',
           (case when r.due_at is null or r.finished_at <= r.due_at then 15 else 5 end)
           + (case when not exists (select 1 from public.checklist_marks m where m.run_id = r.id and m.status = 'nefacut') then 10 else 0 end),
           r.title || case when r.due_at is null or r.finished_at <= r.due_at then ' · gata la termen' else ' · gata după termen' end
             || case when not exists (select 1 from public.checklist_marks m where m.run_id = r.id and m.status = 'nefacut') then ', fără niciun pas nefăcut' else '' end,
           r.finished_at, 'fisa:' || r.id, null
    from public.checklist_runs r
    where r.finished_at is not null and r.finished_by is not null and r.day between p_de and p_pana and (p_user is null or r.finished_by = p_user)
    union all
    -- fișa de deschidere / închidere a locației, nefăcută până la 03:00 a doua zi: −10 celui programat să deschidă / să închidă
    select s.user_id, s.space_id, s.day, 'fise', -10,
           'Fișa de ' || case k.tip when 'deschidere' then 'deschidere' else 'închidere' end || ' nefăcută · ' || public.nume_loc(s.space_id),
           t.termen, 'fisa-lipsa:' || s.id || ':' || left(k.tip, 1), null
    from public.shifts s
    cross join (values ('deschidere'), ('inchidere')) k (tip)
    cross join lateral (select ((s.day + 1)::timestamp + interval '3 hours') at time zone 'Europe/Bucharest' as termen) t
    where ((k.tip = 'deschidere' and s.opens) or (k.tip = 'inchidere' and s.closes))
      and s.day between p_de and p_pana and (p_user is null or s.user_id = p_user) and now() > t.termen
      and exists (select 1 from public.procedure_docs d where d.space_id = s.space_id and d.procedure_code is null
                  and d.role_code is null and d.source_file ilike 'Procedura_' || k.tip || '%')
      and not exists (select 1 from public.checklist_runs r join public.procedure_docs d on d.id = r.doc_id
                      where r.space_id = s.space_id and r.day = s.day and r.finished_at <= t.termen
                        and d.procedure_code is null and d.role_code is null and d.source_file ilike 'Procedura_' || k.tip || '%')
    union all
    -- Academia: lecții
    select lp.user_id, public.locatia_omului(lp.user_id), (lp.done_at at time zone 'Europe/Bucharest')::date, 'academia', 5,
           'Lecție parcursă', lp.done_at, 'lectie:' || lp.lesson_id, null
    from public.lesson_progress lp
    where (lp.done_at at time zone 'Europe/Bucharest')::date between p_de and p_pana and (p_user is null or lp.user_id = p_user)
    union all
    -- Academia: primul test trecut la fiecare curs
    select q.user_id, public.locatia_omului(q.user_id), (q.created_at at time zone 'Europe/Bucharest')::date, 'academia', 30,
           'Test trecut · ' || c.title, q.created_at, 'test:' || q.course_id, null
    from (select distinct on (a.user_id, a.course_id) a.* from public.quiz_attempts a
          where a.passed and (p_user is null or a.user_id = p_user) order by a.user_id, a.course_id, a.created_at) q
    join public.courses c on c.id = q.course_id
    where (q.created_at at time zone 'Europe/Bucharest')::date between p_de and p_pana
    union all
    -- problemă din fișă, rezolvată de șef: +10 celui care a semnalat-o
    select coalesce(m.marked_by, r.note_by), r.space_id, (pr.resolved_at at time zone 'Europe/Bucharest')::date, 'probleme', 10,
           'Problema semnalată de tine a fost rezolvată · ' || r.title, pr.resolved_at, 'rezolvat:' || pr.id, 'semnalat'
    from public.probleme_rezolvate pr join public.checklist_runs r on r.id = pr.run_id
    left join public.checklist_marks m on m.run_id = pr.run_id and m.idx = pr.idx
    where coalesce(m.marked_by, r.note_by) is distinct from pr.resolved_by
      and (pr.resolved_at at time zone 'Europe/Bucharest')::date between p_de and p_pana
      and (p_user is null or coalesce(m.marked_by, r.note_by) = p_user)
    union all
    -- … și +5 celui care a rezolvat-o
    select pr.resolved_by, r.space_id, (pr.resolved_at at time zone 'Europe/Bucharest')::date, 'probleme', 5,
           'Ai rezolvat o problemă · ' || r.title, pr.resolved_at, 'rezolva:' || pr.id, 'rezolvat'
    from public.probleme_rezolvate pr join public.checklist_runs r on r.id = pr.run_id
    left join public.checklist_marks m on m.run_id = pr.run_id and m.idx = pr.idx
    where pr.resolved_by is distinct from coalesce(m.marked_by, r.note_by)
      and (pr.resolved_at at time zone 'Europe/Bucharest')::date between p_de and p_pana and (p_user is null or pr.resolved_by = p_user)
    union all
    -- semnalare rezolvată de șef: +10 celui care a trimis-o
    select g.user_id, g.space_id, (g.rezolvat_la at time zone 'Europe/Bucharest')::date, 'probleme', 10,
           'Semnalarea ta a fost rezolvată · ' || left(g.text, 60), g.rezolvat_la, 'semnalare:' || g.id, 'semnalat'
    from public.semnalari g
    where g.status = 'rezolvata' and g.rezolvat_la is not null and g.rezolvat_de is distinct from g.user_id
      and (g.rezolvat_la at time zone 'Europe/Bucharest')::date between p_de and p_pana and (p_user is null or g.user_id = p_user)
    union all
    -- … și +5 celui care a rezolvat-o
    select g.rezolvat_de, g.space_id, (g.rezolvat_la at time zone 'Europe/Bucharest')::date, 'probleme', 5,
           'Ai rezolvat o semnalare · ' || left(g.text, 60), g.rezolvat_la, 'semnalare-rez:' || g.id, 'rezolvat'
    from public.semnalari g
    where g.status = 'rezolvata' and g.rezolvat_la is not null and g.rezolvat_de is distinct from g.user_id
      and (g.rezolvat_la at time zone 'Europe/Bucharest')::date between p_de and p_pana and (p_user is null or g.rezolvat_de = p_user)
    union all
    -- feedback cu puncte, de la șefi
    select f.to_user, public.locatia_omului(f.to_user), (f.created_at at time zone 'Europe/Bucharest')::date, 'sefi', f.puncte,
           case f.fel when 'apreciere' then 'Apreciere de la ' else 'De îmbunătățit, de la ' end
             || coalesce(public.nume_om(f.from_user), 'conducere') || ': ' || left(f.text, 140), f.created_at, 'feedback:' || f.id, null
    from public.feedback f
    where f.puncte <> 0 and (f.created_at at time zone 'Europe/Bucharest')::date between p_de and p_pana and (p_user is null or f.to_user = p_user)
    union all
    -- anunț neconfirmat în 24 de ore
    select c.user_id, coalesce(a.space_id, public.locatia_omului(c.user_id)), ((a.created_at + interval '24 hours') at time zone 'Europe/Bucharest')::date,
           'anunturi', -2, 'Anunț neconfirmat în 24 de ore · ' || a.title, a.created_at + interval '24 hours', 'anunt:' || a.id, null
    from public.anunturi_citiri c join public.anunturi a on a.id = c.anunt_id
    where now() > a.created_at + interval '24 hours' and (c.read_at is null or c.read_at > a.created_at + interval '24 hours')
      and ((a.created_at + interval '24 hours') at time zone 'Europe/Bucharest')::date between p_de and p_pana and (p_user is null or c.user_id = p_user)
  ), numerotat as (
    select b.*, row_number() over (partition by b.user_id, b.zi, b.grup order by b.la, b.cheie) as nr from brut b where b.user_id is not null
  )
  select n.user_id, n.space_id, n.zi, n.sursa, n.puncte, n.detaliu, n.la, n.cheie from numerotat n
  where (n.grup is null or n.nr <= 3)        -- problemele rezolvate: primele 3 pe zi se punctează
    and not (n.puncte < 0 and exists (select 1 from public.contestatii c
                                      where c.user_id = n.user_id and c.cheie = n.cheie and c.status = 'admisa'))
$function$;
revoke all on function public.xp_evenimente(p_de date, p_pana date, p_user uuid) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.ziua_omului(u uuid, p_zi date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; acum time := (now() at time zone 'Europe/Bucharest')::time;
  t public.shifts; loc text; c record; L jsonb := '[]'; n int; m int; rl boolean;
begin
  select * into t from public.shifts s where s.user_id = u and s.day = p_zi order by s.fara_pontaj, s.starts limit 1;
  loc := coalesce(t.space_id, public.locatia_omului(u));
  if t.id is null then return jsonb_build_object('zi', p_zi, 'space_id', loc, 'tura', false, 'puncte', '[]'::jsonb, 'facute', 0, 'toate', 0); end if;
  if t.fara_pontaj then      -- numai training în ziua asta: nimic de închis, deci ziua nici nu crește, nici nu rupe seria
    return jsonb_build_object('zi', p_zi, 'space_id', loc, 'loc', public.nume_loc(loc), 'tura', true, 'program', to_char(t.starts, 'HH24:MI') || '–' || to_char(t.ends, 'HH24:MI'),
      'puncte', jsonb_build_array(jsonb_build_object('cheie', 'fara_pontaj', 'titlu', coalesce(nullif(t.note, ''), 'Tură fără pontaj'), 'url', '#/tura', 'facut', true, 'nota', 'nu se pontează')), 'facute', 0, 'toate', 0);
  end if;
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
end $function$;
revoke all on function public.ziua_omului(u uuid, p_zi date) from public, anon, authenticated, service_role;

reset search_path;
reset check_function_bodies;
