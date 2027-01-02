-- Comenzi din WhatsApp
-- Reconstituită din structura bazei live (citire, 29 decembrie 2026). Conține doar structură, fără date.
-- ATENȚIE: pe baza live aceste obiecte există deja. Fișierul se rulează numai pe o bază nouă, după 0056.
do $garda$ begin
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    if exists (select 1 from supabase_migrations.schema_migrations where version = '20261224010304') then
      raise exception 'Structura din 0063_whatsapp există deja în această bază. Nu se rulează aici.';
    end if;
  end if;
end $garda$;
set check_function_bodies = off;
set search_path = public, extensions;

CREATE OR REPLACE FUNCTION horeca.curata_whatsapp()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare n int; poze text[] := array(select horeca.wa_poze_expirate());
begin
  update horeca.wa_mesaje m set text = '', expeditor = '' where m.organization_id = horeca.org_curenta() and m.media_path = any (poze) and (m.text, m.expeditor) is distinct from ('', '');
  delete from horeca.wa_mesaje m where m.organization_id = horeca.org_curenta() and m.id in (select id from horeca.wa_mesaje_expirate()) and (m.media_path is null or m.media_path <> all (poze));
  get diagnostics n = row_count;
  update horeca.wa_comenzi c set text_original = '' where c.organization_id = horeca.org_curenta() and c.status <> 'de_confirmat' and c.text_original <> ''
    and not exists (select 1 from horeca.wa_mesaje m where m.organization_id = c.organization_id and m.id = any (c.mesaje));
  return n;
end $function$;
revoke all on function horeca.curata_whatsapp() from public, anon, authenticated, service_role;
grant execute on function horeca.curata_whatsapp() to horeca_service;

CREATE OR REPLACE FUNCTION horeca.wa_anunta()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare om uuid; n text;
begin
  select c.responsabil_user_id, c.nume into om, n from horeca.wa_conversatii c where c.organization_id = new.organization_id and c.chat_id = new.chat_id;
  if om is not null and horeca.are_portal(new.organization_id) and jsonb_array_length(new.de_verificat) > 0 then
    insert into public.notifications (user_id, kind, title, body, url) values (om, 'comanda', 'Comandă din WhatsApp de verificat', n || ': ' || (new.de_verificat->>0), '#/comenzi?wa=1');
  end if;
  return new;
end $function$;
revoke all on function horeca.wa_anunta() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.wa_aplica(p_org uuid, p_id bigint, p_propunere jsonb, p_om uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare w horeca.wa_comenzi; v bigint; ver timestamptz; sub text := current_setting('request.jwt.claim.sub', true); cl text := current_setting('request.jwt.claims', true);
begin
  select * into w from horeca.wa_comenzi where organization_id = p_org and id = p_id for update;
  if w.id is null then raise exception 'Propunerea nu există.'; end if;
  if w.status <> 'de_confirmat' then raise exception 'Propunerea este deja rezolvată.'; end if;
  perform set_config('request.jwt.claim.sub', p_om::text, true), set_config('request.jwt.claims', jsonb_build_object('sub', p_om, 'role', 'authenticated')::text, true);
  if w.actiune in ('comanda_noua','modificare') then
    if w.actiune = 'modificare' and coalesce(p_propunere->>'id', '') = '' then raise exception 'Alege comanda care se schimbă.'; end if;
    -- propunerea este o fotografie a comenzii: dacă între timp comanda s-a schimbat, salvarea ei ar șterge schimbările. Versiunea se ia din propunerea păstrată; formularul nu o trimite.
    if w.actiune = 'modificare' then
      select c.updated_at into ver from public.cmd_comenzi c where c.id = (p_propunere->>'id')::bigint and c.stare = 'trimisa' for update;
      if found and ver is distinct from (w.propunere->>'versiune')::timestamptz then
        raise exception 'Comanda s-a schimbat între timp. Fă schimbarea din lista de comenzi, apoi respinge propunerea.';
      end if;
    end if;
    v := public.cmd_salveaza(p_propunere);
    insert into public.cmd_poze (comanda_id, path) select v, x from unnest(w.poze) x on conflict do nothing;
  elsif w.actiune = 'anulare' then
    v := (p_propunere->>'id')::bigint;
    if v is null then raise exception 'Alege comanda care se anulează.'; end if;
    perform public.cmd_anuleaza(v, coalesce(nullif(p_propunere->>'motiv', ''), 'anulată pe WhatsApp'));
  else
    v := (public.eveniment_pune(null, p_propunere->>'titlu', p_propunere->>'client', (p_propunere->>'zi')::date, (p_propunere->>'ora_start')::time, nullif(p_propunere->>'ora_sfarsit', '')::time,
          p_propunere->>'loc', p_propunere->>'detalii', array[p_om])->>'id')::bigint;
  end if;
  perform set_config('request.jwt.claim.sub', coalesce(sub, ''), true), set_config('request.jwt.claims', coalesce(cl, ''), true);
  update horeca.wa_comenzi set status = 'trimisa', portal_id = v, propunere = p_propunere, decis_de = p_om, decis_la = now() where organization_id = p_org and id = p_id;
  return v;
end $function$;
revoke all on function horeca.wa_aplica(p_org uuid, p_id bigint, p_propunere jsonb, p_om uuid) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.wa_catalog()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare o uuid := horeca.org_portal();
begin
  return jsonb_build_object(
    'produse', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'nume', p.nume, 'sectie', p.sectie, 'unitate', p.unitate, 'optiuni', p.optiuni) order by p.id) from public.cmd_produse p where p.activ), '[]'),
    'clienti', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'nume', c.nume, 'livrare', c.livrare, 'ora', c.ora, 'aviz_pe', c.aviz_pe) order by c.id) from public.cmd_clienti c where c.activ), '[]'),
    'sectii', coalesce((select jsonb_agg(jsonb_build_object('cod', s.cod, 'nume', s.nume) order by s.position) from public.cmd_sectii s), '[]'));
end $function$;
revoke all on function horeca.wa_catalog() from public, anon, authenticated, service_role;
grant execute on function horeca.wa_catalog() to horeca_service;

CREATE OR REPLACE FUNCTION horeca.wa_comenzi_active(p_client bigint, p_space text, p_de date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare o uuid := horeca.org_portal();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'fel', c.fel, 'zi', c.zi, 'ora', c.ora, 'nota', c.nota, 'client_nume', c.client_nume, 'client_id', c.client_id, 'space_id', c.space_id, 'livrare', c.livrare, 'aviz_pe', c.aviz_pe, 'tura', c.tura, 'telefon', c.telefon, 'avans', c.avans, 'versiune', c.updated_at,
      'linii', (select jsonb_agg(jsonb_build_object('id', l.id, 'produs_id', l.produs_id, 'produs_nume', l.produs_nume, 'sectie', l.sectie, 'cantitate', l.cantitate, 'unitate', l.unitate, 'detalii', l.detalii) order by l.id) from public.cmd_linii l where l.comanda_id = c.id)) order by c.zi, c.id)
    from public.cmd_comenzi c where c.stare = 'trimisa' and c.zi >= p_de and ((p_client is not null and c.client_id = p_client) or (p_client is null and p_space is not null and c.fel <> 'b2b' and c.space_id = p_space))), '[]');
end $function$;
revoke all on function horeca.wa_comenzi_active(p_client bigint, p_space text, p_de date) from public, anon, authenticated, service_role;
grant execute on function horeca.wa_comenzi_active(p_client bigint, p_space text, p_de date) to horeca_service;

CREATE OR REPLACE FUNCTION horeca.wa_mesaje_expirate()
 RETURNS SETOF horeca.wa_mesaje
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select m.* from horeca.wa_mesaje m where m.organization_id = horeca.org_curenta()
    and (m.status <> 'nou' or not exists (select 1 from horeca.wa_conversatii w where w.organization_id = m.organization_id and w.chat_id = m.chat_id and w.activ))
    and m.trimis_la < now() - make_interval(days => coalesce((select least(greatest(valoare, 7), 730)::int from horeca.parametri p where p.organization_id = m.organization_id and p.cod = 'wa_zile_pastrare' and p.valabil_de_la <= current_date order by p.valabil_de_la desc limit 1), 90))
$function$;
revoke all on function horeca.wa_mesaje_expirate() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.wa_poate(w horeca.wa_comenzi)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select horeca.are_portal(w.organization_id) and (public.cmd_birou() or (w.actiune <> 'eveniment' and exists (select 1 from horeca.wa_conversatii c join horeca.locatii l on l.organization_id = c.organization_id and l.id = c.locatie_id
    where c.organization_id = w.organization_id and c.chat_id = w.chat_id and c.tip <> 'b2b' and public.is_member() and public.can_see_space(l.portal_space_id))))
$function$;
revoke all on function horeca.wa_poate(w horeca.wa_comenzi) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.wa_poze_expirate()
 RETURNS SETOF text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with e as (select id, media_path from horeca.wa_mesaje_expirate())
  select distinct e.media_path from e where e.media_path like horeca.org_curenta()::text || '/%'
    and not exists (select 1 from horeca.wa_mesaje m where m.organization_id = horeca.org_curenta() and m.media_path = e.media_path and m.id not in (select id from e))
    and not exists (select 1 from horeca.wa_comenzi c where c.organization_id = horeca.org_curenta() and e.media_path = any (c.poze))
    and not exists (select 1 from horeca.cunostinte k where k.organization_id = horeca.org_curenta() and k.media_path = e.media_path)
$function$;
revoke all on function horeca.wa_poze_expirate() from public, anon, authenticated, service_role;
grant execute on function horeca.wa_poze_expirate() to horeca_service;

CREATE OR REPLACE FUNCTION horeca.wa_trimite_automat(p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare o uuid := horeca.org_portal(); w horeca.wa_comenzi; om uuid; v bigint;
begin
  select * into w from horeca.wa_comenzi where organization_id = o and id = p_id;
  if w.actiune <> 'comanda_noua' or jsonb_array_length(w.de_verificat) > 0 or w.status <> 'de_confirmat' then raise exception 'Propunerea cere confirmarea unui om.'; end if;
  select c.responsabil_user_id into om from horeca.wa_conversatii c join public.profiles p on p.user_id = c.responsabil_user_id and p.active where c.organization_id = o and c.chat_id = w.chat_id and c.activ;
  if om is null then return jsonb_build_object('eroare', 'conversația nu are un responsabil activ în portal'); end if;
  begin
    v := horeca.wa_aplica(o, p_id, w.propunere, om);
  exception when others then return jsonb_build_object('eroare', sqlerrm); end;
  return jsonb_build_object('portal_id', v);
end $function$;
revoke all on function horeca.wa_trimite_automat(p_id bigint) from public, anon, authenticated, service_role;
grant execute on function horeca.wa_trimite_automat(p_id bigint) to horeca_service;

CREATE OR REPLACE FUNCTION public.wa_de_confirmat()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'actiune', w.actiune, 'conversatie', c.nume, 'propunere', w.propunere, 'text', w.text_original, 'de_verificat', w.de_verificat, 'poze', w.poze, 'creat_la', w.creat_la) order by w.id), '[]')
  from horeca.wa_comenzi w join horeca.wa_conversatii c on c.organization_id = w.organization_id and c.chat_id = w.chat_id
  where w.status = 'de_confirmat' and horeca.wa_poate(w)
$function$;
revoke all on function public.wa_de_confirmat() from public, anon, authenticated, service_role;
grant execute on function public.wa_de_confirmat() to authenticated;

CREATE OR REPLACE FUNCTION public.wa_decide(p_id bigint, p_accepta boolean, p_propunere jsonb DEFAULT NULL::jsonb)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare w horeca.wa_comenzi;
begin
  select * into w from horeca.wa_comenzi x where x.id = p_id and x.status = 'de_confirmat' and horeca.are_portal(x.organization_id);
  if w.id is null or not horeca.wa_poate(w) then raise exception 'Propunerea nu există sau este deja rezolvată.'; end if;
  if p_accepta then return horeca.wa_aplica(w.organization_id, w.id, coalesce(p_propunere, w.propunere), auth.uid()); end if;
  update horeca.wa_comenzi set status = 'respinsa', decis_de = auth.uid(), decis_la = now() where organization_id = w.organization_id and id = w.id and status = 'de_confirmat';
  if not found then raise exception 'Propunerea este deja rezolvată.'; end if;   -- un coleg a acceptat-o chiar acum
  return null;
end $function$;
revoke all on function public.wa_decide(p_id bigint, p_accepta boolean, p_propunere jsonb) from public, anon, authenticated, service_role;
grant execute on function public.wa_decide(p_id bigint, p_accepta boolean, p_propunere jsonb) to authenticated;

CREATE OR REPLACE FUNCTION public.wa_poza_firmei(p_path text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.cmd_birou() and exists (select 1 from horeca.organizations o where o.id::text = split_part(p_path, '/', 1) and horeca.are_portal(o.id))
$function$;
revoke all on function public.wa_poza_firmei(p_path text) from public, anon, authenticated, service_role;
grant execute on function public.wa_poza_firmei(p_path text) to authenticated;

CREATE OR REPLACE FUNCTION public.wa_vede_poza(p_path text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  return exists (select 1 from horeca.wa_comenzi w where w.status = 'de_confirmat' and p_path = any (w.poze) and horeca.wa_poate(w));
end $function$;
revoke all on function public.wa_vede_poza(p_path text) from public, anon, authenticated, service_role;
grant execute on function public.wa_vede_poza(p_path text) to authenticated;

reset search_path;
reset check_function_bodies;
