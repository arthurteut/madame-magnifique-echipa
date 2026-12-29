-- Lanțul producției și comenzile către producție
-- Reconstituită din structura bazei live (citire, 29 decembrie 2026). Conține doar structură, fără date.
-- ATENȚIE: pe baza live aceste obiecte există deja. Fișierul se rulează numai pe o bază nouă, după 0056.
do $garda$ begin
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    if exists (select 1 from supabase_migrations.schema_migrations where version = '20261224010304') then
      raise exception 'Structura din 0062_lantul_productiei există deja în această bază. Nu se rulează aici.';
    end if;
  end if;
end $garda$;
set check_function_bodies = off;
set search_path = public, extensions;

CREATE OR REPLACE FUNCTION public.cmd_client_loc()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.pregatit_la is not null and not exists (select 1 from public.spaces s where s.id = new.pregatit_la and s.type = 'magazin') then raise exception 'Comanda se pregătește într-un magazin.'; end if;
  return new;
end $function$;
revoke all on function public.cmd_client_loc() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmd_locul(p jsonb, c cmd_comenzi, p_client bigint, p_nume text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare ales text := nullif(p ->> 'pregatit_la', ''); v_client bigint := coalesce(p_client, (select k.id from public.cmd_clienti k where lower(trim(k.nume)) = lower(trim(p_nume)) limit 1));
begin
  if not exists (select 1 from jsonb_array_elements(p -> 'linii') l left join public.cmd_produse x on x.id = nullif(l ->> 'produs_id', '')::bigint where coalesce(x.sectie, l ->> 'sectie') = 'patiserie') then return null; end if;
  if ales is not null and not exists (select 1 from public.spaces s where s.id = ales and s.type = 'magazin') then raise exception 'Alege magazinul în care se pregătește comanda.'; end if;
  return coalesce(ales, case when c.client_id = v_client then c.pregatit_la end, (select k.pregatit_la from public.cmd_clienti k where k.id = v_client), c.pregatit_la);
end $function$;
revoke all on function public.cmd_locul(p jsonb, c cmd_comenzi, p_client bigint, p_nume text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmd_locul_afla(p_id bigint, p_vechi cmd_comenzi, p_atinse text[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare c public.cmd_comenzi; nou boolean := p_vechi.id is null; acum uuid[] := '{}'; ce text; loc text; ridicare text; liv public.livrari;
begin
  select * into c from public.cmd_comenzi where id = p_id;
  if c.pregatit_la is null and p_vechi.pregatit_la is null then return; end if;
  loc := (select s.name from public.spaces s where s.id = c.pregatit_la);
  if c.pregatit_la is not null then
    acum := array(select public.cmd_oamenii_locului(c.pregatit_la, c.zi));
    if nou or 'patiserie' = any (p_atinse) or (c.pregatit_la, c.zi, c.ora, c.nota, c.client_nume) is distinct from (p_vechi.pregatit_la, p_vechi.zi, p_vechi.ora, p_vechi.nota, p_vechi.client_nume) then
      select string_agg(trim_scale(l.cantitate) || case when l.unitate = 'buc' then '' else ' ' || l.unitate end || ' ' || l.produs_nume || case when l.detalii <> '' then ' (' || l.detalii || ')' else '' end, ', ' order by l.id) into ce
        from public.cmd_linii l where l.comanda_id = p_id and l.sectie = 'patiserie';
      insert into public.notifications (user_id, kind, title, body, url)
      select u, 'comanda', case when nou or p_vechi.pregatit_la is distinct from c.pregatit_la then 'Comandă nouă' else 'Comandă schimbată' end || ' · ' || public.cmd_zi_text(c.zi),
        left(concat_ws(' · ', c.client_nume, loc, nullif(c.ora, '')) || ': ' || ce || case when c.nota <> '' then '. ' || c.nota else '' end, 500), '#/comenzi?zi=' || c.zi || '&c=' || p_id
      from unnest(acum) u where u is distinct from auth.uid();
    end if;
  end if;
  -- cine o avea de făcut și nu o mai are
  if p_vechi.pregatit_la is not null and (c.pregatit_la, c.zi) is distinct from (p_vechi.pregatit_la, p_vechi.zi) then
    insert into public.notifications (user_id, kind, title, body, url)
    select u, 'comanda', 'Nu mai e la voi · ' || public.cmd_zi_text(p_vechi.zi), p_vechi.client_nume || ': ' || case when c.pregatit_la is null then 'nu mai are patiserie'
      else 'se pregătește la ' || loc || case when c.zi <> p_vechi.zi then ', ' || public.cmd_zi_text(c.zi) else '' end end, '#/comenzi?zi=' || p_vechi.zi
    from public.cmd_oamenii_locului(p_vechi.pregatit_la, p_vechi.zi) u where u <> all (acum) and u is distinct from auth.uid();
  end if;
  -- șoferul: dacă în comandă mai e și altceva decât patiserie, se spune că numai patiseria se ridică de aici
  ridicare := coalesce(loc || case when exists (select 1 from public.cmd_linii l where l.comanda_id = p_id and l.sectie <> 'patiserie') then ' (patiseria)' else '' end, '');
  select * into liv from public.livrari v where v.comanda_id = p_id and v.stare in ('de_facut', 'pe_drum', 'problema') for update;
  if liv.id is not null and liv.de_unde <> ridicare then
    update public.livrari set de_unde = ridicare where id = liv.id;
    if liv.sofer is not null and liv.sofer is distinct from auth.uid() then
      insert into public.notifications (user_id, kind, title, body, url) values (liv.sofer, 'livrare', 'Alt loc de ridicare · ' || public.cmd_zi_text(c.zi), c.client_nume || ': ' || coalesce('din ' || nullif(ridicare, ''), 'fără patiserie'), '#/livrari?zi=' || c.zi || '&l=' || liv.id);
    end if;
  end if;
end $function$;
revoke all on function public.cmd_locul_afla(p_id bigint, p_vechi cmd_comenzi, p_atinse text[]) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmd_oamenii_locului(p_loc text, p_zi date)
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with toti as (select p.user_id from public.profiles p where p.active and 'PP + B' in (select public.rolurile_omului(p.user_id))),
  a as (select t.user_id from toti t where public.vede_locatia(t.user_id, p_loc)),
  azi as (select a.user_id from toti a where exists (select 1 from public.shifts s where s.user_id = a.user_id and s.space_id = p_loc and s.day = p_zi and not s.fara_pontaj)),
  recent as (select a.user_id from a where p_loc = (select s.space_id from public.shifts s where s.user_id = a.user_id and s.day between p_zi - 30 and p_zi - 1 and not s.fara_pontaj order by s.day desc, s.starts desc limit 1))
  select p.user_id from public.profiles p where p_loc is not null and p.active and 'RL' in (select public.rolurile_omului(p.user_id)) and public.vede_locatia(p.user_id, p_loc)
  union select user_id from azi
  union select user_id from recent where not exists (select 1 from azi)
  union select user_id from a where not exists (select 1 from azi) and not exists (select 1 from recent)
$function$;
revoke all on function public.cmd_oamenii_locului(p_loc text, p_zi date) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmd_paine()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce((select paine_direct from public.cmd_setari where id = 1), false) and not public.cmd_birou() and 'brutarie' = any (public.cmd_sectiile_mele())
    and exists (select 1 from public.cmd_sectii s where s.cod = 'brutarie' and public.my_role() = any (s.roluri))
$function$;
revoke all on function public.cmd_paine() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmd_paine_anunta(p_comanda bigint, p_ce text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  insert into public.notifications (user_id, kind, title, body, url)
  select o.user_id, 'important', 'Pâine, ' || p_ce || ' · ' || public.cmd_zi_text(c.zi),
    left(c.client_nume || ': ' || coalesce((select string_agg(l.produs_nume || ' ' || replace(trim_scale(l.cantitate)::text, '.', ',') || ' ' || l.unitate, ', ' order by l.id) from public.cmd_linii l where l.comanda_id = c.id), ''), 400), '#/comenzi?zi=' || c.zi || '&c=' || c.id
  from public.cmd_comenzi c, public.cmd_setari s, public.profiles o
  where c.id = p_comanda and s.id = 1 and o.active and o.role_code = s.paine_afla and o.user_id is distinct from auth.uid()
    and not exists (select 1 from public.notifications n where n.user_id = o.user_id and n.created_at = now() and n.url like '#/comenzi?zi=' || c.zi || '%')
$function$;
revoke all on function public.cmd_paine_anunta(p_comanda bigint, p_ce text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmd_paine_verifica(p_comanda bigint, p jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare alta text;
begin
  select string_agg(distinct x.nume, ', ') into alta from (
    select l.produs_nume as nume, l.sectie from public.cmd_linii l where l.comanda_id = p_comanda
    union all select coalesce(c.nume, j ->> 'produs_nume'), coalesce(c.sectie, j ->> 'sectie') from jsonb_array_elements(coalesce(p -> 'linii', '[]')) j left join public.cmd_produse c on c.id = nullif(j ->> 'produs_id', '')::bigint) x
    where x.sectie <> 'brutarie';
  if alta is not null then raise exception 'Nu e la brutărie: %. De acestea se ocupă %.', left(alta, 200),
    coalesce((select string_agg(o.full_name, ', ' order by o.full_name) from public.profiles o, public.cmd_setari s where s.id = 1 and o.active and o.role_code = s.paine_afla), 'biroul'); end if;
  if p is not null and not exists (select 1 from public.cmd_clienti k where k.id = nullif(p ->> 'client_id', '')::bigint and (k.activ or k.id = (select c.client_id from public.cmd_comenzi c where c.id = p_comanda))) then
    raise exception 'Alege clientul din listă.'; end if;
end $function$;
revoke all on function public.cmd_paine_verifica(p_comanda bigint, p jsonb) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmd_vede_id(p_id bigint)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.cmd_comenzi c where c.id = p_id and public.cmd_vede(c))
$function$;
revoke all on function public.cmd_vede_id(p_id bigint) from public, anon, authenticated, service_role;
grant execute on function public.cmd_vede_id(p_id bigint) to authenticated;

CREATE OR REPLACE FUNCTION public.prod_afla(p_ce text, p_zi date, p_vazut jsonb)
 RETURNS uuid[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare fel text := split_part(p_ce, '|', 1); semi text[];
begin
  if fel = 'urgent' then
    select array_agg(split_part(v ->> 'k', '|', 1)) into semi from jsonb_array_elements(case when jsonb_typeof(p_vazut) = 'array' then p_vazut else '[]' end) v;
    return array(select public.prod_oamenii(array['magazin'], public.prod_magazine_cu(semi, p_zi)));
  elsif p_ce like 'lipsa|crema|%' then
    return array(select public.prod_oamenii(array['artizan', 'magazin'], public.prod_magazine_cu(array[split_part(p_ce, '|', 3)], coalesce(nullif(split_part(p_ce, '|', 4), '')::date, p_zi))));
  elsif fel = 'furnizor' then return array(select public.prod_oamenii(array['artizan']));
  elsif fel = 'magazin' then return array(select public.prod_oamenii(array['artizan', 'gestiune']));
  end if;
  return '{}';
end $function$;
revoke all on function public.prod_afla(p_ce text, p_zi date, p_vazut jsonb) from public, anon, authenticated, service_role;
grant execute on function public.prod_afla(p_ce text, p_zi date, p_vazut jsonb) to service_role;

CREATE OR REPLACE FUNCTION public.prod_agenti()
 RETURNS SETOF uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if to_regclass('public.cmag_oameni') is null then return query select p.user_id from public.profiles p join public.roles r on r.code = p.role_code where p.active and r.is_admin;
  else return query execute 'select o.user_id from public.cmag_oameni o join public.profiles p on p.user_id = o.user_id where p.active and o.rol = ''agent'''; end if;
end $function$;
revoke all on function public.prod_agenti() from public, anon, authenticated, service_role;
grant execute on function public.prod_agenti() to service_role;

CREATE OR REPLACE FUNCTION public.prod_anunta(p_oameni uuid[], p_titlu text, p_text text, p_space text DEFAULT NULL::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare n int;
begin
  if (select mod from public.prod_setari) is distinct from 'pornit' then return 0; end if;
  insert into public.notifications (user_id, kind, title, body, url, space_id)
  select distinct u, 'productie', p_titlu, left(p_text, 400), '#/acum', p_space from unnest(p_oameni) u where u is distinct from auth.uid();
  get diagnostics n = row_count; return n;
end $function$;
revoke all on function public.prod_anunta(p_oameni uuid[], p_titlu text, p_text text, p_space text) from public, anon, authenticated, service_role;
grant execute on function public.prod_anunta(p_oameni uuid[], p_titlu text, p_text text, p_space text) to service_role;

CREATE OR REPLACE FUNCTION public.prod_aproba(p_zi date, p_vazut jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if (select mod from public.prod_setari) is distinct from 'pornit' or p_zi is null or jsonb_typeof(p_vazut) is distinct from 'array' then return; end if;
  if not public.sees_all() then raise exception 'Deciziile sunt pentru conducere.' using errcode = '42501'; end if;
  -- aprobarea comenzii nu se pierde dacă partea producției are o eroare
  begin insert into public.prod_gata (ce, zi, vazut, de) values ('aproba', p_zi, p_vazut, auth.uid());
  exception when others then perform public.prod_eroare('aprobare', sqlerrm || ' (' || sqlstate || ')'); end;
end $function$;
revoke all on function public.prod_aproba(p_zi date, p_vazut jsonb) from public, anon, authenticated, service_role;
grant execute on function public.prod_aproba(p_zi date, p_vazut jsonb) to service_role;

CREATE OR REPLACE FUNCTION public.prod_azi()
 RETURNS date
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$ select (now() at time zone 'Europe/Bucharest')::date $function$;
revoke all on function public.prod_azi() from public, anon, authenticated, service_role;
grant execute on function public.prod_azi() to service_role;

CREATE OR REPLACE FUNCTION public.prod_comanda_schimbata()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.prod_setari; azi date; z date[]; r record; loc text;
begin
  select * into s from public.prod_setari; if s.mod is distinct from 'pornit' then return null; end if; azi := public.prod_azi();
  if tg_table_name = 'cmd_comenzi' then
    if new.zi = old.zi and new.stare = old.stare then return null; end if;
    if not exists (select 1 from public.cmd_linii l where l.comanda_id = new.id and l.sectie = any (s.sectii)) then return null; end if;
    z := array[old.zi, new.zi];
  else
    if tg_op = 'UPDATE' and (new.produs_nume, new.cantitate, new.unitate, new.detalii, new.sectie, new.stare = 'refuzata') is not distinct from (old.produs_nume, old.cantitate, old.unitate, old.detalii, old.sectie, old.stare = 'refuzata') then return null; end if;
    if not coalesce((case when tg_op <> 'DELETE' then new.sectie = any (s.sectii) end), false) and not coalesce((case when tg_op <> 'INSERT' then old.sectie = any (s.sectii) end), false) then return null; end if;
    select array[c.zi], case when c.fel = 'magazin' then c.space_id end into z, loc from public.cmd_comenzi c where c.id = case when tg_op = 'DELETE' then old.comanda_id else new.comanda_id end;
  end if;
  for r in select distinct on (g.ce) g.ce, g.zi from public.prod_gata g where g.ce in ('furnizor', 'magazin') and g.anulat_la is null and g.zi >= azi - 6 order by g.ce, g.id desc loop
    continue when not exists (select 1 from unnest(z) d where d between greatest(azi, r.zi + s.sosire) and r.zi + 14);
    continue when exists (select 1 from public.notificari_trimise where cheie = 'prod-lista|' || r.ce || '|' || azi);
    -- comanda fixă care pleacă așa cum era deja socotită nu e o schimbare; încă o linie din același produs este (numai la cmd_linii: comanda întreagă nu are produs)
    if tg_op = 'INSERT' then if loc is not null and exists (select 1 from jsonb_array_elements(public.prod_fixe(z[1], z[1])) f, jsonb_array_elements(f -> 'linii') i
      where f ->> 'space_id' = loc and (i ->> 'produs_id' = new.produs_id::text or i ->> 'produs' = new.produs_nume) and (i ->> 'cantitate')::numeric = new.cantitate)
      and not exists (select 1 from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id where l.id <> new.id and c.fel = 'magazin' and c.space_id = loc and c.zi = z[1] and c.stare <> 'anulata' and l.stare <> 'refuzata' and (l.produs_id = new.produs_id or l.produs_nume = new.produs_nume)) then return null; end if; end if;
    if public.o_data('prod-lista|' || r.ce || '|' || azi) then
      perform public.prod_anunta(array(select public.prod_oamenii(array[case r.ce when 'furnizor' then 'gestiune' else 'sofer' end])), 'Comenzi schimbate după listă', 'Deschide lista: vezi dacă mai e ceva de luat.');
    end if;
  end loop;
  return null;
exception when others then
  perform public.prod_eroare('comandă schimbată', sqlerrm || ' (' || sqlstate || ')'); return null;
end $function$;
revoke all on function public.prod_comanda_schimbata() from public, anon, authenticated, service_role;
grant execute on function public.prod_comanda_schimbata() to service_role;

CREATE OR REPLACE FUNCTION public.prod_comenzi(p_de date, p_pana date, p_nume boolean, p_umbra boolean, p_space text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with s as (select sectii from public.prod_setari), c as (
    select k.*, 'Client ' || dense_rank() over (order by k.fel, lower(btrim(k.client_nume)), case when btrim(k.client_nume) = '' then k.id end) as ascuns
    from public.cmd_comenzi k where k.zi between p_de and p_pana and exists (select 1 from public.cmd_linii l, s where l.comanda_id = k.id and l.sectie = any (s.sectii))),
  u as (select -k.id as id, k.fel, k.zi, k.space_id, k.nume, (select coalesce(jsonb_agg(jsonb_build_object('produs_id', coalesce(p.produs_id::text, 'p:' || p.cod), 'produs', coalesce(p.nume, x ->> 'produs'), 'sectie', (select sectii[1] from s),
        'cantitate', x -> 'cantitate', 'unitate', coalesce(x ->> 'unitate', 'buc'), 'detalii', coalesce(x ->> 'detalii', ''), 'stare', 'confirmata')), '[]') from jsonb_array_elements(k.linii) x left join public.prod_produse p on p.cod = x ->> 'produs') as linii
    from public.prod_comenzi_umbra k where p_umbra and k.zi between p_de and p_pana)
  select coalesce(jsonb_agg(t.j order by t.zi, t.id), '[]') from (
    select c.zi, c.id, jsonb_build_object('id', c.id, 'fel', case when c.fel = 'client' then 'b2b' else c.fel end, 'zi', c.zi, 'stare', c.stare, 'space_id', c.space_id, 'oprita', false,
      'client_nume', case when c.fel in ('magazin', 'intern') then '' when btrim(c.client_nume) = '' then '' when p_nume then c.client_nume else c.ascuns end,
      'linii', (select jsonb_agg(jsonb_build_object('produs_id', l.produs_id, 'produs', l.produs_nume, 'sectie', l.sectie, 'cantitate', l.cantitate, 'unitate', l.unitate, 'stare', l.stare,
          'detalii', case when p_nume or c.fel = 'magazin' and c.space_id = p_space then l.detalii else public.prod_varianta(l.detalii, l.produs_id, l.produs_nume) end) order by l.id) from public.cmd_linii l, s where l.comanda_id = c.id and l.sectie = any (s.sectii))) as j from c
    union all select u.zi, u.id, jsonb_build_object('id', u.id, 'fel', u.fel, 'zi', u.zi, 'stare', 'trimisa', 'space_id', u.space_id, 'oprita', false, 'client_nume', u.nume, 'linii', u.linii) from u) t
$function$;
revoke all on function public.prod_comenzi(p_de date, p_pana date, p_nume boolean, p_umbra boolean, p_space text) from public, anon, authenticated, service_role;
grant execute on function public.prod_comenzi(p_de date, p_pana date, p_nume boolean, p_umbra boolean, p_space text) to service_role;

CREATE OR REPLACE FUNCTION public.prod_de_linie(p_ce text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$ select coalesce(p_ce ~ '^lipsa\|(produs|unitate|varianta|client|cantitate)\|', false) $function$;
revoke all on function public.prod_de_linie(p_ce text) from public, anon, authenticated, service_role;
grant execute on function public.prod_de_linie(p_ce text) to service_role;

CREATE OR REPLACE FUNCTION public.prod_decizie()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare azi date := public.prod_azi(); g jsonb; i jsonb := public.prod_intrare('aproba');
begin
  if (select mod from public.prod_setari) is distinct from 'pornit' then return null; end if;
  g := public.prod_gata_acum(null);
  return jsonb_build_object('azi', azi, 'zi', azi + 1, 'intrare', i, 'vazut', case when g -> 'aproba' ->> 'zi' = (azi + 1)::text then g -> 'aproba' -> 'vazut' end, 'gata', public.prod_gata_linii(g, i));
end $function$;
revoke all on function public.prod_decizie() from public, anon, authenticated, service_role;
grant execute on function public.prod_decizie() to service_role;

CREATE OR REPLACE FUNCTION public.prod_din_fixe(p_de date, p_pana date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare azi date := public.prod_azi(); oprite jsonb := '[]'; rest jsonb := '[]'; merge_din date;
begin
  if to_regclass('public.cmag_comenzi') is null or to_regclass('public.cmag_zile') is null or to_regclass('public.cmag_setari') is null then return '[]'; end if;
  execute $q$ select coalesce(jsonb_agg(jsonb_build_object('fel', 'magazin', 'zi', k.zi, 'stare', 'trimisa', 'space_id', k.space_id, 'client_nume', '', 'oprita', true, 'linii', '[]'::jsonb)), '[]') from public.cmag_comenzi k where k.oprita_la is not null and k.zi between $1 and $2 $q$ into oprite using p_de, p_pana;
  execute 'select greatest(prima_zi, $1 + 1) from public.cmag_setari where mod = ''pornit''' into merge_din using azi;
  if merge_din is not null and merge_din <= p_pana then
    execute $q$ select coalesce(jsonb_agg(jsonb_build_object('fel', 'magazin', 'zi', f.x ->> 'zi', 'stare', 'trimisa', 'space_id', f.x ->> 'space_id', 'client_nume', '', 'oprita', false, 'din_fixe', true, 'linii', l.linii)), '[]')
      from jsonb_array_elements(public.prod_fixe($1, $2)) f (x)
      cross join lateral (select jsonb_agg(i || jsonb_build_object('detalii', '', 'stare', 'noua') || case when m.n > 0 then jsonb_build_object('cantitate', (i ->> 'cantitate')::numeric - m.n, 'rest', true) else '{}' end) as linii from jsonb_array_elements(f.x -> 'linii') i
        cross join lateral (select coalesce(sum(n.cantitate), 0) as n from public.cmd_comenzi c join public.cmd_linii n on n.comanda_id = c.id where c.fel = 'magazin' and c.space_id = f.x ->> 'space_id' and c.zi::text = f.x ->> 'zi' and c.stare <> 'anulata' and n.stare <> 'refuzata'
          and case when n.produs_id is not null and i ->> 'produs_id' is not null then n.produs_id::text = i ->> 'produs_id' else n.produs_nume = i ->> 'produs' end) m
        where m.n = 0 or (i ->> 'cantitate')::numeric > m.n and exists (select 1 from public.cmag_linii s where s.zi::text = f.x ->> 'zi' and s.space_id = f.x ->> 'space_id' and s.schimbat is not null and s.produs_id::text is not distinct from i ->> 'produs_id' and s.produs_nume = i ->> 'produs')) l
      where l.linii is not null and exists (select 1 from public.cmd_comenzi c where c.fel = 'magazin' and c.space_id = f.x ->> 'space_id' and c.zi::text = f.x ->> 'zi' and c.stare <> 'anulata')
        and not exists (select 1 from public.cmag_zile z where z.zi::text = f.x ->> 'zi' and z.trimis_la is not null) $q$ into rest using merge_din, p_pana;
  end if;
  return oprite || rest;
end $function$;
revoke all on function public.prod_din_fixe(p_de date, p_pana date) from public, anon, authenticated, service_role;
grant execute on function public.prod_din_fixe(p_de date, p_pana date) to service_role;

CREATE OR REPLACE FUNCTION public.prod_eroare(p_unde text, p_ce text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare txt text := left(p_unde || ': ' || p_ce, 300); de_la timestamptz := date_trunc('day', now() at time zone 'Europe/Bucharest') at time zone 'Europe/Bucharest'; prima boolean := true; oameni uuid[];
begin
  begin
    if exists (select 1 from public.prod_istoric i where i.ce = 'eroare' and i.la >= de_la and i.motiv = txt) then return; end if;
    prima := not exists (select 1 from public.prod_istoric i where i.ce = 'eroare' and i.la >= de_la and i.motiv not like 'fără agent:%' and (i.motiv like 'citire:%') = (p_unde = 'citire'));
    insert into public.prod_istoric (de, ce, motiv) values (auth.uid(), 'eroare', txt);
  exception when others then raise warning 'prod_eroare: %', sqlerrm; end;
  raise warning 'Lanțul producției: %', txt;
  if not prima then return; end if;
  begin oameni := array(select public.prod_agenti()); exception when others then oameni := '{}'; end;
  insert into public.notifications (user_id, kind, title, body, url)
  select p.user_id, 'important', case when p_unde = 'citire' then 'Producția nu se poate calcula' else 'Producția nu a aflat de o schimbare' end, case when p_unde = 'citire' then 'Comenzile pleacă normal, dar fișele și listele de producție pot lipsi din aplicație. Eroarea e notată.' else 'Comanda e salvată și pleacă normal. Lista de cumpărături poate fi veche: verific-o cu producția. Eroarea e notată.' end, '#/comanda-agent'
  from public.profiles p join public.roles r on r.code = p.role_code where p.active and case when cardinality(oameni) > 0 then p.user_id = any (oameni) else r.is_admin end;
exception when others then raise warning 'prod_eroare: %', sqlerrm;
end $function$;
revoke all on function public.prod_eroare(p_unde text, p_ce text) from public, anon, authenticated, service_role;
grant execute on function public.prod_eroare(p_unde text, p_ce text) to service_role;

CREATE OR REPLACE FUNCTION public.prod_fixe(p_de date, p_pana date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r jsonb;
begin
  if to_regprocedure('public.vitrina_fixe(date,date)') is null then return '[]'; end if;
  execute 'select public.vitrina_fixe($1, $2)' into r using p_de, p_pana;
  -- Numai secțiile lanțului. O linie fără secție și fără pereche în catalog rămâne: se raportează, nu dispare.
  return (select coalesce(jsonb_agg(f.x || jsonb_build_object('linii', l.linii) order by f.o), '[]') from jsonb_array_elements(coalesce(r, '[]')) with ordinality f (x, o)
    cross join lateral (select jsonb_agg(i.x || jsonb_build_object('sectie', q.sectie) order by i.o) as linii from jsonb_array_elements(f.x -> 'linii') with ordinality i (x, o)
      cross join lateral (select coalesce((select c.sectie from public.cmd_produse c where c.id::text = i.x ->> 'produs_id'), i.x ->> 'sectie', (select c.sectie from public.cmd_produse c where i.x ->> 'produs_id' is null and c.nume = i.x ->> 'produs' limit 1)) as sectie) q
      where q.sectie is null or q.sectie = any ((select sectii from public.prod_setari)::text[])) l where l.linii is not null);
end $function$;
revoke all on function public.prod_fixe(p_de date, p_pana date) from public, anon, authenticated, service_role;
grant execute on function public.prod_fixe(p_de date, p_pana date) to service_role;

CREATE OR REPLACE FUNCTION public.prod_gata_acum(p_space text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_object_agg(x.ce, jsonb_build_object('zi', x.zi, 'vazut', x.vazut, 'de', coalesce((select full_name from public.profiles where user_id = x.de), ''), 'la', x.la)), '{}')
  from (select distinct on (g.ce) g.* from public.prod_gata g where g.anulat_la is null and g.zi >= public.prod_azi() - 15 and g.space_id is not distinct from case when g.ce = 'local' then p_space end order by g.ce, g.id desc) x
$function$;
revoke all on function public.prod_gata_acum(p_space text) from public, anon, authenticated, service_role;
grant execute on function public.prod_gata_acum(p_space text) to service_role;

CREATE OR REPLACE FUNCTION public.prod_gata_linii(p_gata jsonb, p_intrare jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare g jsonb := (select coalesce(jsonb_object_agg(e.key, e.value), '{}') from jsonb_each(p_gata) e where not public.prod_de_linie(e.key));
begin
  if (select mod from public.prod_setari) is distinct from 'pornit' then return g; end if;
  return g || (select coalesce(jsonb_object_agg('lipsa|' || n.k, jsonb_build_object('zi', public.prod_azi(), 'vazut', null, 'de', coalesce((select p.full_name from public.profiles p where p.user_id = d.de), ''), 'la', d.la)), '{}')
    from (select l.k, array_agg(l.cheie) as chei from public.prod_linii(p_intrare) l group by l.k having bool_and(l.inchisa)) n
    cross join lateral (select x.de, x.la from public.prod_gata x where x.anulat_la is null and x.neclare && n.chei order by x.id desc limit 1) d);
exception when others then raise warning 'prod_gata_linii: %', sqlerrm; return g;
end $function$;
revoke all on function public.prod_gata_linii(p_gata jsonb, p_intrare jsonb) from public, anon, authenticated, service_role;
grant execute on function public.prod_gata_linii(p_gata jsonb, p_intrare jsonb) to service_role;

CREATE OR REPLACE FUNCTION public.prod_inchis(p_space text, p_zi date)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v text; fix boolean := false;
begin
  if to_regclass('horeca.zile_program') is not null then
    select z.stare into v from horeca.locatii l join horeca.zile_program z on z.organization_id = l.organization_id and (z.locatie_id is null or z.locatie_id = l.id)
      where l.portal_space_id = p_space and z.zi = p_zi order by z.locatie_id nulls last limit 1;
    select coalesce(bool_or(extract(isodow from p_zi)::int = any (l.zile_inchise)), false) into fix from horeca.locatii l where l.portal_space_id = p_space;
  end if;
  return case when v = 'deschis' then false when v = 'inchis' then true
    when v = 'propus' then not exists (select 1 from public.shifts t where t.space_id = p_space and t.day = p_zi)
    else fix or not exists (select 1 from public.space_hours h where h.space_id = p_space and h.weekday = extract(isodow from p_zi)) end;
end $function$;
revoke all on function public.prod_inchis(p_space text, p_zi date) from public, anon, authenticated, service_role;
grant execute on function public.prod_inchis(p_space text, p_zi date) to service_role;

CREATE OR REPLACE FUNCTION public.prod_intrare(p_rol text, p_space text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.prod_setari; azi date := public.prod_azi(); dela date; pana date; tot boolean := p_rol in ('artizan', 'agent', 'aproba'); cumpara boolean := p_rol in ('gestiune', 'sofer') or p_rol in ('artizan', 'agent', 'aproba'); r jsonb;
begin
  select * into s from public.prod_setari; dela := azi - 8; pana := azi + 24;
  select jsonb_build_object(
    'sectii', to_jsonb(s.sectii),
    'setari', jsonb_build_object('pierdere', s.pierdere, 'sosire', s.sosire, 'de_confirmat', to_jsonb(s.de_confirmat), 'liste', to_jsonb(s.liste),
      'sarje', (select coalesce(jsonb_agg(jsonb_build_object('face', j.face, 'acopera', j.acopera) order by j.face), '[]') from public.prod_sarje j),
      'sarje_zile', (select coalesce(jsonb_agg(jsonb_build_object('face', j.face, 'zile', j.acopera, 'de_confirmat', j.de_confirmat) order by j.face), '[]') from public.prod_sarje_zile j where j.face between azi - 15 and pana)),
    'magazine', (select coalesce(jsonb_agg(jsonb_build_object('space_id', p.id, 'nume', p.name, 'inchis', (select coalesce(jsonb_agg(z::date order by z), '[]') from generate_series(dela, pana, interval '1 day') z where public.prod_inchis(p.id, z::date))) order by p.position, p.id), '[]') from public.spaces p where p.type = 'magazin'),
    'fixe', public.prod_fixe(dela, pana), 'netrimise', public.prod_netrimise(),
    'comenzi', public.prod_comenzi(dela, pana, p_rol in ('artizan', 'agent', 'aproba', 'birou'), s.mod = 'umbra', p_space) || public.prod_din_fixe(dela, pana),
    'produse', (select coalesce(jsonb_agg(jsonb_build_object('id', coalesce(c.id::text, 'p:' || p.cod), 'nume', coalesce(c.nume, p.nume), 'sectie', coalesce(c.sectie, s.sectii[1]), 'baza', coalesce(p.baza, ''), 'simplu', coalesce(p.simplu, false),
        'compozitie', (select coalesce(jsonb_agg(jsonb_build_object('semi', k.semi, 'cantitate', k.cantitate, 'unitate', coalesce(k.unitate, ''), 'fara', k.fara,
            'variante', (select coalesce(jsonb_agg(jsonb_build_object('fara', v.fara_semi, 'cantitate', v.cantitate, 'unitate', v.unitate)), '[]') from public.prod_variante v where v.produs = k.produs and v.semi = k.semi)) order by k.pozitie, k.semi), '[]') from public.prod_compozitie k where k.produs = p.cod)) order by coalesce(c.nume, p.nume)), '[]')
      from (select * from public.cmd_produse q where q.sectie = any (s.sectii)) c full join public.prod_produse p on p.produs_id = c.id),
    'semifabricate', (select coalesce(jsonb_agg(jsonb_build_object('id', m.cod, 'nume', m.nume, 'local', m.local, 'direct', m.direct, 'metoda', case when tot or p_rol = 'magazin' and m.local then m.metoda else '' end,
        'stoc', (select jsonb_build_object('cantitate', t.cantitate, 'unitate', t.unitate, 'zi', t.zi) from public.prod_stoc t where t.semi = m.cod and t.zi between azi - s.stoc_valabil_zile and azi order by t.zi desc, t.id desc limit 1),
        'reteta', case when not exists (select 1 from public.prod_semi_ingrediente i where i.semi = m.cod) then null
          -- magazinul și biroul află doar că rețeta e bună sau nu, fără ce intră în ea
          when not cumpara and not m.local and m.randament_cantitate is not null and not exists (select 1 from public.prod_semi_ingrediente i where i.semi = m.cod and (i.cantitate is null or i.unitate is null))
            then jsonb_build_object('randament', jsonb_build_object('cantitate', m.randament_cantitate, 'unitate', m.randament_unitate), 'ingrediente', jsonb_build_array(jsonb_build_object('id', '-', 'nume', 'rețeta e la artizan', 'cantitate', m.randament_cantitate, 'unitate', m.randament_unitate)))
          else jsonb_build_object('randament', jsonb_build_object('cantitate', m.randament_cantitate, 'unitate', coalesce(m.randament_unitate, '')),
            'ingrediente', (select jsonb_agg(jsonb_build_object('id', i.ingredient, 'nume', g.nume, 'cantitate', i.cantitate, 'unitate', coalesce(i.unitate, '')) order by i.pozitie, i.ingredient) from public.prod_semi_ingrediente i join public.prod_ingrediente g on g.cod = i.ingredient where i.semi = m.cod)) end) order by m.nume), '[]') from public.prod_semi m),
    'ingrediente', case when not cumpara then '[]'::jsonb else (select coalesce(jsonb_agg(jsonb_build_object('id', g.cod, 'nume', g.nume, 'sursa', coalesce(g.sursa, ''),
        'stoc', (select jsonb_build_object('cantitate', t.cantitate, 'unitate', t.unitate, 'zi', t.zi) from public.prod_stoc t where t.ingredient = g.cod and t.zi between azi - s.stoc_valabil_zile and azi order by t.zi desc, t.id desc limit 1),
        'pas', case when g.pas_cantitate is not null then jsonb_build_object('cantitate', g.pas_cantitate, 'unitate', g.pas_unitate) end) order by g.nume), '[]') from public.prod_ingrediente g) end,
    'surse', case when not cumpara then '[]'::jsonb else (select coalesce(jsonb_agg(jsonb_build_object('lista', u.lista, 'id', u.ingredient, 'sursa', u.sursa)), '[]') from public.prod_surse u where u.lista >= azi - 15) end,
    -- Cremele făcute, din Done: k = „cremă|zi”. Ce s-a făcut înainte de pornire nu se cere bifat.
    'facute', case when s.mod = 'pornit' then (select coalesce(jsonb_agg(f.j), '[]') from (
        select jsonb_build_object('zi', g.zi, 'semi', (select coalesce(jsonb_agg(split_part(v ->> 'k', '|', 1)), '[]') from jsonb_array_elements(case when jsonb_typeof(g.vazut) = 'array' then g.vazut else '[]' end) v)) as j from public.prod_gata g where g.ce = 'creme' and g.anulat_la is null and g.zi >= dela
        union all select jsonb_build_object('zi', z::date) from generate_series(dela, s.pornit_la - 1, interval '1 day') z) f) end) into r;
  return r;
end $function$;
revoke all on function public.prod_intrare(p_rol text, p_space text) from public, anon, authenticated, service_role;
grant execute on function public.prod_intrare(p_rol text, p_space text) to service_role;

CREATE OR REPLACE FUNCTION public.prod_la_ora()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare azi date := public.prod_azi(); acum time := public.prod_ora(); noapte boolean := public.prod_ora() not between '05:00' and '21:59:59.999999'; oameni uuid[]; n int; t text; chei text[]; toate jsonb;
begin
  if (select mod from public.prod_setari) is distinct from 'pornit' then return; end if;
  if not pg_try_advisory_xact_lock(hashtextextended('prod_la_ora', 0)) then return; end if;      -- rulează deja altă trecere; ce e nou ia trecerea următoare
  begin
    perform public.prod_decizie();
    toate := (select coalesce(jsonb_agg(to_jsonb(q)), '[]') from public.prod_neclare() q where not q.inchisa and not q.anuntata);
    insert into public.prod_neclare_vazute (cheie, zi, ora) select q ->> 'cheie', azi, acum from jsonb_array_elements(toate) q where (q ->> 'plan')::boolean on conflict do nothing;
  exception when others then if not noapte then perform public.prod_eroare('citire', sqlerrm || ' (' || sqlstate || ')'); end if; return; end;      -- noaptea nu trezește pe nimeni: o notează prima trecere de dimineață
  oameni := array(select public.prod_agenti());
  if cardinality(oameni) = 0 then      -- nimic nu se socotește anunțat; pleacă când există contul
    if public.o_data('prod-fara-agent|' || azi) then insert into public.prod_istoric (ce, motiv) values ('eroare', 'fără agent: niciun cont activ nu conduce agentul, deci comenzile neclare nu au la cine ajunge seara'); end if; return; end if;
  if noapte then return; end if;
  -- Ce se livrează chiar azi, la prima trecere; restul de la 18:00, ca biroul să aibă ziua lui.
  select array_agg(q.cheie), count(distinct q.k), string_agg(distinct concat_ws(': ', q.nume, nullif(q.ce, '')), '; ') into chei, n, t
    from jsonb_to_recordset(toate) q(cheie text, k text, nume text, ce text, zi date) join public.prod_neclare_vazute w on w.cheie = q.cheie where (acum >= time '18:00' or q.zi = azi);
  if chei is null then return; end if;
  update public.prod_neclare_vazute w set anuntat_la = now() where w.cheie = any (chei) and w.anuntat_la is null;
  if not found then return; end if;
  insert into public.notifications (user_id, kind, title, body, url)
  select u, 'important', case when n = 1 then 'O comandă neclară pentru producție' when n < 20 then n || ' comenzi neclare pentru producție' else n || ' de comenzi neclare pentru producție' end, left('Biroul nu ' || case when n = 1 then 'a lămurit-o' else 'le-a lămurit' end || ' încă. ' || t, 400), '#/acum' from unnest(oameni) u;
exception when others then perform public.prod_eroare('mesajul de seară', sqlerrm || ' (' || sqlstate || ')');
end $function$;
revoke all on function public.prod_la_ora() from public, anon, authenticated, service_role;
grant execute on function public.prod_la_ora() to service_role;

CREATE OR REPLACE FUNCTION public.prod_linii(p_intrare jsonb DEFAULT NULL::jsonb)
 RETURNS TABLE(cheie text, k text, fel text, nume text, ce text, produs text, loc text, space text, zi date, plan boolean, inchisa boolean, anuntata boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
#variable_conflict use_column
declare azi date := public.prod_azi(); j jsonb := coalesce(p_intrare, public.prod_intrare('birou')); s public.prod_setari;
begin
  select * into s from public.prod_setari;
  return query
  with sz as (select x.face, x.zile from jsonb_to_recordset(j #> '{setari,sarje_zile}') x(face date, zile date[])),
  sarje as (select d::date as face, z.zi from generate_series(azi - 7, azi + 30, interval '1 day') d cross join lateral (
      select z as zi from sz, unnest(sz.zile) z where sz.face = d::date and z > d::date
      union all select d::date + n from public.prod_sarje r, generate_series(1, 7) n where r.face = extract(isodow from d)::int and extract(isodow from d::date + n)::int = any (r.acopera)
        and not exists (select 1 from sz where sz.face = d::date) and not exists (select 1 from sz where d::date + n = any (sz.zile))) z),
  liste as (select d::date + s.sosire as de, lead(d::date) over (order by d) + s.sosire - 1 as pana, row_number() over (order by d) as nr
    from generate_series((select max(u) from generate_series(azi - 6, azi, interval '1 day') u where extract(isodow from u)::int = any (s.liste)), azi + 21, interval '1 day') d where extract(isodow from d)::int = any (s.liste)),
  zile as materialized (select azi as zi union select azi + 1 union select r.zi from sarje r where r.face = azi
    union select r.zi from sarje r where r.face between azi - 6 and azi and exists (select 1 from sarje m where m.face = r.face and m.zi = azi + 1)
    union select d::date from liste i, generate_series(i.de, i.pana, interval '1 day') d where i.nr < 3 union select r.zi from liste i join sarje r on r.face between i.de and i.pana where i.nr < 3),
  p as materialized (select x ->> 'id' as id, x ->> 'nume' as nume, public.prod_norma(x ->> 'nume') as norma, x ->> 'sectie' as sectie, (x ->> 'simplu')::boolean as simplu, x -> 'compozitie' as comp, o from jsonb_array_elements(j -> 'produse') with ordinality e (x, o)),
  m as materialized (select x ->> 'space_id' as id, x ->> 'nume' as nume, x -> 'inchis' as inchis from jsonb_array_elements(j -> 'magazine') x),
  b as (select case when c.fel <> 'magazin' or c.created_by is not null then c.id end as comanda, case when c.fel <> 'magazin' or c.created_by is not null then l.id end as linie, c.zi, c.fel = 'magazin' as mag, false as fixa, c.space_id as space, case when c.fel in ('magazin', 'intern') then coalesce((select m.nume from m where m.id = c.space_id), c.space_id, '') else btrim(c.client_nume, E' \t\n\r') end as unde,
      l.produs_id::text as pid, l.produs_nume as pnume, l.sectie, l.unitate, l.detalii, l.stare
      from public.cmd_comenzi c join public.cmd_linii l on l.comanda_id = c.id where c.stare <> 'anulata' and l.sectie = any (s.sectii) and c.zi between azi - 8 and azi + 24
    union all select null, null, (x ->> 'zi')::date, true, false, x ->> 'space_id', coalesce((select m.nume from m where m.id = x ->> 'space_id'), x ->> 'space_id'), i ->> 'produs_id', i ->> 'produs', i ->> 'sectie', i ->> 'unitate', i ->> 'detalii', i ->> 'stare'
      from jsonb_array_elements(j -> 'comenzi') x, jsonb_array_elements(x -> 'linii') i where (x ->> 'din_fixe')::boolean
    union all select null, null, (x ->> 'zi')::date, true, true, m.id, m.nume, i ->> 'produs_id', i ->> 'produs', i ->> 'sectie', i ->> 'unitate', i ->> 'detalii', ''
      from jsonb_array_elements(j -> 'fixe') x join m on m.id = x ->> 'space_id' and not coalesce(m.inchis, '[]') ? (x ->> 'zi'), jsonb_array_elements(x -> 'linii') i where (i ->> 'cantitate')::numeric > 0),
  l as materialized (select b.comanda, b.linie, b.zi, b.mag, b.fixa, b.space, b.unde, b.stare, coalesce(b.detalii, '') as detalii, public.prod_norma(b.detalii) as norma, coalesce(nullif(b.unitate, ''), 'buc') as unitate, b.zi in (select z.zi from zile z) as plan,
      q.id as produs, coalesce(q.nume, nullif(b.pnume, ''), 'Produs fără nume') as nume, coalesce(q.simplu, false) as simplu, coalesce(q.comp, '[]') as comp, md5(concat_ws('|', coalesce(b.pid, ''), b.pnume, b.unitate, btrim(coalesce(b.detalii, '')))) as scris
    from b left join lateral (select p.* from p where p.id = b.pid or p.norma = public.prod_norma(b.pnume) order by (p.id = b.pid) desc nulls last, p.o desc limit 1) q on true
    where coalesce(nullif(coalesce(q.sectie, b.sectie), ''), s.sectii[1]) = any (s.sectii)),
  trimis as (select l.zi, l.space from l where l.mag and not l.fixa union select (x ->> 'zi')::date, x ->> 'space_id' from jsonb_array_elements(j -> 'comenzi') x where (x ->> 'oprita')::boolean),
  v as (select l.*, l.norma ~ 'cu sau fara' as poate, exists (select 1 from regexp_matches(l.norma, '\mfara [^,;.]*?(?= cu |[,;.]|$)', 'g')) as fara,
      exists (select 1 from regexp_matches(l.norma, '\mfara [^,;.]*?(?= cu |[,;.]|$)', 'g') g, jsonb_array_elements(l.comp) k where k ->> 'fara' <> '' and position(left(public.prod_norma(k ->> 'fara'), -1) in g[1]) > 0) as stim
    from l where not l.fixa or not exists (select 1 from trimis t where t.zi = l.zi and t.space = l.space)),
  t as (select distinct 'client|' || l.comanda as cheie, 'client' as fel, 'O comandă nu are numele clientului' as txt, null::text as produs, null::text as loc, null::text as space, l.zi, l.plan from l where l.unde = '' and l.comanda is not null
    union all select case when v.linie is null then concat_ws('|', x.fel, 'm', v.space, v.zi, v.scris) else concat_ws('|', x.fel, v.comanda, v.linie, v.scris) end, x.fel, x.txt, v.nume, coalesce(nullif(v.unde, ''), 'Client fără nume'), case when v.mag then v.space end, v.zi, v.plan from v cross join lateral (values
        ('produs', v.nume || ': nu e în catalog', v.produs is null),
        ('unitate', v.nume || ', ' || coalesce(nullif(v.unde, ''), 'Client fără nume') || ': comandat în ' || v.unitate || ', nu în bucăți', v.unitate <> 'buc' and not v.simplu),
        ('varianta', v.nume || ', ' || coalesce(nullif(v.unde, ''), 'Client fără nume') || ': „' || v.detalii || '” nu e în rețetă', v.poate or v.fara and not v.stim and v.comp <> '[]')) x (fel, txt, da) where x.da and v.stare is distinct from 'refuzata')
  select r.cheie, r.fel || '|' || r.txt, r.fel, case when position(': ' in r.txt) > 0 then left(r.txt, position(': ' in r.txt) - 1) else r.txt end, case when position(': ' in r.txt) > 0 then substr(r.txt, position(': ' in r.txt) + 2) else '' end, r.produs, r.loc, r.space, r.zi, r.plan,
    exists (select 1 from public.prod_gata g where g.anulat_la is null and r.cheie = any (g.neclare)), exists (select 1 from public.prod_neclare_vazute w where w.cheie = r.cheie and w.anuntat_la is not null)
  from t r where r.zi >= azi order by r.zi, r.cheie;
end $function$;
revoke all on function public.prod_linii(p_intrare jsonb) from public, anon, authenticated, service_role;
grant execute on function public.prod_linii(p_intrare jsonb) to service_role;

CREATE OR REPLACE FUNCTION public.prod_linii_mele(p_space text DEFAULT NULL::text, p_intrare jsonb DEFAULT NULL::jsonb)
 RETURNS TABLE(cheie text, k text, fel text, nume text, ce text, produs text, loc text, space text, zi date, inchisa boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
#variable_conflict use_column
declare birou boolean; agent boolean; mag text;
begin
  if (select mod from public.prod_setari) is distinct from 'pornit' then return; end if;
  birou := 'CB2B' in (select public.rolurile_omului(auth.uid())) or public.productie_rol() = 'birou'; agent := auth.uid() in (select public.prod_agenti());
  mag := case when public.productie_rol() = 'magazin' and public.can_see_space(p_space) then p_space end;
  if not coalesce(birou, false) and not coalesce(agent, false) and mag is null then return; end if;
  return query select l.cheie, l.k, l.fel, l.nume, l.ce, l.produs, l.loc, l.space, l.zi, l.inchisa from public.prod_linii(p_intrare) l
    where case when l.space is null then birou and (l.plan or l.anuntata) or agent and l.anuntata else l.space = mag and l.plan end;
end $function$;
revoke all on function public.prod_linii_mele(p_space text, p_intrare jsonb) from public, anon, authenticated, service_role;
grant execute on function public.prod_linii_mele(p_space text, p_intrare jsonb) to service_role;

CREATE OR REPLACE FUNCTION public.prod_magazine_cu(p_semi text[], p_zi date)
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with l as (select f ->> 'space_id' as s, x ->> 'produs_id' as p, x ->> 'produs' as n from jsonb_array_elements(public.prod_fixe(p_zi, p_zi)) f, jsonb_array_elements(f -> 'linii') x where coalesce(f ->> 'zi', p_zi::text) = p_zi::text
    union select c.space_id, i.produs_id::text, i.produs_nume from public.cmd_comenzi c join public.cmd_linii i on i.comanda_id = c.id where c.zi = p_zi and c.fel = 'magazin' and c.stare <> 'anulata' and i.stare <> 'refuzata')
  select coalesce(array_agg(distinct l.s), '{}') from l join public.prod_produse p on p.produs_id::text = l.p or l.p is null and p.nume = l.n join public.prod_compozitie k on k.produs = p.cod and k.semi = any (p_semi) where l.s is not null and not public.prod_inchis(l.s, p_zi)
$function$;
revoke all on function public.prod_magazine_cu(p_semi text[], p_zi date) from public, anon, authenticated, service_role;
grant execute on function public.prod_magazine_cu(p_semi text[], p_zi date) to service_role;

CREATE OR REPLACE FUNCTION public.prod_neclara_mea(p_ce text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select (select mod from public.prod_setari) = 'pornit' and (exists (select 1 from public.prod_neclare() q where 'lipsa|' || q.k = p_ce and q.anuntata) or exists (select 1 from public.prod_gata g where g.ce = p_ce and g.de = auth.uid() and g.anulat_la is null))
$function$;
revoke all on function public.prod_neclara_mea(p_ce text) from public, anon, authenticated, service_role;
grant execute on function public.prod_neclara_mea(p_ce text) to service_role;

CREATE OR REPLACE FUNCTION public.prod_neclare()
 RETURNS TABLE(cheie text, k text, fel text, nume text, ce text, produs text, loc text, zi date, plan boolean, inchisa boolean, anuntata boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select l.cheie, l.k, l.fel, l.nume, l.ce, l.produs, l.loc, l.zi, l.plan, l.inchisa, l.anuntata from public.prod_linii() l where l.space is null
$function$;
revoke all on function public.prod_neclare() from public, anon, authenticated, service_role;
grant execute on function public.prod_neclare() to service_role;

CREATE OR REPLACE FUNCTION public.prod_neclare_card()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if (select mod from public.prod_setari) is distinct from 'pornit' or not exists (select 1 from public.prod_neclare_vazute where anuntat_la > now() - interval '30 days') or not auth.uid() in (select public.prod_agenti()) or 'CB2B' in (select public.rolurile_omului(auth.uid())) then return '[]'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('org', 'productie', 'sursa', 'productie', 'id', 'lipsa|' || (n ->> 'k'), 'azi', public.prod_azi(), 'eticheta', 'Comandă neclară', 'titlu', n ->> 'nume',
      'text', case when n ->> 'ce' <> '' then upper(left(n ->> 'ce', 1)) || substr(n ->> 'ce', 2) || '.' else '' end, 'problema', n) order by o), '[]')
    from jsonb_array_elements(public.prod_neclare_mele()) with ordinality e (n, o) where not (n ->> 'rezolvat')::boolean and n -> 'cui' ? 'birou');
exception when others then raise warning 'prod_neclare_card: %', sqlerrm; return '[{"sursa": "eroare", "titlu": "Comenzile neclare de la producție nu s-au putut citi."}]';
end $function$;
revoke all on function public.prod_neclare_card() from public, anon, authenticated, service_role;
grant execute on function public.prod_neclare_card() to service_role;

CREATE OR REPLACE FUNCTION public.prod_neclare_mele(p_space text DEFAULT NULL::text, p_intrare jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('k', q.k, 'fel', q.fel, 'nume', q.nume, 'ce', q.ce, 'cui', jsonb_build_array(case when q.mag then 'magazin' else 'birou' end), 'produse', q.produse, 'locuri', q.locuri, 'spatii', q.spatii,
      'pana', jsonb_build_object('zi', q.zi, 'parte', 'dimineața'), 'chei', q.chei, 'rezolvat', q.gata) order by q.zi, q.k), '[]')
  from (select m.k, m.fel, m.nume, m.ce, m.space is not null as mag, m.gata, min(m.zi) as zi, jsonb_agg(m.cheie order by m.cheie) as chei, coalesce(jsonb_agg(distinct m.produs) filter (where m.produs is not null), '[]') as produse,
      coalesce(jsonb_agg(distinct m.loc) filter (where m.loc is not null), '[]') as locuri, coalesce(jsonb_agg(distinct m.space) filter (where m.space is not null), '[]') as spatii
    from (select l.*, bool_and(l.inchisa) over (partition by l.k, l.space is null) as gata from public.prod_linii_mele(p_space, p_intrare) l) m where m.gata or not m.inchisa group by m.k, m.fel, m.nume, m.ce, m.space is not null, m.gata) q
$function$;
revoke all on function public.prod_neclare_mele(p_space text, p_intrare jsonb) from public, anon, authenticated, service_role;
grant execute on function public.prod_neclare_mele(p_space text, p_intrare jsonb) to service_role;

CREATE OR REPLACE FUNCTION public.prod_netrimise()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare maine date := public.prod_azi() + 1; r jsonb;
begin
  if to_regclass('public.cmag_comenzi') is null or to_regclass('public.cmag_zile') is null or to_regclass('public.cmag_setari') is null then return '[]'; end if;
  if public.prod_ora() < (select ora_limita from public.cmd_setari where id = 1) + interval '15 minutes' then return '[]'; end if;
  execute $q$ select coalesce(jsonb_agg(jsonb_build_object('space_id', s.id, 'zi', $1, 'motiv', case when z.trimis_la is null then 'trimiterea automată nu a mers' else 'magazinul nu are comandă fixă' end) order by s.position), '[]')
    from public.spaces s cross join public.cmag_setari st left join public.cmag_zile z on z.zi = $1 left join public.cmag_comenzi k on k.zi = $1 and k.space_id = s.id
    where s.type = 'magazin' and st.mod = 'pornit' and st.prima_zi <= $1 and not public.prod_inchis(s.id, $1) and k.oprita_la is null
      and not exists (select 1 from public.cmd_comenzi c where c.fel = 'magazin' and c.space_id = s.id and c.zi = $1 and c.stare <> 'anulata') $q$ into r using maine;
  return r;
end $function$;
revoke all on function public.prod_netrimise() from public, anon, authenticated, service_role;
grant execute on function public.prod_netrimise() to service_role;

CREATE OR REPLACE FUNCTION public.prod_norma(p text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$ select btrim(regexp_replace(lower(regexp_replace(normalize(coalesce(p, ''), NFD), '[\u0300-\u036f]', '', 'g')), '\s+', ' ', 'g')) $function$;
revoke all on function public.prod_norma(p text) from public, anon, authenticated, service_role;
grant execute on function public.prod_norma(p text) to service_role;

CREATE OR REPLACE FUNCTION public.prod_oamenii(p_roluri text[], p_spatii text[] DEFAULT NULL::text[])
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select p.user_id from public.profiles p where p.active and public.prod_rolul(p.user_id) = any (p_roluri)
    and (public.prod_rolul(p.user_id) <> 'magazin' or 'RL' in (select public.rolurile_omului(p.user_id)) and exists (select 1 from unnest(p_spatii) s where public.vede_locatia(p.user_id, s)))
$function$;
revoke all on function public.prod_oamenii(p_roluri text[], p_spatii text[]) from public, anon, authenticated, service_role;
grant execute on function public.prod_oamenii(p_roluri text[], p_spatii text[]) to service_role;

CREATE OR REPLACE FUNCTION public.prod_ora()
 RETURNS time without time zone
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$ select (now() at time zone 'Europe/Bucharest')::time $function$;
revoke all on function public.prod_ora() from public, anon, authenticated, service_role;
grant execute on function public.prod_ora() to service_role;

CREATE OR REPLACE FUNCTION public.prod_poate(p_rol text, p_ce text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select coalesce(case split_part(p_ce, '|', 1)
    when 'urgent' then p_rol = 'artizan' when 'creme' then p_rol = 'artizan' when 'umplere' then p_rol = 'artizan' when 'furnizor' then p_rol = 'gestiune' when 'magazin' then p_rol = 'sofer' when 'local' then p_rol = 'magazin'
    when 'lipsa' then case split_part(p_ce, '|', 2) when 'crema' then p_rol in ('artizan', 'magazin') when 'reteta' then p_rol = 'artizan' when 'gramaj' then p_rol = 'artizan' when 'baza' then p_rol = 'artizan' when 'setare' then p_rol = 'artizan' when 'stoc' then p_rol = 'artizan'
      when 'sursa' then p_rol = 'gestiune' when 'stocIng' then p_rol = 'gestiune' when 'netrimisa' then p_rol = 'magazin' when 'comanda' then p_rol = 'magazin' else p_rol in ('magazin', 'birou') end end, false)
$function$;
revoke all on function public.prod_poate(p_rol text, p_ce text) from public, anon, authenticated, service_role;
grant execute on function public.prod_poate(p_rol text, p_ce text) to service_role;

CREATE OR REPLACE FUNCTION public.prod_pot(p_ce text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(public.prod_poate(public.productie_rol(), p_ce) or 'CB2B' in (select public.rolurile_omului(auth.uid())) and public.prod_poate('birou', p_ce)
    or auth.uid() in (select public.prod_agenti()) and public.prod_poate('birou', p_ce) and public.prod_neclara_mea(p_ce), false)
$function$;
revoke all on function public.prod_pot(p_ce text) from public, anon, authenticated, service_role;
grant execute on function public.prod_pot(p_ce text) to service_role;

CREATE OR REPLACE FUNCTION public.prod_rolul(u uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when to_regclass('public.cmag_oameni') is not null and u in (select public.prod_agenti()) then 'agent' else (
    select x.r from (select case c.cod when 'AE' then 'agent' when 'GM' then 'aproba' when 'PP + B' then 'artizan' when 'GD' then 'gestiune' when 'LOG' then 'sofer' when 'RL' then 'magazin' when 'V' then 'magazin' when 'CB2B' then 'birou' end as r,
        c.cod = p.role_code as principal, c.cod = 'CB2B' and p.role_code = 'AE' as birou
      from public.profiles p cross join lateral public.rolurile_omului(p.user_id) c (cod) where p.user_id = u and p.active) x
    where x.r is not null order by x.birou desc, x.principal desc, x.r limit 1) end
$function$;
revoke all on function public.prod_rolul(u uuid) from public, anon, authenticated, service_role;
grant execute on function public.prod_rolul(u uuid) to service_role;

CREATE OR REPLACE FUNCTION public.prod_text(p_ce text, p_vazut jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case split_part(p_ce, '|', 1) when 'urgent' then 'Crema care lipsea e gata' when 'creme' then 'Cremele sunt gata' when 'umplere' then 'Umplerea e gata' when 'local' then 'Preparat în magazin' when 'furnizor' then 'Comandat la furnizori' when 'magazin' then 'Cumpărat din magazine'
    when 'lipsa' then 'A rezolvat: ' || left(concat_ws(', ', nullif(p_vazut ->> 'nume', ''), nullif(p_vazut ->> 'ce', '')), 200) end
$function$;
revoke all on function public.prod_text(p_ce text, p_vazut jsonb) from public, anon, authenticated, service_role;
grant execute on function public.prod_text(p_ce text, p_vazut jsonb) to service_role;

CREATE OR REPLACE FUNCTION public.prod_varianta(p_detalii text, p_produs_id bigint, p_produs text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(string_agg(distinct 'fără ' || k.fara, ', '), '') from public.prod_produse p join public.prod_compozitie k on k.produs = p.cod and k.fara <> ''
  where (p.produs_id = p_produs_id or p_produs_id is null and p.nume = p_produs) and public.prod_norma(p_detalii) !~ 'cu sau fara'
    and exists (select 1 from regexp_matches(replace(public.prod_norma(p_detalii), ' cu ', ';'), '\mfara [^,;.]*', 'g') m where position(left(public.prod_norma(k.fara), -1) in m[1]) > 0)
$function$;
revoke all on function public.prod_varianta(p_detalii text, p_produs_id bigint, p_produs text) from public, anon, authenticated, service_role;
grant execute on function public.prod_varianta(p_detalii text, p_produs_id bigint, p_produs text) to service_role;

CREATE OR REPLACE FUNCTION public.productie_anuleaza(p_zi date, p_ce text, p_space text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v public.prod_gata; loc text := case when p_ce = 'local' then p_space end;
begin
  if public.prod_de_linie(p_ce) then raise exception 'Pagina e veche. Închide aplicația și deschide-o din nou.' using errcode = 'PN001'; end if;
  if (select mod from public.prod_setari) is distinct from 'pornit' then raise exception 'Producția nu e pornită în aplicație.' using errcode = '42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended('prod|' || p_ce || '|' || coalesce(loc, ''), 0));
  select * into v from public.prod_gata g where g.ce = p_ce and g.space_id is not distinct from loc and g.zi = p_zi and g.anulat_la is null order by g.id desc limit 1;
  if v.id is null then return; end if;
  if v.de is distinct from auth.uid() or not public.prod_pot(p_ce) then raise exception 'Îl dă înapoi cel care a apăsat Done.' using errcode = '42501'; end if;
  update public.prod_gata set anulat_de = auth.uid(), anulat_la = now() where id = v.id;
  perform public.act(auth.uid(), p_space, 'productie', 'A dat înapoi: ' || public.prod_text(p_ce, v.vazut), '#/acum', false);
  perform public.prod_anunta(public.prod_afla(p_ce, v.zi, v.vazut), 'Dat înapoi: ' || public.prod_text(p_ce, v.vazut), public.nume_om(auth.uid()) || ', ' || public.cmd_zi_text(v.zi), loc);
end $function$;
revoke all on function public.productie_anuleaza(p_zi date, p_ce text, p_space text) from public, anon, authenticated, service_role;
grant execute on function public.productie_anuleaza(p_zi date, p_ce text, p_space text) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.productie_comuta(p_mod text, p_motiv text DEFAULT ''::text, p_de uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare cine uuid := coalesce(auth.uid(), p_de); s public.prod_setari; oameni uuid[]; sec text; n int := 0; dat jsonb := '{}';
begin
  -- p_de: administratorul în numele căruia se rulează din consola bazei. Din pagină contează numai cine e conectat.
  if not exists (select 1 from public.profiles p join public.roles r on r.code = p.role_code where p.user_id = cine and p.active and r.is_admin) then raise exception 'Doar administratorul pornește sau oprește producția.' using errcode = '42501'; end if;
  if p_mod is null or p_mod not in ('oprit', 'umbra', 'pornit') then raise exception 'Alege oprit, umbra sau pornit.'; end if;
  select * into s from public.prod_setari for update;
  if p_mod = 'umbra' and not exists (select 1 from public.prod_agenti()) then raise exception 'Nimeni nu ar vedea proba: pune întâi contul care conduce agentul comenzilor (cmag_pune_om).'; end if;
  if s.mod = p_mod then return jsonb_build_object('mod', p_mod, 'schimbat', false, 'anuntati', 0); end if;
  if p_mod = 'pornit' then
    if not exists (select 1 from public.prod_sarje) or s.liste = '{}' then raise exception 'Nu știm în ce zile se fac cremele și listele. Încarcă întâi datele.'; end if;
    if not exists (select 1 from public.prod_compozitie) then raise exception 'Nu există nicio rețetă. Încarcă întâi datele.'; end if;
    if to_regprocedure('public.vitrina_fixe(date,date)') is null then raise exception 'Lipsește comanda fixă a magazinelor. Pornește întâi comanda magazinelor.'; end if;
    if public.prod_fixe(public.prod_azi(), public.prod_azi() + 14) = '[]' then raise exception 'Comanda fixă a magazinelor e goală. Încarcă întâi comenzile.'; end if;
    if exists (select 1 from public.prod_produse where produs_id is null) then raise exception 'Unele produse nu sunt în catalogul de comenzi: %.', (select string_agg(nume, ', ' order by nume) from public.prod_produse where produs_id is null); end if;
    for sec in select c.cod from public.cmd_sectii c where c.cod = any (s.sectii) and not 'PP + B' = any (c.roluri) for update loop
      update public.cmd_sectii set roluri = roluri || 'PP + B'::text where cod = sec; dat := dat || jsonb_build_object(sec, 'PP + B');
    end loop;
    update public.prod_setari set mod = 'pornit', pornit_la = public.prod_azi(), roluri_adaugate = dat;
  end if;
  oameni := array(select p.user_id from public.profiles p where p.active and (public.prod_rolul(p.user_id) in ('artizan', 'gestiune', 'sofer', 'birou') or public.prod_rolul(p.user_id) = 'magazin' and 'RL' in (select public.rolurile_omului(p.user_id))));
  if p_mod = 'pornit' then
    n := public.prod_anunta(oameni, 'Producția e în aplicație', 'De azi, ce ai de făcut pentru producție apare în Acum: fișa artizanului, lista de cumpărături, ce se pregătește în magazin și comenzile neclare ale clienților.');
  elsif s.mod = 'pornit' then
    n := public.prod_anunta(oameni, 'Producția s-a oprit în aplicație', 'Fișele și listele de producție nu mai apar în Acum. Lucrați ca înainte.');
  end if;
  if p_mod <> 'pornit' then
    update public.cmd_sectii c set roluri = array_remove(c.roluri, s.roluri_adaugate ->> c.cod) where s.roluri_adaugate ? c.cod;
    update public.prod_setari set mod = p_mod, roluri_adaugate = '{}';
  end if;
  insert into public.prod_istoric (de, ce, motiv) values (cine, s.mod || ' → ' || p_mod, left(coalesce(p_motiv, ''), 300));
  if 'pornit' in (s.mod, p_mod) then perform public.act(cine, null, 'productie', case when p_mod = 'pornit' then 'A pornit producția în aplicație' else 'A oprit producția în aplicație' end, '#/acum', false); end if;
  return jsonb_build_object('mod', p_mod, 'schimbat', true, 'anuntati', n);
end $function$;
revoke all on function public.productie_comuta(p_mod text, p_motiv text, p_de uuid) from public, anon, authenticated, service_role;
grant execute on function public.productie_comuta(p_mod text, p_motiv text, p_de uuid) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.productie_date(p_space text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare rol text := public.productie_rol(); azi date := public.prod_azi(); loc text := p_space; g jsonb; i jsonb; n jsonb;
begin
  if rol is null then return null; end if;
  if rol = 'magazin' then
    if loc is null or not exists (select 1 from public.spaces where id = loc and type = 'magazin') then return null; end if;
    if not public.can_see_space(loc) then raise exception 'Nu lucrezi la locația asta.' using errcode = '42501'; end if;
  end if;
  g := public.prod_gata_acum(loc) - 'aproba'; i := public.prod_intrare(rol, case when rol = 'magazin' then loc end);
  if rol in ('birou', 'agent', 'aproba') then g := public.prod_gata_linii(g, i); else g := (select coalesce(jsonb_object_agg(e.key, e.value), '{}') from jsonb_each(g) e where not public.prod_de_linie(e.key)); end if;      -- la ceilalți, starea comenzilor neclare e numai în „neclare”
  begin n := public.prod_neclare_mele(loc, i); exception when others then raise warning 'productie_date: %', sqlerrm; end;      -- null: comenzile neclare nu s-au putut citi, restul merge
  -- Fiecare vede numai propriul lui Done în amănunt; la ale altora, doar că sunt gata. Fișa de umplut ține numele clienților, deci nu ajunge la gestiune, șofer sau magazin.
  if rol in ('magazin', 'birou', 'gestiune', 'sofer') then
    select coalesce(jsonb_object_agg(e.key, case when e.key = case rol when 'magazin' then 'local' when 'gestiune' then 'furnizor' when 'sofer' then 'magazin' else '' end then e.value else e.value || '{"vazut": null}' end), '{}') into g from jsonb_each(g) e
    where rol = 'birou' or e.key !~ '^lipsa\|(cantitate|unitate|varianta|client)\|'      -- cheia acestora poartă locul, adică poate și un client: rămân numai cele ale magazinului cerut
      or rol = 'magazin' and position(', ' || (select s.name from public.spaces s where s.id = loc) || ':' in e.key) > 0;
  end if;
  return jsonb_build_object('azi', azi, 'zi', azi + 1, 'space_id', loc, 'pornit', (select mod = 'pornit' from public.prod_setari),
    'responsabili', (select coalesce(jsonb_agg(u), '[]') from public.prod_oamenii(array['magazin'], case when loc is null then '{}' else array[loc] end) u),
    'intrare', i, 'gata', g, 'neclare', n);
end $function$;
revoke all on function public.productie_date(p_space text) from public, anon, authenticated, service_role;
grant execute on function public.productie_date(p_space text) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.productie_gata(p_zi date, p_ce text, p_space text DEFAULT NULL::text, p_vazut jsonb DEFAULT NULL::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare rol text := public.productie_rol(); azi date := public.prod_azi(); loc text; v public.prod_gata; ce text := p_ce; txt text;
begin
  if public.prod_de_linie(p_ce) then raise exception 'Pagina e veche. Închide aplicația și deschide-o din nou.' using errcode = 'PN001'; end if;      -- pe o comandă, Done cere lista liniilor văzute: productie_neclar_gata
  if (select mod from public.prod_setari) is distinct from 'pornit' then raise exception 'Producția nu e pornită în aplicație.' using errcode = '42501'; end if;
  if rol is null or not public.prod_pot(ce) then raise exception 'Pasul acesta îl închide alt coleg.' using errcode = '42501'; end if;
  if p_zi is null or p_zi not between azi - 7 and azi + 1 then raise exception 'Lista e din altă zi. Deschide pagina din nou.'; end if;
  if length(ce) > 400 or pg_column_size(p_vazut) > 200000 then raise exception 'Datele trimise nu sunt bune. Deschide pagina din nou.'; end if;
  if p_vazut = '{}'::jsonb and ce not like 'lipsa|%' then p_vazut := '[]'; end if;
  if jsonb_typeof(p_vazut) is distinct from (case when ce like 'lipsa|%' then 'object' else 'array' end) then raise exception 'Datele trimise nu sunt bune. Deschide pagina din nou.'; end if;
  if rol = 'magazin' then
    if p_space is null or not public.can_see_space(p_space) then raise exception 'Nu lucrezi la locația asta.' using errcode = '42501'; end if;
    if ce = 'local' then loc := p_space; end if;
  end if;
  perform pg_advisory_xact_lock(hashtextextended('prod|' || ce || '|' || coalesce(loc, ''), 0));
  select * into v from public.prod_gata g where g.ce = productie_gata.p_ce and g.space_id is not distinct from loc and g.anulat_la is null order by g.id desc limit 1;
  if v.id is not null and v.zi = p_zi and v.vazut is not distinct from p_vazut then return; end if;      -- apăsat de două ori sau de doi colegi odată
  insert into public.prod_gata (ce, space_id, zi, vazut, de) values (ce, loc, p_zi, p_vazut, auth.uid());
  txt := public.prod_text(ce, p_vazut);
  perform public.act(auth.uid(), p_space, 'productie', txt, '#/acum', false);
  perform public.prod_anunta(public.prod_afla(ce, p_zi, p_vazut), txt, public.nume_om(auth.uid()) || ', ' || public.cmd_zi_text(p_zi), loc);
end $function$;
revoke all on function public.productie_gata(p_zi date, p_ce text, p_space text, p_vazut jsonb) from public, anon, authenticated, service_role;
grant execute on function public.productie_gata(p_zi date, p_ce text, p_space text, p_vazut jsonb) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.productie_neclar_anuleaza(p_id bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v public.prod_gata;
begin
  if (select mod from public.prod_setari) is distinct from 'pornit' then raise exception 'Producția nu e pornită în aplicație.' using errcode = '42501'; end if;
  select * into v from public.prod_gata where id = p_id and public.prod_de_linie(ce) for update;
  if v.id is null or v.anulat_la is not null then return; end if;
  if v.de is distinct from auth.uid() then raise exception 'Îl dă înapoi cel care a apăsat Done.' using errcode = '42501'; end if;
  update public.prod_gata set anulat_de = auth.uid(), anulat_la = now() where id = v.id;
  perform public.act(auth.uid(), null, 'productie', 'A dat înapoi: ' || public.prod_text(v.ce, v.vazut), '#/acum', false);
end $function$;
revoke all on function public.productie_neclar_anuleaza(p_id bigint) from public, anon, authenticated, service_role;
grant execute on function public.productie_neclar_anuleaza(p_id bigint) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.productie_neclar_gata(p_ce text, p_space text DEFAULT NULL::text, p_chei jsonb DEFAULT NULL::jsonb)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare cerute text[]; chei text[]; v jsonb; nr bigint;
begin
  if (select mod from public.prod_setari) is distinct from 'pornit' then raise exception 'Producția nu e pornită în aplicație.' using errcode = '42501'; end if;
  if public.prod_de_linie(p_ce) and length(p_ce) <= 400 and jsonb_typeof(p_chei) = 'array' and pg_column_size(p_chei) <= 200000 then cerute := array(select x from jsonb_array_elements_text(p_chei) x where x is not null); end if;
  if coalesce(cardinality(cerute), 0) = 0 then raise exception 'Comenzile s-au schimbat. Uită-te din nou.' using errcode = 'PN001'; end if;
  if p_space is not null and public.productie_rol() = 'magazin' and not public.can_see_space(p_space) then raise exception 'Nu lucrezi la locația asta.' using errcode = '42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended('prod|' || p_ce || '|', 0));      -- doi oameni odată: al doilea vede ce a închis primul
  begin select array_agg(l.cheie), jsonb_build_object('nume', min(l.nume), 'ce', min(l.ce)) into chei, v from public.prod_linii_mele(p_space) l where 'lipsa|' || l.k = p_ce and l.cheie = any (cerute) and not l.inchisa;
  exception when others then raise exception 'Comenzile neclare nu s-au putut citi. Încearcă din nou.'; end;
  if chei is null then
    if not public.prod_pot(p_ce) then raise exception 'Pasul acesta îl închide alt coleg.' using errcode = '42501'; end if;
    if not exists (select 1 from unnest(cerute) c where not exists (select 1 from public.prod_gata g where g.ce = p_ce and g.anulat_la is null and c = any (g.neclare))) then return null; end if;
    raise exception 'Comenzile s-au schimbat. Uită-te din nou.' using errcode = 'PN001';
  end if;
  insert into public.prod_gata (ce, zi, vazut, de, neclare) values (p_ce, public.prod_azi(), v, auth.uid(), chei) returning id into nr;
  perform public.act(auth.uid(), p_space, 'productie', public.prod_text(p_ce, v), '#/acum', false);
  return nr;
end $function$;
revoke all on function public.productie_neclar_gata(p_ce text, p_space text, p_chei jsonb) from public, anon, authenticated, service_role;
grant execute on function public.productie_neclar_gata(p_ce text, p_space text, p_chei jsonb) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.productie_rol()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case s.mod when 'pornit' then public.prod_rolul(auth.uid()) when 'umbra' then case when auth.uid() in (select public.prod_agenti()) then 'agent' end end
  from public.prod_setari s
$function$;
revoke all on function public.productie_rol() from public, anon, authenticated, service_role;
grant execute on function public.productie_rol() to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.productie_stare()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.prod_setari; r jsonb;
begin
  if auth.uid() is not null and not public.is_admin() then raise exception 'Doar administratorul.' using errcode = '42501'; end if;
  select * into s from public.prod_setari;
  select jsonb_build_object('mod', s.mod, 'pornit_la', s.pornit_la, 'de_confirmat', to_jsonb(s.de_confirmat) || (select coalesce(jsonb_agg('creme făcute pe ' || to_char(j.face, 'DD.MM') order by j.face), '[]') from public.prod_sarje_zile j where j.de_confirmat),
    'erori', (select coalesce(jsonb_agg(jsonb_build_object('la', i.la, 'ce', i.motiv) order by i.id desc), '[]') from public.prod_istoric i where i.ce = 'eroare' and i.la > now() - interval '14 days'), 'comanda_fixa', to_regprocedure('public.vitrina_fixe(date,date)') is not null, 'magazine_fara_comanda_fixa', (select coalesce(jsonb_agg(m.name order by m.position), '[]') from public.spaces m where m.type = 'magazin' and not exists (select 1 from jsonb_array_elements(public.prod_fixe(public.prod_azi(), public.prod_azi() + 14)) f where f ->> 'space_id' = m.id)),
    'fara_zile_de_creme', not exists (select 1 from public.prod_sarje), 'fara_zile_de_liste', s.liste = '{}',
    'produse_nelegate', (select coalesce(jsonb_agg(p.nume order by p.nume), '[]') from public.prod_produse p where p.produs_id is null),
    'produse_fara_reteta', (select coalesce(jsonb_agg(c.nume order by c.nume), '[]') from public.cmd_produse c left join public.prod_produse p on p.produs_id = c.id where c.activ and c.sectie = any (s.sectii) and not coalesce(p.simplu, false) and not exists (select 1 from public.prod_compozitie k where k.produs = p.cod)),
    'fara_baza', (select coalesce(jsonb_agg(p.nume order by p.nume), '[]') from public.prod_produse p where p.baza = ''),
    'fara_gramaj', (select coalesce(jsonb_agg(p.nume || ': ' || m.nume order by p.nume), '[]') from public.prod_compozitie k join public.prod_produse p on p.cod = k.produs join public.prod_semi m on m.cod = k.semi where k.cantitate is null or k.unitate is null),
    'creme_fara_reteta', (select coalesce(jsonb_agg(m.nume order by m.nume), '[]') from public.prod_semi m where m.randament_cantitate is null or not exists (select 1 from public.prod_semi_ingrediente i where i.semi = m.cod) or exists (select 1 from public.prod_semi_ingrediente i where i.semi = m.cod and (i.cantitate is null or i.unitate is null))),
    'ingrediente_fara_sursa', (select coalesce(jsonb_agg(distinct g.nume), '[]') from public.prod_ingrediente g join public.prod_semi_ingrediente i on i.ingredient = g.cod where g.sursa is null),
    'cu_sectii_puse_de_mana', (select count(distinct o.user_id) from public.cmd_sectii_oameni o where public.prod_rolul(o.user_id) = 'artizan')) into r;
  return r;
end $function$;
revoke all on function public.productie_stare() from public, anon, authenticated, service_role;
grant execute on function public.productie_stare() to authenticated, service_role;

reset search_path;
reset check_function_bodies;
