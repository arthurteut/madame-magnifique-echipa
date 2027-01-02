-- Schema horeca: funcțiile de date, control și alerte
-- Reconstituită din structura bazei live (citire, 29 decembrie 2026). Conține doar structură, fără date.
-- ATENȚIE: pe baza live aceste obiecte există deja. Fișierul se rulează numai pe o bază nouă, după 0056.
do $garda$ begin
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    if exists (select 1 from supabase_migrations.schema_migrations where version = '20261224010304') then
      raise exception 'Structura din 0059_horeca_functii există deja în această bază. Nu se rulează aici.';
    end if;
  end if;
end $garda$;
set check_function_bodies = off;
set search_path = public, extensions;

CREATE OR REPLACE FUNCTION horeca.acces_serviciu(p_slug text DEFAULT 'madame-magnifique'::text)
 RETURNS TABLE(unde text, nume text, valoare text)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare o uuid; parola text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''); t_ingest text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  t_aprobare text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''); t_vapi text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
begin
  select id into o from horeca.organizations where slug = p_slug and activa;
  if o is null then raise exception 'Organizație inexistentă sau inactivă: %', p_slug; end if;
  execute format('alter role horeca_service with login password %L', parola);
  update horeca.api_tokens set activ = false where organization_id = o and activ;
  insert into horeca.api_tokens (organization_id, sha256, rol)
  values (o, encode(sha256(convert_to(t_ingest, 'UTF8')), 'hex'), 'ingest'), (o, encode(sha256(convert_to(t_aprobare, 'UTF8')), 'hex'), 'aprobare');
  return query values
    ('Serviciu', 'parola pentru DATABASE_URL', parola),
    ('n8n', 'HoReCa ingest', 'Bearer ' || t_ingest),
    ('n8n', 'HoReCa aprobare', 'Bearer ' || t_aprobare),
    ('n8n', 'Vapi webhook', 'Bearer ' || t_vapi),
    ('Vapi', 'Token (Server Configuration)', t_vapi);
end $function$;
revoke all on function horeca.acces_serviciu(p_slug text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.actiune_externa_permisa(p_org uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select coalesce((select p.valoare = 0 from horeca.parametri p where p.organization_id = p_org and p.cod = 'mod_test' and p.valabil_de_la <= current_date order by p.valabil_de_la desc limit 1), false);
$function$;
revoke all on function horeca.actiune_externa_permisa(p_org uuid) from public, anon, authenticated, service_role;
grant execute on function horeca.actiune_externa_permisa(p_org uuid) to authenticated, horeca_service, service_role;

CREATE OR REPLACE FUNCTION horeca.alerte_memento(p_org uuid, p_acum timestamp with time zone)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare f record; oameni uuid[]; n int := 0; minute interval;
begin
  minute := make_interval(mins => horeca.parametru(p_org, 'alerta_push_min', (select (p_acum at time zone o.fus_orar)::date from horeca.organizations o where o.id = p_org), 10)::int);
  for f in
    with pasi as (select p.*, l.nume, l.fus from horeca.checklist_pasi(p_org, p_acum) p join horeca.checklist_locatii(p_org, p_acum) l using (locatie_id))
    select distinct on (p.locatie_id, p.cheie) p.*, (select count(*) from pasi q where q.locatie_id = p.locatie_id and q.cheie = p.cheie and q.termen = p.termen and q.status is null) as ramasi
    from pasi p where p.status is null and p.termen > p_acum order by p.locatie_id, p.cheie, p.termen, p.idx
  loop
    continue when f.termen > p_acum + minute;
    -- fișa locației: cine deschide sau închide azi; dacă nu este pontat, toți cei pontați. Fișa unui rol: doar rolul ei.
    select case when f.rol <> '' then array_agg(distinct c.user_id) filter (where f.rol in (select public.rolurile_omului(c.user_id)))
                else coalesce(array_agg(distinct c.user_id) filter (where f.fel in ('deschidere','inchidere') and exists (select 1 from public.shifts t where t.user_id = c.user_id and t.space_id = f.space_id and t.day = f.zi and case f.fel when 'deschidere' then t.opens else t.closes end)), array_agg(distinct c.user_id)) end
      into oameni from public.clockings c join public.profiles p on p.user_id = c.user_id and p.active
      where c.space_id = f.space_id and c.clock_in >= f.zi::timestamp at time zone f.fus and c.clock_in <= p_acum and (c.clock_out is null or c.clock_out > p_acum);
    if oameni is null or not public.o_data('pas-aproape:' || f.space_id || ':' || f.cheie || ':' || to_char(f.termen at time zone f.fus, 'YYYY-MM-DD HH24:MI')) then continue; end if;
    insert into public.notifications (user_id, kind, title, body, url, space_id)
    select o, 'memento', f.nume || ': termen la ' || to_char(f.termen at time zone f.fus, 'HH24:MI'),
      'Urmează: „' || left(f.t, 140) || case when length(f.t) > 140 then '…' else '' end || '”' || case when f.ramasi > 1 then '. Până la termen mai sunt ' || f.ramasi || ' pași.' else '.' end, '#/acum', f.space_id
    from unnest(oameni) o;
    n := n + cardinality(oameni);
  end loop;
  return n;
end $function$;
revoke all on function horeca.alerte_memento(p_org uuid, p_acum timestamp with time zone) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.alerte_verifica(p_acum timestamp with time zone DEFAULT now())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare o uuid := horeca.org_curenta(); s jsonb; a jsonb; nou boolean; noi int := 0; vechi timestamptz;
begin
  if o is null then raise exception 'Organizație necunoscută'; end if;
  perform pg_advisory_xact_lock(hashtextextended('alerte ' || o, 0));
  s := horeca.checklist_stare_org(o, p_acum);
  if not (s ->> 'disponibil')::boolean then return s || jsonb_build_object('notificari', 0, 'alerte_noi', 0); end if;
  -- închisă numai când problema a dispărut, nu când a trecut fereastra de apel
  update horeca.alerte_checklist x set rezolvata_la = p_acum where x.organization_id = o and x.zi = (s ->> 'zi')::date and x.rezolvata_la is null and not exists (select 1 from jsonb_array_elements(s -> 'alerte') e where e ->> 'cheie' = x.cheie);
  for a in select e from jsonb_array_elements(s -> 'alerte') e where (e ->> 'in_timp')::boolean loop
    select x.rezolvata_la into vechi from horeca.alerte_checklist x where x.organization_id = o and x.zi = (s ->> 'zi')::date and x.cheie = a ->> 'cheie';
    insert into horeca.alerte_checklist as x (organization_id, locatie_id, zi, cod, cheie, gravitate, titlu, date, detectata_la)
    values (o, a ->> 'locatie_id', (s ->> 'zi')::date, a ->> 'cod', a ->> 'cheie', a ->> 'gravitate', a ->> 'titlu', a -> 'date', p_acum)
    on conflict (organization_id, zi, cheie) do update set titlu = excluded.titlu, date = excluded.date, rezolvata_la = null returning x.xmax = 0 into nou;
    -- pas corectat, apoi notat din nou în neregulă: problemă nouă, deci se anunță și se sună din nou, în limita plafonului
    if vechi is not null and a ->> 'cod' = 'NECONFORMITATE_CRITICA' then
      nou := true;
      update horeca.alerte_checklist x set detectata_la = p_acum, apel_la = null, apel_payload_id = null, apel_incercari = 0, email_la = null where x.organization_id = o and x.zi = (s ->> 'zi')::date and x.cheie = a ->> 'cheie';
    end if;
    if nou then
      noi := noi + 1;
      if a ->> 'gravitate' = 'rosu' then
        perform public.anunta_conducerea(null, 'Alertă roșie · ' || (a ->> 'titlu'), coalesce('Pas: „' || (a -> 'date' ->> 'pas') || '”. ', '') || 'Ia legătura cu locația acum.', '#/echipa', a ->> 'space_id');
      end if;
    end if;
  end loop;
  return s || jsonb_build_object('notificari', horeca.alerte_memento(o, p_acum), 'alerte_noi', noi);
end $function$;
revoke all on function horeca.alerte_verifica(p_acum timestamp with time zone) from public, anon, authenticated, service_role;
grant execute on function horeca.alerte_verifica(p_acum timestamp with time zone) to horeca_service;

CREATE OR REPLACE FUNCTION horeca.angajatul_meu(p_org uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select a.id from horeca.angajati a join horeca.organizations o on o.id = a.organization_id
  where a.organization_id = p_org and a.user_id = (select auth.uid()) and a.activ and o.activa
$function$;
revoke all on function horeca.angajatul_meu(p_org uuid) from public, anon, authenticated, service_role;
grant execute on function horeca.angajatul_meu(p_org uuid) to authenticated;

CREATE OR REPLACE FUNCTION horeca.anunta_decizia(p_org uuid, p_agent text, p_semnal jsonb, p_constatare jsonb, p_titlu text, p_text text, p_nota text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare n int; sp text := (select portal_space_id from horeca.locatii where organization_id = p_org and id = p_semnal->>'locatie');
  cine text := coalesce(p_constatare->>'responsabil', case p_agent when 'supply_chain' then 'achizitii' when 'inventory_fraud' then 'manager_locatie' else 'proprietar' end);
begin
  insert into public.notifications (user_id, kind, title, body, url)
  select p.user_id, 'important', left('Decizie: ' || p_titlu, 200),
    -- cifrele din P&L nu ajung la cine nu are acces la P&L
    left(case when p_agent <> 'cfo' or p.role_code = 'GM' then concat_ws(' · ', nullif(p_text, ''), nullif(p_nota, '')) else coalesce(nullif(p_nota, ''), 'Vorbește cu conducerea pentru detalii.') end, 400), '#/acum'
  from public.profiles p
  where p.active and p.user_id is distinct from auth.uid() and case cine
    when 'manager_locatie' then sp is not null and p.role_code in ('RL','SP') and exists (select 1 from public.profile_spaces s where s.user_id = p.user_id and s.space_id = sp)
    when 'sef_productie' then p.role_code = 'DP' or p.role_code = 'SP' and (sp is null or exists (select 1 from public.profile_spaces s where s.user_id = p.user_id and s.space_id = sp))
    when 'achizitii' then p.role_code in ('GD','DP')
    when 'contabil' then p.role_code = 'EC'
    else p.role_code = 'GM' end;
  get diagnostics n = row_count; return n;
end $function$;
revoke all on function horeca.anunta_decizia(p_org uuid, p_agent text, p_semnal jsonb, p_constatare jsonb, p_titlu text, p_text text, p_nota text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.apara_portalul()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if current_user in ('authenticated','anon') and new.portal_space_id is not null and (tg_op = 'INSERT' or new.portal_space_id is distinct from old.portal_space_id)
     and not exists (select 1 from horeca.locatii x where x.organization_id = new.organization_id and x.id = new.id and x.portal_space_id = new.portal_space_id) then
    raise exception 'Legătura cu portalul se schimbă doar de administrator.';
  end if;
  return new;
end $function$;
revoke all on function horeca.apara_portalul() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.are_portal(p_org uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (select 1 from horeca.locatii where organization_id = p_org and portal_space_id is not null)
$function$;
revoke all on function horeca.are_portal(p_org uuid) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.are_rol(p_org uuid, p_roluri text[])
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (select 1 from horeca.organization_members m join horeca.organizations o on o.id = m.organization_id
                 where m.organization_id = p_org and m.user_id = (select auth.uid()) and m.activ and o.activa and m.rol = any (p_roluri))
$function$;
revoke all on function horeca.are_rol(p_org uuid, p_roluri text[]) from public, anon, authenticated, service_role;
grant execute on function horeca.are_rol(p_org uuid, p_roluri text[]) to authenticated;

CREATE OR REPLACE FUNCTION horeca.arh_doar_omul_aproba()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if current_user = 'horeca_service' and (
       new.stare in ('aprobat','trimis_extern')
       or new.pret_oferta is distinct from old.pret_oferta
       or new.aprobat_de is distinct from old.aprobat_de) then
    raise exception 'Nivel Roșu: aprobarea, prețul ofertei și trimiterea externă le hotărăște doar fondatorul.';
  end if;
  return new;
end $function$;
revoke all on function horeca.arh_doar_omul_aproba() from public, anon, authenticated, service_role;
grant execute on function horeca.arh_doar_omul_aproba() to public;

CREATE OR REPLACE FUNCTION horeca.avertismente(p_agent text DEFAULT NULL::text, p_cate integer DEFAULT 12)
 RETURNS SETOF horeca.error_decision_log
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select * from horeca.error_decision_log e
  where e.status in ('regula_activa', 'deschis') and (p_agent is null or e.agent_sursa = p_agent or e.status = 'deschis')
  order by (e.agent_sursa = p_agent) desc nulls last, (e.status = 'deschis') desc, e.id desc
  limit greatest(1, least(p_cate, 50));
$function$;
revoke all on function horeca.avertismente(p_agent text, p_cate integer) from public, anon, authenticated, service_role;
grant execute on function horeca.avertismente(p_agent text, p_cate integer) to authenticated, horeca_service, service_role;

CREATE OR REPLACE FUNCTION horeca.bon_de_corectie()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r jsonb; n int;
begin
  if new.semnatura = 'gesto-mcp' then return null; end if;       -- citirea automată din Gesto nu o repară contabila
  if new.status in ('carantina','respins') and jsonb_typeof(new.raport_validare->'erori') = 'array' then
    -- erorile pe rând sunt obiecte {rand, motive}; cele de fișier (ilizibil, coloane lipsă) sunt texte. Aceeași greșeală pe mai multe rânduri este un singur rând pe bon.
    with e as (select x.e->>'rand' rand, horeca.motiv_fara_sume(m) ce from jsonb_array_elements(new.raport_validare->'erori') x(e),
        jsonb_array_elements_text(case when jsonb_typeof(x.e->'motive') = 'array' then x.e->'motive' when jsonb_typeof(x.e) = 'string' then jsonb_build_array(x.e) else '[]' end) m),
      g as (select ce, count(*) c, array_agg(rand order by rand::int) filter (where rand is not null) rr, row_number() over (order by count(*) desc, ce) k from e group by ce)
    select jsonb_agg(left(case when rr is null then ce else case when cardinality(rr) = 1 then 'Rândul ' else 'Rândurile ' end || array_to_string(rr[1:5], ', ') || case when cardinality(rr) > 5 then format(' și încă %s', cardinality(rr) - 5) else '' end || ': ' || ce end, 300) order by k) filter (where k <= 3), greatest(count(*) - 3, 0) into r, n from g;
    if r is not null then
      insert into horeca.bonuri_corectie as b (organization_id, locatie_id, raport, sablon, nume_fisier, import_id, de_la, pana_la, randuri, inca) values (new.organization_id, new.locatie_id, new.raport, horeca.sablon_export(new.raport), new.nume_fisier, new.id, new.de_la, new.pana_la, r, n)
      on conflict (organization_id, locatie_id, raport, de_la, pana_la) where rezolvat_la is null do update set randuri = excluded.randuri, inca = excluded.inca, nume_fisier = excluded.nume_fisier, import_id = excluded.import_id;
    end if;
  elsif new.status like 'acceptat%' then
    update horeca.bonuri_corectie b set rezolvat_la = now() where b.organization_id = new.organization_id and b.locatie_id = new.locatie_id and b.raport = new.raport and b.rezolvat_la is null and new.de_la <= b.de_la and new.pana_la >= b.pana_la;
  end if;
  return null;
end $function$;
revoke all on function horeca.bon_de_corectie() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.cauta_cunostinte(p_embedding text, p_tip text DEFAULT NULL::text, p_limita integer DEFAULT 10)
 RETURNS TABLE(id bigint, tip text, titlu text, descriere text, detalii jsonb, media_path text, aparitii integer, status text, apropiere double precision)
 LANGUAGE sql
 STABLE
 SET search_path TO 'horeca', 'extensions'
AS $function$
  select k.id, k.tip, k.titlu, k.descriere, k.detalii, k.media_path, k.aparitii, k.status, 1 - (k.embedding <=> p_embedding::vector)
  from cunostinte k where k.embedding is not null and k.status <> 'respins' and (p_tip is null or k.tip = p_tip)
  order by k.embedding <=> p_embedding::vector limit least(greatest(p_limita, 1), 50)
$function$;
revoke all on function horeca.cauta_cunostinte(p_embedding text, p_tip text, p_limita integer) from public, anon, authenticated, service_role;
grant execute on function horeca.cauta_cunostinte(p_embedding text, p_tip text, p_limita integer) to authenticated, horeca_service;

CREATE OR REPLACE FUNCTION horeca.checklist_locatii(p_org uuid, p_acum timestamp with time zone)
 RETURNS TABLE(locatie_id text, nume text, tip text, space_id text, zi date, fus text, deschide timestamp with time zone, inchide timestamp with time zone, inchisa boolean, motiv text, zona_gps boolean, pontaj text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  return query
  select l.id, l.nume, l.tip, l.portal_space_id, d.zi, o.fus_orar, (d.zi + h.opens) at time zone o.fus_orar, (d.zi + h.closes) at time zone o.fus_orar,
    h.opens is null or x.inchisa, case when h.opens is null then 'fara_program' when x.inchisa then coalesce(e.stare, 'inchis') end, l.geofence is not null,
    coalesce((select case when bool_or(coalesce(s.in_in_zona, false) or s.decis_la is not null and s.status = 'valid') then 'gps' else 'qr' end   -- o tură acceptată de manager este tot o confirmare
      from public.clockings c left join horeca.employee_shifts s on s.organization_id = p_org and s.portal_clocking_id = c.id
      where c.space_id = l.portal_space_id and c.clock_in >= d.zi::timestamp at time zone o.fus_orar and c.clock_in <= p_acum and (c.clock_out is null or c.clock_out > p_acum) having count(*) > 0), 'niciunul')
  from horeca.organizations o cross join lateral (select (p_acum at time zone o.fus_orar)::date as zi) d
  join horeca.locatii l on l.organization_id = o.id and l.activa and l.portal_space_id is not null and l.tip in ('magazin','laborator')
  left join public.space_hours h on h.space_id = l.portal_space_id and h.weekday = extract(isodow from d.zi)
  left join lateral (select z.stare from horeca.zile_program z where z.organization_id = p_org and z.zi = d.zi and (z.locatie_id is null or z.locatie_id = l.id) order by z.locatie_id nulls last limit 1) e on true
  cross join lateral (select coalesce(e.stare = 'inchis' or e.stare = 'propus' and not exists (select 1 from public.shifts t where t.space_id = l.portal_space_id and t.day = d.zi), false)
      or e.stare is distinct from 'deschis' and extract(isodow from d.zi)::int = any (l.zile_inchise) as inchisa) x
  where o.id = p_org;
end $function$;
revoke all on function horeca.checklist_locatii(p_org uuid, p_acum timestamp with time zone) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.checklist_pasi(p_org uuid, p_acum timestamp with time zone)
 RETURNS TABLE(locatie_id text, space_id text, zi date, cheie text, fel text, rol text, titlu text, run_id bigint, idx integer, t text, tip text, u text, termen timestamp with time zone, termen_fisa timestamp with time zone, status text, val text, la timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  return query
  with loc as (select * from horeca.checklist_locatii(p_org, p_acum) q where not q.inchisa),
  doc as (select l.locatie_id as lid, d.id, d.role_code, d.title, d.body, 'doc:' || d.id as ch, case when d.title || d.source_file ~* '[îi]nchidere' then 'inchidere' when d.title || d.source_file ~* 'deschidere' then 'deschidere' else 'alta' end as f
    from loc l join public.procedure_docs d on d.space_id = l.space_id and d.procedure_code is null),
  run as (select l.locatie_id as lid, r.* from loc l join public.checklist_runs r on r.space_id = l.space_id and r.day = l.zi and r.started_at <= p_acum),
  fisa as (
    select l.*, coalesce(r.cheie, d.ch) as ch, coalesce(d.f, case when r.cheie like 'taskuri-seara:%' then 'inchidere' else 'alta' end) as f, coalesce(d.role_code, nullif(split_part(r.cheie, ':', 2), d.id::text), '') as rl, coalesce(r.title, d.title) as tt, r.id as rid, r.steps, d.body,
      coalesce(r.due_at, case d.f when 'deschidere' then l.deschide when 'inchidere' then l.inchide end) as due
    from (select * from doc where f <> 'alta' and role_code is null or exists (select 1 from run where run.lid = doc.lid and run.cheie = doc.ch)) d full join run r on r.lid = d.lid and r.cheie = d.ch join loc l on l.locatie_id = coalesce(d.lid, r.lid)),
  pas as (
    select f.*, (o.nr - 1)::int as i, coalesce(o.s ->> 't', '') as pt, coalesce(o.s ->> 'tip', 'pas') as pf, coalesce(o.s ->> 'u', '') as pu, substring(o.s ->> 'sec' from '^Ora (([01]?\d|2[0-3]):[0-5]\d)') as ora, case when f.ch like 'taskuri%' then o.s ->> 'sec' end as mom from fisa f cross join lateral jsonb_array_elements(f.steps) with ordinality o (s, nr) where f.rid is not null
    union all select f.*, q.idx, q.t, q.tip, q.u, null, null from fisa f cross join lateral horeca.pasi_din_text(f.body, f.tt) q where f.rid is null)
  select p.locatie_id, p.space_id, p.zi, p.ch, p.f, p.rl, p.tt, p.rid, p.i, p.pt, p.pf, p.pu, coalesce((p.zi + p.ora::time) at time zone p.fus, case when p.mom like 'Înainte de deschidere%' then p.deschide when p.mom like 'Înainte de închidere%' then p.inchide when p.mom ~ '^Cu \d+ de minute înainte de închidere' then p.inchide - make_interval(mins => substring(p.mom from '\d+')::int) end, p.due), p.due, m.status, m.value, m.at
  from pas p left join public.checklist_marks m on m.run_id = p.rid and m.idx = p.i and m.at <= p_acum;
end $function$;
revoke all on function horeca.checklist_pasi(p_org uuid, p_acum timestamp with time zone) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.checklist_stare(p_acum timestamp with time zone DEFAULT now())
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select horeca.checklist_stare_org(horeca.org_curenta(), p_acum)
$function$;
revoke all on function horeca.checklist_stare(p_acum timestamp with time zone) from public, anon, authenticated, service_role;
grant execute on function horeca.checklist_stare(p_acum timestamp with time zone) to horeca_service;

CREATE OR REPLACE FUNCTION horeca.checklist_stare_org(p_org uuid, p_acum timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare z date; tz text; prag interval; prag_pontaj interval; r jsonb;
  fereastra constant interval := interval '3 hours';             -- după atât, telefonul nu mai ajută: problema rămâne în raport
  noapte boolean;
begin
  select o.fus_orar, (p_acum at time zone o.fus_orar)::date, (p_acum at time zone o.fus_orar)::time not between '05:00' and '21:59:59.999999' into tz, z, noapte from horeca.organizations o where o.id = p_org;
  if not horeca.are_portal(p_org) then
    return jsonb_build_object('disponibil', false, 'motiv', 'firma nu are portalul echipei conectat', 'zi', z, 'alerte', '[]'::jsonb, 'completare', '[]'::jsonb, 'lipsuri', '[]'::jsonb);
  end if;
  prag := make_interval(mins => horeca.parametru(p_org, 'alerta_prag_min', z, 15)::int);
  prag_pontaj := make_interval(mins => horeca.parametru(p_org, 'alerta_pontaj_min', z, 15)::int);
  with loc as materialized (select * from horeca.checklist_locatii(p_org, p_acum)),
  pasi as materialized (select p.*, l.nume, l.fus from horeca.checklist_pasi(p_org, p_acum) p join loc l using (locatie_id)),
  critic as materialized (
    select p.*, c.denumire, c.denumire_en, c.confirmat, case when p.termen is distinct from p.termen_fisa then ':' || to_char(p.termen at time zone tz, 'HH24:MI') else '' end as ora from pasi p cross join lateral (
      select k.* from horeca.pasi_critici k where k.organization_id = p_org and k.activ and (k.locatie_id is null or k.locatie_id = p.locatie_id)
        and (k.fel = 'haccp' or p.fel = 'deschidere' and p.rol = '') and case when p.tip = 'valoare' then p.t || ' ' || p.u else p.t end ~* k.tipar_pas order by k.locatie_id nulls last, k.id limit 1) c),
  grade as (
    select p.*, horeca.grade_celsius(p.val) as c, li.min_c, li.max_c, li.id as limita from pasi p left join lateral (
      select k.* from horeca.limite_temperatura k where k.organization_id = p_org and k.confirmat_la is not null and (k.locatie_id is null or k.locatie_id = p.locatie_id) and p.t ~* k.tipar order by k.locatie_id nulls last, k.id limit 1) li on true
    where p.tip = 'valoare' and p.u = '°C'),
  alerte as (
    -- pașii cu ora lor au fiecare alerta lui: cel de dimineață nu îl ascunde pe cel de după-amiază
    select 'PAS_CRITIC_INTARZIAT' as cod, 'PAS_CRITIC_INTARZIAT:' || k.locatie_id || ':' || k.cheie || k.ora as cheie, 'rosu' as gravitate, k.locatie_id, k.space_id, k.nume,
      k.nume || ': ' || min(k.denumire) || ' nefăcută la peste ' || extract(epoch from prag)::int / 60 || ' min după termen' as titlu, min(k.termen) + fereastra >= p_acum as in_timp,
      jsonb_build_object('fisa', min(k.fel), 'titlu_fisa', min(k.titlu), 'inceputa', min(k.run_id) is not null, 'termen', to_char(min(k.termen) at time zone tz, 'HH24:MI'), 'minute', floor(extract(epoch from p_acum - min(k.termen)) / 60)::int,
        'pasi_nefacuti', count(*), 'pas', left((array_agg(k.t order by k.idx))[1], 160), 'denumire', min(k.denumire), 'denumire_en', min(k.denumire_en)) as date
    from critic k where k.status is null and p_acum > k.termen + prag group by k.locatie_id, k.space_id, k.nume, k.cheie, k.ora
    union all
    select 'NECONFORMITATE_CRITICA', 'NECONFORMITATE_CRITICA:' || k.locatie_id || ':' || k.cheie || ':' || k.idx, 'rosu', k.locatie_id, k.space_id, k.nume,
      k.nume || ': ' || k.denumire || ' marcată „nu”', k.la + fereastra >= p_acum,
      jsonb_build_object('fel', 'nefacut', 'fisa', k.fel, 'titlu_fisa', k.titlu, 'pas', left(k.t, 160), 'la', to_char(k.la at time zone tz, 'HH24:MI'), 'denumire', k.denumire, 'denumire_en', k.denumire_en)
    from critic k where k.status = 'nefacut' or k.tip = 'dans' and upper(btrim(k.val)) = 'NU'
    union all
    select 'NECONFORMITATE_CRITICA', 'NECONFORMITATE_CRITICA:' || g.locatie_id || ':' || g.cheie || ':' || g.idx, 'rosu', g.locatie_id, g.space_id, g.nume,
      g.nume || ': ' || replace(g.c::text, '.', ',') || ' °C, în afara limitei confirmate', g.la + fereastra >= p_acum,
      jsonb_build_object('fel', 'temperatura', 'fisa', g.fel, 'titlu_fisa', g.titlu, 'pas', left(g.t, 160), 'la', to_char(g.la at time zone tz, 'HH24:MI'), 'valoare', g.c, 'min', g.min_c, 'max', g.max_c, 'limita_id', g.limita)
    from grade g where g.status = 'facut' and (g.c < g.min_c or g.c > g.max_c)
    union all
    select 'LOCATIE_FARA_PONTAJ', 'LOCATIE_FARA_PONTAJ:' || l.locatie_id, 'rosu', l.locatie_id, l.space_id, l.nume, l.nume || ': nimeni pontat la ' || extract(epoch from prag_pontaj)::int / 60 || ' min după deschidere', l.deschide + fereastra >= p_acum,
      jsonb_build_object('deschidere', to_char(l.deschide at time zone tz, 'HH24:MI'), 'minute', floor(extract(epoch from p_acum - l.deschide) / 60)::int, 'zona_gps', l.zona_gps,
        'pontaj_uitat_deschis', exists (select 1 from public.clockings c where c.space_id = l.space_id and c.clock_in < z::timestamp at time zone tz and c.clock_out is null))   -- de ieri: nu dovedește că este cineva acolo
    from loc l where not l.inchisa and p_acum >= l.deschide + prag_pontaj
      and not exists (select 1 from public.clockings c where c.space_id = l.space_id and c.clock_in >= z::timestamp at time zone tz and c.clock_in <= p_acum and (c.clock_out is null or c.clock_out > l.deschide + prag_pontaj))
    union all
    select 'VALOARE_NECITIBILA', 'VALOARE_NECITIBILA:' || g.locatie_id || ':' || g.cheie || ':' || g.idx, 'galben', g.locatie_id, g.space_id, g.nume, g.nume || ': temperatură fără valoare citibilă', true,
      jsonb_build_object('fisa', g.fel, 'titlu_fisa', g.titlu, 'pas', left(g.t, 160), 'scris', left(g.val, 40))
    from grade g where g.status = 'facut' and g.c is null
    union all
    select 'PONTAJ_NECONFIRMAT', 'PONTAJ_NECONFIRMAT:' || l.locatie_id, 'galben', l.locatie_id, l.space_id, l.nume, l.nume || ': pontaj prin QR, neconfirmat de GPS', true, jsonb_build_object('deschidere', to_char(l.deschide at time zone tz, 'HH24:MI'))
    from loc l where not l.inchisa and l.zona_gps and l.pontaj = 'qr' and p_acum >= l.deschide + prag_pontaj),
  fise as (
    select p.locatie_id, p.cheie, p.fel, p.rol, min(p.titlu) as titlu, min(p.run_id) is not null as inceputa, min(p.termen_fisa) as termen, count(*)::int as total, count(*) filter (where p.status = 'facut' and not (p.tip = 'dans' and upper(btrim(p.val)) = 'NU'))::int as facuti
    from pasi p group by 1, 2, 3, 4),
  completare as (
    select l.locatie_id, jsonb_build_object('locatie_id', l.locatie_id, 'nume', l.nume, 'deschisa', not l.inchisa, 'pontaj', l.pontaj,
      'fise', coalesce((select jsonb_agg(jsonb_build_object('fisa', f.fel, 'inceputa', f.inceputa, 'termen', to_char(f.termen at time zone tz, 'HH24:MI'), 'facuti', f.facuti, 'total', f.total) order by f.termen) from fise f where f.locatie_id = l.locatie_id and f.rol = '' and f.fel in ('deschidere','inchidere') and f.termen <= p_acum), '[]'),
      'alte_fise', (select jsonb_build_object('incepute', count(*), 'facuti', coalesce(sum(f.facuti), 0), 'total', coalesce(sum(f.total), 0)) from fise f where f.locatie_id = l.locatie_id and f.inceputa and not (f.rol = '' and f.fel in ('deschidere','inchidere')))) as j
    from loc l where l.tip = 'magazin'),
  lipsuri as (
    select 'FARA_PAS_CRITIC' as cod, l.locatie_id, l.nume || ': fișa de deschidere nu are niciun pas critic definit; întârzierea lui nu poate fi urmărită' as text from loc l where l.tip = 'magazin' and not l.inchisa
      and exists (select 1 from pasi p where p.locatie_id = l.locatie_id and p.fel = 'deschidere' and p.rol = '') and not exists (select 1 from critic c where c.locatie_id = l.locatie_id and c.fel = 'deschidere')
    union all select 'FARA_FISA_DESCHIDERE', l.locatie_id, l.nume || ': nu există o fișă de deschidere cu pași' from loc l where l.tip = 'magazin' and not l.inchisa and not exists (select 1 from pasi p where p.locatie_id = l.locatie_id and p.fel = 'deschidere' and p.rol = '')
    union all select 'TEMPERATURA_DOAR_BIFATA', c.locatie_id, min(c.nume) || ': temperatura este doar bifată, fără valoare; nu se poate compara cu o limită' from critic c where c.t || c.u ~* 'temperatur|°C' group by c.locatie_id having not bool_or(c.tip = 'valoare' and c.u = '°C')
    union all select 'FARA_LIMITE', g.locatie_id, min(g.nume) || ': ' || count(*) || ' temperaturi fără limită confirmată; valorile nu sunt verificate' from grade g where g.limita is null group by g.locatie_id
    union all select 'FARA_ZONA_GPS', l.locatie_id, l.nume || ': zona GPS nu este setată; pontajul dovedește doar scanarea codului QR' from loc l where l.tip = 'magazin' and not l.inchisa and not l.zona_gps
    union all select 'ZI_DE_CONFIRMAT', l.locatie_id, l.nume || ': considerată închisă (zi propusă ca liberă, fără ture în orar); confirmă' from loc l where l.motiv = 'propus'
    union all select 'FARA_PROGRAM', l.locatie_id, l.nume || ': nu are ore în portal, deci nu este verificată' from loc l where l.tip = 'laborator' and l.motiv = 'fara_program'
    union all select 'PAS_NECONFIRMAT', null, 'Pas critic propus, de confirmat: ' || k.denumire from horeca.pasi_critici k where k.organization_id = p_org and k.activ and not k.confirmat)
  select jsonb_build_object('disponibil', true, 'motiv', null, 'zi', z,
    'alerte', coalesce((select jsonb_agg(jsonb_build_object('cod', a.cod, 'cheie', a.cheie, 'gravitate', a.gravitate, 'locatie_id', a.locatie_id, 'space_id', a.space_id, 'nume', a.nume, 'titlu', a.titlu, 'in_timp', a.in_timp, 'in_fereastra', a.in_timp and not noapte, 'date', a.date) order by a.locatie_id, a.cheie) from alerte a), '[]'),
    'completare', coalesce((select jsonb_agg(c.j order by c.locatie_id) from completare c), '[]'),
    'lipsuri', coalesce((select jsonb_agg(jsonb_build_object('cod', s.cod, 'locatie_id', s.locatie_id, 'text', s.text) order by s.locatie_id nulls last, s.cod) from lipsuri s), '[]')) into r;
  return r;
end $function$;
revoke all on function horeca.checklist_stare_org(p_org uuid, p_acum timestamp with time zone) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.cheie_problema(p_agent text, p_semnal jsonb, p_perioada jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select left(encode(sha256(convert_to(p_agent || '|' || coalesce(nullif(p_semnal->>'cheie', ''),
    (p_semnal->>'id') || '|' || (select string_agg(x, '|' order by n) from jsonb_array_elements_text(p_perioada) with ordinality t(x, n))), 'UTF8')), 'hex'), 16)
$function$;
revoke all on function horeca.cheie_problema(p_agent text, p_semnal jsonb, p_perioada jsonb) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.cifre_org()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select o.id from horeca.organizations o where o.activa and horeca.are_portal(o.id) and horeca.pnl_drept(o.id) is not null order by o.slug limit 1 $function$;
revoke all on function horeca.cifre_org() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.comenzi_b2b_viitoare(p_de date, p_pana date)
 RETURNS TABLE(zi date, produs_id bigint, produs text, unitate text, cantitate numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare o uuid := horeca.org_portal();
begin
  return query select c.zi, l.produs_id, l.produs_nume, l.unitate, sum(l.cantitate) from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id
    where c.fel = 'b2b' and c.stare = 'trimisa' and l.stare <> 'refuzata' and c.zi between p_de and p_pana group by 1, 2, 3, 4 order by 1, 3;
end $function$;
revoke all on function horeca.comenzi_b2b_viitoare(p_de date, p_pana date) from public, anon, authenticated, service_role;
grant execute on function horeca.comenzi_b2b_viitoare(p_de date, p_pana date) to horeca_service;

CREATE OR REPLACE FUNCTION horeca.constatari_noi(p_org uuid)
 RETURNS TABLE(agent text, raport_id bigint, semnal jsonb, constatare jsonb, rezultat jsonb, cheie text, creat_la timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with ultim as (
    select distinct on (r.agent) r.agent, r.id, r.status, r.continut, r.creat_la, coalesce(p.rezultat, a.rezultat) rez, coalesce(p.calculat_la, a.calculat_la) calculat, coalesce(p.de_la, a.de_la) de_la, coalesce(p.pana_la, a.pana_la) pana_la
    from horeca.rapoarte_agenti r left join horeca.pl_rulari p on p.organization_id = r.organization_id and p.id = r.rulare_id
      left join horeca.analize a on a.organization_id = r.organization_id and a.id = r.analiza_id
    where r.organization_id = p_org and r.agent in ('cfo','supply_chain','inventory_fraud') order by r.agent, r.id desc),
  bun as (
    select u.* from ultim u where u.status = 'aprobat' and now() - u.calculat <= make_interval(hours => case u.agent when 'cfo' then 167 when 'inventory_fraud' then 35 * 24 else
        coalesce((select valoare from horeca.parametri where organization_id = p_org and cod = 'raport_max_ore' and valabil_de_la <= current_date order by valabil_de_la desc limit 1), 36)::int end)
      and not exists (select 1 from horeca.importuri i where i.organization_id = p_org and i.status like 'acceptat%' and greatest(i.primit_la, coalesce(i.acceptat_la, i.primit_la)) > u.calculat and i.de_la <= u.pana_la and i.pana_la >= u.de_la))
  select b.agent, b.id, s, c, b.rez, horeca.cheie_problema(b.agent, s, b.rez->'perioada'), b.creat_la
  from bun b cross join lateral jsonb_array_elements(b.rez->'semnale') s
    left join lateral (select x c from jsonb_array_elements(case when jsonb_typeof(b.continut->'agent') = 'object' then b.continut->'agent'->'constatari' else '[]'::jsonb end) x where x->>'semnal' = s->>'id' limit 1) k on true
  where s->>'stare' <> 'in_tinta' and (k.c is not null or s->>'stare' = 'alarma')
$function$;
revoke all on function horeca.constatari_noi(p_org uuid) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.creeaza_organizatie(p_slug text, p_nume text, p_cui text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare o uuid;
begin
  insert into horeca.organizations (slug, nume, cui) values (p_slug, p_nume, p_cui) returning id into o;
  insert into horeca.locatii (organization_id, id, nume, tip, baza_venituri) values (o, 'FIRMA', 'Costuri comune', 'firma', 'niciuna');
  insert into horeca.linii_pl (organization_id, cod, denumire, sectiune, din_operare, cheie_alocare, pozitie)
  select o, v.* from (values
    ('marfa','Costul mărfii vândute','cogs',true,'niciuna',10),
    ('salarii','Salarii brute','munca',true,'procente',20), ('cam','CAM angajator','munca',true,'procente',21),
    ('beneficii','Tichete, bonusuri, alte beneficii','munca',false,'munca',22), ('colaboratori','Colaboratori','munca',false,'munca',23), ('training','Training','munca',false,'munca',24),
    ('marketing','Marketing','controlabile',false,'venituri',30), ('mentenanta','Mentenanță și reparații','controlabile',false,'procente',31), ('curatenie','Curățenie și consumabile','controlabile',false,'procente',32),
    ('comisioane','Comisioane POS, bănci, platforme','controlabile',false,'venituri',33), ('birou','Birou și papetărie','controlabile',false,'procente',34), ('licente','Muzică și licențe','controlabile',false,'procente',35),
    ('transport','Transport și livrare','controlabile',false,'procente',36), ('alte_controlabile','Alte controlabile','controlabile',false,'procente',37),
    ('chirie','Chirie','necontrolabile',false,'procente',40), ('utilitati','Utilități','necontrolabile',false,'procente',41), ('asigurari','Asigurări','necontrolabile',false,'procente',42),
    ('software','Software și POS','necontrolabile',false,'procente',43), ('contabilitate','Contabilitate, juridic, consultanță','necontrolabile',false,'procente',44),
    ('taxe_locale','Taxe locale, autorizații, SSM/PSI','necontrolabile',false,'procente',45), ('alte_necontrolabile','Alte necontrolabile','necontrolabile',false,'procente',46),
    ('dobanzi','Dobânzi și leasing','sub_linie',false,'procente',50), ('amortizare','Amortizare','sub_linie',false,'procente',51), ('impozit','Impozit','sub_linie',false,'venituri',52), ('nerecurente','Nerecurente','sub_linie',false,'procente',53)
  ) v;
  insert into horeca.harta_conturi (organization_id, prefix_cont, linie)
  select o, v.c, v.l from (values ('601','marfa'),('602','curatenie'),('6022','transport'),('6024','mentenanta'),('603','alte_controlabile'),('604','birou'),('605','utilitati'),('606','marfa'),('607','marfa'),('608','marfa'),
    ('611','mentenanta'),('612','chirie'),('613','asigurari'),('614','training'),('615','training'),('621','colaboratori'),('622','contabilitate'),('623','marketing'),('624','transport'),('625','alte_controlabile'),
    ('626','utilitati'),('627','comisioane'),('628','alte_necontrolabile'),('635','taxe_locale'),('641','salarii'),('642','beneficii'),('645','beneficii'),('646','cam'),('652','taxe_locale'),('654','nerecurente'),
    ('658','nerecurente'),('665','dobanzi'),('666','dobanzi'),('667','comisioane'),('668','dobanzi'),('681','amortizare'),('691','impozit'),('698','impozit'),('75','nerecurente'),('76','nerecurente'),('78','nerecurente')) v (c, l);
  insert into horeca.parametri (organization_id, cod, valoare, descriere)
  select o, v.* from (values
    ('cam_procent', 2.25, 'contribuția asiguratorie pentru muncă; de confirmat cu contabilul'),
    ('tinta_cogs', 30, '% din venitul net'), ('tinta_munca', 30, '% din venitul net'), ('tinta_cheltuieli', 30, '% din venitul net'), ('tinta_profit', 10, '% din venitul net'),
    ('alarma_prime_cost', 65, '% din venitul net'), ('toleranta', 3, 'puncte procentuale între atenție și alarmă'),
    ('acoperire_cost_minima', 98, '% din vânzări cu cost de rețetă cunoscut, ca food cost-ul să fie calculat din rețete'),
    ('pauza_neplatita_min', 0, 'minute scăzute din fiecare tură de peste 6 ore'), ('tura_maxima_ore', 16, 'peste atât, tura este considerată ieșire uitată'),
    ('gps_acuratete_max_m', 100, 'peste atât, poziția nu dovedește nimic'),
    ('accepta_qr_fara_gps', 0, '1 = codul QR scanat, fără GPS, este dovadă suficientă; util doar cât trece echipa la noul pontaj'),
    ('zile_pastrare_gps', 30, 'după atâtea zile rămân doar orele și rezultatul verificării')) v;
  return o;
end $function$;
revoke all on function horeca.creeaza_organizatie(p_slug text, p_nume text, p_cui text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.curata_gps()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare n int;
begin
  update horeca.employee_shifts s set in_distanta_m = null, in_acuratete_m = null, out_distanta_m = null, out_acuratete_m = null
  where (in_distanta_m is not null or in_acuratete_m is not null or out_distanta_m is not null or out_acuratete_m is not null)
    and s.organization_id = horeca.org_curenta()
    and check_in_at < now() - make_interval(days => coalesce((select least(greatest(valoare, 1), 3650)::int from horeca.parametri p where p.organization_id = s.organization_id and p.cod = 'zile_pastrare_gps' order by valabil_de_la desc limit 1), 30));
  get diagnostics n = row_count; return n;
end $function$;
revoke all on function horeca.curata_gps() from public, anon, authenticated, service_role;
grant execute on function horeca.curata_gps() to horeca_service;

CREATE OR REPLACE FUNCTION horeca.date_lipsa(p_audit jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select coalesce(p_audit -> 'controale' @> '[{"cod": "complet", "trecut": false}]'
    and jsonb_array_length(jsonb_path_query_array(p_audit, '$.controale[*] ? (@.trecut == true)')) = jsonb_array_length(jsonb_path_query_array(p_audit, '$.controale[*]')) - 1
    and coalesce(p_audit -> 'obiectii', '[]') = '[]', false);
$function$;
revoke all on function horeca.date_lipsa(p_audit jsonb) from public, anon, authenticated, service_role;
grant execute on function horeca.date_lipsa(p_audit jsonb) to authenticated, horeca_service, service_role;

CREATE OR REPLACE FUNCTION horeca.decizie_ia_baza(p_org uuid, p_sursa text, p_id text, p_decizie text, p_nota text DEFAULT ''::text, p_date jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare eu uuid := auth.uid(); nota text := left(btrim(coalesce(p_nota, '')), 600); t text; k text; d horeca.decizii_conducere; w horeca.wa_comenzi; s horeca.employee_shifts; r record; ag text; sm jsonb; co jsonb; om uuid; sp text; n int := 0;
  ce text := case p_decizie when 'aproba' then 'a aprobat: ' when 'ajusteaza' then 'a aprobat cu schimbări: ' else 'a respins: ' end;
begin
  if not coalesce(horeca.poate_hotari(p_org), false) then raise exception 'Doar conducerea poate hotărî aici.' using errcode = '42501'; end if;
  if p_decizie is null or p_decizie not in ('aproba','ajusteaza','respinge') then raise exception 'Decizie necunoscută.'; end if;

  if p_sursa = 'raport' then
    if p_id !~ '^\d{1,18}:.+$' then raise exception 'Raportul nu există.'; end if;
    select x.agent, coalesce(p.rezultat, a.rezultat) rez, x.continut into r from horeca.rapoarte_agenti x left join horeca.pl_rulari p on p.organization_id = x.organization_id and p.id = x.rulare_id
      left join horeca.analize a on a.organization_id = x.organization_id and a.id = x.analiza_id where x.organization_id = p_org and x.id = split_part(p_id, ':', 1)::bigint and x.status = 'aprobat';
    if not found then raise exception 'Raportul nu există sau nu mai este aprobat.'; end if;
    ag := r.agent;
    if ag = 'cfo' and not public.can_use_pl() then raise exception 'Nu ai acces la P&L.' using errcode = '42501'; end if;
    select x into sm from jsonb_array_elements(r.rez->'semnale') x where x->>'id' = substr(p_id, strpos(p_id, ':') + 1);
    if sm is null then raise exception 'Punctul nu mai este în raport.'; end if;
    if p_decizie = 'ajusteaza' and length(nota) < 3 then raise exception 'Scrie ce schimbi.'; end if;
    if jsonb_typeof(r.continut->'agent') = 'object' then select x into co from jsonb_array_elements(r.continut->'agent'->'constatari') x where x->>'semnal' = sm->>'id' limit 1; end if;
    k := horeca.cheie_problema(ag, sm, r.rez->'perioada'); t := left(horeca.titlu_constatare(ag, sm, r.rez), 200);
    select case x.decizie when 'nu' then 'respinge' else 'aproba' end into d.decizie from horeca.decizii_supervizor x where x.organization_id = p_org and x.cheie = k and x.decizie in ('de_acord','nu') and x.apel_id <> 'portal' limit 1;
    if found then return jsonb_build_object('stare', 'deja', 'decizie', d.decizie, 'de', 'la telefon', 'eu', false); end if;
    insert into horeca.decizii_conducere (organization_id, sursa, cheie, sursa_id, titlu, decizie, nota, decis_de) values (p_org, 'raport', k, p_id, t, p_decizie, nota, eu) on conflict do nothing;
    if not found then
      select * into d from horeca.decizii_conducere where organization_id = p_org and sursa = 'raport' and cheie = k;
      return jsonb_build_object('stare', 'deja', 'decizie', d.decizie, 'de', public.nume_om(d.decis_de), 'eu', d.decis_de = eu);
    end if;
    insert into horeca.decizii_supervizor (organization_id, payload_id, cod_actiune, cheie, decizie, nota, apel_id)
    values (p_org, null, 'R' || split_part(p_id, ':', 1) || '-' || (sm->>'id'), k, case p_decizie when 'respinge' then 'nu' else 'de_acord' end, nota, 'portal') on conflict do nothing;
    -- o propunere respinsă nu schimbă nimic pentru nimeni: rămâne doar în jurnal
    if p_decizie <> 'respinge' then n := horeca.anunta_decizia(p_org, ag, sm, co, t, horeca.pune_cifre(co->>'actiune', r.rez->'fapte'), nota); end if;
    select portal_space_id into sp from horeca.locatii where organization_id = p_org and id = sm->>'locatie';
    perform public.act(eu, sp, 'decizie', ce || t || case when nota <> '' then ' · „' || nota || '”' else '' end, '#/acum');
    return jsonb_build_object('stare', 'salvat', 'decizie', p_decizie, 'anuntati', n);

  elsif p_sursa = 'whatsapp' then
    if p_id !~ '^\d{1,18}$' then raise exception 'Propunerea nu există.'; end if;
    select * into w from horeca.wa_comenzi where organization_id = p_org and id = p_id::bigint for update;
    if not found or not horeca.wa_poate(w) then raise exception 'Propunerea nu există.'; end if;
    if w.status <> 'de_confirmat' then return jsonb_build_object('stare', 'deja', 'decizie', case w.status when 'trimisa' then 'aproba' else 'respinge' end, 'de', public.nume_om(w.decis_de), 'eu', coalesce(w.decis_de = eu, false)); end if;
    if p_decizie = 'aproba' and jsonb_array_length(w.de_verificat) > 0 then raise exception 'Propunerea are lucruri de verificat. Deschide „Ajustează”.'; end if;
    if p_decizie = 'ajusteaza' and coalesce(jsonb_typeof(p_date), '') <> 'object' then raise exception 'Lipsește comanda corectată.'; end if;
    select 'WhatsApp · ' || c.nume, c.responsabil_user_id, l.portal_space_id into t, om, sp from horeca.wa_conversatii c left join horeca.locatii l on l.organization_id = c.organization_id and l.id = c.locatie_id where c.organization_id = p_org and c.chat_id = w.chat_id;
    perform public.wa_decide(w.id, p_decizie <> 'respinge', case p_decizie when 'ajusteaza' then p_date end);
    -- comanda acceptată anunță singură secțiile și intră în jurnal; respingerea nu avea niciun mesaj
    if p_decizie = 'respinge' then
      insert into public.notifications (user_id, kind, title, body, url) select p.user_id, 'important', 'Comanda din WhatsApp nu a fost acceptată', left(concat_ws(' · ', t, nullif(nota, '')), 400), '#/comenzi' from public.profiles p where p.user_id = om and p.active and p.user_id <> eu;
      get diagnostics n = row_count;
    end if;
    if not exists (select 1 from public.activitate where user_id = eu and la = now()) then perform public.act(eu, sp, 'decizie', ce || t || case when nota <> '' then ' · „' || nota || '”' else '' end, '#/comenzi'); end if;

  elsif p_sursa = 'pontaj' then
    if p_id !~ '^\d{1,18}$' then raise exception 'Tura nu există.'; end if;
    select * into s from horeca.employee_shifts where organization_id = p_org and id = p_id::bigint for update;
    if not found then raise exception 'Tura nu există.'; end if;
    if s.status = 'respins' or not (s.status = 'de_verificat' and s.check_out_at is not null or coalesce(s.check_out_at, now()) - s.check_in_at > horeca.tura_maxima(p_org)) then
      return jsonb_build_object('stare', 'deja', 'decizie', case s.status when 'respins' then 'respinge' else 'aproba' end, 'de', public.nume_om(s.decis_de), 'eu', coalesce(s.decis_de = eu, false)); end if;
    perform public.geo_decide(p_org, s.id, p_decizie <> 'respinge', nota, nullif(p_date->>'iesire', '')::timestamptz);   -- anunță omul și scrie în jurnal prin declanșatorul lui
    t := 'Tura din ' || to_char(s.check_in_at at time zone 'Europe/Bucharest', 'DD.MM');
  else raise exception 'Sursă necunoscută.';
  end if;
  insert into horeca.decizii_conducere (organization_id, sursa, cheie, sursa_id, titlu, decizie, nota, decis_de) values (p_org, p_sursa, p_id, p_id, coalesce(t, ''), p_decizie, nota, eu)
  on conflict (organization_id, sursa, cheie) do update set titlu = excluded.titlu, decizie = excluded.decizie, nota = excluded.nota, decis_de = excluded.decis_de, decis_la = now();   -- o tură redeschisă se hotărăște din nou
  return jsonb_build_object('stare', 'salvat', 'decizie', p_decizie, 'anuntati', n);
end $function$;
revoke all on function horeca.decizie_ia_baza(p_org uuid, p_sursa text, p_id text, p_decizie text, p_nota text, p_date jsonb) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.decizii_de_luat_baza()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare o uuid; x jsonb; r jsonb := '[]'; bani boolean := public.can_use_pl(); azi date := (now() at time zone 'Europe/Bucharest')::date;
begin
  if not (public.is_member() and public.sees_all()) then raise exception 'Deciziile sunt pentru conducere.' using errcode = '42501'; end if;
  for o in select m.organization_id from horeca.organization_members m where m.user_id = auth.uid() and m.activ loop
    continue when not horeca.poate_hotari(o);
    -- comenzile din WhatsApp: întâi cele care se fac cel mai repede
    begin
      select jsonb_agg(jsonb_build_object('org', o, 'sursa', 'whatsapp', 'id', w.id::text, 'eticheta', 'Comandă din WhatsApp', 'ordine', 1, 'sub', coalesce(w.propunere->>'zi', '9999'), 'creat_la', w.creat_la,
          'titlu', case w.actiune when 'comanda_noua' then 'Comandă nouă' when 'modificare' then 'Comandă schimbată' when 'anulare' then 'Comandă anulată' else 'Eveniment' end || ': '
            || coalesce(nullif(w.propunere->>'client_nume', ''), nullif(w.propunere->>'client', ''), c.nume),
          'text', w.text_original, 'conversatie', c.nume, 'actiune', w.actiune, 'propunere', w.propunere, 'poze', cardinality(w.poze), 'de_verificat', case when w.de_verificat = '[]' then v.lipsa else w.de_verificat end,
          'direct', w.de_verificat = '[]' and v.lipsa = '[]') order by w.id) into x
      from horeca.wa_comenzi w join horeca.wa_conversatii c on c.organization_id = w.organization_id and c.chat_id = w.chat_id
      cross join lateral (select case
          when w.actiune in ('modificare','anulare') and coalesce(w.propunere->>'id', '') = '' then '["Nu este clar care comandă."]'::jsonb
          when w.actiune = 'anulare' then '[]'::jsonb
          when coalesce(w.propunere->>'zi', '') = '' then '["Lipsește ziua."]'::jsonb
          when w.propunere->>'zi' < azi::text then '["Ziua a trecut."]'::jsonb
          when w.actiune = 'eveniment' then case when coalesce(w.propunere->>'ora_start', '') = '' then '["Lipsește ora de început."]'::jsonb else '[]'::jsonb end
          when jsonb_typeof(w.propunere->'linii') is distinct from 'array' or w.propunere->'linii' = '[]'::jsonb then '["Lipsesc produsele."]'::jsonb
          when exists (select 1 from jsonb_array_elements(w.propunere->'linii') l where coalesce(l->>'cantitate', '') = '') then '["Un produs nu are cantitate."]'::jsonb
          else '[]'::jsonb end lipsa) v
      where w.organization_id = o and w.status = 'de_confirmat' and horeca.wa_poate(w);
      r := r || coalesce(x, '[]');
    exception when others then raise warning 'decizii_de_luat whatsapp: %', sqlerrm; r := r || jsonb_build_array(jsonb_build_object('sursa', 'eroare', 'titlu', 'Comenzile din WhatsApp nu s-au putut citi.', 'ordine', 9)); end;
    -- turele: motivul este obligatoriu, deci niciuna nu se aprobă dintr-o atingere
    begin
      select jsonb_agg(jsonb_build_object('org', o, 'sursa', 'pontaj', 'id', t->>'id', 'eticheta', 'Tură de confirmat', 'ordine', 3, 'sub', t->>'intrare', 'creat_la', t->>'intrare', 'titlu', 'Tura lui ' || (t->>'nume') || ' · ' || (t->>'loc'),
          'text', t->>'motiv', 'intrare', t->'intrare', 'iesire', t->'iesire', 'cere_iesire', t->'cere_iesire', 'de_verificat', '[]'::jsonb, 'direct', false)) into x
      from jsonb_array_elements(public.pontaj_geo_de_verificat()) t where (t->>'org')::uuid = o;
      r := r || coalesce(x, '[]');
    exception when others then raise warning 'decizii_de_luat pontaj: %', sqlerrm; r := r || jsonb_build_array(jsonb_build_object('sursa', 'eroare', 'titlu', 'Turele de confirmat nu s-au putut citi.', 'ordine', 9)); end;
    -- constatările: P&L-ul doar pentru cine are acces la P&L
    begin
      select jsonb_agg(jsonb_build_object('org', o, 'sursa', 'raport', 'id', k.raport_id || ':' || (k.semnal->>'id'), 'creat_la', k.creat_la,
          'eticheta', case k.agent when 'cfo' then 'P&L' when 'supply_chain' then 'Aprovizionare' else 'Inventar' end, 'gravitate', k.semnal->>'stare',
          'ordine', case when k.semnal->>'stare' = 'alarma' then 2 else 4 end, 'sub', to_char(greatest(1e12 - coalesce((k.semnal->>'lei')::numeric, 0), 0), 'FM0000000000000'),
          'titlu', horeca.titlu_constatare(k.agent, k.semnal, k.rezultat), 'text', horeca.pune_cifre(k.constatare->>'constatare', k.rezultat->'fapte'),
          'propunere', horeca.pune_cifre(k.constatare->>'actiune', k.rezultat->'fapte'), 'cauza', horeca.pune_cifre(k.constatare->>'cauza', k.rezultat->'fapte'), 'ipoteza', coalesce(k.constatare->>'incredere' = 'ipoteza', false),
          'provizoriu', k.rezultat->>'status' = 'provizoriu', 'perioada', k.rezultat->'perioada',
          'detalii', coalesce((select jsonb_agg(jsonb_build_array(k.rezultat->'fapte'->f->>'eticheta', k.rezultat->'fapte'->f->>'text') order by n) from jsonb_array_elements_text(k.semnal->'fapte') with ordinality q(f, n)
             where n <= 5 and k.rezultat->'fapte' ? f), '[]'), 'de_verificat', '[]'::jsonb, 'direct', true)) into x
      from horeca.constatari_noi(o) k where (k.agent <> 'cfo' or bani)
        and not exists (select 1 from horeca.decizii_conducere d where d.organization_id = o and d.sursa = 'raport' and d.cheie = k.cheie)
        and not exists (select 1 from horeca.decizii_supervizor d where d.organization_id = o and d.cheie = k.cheie and d.decizie in ('de_acord','nu'));
      r := r || coalesce(x, '[]');
    exception when others then raise warning 'decizii_de_luat raport: %', sqlerrm; r := r || jsonb_build_array(jsonb_build_object('sursa', 'eroare', 'titlu', 'Rapoartele nu s-au putut citi.', 'ordine', 9)); end;
  end loop;
  return coalesce((select jsonb_agg(e - 'ordine' - 'sub' order by (e->>'ordine')::int, e->>'sub', e->>'id') from jsonb_array_elements(r) e), '[]');
end $function$;
revoke all on function horeca.decizii_de_luat_baza() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.grade_celsius(p text)
 RETURNS numeric
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case when v ~ '^[+-]?\d{1,3}(\.\d{1,2})?$' then v::numeric end from (select regexp_replace(replace(replace(replace(btrim(coalesce(p, '')), '−', '-'), '–', '-'), ',', '.'), '\s*(°\s*)?C?$', '', 'i') as v) x
$function$;
revoke all on function horeca.grade_celsius(p text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.inregistreaza_iesire(p_org uuid, p_angajat bigint, p_lat double precision, p_lng double precision, p_acc double precision)
 RETURNS horeca.employee_shifts
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare g record; s horeca.employee_shifts;
begin
  select * into s from horeca.employee_shifts where organization_id = p_org and angajat_id = p_angajat and check_out_at is null and status <> 'respins' order by check_in_at desc limit 1 for update;
  if not found then raise exception 'Nu ai o tură deschisă.'; end if;
  select * into g from horeca.verifica_gps(p_org, s.locatie_id, p_lat, p_lng, p_acc);
  update horeca.employee_shifts set check_out_at = now(), out_distanta_m = g.distanta, out_acuratete_m = case when p_acc >= 0 and p_acc < 100000 then p_acc end, out_in_zona = g.in_zona,
    -- plecat din altă parte: orele există, dar cineva trebuie să confirme ora de ieșire
    status = case when status = 'valid' and not g.in_zona and metoda <> 'qr' then 'de_verificat' else status end,
    motiv_status = case when g.in_zona then motiv_status else trim(both ' ·' from motiv_status || ' · ieșire: ' || g.motiv) end
  where organization_id = p_org and id = s.id returning * into s;
  return s;
end $function$;
revoke all on function horeca.inregistreaza_iesire(p_org uuid, p_angajat bigint, p_lat double precision, p_lng double precision, p_acc double precision) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.inregistreaza_intrare(p_org uuid, p_angajat bigint, p_loc text, p_lat double precision, p_lng double precision, p_acc double precision, p_qr boolean, p_clocking bigint DEFAULT NULL::bigint)
 RETURNS horeca.employee_shifts
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare g record; s horeca.employee_shifts; ok boolean;
begin
  select * into g from horeca.verifica_gps(p_org, p_loc, p_lat, p_lng, p_acc);
  ok := g.in_zona or (p_qr and p_lat is null and coalesce((select valoare = 1 from horeca.parametri where organization_id = p_org and cod = 'accepta_qr_fara_gps' and valabil_de_la <= current_date order by valabil_de_la desc limit 1), false));
  insert into horeca.employee_shifts (organization_id, angajat_id, locatie_id, metoda, status, motiv_status, in_distanta_m, in_acuratete_m, in_in_zona, portal_clocking_id)
  values (p_org, p_angajat, p_loc, case when p_qr and p_lat is null then 'qr' when p_qr then 'geo_qr' else 'geo' end,
          case when ok then 'valid' else 'de_verificat' end, g.motiv, g.distanta, case when p_acc >= 0 and p_acc < 100000 then p_acc end, g.in_zona, p_clocking)
  returning * into s;
  return s;
end $function$;
revoke all on function horeca.inregistreaza_intrare(p_org uuid, p_angajat bigint, p_loc text, p_lat double precision, p_lng double precision, p_acc double precision, p_qr boolean, p_clocking bigint) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.investitie_rata()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if nullif(trim(new.document_justificativ), '') is null then
    if new.rata_lunara_amortizare is not null and new.rata_lunara_amortizare is distinct from round(new.suma_investita / new.luni_amortizare_planificate, 2) and (tg_op = 'INSERT' or new.rata_lunara_amortizare is distinct from old.rata_lunara_amortizare) then
      raise exception 'Rata lunară scrisă direct cere documentul justificativ; altfel se calculează din sumă și luni';
    end if;
    new.rata_lunara_amortizare := round(new.suma_investita / new.luni_amortizare_planificate, 2);
  elsif new.rata_lunara_amortizare is null then
    new.rata_lunara_amortizare := round(new.suma_investita / new.luni_amortizare_planificate, 2);
  end if;
  if new.status <> 'incheiata' then
    new.status := case when new.include_in_breakeven and new.rata_lunara_amortizare is null then 'de_stabilit' else 'activa' end;
  end if;
  return new;
end $function$;
revoke all on function horeca.investitie_rata() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.lead_deschide_proiect()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  insert into horeca.arh_proiecte (organization_id, lead_id, titlu)
  values (new.organization_id, new.id, left(new.cerere, 120));
  return new;
end $function$;
revoke all on function horeca.lead_deschide_proiect() from public, anon, authenticated, service_role;
grant execute on function horeca.lead_deschide_proiect() to public;

CREATE OR REPLACE FUNCTION horeca.limita_schimbata()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  -- o limită modificată nu rămâne confirmată de altcineva
  if (new.min_c, new.max_c, new.tipar, new.locatie_id) is distinct from (old.min_c, old.max_c, old.tipar, old.locatie_id) and new.confirmat_la is not distinct from old.confirmat_la then
    new.confirmat_de := null; new.confirmat_la := null;
  end if;
  return new;
end $function$;
revoke all on function horeca.limita_schimbata() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.mementouri_fise()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare o record;
begin
  for o in select id from horeca.organizations where activa and horeca.are_portal(id) loop
    begin perform horeca.alerte_memento(o.id, now()); exception when others then raise warning 'mementouri_fise %: %', o.id, sqlerrm; end;
  end loop;
end $function$;
revoke all on function horeca.mementouri_fise() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.motiv_fara_sume(p text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case when p like 'format_numar%' then p else regexp_replace(regexp_replace(regexp_replace(regexp_replace(regexp_replace(regexp_replace(p,
    'TVA incoerent: .*', 'TVA incoerent'), 'cantitate × preț = .*', 'cantitate × preț nu este egal cu valoarea'), 'produsele însumează .*', 'produsele nu însumează totalul comenzii'),
    '(totalul fișierului|totalul vânzărilor|brutul total) este .*', '\1 nu este egal cu totalul de control'), '„[-−\d.,\s\u00a0]+”(?= nu respectă formatul [^d])|(?<=număr ambiguu )„[^”]*”', '„…”', 'g'),
    '(?<![\d.,])(?<!cont )(?<!contul )(?<!cota )[-−]?\d+(?:[ .,\u00a0]\d{3})*[.,]\d{1,4}(?![\d.,]|\s?%)|(?<![\d.,])[-−]?\d(?:[\d.,\u00a0 ]*\d)?(?=\s?(?:lei|RON)\y)', '…', 'gi') end $function$;
revoke all on function horeca.motiv_fara_sume(p text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.motiv_rosu(p_motiv text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$ select p_motiv in ('stoc_zero_critic', 'pierdere_peste_prag', 'locatie_inchisa_neanuntat') $function$;
revoke all on function horeca.motiv_rosu(p_motiv text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.org_curenta()
 RETURNS uuid
 LANGUAGE sql
 STABLE
AS $function$
  select nullif(current_setting('horeca.org', true), '')::uuid
$function$;
revoke all on function horeca.org_curenta() from public, anon, authenticated, service_role;
grant execute on function horeca.org_curenta() to horeca_service;

CREATE OR REPLACE FUNCTION horeca.org_din_token(p_sha256 text, p_rol text)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select t.organization_id from horeca.api_tokens t join horeca.organizations o on o.id = t.organization_id
  where t.sha256 = p_sha256 and t.rol = p_rol and t.activ and o.activa
$function$;
revoke all on function horeca.org_din_token(p_sha256 text, p_rol text) from public, anon, authenticated, service_role;
grant execute on function horeca.org_din_token(p_sha256 text, p_rol text) to horeca_service;

CREATE OR REPLACE FUNCTION horeca.org_portal()
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare o uuid := horeca.org_curenta();
begin
  if o is null or not horeca.are_portal(o) then raise exception 'Organizația nu are acest portal.'; end if;
  return o;
end $function$;
revoke all on function horeca.org_portal() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.parametru(p_org uuid, p_cod text, p_zi date, p_implicit numeric)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce((select valoare from horeca.parametri where organization_id = p_org and cod = p_cod and valabil_de_la <= p_zi order by valabil_de_la desc limit 1), p_implicit)
$function$;
revoke all on function horeca.parametru(p_org uuid, p_cod text, p_zi date, p_implicit numeric) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.pasi_din_text(p_body text, p_titlu text)
 RETURNS TABLE(idx integer, t text, tip text, u text)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  with l as (select ord, btrim(r, E' \t\r') as x from regexp_split_to_table(coalesce(p_body, ''), E'\n') with ordinality q (r, ord)),
  g as (select *, count(*) filter (where x = '') over w as bloc, count(*) filter (where x like '## %') over w as sec from l window w as (order by ord)),
  k as (select *, case when x = '' or x like '## %' or x ~* '^(Observații|Confirmare|Semnătur|Procedura se completează)' then null when x like '|%' then 'tabel' when x ~ '^\d{1,2}\.\s+' then 'pas'
      when x ~ '^[-•]\s' then 'detaliu' when x ~ '☐\s*(DA|NU)' then 'dans' when x like '%\_\_\_\_%' then 'valoare' end as fel from g),
  n as (select *, row_number() over (partition by bloc, fel order by ord) as rand, first_value(x) over (partition by bloc, fel order by ord) as cap from k where fel is not null),
  s as (select *, case when fel = 'tabel' and rand = 1 then null      -- capul tabelului
      when fel = 'detaliu' and count(*) filter (where fel in ('pas','dans','valoare') or fel = 'tabel' and rand > 1) over (partition by sec order by ord) = 0
        then case when x ~ '☐\s*(DA|NU)' then 'dans' when x like '%\_\_\_\_%' then 'valoare' end
      when fel = 'detaliu' then null else fel end as f from n),
  p as (
    select s.ord, 1 as sub, y.t, y.tip, y.u from s cross join lateral (
      select string_to_array(regexp_replace(s.x, '^\||\|$', '', 'g'), '|') as c, string_to_array(regexp_replace(s.cap, '^\||\|$', '', 'g'), '|') as h) c
    cross join lateral (select case when p_titlu ~* 'deschidere' then 2 else cardinality(c.c) end as col, (select min(i) from generate_subscripts(c.c, 1) i where i > 1 and c.c[i] like '%\_\_\_\_%') as gol) m
    cross join lateral (select case when m.gol is not null then btrim(c.c[1]) || ' — ' || lower(btrim(coalesce(c.h[m.col], ''))) else (select string_agg(btrim(e), ' · ' order by o) from unnest(c.c) with ordinality z (e, o) where btrim(e) <> '') end as t,
      case when m.gol is not null then 'valoare' else 'pas' end as tip, case when m.gol is not null and coalesce(nullif(btrim(c.c[m.col]), ''), c.c[m.gol]) like '%°C%' then '°C' else '' end as u) y
    where s.f = 'tabel'
    union all select ord, 1, regexp_replace(x, '^\d{1,2}\.\s+', ''), 'pas', '' from s where f = 'pas'
    union all select ord, 1, coalesce(nullif(regexp_replace(split_part(x, '☐', 1), '[:\s]+$', ''), ''), x), 'dans', '' from s where f = 'dans'
    union all select ord, 2, regexp_replace(split_part(x, '☐', 1), '[:\s]+$', '') || ' — ' || lower(q.m[1]), 'valoare', btrim(q.m[2]) from s cross join lateral (select regexp_match(regexp_replace(x, '^.*☐\s*(DA|NU)\s*', ''), '^([^_]+):\s*_{3,}\s*([^_]*)$') as m) q
      where f = 'dans' and q.m is not null and q.m[1] !~* 'observa'
    union all select ord, 1, btrim(regexp_replace(x, ':?\s*_{3,}.*$', '')), 'valoare', btrim(regexp_replace(x, '^.*_{3,}\s*', '')) from s where f = 'valoare')
  select (row_number() over (order by ord, sub) - 1)::int, p.t, p.tip, p.u from p order by 1
$function$;
revoke all on function horeca.pasi_din_text(p_body text, p_titlu text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.pnl_drept(p_org uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; in_portal boolean := false;
begin
  if to_regclass('public.profiles') is not null then execute 'select exists (select 1 from public.profiles where user_id = $1)' into in_portal using auth.uid(); end if;
  if not in_portal and not exists (select 1 from horeca.locatii where organization_id = p_org and portal_space_id is not null) then
    return case when horeca.are_rol(p_org, array['owner']) then 'complet' when horeca.are_rol(p_org, array['finance']) then 'control' end;
  end if;
  if not exists (select 1 from horeca.organizations where id = p_org and activa) then return null; end if;
  select array_agg(x) into r from public.rolurile_omului(auth.uid()) x;
  return case when 'GM' = any (r) and horeca.are_rol(p_org, array['owner']) then 'complet' when 'EC' = any (r) and horeca.are_rol(p_org, array['finance']) then 'control' when 'DP' = any (r) and exists (select 1 from horeca.locatii where organization_id = p_org and portal_space_id is not null) then 'productie' end;
end $function$;
revoke all on function horeca.pnl_drept(p_org uuid) from public, anon, authenticated, service_role;
grant execute on function horeca.pnl_drept(p_org uuid) to authenticated;

CREATE OR REPLACE FUNCTION horeca.pnl_linii_inchise()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if exists (select 1 from horeca.pnl_snapshots s where s.status = 'verificat' and s.id in (case when tg_op <> 'INSERT' then old.snapshot_id end, case when tg_op <> 'DELETE' then new.snapshot_id end)) then
    raise exception 'P&L-ul verificat nu se modifică: se calculează unul nou';
  end if;
  return coalesce(new, old);
end $function$;
revoke all on function horeca.pnl_linii_inchise() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.pnl_poarta()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if tg_op = 'UPDATE' and old.status = 'verificat' then
    raise exception 'P&L-ul verificat nu se modifică: se calculează unul nou';
  end if;
  if new.status = 'verificat' then
    if tg_op = 'INSERT' then raise exception 'Un P&L nou intră numai ca draft_neverificat'; end if;
    if current_user = 'horeca_service' then raise exception 'Cine calculează nu își aprobă singur rezultatul'; end if;
    if exists (select 1 from horeca.pnl_lines l join horeca.pnl_snapshots s on s.organization_id = l.organization_id and s.id = l.snapshot_id
        where s.organization_id = new.organization_id and s.perioada_start = new.perioada_start and s.perioada_end = new.perioada_end and s.hash_date_intrare = new.hash_date_intrare and l.status_sursa <> 'ok') then
      raise exception 'P&L cu linii fără sursă completă: rămâne draft_neverificat';
    end if;
    -- fiecare magazin, B2B-ul, fiecare laborator activ și consolidatul, toate reconciliate în aceeași rulare
    if exists (select 1 from (select l.id from horeca.locatii l where l.organization_id = new.organization_id and l.activa and l.tip <> 'firma' union all select null) l
        where not exists (select 1 from horeca.pnl_snapshots s where s.organization_id = new.organization_id and s.perioada_start = new.perioada_start and s.perioada_end = new.perioada_end
          and s.hash_date_intrare = new.hash_date_intrare and s.reconciliat and coalesce(s.location_id, s.production_unit) is not distinct from l.id)) then
      raise exception 'P&L incomplet: lipsește o unitate reconciliată';
    end if;
  end if;
  return new;
end $function$;
revoke all on function horeca.pnl_poarta() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.pnl_probleme(p_org uuid)
 RETURNS TABLE(perioada_start date, perioada_end date, unitate text, categorie text, ce text, stare text, comentariu text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select s.perioada_start, s.perioada_end, coalesce(l.nume, 'Firma'), n.categorie, n.subcategorie, n.status_sursa,
    regexp_replace(n.comentariu, '-?\d[\d.,\s\u00a0]*(lei|RON|%)', '…', 'gi')
  from (select distinct on (x.nivel, coalesce(x.location_id, x.production_unit), x.perioada_start) x.* from horeca.pnl_snapshots x where x.organization_id = p_org and exists (select 1 from horeca.pnl_lines y where y.organization_id = p_org and y.snapshot_id = x.id)
        order by x.nivel, coalesce(x.location_id, x.production_unit), x.perioada_start, x.calculat_la desc) s
  join horeca.pnl_lines n on n.organization_id = p_org and n.snapshot_id = s.id and n.status_sursa <> 'ok'
  left join horeca.locatii l on l.organization_id = p_org and l.id = coalesce(s.location_id, s.production_unit)
  where horeca.pnl_drept(p_org) in ('complet','control') order by s.perioada_start desc, 3, n.id $function$;
revoke all on function horeca.pnl_probleme(p_org uuid) from public, anon, authenticated, service_role;
grant execute on function horeca.pnl_probleme(p_org uuid) to authenticated;

CREATE OR REPLACE FUNCTION horeca.pnl_productie(p_org uuid)
 RETURNS TABLE(perioada_start date, perioada_end date, unitate text, status text, food_cost_pct numeric, rebuturi_lei numeric, rebuturi_pct numeric, ore_lucrate numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select distinct on (s.perioada_start, s.perioada_end, s.production_unit) s.perioada_start, s.perioada_end, l.nume, s.status, (s.indicatori->>'food_cost_pct')::numeric, (s.indicatori->>'rebuturi_lei')::numeric,
    (s.indicatori->>'rebuturi_pct')::numeric, (s.indicatori->>'ore_lucrate')::numeric
  from horeca.pnl_snapshots s join horeca.locatii l on l.organization_id = s.organization_id and l.id = s.production_unit
  where s.organization_id = p_org and s.nivel = 'productie' and horeca.pnl_drept(p_org) = 'complet'
  order by s.perioada_start, s.perioada_end, s.production_unit, s.calculat_la desc $function$;
revoke all on function horeca.pnl_productie(p_org uuid) from public, anon, authenticated, service_role;
grant execute on function horeca.pnl_productie(p_org uuid) to authenticated;

CREATE OR REPLACE FUNCTION horeca.poate_hotari(p_org uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.is_member() and public.sees_all() and horeca.are_portal(p_org) and horeca.are_rol(p_org, array['owner','finance'])
$function$;
revoke all on function horeca.poate_hotari(p_org uuid) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.proceduri_noi_anunta()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare x record; v record; n int;
begin
  for x in
    select q.user_id, count(*)::int as nr, min(q.id) as id, left(string_agg(q.title, ' · ' order by q.id), 300) as titluri
    from (select distinct p.user_id, d.id, d.title from noi d join public.profiles p on p.active and p.user_id is distinct from auth.uid()
      where case when d.role_code is not null then d.role_code in (select public.rolurile_omului(p.user_id))
          and (d.space_id is null or exists (select 1 from public.profile_spaces s where s.user_id = p.user_id and s.space_id = d.space_id) or not exists (select 1 from public.profile_spaces s where s.user_id = p.user_id))
        else exists (select 1 from public.profile_spaces s where s.user_id = p.user_id and s.space_id = d.space_id) end) q
    group by q.user_id
  loop
    -- importul pune procedurile una câte una: cele din aceeași jumătate de oră se adună în mesajul deja trimis, fără alt sunet
    select id, title, body into v from public.notifications where user_id = x.user_id and kind = 'procedura' and read_at is null and created_at > now() - interval '30 minutes' order by id desc limit 1;
    if found then
      n := coalesce(substring(v.title from '^\d+')::int, 1) + x.nr;
      update public.notifications set title = n || ' proceduri noi', body = left(v.body || ' · ' || x.titluri, 300), url = '#/' where id = v.id;
    else
      insert into public.notifications (user_id, kind, title, body, url) values (x.user_id, 'procedura', case when x.nr = 1 then 'Procedură nouă' else x.nr || ' proceduri noi' end, x.titluri, case when x.nr = 1 then '#/d/' || x.id else '#/' end);
    end if;
  end loop;
  return null;
exception when others then raise warning 'proceduri_noi_anunta: %', sqlerrm; return null;   -- o notificare nu oprește salvarea procedurii
end $function$;
revoke all on function horeca.proceduri_noi_anunta() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.productie_zi(p_zi date)
 RETURNS TABLE(locatie_id text, sectie text, produs_id bigint, produs text, unitate text, total numeric, neconfirmat numeric, comenzi integer, detalii text[])
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare o uuid := horeca.org_portal();
begin
  return query select s.locatie_id, l.sectie, l.produs_id, l.produs_nume, l.unitate, sum(l.cantitate), coalesce(sum(l.cantitate) filter (where l.stare = 'noua'), 0), count(distinct c.id)::int,
      coalesce(array_agg(l.cantitate || ' ' || l.unitate || ': ' || l.detalii order by l.id) filter (where l.detalii <> ''), '{}')
    from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id
    left join horeca.sectii_laborator s on s.organization_id = o and s.sectie = l.sectie
    where c.zi = p_zi and c.stare = 'trimisa' and l.stare <> 'refuzata' group by 1, 2, 3, 4, 5 order by 1, 2, 4;
end $function$;
revoke all on function horeca.productie_zi(p_zi date) from public, anon, authenticated, service_role;
grant execute on function horeca.productie_zi(p_zi date) to horeca_service;

CREATE OR REPLACE FUNCTION horeca.protejeaza(p_tabel text, p_serviciu_scrie boolean, p_conducere_scrie boolean)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  execute format('alter table horeca.%I enable row level security', p_tabel);
  execute format('revoke all on horeca.%I from public, anon, authenticated', p_tabel);
  execute format('grant all on horeca.%I to service_role', p_tabel);
  execute format('grant select on horeca.%I to horeca_service, authenticated', p_tabel);
  execute format('create policy serviciu_citeste on horeca.%I for select to horeca_service using (organization_id = (select horeca.org_curenta()))', p_tabel);
  execute format('create policy conducerea_citeste on horeca.%I for select to authenticated using (horeca.are_rol(organization_id, array[''owner'',''finance'']))', p_tabel);
  if p_serviciu_scrie then
    execute format('grant insert, update, delete on horeca.%I to horeca_service', p_tabel);
    execute format('alter table horeca.%I alter organization_id set default horeca.org_curenta()', p_tabel);
    execute format('create policy serviciu_scrie on horeca.%I for all to horeca_service using (organization_id = (select horeca.org_curenta())) with check (organization_id = (select horeca.org_curenta()))', p_tabel);
  end if;
  if p_conducere_scrie then
    execute format('grant insert, update, delete on horeca.%I to authenticated', p_tabel);
    execute format('create policy conducerea_scrie on horeca.%I for all to authenticated using (horeca.are_rol(organization_id, array[''owner'',''finance''])) with check (horeca.are_rol(organization_id, array[''owner'',''finance'']))', p_tabel);
  end if;
end $function$;
revoke all on function horeca.protejeaza(p_tabel text, p_serviciu_scrie boolean, p_conducere_scrie boolean) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.pune_cifre(p_text text, p_fapte jsonb)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare t text := coalesce(p_text, ''); m text;
begin
  for m in select distinct x[1] from regexp_matches(t, '\[\[([A-Za-z0-9_.-]+)\]\]', 'g') x loop
    t := replace(t, '[[' || m || ']]', coalesce(p_fapte->m->>'text', '—'));
  end loop;
  return btrim(regexp_replace(t, '\s+', ' ', 'g'));
end $function$;
revoke all on function horeca.pune_cifre(p_text text, p_fapte jsonb) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.pune_parametrii_alerte()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  insert into horeca.parametri (organization_id, cod, valoare, descriere)
  select new.id, v.* from (values
    ('alerta_push_min', 10::numeric, 'cu câte minute înainte de termen primește echipa notificarea; propunere, de confirmat'),
    ('alerta_prag_min', 15, 'peste câte minute de întârziere un pas critic devine alertă roșie; propunere, de confirmat'),
    ('alerta_pontaj_min', 15, 'la câte minute după deschidere trebuie să existe cineva pontat; propunere, de confirmat'),
    ('alerta_apeluri_zi', 0, 'câte apeluri de alertă pe zi, cel mult; 0 = fără apeluri, rămân notificarea și emailul')) v on conflict do nothing;
  return new;
end $function$;
revoke all on function horeca.pune_parametrii_alerte() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.pune_parametrii_operare()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  insert into horeca.parametri (organization_id, cod, valoare, descriere)
  select new.id, v.* from (values
    ('prag_pret', 3::numeric, 'Price Watch: creșterea de preț, în %, de la care se dă alertă'),
    ('prag_pret_anormal', 50, 'peste atât, în %, se verifică întâi unitatea de măsură sau codul'),
    ('saptamani_istoric', 8, 'câte săptămâni de vânzări se folosesc la prognoză'),
    ('z_siguranta', 1.65, 'factorul stocului de siguranță; 1,65 acoperă cam 95 din 100 de cazuri'),
    ('zile_inventar_vechi', 35, 'peste atâtea zile, stocul calculat din ultimul inventar nu mai este sigur'),
    ('prag_diferenta_pct', 2, 'diferența de inventar tolerată, în % din consum'),
    ('prag_diferenta_lei', 100, 'diferența de inventar tolerată, în lei'),
    ('pareto', 80, 'procentul din valoare acoperit de lista critică'),
    ('chei_implicite_acceptate', 0, '1 = împărțirea costurilor comune după vânzările nete este o decizie, nu o lipsă'),
    ('wa_trimite_automat', 1, '1 = comanda din WhatsApp verificată integral intră singură în portal; secția o confirmă oricum'),
    ('wa_zile_pastrare', 90, 'după atâtea zile mesajele WhatsApp se șterg; comenzile rămân'),
    ('raport_max_ore', 36, 'un raport mai vechi nu mai intră în apelul telefonic; P&L-ul are fereastra de 10 zile')) v on conflict do nothing;
  return new;
end $function$;
revoke all on function horeca.pune_parametrii_operare() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.recupereaza_pontaj(p_de date)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare c record; n int := 0; a bigint; ok boolean;
begin
  -- întâi ieșirile ratate: o tură rămasă deschisă le blochează pe toate cele de după ea. Poziția de la ieșire s-a pierdut, deci turele cu GPS le confirmă un om.
  update horeca.employee_shifts s set check_out_at = k.clock_out, status = case when s.status = 'valid' and s.metoda <> 'qr' then 'de_verificat' else s.status end,
    motiv_status = left(trim(both ' ·' from s.motiv_status || ' · ieșire preluată din pontaj'), 600)
  from public.clockings k join horeca.locatii l on l.portal_space_id = k.space_id
  where s.organization_id = l.organization_id and s.portal_clocking_id = k.id and k.clock_in >= p_de and s.check_out_at is null and s.status <> 'respins' and k.clock_out >= s.check_in_at;
  get diagnostics n = row_count;
  for c in select k.*, l.organization_id as org, l.id as loc from public.clockings k join horeca.locatii l on l.portal_space_id = k.space_id
           where k.clock_in >= p_de and not exists (select 1 from horeca.employee_shifts s where s.organization_id = l.organization_id and s.portal_clocking_id = k.id) order by k.clock_in loop
    begin
      insert into horeca.angajati (organization_id, user_id, departament) select c.org, p.user_id, public.pontaj_departament(p.role_code) from public.profiles p where p.user_id = c.user_id on conflict (organization_id, user_id) do nothing;
      select id into a from horeca.angajati where organization_id = c.org and user_id = c.user_id;
      ok := coalesce((select valoare = 1 from horeca.parametri where organization_id = c.org and cod = 'accepta_qr_fara_gps' and valabil_de_la <= current_date order by valabil_de_la desc limit 1), false);
      insert into horeca.employee_shifts (organization_id, angajat_id, locatie_id, check_in_at, check_out_at, metoda, status, motiv_status, portal_clocking_id)
      values (c.org, a, c.loc, c.clock_in, c.clock_out, 'qr', case when ok then 'valid' else 'de_verificat' end, 'preluat din pontajul QR', c.id);
      n := n + 1;
    exception when others then raise warning 'pontajul % nu s-a putut prelua: %', c.id, sqlerrm;
    end;
  end loop;
  return n;
end $function$;
revoke all on function horeca.recupereaza_pontaj(p_de date) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.regula_teren_sef(p_space text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.is_member() and (public.my_role() = 'GM' or public.vede_locatia(auth.uid(), p_space) and exists (select 1 from public.rolurile_omului(auth.uid()) r where r in ('RL','VT','SP','DP'))) $function$;
revoke all on function horeca.regula_teren_sef(p_space text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.respins_in_registru()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  insert into horeca.error_decision_log (organization_id, tip, severitate, tip_eroare, descriere, agent_sursa, gasit_de, raport_id, lucrare_id)
  values (new.organization_id, 'altele', 'high', 'raport_respins_la_audit', left('Raportul ' || new.id || ' a fost respins: ' || coalesce(nullif(new.motiv_audit, ''), 'fără motiv scris'), 1000),
    case new.agent when 'cfo' then 'agent-2-cfo' when 'supply_chain' then 'agent-3-aprovizionare' when 'inventory_fraud' then 'agent-4-inventar' else new.agent end, 'auditor', new.id, 'raport-' || new.id)
  on conflict (organization_id, raport_id) do nothing;
  return new;
end $function$;
revoke all on function horeca.respins_in_registru() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.sablon_export(p_raport text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case when p_raport in ('vanzari','vanzari_zi','incasari','totaluri_control') then 'Vânzări' when p_raport = 'achizitii' then 'NIR-uri' when p_raport in ('miscari_stoc','documente') then 'Transferuri' when p_raport in ('balanta','stat_plata','cheltuieli') then 'Balanță/Salarii'
    when p_raport in ('stoc_faptic','stoc_scriptic') then 'Inventar' when p_raport = 'retete' then 'Rețete' else p_raport end $function$;
revoke all on function horeca.sablon_export(p_raport text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.semnal(p_org uuid, p_nivel text, p_unitate text, p_motiv text, p_cheie text, p_mesaj text, p_acum timestamp with time zone DEFAULT now())
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s horeca.semnale; azi date := (p_acum at time zone 'Europe/Bucharest')::date;
begin
  -- funcția rulează cu drepturile proprietarului: apelantul se vede din rolul sesiunii, nu din current_user
  if (horeca.org_curenta() is not null or 'horeca_service' in (session_user, coalesce(current_setting('role', true), ''))) and p_org is distinct from horeca.org_curenta() then raise exception 'altă organizație'; end if;
  perform pg_advisory_xact_lock(hashtextextended('semnale:' || p_org, 0));
  insert into horeca.semnale as x (organization_id, nivel, unitate, motiv, cheie, mesaj, creat_la) values (p_org, p_nivel, p_unitate, p_motiv, p_cheie, left(p_mesaj, 400), p_acum)
  on conflict (organization_id, unitate, motiv, cheie) do update set mesaj = excluded.mesaj, nivel = excluded.nivel,
    -- pleacă din nou numai dacă s-a agravat
    trimis_la = case when excluded.nivel = 'critical' and x.nivel = 'warning' then null else x.trimis_la end
  returning * into s;
  if s.trimis_la is null and s.nivel = 'critical' and horeca.motiv_rosu(s.motiv)
     and (select count(*) from horeca.semnale x, unnest(x.pe_loc_zile) z where x.organization_id = p_org and z = azi) < 3 then
    insert into public.notifications (user_id, kind, title, body, url) select u, 'important', 'Urgent: ' || s.unitate, s.mesaj, '#/acum' from horeca.semnale_cui(p_org, azi) u;
    if found then update horeca.semnale set trimis_la = p_acum, trimis_cum = 'pe_loc', pe_loc_zile = pe_loc_zile || azi where id = s.id; end if;
  end if;
  return s.id;
end $function$;
revoke all on function horeca.semnal(p_org uuid, p_nivel text, p_unitate text, p_motiv text, p_cheie text, p_mesaj text, p_acum timestamp with time zone) from public, anon, authenticated, service_role;
grant execute on function horeca.semnal(p_org uuid, p_nivel text, p_unitate text, p_motiv text, p_cheie text, p_mesaj text, p_acum timestamp with time zone) to horeca_service, service_role;

CREATE OR REPLACE FUNCTION horeca.semnale_cui(p_org uuid, p_zi date)
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select p.user_id from public.profiles p join horeca.organization_members m on m.user_id = p.user_id and m.organization_id = p_org and m.rol = 'owner'
  where p.active and p.role_code = 'GM' and (p_zi >= coalesce((select to_date(valoare::int::text, 'YYYYMMDD') from horeca.parametri where organization_id = p_org and cod = 'semnale_toti_de_la' order by valabil_de_la desc limit 1), '-infinity')
    or p.user_id = (select anunta_pe from horeca.gesto_legatura where organization_id = p_org)) $function$;
revoke all on function horeca.semnale_cui(p_org uuid, p_zi date) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.semnale_rezumat(p_org uuid, p_acum timestamp with time zone DEFAULT now())
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare n int; corp text; ids bigint[]; azi date := (p_acum at time zone 'Europe/Bucharest')::date;
begin
  perform pg_advisory_xact_lock(hashtextextended('semnale:' || p_org, 0));
  select count(*), array_agg(id), string_agg(unitate || ': ' || mesaj, E'\n' order by r) filter (where r <= 5) into n, ids, corp
    from (select *, row_number() over (order by nivel, creat_la) r from horeca.semnale s where s.organization_id = p_org and s.trimis_la is null
      and not (s.motiv = 'vanzari_gesto' and exists (select 1 from horeca.vanzari_auto_probleme p where p.organization_id = p_org and p.id = split_part(s.cheie, '|', 1)::bigint and p.inchisa_la is not null))) x;
  if n = 0 then return 0; end if;
  insert into public.notifications (user_id, kind, title, body, url)
    select u, 'important', case when n = 1 then 'Rezumatul zilei: un lucru de văzut' else format('Rezumatul zilei: %s lucruri de văzut', n) end, corp || case when n > 5 then format(E'\nși încă %s.', n - 5) else '' end, '#/acum' from horeca.semnale_cui(p_org, azi) u;
  if not found then return 0; end if;
  update horeca.semnale set trimis_la = p_acum, trimis_cum = 'rezumat' where id = any (ids);
  return n;
end $function$;
revoke all on function horeca.semnale_rezumat(p_org uuid, p_acum timestamp with time zone) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.stoc_critic(p_org uuid)
 RETURNS TABLE(locatie_id text, cod text, denumire text, um text, minim numeric, cantitate numeric, la date)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select i.locatie_id, i.cod, i.denumire, i.um, i.minim, s.cantitate, s.zi from horeca.ingrediente_critice i left join lateral (
    select x.cantitate, x.zi from (
      (select p.cantitate, p.zi, 1 k from public.prod_stoc p join horeca.locatii l on l.organization_id = p_org and l.id = i.locatie_id and l.tip = 'laborator' and l.portal_space_id is not null where p.ingredient = i.cod and p.unitate = i.um order by p.zi desc, p.id desc limit 1)
      union all select sum(t.cantitate), t.data, 2 from horeca.stocuri t where t.organization_id = p_org and t.locatie_id = i.locatie_id and t.cod_sursa = i.cod and t.um = i.um group by t.data) x order by x.zi desc, x.k limit 1) s on true
  where i.organization_id = p_org and i.activ $function$;
revoke all on function horeca.stoc_critic(p_org uuid) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.titlu_constatare(p_agent text, p_semnal jsonb, p_rez jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case when p_semnal->>'cheie' like 'pret:%' then 'Creștere preț: ' || (p_semnal->>'articol') || coalesce(' ' || (p_rez->'fapte'->(p_semnal->>'id')->>'text'), '')
    else upper(left(p_semnal->>'indicator', 1)) || substr(p_semnal->>'indicator', 2) || coalesce(' · ' || (p_rez->'locatii'->(p_semnal->>'locatie')->>'nume'), '') end
$function$;
revoke all on function horeca.titlu_constatare(p_agent text, p_semnal jsonb, p_rez jsonb) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.tura_maxima(p_org uuid)
 RETURNS interval
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select make_interval(mins => (60 * coalesce((select valoare from horeca.parametri where organization_id = p_org and cod = 'tura_maxima_ore' and valabil_de_la <= current_date order by valabil_de_la desc limit 1), 16))::int)
$function$;
revoke all on function horeca.tura_maxima(p_org uuid) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.urgente(p_org uuid, p_acum timestamp with time zone DEFAULT now())
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare acum timestamp := p_acum at time zone 'Europe/Bucharest'; azi date := acum::date; x record; par numeric;
begin
  for x in select s.*, l.nume from horeca.stoc_critic(p_org) s join horeca.locatii l on l.organization_id = p_org and l.id = s.locatie_id where s.cantitate <= 0 and s.la >= azi - 1 loop
    perform horeca.semnal(p_org, 'critical', x.nume, 'stoc_zero_critic', x.cod || '|' || x.la, format('Stoc 0: %s.', x.denumire), p_acum);
  end loop;
  -- pragul: pierdere_zi_prag sau, pentru o singură locație, pierdere_zi_prag.LOCATIE
  for x in select m.locatie_id, m.data, l.nume, sum(m.cantitate * m.cost_unitar_fara_tva) v from horeca.miscari_stoc m join horeca.locatii l on l.organization_id = p_org and l.id = m.locatie_id
      where m.organization_id = p_org and m.tip_miscare = 'pierdere' and m.data between azi - 1 and azi group by 1, 2, 3 having bool_and(m.cost_unitar_fara_tva is not null) loop
    select p.valoare into par from horeca.parametri p where p.organization_id = p_org and p.cod in ('pierdere_zi_prag', 'pierdere_zi_prag.' || x.locatie_id) and p.valabil_de_la <= x.data order by length(p.cod) desc, p.valabil_de_la desc limit 1;
    if x.v > par then perform horeca.semnal(p_org, 'critical', x.nume, 'pierdere_peste_prag', x.data::text, format('Pierdere de %s lei pe %s, peste pragul de %s lei.', round(x.v), to_char(x.data, 'DD.MM'), round(par)), p_acum); end if;
    par := null;
  end loop;
  -- închis față de program: după deschidere plus toleranța hotărâtă, nimeni nu este pontat acolo și nimeni nu a fost azi
  select p.valoare into par from horeca.parametri p where p.organization_id = p_org and p.cod = 'inchis_dupa_minute' and p.valabil_de_la <= azi order by p.valabil_de_la desc limit 1;
  if par is not null then
    for x in select l.id, l.nume, e.deschide from horeca.locatii l cross join lateral (select v.stare, v.deschide, v.inchide from horeca.location_schedule v where v.organization_id = p_org and v.location_id = l.id and (v.zi = azi or v.zi is null and v.zi_saptamana = extract(isodow from azi)) order by v.zi is null, not v.specific limit 1) e
        where l.organization_id = p_org and l.activa and l.tip = 'magazin' and e.stare = 'deschis' and acum::time > e.deschide + make_interval(mins => par::int) and acum::time < e.inchide
          and not exists (select 1 from public.clockings c where c.space_id = l.portal_space_id and (c.clock_in at time zone 'Europe/Bucharest')::date = azi) loop
      perform horeca.semnal(p_org, 'critical', x.nume, 'locatie_inchisa_neanuntat', azi::text, format('Trebuia deschis la %s. Nimeni nu este pontat acolo.', to_char(x.deschide, 'HH24:MI')), p_acum);
    end loop;
  end if;
end $function$;
revoke all on function horeca.urgente(p_org uuid, p_acum timestamp with time zone) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.vede_locatia(p_org uuid, p_loc text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (select 1 from horeca.organization_members m join horeca.organizations o on o.id = m.organization_id
                 where m.organization_id = p_org and m.user_id = (select auth.uid()) and m.activ and o.activa
                   and (m.rol in ('owner','finance') or (m.rol = 'manager' and p_loc = any (m.locatii))))
$function$;
revoke all on function horeca.vede_locatia(p_org uuid, p_loc text) from public, anon, authenticated, service_role;
grant execute on function horeca.vede_locatia(p_org uuid, p_loc text) to authenticated;

CREATE OR REPLACE FUNCTION horeca.verifica_gps(p_org uuid, p_loc text, p_lat double precision, p_lng double precision, p_acc double precision)
 RETURNS TABLE(distanta numeric, in_zona boolean, motiv text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare l horeca.locatii; d numeric; acc_max numeric;
begin
  select * into strict l from horeca.locatii where organization_id = p_org and id = p_loc;
  select valoare into acc_max from horeca.parametri where organization_id = p_org and cod = 'gps_acuratete_max_m' and valabil_de_la <= current_date order by valabil_de_la desc limit 1;
  if p_lat is null or p_lng is null or p_acc is null then return query select null::numeric, false, 'telefonul nu a trimis poziția'; return; end if;
  -- NaN trece de comparațiile obișnuite, deci intervalul se cere explicit
  if not (p_lat between -90 and 90 and p_lng between -180 and 180 and p_acc >= 0 and p_acc < 100000) then return query select null::numeric, false, 'poziție invalidă'; return; end if;
  if l.geofence is null then return query select null::numeric, false, 'locația nu are zonă GPS setată'; return; end if;
  d := round(extensions.st_distance(l.geofence, extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography)::numeric, 1);
  if p_acc > coalesce(acc_max, 100) then return query select d, false, 'semnal GPS slab';
  elsif d > l.raza_m then return query select d, false, 'în afara zonei locației';
  else return query select d, true, ''; end if;
end $function$;
revoke all on function horeca.verifica_gps(p_org uuid, p_loc text, p_lat double precision, p_lng double precision, p_acc double precision) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.zi_program(p_zi date, p_stare text, p_locatie text DEFAULT NULL::text, p_motiv text DEFAULT ''::text, p_slug text DEFAULT 'madame-magnifique'::text)
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare o uuid;
begin
  select id into strict o from horeca.organizations where slug = p_slug;
  insert into horeca.zile_program (organization_id, zi, locatie_id, stare, motiv) values (o, p_zi, p_locatie, p_stare, p_motiv)
  on conflict (organization_id, zi, locatie_id) do update set stare = excluded.stare, motiv = excluded.motiv;
  return to_char(p_zi, 'DD.MM.YYYY') || ', ' || coalesce(p_locatie, 'toate locațiile') || ': ' || p_stare;
end $function$;
revoke all on function horeca.zi_program(p_zi date, p_stare text, p_locatie text, p_motiv text, p_slug text) from public, anon, authenticated, service_role;

reset search_path;
reset check_function_bodies;
