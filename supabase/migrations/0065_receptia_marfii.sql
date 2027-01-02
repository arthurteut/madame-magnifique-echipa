-- Recepția mărfii și facturile
-- Reconstituită din structura bazei live (citire, 29 decembrie 2026). Conține doar structură, fără date.
-- ATENȚIE: pe baza live aceste obiecte există deja. Fișierul se rulează numai pe o bază nouă, după 0056.
do $garda$ begin
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    if exists (select 1 from supabase_migrations.schema_migrations where version = '20261224010304') then
      raise exception 'Structura din 0065_receptia_marfii există deja în această bază. Nu se rulează aici.';
    end if;
  end if;
end $garda$;
set check_function_bodies = off;
set search_path = public, extensions;

CREATE OR REPLACE FUNCTION public.facturi_date()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare de timestamptz := ((now() at time zone 'Europe/Bucharest')::date - 1)::timestamp at time zone 'Europe/Bucharest';
begin
  perform public.rec_cere_gestiune();
  return jsonb_build_object(
    'facturi', coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'furnizor', f.furnizor, 'cui', f.furnizor_cui, 'numar', f.numar, 'data', f.data_facturii, 'total', f.total, 'fara_tva', f.rezultat->'fara_tva', 'tva', f.rezultat->'tva', 'intra', f.rezultat->'intra', 'lipsa', f.rezultat->'lipsa', 'loc', f.space_id, 'sursa', f.sursa,
        'poza', z.cale, 'pas', case when jsonb_array_length(f.probleme) > 0 then 'intreaba' when f.cerut > f.lucrat then 'lucreaza' when f.stare = 'GATA' then 'gata' else 'numara' end,
        'probleme', f.probleme, 'linii', coalesce(f.rezultat->'linii', '[]'), 'expira', (select coalesce(jsonb_object_agg(l.linie, l.expira), '{}') from public.rec_linii l where l.factura_id = f.id and not l.scoasa and l.expira is not null), 'numarat_de', public.rec_nume(f.numarat_de), 'numarat_la', f.numarat_la, 'pe_telefon', f.pe_telefon) order by f.creat_la, f.id)
      from public.rec_facturi f left join public.rec_poze z on z.id = f.poza_id where f.introdusa_la is null and f.inchisa_la is null), '[]'),
    'poze', coalesce((select jsonb_agg(jsonb_build_object('loc', z.space_id, 'cale', z.cale, 'de', public.rec_nume(z.facuta_de), 'la', z.la) order by z.la) from public.rec_poze z where z.citita_la is null), '[]'),
    'incheiate', coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'furnizor', f.furnizor, 'numar', f.numar, 'total', f.total, 'de', public.rec_nume(coalesce(f.introdusa_de, f.inchisa_de)), 'la', coalesce(f.introdusa_la, f.inchisa_la), 'ca', coalesce(f.inchis_ca, 'introdusa')) order by coalesce(f.introdusa_la, f.inchisa_la) desc)
      from public.rec_facturi f where coalesce(f.introdusa_la, f.inchisa_la) >= de), '[]'));
end $function$;
revoke all on function public.facturi_date() from public, anon, authenticated, service_role;
grant execute on function public.facturi_date() to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.facturi_inapoi(p_factura bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare f public.rec_facturi;
begin
  perform public.rec_cere_gestiune(); select * into f from public.rec_facturi where id = p_factura for update;
  if coalesce(f.introdusa_de, f.inchisa_de) is distinct from auth.uid() or coalesce(f.introdusa_la, f.inchisa_la) < now() - interval '2 minutes' or f.inchis_ca = 'recitire' then raise exception 'Nu se mai poate da înapoi.'; end if;
  delete from public.rec_preturi where factura_id = f.id;
  begin update public.rec_facturi set introdusa_de = null, introdusa_la = null, inchisa_de = null, inchisa_la = null, inchis_ca = null where id = f.id;
  exception when unique_violation then raise exception 'Factura a intrat din nou între timp.'; end;
  perform public.act(auth.uid(), f.space_id, 'livrare', 'a dat înapoi factura de la ' || f.furnizor, '#/facturi');
  return public.facturi_date();
end $function$;
revoke all on function public.facturi_inapoi(p_factura bigint) from public, anon, authenticated, service_role;
grant execute on function public.facturi_inapoi(p_factura bigint) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.facturi_inchide(p_factura bigint, p_ca text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare f public.rec_facturi := public.rec_deschisa(p_factura);
begin
  if p_ca is null or p_ca not in ('mana', 'nu', 'recitire') or (p_ca = 'recitire' and f.poza_id is null) then raise exception 'Alege ce se întâmplă cu factura.'; end if;
  update public.rec_facturi set inchisa_de = auth.uid(), inchisa_la = now(), inchis_ca = p_ca where id = f.id;
  if p_ca = 'recitire' then update public.rec_poze set citita_la = null where id = f.poza_id; end if;
  perform public.act(auth.uid(), f.space_id, 'livrare', case p_ca when 'mana' then 'a introdus de mână factura de la ' when 'nu' then 'a scos de pe listă factura de la ' else 'a cerut să se citească din nou factura de la ' end || f.furnizor, '#/facturi');
  return public.facturi_date();
end $function$;
revoke all on function public.facturi_inchide(p_factura bigint, p_ca text) from public, anon, authenticated, service_role;
grant execute on function public.facturi_inchide(p_factura bigint, p_ca text) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.facturi_introdusa(p_factura bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare f public.rec_facturi := public.rec_deschisa(p_factura);
begin
  if f.stare <> 'GATA' or f.cerut > f.lucrat or jsonb_array_length(f.probleme) > 0 then raise exception 'Factura s-a schimbat. Reîncarcă pagina.'; end if;
  update public.rec_facturi set introdusa_de = auth.uid(), introdusa_la = now() where id = f.id;
  insert into public.rec_preturi (factura_id, linie, produs, data, furnizor, pret) select f.id, l->>'linie', l->>'produs', f.data_facturii, f.furnizor, (l->>'pret')::numeric from jsonb_array_elements(f.rezultat->'linii') l where (l->>'pret')::numeric > 0;
  perform public.act(auth.uid(), f.space_id, 'livrare', 'a introdus în Gesto marfa de la ' || f.furnizor, '#/facturi');
  return public.facturi_date();
end $function$;
revoke all on function public.facturi_introdusa(p_factura bigint) from public, anon, authenticated, service_role;
grant execute on function public.facturi_introdusa(p_factura bigint) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.facturi_produse()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin perform public.rec_cere_gestiune();
  return (select coalesce(jsonb_agg(jsonb_build_object('cod', cod, 'nume', nume, 'um', um) order by nume), '[]') from public.rec_produse where activ); end $function$;
revoke all on function public.facturi_produse() from public, anon, authenticated, service_role;
grant execute on function public.facturi_produse() to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.facturi_raspunde(p_factura bigint, p_cod text, p_linie text, p_raspuns jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare f public.rec_facturi := public.rec_deschisa(p_factura); l jsonb; fel text := p_raspuns->>'fel'; k numeric;
  despre_produs constant text[] := array['PRODUS_NOU', 'PRODUS_DISPARUT', 'UNITATE_SCHIMBATA', 'AMBALAJ_SCHIMBAT', 'COD_REFOLOSIT', 'FACTOR'];
begin
  if p_cod = 'PRODUS' then            -- „ce produs e acesta?”; merge și fără întrebare, ca o legătură greșită să se poată îndrepta
    select x into l from jsonb_array_elements(f.rezultat->'linii') x where x->>'linie' = p_linie;
    if l is null then raise exception 'Linia nu mai este pe factură.'; end if;
    if coalesce(l->>'cheie', '') = '' then raise exception 'Linia nu are nume. Cere altă factură sau introdu-o de mână.'; end if;
    if fel not in ('marfa', 'garantie', 'serviciu') or fel is null then raise exception 'Alege produsul.'; end if;
    if fel = 'marfa' then
      if not exists (select 1 from public.rec_produse where cod = p_raspuns->>'produs' and activ) then raise exception 'Alege produsul din listă.'; end if;
      if coalesce(p_raspuns->>'factor', '') !~ '^[0-9]{1,8}([.][0-9]{1,6})?$' then raise exception 'Scrie cât intră în stoc dintr-o unitate de pe factură.'; end if;
      k := (p_raspuns->>'factor')::numeric; if k <= 0 or k > 10000000 then raise exception 'Scrie cât intră în stoc dintr-o unitate de pe factură.'; end if;
    end if;
    insert into public.rec_legaturi as g (furnizor_cui, cheie, fel, produs, um_factura, factor, confirmat_pe, de) values (f.furnizor_cui, l->>'cheie', fel, case when fel = 'marfa' then p_raspuns->>'produs' end, case when fel = 'marfa' then l->>'um_factura' end, k, l->>'cheie_nume', auth.uid())
      on conflict (furnizor_cui, cheie) do update set fel = excluded.fel, produs = excluded.produs, um_factura = excluded.um_factura, factor = excluded.factor, confirmat_pe = excluded.confirmat_pe, de = excluded.de, la = now();
    -- Aceeași marfă pe celelalte facturi deschise ale furnizorului: nu se întreabă de două ori.
    update public.rec_facturi x set cerut = cerut + 1, probleme = (select coalesce(jsonb_agg(p order by n), '[]') from jsonb_array_elements(x.probleme) with ordinality e(p, n) where not (p->>'cod' = any (despre_produs) and p->>'cheie' is not distinct from l->>'cheie'))
      where x.furnizor_cui = f.furnizor_cui and x.introdusa_la is null and x.inchisa_la is null and exists (select 1 from jsonb_array_elements(x.rezultat->'linii') y where y->>'cheie' = l->>'cheie');
  else
    if not exists (select 1 from jsonb_array_elements(f.probleme) p where p->>'cod' = p_cod and p->>'linie' is not distinct from p_linie) then raise exception 'Întrebarea are deja răspuns. Reîncarcă pagina.'; end if;
    if p_cod = 'FURNIZOR_NOU' then
      insert into public.rec_furnizori (cui, nume, confirmat_de) values (f.furnizor_cui, f.furnizor, auth.uid()) on conflict do nothing;
      update public.rec_facturi x set cerut = cerut + 1, probleme = (select coalesce(jsonb_agg(p order by n), '[]') from jsonb_array_elements(x.probleme) with ordinality e(p, n) where p->>'cod' <> 'FURNIZOR_NOU') where x.furnizor_cui = f.furnizor_cui and x.introdusa_la is null and x.inchisa_la is null;
    elsif p_cod = 'IN_PLUS' and p_raspuns->>'fa' = 'renumara' then
      insert into public.notifications (user_id, kind, title, body, url, space_id) values (f.numarat_de, 'important', 'Numără din nou: ' || f.furnizor, 'Au ieșit mai multe decât pe factură.', '#/receptie?s=' || f.space_id || '&f=' || f.id, f.space_id);
      perform public.act(auth.uid(), f.space_id, 'livrare', 'a cerut să se numere din nou marfa de la ' || f.furnizor, '#/receptie?s=' || f.space_id || '&f=' || f.id);
      perform public.rec_renumara(f.id);
      -- Locul se știe acum: marfa e acolo unde s-a numărat prima dată.
      update public.rec_facturi set space_id = f.space_id where id = f.id;
    elsif p_cod in ('PRET_ZERO', 'CITIRE_NESIGURA', 'SEAMANA', 'IN_PLUS') then
      update public.rec_facturi x set cerut = cerut + 1, probleme = (select coalesce(jsonb_agg(p order by n), '[]') from jsonb_array_elements(x.probleme) with ordinality e(p, n) where not (p->>'cod' = p_cod and p->>'linie' is not distinct from p_linie)) where x.id = f.id;
    else raise exception 'La aceasta nu ajunge un răspuns: cere factura corectă sau introdu-o de mână.'; end if;
  end if;
  insert into public.rec_raspunsuri (factura_id, cod, linie, raspuns, de) values (f.id, p_cod, p_linie, coalesce(p_raspuns, '{}'), auth.uid());
  return public.facturi_date();
end $function$;
revoke all on function public.facturi_raspunde(p_factura bigint, p_cod text, p_linie text, p_raspuns jsonb) from public, anon, authenticated, service_role;
grant execute on function public.facturi_raspunde(p_factura bigint, p_cod text, p_linie text, p_raspuns jsonb) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.rec_agent_ia()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object('pornita', s.pornita, 'firma_cui', s.firma_cui,
    'produse', coalesce((select jsonb_object_agg(cod, jsonb_build_object('nume', nume, 'um', um)) from public.rec_produse where activ), '{}'),
    'furnizori', coalesce((select jsonb_object_agg(cui, jsonb_build_object('nume', nume)) from public.rec_furnizori), '{}'),
    'legaturi', coalesce((select jsonb_agg(jsonb_build_object('cui', furnizor_cui, 'cheie', cheie, 'fel', fel, 'produs', produs, 'um_factura', um_factura, 'factor', trim_scale(factor)::text, 'confirmat_pe', confirmat_pe)) from public.rec_legaturi), '[]'),
    'preturi', coalesce((select jsonb_agg(jsonb_build_object('produs', produs, 'data', data, 'furnizor', furnizor, 'pret', trim_scale(pret)::text)) from (select distinct on (produs, data) * from public.rec_preturi order by produs, data desc, factura_id desc) p), '[]'),
    'facturi', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'cui', furnizor_cui, 'numar', numar, 'data', data_facturii, 'total', total::text)) from public.rec_facturi where inchis_ca is distinct from 'nu' and inchis_ca is distinct from 'recitire'), '[]'),
    'poze', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'loc', space_id, 'cale', cale) order by id) from public.rec_poze where citita_la is null), '[]'),
    'de_lucru', coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'cerut', f.cerut, 'citita', f.citita, 'loc', f.space_id,
        'acceptate', (select coalesce(jsonb_agg(distinct jsonb_build_array(r.cod, r.linie)), '[]') from public.rec_raspunsuri r where r.factura_id = f.id and not r.anulat and r.cod in ('PRET_ZERO', 'CITIRE_NESIGURA', 'SEAMANA', 'IN_PLUS') and r.raspuns->>'fa' is distinct from 'renumara'),
        'numarat', case when f.numarat_la is not null then (select coalesce(jsonb_object_agg(l.linie, jsonb_build_object('n', trim_scale(l.numarat)::text, 'pe', l.pe::text)), '{}') from public.rec_linii l where l.factura_id = f.id and not l.scoasa and l.numarat is not null) end) order by f.id)
      from public.rec_facturi f where f.cerut > f.lucrat and f.introdusa_la is null and f.inchisa_la is null), '[]')) from public.rec_setari s where s.id = 1
$function$;
revoke all on function public.rec_agent_ia() from public, anon, authenticated, service_role;
grant execute on function public.rec_agent_ia() to service_role;

CREATE OR REPLACE FUNCTION public.rec_agent_pune(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare f public.rec_facturi; nou boolean := p->>'id' is null; z public.rec_poze;
begin
  if nou then
    if p->>'poza_id' is not null then select * into z from public.rec_poze where id = (p->>'poza_id')::bigint for update; if z.id is null or z.citita_la is not null then return jsonb_build_object('stare', 'poza_citita'); end if; end if;
    insert into public.rec_facturi (space_id, loc_stiut, furnizor, furnizor_cui, numar, data_facturii, total, sursa, poza_id, citita, comandata_de)
      values (coalesce(p->>'loc', z.space_id), coalesce(p->>'loc', z.space_id) is not null, coalesce(nullif(left(btrim(p->>'furnizor'), 160), ''), 'Furnizor fără nume'), coalesce(p->>'cui', ''), coalesce(p->>'numar', ''), nullif(p->>'data', '')::date, (p->>'total')::numeric, coalesce(p->>'sursa', 'e-factura'), z.id, p->'citita', (p->>'comandata_de')::uuid)
      on conflict do nothing returning * into f;
    if z.id is not null then update public.rec_poze set citita_la = now() where id = z.id; end if;
    if f.id is null then return jsonb_build_object('stare', 'exista'); end if;
  else
    select * into f from public.rec_facturi where id = (p->>'id')::bigint for update;
    if f.id is null or f.cerut <> (p->>'cerut')::int or f.introdusa_la is not null or f.inchisa_la is not null then return jsonb_build_object('stare', 'invechit'); end if;
  end if;
  if jsonb_typeof(p->'linii') = 'array' then       -- fără linii: agentul nu a putut socoti; ce s-a numărat rămâne
  insert into public.rec_linii (factura_id, linie, pozitie, produs, detaliu, unitate, cantitate, pe) select f.id, x.linie, x.pozitie, left(x.produs, 160), coalesce(x.detaliu, ''), x.unitate, x.cantitate, coalesce(x.pe, 1)
    from jsonb_to_recordset(p->'linii') x(linie text, pozitie int, produs text, detaliu text, unitate text, cantitate numeric, pe int) on conflict (factura_id, linie) do nothing;
  update public.rec_linii l set scoasa = not exists (select 1 from jsonb_to_recordset(p->'linii') x(linie text) where x.linie = l.linie) where l.factura_id = f.id;
  end if;
  update public.rec_facturi set rezultat = coalesce(p->'rezultat', rezultat), probleme = coalesce(p->'probleme', '[]'), stare = p->>'stare', pe_telefon = (p->>'pe_telefon')::boolean, lucrat = f.cerut where id = f.id returning * into f;
  -- S-a aflat că o linie e marfă abia după numărat: se mai numără o dată.
  if f.numarat_la is not null and exists (select 1 from public.rec_linii l where l.factura_id = f.id and not l.scoasa and l.numarat is null) then perform public.rec_renumara(f.id); update public.rec_facturi set space_id = f.space_id where id = f.id; end if;
  -- Un singur anunț pe factură, și numai când răspunsul ține marfa pe loc.
  if jsonb_array_length(f.probleme) > 0 and not f.pe_telefon and f.anuntat_la is null then
    perform public.rec_anunta(f.space_id, 'O factură are nevoie de tine: ' || f.furnizor, f.probleme->0->>'text', '#/facturi?f=' || f.id); update public.rec_facturi set anuntat_la = now() where id = f.id;
  end if;
  return jsonb_build_object('stare', case when nou then 'noua' else 'refacuta' end, 'id', f.id);
end $function$;
revoke all on function public.rec_agent_pune(p jsonb) from public, anon, authenticated, service_role;
grant execute on function public.rec_agent_pune(p jsonb) to service_role;

CREATE OR REPLACE FUNCTION public.rec_anunta(p_space text, p_title text, p_body text, p_url text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  insert into public.notifications (user_id, kind, title, body, url, space_id)
  select o.user_id, 'important', left(p_title, 200), left(p_body, 400), p_url, case when public.vede_locatia(o.user_id, p_space) then p_space end from public.rec_oameni o join public.profiles p on p.user_id = o.user_id and p.active where o.user_id is distinct from auth.uid()
$function$;
revoke all on function public.rec_anunta(p_space text, p_title text, p_body text, p_url text) from public, anon, authenticated, service_role;
grant execute on function public.rec_anunta(p_space text, p_title text, p_body text, p_url text) to service_role;

CREATE OR REPLACE FUNCTION public.rec_cere(p_space text)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.receptie_activa() then raise exception 'Recepția nu este pornită.' using errcode = '42501'; end if;
  if p_space is null or not public.vede_locatia(auth.uid(), p_space) then raise exception 'Nu ai acces la locația aceasta.' using errcode = '42501'; end if;
end $function$;
revoke all on function public.rec_cere(p_space text) from public, anon, authenticated, service_role;
grant execute on function public.rec_cere(p_space text) to service_role;

CREATE OR REPLACE FUNCTION public.rec_cere_gestiune()
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin if not public.rec_eu() then raise exception 'Nu ai acces la facturi.' using errcode = '42501'; end if; end $function$;
revoke all on function public.rec_cere_gestiune() from public, anon, authenticated, service_role;
grant execute on function public.rec_cere_gestiune() to service_role;

CREATE OR REPLACE FUNCTION public.rec_cheama_agentul()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.rec_setari;
begin
  select * into s from public.rec_setari where id = 1;
  if not s.pornita or s.firma_cui is null or s.function_url = '' or not exists (select 1 from public.rec_facturi where cerut > lucrat and introdusa_la is null and inchisa_la is null) then return; end if;
  begin perform net.http_post(url := s.function_url, headers := jsonb_build_object('Content-Type', 'application/json', 'x-receptii-secret', s.secret), body := '{}'::jsonb, timeout_milliseconds := 20000);
  exception when others then raise warning 'agentul de recepții: %', sqlerrm; end;      -- numărătoarea se salvează și dacă agentul nu răspunde
end $function$;
revoke all on function public.rec_cheama_agentul() from public, anon, authenticated, service_role;
grant execute on function public.rec_cheama_agentul() to service_role;

CREATE OR REPLACE FUNCTION public.rec_cu_data(p_rezultat jsonb, p_linie text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce((select p.cu_data from jsonb_array_elements(case when jsonb_typeof(p_rezultat->'linii') = 'array' then p_rezultat->'linii' else '[]' end) x join public.rec_produse p on p.cod = x->>'produs' where x->>'linie' = p_linie limit 1), true)
$function$;
revoke all on function public.rec_cu_data(p_rezultat jsonb, p_linie text) from public, anon, authenticated, service_role;
grant execute on function public.rec_cu_data(p_rezultat jsonb, p_linie text) to service_role;

CREATE OR REPLACE FUNCTION public.rec_de_lucru()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin perform public.rec_cheama_agentul(); return null; end $function$;
revoke all on function public.rec_de_lucru() from public, anon, authenticated, service_role;
grant execute on function public.rec_de_lucru() to service_role;

CREATE OR REPLACE FUNCTION public.rec_deschisa(p_factura bigint)
 RETURNS rec_facturi
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare f public.rec_facturi;
begin
  perform public.rec_cere_gestiune(); select * into f from public.rec_facturi where id = p_factura for update;
  if f.id is null or f.introdusa_la is not null or f.inchisa_la is not null then raise exception 'Factura e deja încheiată. Reîncarcă pagina.'; end if;
  return f;
end $function$;
revoke all on function public.rec_deschisa(p_factura bigint) from public, anon, authenticated, service_role;
grant execute on function public.rec_deschisa(p_factura bigint) to service_role;

CREATE OR REPLACE FUNCTION public.rec_eu()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ select public.receptie_activa() and exists (select 1 from public.rec_oameni where user_id = auth.uid()) $function$;
revoke all on function public.rec_eu() from public, anon, authenticated, service_role;
grant execute on function public.rec_eu() to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.rec_expira_anunta()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare loc text; azi date := (now() at time zone 'Europe/Bucharest')::date; ids bigint[]; txt text; ultima boolean; n int := 0; k int;
begin
  if not coalesce((select pornita from public.rec_setari where id = 1), false) then return 0; end if;
  perform pg_advisory_xact_lock(hashtext('rec_expira_anunta'));
  for loc in select distinct f.space_id from public.rec_facturi f join public.rec_linii l on l.factura_id = f.id where l.expira is not null and l.expira_gata_la is null and f.space_id is not null order by 1 loop
    continue when public.rec_inchis(loc, azi);
    select array_agg(r.id), string_agg(r.produs || ' · ' || case when r.expira < azi then 'a expirat' when r.expira = azi then 'azi' when r.expira = azi + 1 then 'mâine' else to_char(r.expira, 'DD.MM') end, ', ' order by r.expira, r.produs, r.id), bool_or(r.ramase <= 1)
      into ids, txt, ultima from public.rec_expira_rand(loc) r join public.rec_linii l on l.id = r.id where l.expira_anuntat < case when r.ramase <= 1 then 2 else 1 end;
    continue when ids is null;
    insert into public.notifications (user_id, kind, title, body, url, space_id)
      select p.user_id, 'important', case when ultima then 'Ultima zi: ' else 'Expiră curând: ' end || public.nume_loc(loc), left(txt, 400), '#/receptie?s=' || loc, loc from public.profiles p
      where p.active and public.vede_locatia(p.user_id, loc) and case when exists (select 1 from public.shifts t join public.profiles q on q.user_id = t.user_id and q.active where t.space_id = loc and t.day = azi and public.vede_locatia(t.user_id, loc))
        then exists (select 1 from public.shifts t where t.space_id = loc and t.day = azi and t.user_id = p.user_id) else public.anunta_la(p.user_id, loc) and not exists (select 1 from public.rolurile_omului(p.user_id) r where r = 'GM') end;
    get diagnostics k = row_count; continue when k = 0;      -- n-a avut cui: rămâne de anunțat și se încearcă iar a doua zi
    update public.rec_linii l set expira_anuntat = case when r.ramase <= 1 then 2 else 1 end from public.rec_expira_rand(loc) r where r.id = l.id and l.id = any (ids);
    n := n + cardinality(ids);
  end loop;
  return n;
end $function$;
revoke all on function public.rec_expira_anunta() from public, anon, authenticated, service_role;
grant execute on function public.rec_expira_anunta() to service_role;

CREATE OR REPLACE FUNCTION public.rec_expira_lista(p_space text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'produs', produs, 'expira', expira, 'furnizor', furnizor, 'ramase', ramase) order by expira, produs, id), '[]') from public.rec_expira_rand(p_space)
$function$;
revoke all on function public.rec_expira_lista(p_space text) from public, anon, authenticated, service_role;
grant execute on function public.rec_expira_lista(p_space text) to service_role;

CREATE OR REPLACE FUNCTION public.rec_expira_rand(p_space text)
 RETURNS TABLE(id bigint, produs text, expira date, unitate text, numarat numeric, furnizor text, ramase integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select t.id, t.produs, t.expira, t.unitate, t.numarat, t.furnizor, t.ramase from (select l.id, l.produs, l.expira, l.unitate, l.numarat, f.furnizor, public.rec_zile_deschise(f.space_id, a.azi, l.expira, s.expira_zile + 1) ramase, s.expira_zile
    from public.rec_linii l join public.rec_facturi f on f.id = l.factura_id cross join public.rec_setari s cross join (select (now() at time zone 'Europe/Bucharest')::date azi) a
    where s.id = 1 and f.space_id = p_space and l.expira is not null and l.expira_gata_la is null and not l.scoasa and l.numarat > 0 and f.numarat_la is not null and f.inchis_ca is distinct from 'nu' and f.inchis_ca is distinct from 'recitire') t(id, produs, expira, unitate, numarat, furnizor, ramase, prag) where ramase <= prag
$function$;
revoke all on function public.rec_expira_rand(p_space text) from public, anon, authenticated, service_role;
grant execute on function public.rec_expira_rand(p_space text) to service_role;

CREATE OR REPLACE FUNCTION public.rec_inchis(p_space text, p_zi date)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v text;
begin
  if exists (select 1 from public.space_hours where space_id = p_space) then return public.prod_inchis(p_space, p_zi); end if;
  if to_regclass('horeca.zile_program') is not null then
    select z.stare into v from horeca.locatii l join horeca.zile_program z on z.organization_id = l.organization_id and (z.locatie_id is null or z.locatie_id = l.id) where l.portal_space_id = p_space and z.zi = p_zi order by z.locatie_id nulls last limit 1;
  end if;
  return coalesce(v = 'inchis', false);
exception when others then raise warning 'rec_inchis %, %: %', p_space, p_zi, sqlerrm; return false;       -- mai bine un anunț în plus
end $function$;
revoke all on function public.rec_inchis(p_space text, p_zi date) from public, anon, authenticated, service_role;
grant execute on function public.rec_inchis(p_space text, p_zi date) to service_role;

CREATE OR REPLACE FUNCTION public.rec_nr(x numeric)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$ select replace(trim_scale(x)::text, '.', ',') $function$;
revoke all on function public.rec_nr(x numeric) from public, anon, authenticated, service_role;
grant execute on function public.rec_nr(x numeric) to service_role;

CREATE OR REPLACE FUNCTION public.rec_nume(u uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ select full_name from public.profiles where user_id = u $function$;
revoke all on function public.rec_nume(u uuid) from public, anon, authenticated, service_role;
grant execute on function public.rec_nume(u uuid) to service_role;

CREATE OR REPLACE FUNCTION public.rec_pot(p_space text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ select public.receptie_activa() and public.vede_locatia(auth.uid(), p_space) $function$;
revoke all on function public.rec_pot(p_space text) from public, anon, authenticated, service_role;
grant execute on function public.rec_pot(p_space text) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.rec_renumara(p_factura bigint)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update public.rec_linii set numarat = null, expira = null, expira_anuntat = 0, expira_gata_de = null, expira_gata_la = null where factura_id = p_factura;
  update public.rec_facturi set numarat_de = null, numarat_la = null, pe_telefon = true, space_id = case when loc_stiut then space_id end, cerut = cerut + 1, probleme = (select coalesce(jsonb_agg(p), '[]') from jsonb_array_elements(probleme) p where p->>'cod' <> 'IN_PLUS') where id = p_factura;
$function$;
revoke all on function public.rec_renumara(p_factura bigint) from public, anon, authenticated, service_role;
grant execute on function public.rec_renumara(p_factura bigint) to service_role;

CREATE OR REPLACE FUNCTION public.rec_zile_deschise(p_space text, p_azi date, p_expira date, p_max integer)
 RETURNS integer
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare z date := p_azi; n int := 0;
begin
  if p_expira > p_azi + 60 then return p_max; end if;      -- departe: nu se numără zi cu zi
  while z <= p_expira and n < p_max loop if not public.rec_inchis(p_space, z) then n := n + 1; end if; z := z + 1; end loop;
  return n;
end $function$;
revoke all on function public.rec_zile_deschise(p_space text, p_azi date, p_expira date, p_max integer) from public, anon, authenticated, service_role;
grant execute on function public.rec_zile_deschise(p_space text, p_azi date, p_expira date, p_max integer) to service_role;

CREATE OR REPLACE FUNCTION public.receptie_activa()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.is_member() and coalesce((select pornita from public.rec_setari where id = 1), false)
$function$;
revoke all on function public.receptie_activa() from public, anon, authenticated, service_role;
grant execute on function public.receptie_activa() to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.receptie_date(p_space text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare de date := (now() at time zone 'Europe/Bucharest')::date - 1; r jsonb;
begin
  perform public.rec_cere(p_space);
  with f as (
    select x.id, x.creat_la, x.numarat_la, jsonb_build_object('id', x.id, 'furnizor', x.furnizor, 'numar', x.numar, 'pot', x.comandata_de is distinct from auth.uid(), 'fara_loc', x.space_id is null, 'numarat_de', public.rec_nume(x.numarat_de), 'numarat_la', x.numarat_la,
      'linii', (select jsonb_agg(jsonb_build_object('id', l.id, 'produs', l.produs, 'detaliu', l.detaliu, 'unitate', l.unitate, 'cantitate', trim_scale(l.cantitate), 'numarat', trim_scale(l.numarat), 'expira', l.expira, 'cu_data', public.rec_cu_data(x.rezultat, l.linie)) order by l.pozitie, l.id) from public.rec_linii l where l.factura_id = x.id and not l.scoasa)) j
    from public.rec_facturi x where (x.space_id = p_space or (x.space_id is null and x.numarat_la is null)) and (x.numarat_la >= de::timestamp at time zone 'Europe/Bucharest' or (x.numarat_la is null and x.pe_telefon and x.inchisa_la is null))
      and exists (select 1 from public.rec_linii l where l.factura_id = x.id and not l.scoasa))
  select jsonb_build_object('space_id', p_space,
    'de_primit', coalesce((select jsonb_agg(j order by creat_la, id) from f where numarat_la is null), '[]'),
    'primite', coalesce((select jsonb_agg(j order by numarat_la desc, id) from f where numarat_la is not null), '[]'),
    'expira', public.rec_expira_lista(p_space),
    'poze', coalesce((select jsonb_agg(jsonb_build_object('de', public.rec_nume(z.facuta_de), 'la', z.la) order by z.la desc) from public.rec_poze z where z.space_id = p_space and z.citita_la is null and (z.la at time zone 'Europe/Bucharest')::date >= de), '[]')) into r;
  return r;
end $function$;
revoke all on function public.receptie_date(p_space text) from public, anon, authenticated, service_role;
grant execute on function public.receptie_date(p_space text) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.receptie_expira(p_linie bigint, p_gata boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare l public.rec_linii; loc text; eu uuid := auth.uid();
begin
  select * into l from public.rec_linii where id = p_linie for update; select space_id into loc from public.rec_facturi where id = l.factura_id;
  if l.id is null or l.expira is null then raise exception 'Produsul nu mai este pe listă.'; end if;
  perform public.rec_cere(loc);
  if p_gata is true then
    if l.expira_gata_la is null then
      update public.rec_linii set expira_gata_de = eu, expira_gata_la = now() where id = l.id;
      perform public.act(eu, loc, 'livrare', 'a rezolvat marfa care expiră: ' || l.produs || ' (' || to_char(l.expira, 'DD.MM.YYYY') || ')', '#/receptie?s=' || loc);
    end if;
  else
    if l.expira_gata_de is distinct from eu or l.expira_gata_la < now() - interval '2 minutes' then raise exception 'Nu se mai poate da înapoi.'; end if;
    update public.rec_linii set expira_gata_de = null, expira_gata_la = null where id = l.id;
    perform public.act(eu, loc, 'livrare', 'a pus înapoi pe listă: ' || l.produs, '#/receptie?s=' || loc);
  end if;
  return public.receptie_date(loc);
end $function$;
revoke all on function public.receptie_expira(p_linie bigint, p_gata boolean) from public, anon, authenticated, service_role;
grant execute on function public.receptie_expira(p_linie bigint, p_gata boolean) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.receptie_inapoi(p_factura bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare f public.rec_facturi;
begin
  select * into f from public.rec_facturi where id = p_factura for update;
  if f.id is null then raise exception 'Factura nu mai este pe listă.'; end if;
  perform public.rec_cere(f.space_id);
  if f.numarat_de is distinct from auth.uid() or f.numarat_la < now() - interval '2 minutes' or f.introdusa_la is not null or f.inchisa_la is not null then raise exception 'Nu se mai poate da înapoi. Anunță gestiunea.'; end if;
  perform public.rec_renumara(f.id);
  delete from public.notifications where url = '#/facturi?f=' || f.id and read_at is null and created_at >= f.numarat_la;   -- anunțul necitit despre numărătoarea dată înapoi
  perform public.act(auth.uid(), f.space_id, 'livrare', 'numără din nou marfa de la ' || f.furnizor, '#/receptie?s=' || f.space_id || '&f=' || f.id);
  return public.receptie_date(f.space_id);
end $function$;
revoke all on function public.receptie_inapoi(p_factura bigint) from public, anon, authenticated, service_role;
grant execute on function public.receptie_inapoi(p_factura bigint) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.receptie_poza(p_space text, p_cale text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.rec_cere(p_space);
  if p_cale is null or split_part(p_cale, '/', 1) <> p_space or not exists (select 1 from storage.objects o where o.bucket_id = 'receptii' and o.name = p_cale and o.owner_id = auth.uid()::text) then raise exception 'Poza nu s-a găsit. Încearcă din nou.'; end if;
  insert into public.rec_poze (space_id, cale, facuta_de) values (p_space, p_cale, auth.uid());
  perform public.act(auth.uid(), p_space, 'livrare', 'a fotografiat o factură care nu era pe listă', '#/receptie?s=' || p_space);
  perform public.rec_anunta(p_space, 'Marfă care nu era pe listă', public.nume_loc(p_space) || ': factura e fotografiată.', '#/facturi');
  return public.receptie_date(p_space);
end $function$;
revoke all on function public.receptie_poza(p_space text, p_cale text) from public, anon, authenticated, service_role;
grant execute on function public.receptie_poza(p_space text, p_cale text) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.receptie_salveaza(p_factura bigint, p_linii jsonb, p_space text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare f public.rec_facturi; eu uuid := auth.uid(); dif text; n int; loc text; r record; zi date; azi date := (now() at time zone 'Europe/Bucharest')::date;
begin
  select * into f from public.rec_facturi where id = p_factura for update;
  loc := coalesce(f.space_id, p_space); perform public.rec_cere(loc);
  if f.id is null or not (f.pe_telefon or f.numarat_la is not null) or f.inchisa_la is not null then raise exception 'Factura nu mai este pe listă.'; end if;
  if f.comandata_de = eu then raise exception 'Marfa o numără alt om decât cel care a comandat-o.' using errcode = '42501'; end if;
  if f.numarat_la is not null then raise exception 'Marfa a fost numărată deja de %.', coalesce(public.rec_nume(f.numarat_de), 'un coleg'); end if;
  if jsonb_typeof(p_linii) is distinct from 'array' then raise exception 'Lipsesc produsele.'; end if;
  -- Exact liniile facturii, fiecare o dată, cu o cantitate întreagă la bucăți.
  if (select count(*) from jsonb_to_recordset(p_linii) x(id bigint)) <> (select count(*) from public.rec_linii where factura_id = f.id and not scoasa)
    or exists (select 1 from public.rec_linii l where l.factura_id = f.id and not l.scoasa and not exists (select 1 from jsonb_to_recordset(p_linii) x(id bigint) where x.id = l.id)) then raise exception 'Factura s-a schimbat. Deschide-o din nou.'; end if;
  if exists (select 1 from jsonb_to_recordset(p_linii) x(id bigint, cantitate numeric) join public.rec_linii l on l.id = x.id
    where x.cantitate is null or x.cantitate = 'NaN' or x.cantitate < 0 or x.cantitate > 999999 or x.cantitate <> round(x.cantitate, 3) or (l.unitate not in ('kg', 'g', 'l', 'ml') and x.cantitate <> trunc(x.cantitate))) then raise exception 'O cantitate nu este bună. Verifică numerele.'; end if;
  -- Data de pe ambalaj, dacă a fost scrisă. Ce nu a venit nu are dată; marfa deja expirată nu se primește. O pagină mai veche, care nu trimite data, merge ca înainte.
  for r in select l.produs, x.cantitate, nullif(btrim(x.expira), '') e from jsonb_to_recordset(p_linii) x(id bigint, cantitate numeric, expira text) join public.rec_linii l on l.id = x.id where x.cantitate > 0 loop
    continue when r.e is null;
    begin if r.e !~ '^\d{4}-\d{2}-\d{2}$' then raise exception 'x'; end if; zi := r.e::date; exception when others then raise exception 'Data de la % nu este bună.', r.produs; end;
    if zi < azi then raise exception '% a expirat. Numără doar ce e bun.', r.produs; end if;
    if zi > azi + 3660 then raise exception 'Data de la % nu este bună.', r.produs; end if;
  end loop;
  update public.rec_linii l set numarat = x.cantitate, expira = case when x.cantitate > 0 then nullif(btrim(x.expira), '')::date end, expira_anuntat = 0, expira_gata_de = null, expira_gata_la = null
    from jsonb_to_recordset(p_linii) x(id bigint, cantitate numeric, expira text) where l.id = x.id and l.factura_id = f.id;
  update public.rec_facturi set numarat_de = eu, numarat_la = now(), space_id = loc, cerut = cerut + 1 where id = f.id;
  update public.rec_raspunsuri set anulat = true where factura_id = f.id and cod = 'IN_PLUS';      -- o numărătoare nouă, o întrebare nouă
  select string_agg(l.produs || ': ' || public.rec_nr(l.numarat) || ' din ' || public.rec_nr(l.cantitate) || ' ' || l.unitate, ', ' order by l.pozitie, l.id), count(*) into dif, n from public.rec_linii l where l.factura_id = f.id and not l.scoasa and l.numarat <> l.cantitate;
  perform public.act(eu, loc, 'livrare', 'a numărat marfa de la ' || f.furnizor || coalesce(' · ' || dif, ''), '#/receptie?s=' || loc || '&f=' || f.id);
  if n > 0 then perform public.rec_anunta(loc, 'Marfa nu se potrivește: ' || f.furnizor, dif, '#/facturi?f=' || f.id); end if;
  return public.receptie_date(loc);
end $function$;
revoke all on function public.receptie_salveaza(p_factura bigint, p_linii jsonb, p_space text) from public, anon, authenticated, service_role;
grant execute on function public.receptie_salveaza(p_factura bigint, p_linii jsonb, p_space text) to authenticated, service_role;

reset search_path;
reset check_function_bodies;
