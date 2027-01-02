-- Mesaje cu drum, bon de rebut și anexă
-- Reconstituită din structura bazei live (citire, 29 decembrie 2026). Conține doar structură, fără date.
-- ATENȚIE: pe baza live aceste obiecte există deja. Fișierul se rulează numai pe o bază nouă, după 0056.
do $garda$ begin
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    if exists (select 1 from supabase_migrations.schema_migrations where version = '20261224010304') then
      raise exception 'Structura din 0064_mesaje_si_rebut există deja în această bază. Nu se rulează aici.';
    end if;
  end if;
end $garda$;
set check_function_bodies = off;
set search_path = public, extensions;

CREATE OR REPLACE FUNCTION public.mesaj_catre_cine(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform mesaj_verifica(p);
  return (select coalesce(jsonb_agg(jsonb_build_object('nume', x.full_name, 'rol', r.name) order by x.full_name), '[]')
    from mesaj_destinatari(auth.uid(), mesaj_drum(auth.uid(), p ->> 'fel', p ->> 'space_id', p ->> 'text'), p ->> 'space_id', (p ->> 'catre')::uuid, p ->> 'rol', case when jsonb_typeof(p -> 'linii') = 'array' then p -> 'linii' end, p ->> 'urgent' = 'true') u join profiles x on x.user_id = u left join roles r on r.code = x.role_code);
end $function$;
revoke all on function public.mesaj_catre_cine(p jsonb) from public, anon, authenticated, service_role;
grant execute on function public.mesaj_catre_cine(p jsonb) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.mesaj_destinatari(p_de uuid, p_fel text, p_space text, p_catre uuid, p_rol text, p_linii jsonb, p_urgent boolean DEFAULT false)
 RETURNS SETOF uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare d public.mesaje_drumuri; r uuid[]; prod uuid[]; sect text[];
begin
  if p_fel = 'neconform' then return; end if;            -- intră în anexă, nu la un om
  if p_fel = 'om' then
    if p_catre is not null then
      return query select user_id from profiles where user_id = p_catre and active and user_id <> p_de; return;
    end if;
    -- Pe funcție: întâi cine e pontat acum la locația mea, apoi toți cei cu funcția asta.
    select array_agg(distinct c.user_id) into r from clockings c where c.clock_out is null and c.clock_in > now() - interval '18 hours' and c.space_id = p_space
      and c.user_id <> p_de and p_rol in (select rolurile_omului(c.user_id));
    if r is null then select array_agg(p.user_id) into r from profiles p where p.active and p.user_id <> p_de and p_rol in (select rolurile_omului(p.user_id)); end if;
    return query select unnest(r); return;
  end if;
  select * into d from mesaje_drumuri where fel = p_fel;
  if d.fel is null then return; end if;
  -- Coordonatorul secției produsului; dacă secția nu spune cine, toți coordonatorii.
  select array_agg(distinct x) into sect from cmd_produse p join cmd_sectii s on s.cod = p.sectie, unnest(s.roluri) x
    where p.id in (select (l ->> 'id')::bigint from jsonb_array_elements(coalesce(p_linii, '[]')) l where l ->> 'id' ~ '^[0-9]{1,15}$');
  select array_agg(p.user_id) into prod from profiles p where p.active and p.user_id <> p_de and (d.oriunde || case when d.oriunde = '{}' then d.rezerva else '{}' end) && array(select rolurile_omului(p.user_id));
  if sect is not null and exists (select 1 from unnest(prod) u where sect && array(select rolurile_omului(u))) then
    select array_agg(u) into prod from unnest(prod) u where sect && array(select rolurile_omului(u)); end if;
  select array_agg(distinct u) into r from (
    select p.user_id u from profiles p where p.active and p.user_id <> p_de and d.la_loc && array(select rolurile_omului(p.user_id)) and vede_locatia(p.user_id, p_space)
    union select c.user_id from clockings c join profiles p on p.user_id = c.user_id and p.active where c.clock_out is null and c.clock_in > now() - interval '18 hours' and c.space_id = p_space and c.user_id <> p_de
      and d.in_tura && array(select rolurile_omului(c.user_id))
    union select unnest(prod) where d.oriunde <> '{}') x;
  -- La vitrină, coordonatorul află numai dacă nu e nimeni pontat care să poată coace.
  if d.rezerva <> '{}' and not exists (select 1 from clockings c where c.clock_out is null and c.clock_in > now() - interval '18 hours' and c.space_id = p_space and c.user_id <> p_de and d.in_tura && array(select rolurile_omului(c.user_id))) then
    r := array(select distinct u from unnest(coalesce(r, '{}') || coalesce(prod, '{}')) u); end if;
  -- Urgent: și cei pe care îi anunță azi o semnalare urgentă (aceeași regulă ca în notifica_sefii).
  if p_urgent then r := array(select distinct u from unnest(coalesce(r, '{}') || array(select p.user_id from profiles p join roles rr on rr.code = p.role_code where p.active and p.user_id <> p_de
    and (p.role_code in (select sefii((select role_code from profiles where user_id = p_de))) or rr.sees_all) and (rr.is_admin or rr.sees_all or vede_locatia(p.user_id, p_space)))) u); end if;
  -- Un mesaj nu rămâne niciodată fără nimeni: șefii omului, apoi conducerea.
  if coalesce(cardinality(r), 0) = 0 then
    select array_agg(p.user_id) into r from profiles p where p.active and p.user_id <> p_de and p.role_code in (select sefii((select role_code from profiles where user_id = p_de))) and vede_locatia(p.user_id, p_space); end if;
  if coalesce(cardinality(r), 0) = 0 then select array_agg(p.user_id) into r from profiles p where p.active and p.user_id <> p_de and e_conducere(p.user_id); end if;
  return query select unnest(r);
end $function$;
revoke all on function public.mesaj_destinatari(p_de uuid, p_fel text, p_space text, p_catre uuid, p_rol text, p_linii jsonb, p_urgent boolean) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.mesaj_drum(p_de uuid, p_fel text, p_space text, p_text text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when p_fel = 'neconform' and mesaj_pericol(p_text) and not ('RL' in (select rolurile_omului(p_de)) and vede_locatia(p_de, p_space)) then 'pericol' else p_fel end
$function$;
revoke all on function public.mesaj_drum(p_de uuid, p_fel text, p_space text, p_text text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.mesaj_gata(p_id bigint, p_gata boolean DEFAULT true, p_raspuns text DEFAULT ''::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare eu uuid := auth.uid(); m public.mesaje;
begin
  select x.* into m from mesaje x join mesaje_oameni o on o.mesaj_id = x.id and o.user_id = eu where x.id = p_id and is_member();
  if m.id is null then raise exception 'Mesajul acesta nu e la tine.'; end if;
  update mesaje_oameni set gata_la = case when p_gata then coalesce(gata_la, now()) end where mesaj_id = p_id and user_id = eu;
  if m.fel = 'neconform' and p_gata then perform act(eu, m.space_id, 'mesaj', 'a văzut pericolul în produs: ' || left(m.text, 160), '#/scrie'); end if;
  if m.semnalare_id is not null then
    if not p_gata then perform set_config('mm.mesaj', 'tacut', true); end if;
    -- O hotărâre a șefului (nu s-a confirmat) rămâne; „Anulează” redeschide numai ce am închis eu.
    if p_gata then update semnalari set status = 'rezolvata', raspuns = case when coalesce(p_raspuns, '') <> '' then left(p_raspuns, 2000) else raspuns end, rezolvat_de = eu, rezolvat_la = now(), updated_at = now() where id = m.semnalare_id and status in ('deschisa', 'in_lucru');
    else update semnalari set status = 'deschisa', rezolvat_de = null, rezolvat_la = null, updated_at = now() where id = m.semnalare_id and status = 'rezolvata' and rezolvat_de = eu; end if;
    if found and p_gata then perform act(eu, m.space_id, 'mesaj', case when m.fel in ('program', 'client', 'altceva') then 'a rezolvat un mesaj' else 'a rezolvat: ' || left(m.text, 160) end, '#/scrie'); end if;
    perform set_config('mm.mesaj', '', true);
  end if;
end $function$;
revoke all on function public.mesaj_gata(p_id bigint, p_gata boolean, p_raspuns text) from public, anon, authenticated, service_role;
grant execute on function public.mesaj_gata(p_id bigint, p_gata boolean, p_raspuns text) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.mesaj_linii(p jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select string_agg(coalesce(replace((l ->> 'cantitate'), '.', ',') || case when coalesce(l ->> 'unitate', 'buc') <> 'buc' then ' ' || (l ->> 'unitate') else '' end || ' × ', '') || (l ->> 'nume'), ', ') from jsonb_array_elements(p) l
$function$;
revoke all on function public.mesaj_linii(p jsonb) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.mesaj_pericol(p_text text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select t ~ '\y(ciob|ciobul|cioburi\w*|ciobit\w*|metal\w*|sarm[ae]|sarmulit\w*|surub\w*|piulit\w*|cuie|cuiul|cuiele|fier|fierul|inox\w*|agraf\w*|cutter\w*|alerg[ie]\w*|anafila\w*|acul)\y'
      or t ~ '\y(un|unui|gasit) (cui|ac)\y|\yace? in\y' or t ~ '\ycaps[ae]\y(?! (de )?cafea)' or t ~ '\ylam[ae]\y(?! (de )?(ciocolat|migdal|cocos|unt))'
      or t ~ '\y(cu|avea|aveau|gasit) sticlut\w*(?! (de|cu) )|\ysticlut\w* in (?!frigider|vitrin)'
      -- Tava de metal singură nu e un pericol; bucata, așchia sau ce s-a desprins din ea, da. „10 bucăți din tava de metal” sunt produse.
      or t0 ~ ('(^|[^0-9 ]|[^0-9] )\y(bucat\w*|bucatel\w*|fragment\w*|aschi\w*) (mici |mari )?(din|de la|de pe) ' || obiect)
      or (t0 ~ obiect and t0 ~ '\ys-?a[u]? (rupt|desprins|sarit)\y|\y(desprins\w*|desprind\w*)\y')
      or t0 ~ '\yaschi\w* (de|din) (la |pe )?(tav|gratar|raft|lemn|palet)'
      or (t ~ '\y(sticl\w*|pahar\w*|borcan\w*|geam\w*|bec|becul|becuri\w*|farfuri\w*|ceasc\w*|cesti|cana|canii|cani|portelan\w*|platou\w*)\y' and t ~ '\y(spart|spars)\w*')
      or t ~ '\y(bucat\w*|bucatel\w*|fragment\w*|aschi\w*) (\w+ )?(de|din) sticl'
      or t ~ '\yin (apa|suc|lapte|vin|ulei|sirop|fresh|bere|limonad|ceai|cola|kombucha)\w*[^,.;]* sticla\y'
      or regexp_replace(t, '\y(o|1|una|la|pe) sticla\y(?! in )|\y(apa|ape|suc|sucuri|cola|limonada|fresh|bere|vin|ulei|lapte|sirop|kombucha|ceai|prosecco|sampanie|spumant|cidru|pepsi|fanta|sprite) ((plata|minerala|carbogazoasa|la|de \w+|de) )*sticla\y(?! in )|\ysticla ((de |cu )?(apa|suc\w*|lapte\w*|vin\w*|ulei\w*|sirop\w*|bere\w*|cola|limonad\w*|kombucha|ceai\w*|fresh\w*|smantana|prosecco|sampanie|spumant|cidru|pepsi|fanta|sprite)|[0-9])', ' ', 'g') ~ '\ysticla\y'
  from (select t0, obiect, regexp_replace(regexp_replace(t0, obiect, ' ', 'g'), '\ycapac\w* (spart|spars)\w*', ' ', 'g') t
    from (select translate(lower(coalesce(p_text, '')), 'ăâîșşțţĂÂÎȘŞȚŢ', 'aaissttaaisstt') t0, '\y(tav\w*|raft\w*|cuti\w*|forma|forme\w*|gratar\w*|masa|suport\w*) (de |din )?(metal\w*|inox\w*|fier)\y'::text obiect) y) x
$function$;
revoke all on function public.mesaj_pericol(p_text text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.mesaj_rand(m mesaje, u uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', m.id, 'al_meu', m.user_id = u, 'cheie', case when m.user_id = u then m.cheie end, 'fel', m.fel, 'text', m.text, 'linii', m.linii, 'space_id', m.space_id, 'la', m.created_at, 'de_la', (select full_name from profiles where user_id = m.user_id), 'de_la_id', m.user_id,
    'catre', (select coalesce(jsonb_agg(p.full_name order by p.full_name), '[]') from mesaje_oameni o join profiles p on p.user_id = o.user_id where o.mesaj_id = m.id),
    'bon', (select max(b.numar) from rebut_linii l join rebut_bonuri b on b.id = l.bon_id where l.mesaj_id = m.id), 'urgent', coalesce(g.urgent, false), 'raspuns', coalesce(g.raspuns, ''), 'facut_de', (select full_name from profiles where user_id = g.rezolvat_de),
    'stare', case when m.fel = 'om' then case when exists (select 1 from mesaje_oameni o where o.mesaj_id = m.id and o.gata_la is not null and (m.user_id = u or o.user_id = u)) then 'gata' else 'nou' end
      when m.fel = 'neconform' then case when exists (select 1 from mesaje_oameni o where o.mesaj_id = m.id and o.user_id = u and o.gata_la is not null) or exists (select 1 from rebut_linii b where b.mesaj_id = m.id and b.bon_id is not null) then 'gata' else 'nou' end
      when g.status = 'rezolvata' then 'gata' when g.status = 'respinsa' then 'nu' when g.status = 'in_lucru' then 'lucru' else 'nou' end,
    'pentru_mine', exists (select 1 from mesaje_oameni o where o.mesaj_id = m.id and o.user_id = u))
  from (select 1) unu left join semnalari g on g.id = m.semnalare_id
$function$;
revoke all on function public.mesaj_rand(m mesaje, u uuid) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.mesaj_retrage(p_id bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare m public.mesaje;
begin
  select * into m from mesaje where id = p_id and user_id = auth.uid() and is_member() for update;
  if m.id is null then raise exception 'Mesajul nu mai e aici.'; end if;
  if m.fel <> 'neconform' and exists (select 1 from mesaje_oameni where mesaj_id = p_id and gata_la is not null) or exists (select 1 from semnalari where id = m.semnalare_id and status <> 'deschisa') then raise exception 'Cineva s-a ocupat deja de el.'; end if;
  if m.fel = 'neconform' then
    perform 1 from rebut_linii where mesaj_id = p_id for update;
    if exists (select 1 from rebut_linii where mesaj_id = p_id and bon_id is not null) then raise exception 'E deja pe bonul de consum.'; end if;
    delete from rebut_linii where mesaj_id = p_id;
  end if;
  if m.semnalare_id is not null then delete from semnalari where id = m.semnalare_id; end if;
  delete from mesaje where id = p_id;
  perform act(auth.uid(), m.space_id, 'mesaj', case when m.fel = 'neconform' then 'a scos din anexa de rebut: ' || left(mesaj_linii(m.linii), 160) else 'a retras un mesaj' end, '#/scrie');
end $function$;
revoke all on function public.mesaj_retrage(p_id bigint) from public, anon, authenticated, service_role;
grant execute on function public.mesaj_retrage(p_id bigint) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.mesaj_start()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare eu uuid := auth.uid();
begin
  if not is_member() then raise exception 'Nu ai acces.'; end if;
  return jsonb_build_object(
    'loc', coalesce((select space_id from clockings where user_id = eu and clock_out is null and clock_in > now() - interval '18 hours' order by clock_in desc limit 1),
      (select space_id from shifts where user_id = eu and day = (now() at time zone 'Europe/Bucharest')::date order by starts limit 1)),
    'oameni', (select coalesce(jsonb_agg(jsonb_build_object('id', p.user_id, 'nume', p.full_name, 'rol', r.name) order by p.full_name), '[]') from profiles p left join roles r on r.code = p.role_code where p.active and p.user_id <> eu),
    'produse', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'nume', nume, 'unitate', unitate) order by position, nume), '[]') from cmd_produse where activ),
    'invatate', (select coalesce(jsonb_object_agg(cuvant, v), '{}') from (select cuvant, jsonb_object_agg(fel, n) v from mesaje_cuvinte group by cuvant having max(n) >= 3) x),
    'gestiune', (select coalesce(jsonb_agg(jsonb_build_object('cod', cod, 'nume', nume, 'unitate', unitate) order by ordine), '[]') from rebut_produse()),
    'fir', (select coalesce(jsonb_agg(q.x order by q.created_at), '[]') from (select mesaj_rand(m, eu) x, m.created_at from mesaje m
      where m.created_at > now() - interval '30 days' and (m.user_id = eu or exists (select 1 from mesaje_oameni o where o.mesaj_id = m.id and o.user_id = eu)) order by m.created_at desc limit 40) q));
end $function$;
revoke all on function public.mesaj_start() from public, anon, authenticated, service_role;
grant execute on function public.mesaj_start() to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.mesaj_sters()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin delete from notifications where kind = 'mesaj' and url = '#/scrie?m=' || old.id; return old; end $function$;
revoke all on function public.mesaj_sters() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.mesaj_trimite(p jsonb)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare eu uuid := auth.uid(); f text := p ->> 'fel'; loc text := p ->> 'space_id'; t text := trim(coalesce(p ->> 'text', '')); d public.mesaje_drumuri; lin jsonb; cui uuid[]; mid bigint; sid bigint; scurt text; urg boolean := coalesce(p ->> 'urgent' = 'true', false); al uuid; peric boolean;
begin
  perform mesaj_verifica(p);
  if coalesce(p ->> 'cheie', '') !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' then raise exception 'Lipsește cheia mesajului.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(p ->> 'cheie', 7));
  select id, user_id into mid, al from mesaje where cheie = (p ->> 'cheie')::uuid; if al = eu then return mid; elsif mid is not null then raise exception 'Mesajul nu s-a trimis. Încearcă din nou.'; end if;
  if length(t) > 2000 then raise exception 'Mesajul e prea lung.'; end if;
  if length(t) < (case when f = 'om' then 1 else 3 end) then raise exception 'Scrie mesajul.'; end if;
  if (select count(*) from mesaje where user_id = eu and created_at > now() - interval '10 minutes') >= 20 then raise exception 'Ai trimis multe mesaje la rând. Încearcă peste câteva minute.'; end if;
  if jsonb_array_length(case when jsonb_typeof(p -> 'linii') = 'array' then p -> 'linii' else '[]' end) > 30 then raise exception 'Cel mult 30 de produse într-un mesaj.'; end if;
  -- Numele și unitatea vin din catalog; cantitatea e cea scrisă de om sau lipsește.
  if f = 'neconform' then
    select coalesce(jsonb_agg(jsonb_build_object('cod', c.cod, 'nume', coalesce(c.nume, left(trim(l ->> 'nume'), 60)), 'unitate', coalesce(c.unitate, case when l ->> 'unitate' = 'kg' then 'kg' else 'buc' end),
        'cantitate', case when (l ->> 'cantitate') ~ '^\d{1,4}([.]\d{1,3})?$' and (l ->> 'cantitate')::numeric > 0 then (l ->> 'cantitate')::numeric end) order by q.o), '[]') into lin
      from (select l, o from jsonb_array_elements(case when jsonb_typeof(p -> 'linii') = 'array' then p -> 'linii' else '[]' end) with ordinality x (l, o)) q left join rebut_produse() c on c.cod = q.l ->> 'cod' where coalesce(c.nume, trim(l ->> 'nume'), '') <> '';
    if lin = '[]' then raise exception 'Alege produsul.'; end if;
    if exists (select 1 from jsonb_array_elements(lin) l where l ->> 'cantitate' is null) then raise exception 'Scrie cât ai scos.'; end if;
  else
    select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'nume', coalesce(c.nume, left(l ->> 'nume', 60)), 'unitate', coalesce(c.unitate, 'buc'),
        'cantitate', case when (l ->> 'cantitate') ~ '^\d{1,4}([.]\d{1,3})?$' and (l ->> 'cantitate')::numeric > 0 then (l ->> 'cantitate')::numeric end) order by q.o), '[]') into lin
      from (select l, o from jsonb_array_elements(case when jsonb_typeof(p -> 'linii') = 'array' then p -> 'linii' else '[]' end) with ordinality x (l, o)) q
        left join cmd_produse c on c.id = case when q.l ->> 'id' ~ '^[0-9]{1,15}$' then (q.l ->> 'id')::bigint end where coalesce(c.nume, l ->> 'nume', '') <> '';
  end if;
  peric := f = 'neconform' and mesaj_pericol(t);
  cui := array(select mesaj_destinatari(eu, mesaj_drum(eu, f, loc, t), loc, (p ->> 'catre')::uuid, p ->> 'rol', lin, urg));
  -- Același mesaj trimis din nou în 90 de secunde e cel dinainte. Alte cantități sau alți destinatari înseamnă alt mesaj.
  perform pg_advisory_xact_lock(hashtextextended(eu::text, 9));
  select m.id into mid
  from public.mesaje m
  where m.user_id = eu
    and lower(trim(m.text)) = lower(trim(t))
    and m.fel = f
    and m.space_id is not distinct from loc
    and (f <> 'om' or (p ->> 'catre') is null or exists (
      select 1 from public.mesaje_oameni o where o.mesaj_id = m.id and o.user_id = (p ->> 'catre')::uuid
    ))
    and (f <> 'om' or array(select o.user_id from public.mesaje_oameni o where o.mesaj_id = m.id) @> cui)
    and m.linii = lin
    and m.created_at > now() - interval '90 seconds'
  order by m.created_at desc
  limit 1;
  if mid is not null then return mid; end if;
  if cardinality(cui) = 0 and f <> 'neconform' then raise exception 'Nu am găsit cui să-i duc mesajul. Alege un om.'; end if;
  select * into d from mesaje_drumuri where fel = f;
  if f not in ('om', 'neconform') then
    perform set_config('mm.mesaj', 'tacut', true);
    insert into semnalari (space_id, user_id, categorie, text, urgent, privata) values (loc, eu, d.categorie, t, urg, f in ('program', 'client', 'altceva')) returning id into sid;
    perform set_config('mm.mesaj', '', true);
  end if;
  insert into mesaje (cheie, user_id, space_id, fel, text, linii, semnalare_id) values ((p ->> 'cheie')::uuid, eu, loc, f, t, lin, sid) returning id into mid;
  insert into mesaje_oameni (mesaj_id, user_id) select mid, u from unnest(cui) u;
  if f = 'neconform' then
    insert into rebut_linii (mesaj_id, space_id, zi, cod, nume, unitate, cantitate, motiv, text, user_id)
      select mid, loc, ((now() at time zone 'Europe/Bucharest') - interval '5 hours')::date, l ->> 'cod', l ->> 'nume', l ->> 'unitate', (l ->> 'cantitate')::numeric,
        case when p ->> 'motiv' in ('expirat', 'stricat', 'mucegai', 'ars', 'necopt', 'căzut', 'rupt') then p ->> 'motiv' else '' end, t, eu from jsonb_array_elements(lin) l;
  end if;
  -- Produsele țin loc de text numai unde ele sunt cererea; la un client sau la ceva stricat contează ce a scris omul.
  scurt := case when f in ('neconform', 'vitrina', 'necesar') then coalesce(nullif(mesaj_linii(lin), ''), t) else t end;
  insert into notifications (user_id, kind, title, body, url, space_id)
    select u, 'mesaj', case when f = 'om' then 'Mesaj de la ' || nume_om(eu) else case when urg then 'URGENT · ' else '' end || nume_loc(loc) || ': ' || case when peric then 'pericol în produs' else lower(d.eticheta) end end,
      left(case when f = 'om' then t when peric then t || ' · ' || nume_om(eu) else scurt || ' · ' || nume_om(eu) end, 200), '#/scrie?m=' || mid, loc from unnest(cui) u;
  -- În jurnal: conținutul unui mesaj între doi oameni sau despre program nu se scrie.
  perform act(eu, loc, 'mesaj', case when f in ('om', 'program', 'client', 'altceva') then 'a trimis un mesaj' when f = 'neconform' then 'a scos de la vânzare: ' || left(scurt, 160) else 'a anunțat: ' || lower(d.eticheta) || ' · ' || left(scurt, 160) end, case when f = 'neconform' then '#/rebut' else '#/scrie' end);
  -- Se învață numai din felul ales de om; corecția cântărește dublu. Din mesajele personale, de program și despre clienți nu se învață.
  if f not in ('om', 'program', 'altceva', 'client') then
    insert into mesaje_cuvinte as m (cuvant, fel, n) select distinct c, f, case when p ->> 'propus' is distinct from f then 2 else 1 end
      from (select c from jsonb_array_elements_text(case when jsonb_typeof(p -> 'cuvinte') = 'array' then p -> 'cuvinte' else '[]' end) c limit 30) q where c ~ '^[a-z]{3,24}$'
    on conflict (cuvant, fel) do update set n = least(m.n + excluded.n, 1000);
  end if;
  return mid;
end $function$;
revoke all on function public.mesaj_trimite(p jsonb) from public, anon, authenticated, service_role;
grant execute on function public.mesaj_trimite(p jsonb) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.mesaj_verifica(p jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not is_member() then raise exception 'Nu ai acces.'; end if;
  if coalesce(p ->> 'fel', '') not in ('neconform', 'vitrina', 'necesar', 'defect', 'client', 'program', 'om', 'altceva') then raise exception 'Alege ce fel de mesaj e.'; end if;
  if p ->> 'space_id' is not null and not can_see_space(p ->> 'space_id') then raise exception 'Nu lucrezi la locația asta.'; end if;
  if p ->> 'fel' <> 'om' and p ->> 'space_id' is null then raise exception 'Alege locația.'; end if;
  if p ->> 'fel' = 'om' and p ->> 'catre' is null and p ->> 'rol' is null then raise exception 'Alege cui îi scrii.'; end if;
  if coalesce(p ->> 'catre', '00000000-0000-0000-0000-000000000000') !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' then raise exception 'Alege cui îi scrii.'; end if;
  if jsonb_typeof(coalesce(p -> 'linii', '[]')) not in ('array', 'null') or jsonb_typeof(coalesce(p -> 'cuvinte', '[]')) not in ('array', 'null') then raise exception 'Mesajul nu s-a trimis. Încearcă din nou.'; end if;
end $function$;
revoke all on function public.mesaj_verifica(p jsonb) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.mesaje_de_facut()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'mie', (select coalesce(jsonb_agg(mesaj_rand(m, auth.uid()) order by m.created_at), '[]') from mesaje m join mesaje_oameni o on o.mesaj_id = m.id and o.user_id = auth.uid() left join semnalari g on g.id = m.semnalare_id
      where is_member() and case when m.fel = 'om' then o.gata_la is null and m.created_at > now() - interval '7 days' when m.fel = 'neconform' then o.gata_la is null else g.status in ('deschisa', 'in_lucru') end),
    'cu_drum', (select coalesce(jsonb_agg(m.semnalare_id), '[]') from mesaje m join semnalari g on g.id = m.semnalare_id where is_member() and g.status in ('deschisa', 'in_lucru') and can_see_space(g.space_id)))
$function$;
revoke all on function public.mesaje_de_facut() from public, anon, authenticated, service_role;
grant execute on function public.mesaje_de_facut() to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.rebut_anexa()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not exists (select 1 from spaces s where rebut_drept(s.id) is not null) then raise exception 'Nu ai acces.'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('space_id', s.id, 'scoate', rebut_drept(s.id) = 'scoate',
      'linii', (select coalesce(jsonb_agg(rebut_rand(l) order by l.nume, l.zi, l.id), '[]') from rebut_linii l where l.space_id = s.id and l.bon_id is null),
      'bonuri', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'numar', b.numar, 'la', b.la, 'de', nume_om(b.user_id), 'linii', (select coalesce(jsonb_agg(rebut_rand(l) order by l.nume, l.zi, l.id), '[]') from rebut_linii l where l.bon_id = b.id)) order by b.la desc), '[]')
        from (select * from rebut_bonuri x where x.space_id = s.id order by x.la desc limit 12) b)) order by s.position, s.id), '[]')
    from spaces s where rebut_drept(s.id) is not null and exists (select 1 from rebut_linii l where l.space_id = s.id));
end $function$;
revoke all on function public.rebut_anexa() from public, anon, authenticated, service_role;
grant execute on function public.rebut_anexa() to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.rebut_bon_anuleaza(p_id bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare b public.rebut_bonuri;
begin
  select * into b from rebut_bonuri where id = p_id for update;
  if b.id is null or rebut_drept(b.space_id) is distinct from 'scoate' then raise exception 'Nu ai acces.'; end if;
  update rebut_linii set bon_id = null where bon_id = p_id; delete from rebut_bonuri where id = p_id;
  perform act(auth.uid(), b.space_id, 'rebut', 'a dat înapoi bonul de consum ' || b.numar, '#/rebut');
end $function$;
revoke all on function public.rebut_bon_anuleaza(p_id bigint) from public, anon, authenticated, service_role;
grant execute on function public.rebut_bon_anuleaza(p_id bigint) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.rebut_drept(p_space text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when not is_member() then null when array(select rolurile_omului(auth.uid())) && '{GM,GD}' then 'scoate' when array(select rolurile_omului(auth.uid())) && '{EC}' then 'vede'
    when array(select rolurile_omului(auth.uid())) && '{RL}' and vede_locatia(auth.uid(), p_space) then 'vede' end
$function$;
revoke all on function public.rebut_drept(p_space text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.rebut_pe_bon(p_space text, p_numar text, p_linii bigint[])
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare b bigint; n int; nr text := trim(coalesce(p_numar, ''));
begin
  if rebut_drept(p_space) is distinct from 'scoate' then raise exception 'Nu ai acces.'; end if;
  if nr !~ '^[0-9A-Za-z/. -]{1,30}$' or nr !~ '[0-9A-Za-z]' then raise exception 'Scrie numărul bonului de consum.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(p_space || '|' || nr, 8));
  if exists (select 1 from rebut_bonuri where space_id = p_space and numar = nr) then raise exception 'Bonul % e deja trecut aici.', nr; end if;
  perform 1 from rebut_linii where id = any (p_linii) order by id for update;
  select count(*) into n from rebut_linii where id = any (p_linii) and space_id = p_space and bon_id is null;
  if n = 0 or n <> (select count(distinct x) from unnest(p_linii) x) then raise exception 'Anexa s-a schimbat între timp. Uită-te din nou.'; end if;
  insert into rebut_bonuri (space_id, numar, user_id) values (p_space, nr, auth.uid()) returning id into b;
  update rebut_linii set bon_id = b where id = any (p_linii);
  perform act(auth.uid(), p_space, 'rebut', 'a scos rebutul pe bonul de consum ' || nr, '#/rebut');
  return b;
end $function$;
revoke all on function public.rebut_pe_bon(p_space text, p_numar text, p_linii bigint[]) from public, anon, authenticated, service_role;
grant execute on function public.rebut_pe_bon(p_space text, p_numar text, p_linii bigint[]) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.rebut_produse()
 RETURNS TABLE(cod text, nume text, unitate text, ordine bigint)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if to_regclass('horeca.vanzari') is null then return; end if;          -- fără datele din gestiune, produsul se scrie de mână
  return query select v.cod_sursa, (array_agg(v.denumire_sursa order by v.data_business desc))[1], case when bool_or(v.cantitate <> trunc(v.cantitate)) then 'kg' else 'buc' end, row_number() over (order by sum(v.cantitate) desc, v.cod_sursa)
    from horeca.vanzari v where v.organization_id in (select l.organization_id from horeca.locatii l join spaces s on s.id = l.portal_space_id where can_see_space(s.id)) and v.data_business >= current_date - 60
      and v.tip_linie = 'vanzare' and v.cantitate > 0 and coalesce(v.categorie_sursa, '') <> 'Avans' group by v.cod_sursa;
end $function$;
revoke all on function public.rebut_produse() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.rebut_rand(l rebut_linii)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', l.id, 'zi', l.zi, 'cod', l.cod, 'nume', l.nume, 'unitate', l.unitate, 'cantitate', l.cantitate, 'motiv', l.motiv, 'text', l.text, 'de', nume_om(l.user_id))
$function$;
revoke all on function public.rebut_rand(l rebut_linii) from public, anon, authenticated, service_role;

reset search_path;
reset check_function_bodies;
