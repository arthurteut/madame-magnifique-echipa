-- Pontaj cu GPS, ture fără pontaj, zile închise în agendă
-- Reconstituită din structura bazei live (citire, 29 decembrie 2026). Conține doar structură, fără date.
-- ATENȚIE: pe baza live aceste obiecte există deja. Fișierul se rulează numai pe o bază nouă, după 0056.
do $garda$ begin
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    if exists (select 1 from supabase_migrations.schema_migrations where version = '20261224010304') then
      raise exception 'Structura din 0060_pontaj_gps există deja în această bază. Nu se rulează aici.';
    end if;
  end if;
end $garda$;
set check_function_bodies = off;
set search_path = public, extensions;

CREATE OR REPLACE FUNCTION public.agenda_inchis(p_space text, p_zi date)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v text;
begin
  if to_regclass('horeca.zile_program') is null then return false; end if;
  begin
    select z.stare into v from horeca.locatii l join horeca.zile_program z on z.organization_id = l.organization_id and (z.locatie_id is null or z.locatie_id = l.id)
      where l.portal_space_id = p_space and z.zi = p_zi order by z.locatie_id nulls last limit 1;
  exception when others then
    raise warning 'agenda_inchis %, %: %', p_space, p_zi, sqlerrm; v := null;
  end;
  return coalesce(v = 'inchis', false);
end $function$;
revoke all on function public.agenda_inchis(p_space text, p_zi date) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.geo_check_in(p_org uuid, p_lat double precision, p_lng double precision, p_acuratete double precision, p_locatie text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare a bigint := horeca.angajatul_meu(p_org); loc text := p_locatie; candidati text[]; s horeca.employee_shifts;
begin
  if a is null then raise exception 'Contul nu este angajat activ aici.'; end if;
  if horeca.are_portal(p_org) then raise exception 'Pontajul se face scanând codul QR din locație.'; end if;
  if exists (select 1 from horeca.employee_shifts where organization_id = p_org and angajat_id = a and check_out_at is null and status <> 'respins') then raise exception 'Ai deja o tură deschisă. Fă întâi check-out.'; end if;
  if loc is null then
    select coalesce(array_agg(l.id order by l.id), '{}') into candidati from horeca.locatii l cross join lateral horeca.verifica_gps(p_org, l.id, p_lat, p_lng, p_acuratete) g
    where l.organization_id = p_org and l.activa and l.tip in ('magazin','laborator') and g.in_zona;
    -- magazin și laborator la aceeași adresă: GPS-ul nu le poate deosebi, omul alege
    if cardinality(candidati) <> 1 then return jsonb_build_object('stare', case when cardinality(candidati) = 0 then 'nicio_locatie' else 'alege_locatia' end, 'locatii', candidati); end if;
    loc := candidati[1];
  end if;
  if not exists (select 1 from horeca.locatii where organization_id = p_org and id = loc and activa and tip in ('magazin','laborator')) then raise exception 'Locație necunoscută.'; end if;
  s := horeca.inregistreaza_intrare(p_org, a, loc, p_lat, p_lng, p_acuratete, false);
  return jsonb_build_object('stare', s.status, 'locatie', loc, 'ora', s.check_in_at, 'motiv', s.motiv_status);
end $function$;
revoke all on function public.geo_check_in(p_org uuid, p_lat double precision, p_lng double precision, p_acuratete double precision, p_locatie text) from public, anon, authenticated, service_role;
grant execute on function public.geo_check_in(p_org uuid, p_lat double precision, p_lng double precision, p_acuratete double precision, p_locatie text) to authenticated;

CREATE OR REPLACE FUNCTION public.geo_check_out(p_org uuid, p_lat double precision, p_lng double precision, p_acuratete double precision)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare a bigint := horeca.angajatul_meu(p_org); s horeca.employee_shifts;
begin
  if a is null then raise exception 'Contul nu este angajat activ aici.'; end if;
  if horeca.are_portal(p_org) then raise exception 'Pontajul se face scanând codul QR din locație.'; end if;
  s := horeca.inregistreaza_iesire(p_org, a, p_lat, p_lng, p_acuratete);
  return jsonb_build_object('stare', s.status, 'locatie', s.locatie_id, 'intrare', s.check_in_at, 'iesire', s.check_out_at, 'motiv', s.motiv_status);
end $function$;
revoke all on function public.geo_check_out(p_org uuid, p_lat double precision, p_lng double precision, p_acuratete double precision) from public, anon, authenticated, service_role;
grant execute on function public.geo_check_out(p_org uuid, p_lat double precision, p_lng double precision, p_acuratete double precision) to authenticated;

CREATE OR REPLACE FUNCTION public.geo_decide(p_org uuid, p_id bigint, p_accepta boolean, p_motiv text, p_iesire timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s horeca.employee_shifts;
begin
  select * into s from horeca.employee_shifts where organization_id = p_org and id = p_id for update;
  if not found or not horeca.vede_locatia(p_org, s.locatie_id) then raise exception 'Nu ai acces la această tură.'; end if;
  -- și un angajat dezactivat rămâne aceeași persoană
  if exists (select 1 from horeca.angajati g where g.organization_id = p_org and g.id = s.angajat_id and g.user_id = (select auth.uid())) and not horeca.are_rol(p_org, array['owner']) then raise exception 'Nu îți poți aproba propria tură.'; end if;
  if s.status <> 'de_verificat' and s.check_out_at is not null and s.check_out_at - s.check_in_at <= horeca.tura_maxima(p_org) and not horeca.are_rol(p_org, array['owner','finance']) then
    raise exception 'Tura este deja hotărâtă. O poate schimba doar conducerea.'; end if;
  if length(trim(coalesce(p_motiv, ''))) < 3 then raise exception 'Scrie motivul deciziei.'; end if;
  if p_iesire is not null and (p_iesire > now() or p_iesire < s.check_in_at) then raise exception 'Ora de ieșire nu este corectă.'; end if;
  if p_accepta and coalesce(p_iesire, s.check_out_at) is null then raise exception 'Tura nu are oră de ieșire. Completeaz-o.'; end if;
  if p_accepta and coalesce(p_iesire, s.check_out_at) - s.check_in_at > horeca.tura_maxima(p_org) then raise exception 'Tura este mai lungă decât maximul permis. Completează ora reală de ieșire.'; end if;
  update horeca.employee_shifts set status = case when p_accepta then 'valid' else 'respins' end, check_out_at = coalesce(p_iesire, check_out_at),
    motiv_status = left(trim(both ' ·' from motiv_status || case when p_iesire is distinct from s.check_out_at and p_iesire is not null and s.check_out_at is not null
      then ' · ieșirea era ' || to_char(s.check_out_at at time zone 'Europe/Bucharest', 'DD.MM HH24:MI') else '' end || ' · decizie: ' || trim(p_motiv)), 600), decis_de = (select auth.uid()), decis_la = now()
  where organization_id = p_org and id = p_id returning * into s;
  return jsonb_build_object('id', s.id, 'stare', s.status);
end $function$;
revoke all on function public.geo_decide(p_org uuid, p_id bigint, p_accepta boolean, p_motiv text, p_iesire timestamp with time zone) from public, anon, authenticated, service_role;
grant execute on function public.geo_decide(p_org uuid, p_id bigint, p_accepta boolean, p_motiv text, p_iesire timestamp with time zone) to authenticated;

CREATE OR REPLACE FUNCTION public.geo_seteaza_zona(p_org uuid, p_locatie text, p_lat double precision, p_lng double precision, p_acuratete double precision, p_raza integer DEFAULT 80)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not horeca.are_rol(p_org, array['owner']) then raise exception 'Doar owner-ul poate muta zona de pontaj.'; end if;
  if p_lat is null or p_lng is null or not (p_lat between -90 and 90 and p_lng between -180 and 180) then raise exception 'Poziție invalidă.'; end if;
  if p_acuratete is null or not (p_acuratete between 0 and 30) then raise exception 'Semnal prea slab pentru centrul zonei. Ieși în fața ușii și încearcă din nou.'; end if;
  update horeca.locatii set geofence = extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography, raza_m = p_raza where organization_id = p_org and id = p_locatie;
  if not found then raise exception 'Locație necunoscută.'; end if;
end $function$;
revoke all on function public.geo_seteaza_zona(p_org uuid, p_locatie text, p_lat double precision, p_lng double precision, p_acuratete double precision, p_raza integer) from public, anon, authenticated, service_role;
grant execute on function public.geo_seteaza_zona(p_org uuid, p_locatie text, p_lat double precision, p_lng double precision, p_acuratete double precision, p_raza integer) to authenticated;

CREATE OR REPLACE FUNCTION public.pontaj_departament(p_rol text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case when p_rol in ('BAR','V','VT','RL','PP + B') then 'magazine' when p_rol in ('BRT','PBR') then 'brutarie'
              when p_rol in ('PCF','PPT','PBP') then 'cofetarie' when p_rol = 'LOG' then 'logistica' else 'regie' end
$function$;
revoke all on function public.pontaj_departament(p_rol text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.pontaj_geo_de_verificat()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'org', s.organization_id, 'nume', public.nume_om(a.user_id), 'loc', l.nume, 'intrare', s.check_in_at, 'iesire', s.check_out_at,
      'cere_iesire', s.check_out_at is null or s.check_out_at - s.check_in_at > horeca.tura_maxima(s.organization_id),
      'motiv', s.motiv_status) order by s.check_in_at desc), '[]'::jsonb)
  from horeca.employee_shifts s join horeca.angajati a on a.organization_id = s.organization_id and a.id = s.angajat_id join horeca.locatii l on l.organization_id = s.organization_id and l.id = s.locatie_id
  where public.is_member() and horeca.vede_locatia(s.organization_id, s.locatie_id)
    and s.status <> 'respins'
    -- P&L-ul nu numără turele mai lungi decât maximul, deci și ele au nevoie de o decizie
    and (s.status = 'de_verificat' and s.check_out_at is not null or coalesce(s.check_out_at, now()) - s.check_in_at > horeca.tura_maxima(s.organization_id))
$function$;
revoke all on function public.pontaj_geo_de_verificat() from public, anon, authenticated, service_role;
grant execute on function public.pontaj_geo_de_verificat() to authenticated;

CREATE OR REPLACE FUNCTION public.pontaj_geo_decis()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid; sp text; ce text := case when new.status = 'valid' then 'acceptată' else 'respinsă' end;
begin
  if not horeca.are_portal(new.organization_id) then return new; end if;   -- declanșatorul vede turele tuturor firmelor; notificările și jurnalul sunt doar ale portalului
  select user_id into u from horeca.angajati where organization_id = new.organization_id and id = new.angajat_id;
  select portal_space_id into sp from horeca.locatii where organization_id = new.organization_id and id = new.locatie_id;
  if u is distinct from new.decis_de and exists (select 1 from public.profiles where user_id = u) then
    insert into public.notifications (user_id, kind, title, body, url, space_id)
    values (u, 'important', 'Tura din ' || to_char(new.check_in_at at time zone 'Europe/Bucharest', 'DD.MM') || ' a fost ' || ce, left(new.motiv_status, 400), '#/tura', sp);
  end if;
  -- ora de ieșire completată de manager închide și pontajul din portal; altfel omul nu s-ar mai putea ponta în altă parte
  if new.portal_clocking_id is not null and new.check_out_at is not null and new.check_out_at is distinct from old.check_out_at then
    update public.clockings set clock_out = new.check_out_at where id = new.portal_clocking_id and space_id = sp;
  end if;
  perform public.act(new.decis_de, sp, 'pontaj', 'a marcat ca ' || ce || ' tura lui ' || coalesce(public.nume_om(u), '?') || ' din ' || to_char(new.check_in_at at time zone 'Europe/Bucharest', 'DD.MM'), '#/pontaje');
  return new;
end $function$;
revoke all on function public.pontaj_geo_decis() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.pontaj_geo_locatii()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('org', l.organization_id, 'id', l.id, 'nume', l.nume, 'are_zona', l.geofence is not null) order by l.nume), '[]'::jsonb)
  from horeca.locatii l where l.portal_space_id is not null and l.activa and l.tip <> 'b2b' and horeca.are_rol(l.organization_id, array['owner'])
$function$;
revoke all on function public.pontaj_geo_locatii() from public, anon, authenticated, service_role;
grant execute on function public.pontaj_geo_locatii() to authenticated;

CREATE OR REPLACE FUNCTION public.pontaj_iesire_geo(p_space text, p_token text, p_lat double precision, p_lng double precision, p_acc double precision)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare c public.clockings; s horeca.employee_shifts;
begin
  perform set_config('horeca.gps', case when p_lat is null then '' else jsonb_build_object('lat', p_lat, 'lng', p_lng, 'acc', p_acc)::text end, true);
  c := public.pontaj_iesire(p_space, p_token);
  perform set_config('horeca.gps', '', true);
  select * into s from horeca.employee_shifts where portal_clocking_id = c.id limit 1;
  return to_jsonb(c) || jsonb_build_object('geo', coalesce(s.status, 'de_verificat'), 'geo_motiv', coalesce(s.motiv_status, ''));
end $function$;
revoke all on function public.pontaj_iesire_geo(p_space text, p_token text, p_lat double precision, p_lng double precision, p_acc double precision) from public, anon, authenticated, service_role;
grant execute on function public.pontaj_iesire_geo(p_space text, p_token text, p_lat double precision, p_lng double precision, p_acc double precision) to authenticated;

CREATE OR REPLACE FUNCTION public.pontaj_in_pl()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare l horeca.locatii; a bigint; g jsonb := nullif(current_setting('horeca.gps', true), '')::jsonb;
begin
  begin
    if tg_op = 'DELETE' then
      -- contul șters definitiv nu șterge și orele muncite: ele rămân în P&L, fără legătură cu persoana
      if not exists (select 1 from public.profiles where user_id = old.user_id) or not exists (select 1 from auth.users where id = old.user_id) then
        update horeca.employee_shifts set portal_clocking_id = null where portal_clocking_id = old.id;
        return old;
      end if;
      delete from horeca.employee_shifts s using horeca.locatii x where s.portal_clocking_id = old.id and x.organization_id = s.organization_id and x.portal_space_id = old.space_id;
      return old;
    end if;
    select * into l from horeca.locatii where portal_space_id = new.space_id limit 1;
    if not found then return new; end if;
    if tg_op = 'INSERT' then
      insert into horeca.angajati (organization_id, user_id, departament)
      select l.organization_id, p.user_id, public.pontaj_departament(p.role_code) from public.profiles p where p.user_id = new.user_id on conflict (organization_id, user_id) do nothing;
      select id into a from horeca.angajati where organization_id = l.organization_id and user_id = new.user_id;
      perform horeca.inregistreaza_intrare(l.organization_id, a, l.id, (g->>'lat')::float8, (g->>'lng')::float8, (g->>'acc')::float8, true, new.id);
    elsif old.clock_out is null and new.clock_out = now() and new.clock_in = old.clock_in and new.space_id = old.space_id then
      select angajat_id into a from horeca.employee_shifts where organization_id = l.organization_id and portal_clocking_id = new.id and check_out_at is null and status <> 'respins';
      if found then perform horeca.inregistreaza_iesire(l.organization_id, a, (g->>'lat')::float8, (g->>'lng')::float8, (g->>'acc')::float8); end if;
    elsif (old.clock_in, old.clock_out, old.space_id) is distinct from (new.clock_in, new.clock_out, new.space_id) then
      -- corectură făcută de conducere în pontaj
      update horeca.employee_shifts set check_in_at = new.clock_in, check_out_at = new.clock_out, locatie_id = l.id, motiv_status = left(trim(both ' ·' from motiv_status || ' · corectat în pontaj'), 600)
      where organization_id = l.organization_id and portal_clocking_id = new.id and (check_in_at, check_out_at, locatie_id) is distinct from (new.clock_in, new.clock_out, l.id);
    end if;
  exception when others then
    raise warning 'pontaj_in_pl: %', sqlerrm;                      -- P&L-ul nu are voie să oprească pontajul; tura se recuperează cu horeca.recupereaza_pontaj()
  end;
  return new;
end $function$;
revoke all on function public.pontaj_in_pl() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.pontaj_intrare_geo(p_space text, p_token text, p_lat double precision, p_lng double precision, p_acc double precision)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare c public.clockings; s horeca.employee_shifts;
begin
  perform set_config('horeca.gps', case when p_lat is null then '' else jsonb_build_object('lat', p_lat, 'lng', p_lng, 'acc', p_acc)::text end, true);
  c := public.pontaj_intrare(p_space, p_token);
  perform set_config('horeca.gps', '', true);
  select * into s from horeca.employee_shifts where portal_clocking_id = c.id limit 1;
  return to_jsonb(c) || jsonb_build_object('geo', coalesce(s.status, 'de_verificat'), 'geo_motiv', coalesce(s.motiv_status, ''));
end $function$;
revoke all on function public.pontaj_intrare_geo(p_space text, p_token text, p_lat double precision, p_lng double precision, p_acc double precision) from public, anon, authenticated, service_role;
grant execute on function public.pontaj_intrare_geo(p_space text, p_token text, p_lat double precision, p_lng double precision, p_acc double precision) to authenticated;

CREATE OR REPLACE FUNCTION public.pontaj_sincron_acces()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid := case when tg_op = 'DELETE' then old.user_id else new.user_id end; o uuid; p public.profiles; r text;
begin
  select organization_id into o from horeca.locatii where portal_space_id is not null limit 1;
  select * into p from public.profiles where user_id = u;
  if o is null or p.user_id is null then return null; end if;
  r := case when p.role_code in ('GM','ADM') then 'owner' when p.role_code in ('AE','EC') then 'finance' when p.role_code = 'RL' then 'manager' end;
  if p.active and r is not null then
    insert into horeca.organization_members (organization_id, user_id, rol, locatii, activ)
    values (o, u, r, coalesce((select array_agg(l.id) from public.profile_spaces s join horeca.locatii l on l.organization_id = o and l.portal_space_id = s.space_id where s.user_id = u), '{}'), true)
    on conflict (organization_id, user_id) do update set rol = excluded.rol, locatii = excluded.locatii, activ = true;
  else
    update horeca.organization_members set activ = false where organization_id = o and user_id = u;
  end if;
  if tg_table_name = 'profiles' and tg_op = 'UPDATE' then
    if new.role_code is distinct from old.role_code then  -- valabil de la următoarea tură; turele vechi își păstrează departamentul
      update horeca.employee_shifts s set departament = a.departament from horeca.angajati a
      where a.organization_id = o and a.user_id = u and s.organization_id = o and s.angajat_id = a.id and s.departament is null;
      update horeca.angajati set departament = public.pontaj_departament(new.role_code) where organization_id = o and user_id = u;
    end if;
  end if;
  return null;
end $function$;
revoke all on function public.pontaj_sincron_acces() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.shifts_fara_pontaj_pazit()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if auth.uid() is not null then raise exception 'O tură fără pontaj nu se poate pune și nu se poate schimba din portal.' using errcode = '42501'; end if;
  return new;
end $function$;
revoke all on function public.shifts_fara_pontaj_pazit() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.ture_fara_pontaj(p_space text, p_zi date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('nota', y.note, 'program', y.program, 'oameni', y.oameni) order by y.program, y.note), '[]') from (
    select t.note, to_char(t.starts, 'HH24:MI') || '–' || to_char(t.ends, 'HH24:MI') as program, count(*) as oameni from public.shifts t
    where t.space_id = p_space and t.day = p_zi and (to_jsonb(t) ->> 'fara_pontaj')::boolean group by 1, 2) y
$function$;
revoke all on function public.ture_fara_pontaj(p_space text, p_zi date) from public, anon, authenticated, service_role;
grant execute on function public.ture_fara_pontaj(p_space text, p_zi date) to service_role;

reset search_path;
reset check_function_bodies;
