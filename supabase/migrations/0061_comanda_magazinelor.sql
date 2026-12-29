-- Vitrina și comanda magazinelor
-- Reconstituită din structura bazei live (citire, 29 decembrie 2026). Conține doar structură, fără date.
-- ATENȚIE: pe baza live aceste obiecte există deja. Fișierul se rulează numai pe o bază nouă, după 0056.
do $garda$ begin
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    if exists (select 1 from supabase_migrations.schema_migrations where version = '20261224010304') then
      raise exception 'Structura din 0061_comanda_magazinelor există deja în această bază. Nu se rulează aici.';
    end if;
  end if;
end $garda$;
set check_function_bodies = off;
set search_path = public, extensions;

CREATE OR REPLACE FUNCTION public.cmag_acelasi(a_id bigint, a_nume text, b_id bigint, b_nume text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case when a_id is not null and b_id is not null then a_id = b_id else a_nume = b_nume end
$function$;
revoke all on function public.cmag_acelasi(a_id bigint, a_nume text, b_id bigint, b_nume text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_acum()
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$ select now() $function$;
revoke all on function public.cmag_acum() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_anunta(p_rol text, p_title text, p_body text, p_url text, p_cheie text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if (select mod from public.cmag_setari where id = 1) <> 'pornit' then return; end if;
  if p_cheie is not null and not public.o_data(p_cheie) then return; end if;
  insert into public.notifications (user_id, kind, title, body, url)
  select o.user_id, 'important', left(p_title, 200), left(p_body, 400), p_url from public.cmag_oameni o join public.profiles p on p.user_id = o.user_id and p.active
  where o.rol = p_rol and o.user_id is distinct from auth.uid();
end $function$;
revoke all on function public.cmag_anunta(p_rol text, p_title text, p_body text, p_url text, p_cheie text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_anunta_magazin(p_space text, p_kind text, p_title text, p_body text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare n int;
begin
  insert into public.notifications (user_id, kind, title, body, url, space_id)
  select r, p_kind, left(p_title, 200), left(p_body, 400), '#/acum', p_space from public.cmag_responsabili(p_space) r where r is distinct from auth.uid();
  get diagnostics n = row_count; return n;
end $function$;
revoke all on function public.cmag_anunta_magazin(p_space text, p_kind text, p_title text, p_body text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_aproba(p_id text, p_decizie text, p_date jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare eu uuid := auth.uid(); v_zi date; z public.cmag_zile; n int := 0; t text; vazut jsonb := p_date->'productie'; prod boolean := false; asteapta int;
begin
  if not public.cmag_e('aproba') then raise exception 'Comanda o aprobă numai cine este trecut pentru aprobare.' using errcode = '42501'; end if;
  if p_decizie is distinct from 'aproba' then raise exception 'Comanda are un singur răspuns: Done. Fără el, pleacă comanda fixă.'; end if;
  if p_id is null or p_id !~ '^\d{4}-\d\d-\d\d:\d{1,9}$' then raise exception 'Comanda nu există.'; end if;
  v_zi := split_part(p_id, ':', 1)::date;
  if v_zi <> public.cmag_azi() + 1 then raise exception 'Cardul e din altă zi. Deschide din nou „Acum”.'; end if;
  prod := coalesce(jsonb_typeof(vazut) = 'array', false) and to_regprocedure('public.prod_aproba(date, jsonb)') is not null;
  select * into z from public.cmag_zile where zi = v_zi for update;
  if public.cmag_vizibil(v_zi) and z.zi is not null then
    if z.aprobat_la is not null and not prod then return jsonb_build_object('stare', 'deja', 'decizie', 'aproba', 'de', public.cmag_nume(z.aprobat_de), 'eu', z.aprobat_de = eu); end if;
    select count(*) into asteapta from public.cmag_diferente(v_zi);
    if z.aprobat_la is null and asteapta > 0 and (select agent_pornit from public.cmag_setari where id = 1) and z.calculat_la is not null then
      if z.trimis_la is not null or public.cmag_ora() >= (select ora_limita from public.cmd_setari where id = 1) then
        if not prod or split_part(p_id, ':', 2) <> '0' then raise exception 'Ora-limită a trecut. Pentru % pleacă comanda fixă.', public.cmd_zi_text(v_zi); end if;
      elsif z.versiune <> split_part(p_id, ':', 2)::int then raise exception 'Propunerea s-a schimbat între timp. Uită-te din nou.';
      else
        update public.cmag_linii set aprobat = propus where id in (select id from public.cmag_diferente(v_zi)); get diagnostics n = row_count;
        update public.cmag_zile set aprobat_de = eu, aprobat_la = public.cmag_acum() where zi = v_zi;
        t := case when n = 1 then 'o schimbare' else n || ' schimbări' end || ' la comanda magazinelor pentru ' || to_char(v_zi, 'DD.MM');
        perform public.act(eu, null, 'comanda', 'a aprobat ' || t, '#/comenzi?zi=' || v_zi); perform public.cmag_scrie('A aprobat ' || t);
      end if;
    end if;
  end if;
  if prod then execute 'select public.prod_aproba($1, $2)' using v_zi, vazut; end if;
  if n = 0 and not prod then raise exception '%', case when (select agent_pornit and mod = 'pornit' from public.cmag_setari where id = 1) then 'Nu mai este nicio schimbare de aprobat.' else 'Agentul a fost oprit. Pleacă numai comanda fixă.' end; end if;
  return jsonb_build_object('stare', 'salvat', 'decizie', 'aproba', 'anuntati', 0);        -- secțiile și magazinele află o dată, când pleacă comanda
end $function$;
revoke all on function public.cmag_aproba(p_id text, p_decizie text, p_date jsonb) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_azi()
 RETURNS date
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$ select (public.cmag_acum() at time zone 'Europe/Bucharest')::date $function$;
revoke all on function public.cmag_azi() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_calculeaza(p_zi date)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
#variable_conflict use_column
declare st public.cmag_setari; z public.cmag_zile; l public.cmag_linii; h record; y public.cmag_linii; ieri date; mn numeric; maxim numeric; x numeric; mot text; pas text; dat jsonb; ina numeric; schimbat boolean; s record; pl numeric;
begin
  perform public.cmag_pregateste(p_zi);
  select * into z from public.cmag_zile where zi = p_zi for update;
  if z.trimis_la is not null or z.aprobat_la is not null then return false; end if;
  select * into st from public.cmag_setari where id = 1;
  create temp table if not exists _cmag (id bigint primary key, propus numeric, motiv text, pastrat text, dat jsonb, inainte numeric) on commit drop;
  truncate pg_temp._cmag;
  for l in select * from public.cmag_linii where zi = p_zi and fix > 0 order by id loop
    x := l.fix; mot := ''; pas := ''; dat := '{}'; y := null; mn := null; ina := null;
    ieri := public.cmag_ultima_zi(l.space_id);
    select bucati into mn from public.cmag_minim where produs_id = l.produs_id;
    if l.produs_id is null then pas := 'Nu e în catalog';
    elsif st.saptamani is null then pas := 'Nu e stabilit câte săptămâni se compară';
    elsif mn is null then pas := 'Minimul de vitrină nu e stabilit';
    elsif ieri is null or not exists (select 1 from public.cmag_linii where zi = ieri and space_id = l.space_id) then pas := 'Lipsesc datele din ultima zi deschisă';
    else
      select * into y from public.cmag_linii where zi = ieri and space_id = l.space_id and produs_id = l.produs_id;
      select count(*) as n, count(*) filter (where q.lipsa) as lipsa, min(q.zi) filter (where q.lipsa) as lipsa_zi, min(q.zi) filter (where not q.lipsa and q.rest <> 0) as rest_zi,
        count(*) filter (where q.devreme) as devreme, avg(q.vandut) filter (where not q.devreme) as medie, avg(q.primit) as primit, avg(q.vandut_inainte) as inainte, bool_or(q.vandut_inainte is null) as fara_ore,
        max(q.zi) filter (where q.devreme) as devreme_zi, (array_agg(q.ultima_vanzare order by q.zi desc) filter (where q.devreme))[1] as devreme_ora,
        jsonb_agg(jsonb_build_object('zi', q.zi, 'primit', q.primit, 'vandut', q.vandut, 'ramas', q.ramas, 'transferat', q.transferat, 'ultima_vanzare', q.ultima_vanzare, 's_a_terminat_devreme', q.devreme) order by q.zi) as zile
      into h from (
        select d.zi, k.primit, k.vandut, k.ramas, k.transferat, k.ultima_vanzare, k.vandut_inainte, public.cmag_rest(k) as rest,
          (k.primit is null or k.vandut is null or k.ramas is null or k.transferat is null or (k.ramas = 0 and k.ultima_vanzare is null)) as lipsa,
          -- s-a terminat înainte de ora până la care vitrina trebuie să fie plină: vânzarea nu mai arată cererea
          coalesce(k.ramas = 0 and k.ultima_vanzare < pr.inchide - make_interval(mins => st.plina_minute), false) as devreme
        from (select p_zi - 7 * n as zi from generate_series(1, st.saptamani) n) d cross join lateral public.cmag_program(l.space_id, d.zi) pr    -- zilele închise nu intră în medie
          left join public.cmag_linii k on k.zi = d.zi and k.space_id = l.space_id and k.produs_id = l.produs_id
        where pr.deschis and k.primit is distinct from 0 and d.zi <> all (st.fara_zile)) q;
      dat := jsonb_build_object('zile', coalesce(h.zile, '[]'), 'medie', round(h.medie, 2), 'minim', mn, 'saptamani', st.saptamani, 'procent', st.procent, 'bucati', st.bucati);
      if h.fara_ore is false then ina := h.inainte; end if;
      if y.id is not null and (y.primit is null or y.vandut is null or y.ramas is null or y.transferat is null) then pas := 'Lipsesc date din ' || public.cmd_zi_text(ieri);
      elsif y.id is not null and public.cmag_rest(y) <> 0 then pas := 'Marfa nu se închide din ' || public.cmd_zi_text(ieri);
      elsif h.n = 0 then pas := 'Nicio zi de comparat';
      elsif h.lipsa > 0 then pas := 'Lipsesc date din ' || public.cmd_zi_text(h.lipsa_zi);
      elsif h.rest_zi is not null then pas := 'Marfa nu se închide din ' || public.cmd_zi_text(h.rest_zi);
      else
        -- „2 bucăți” are sens numai la bucăți; la kilograme rămâne procentul
        maxim := case when l.unitate = 'buc' then greatest(floor(l.fix * st.procent / 100), st.bucati) else round(l.fix * st.procent / 100, 1) end;
        if h.devreme = h.n then x := l.fix + maxim;                                               -- cererea e mai mare decât vânzarea, dar nu se știe cu cât: limita, cu aprobare
        else x := case when l.unitate = 'buc' then ceil(round(h.medie + mn, 2)) else round(h.medie + mn, 1) end; if h.devreme > 0 then x := greatest(x, l.fix); end if; end if;
        x := least(l.fix + maxim, greatest(l.fix - maxim, x));
        if x < l.fix then x := least(l.fix, greatest(x, mn, case when l.unitate = 'buc' then 1 else 0.1 end)); end if;    -- nu coboară sub minim și nu scoate produsul
        mot := case when x = l.fix then '' when h.devreme > 0 and x > l.fix then 'S-a terminat la ' || to_char(h.devreme_ora, 'HH24:MI') || ', ' || public.cmd_zi_text(h.devreme_zi)
          when h.n = 1 then 'Săptămâna trecută s-au vândut ' || public.cmag_nr(h.medie) || ' din ' || public.cmag_nr(h.primit)
          else 'În ' || h.n || ' săptămâni s-au vândut în medie ' || public.cmag_nr(round(h.medie, 1)) || ' din ' || public.cmag_nr(round(h.primit, 1)) end;
      end if;
    end if;
    insert into pg_temp._cmag values (l.id, x, mot, pas, dat, ina);
  end loop;
  -- Regula vitrinei: comanda nu scade dacă vitrina ar coborî sub jumătate înainte de ora hotărâtă.
  for s in select l.space_id, sum(c.propus) as intra, sum(c.inainte) as pleaca, bool_or(c.inainte is null) as fara_ore, bool_or(c.propus < l.fix) as scade
      from pg_temp._cmag c join public.cmag_linii l on l.id = c.id where l.sectie <> 'brutarie' and l.unitate = 'buc' group by 1 loop
    continue when not s.scade;
    pl := (st.vitrina_plina->>s.space_id)::numeric;
    pas := case when pl is null then 'Nu e stabilit cât e o vitrină plină, deci nu scad' when s.fara_ore then 'Lipsesc vânzările pe ore, deci nu scad' when s.intra - s.pleaca < pl / 2 then 'Vitrina ar coborî sub jumătate, deci nu scad' end;
    if pas is not null then update pg_temp._cmag c set propus = l.fix, motiv = '', pastrat = pas from public.cmag_linii l where l.id = c.id and l.space_id = s.space_id and l.sectie <> 'brutarie' and c.propus < l.fix; end if;
  end loop;
  schimbat := exists (select 1 from pg_temp._cmag c join public.cmag_linii l on l.id = c.id where (l.propus, l.motiv) is distinct from (c.propus, c.motiv));
  update public.cmag_linii l set propus = c.propus, motiv = c.motiv, pastrat = c.pastrat, date_folosite = c.dat from pg_temp._cmag c where c.id = l.id;
  update public.cmag_zile set calculat_la = public.cmag_acum(), versiune = versiune + case when schimbat or versiune = 0 then 1 else 0 end where zi = p_zi;
  return schimbat;
end $function$;
revoke all on function public.cmag_calculeaza(p_zi date) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_card()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare maine date := public.cmag_azi() + 1; z public.cmag_zile; n int; m jsonb; pr jsonb; lim time := (select ora_limita from public.cmd_setari where id = 1);
begin
  if not public.cmag_e('aproba') then return '[]'; end if;
  begin pr := public.cmag_productie(maine); exception when others then raise warning 'prod_decizie: %', sqlerrm; end;     -- producția nu ține comanda pe loc
  select * into z from public.cmag_zile where zi = maine;
  if public.cmag_vizibil(maine) and (select agent_pornit from public.cmag_setari where id = 1) and public.cmag_ora() < lim and z.calculat_la is not null and z.aprobat_la is null and z.trimis_la is null then
    select sum(q.n), jsonb_agg(jsonb_build_object('nume', public.nume_loc(q.space_id), 'linii', q.linii) order by s.position) into n, m
    from (select d.space_id, count(*) n, jsonb_agg(jsonb_build_object('produs', d.produs_nume, 'fix', d.fix, 'propus', d.propus, 'motiv', d.motiv) order by d.position, d.id) linii from public.cmag_diferente(maine) d group by 1) q join public.spaces s on s.id = q.space_id;
  end if;
  if n is null and pr is null then return '[]'; end if;
  return jsonb_build_array(jsonb_build_object('org', public.cmag_org(), 'sursa', 'comanda', 'id', maine || ':' || case when n is null then 0 else z.versiune end,   -- 0 = cardul nu are schimbări ale magazinelor
    'eticheta', 'Comanda de mâine',
    'titlu', case when n = 1 then 'O schimbare față de comanda fixă' when n > 1 then n || ' schimbări față de comanda fixă' else 'Comanda de mâine' end,
    'magazine', coalesce(m, '[]'), 'ora_limita', to_char(lim, 'HH24:MI'), 'de_verificat', '[]'::jsonb, 'direct', true) || case when pr is null then '{}' else jsonb_build_object('productie', pr) end);
end $function$;
revoke all on function public.cmag_card() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_cere_agent(p_motiv text)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.cmag_e('agent') then raise exception 'Nu ai acces.' using errcode = '42501'; end if;
  if length(btrim(coalesce(p_motiv, ''))) < 3 then raise exception 'Scrie motivul, ca să rămână în istoric.'; end if;
end $function$;
revoke all on function public.cmag_cere_agent(p_motiv text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_comandat(l cmag_linii)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(sum(x.cantitate), 0) from public.cmd_linii x join public.cmd_comenzi c on c.id = x.comanda_id
  where c.zi = l.zi and c.space_id = l.space_id and c.fel = 'magazin' and c.stare = 'trimisa' and x.stare <> 'refuzata' and public.cmag_acelasi(x.produs_id, x.produs_nume, l.produs_id, l.produs_nume)
$function$;
revoke all on function public.cmag_comandat(l cmag_linii) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_date_zi(p_zi date, p_space text, p jsonb)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare n int; t date;
begin
  if p_zi >= public.cmag_azi() then raise exception 'Ziua nu s-a încheiat.'; end if;
  perform public.cmag_pregateste(p_zi);
  update public.cmag_linii l set vandut = x.vandut, vandut_inainte = x.vandut_inainte, transferat = x.transferat, din_ieri = x.din_ieri, ultima_vanzare = x.ultima_vanzare,
    primit = case when c.primit_la is null then x.primit else l.primit end, ramas = case when c.ramas_la is null then x.ramas else l.ramas end
  from jsonb_to_recordset(p) x(produs_id bigint, vandut numeric, vandut_inainte numeric, transferat numeric, ultima_vanzare time, primit numeric, ramas numeric, din_ieri numeric), public.cmag_comenzi c
  where l.zi = p_zi and l.space_id = p_space and l.produs_id = x.produs_id and c.zi = l.zi and c.space_id = l.space_id;
  get diagnostics n = row_count;
  -- date sosite după calcul: propunerea neaprobată se reface
  for t in select zi from public.cmag_zile where zi > public.cmag_azi() and calculat_la is not null and aprobat_la is null and trimis_la is null loop perform public.cmag_calculeaza(t); end loop;
  return n;
end $function$;
revoke all on function public.cmag_date_zi(p_zi date, p_space text, p jsonb) from public, anon, authenticated, service_role;
grant execute on function public.cmag_date_zi(p_zi date, p_space text, p jsonb) to service_role;

CREATE OR REPLACE FUNCTION public.cmag_de_trimis(l cmag_linii)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when q.c = 0 then q.f when l.schimbat is not null then greatest(0, q.f - q.c) else 0 end from (select public.cmag_final(l) f, public.cmag_comandat(l) c) q
$function$;
revoke all on function public.cmag_de_trimis(l cmag_linii) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_diferente(p_zi date)
 RETURNS SETOF cmag_linii
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select l.* from public.cmag_linii l join public.cmag_comenzi c on c.zi = l.zi and c.space_id = l.space_id
  where l.zi = p_zi and l.propus <> l.fix and l.schimbat is null and l.aprobat is null and c.oprita_la is null order by l.position, l.id
$function$;
revoke all on function public.cmag_diferente(p_zi date) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_e(p_rol text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.is_member() and exists (select 1 from public.cmag_oameni where user_id = auth.uid() and rol = p_rol)
$function$;
revoke all on function public.cmag_e(p_rol text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_final(l cmag_linii)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when c.oprita_la is not null then 0 when l.schimbat is not null then l.schimbat when s.agent_pornit and l.aprobat is not null then l.aprobat else l.fix end
  from public.cmag_comenzi c, public.cmag_setari s where c.zi = l.zi and c.space_id = l.space_id and s.id = 1
$function$;
revoke all on function public.cmag_final(l cmag_linii) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_la_ora()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare st public.cmag_setari; azi date := public.cmag_azi(); maine date := public.cmag_azi() + 1; ora time := public.cmag_ora(); lim time := (select ora_limita from public.cmd_setari where id = 1); n int; r record; t text;
begin
  select * into st from public.cmag_setari where id = 1;
  if st.mod = 'oprit' then return; end if;
  if not exists (select 1 from public.spaces s, public.cmag_program(s.id, maine) p where s.type = 'magazin' and p.deschis) then maine := null; end if;    -- mâine e închis peste tot: nicio comandă

  if maine is not null and (st.mod = 'umbra' or maine >= st.prima_zi) and ora >= st.ora_propunere and ora < lim then
    begin
      if not exists (select 1 from public.cmag_zile where zi = maine and calculat_la is not null) then
        perform public.cmag_calculeaza(maine);
        select count(*) into n from public.cmag_diferente(maine);
        if n > 0 and st.mod = 'pornit' and st.agent_pornit then
          perform public.cmag_anunta('aproba', 'Comanda de mâine: ' || case when n = 1 then 'o schimbare' else n || ' schimbări' end, 'Fără Done până la ' || to_char(lim, 'HH24:MI') || ', pleacă comanda fixă.', '#/acum', 'cmag-aproba:' || maine); end if;
      end if;
    exception when others then raise warning 'cmag_calculeaza: %', sqlerrm;                   -- fără propunere rămâne comanda fixă; se vede în istoric, o dată pe zi
      if public.o_data('cmag-calcul:' || maine) then perform public.cmag_scrie('Propunerea pentru ' || public.cmd_zi_text(maine) || ' nu s-a putut calcula', sqlerrm, null); end if; end;
  end if;
  if st.mod <> 'pornit' then return; end if;

  if maine >= st.prima_zi and ora >= lim and not exists (select 1 from public.cmag_zile where zi = maine and trimis_la is not null) then
    begin perform public.cmag_trimite(maine);
    exception when others then raise warning 'cmag_trimite: %', sqlerrm;
      perform public.cmag_anunta('agent', 'Comanda magazinelor nu a plecat', 'Pentru ' || public.cmd_zi_text(maine) || '. Se încearcă din nou la 5 minute: ' || sqlerrm, '#/comanda-agent', 'cmag-eroare:' || maine); end;
  end if;
  if azi >= st.prima_zi and not exists (select 1 from public.cmag_zile where zi = azi and trimis_la is not null) and exists (select 1 from public.spaces s, public.cmag_program(s.id, azi) p where s.type = 'magazin' and p.deschis) then
    perform public.cmag_anunta('agent', 'Pentru azi nu a plecat nicio comandă', 'Comanda magazinelor pentru ' || public.cmd_zi_text(azi) || ' nu a fost trimisă aseară. Scrie-o din Comenzi.', '#/comenzi?zi=' || azi, 'cmag-ratata:' || azi); end if;

  -- O zi trecută ca închisă după ce comanda ei a plecat: comanda rămâne până o anulează un om.
  perform public.cmag_anunta('agent', 'Zi închisă, comandă plecată · ' || public.nume_loc(k.space_id), public.cmd_zi_text(k.zi) || ' e trecută acum ca închisă, dar comanda e la producție. Dacă nu se livrează, anuleaz-o din Comenzi.', '#/comenzi?zi=' || k.zi, 'cmag-inchis:' || k.space_id || ':' || k.zi)
    from public.cmag_comenzi k join public.cmd_comenzi o on o.id = k.comanda_id and o.stare = 'trimisa' cross join lateral public.cmag_program(k.space_id, k.zi) g where k.zi >= azi and not g.deschis;

  -- Produsele comandate de mână intră și ele pe lista de primit.
  insert into public.cmag_linii (zi, space_id, produs_id, produs_nume, sectie, unitate, position, fix, propus, trimis)
  select distinct on (c.space_id, coalesce(x.produs_id::text, x.produs_nume)) azi, c.space_id, x.produs_id, x.produs_nume, x.sectie, x.unitate, 9000, 0, 0, 0 from public.cmd_linii x join public.cmd_comenzi c on c.id = x.comanda_id join public.cmag_comenzi k on k.zi = c.zi and k.space_id = c.space_id join public.cmag_zile z on z.zi = c.zi and z.trimis_la is not null
  where c.zi = azi and c.fel = 'magazin' and c.stare = 'trimisa' and x.stare <> 'refuzata' and k.primit_la is null
    and not exists (select 1 from public.cmag_linii l where l.zi = azi and l.space_id = c.space_id and public.cmag_acelasi(x.produs_id, x.produs_nume, l.produs_id, l.produs_nume)) on conflict do nothing;
  -- Ce a venit altfel decât s-a comandat: un mesaj pentru secții, după ce a trecut timpul de „Anulează”.
  for r in select k.zi, k.space_id from public.cmag_comenzi k where k.primit_la < public.cmag_acum() - interval '1 minute' and not k.primit_anuntat and k.zi >= azi - 1 loop
    update public.cmag_comenzi set primit_anuntat = true where zi = r.zi and space_id = r.space_id;
    select string_agg(l.produs_nume || ': ' || public.cmag_nr(l.primit) || ' din ' || public.cmag_nr(q.c), ', ' order by l.position, l.id) into t from public.cmag_linii l cross join lateral (select public.cmag_comandat(l) c) q where l.zi = r.zi and l.space_id = r.space_id and l.primit <> q.c;
    if t is not null then perform public.cmd_anunta_sectii((select array_agg(distinct l.sectie) from public.cmag_linii l where l.zi = r.zi and l.space_id = r.space_id and l.primit <> public.cmag_comandat(l)),
      public.nume_loc(r.space_id) || ' a primit altfel', left(t, 400), '#/comenzi?zi=' || r.zi); end if;
  end loop;
  if ora >= st.ora_propunere then begin perform public.cmag_semnaleaza(); exception when others then raise warning 'cmag_semnaleaza: %', sqlerrm; end; end if;
end $function$;
revoke all on function public.cmag_la_ora() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_lipsuri(p_blocante boolean)
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(array_agg(x.t order by x.o, x.t), '{}') from public.cmag_setari s cross join lateral (
    select 1 o, 'Nu e stabilită prima zi.' t where s.prima_zi is null and p_blocante
    union all select 2, 'Nimeni nu este trecut să aprobe.' where p_blocante and not exists (select 1 from public.cmag_oameni o join public.profiles p on p.user_id = o.user_id and p.active where o.rol = 'aproba')
    union all select 3, public.nume_loc(m.id) || ' nu are comandă fixă.' from public.spaces m where p_blocante and m.type = 'magazin' and not exists (select 1 from public.cmag_fixa f where f.space_id = m.id and f.valabil_de_la <= coalesce(s.prima_zi, public.cmag_azi() + 1))
    union all select 4, 'Prima zi, ' || public.cmd_zi_text(s.prima_zi) || ', e trecută ca închisă.' where p_blocante and s.prima_zi >= public.cmag_azi() and not exists (select 1 from public.spaces m, public.cmag_program(m.id, s.prima_zi) g where m.type = 'magazin' and g.deschis)
    union all select 5, 'Câte săptămâni compară agentul: de stabilit.' where not p_blocante and s.saptamani is null
    union all select 6, 'Vitrina plină la ' || public.nume_loc(m.id) || ': de stabilit.' from public.spaces m where not p_blocante and m.type = 'magazin' and not s.vitrina_plina ? m.id
    union all select 7, 'Minimul de vitrină: de stabilit la ' || count(*) || ' produse.' from (select distinct f.produs_id from public.cmag_fixa f where f.produs_id is not null and not exists (select 1 from public.cmag_minim n where n.produs_id = f.produs_id)) q where not p_blocante having count(*) > 0
    union all select 8, count(*) || ' produse din comanda fixă nu sunt în catalog.' from (select distinct f.produs_nume from public.cmag_fixa f where f.produs_id is null) q where not p_blocante having count(*) > 0) x where s.id = 1
$function$;
revoke all on function public.cmag_lipsuri(p_blocante boolean) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_nr(x numeric)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$ select replace(trim_scale(round(x, 2))::text, '.', ',') $function$;
revoke all on function public.cmag_nr(x numeric) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_nume(u uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ select full_name from public.profiles where user_id = u $function$;
revoke all on function public.cmag_nume(u uuid) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_ora()
 RETURNS time without time zone
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$ select (public.cmag_acum() at time zone 'Europe/Bucharest')::time $function$;
revoke all on function public.cmag_ora() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_org()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select l.organization_id from horeca.locatii l join public.spaces s on s.id = l.portal_space_id and s.type = 'magazin' order by s.position limit 1
$function$;
revoke all on function public.cmag_org() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_poate(p_space text, p_ce text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.is_member() and public.cmag_vizibil(public.cmag_azi()) and (auth.uid() in (select public.cmag_responsabili(p_space))
    or exists (select 1 from public.shifts t join public.clockings k on k.user_id = t.user_id and k.space_id = t.space_id and k.clock_out is null
       where t.user_id = auth.uid() and t.space_id = p_space and t.day = public.cmag_azi() and case p_ce when 'primit' then t.opens when 'ramas' then t.closes else t.opens or t.closes end))
$function$;
revoke all on function public.cmag_poate(p_space text, p_ce text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_pregateste(p_zi date)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s record; v date;
begin
  insert into public.cmag_zile (zi) values (p_zi) on conflict do nothing;
  perform 1 from public.cmag_zile where zi = p_zi for update;
  if exists (select 1 from public.cmag_zile where zi = p_zi and trimis_la is not null) then return; end if;
  for s in select sp.id, pr.deschis from public.spaces sp, public.cmag_program(sp.id, p_zi) pr where sp.type = 'magazin' loop
    if not s.deschis then delete from public.cmag_comenzi where zi = p_zi and space_id = s.id; continue; end if;
    insert into public.cmag_comenzi (zi, space_id) values (p_zi, s.id) on conflict do nothing;
    select max(valabil_de_la) into v from public.cmag_fixa where space_id = s.id and valabil_de_la <= p_zi;
    delete from public.cmag_linii l where l.zi = p_zi and l.space_id = s.id and l.fix > 0 and not exists (select 1 from public.cmag_fixa f
      where f.space_id = s.id and f.valabil_de_la = v and f.produs_nume = l.produs_nume and f.cantitati[extract(isodow from p_zi)::int] > 0);
    insert into public.cmag_linii as l (zi, space_id, produs_id, produs_nume, sectie, unitate, position, fix, propus)
    select p_zi, s.id, f.produs_id, f.produs_nume, f.sectie, f.unitate, f.position, q.n, q.n from public.cmag_fixa f cross join lateral (select f.cantitati[extract(isodow from p_zi)::int] n) q
    where f.space_id = s.id and f.valabil_de_la = v and q.n > 0
    on conflict (zi, space_id, produs_nume) do update set fix = excluded.fix, propus = excluded.fix, motiv = '', aprobat = null, produs_id = excluded.produs_id, sectie = excluded.sectie, unitate = excluded.unitate, position = excluded.position
      where (l.fix, l.produs_id, l.sectie, l.unitate) is distinct from (excluded.fix, excluded.produs_id, excluded.sectie, excluded.unitate);
  end loop;
end $function$;
revoke all on function public.cmag_pregateste(p_zi date) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_productie(p_maine date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare p jsonb;
begin
  if to_regprocedure('public.prod_decizie()') is null then return null; end if;
  execute 'select public.prod_decizie()' into p;
  if p is null or jsonb_typeof(p) <> 'object' then return null; end if;
  if jsonb_typeof(p #> '{intrare,fixe}') = 'array' and (select agent_pornit from public.cmag_setari where id = 1) and public.cmag_vizibil(p_maine) then
    p := jsonb_set(p, '{intrare,fixe}', coalesce((select jsonb_agg(case when f->>'zi' = p_maine::text and jsonb_typeof(f->'linii') = 'array' then jsonb_set(f, '{linii}', coalesce((
        select jsonb_agg(case when d.propus is null then x else jsonb_set(x, '{cantitate}', to_jsonb(d.propus)) end order by o)
        from jsonb_array_elements(f->'linii') with ordinality q(x, o) left join public.cmag_diferente(p_maine) d on d.space_id = f->>'space_id' and (d.produs_id::text = x->>'produs_id' or (d.produs_id is null and d.produs_nume = x->>'produs'))), '[]')) else f end order by n)
      from jsonb_array_elements(p #> '{intrare,fixe}') with ordinality e(f, n)), '[]'));
  end if;
  return p;
end $function$;
revoke all on function public.cmag_productie(p_maine date) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_program(p_space text, p_zi date)
 RETURNS TABLE(deschis boolean, deschide time without time zone, inchide time without time zone, motiv text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select x.desch, case when x.desch then coalesce(e.deschide, h.opens) end, case when x.desch then coalesce(e.inchide, h.closes) end,
    case when x.desch then '' when e.stare = 'propus' then 'de_confirmat' when e.stare = 'inchis' then 'inchis' else 'fara_program' end
  from (select 1) unu
  left join horeca.locatii l on l.portal_space_id = p_space
  left join public.space_hours h on h.space_id = p_space and h.weekday = extract(isodow from p_zi)
  left join lateral (select z.stare, z.deschide, z.inchide from horeca.zile_program z where z.organization_id = l.organization_id and z.zi = p_zi and (z.locatie_id is null or z.locatie_id = l.id)
    order by z.locatie_id nulls last limit 1) e on true
  cross join lateral (select case when e.stare = 'inchis' or l.activa is false then false when coalesce(e.inchide, h.closes) is null then false when e.stare = 'deschis' then true
      when e.stare = 'propus' then exists (select 1 from public.shifts t where t.space_id = p_space and t.day = p_zi)
      else not extract(isodow from p_zi)::int = any (coalesce(l.zile_inchise::int[], '{}')) end as desch) x
$function$;
revoke all on function public.cmag_program(p_space text, p_zi date) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_pune_om(p_username text, p_rol text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid;
begin
  select user_id into u from public.profiles where lower(username) = lower(btrim(p_username)) and active;
  if u is null then raise exception 'Contul „%” nu există sau nu e activ.', p_username; end if;
  if p_rol is null then delete from public.cmag_oameni where user_id = u; return p_username || ': fără acces la comanda magazinelor'; end if;
  if p_rol not in ('agent', 'aproba') then raise exception 'Rolul este „agent” sau „aproba”.'; end if;
  if not public.e_conducere(u) then raise exception 'Contul „%” nu vede ecranele conducerii, deci nu ar avea de unde să lucreze.', p_username; end if;
  insert into public.cmag_oameni values (u, p_rol) on conflict (user_id) do update set rol = excluded.rol;
  return p_username || ': ' || p_rol;
end $function$;
revoke all on function public.cmag_pune_om(p_username text, p_rol text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_reface()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare t date;
begin
  for t in select zi from public.cmag_zile where zi > public.cmag_azi() and calculat_la is not null and aprobat_la is null and trimis_la is null loop perform public.cmag_calculeaza(t); end loop;
end $function$;
revoke all on function public.cmag_reface() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_refuz()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r record;
begin
  for r in select k.zi, k.space_id, string_agg(n.produs_nume, ', ' order by n.id) as produse, max(n.raspuns) as de_ce from noi n join vechi v on v.id = n.id join public.cmag_comenzi k on k.comanda_id = n.comanda_id
           where n.stare = 'refuzata' and v.stare <> 'refuzata' group by 1, 2 loop
    perform public.cmag_anunta_magazin(r.space_id, 'comanda', 'Producția nu poate · ' || public.cmd_zi_text(r.zi), r.produse || coalesce(' · ' || nullif(r.de_ce, ''), ''));
  end loop;
  return null;
exception when others then raise warning 'cmag_refuz: %', sqlerrm; return null;
end $function$;
revoke all on function public.cmag_refuz() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_responsabili(p_space text)
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with r as (select p.user_id, exists (select 1 from public.raspunde_de d where d.user_id = p.user_id and d.space_id = p_space) as pus
             from public.profiles p where p.active and p.role_code = 'RL' and public.vede_locatia(p.user_id, p_space) and public.anunta_la(p.user_id, p_space))
  select user_id from r where pus or not exists (select 1 from r where pus)
$function$;
revoke all on function public.cmag_responsabili(p_space text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_rest(l cmag_linii)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when abs(q.r) <= case when l.unitate <> 'buc' then 0.2 when exists (select 1 from horeca.produse_sursa p where p.produs_id = l.produs_id and p.kg_pe_bucata is not null) then 1 else 0 end then 0 else q.r end
  from (select l.primit + coalesce(l.din_ieri, 0) - l.vandut - l.ramas - l.transferat as r) q
$function$;
revoke all on function public.cmag_rest(l cmag_linii) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_scrie(p_ce text, p_motiv text DEFAULT ''::text, p_user uuid DEFAULT auth.uid())
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  insert into public.cmag_istoric (la, user_id, ce, motiv) values (public.cmag_acum(), p_user, left(p_ce, 400), left(coalesce(p_motiv, ''), 200))
$function$;
revoke all on function public.cmag_scrie(p_ce text, p_motiv text, p_user uuid) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_semnaleaza()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s record; c public.cmag_comenzi; d date; t text; maine date := public.cmag_azi() + 1;
begin
  for s in select id from public.spaces where type = 'magazin' order by position loop
    d := public.cmag_ultima_zi(s.id);
    if d is not null and public.cmag_vizibil(d) and exists (select 1 from public.cmag_zile where zi = d and trimis_la is not null) then
      select * into c from public.cmag_comenzi where zi = d and space_id = s.id;
      select string_agg(produs_nume || ': primit ' || public.cmag_nr(primit) || case when din_ieri > 0 then ', de ieri ' || public.cmag_nr(din_ieri) else '' end || ', vândut ' || public.cmag_nr(vandut) || ', rămas ' || public.cmag_nr(ramas) || case when transferat > 0 then ', transferat ' || public.cmag_nr(transferat) else '' end, ' · ' order by position, id)
        into t from public.cmag_linii q where zi = d and space_id = s.id and public.cmag_rest(q) <> 0 and (select agent_pornit from public.cmag_setari where id = 1);
      t := concat_ws(' · ', case when c.comanda_id is not null and c.primit_la is null then 'Nu s-a confirmat ce a venit' end, case when c.comanda_id is not null and c.ramas_la is null then 'Nu s-a numărat ce a rămas' end, t);
      if t <> '' and public.o_data('cmag-marfa:' || s.id || ':' || d) then
        if public.cmag_anunta_magazin(s.id, 'problema', 'Marfa nu se închide · ' || public.cmd_zi_text(d), t || '. Până se lămurește, pleacă comanda fixă.') = 0 then
          perform public.cmag_anunta('agent', 'Marfa nu se închide · ' || public.nume_loc(s.id), public.cmd_zi_text(d) || ': ' || t || '. Magazinul nu are responsabil în listă.', '#/comanda-agent'); end if;
      end if;
      if (select agent_pornit from public.cmag_setari where id = 1) and exists (select 1 from public.cmag_linii where zi = d and space_id = s.id and produs_id is not null and vandut is null) then
        perform public.cmag_anunta('agent', 'Lipsesc vânzările din ' || public.cmd_zi_text(d), 'Agentul păstrează comanda fixă.', '#/comanda-agent', 'cmag-vanzari:' || d); end if;
    end if;
    if public.cmag_vizibil(maine) and (select motiv from public.cmag_program(s.id, maine)) = 'de_confirmat' then
      perform public.cmag_anunta('agent', 'Mâine e deschis sau închis?', public.cmd_zi_text(maine) || ' e sărbătoare și nu are ture în orar. Fără răspuns, nu pleacă nicio comandă.', '#/comanda-agent', 'cmag-zi:' || maine); end if;
  end loop;
end $function$;
revoke all on function public.cmag_semnaleaza() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_trimite(p_zi date)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare z public.cmag_zile; c public.cmag_comenzi; v_id bigint; n int := 0; dif int; text_sectii text := ''; v_sectii text[] := '{}'; sch text; de_mana text; cate int; st public.cmag_setari; tot_dif int := 0; v_noi text[];
begin
  perform public.cmag_pregateste(p_zi);
  select * into z from public.cmag_zile where zi = p_zi for update;
  if z.trimis_la is not null then return 0; end if;
  select * into st from public.cmag_setari where id = 1;
  if st.mod <> 'pornit' or st.prima_zi is null or p_zi < st.prima_zi then return 0; end if;
  update public.cmag_zile set trimis_la = public.cmag_acum() where zi = p_zi;
  update public.cmag_linii l set trimis = public.cmag_de_trimis(l), pastrat = case when public.cmag_comandat(l) > 0 and public.cmag_final(l) > 0 then 'Comandat de mână' else l.pastrat end where l.zi = p_zi;
  for c in select k.* from public.cmag_comenzi k join public.spaces s on s.id = k.space_id where k.zi = p_zi order by s.position loop
    continue when c.oprita_la is not null;
    if not exists (select 1 from public.cmag_linii l where l.zi = p_zi and l.space_id = c.space_id and (l.trimis > 0 or public.cmag_comandat(l) > 0)) then
      perform public.cmag_anunta('agent', 'Comanda nu a plecat · ' || public.nume_loc(c.space_id), 'Pentru ' || public.cmd_zi_text(p_zi) || ' magazinul nu are comandă fixă.', '#/comanda-agent');
      continue;
    end if;
    -- Ce află magazinul: totalul schimbat față de comanda fixă și, separat, ce a scris el și rămâne așa.
    select count(*) filter (where not q.mana and q.c + l.trimis <> l.fix), string_agg(l.produs_nume || ' ' || public.cmag_nr(l.fix) || ' → ' || public.cmag_nr(q.c + l.trimis), ', ' order by l.position, l.id) filter (where not q.mana and q.c + l.trimis <> l.fix),
        string_agg(l.produs_nume || ' ' || public.cmag_nr(q.c), ', ' order by l.position, l.id) filter (where q.mana) into dif, sch, de_mana
      from public.cmag_linii l cross join lateral (select t.c, t.c > 0 and l.trimis = 0 as mana from (select public.cmag_comandat(l) c) t) q where l.zi = p_zi and l.space_id = c.space_id;
    if exists (select 1 from public.cmag_linii where zi = p_zi and space_id = c.space_id and trimis > 0) then
      insert into public.cmd_comenzi (fel, space_id, zi, nota, created_by) values ('magazin', c.space_id, p_zi, case dif when 0 then 'Comanda fixă' when 1 then 'Comanda fixă, cu o schimbare' else 'Comanda fixă, cu ' || dif || ' schimbări' end, null) returning id into v_id;
      insert into public.cmd_linii (comanda_id, produs_id, produs_nume, sectie, cantitate, unitate)
      select v_id, produs_id, produs_nume, sectie, trimis, unitate from public.cmag_linii where zi = p_zi and space_id = c.space_id and trimis > 0 order by position, id;
      get diagnostics cate = row_count;
      update public.cmag_comenzi set comanda_id = v_id where zi = p_zi and space_id = c.space_id;
      select array_agg(distinct sectie) into v_noi from public.cmag_linii where zi = p_zi and space_id = c.space_id and trimis > 0; v_sectii := v_sectii || v_noi;
      text_sectii := text_sectii || case when text_sectii = '' then '' else ' · ' end || public.nume_loc(c.space_id) || ': ' || cate || case when cate = 1 then ' produs' else ' produse' end; n := n + 1; tot_dif := tot_dif + dif;
    end if;
    -- magazinul află o dată, numai dacă are ce afla
    if dif > 0 or de_mana is not null then perform public.cmag_anunta_magazin(c.space_id, 'comanda', 'Comanda ta pentru ' || public.cmd_zi_text(p_zi), concat_ws('. ', 'Schimbat: ' || sch, 'Comandat de tine, nu și din comanda fixă: ' || de_mana)); end if;
  end loop;
  if n > 0 then
    perform public.cmd_anunta_sectii(array(select distinct unnest(v_sectii)), 'Comanda magazinelor · ' || public.cmd_zi_text(p_zi), text_sectii, '#/comenzi?zi=' || p_zi || '&v=foaie');
    sch := 'comanda magazinelor pentru ' || to_char(p_zi, 'DD.MM') || ' a plecat automat, ' || case when tot_dif = 0 then 'fără schimbări' when tot_dif = 1 then 'cu o schimbare' else 'cu ' || tot_dif || ' schimbări' end;
    perform public.act(coalesce(z.aprobat_de, st.schimbat_de), null, 'comanda', sch, '#/comenzi?zi=' || p_zi);
    perform public.cmag_scrie(upper(left(sch, 1)) || substr(sch, 2), text_sectii, null);
  end if;
  return n;
end $function$;
revoke all on function public.cmag_trimite(p_zi date) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_ultima_zi(p_space text)
 RETURNS date
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select d::date from generate_series(public.cmag_azi() - 1, public.cmag_azi() - 14, interval '-1 day') d, public.cmag_program(p_space, d::date) p where p.deschis order by d desc limit 1
$function$;
revoke all on function public.cmag_ultima_zi(p_space text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_vizibil(p_zi date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce((select mod = 'pornit' and p_zi >= prima_zi from public.cmag_setari where id = 1), false)
$function$;
revoke all on function public.cmag_vizibil(p_zi date) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cmag_zi_urmatoare()
 RETURNS date
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce((select d::date from generate_series(public.cmag_azi() + 1, public.cmag_azi() + 14, interval '1 day') d
    where exists (select 1 from public.spaces s, public.cmag_program(s.id, d::date) p where s.type = 'magazin' and p.deschis) order by d limit 1), public.cmag_azi() + 1)
$function$;
revoke all on function public.cmag_zi_urmatoare() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.comanda_agent()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare st public.cmag_setari; v_zi date := public.cmag_zi_urmatoare(); z public.cmag_zile; azi date := public.cmag_azi();
begin
  if not public.cmag_e('agent') then raise exception 'Nu ai acces.' using errcode = '42501'; end if;
  perform public.cmag_pregateste(v_zi);
  select * into st from public.cmag_setari where id = 1; select * into z from public.cmag_zile where zi = v_zi;
  return jsonb_build_object('zi', v_zi, 'se_da', v_zi - 1, 'ora_limita', (select to_char(ora_limita, 'HH24:MI') from public.cmd_setari where id = 1), 'mod', st.mod, 'prima_zi', st.prima_zi, 'pornit', st.agent_pornit or st.mod = 'umbra',
    'calculat', z.calculat_la is not null, 'trimis_la', z.trimis_la, 'aprobare', case when z.aprobat_la is not null then jsonb_build_object('de', public.cmag_nume(z.aprobat_de), 'la', z.aprobat_la) end,
    'lipsuri', to_jsonb(public.cmag_lipsuri(false)), 'blocaje', to_jsonb(public.cmag_lipsuri(true)),
    'limite', jsonb_build_object('procent', st.procent, 'bucati', st.bucati, 'plina_minute', st.plina_minute, 'saptamani', st.saptamani,
      'vitrina', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'nume', public.nume_loc(s.id), 'bucati', (st.vitrina_plina->>s.id)::numeric) order by s.position) from public.spaces s where s.type = 'magazin'), '[]'),
      'la_inchidere', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'produs', p.nume, 'bucati', m.bucati) order by p.position, p.id) from public.cmd_produse p left join public.cmag_minim m on m.produs_id = p.id where exists (select 1 from public.cmag_fixa f where f.produs_id = p.id)), '[]')),
    'magazine', coalesce((select jsonb_agg(jsonb_build_object('space_id', c.space_id, 'nume', public.nume_loc(c.space_id), 'inchide', (select to_char(g.inchide, 'HH24:MI') from public.cmag_program(c.space_id, v_zi) g),
        'oprita', case when c.oprita_la is not null then jsonb_build_object('de', public.cmag_nume(c.oprita_de), 'motiv', c.oprita_motiv) end,
        'linii', coalesce((select jsonb_agg(jsonb_build_object('id', l.id, 'produs', l.produs_nume, 'unitate', l.unitate, 'fix', l.fix, 'propus', l.propus, 'motiv', l.motiv, 'pastrat', l.pastrat, 'trimis', case when z.trimis_la is not null then public.cmag_comandat(l) end,
          'schimbat', case when l.schimbat is not null then jsonb_build_object('cantitate', l.schimbat, 'de', public.cmag_nume(l.schimbat_de), 'motiv', l.schimbat_motiv) end) order by l.position, l.id) from public.cmag_linii l where l.zi = v_zi and l.space_id = c.space_id), '[]')) order by s.position)
      from public.cmag_comenzi c join public.spaces s on s.id = c.space_id where c.zi = v_zi), '[]'),
    'mers', coalesce((select jsonb_agg(jsonb_build_object('space_id', s.id, 'nume', public.nume_loc(s.id), 'linii', coalesce((select jsonb_agg(jsonb_build_object('produs', q.produs_nume, 'intrat', q.i, 'vandut', q.v, 'ramas', q.r) order by q.p, q.produs_nume)
        from (select l.produs_nume, min(l.position) p, sum(l.primit) i, sum(l.vandut) v, sum(l.ramas) r from public.cmag_linii l where l.space_id = s.id and l.zi between azi - 7 and azi - 1 and l.primit is not null and l.vandut is not null and l.ramas is not null group by 1) q), '[]')) order by s.position)
      from public.spaces s where s.type = 'magazin'), '[]'),
    'istoric', coalesce((select jsonb_agg(jsonb_build_object('la', h.la, 'cine', coalesce(public.cmag_nume(h.user_id), 'Automat'), 'ce', h.ce, 'motiv', h.motiv) order by h.la desc, h.id desc) from (select * from public.cmag_istoric order by la desc, id desc limit 40) h), '[]'));
end $function$;
revoke all on function public.comanda_agent() from public, anon, authenticated, service_role;
grant execute on function public.comanda_agent() to authenticated;

CREATE OR REPLACE FUNCTION public.comanda_agent_limite(p_limite jsonb, p_motiv text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v public.cmag_setari; n public.cmag_setari; ce text[] := '{}'; r record; g constant text := 'nestabilit';
begin
  perform public.cmag_cere_agent(p_motiv);
  select * into v from public.cmag_setari where id = 1 for update; n := v;
  n.procent := coalesce((p_limite->>'procent')::numeric, v.procent); n.bucati := coalesce((p_limite->>'bucati')::numeric, v.bucati); n.plina_minute := coalesce((p_limite->>'plina_minute')::int, v.plina_minute);
  if p_limite ? 'saptamani' then n.saptamani := (p_limite->>'saptamani')::int; end if;
  if n.procent not between 0 and 100 or n.bucati < 0 or n.plina_minute not between 0 and 600 or n.saptamani not between 1 and 12 then raise exception 'O limită nu e în intervalul permis: procent 0–100, minute 0–600, săptămâni 1–12.'; end if;
  if n.procent <> v.procent then ce := array_append(ce, 'Cel mult: ' || public.cmag_nr(v.procent) || ' → ' || public.cmag_nr(n.procent) || '%'); end if;
  if n.bucati <> v.bucati then ce := array_append(ce, 'Cel mult: ' || public.cmag_nr(v.bucati) || ' → ' || public.cmag_nr(n.bucati) || ' buc'); end if;
  if n.plina_minute <> v.plina_minute then ce := array_append(ce, 'Vitrina plină până la: ' || v.plina_minute || ' → ' || n.plina_minute || ' min înainte de închidere'); end if;
  if n.saptamani is distinct from v.saptamani then ce := array_append(ce, 'Săptămâni comparate: ' || coalesce(v.saptamani::text, g) || ' → ' || coalesce(n.saptamani::text, g)); end if;
  for r in select x.id, x.bucati, (v.vitrina_plina->>x.id)::numeric as vechi from jsonb_to_recordset(coalesce(p_limite->'vitrina', '[]')) x(id text, bucati numeric) join public.spaces s on s.id = x.id and s.type = 'magazin' loop
    continue when r.bucati is not distinct from r.vechi; if r.bucati <= 0 then raise exception 'Vitrina plină are cel puțin o bucată.'; end if;
    n.vitrina_plina := case when r.bucati is null then n.vitrina_plina - r.id else n.vitrina_plina || jsonb_build_object(r.id, r.bucati) end;
    ce := array_append(ce, 'Vitrina plină, ' || public.nume_loc(r.id) || ': ' || coalesce(public.cmag_nr(r.vechi), g) || ' → ' || coalesce(public.cmag_nr(r.bucati), g)); end loop;
  update public.cmag_setari set procent = n.procent, bucati = n.bucati, plina_minute = n.plina_minute, saptamani = n.saptamani, vitrina_plina = n.vitrina_plina where id = 1;
  for r in select x.id, x.bucati, m.bucati as vechi, p.nume from jsonb_to_recordset(coalesce(p_limite->'la_inchidere', '[]')) x(id bigint, bucati numeric) join public.cmd_produse p on p.id = x.id left join public.cmag_minim m on m.produs_id = x.id loop
    continue when r.bucati is not distinct from r.vechi; if r.bucati < 0 then raise exception 'Scrie un număr.'; end if;
    if r.bucati is null then delete from public.cmag_minim where produs_id = r.id; else insert into public.cmag_minim values (r.id, r.bucati) on conflict (produs_id) do update set bucati = excluded.bucati; end if;
    ce := array_append(ce, 'La închidere, ' || r.nume || ': ' || coalesce(public.cmag_nr(r.vechi), g) || ' → ' || coalesce(public.cmag_nr(r.bucati), g)); end loop;
  if cardinality(ce) = 0 then return; end if;
  perform public.cmag_scrie(array_to_string(ce, ', '), btrim(p_motiv));
  if v.mod = 'pornit' then perform public.act(auth.uid(), null, 'comanda', left('a schimbat limitele agentului: ' || array_to_string(ce, ', '), 400), '#/acum'); end if;
  perform public.cmag_reface();
end $function$;
revoke all on function public.comanda_agent_limite(p_limite jsonb, p_motiv text) from public, anon, authenticated, service_role;
grant execute on function public.comanda_agent_limite(p_limite jsonb, p_motiv text) to authenticated;

CREATE OR REPLACE FUNCTION public.comanda_agent_mod(p_mod text, p_motiv text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare vechi text; b text[];
begin
  perform public.cmag_cere_agent(p_motiv);
  if p_mod is null or p_mod not in ('oprit', 'umbra', 'pornit') then raise exception 'Mod necunoscut.'; end if;
  select mod into vechi from public.cmag_setari where id = 1 for update; if vechi = p_mod then return; end if;
  if p_mod = 'pornit' then b := public.cmag_lipsuri(true); if cardinality(b) > 0 then raise exception '%', array_to_string(b, ' '); end if; end if;
  if vechi = 'pornit' then
    perform public.cmag_anunta('aproba', 'Comanda magazinelor a fost oprită', btrim(p_motiv), '#/acum');
    perform public.cmag_anunta_magazin(k.space_id, 'comanda', 'Comanda automată s-a oprit', 'Comanda ta pentru ' || public.cmd_zi_text(max(k.zi)) || ' a plecat și rămâne. Pe următoarele pune-le de mână, din Comenzi.')
      from public.cmag_comenzi k join public.cmd_comenzi o on o.id = k.comanda_id and o.stare = 'trimisa' where k.zi >= public.cmag_azi() group by k.space_id;
  end if;
  update public.cmag_setari set mod = p_mod, schimbat_de = auth.uid(), schimbat_la = public.cmag_acum() where id = 1;
  if p_mod = 'pornit' then perform public.cmag_anunta('aproba', 'Comanda magazinelor a pornit', 'Prima zi: ' || public.cmd_zi_text((select prima_zi from public.cmag_setari where id = 1)) || '. Schimbările față de comanda fixă apar la tine.', '#/acum'); end if;
  if 'pornit' in (vechi, p_mod) then perform public.act(auth.uid(), null, 'comanda', case p_mod when 'pornit' then 'a pornit' else 'a oprit' end || ' comanda automată a magazinelor · ' || btrim(p_motiv), '#/acum'); end if;
  perform public.cmag_scrie(case p_mod when 'oprit' then 'A oprit tot: nu mai pleacă nicio comandă' when 'umbra' then 'A pornit proba: se calculează, nu se trimite' else 'A pornit comanda magazinelor' end, btrim(p_motiv));
end $function$;
revoke all on function public.comanda_agent_mod(p_mod text, p_motiv text) from public, anon, authenticated, service_role;
grant execute on function public.comanda_agent_mod(p_mod text, p_motiv text) to authenticated;

CREATE OR REPLACE FUNCTION public.comanda_agent_opreste(p_space text, p_opreste boolean, p_motiv text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_zi date := public.cmag_zi_urmatoare(); c public.cmag_comenzi; z public.cmag_zile; m text := btrim(p_motiv); v_sectii text[]; mana text := ''; opr boolean := coalesce(p_opreste, false); misca boolean := false;
begin
  perform public.cmag_cere_agent(p_motiv);
  perform public.cmag_pregateste(v_zi);
  select * into z from public.cmag_zile where zi = v_zi for update; select * into c from public.cmag_comenzi where zi = v_zi and space_id = p_space for update;
  if c.zi is null then raise exception 'Magazinul e închis în ziua aceea.'; end if;
  if (c.oprita_la is not null) = opr then return; end if;
  update public.cmag_comenzi set oprita_de = case when opr then auth.uid() end, oprita_la = case when opr then public.cmag_acum() end, oprita_motiv = case when opr then left(m, 200) else '' end where zi = v_zi and space_id = p_space;
  if z.aprobat_la is null and z.trimis_la is null then update public.cmag_zile set versiune = versiune + 1 where zi = v_zi; end if;
  if z.trimis_la is not null then
    if c.comanda_id is not null then
      update public.cmd_comenzi set stare = case when opr then 'anulata' else 'trimisa' end, motiv = case when opr then m else '' end, updated_at = now() where id = c.comanda_id and stare = case when opr then 'trimisa' else 'anulata' end;
      misca := found;                                                                   -- anulată deja din Comenzi: secția știe
      if not opr then update public.cmd_linii set stare = 'noua', modificata = true, raspuns = '', raspuns_de = null, raspuns_la = null where comanda_id = c.comanda_id; end if;
    elsif not opr then                                                                  -- oprită înainte de plecare, pornită după: pleacă acum
      update public.cmag_linii l set trimis = public.cmag_de_trimis(l) where l.zi = v_zi and l.space_id = p_space;
      if exists (select 1 from public.cmag_linii where zi = v_zi and space_id = p_space and trimis > 0) then
        insert into public.cmd_comenzi (fel, space_id, zi, nota, created_by) values ('magazin', p_space, v_zi, 'Comanda fixă, pornită la loc', null) returning id into c.comanda_id;
        insert into public.cmd_linii (comanda_id, produs_id, produs_nume, sectie, cantitate, unitate, modificata) select c.comanda_id, produs_id, produs_nume, sectie, trimis, unitate, true from public.cmag_linii where zi = v_zi and space_id = p_space and trimis > 0 order by position, id;
        update public.cmag_comenzi set comanda_id = c.comanda_id where zi = v_zi and space_id = p_space; misca := true;
      end if;
    end if;
    update public.cmag_linii l set trimis = case when opr then 0 else coalesce((select sum(x.cantitate) from public.cmd_linii x where x.comanda_id = c.comanda_id and public.cmag_acelasi(x.produs_id, x.produs_nume, l.produs_id, l.produs_nume)), 0) end where l.zi = v_zi and l.space_id = p_space;
    if misca then select array_agg(distinct sectie) into v_sectii from public.cmd_linii where comanda_id = c.comanda_id; end if;
    if v_sectii is not null then perform public.cmd_anunta_sectii(v_sectii, case when opr then 'Comandă anulată · ' else 'Comandă pornită la loc · ' end || public.cmd_zi_text(v_zi), public.nume_loc(p_space) || ': ' || m, '#/comenzi?zi=' || v_zi || '&v=foaie'); end if;
  end if;
  if opr and exists (select 1 from public.cmd_comenzi where zi = v_zi and space_id = p_space and fel = 'magazin' and stare = 'trimisa') then mana := '; ce s-a comandat de mână rămâne'; end if;
  if public.cmag_vizibil(v_zi) then
    perform public.cmag_anunta_magazin(p_space, 'comanda', 'Comanda ta pentru ' || public.cmd_zi_text(v_zi) || case when opr then ' e oprită' else ' e pornită la loc' end, m || mana);
    perform public.act(auth.uid(), p_space, 'comanda', case when opr then 'a oprit' else 'a pornit la loc' end || ' comanda pentru ' || to_char(v_zi, 'DD.MM') || ' · ' || m || mana, '#/comenzi?zi=' || v_zi);
  end if;
  perform public.cmag_scrie(public.nume_loc(p_space) || ': comanda ' || case when opr then 'oprită' else 'pornită la loc' end || mana, m);
end $function$;
revoke all on function public.comanda_agent_opreste(p_space text, p_opreste boolean, p_motiv text) from public, anon, authenticated, service_role;
grant execute on function public.comanda_agent_opreste(p_space text, p_opreste boolean, p_motiv text) to authenticated;

CREATE OR REPLACE FUNCTION public.comanda_agent_porneste(p_pornit boolean, p_motiv text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.cmag_cere_agent(p_motiv);
  update public.cmag_setari set agent_pornit = coalesce(p_pornit, false) where id = 1 and agent_pornit is distinct from coalesce(p_pornit, false); if not found then return; end if;
  perform public.cmag_anunta('aproba', case when p_pornit then 'Agentul propune schimbări' else 'Agentul comenzilor e oprit' end, case when p_pornit then btrim(p_motiv) else 'Magazinele primesc comanda fixă. ' || btrim(p_motiv) end, '#/acum');
  if (select mod from public.cmag_setari where id = 1) = 'pornit' then perform public.act(auth.uid(), null, 'comanda', case when p_pornit then 'a pornit' else 'a oprit' end || ' agentul comenzilor · ' || btrim(p_motiv), '#/acum'); end if;
  perform public.cmag_scrie(case when p_pornit then 'A pornit agentul' else 'A oprit agentul' end, btrim(p_motiv));
  if p_pornit then perform public.cmag_reface(); end if;
end $function$;
revoke all on function public.comanda_agent_porneste(p_pornit boolean, p_motiv text) from public, anon, authenticated, service_role;
grant execute on function public.comanda_agent_porneste(p_pornit boolean, p_motiv text) to authenticated;

CREATE OR REPLACE FUNCTION public.comanda_agent_schimba(p_space text, p_produs bigint, p_cantitate numeric, p_motiv text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare l public.cmag_linii; z public.cmag_zile; c public.cmag_comenzi; ex public.cmd_linii; m text := btrim(p_motiv); vechi numeric; mana numeric; v numeric; sch text;
begin
  perform public.cmag_cere_agent(p_motiv);
  if p_cantitate is null or p_cantitate < 0 or p_cantitate > 9999 then raise exception 'Scrie un număr.'; end if;
  select * into l from public.cmag_linii where id = p_produs and space_id = p_space;
  if l.id is null or l.zi <= public.cmag_azi() then raise exception 'Comanda nu mai poate fi schimbată.'; end if;
  select * into z from public.cmag_zile where zi = l.zi for update; select * into c from public.cmag_comenzi where zi = l.zi and space_id = p_space for update; select * into l from public.cmag_linii where id = p_produs for update;
  if c.oprita_la is not null then raise exception 'Comanda magazinului e oprită.'; end if;
  if exists (select 1 from public.cmd_comenzi where id = c.comanda_id and stare = 'anulata') then raise exception 'Comanda magazinului a fost anulată. Pune una nouă din Comenzi.'; end if;
  select x.* into ex from public.cmd_linii x where x.comanda_id = c.comanda_id and public.cmag_acelasi(x.produs_id, x.produs_nume, l.produs_id, l.produs_nume) order by x.id limit 1;   -- linia din comanda automată
  vechi := public.cmag_comandat(l); mana := vechi - case when ex.stare <> 'refuzata' then ex.cantitate else 0 end;
  if p_cantitate < mana then raise exception 'Magazinul a comandat de mână % %. Mai puțin se pune numai din Comenzi, în comanda lui.', public.cmag_nr(mana), l.unitate; end if;
  if z.trimis_la is null then vechi := vechi + public.cmag_de_trimis(l); elsif vechi = p_cantitate then return; end if;
  update public.cmag_linii set schimbat = p_cantitate, schimbat_de = auth.uid(), schimbat_la = public.cmag_acum(), schimbat_motiv = left(m, 200) where id = l.id;
  sch := l.produs_nume || ': ' || public.cmag_nr(vechi) || ' → ' || public.cmag_nr(p_cantitate);
  if z.trimis_la is null then
    if z.aprobat_la is null then update public.cmag_zile set versiune = versiune + 1 where zi = l.zi; end if;       -- cardul aprobării s-a schimbat
  else                                                                                  -- a plecat: se schimbă linia din comandă, iar secția confirmă din nou
    v := p_cantitate - mana;
    if c.comanda_id is null then                                                        -- magazinul are numai comandă de mână: restul pleacă separat
      insert into public.cmd_comenzi (fel, space_id, zi, nota, created_by) values ('magazin', p_space, l.zi, 'Adăugat de administrator, după plecare', null) returning id into c.comanda_id;
      update public.cmag_comenzi set comanda_id = c.comanda_id where zi = l.zi and space_id = p_space;
    end if;
    if v = 0 then delete from public.cmd_linii where id = ex.id;
    elsif ex.id is null then insert into public.cmd_linii (comanda_id, produs_id, produs_nume, sectie, cantitate, unitate, modificata, tarzie) values (c.comanda_id, l.produs_id, l.produs_nume, l.sectie, v, l.unitate, true, true);
    else update public.cmd_linii set cantitate = v, stare = 'noua', modificata = true, tarzie = true, raspuns = '', raspuns_de = null, raspuns_la = null where id = ex.id; end if;
    update public.cmag_linii set trimis = v where id = l.id;
    perform public.cmd_anunta_sectii(array[l.sectie], 'Comandă schimbată · ' || public.cmd_zi_text(l.zi), public.nume_loc(p_space) || ', ' || sch, '#/comenzi?zi=' || l.zi || '&v=foaie');
    perform public.cmag_anunta_magazin(p_space, 'comanda', 'Comanda ta pentru ' || public.cmd_zi_text(l.zi) || ' s-a schimbat', sch);
  end if;
  perform public.cmag_scrie(public.nume_loc(p_space) || ', ' || sch, m);
  if public.cmag_vizibil(l.zi) then perform public.act(auth.uid(), p_space, 'comanda', 'a schimbat comanda pentru ' || to_char(l.zi, 'DD.MM') || ', ' || sch, '#/comenzi?zi=' || l.zi); end if;
end $function$;
revoke all on function public.comanda_agent_schimba(p_space text, p_produs bigint, p_cantitate numeric, p_motiv text) from public, anon, authenticated, service_role;
grant execute on function public.comanda_agent_schimba(p_space text, p_produs bigint, p_cantitate numeric, p_motiv text) to authenticated;

CREATE OR REPLACE FUNCTION public.vitrina_anuleaza(p_space text, p_ce text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare azi date := public.cmag_azi(); c public.cmag_comenzi;
begin
  if p_ce is null or p_ce not in ('primit', 'ramas') or not public.cmag_poate(p_space, p_ce) then raise exception 'Nu poți da înapoi confirmarea aceasta.' using errcode = '42501'; end if;
  select * into c from public.cmag_comenzi where zi = azi and space_id = p_space for update;
  if (case p_ce when 'primit' then c.primit_de else c.ramas_de end) is distinct from auth.uid() then raise exception 'O poate da înapoi numai cine a confirmat.'; end if;
  if p_ce = 'primit' then update public.cmag_comenzi set primit_de = null, primit_la = null, primit_anuntat = false where zi = azi and space_id = p_space; update public.cmag_linii set primit = null where zi = azi and space_id = p_space;
  else update public.cmag_comenzi set ramas_de = null, ramas_la = null where zi = azi and space_id = p_space; update public.cmag_linii set ramas = null where zi = azi and space_id = p_space; end if;
  perform public.act(auth.uid(), p_space, case p_ce when 'primit' then 'livrare' else 'stoc' end, 'a dat înapoi confirmarea mărfii', '#/acum');
  perform public.cmag_scrie(public.nume_loc(p_space) || ': a dat înapoi „' || case p_ce when 'primit' then 'Ce ai primit' else 'Ce a rămas' end || '”');
end $function$;
revoke all on function public.vitrina_anuleaza(p_space text, p_ce text) from public, anon, authenticated, service_role;
grant execute on function public.vitrina_anuleaza(p_space text, p_ce text) to authenticated;

CREATE OR REPLACE FUNCTION public.vitrina_fixe(p_de date, p_pana date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('space_id', q.id, 'zi', q.zi, 'linii', q.linii) order by q.zi, q.position), '[]') from (
    select s.id, s.position, d.zi, jsonb_agg(jsonb_build_object('produs_id', f.produs_id, 'produs', f.produs_nume, 'cantitate', x.n, 'unitate', f.unitate, 'sectie', f.sectie) order by f.position, f.id) as linii
    from public.spaces s cross join lateral (select g::date as zi from generate_series(p_de, least(p_pana, p_de + 60), interval '1 day') g) d cross join lateral public.cmag_program(s.id, d.zi) p
    join public.cmag_fixa f on f.space_id = s.id and f.valabil_de_la = (select max(valabil_de_la) from public.cmag_fixa v where v.space_id = s.id and v.valabil_de_la <= d.zi)
    left join public.cmag_linii l on l.zi = d.zi and l.space_id = s.id and l.produs_nume = f.produs_nume
    left join public.cmag_comenzi c on c.zi = d.zi and c.space_id = s.id
    cross join lateral (select case when c.oprita_la is not null then 0 when l.id is not null then public.cmag_final(l) else f.cantitati[extract(isodow from d.zi)::int] end as n) x
    where s.type = 'magazin' and p.deschis and x.n > 0 group by 1, 2, 3) q
$function$;
revoke all on function public.vitrina_fixe(p_de date, p_pana date) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.vitrina_rol()
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text; azi date := public.cmag_azi();
begin
  if not public.is_member() then return null; end if;
  select rol into r from public.cmag_oameni where user_id = auth.uid();
  if r = 'agent' or (r = 'aproba' and public.cmag_vizibil(azi + 1)) then return r; end if;
  if r is null and public.cmag_vizibil(azi) and (exists (select 1 from public.my_roles() m where m in ('RL', 'V', 'BAR'))
      or exists (select 1 from public.shifts t join public.spaces s on s.id = t.space_id and s.type = 'magazin' where t.user_id = auth.uid() and t.day = azi and (t.opens or t.closes))) then return 'magazin'; end if;
  return null;
end $function$;
revoke all on function public.vitrina_rol() from public, anon, authenticated, service_role;
grant execute on function public.vitrina_rol() to authenticated;

CREATE OR REPLACE FUNCTION public.vitrina_salveaza(p_space text, p_ce text, p_linii jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare azi date := public.cmag_azi(); c public.cmag_comenzi; eu uuid := auth.uid(); asteptate int; t text; dif text;
begin
  if p_ce is null or p_ce not in ('primit', 'ramas') then raise exception 'Alege ce confirmi.'; end if;
  if not public.cmag_poate(p_space, p_ce) then raise exception 'Confirmă responsabilul magazinului sau cine % azi.', case p_ce when 'primit' then 'deschide' else 'închide' end using errcode = '42501'; end if;
  select * into c from public.cmag_comenzi where zi = azi and space_id = p_space for update;
  if c.zi is null or not exists (select 1 from public.cmag_zile where zi = azi and trimis_la is not null) then raise exception 'Azi nu este nicio comandă de confirmat.'; end if;
  if (case p_ce when 'primit' then c.primit_de when 'ramas' then c.ramas_de end) <> eu then raise exception 'A confirmat deja %.', public.cmag_nume(case p_ce when 'primit' then c.primit_de else c.ramas_de end); end if;
  if jsonb_typeof(p_linii) is distinct from 'array' then raise exception 'Lipsesc produsele.'; end if;
  if exists (select 1 from jsonb_to_recordset(p_linii) x(id bigint, cantitate numeric) where x.cantitate is null or x.cantitate < 0 or x.cantitate > 9999 or not exists (select 1 from public.cmag_linii l where l.id = x.id and l.zi = azi and l.space_id = p_space)) then
    raise exception 'Lista s-a schimbat. Deschide din nou „Acum”.'; end if;
  select count(*) into asteptate from public.cmag_linii l where l.zi = azi and l.space_id = p_space and (public.cmag_comandat(l) > 0 or l.primit > 0) and not exists (select 1 from jsonb_to_recordset(p_linii) x(id bigint) where x.id = l.id);
  if asteptate > 0 then raise exception 'Lista s-a schimbat. Deschide din nou „Acum”.'; end if;
  if p_ce = 'primit' then
    update public.cmag_linii l set primit = x.cantitate from jsonb_to_recordset(p_linii) x(id bigint, cantitate numeric) where l.id = x.id;
    update public.cmag_comenzi set primit_de = eu, primit_la = public.cmag_acum(), primit_anuntat = false where zi = azi and space_id = p_space;
    select string_agg(l.produs_nume || ': ' || public.cmag_nr(l.primit) || ' din ' || public.cmag_nr(q.c), ', ' order by l.position, l.id) filter (where l.primit <> q.c) into dif
      from public.cmag_linii l cross join lateral (select public.cmag_comandat(l) c) q where l.zi = azi and l.space_id = p_space;
  else
    update public.cmag_linii l set ramas = x.cantitate from jsonb_to_recordset(p_linii) x(id bigint, cantitate numeric) where l.id = x.id;
    update public.cmag_comenzi set ramas_de = eu, ramas_la = public.cmag_acum() where zi = azi and space_id = p_space;
  end if;
  -- pe unități: bucățile nu se adună cu kilogramele
  select case p_ce when 'primit' then 'primit ' else 'rămas ' end || string_agg(public.cmag_nr(q.a) || ' din ' || public.cmag_nr(q.b) || ' ' || q.unitate, ', ' order by q.unitate) into t
    from (select l.unitate, sum(case p_ce when 'primit' then l.primit else l.ramas end) a, sum(case when p_ce = 'ramas' and l.primit is not null then l.primit else public.cmag_comandat(l) end) b from public.cmag_linii l where l.zi = azi and l.space_id = p_space group by 1) q;
  perform public.act(eu, p_space, case p_ce when 'primit' then 'livrare' else 'stoc' end, 'a confirmat marfa: ' || t || coalesce(' · ' || dif, ''), '#/acum');
  perform public.cmag_scrie(public.nume_loc(p_space) || ': ' || t, coalesce(dif, ''));
end $function$;
revoke all on function public.vitrina_salveaza(p_space text, p_ce text, p_linii jsonb) from public, anon, authenticated, service_role;
grant execute on function public.vitrina_salveaza(p_space text, p_ce text, p_linii jsonb) to authenticated;

CREATE OR REPLACE FUNCTION public.vitrina_zi(p_space text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare azi date := public.cmag_azi(); pr record; c public.cmag_comenzi;
begin
  if not public.cmag_poate(p_space, null) or not exists (select 1 from public.cmag_zile where zi = azi and trimis_la is not null) then return null; end if;
  select * into pr from public.cmag_program(p_space, azi); if not pr.deschis then return null; end if;
  select * into c from public.cmag_comenzi where zi = azi and space_id = p_space; if c.zi is null then return null; end if;
  return jsonb_build_object('primit_gata', c.primit_la is not null, 'ramas_gata', c.ramas_la is not null, 'inchide', to_char(pr.inchide, 'HH24:MI'),
    'responsabili', coalesce((select jsonb_agg(r) from public.cmag_responsabili(p_space) r), '[]'),
    'linii', coalesce((select jsonb_agg(jsonb_build_object('id', l.id, 'produs', l.produs_nume, 'unitate', l.unitate, 'comandat', q.c, 'cantitate', coalesce(l.primit, q.c), 'ramas', l.ramas) order by l.position, l.id)
      from public.cmag_linii l cross join lateral (select public.cmag_comandat(l) c) q where l.zi = azi and l.space_id = p_space and (q.c > 0 or l.primit > 0)), '[]'));
end $function$;
revoke all on function public.vitrina_zi(p_space text) from public, anon, authenticated, service_role;
grant execute on function public.vitrina_zi(p_space text) to authenticated;

reset search_path;
reset check_function_bodies;
