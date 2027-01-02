-- Vânzările automate din Gesto
-- Reconstituită din structura bazei live (citire, 29 decembrie 2026). Conține doar structură, fără date.
-- ATENȚIE: pe baza live aceste obiecte există deja. Fișierul se rulează numai pe o bază nouă, după 0056.
do $garda$ begin
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    if exists (select 1 from supabase_migrations.schema_migrations where version = '20261224010304') then
      raise exception 'Structura din 0066_vanzari_gesto există deja în această bază. Nu se rulează aici.';
    end if;
  end if;
end $garda$;
set check_function_bodies = off;
set search_path = public, extensions;

CREATE OR REPLACE FUNCTION horeca.gv_anunta(p_org uuid, p_acum timestamp with time zone DEFAULT now())
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare acum jsonb; pr record;
begin
  select coalesce(jsonb_agg(to_jsonb(x)), '[]') into acum from horeca.gv_probleme(p_org, p_acum) x;
  update horeca.vanzari_auto_probleme p set inchisa_la = p_acum where p.organization_id = p_org and p.inchisa_la is null and not exists (select 1 from jsonb_to_recordset(acum) a(cheie text, titlu text, text text, amanat boolean, zi date, dupa date) where a.cheie = p.cheie)
    and not exists (select 1 from jsonb_to_recordset(acum) a(cheie text, titlu text, text text, amanat boolean, zi date, dupa date) where a.cheie = 'legatura' and p.cheie not in ('legatura', 'conectare'));      -- cu legătura căzută nu se știe dacă restul s-a rezolvat
  insert into horeca.vanzari_auto_probleme as p (organization_id, cheie, titlu, text, deschisa_la, zi) select p_org, a.cheie, a.titlu, a.text, p_acum, a.zi from jsonb_to_recordset(acum) a(cheie text, titlu text, text text, amanat boolean, zi date, dupa date) where not a.amanat
  on conflict (organization_id, cheie) where inchisa_la is null do update set titlu = excluded.titlu, text = excluded.text, zi = excluded.zi,
    -- s-a vândut după ziua anunțată, apoi s-a oprit din nou: este altă oprire, deci alt anunț
    anuntata_la = case when (select a.dupa from jsonb_to_recordset(acum) a(cheie text, dupa date) where a.cheie = p.cheie) > p.zi_anuntata then null else p.anuntata_la end;
  -- Vânzările care nu intră nu sunt printre cele trei urgențe: merg în rezumatul de la 18:00.
  for pr in select p.id, p.text, p.zi from horeca.vanzari_auto_probleme p where p.organization_id = p_org and p.inchisa_la is null and p.anuntata_la is null
      and not exists (select 1 from jsonb_to_recordset(acum) a(cheie text, amanat boolean) where a.cheie = p.cheie and a.amanat) order by p.id loop
    perform horeca.semnal(p_org, 'warning', 'Gesto', 'vanzari_gesto', pr.id || coalesce('|' || pr.zi, ''), pr.text, p_acum);
    update horeca.vanzari_auto_probleme set anuntata_la = p_acum, zi_anuntata = zi where organization_id = p_org and id = pr.id;
  end loop;
end $function$;
revoke all on function horeca.gv_anunta(p_org uuid, p_acum timestamp with time zone) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.gv_de_lucru(p_org uuid, p_acum timestamp with time zone DEFAULT now())
 RETURNS TABLE(locatie_id text, zi date)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select l.id, d.zi from horeca.gesto_legatura g join horeca.organizations o on o.id = g.organization_id and o.activa
  join horeca.locatii l on l.organization_id = g.organization_id and l.activa
  join horeca.surse_autoritare s on s.organization_id = l.organization_id and s.locatie_id = l.id and s.raport = 'vanzari_zi' and s.sursa = 'gesto'
  cross join lateral (select horeca.gv_zi_incheiata(p_org, l.id, p_acum) as z) z
  cross join lateral (select z.z - i as zi from generate_series(0, g.zile_istoric - 1) i) d
  -- ultima „ora de pornire” trecută
  cross join lateral (select ((z.z + 1) + greatest(l.ora_inchidere_zi, g.ora_pornire)) at time zone o.fus_orar as t) p
  left join horeca.vanzari_auto_zile j on j.organization_id = g.organization_id and j.locatie_id = l.id and j.zi = d.zi
  where g.organization_id = p_org and (j.incearca_dupa is null or j.incearca_dupa <= p_acum)
    and (j.zi is null or j.stare = 'eroare' or (j.verificat_la < p.t and (d.zi >= z.z - g.zile_corectii or j.stare in ('carantina', 'de_lamurit') or j.stare = 'fara_vanzare' and not horeca.gv_inchis(p_org, l.id, d.zi))))
  order by d.zi desc, l.id $function$;
revoke all on function horeca.gv_de_lucru(p_org uuid, p_acum timestamp with time zone) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.gv_in_bucati(p numeric, p_kg numeric, p_unitate text)
 RETURNS numeric
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select greatest(0, case when p_unitate = 'buc' then round(p / coalesce(p_kg, 1)) else round(p, 1) end)
$function$;
revoke all on function horeca.gv_in_bucati(p numeric, p_kg numeric, p_unitate text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.gv_inchide_deschideri(p_org uuid, p_care uuid[] DEFAULT NULL::uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  delete from vault.secrets s using horeca.gesto_deschideri d where s.id = d.seif_id and d.organization_id = p_org and (p_care is null or d.nr = any (p_care));
  delete from horeca.gesto_deschideri d where d.organization_id = p_org and (p_care is null or d.nr = any (p_care));
end $function$;
revoke all on function horeca.gv_inchide_deschideri(p_org uuid, p_care uuid[]) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.gv_inchis(p_org uuid, p_loc text, p_zi date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case e.stare when 'inchis' then true when 'deschis' then false else extract(isodow from p_zi)::int = any (coalesce(l.zile_inchise::int[], '{}'))
    or exists (select 1 from public.space_hours h where h.space_id = l.portal_space_id) and not exists (select 1 from public.space_hours h where h.space_id = l.portal_space_id and h.weekday = extract(isodow from p_zi)) end
  from horeca.locatii l left join lateral (select z.stare from horeca.zile_program z where z.organization_id = p_org and z.zi = p_zi and (z.locatie_id is null or z.locatie_id = p_loc) order by z.locatie_id nulls last limit 1) e on true
  where l.organization_id = p_org and l.id = p_loc $function$;
revoke all on function horeca.gv_inchis(p_org uuid, p_loc text, p_zi date) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.gv_linii(p_org uuid, p_zi date, p jsonb)
 RETURNS TABLE(nr integer, cod text, nume text, departament text, cant numeric, fara numeric, cu numeric, cota numeric, cota_din text, cost numeric, cost_stare text, avans text, tip text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with cote as (select distinct c.procent from horeca.cote_tva c where c.organization_id = p_org and c.valabil_de_la <= p_zi and (c.valabil_pana_la is null or p_zi <= c.valabil_pana_la)),
  pr as (select row_number() over (order by x.cod, x.nume, x.cu, x.cant)::int nr, trim(x.cod) cod, trim(x.nume) nume, x.departament, x.cant, round(x.fara, 2) fara, round(x.cu, 2) cu,
      count(*) over (partition by x.cod) pe_cod, count(*) over (partition by x.cod, x.nume) pe_nume from jsonb_to_recordset(p->'produse') x(cod text, nume text, departament text, cant numeric, fara numeric, cu numeric)),
  mj as (select trim(x.cod) cod, trim(x.nume) nume, x.cost, x.fara_cost, x.linii from jsonb_to_recordset(p->'marja') x(cod text, nume text, cost numeric, fara_cost numeric, linii numeric))
  select pr.nr, pr.cod, pr.nume, pr.departament, pr.cant, pr.fara, pr.cu,
    -- 1) singura cotă care se potrivește cu cele două sume; 2) cota aceluiași produs dintr-o zi în care e sigură; 3) sub 1 leu, cea mai apropiată. TVA-ul în lei este mereu cel din Gesto.
    case when cardinality(k.k) = 1 then k.k[1] when k.k is null then case when t.alt is not null and pr.cu = pr.fara then 0 end else coalesce(i.cota, case when abs(pr.cu) < 1 then k.k[1] end) end,
    case when cardinality(k.k) = 1 then 'valori' when k.k is null then case when t.alt is not null and pr.cu = pr.fara then 'valori' else 'nedeterminata' end when i.cota is not null then 'istoric' when abs(pr.cu) < 1 then 'apropiata' else 'nedeterminata' end,
    -- costul din Gesto, numai pentru raportul importului: nu ajunge în vanzari până când rețetele nu sunt corectate (reguli/agenti-date.md)
    case when m.linii > 0 and m.fara_cost < m.linii and pr.pe_nume = 1 then round(m.cost, 4) end,
    case when m.linii is null or pr.pe_nume > 1 then 'fara_rand' when m.fara_cost >= m.linii then 'lipsa' when m.fara_cost > 0 then 'partial' else 'complet' end,
    -- banii de avans și scăderea lor: codul decide, numele trebuie să se potrivească (vezi AVANS din date-pos/normalizator.py)
    t.avans, coalesce(t.alt, case when pr.cu < 0 or pr.cant < 0 then 'retur' else 'vanzare' end)
  from pr
  -- bacșișul și garanția SGR nu sunt marfă; „Apă 0,5 L SGR” este marfă
  cross join lateral (select translate(lower(pr.nume), 'ăâîșşțţ', 'aaisstt') n) n
  cross join lateral (select case when pr.cod in ('1000', '1001') and n.n ~ '^avans\M' then 'avans' when pr.cod in ('1003', '1004') and n.n ~ '^storno\M' then 'storno' end avans,
    case when n.n ~ '^(bacsis|tips)\M' then 'bacsis' when n.n ~ '^(garantie|sgr|(ambalaj|taxa|depozit) sgr)\M' then 'garantie_sgr' end alt) t
  cross join lateral (select array_agg(c.procent order by abs(pr.fara * (1 + c.procent / 100) - pr.cu), c.procent) k from cote c where abs(round(pr.fara * (1 + c.procent / 100), 2) - pr.cu) <= 0.02) k
  left join lateral (select v.cota_tva cota from horeca.vanzari v where cardinality(k.k) > 1 and v.organization_id = p_org and v.sursa = 'gesto' and v.cod_sursa = pr.cod and abs(v.valoare_cu_tva) >= 1 and v.cota_tva = any (k.k)
    order by abs(v.data_business - p_zi), v.data_business limit 1) i on true
  cross join lateral (select sum(mj.cost) cost, sum(mj.fara_cost) fara_cost, sum(mj.linii) linii from mj where mj.cod = pr.cod and (pr.pe_cod = 1 or mj.nume = pr.nume)) m
  order by pr.nr $function$;
revoke all on function horeca.gv_linii(p_org uuid, p_zi date, p jsonb) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.gv_miscari_lipsa(p_org uuid)
 RETURNS TABLE(zi date, amprenta text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select q.zi, q.amprenta from (
    select v.zi, md5(string_agg(v.locatie_id || ':' || v.stare || ':' || coalesce(v.import_id::text, ''), '|' order by v.locatie_id)) as amprenta
    from horeca.vanzari_auto_zile v join horeca.locatii l on l.organization_id = v.organization_id and l.id = v.locatie_id and l.activa and l.portal_space_id is not null
    where v.organization_id = p_org and v.zi >= greatest(current_date - 36, (select min(f.valabil_de_la) - 1 from public.cmag_fixa f))
    group by v.zi
    having bool_and(v.stare in ('incarcata', 'fara_vanzare')) and bool_or(v.stare = 'incarcata')
      and count(*) = (select count(*) from horeca.surse_autoritare s join horeca.locatii k on k.organization_id = s.organization_id and k.id = s.locatie_id and k.activa and k.portal_space_id is not null
                      where s.organization_id = p_org and s.raport = 'vanzari_zi' and s.sursa = 'gesto')) q
  left join horeca.miscari_zile m on m.organization_id = p_org and m.zi = q.zi
  where exists (select 1 from horeca.produse_sursa p where p.organization_id = p_org and p.sursa = 'gesto')
    and (m.zi is null or m.amprenta <> q.amprenta or m.gata_la is null and m.incercari < 6 and (m.incearca_dupa is null or m.incearca_dupa <= now()))
  order by q.zi desc
$function$;
revoke all on function horeca.gv_miscari_lipsa(p_org uuid) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.gv_miscari_pentru_comanda(p_org uuid, p_zi date, p_loc text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with l as (select portal_space_id sp from horeca.locatii where organization_id = p_org and id = p_loc),
  s as (select plina_minute from public.cmag_setari where id = 1),
  pr as (select g.inchide - make_interval(mins => s.plina_minute) as plina from l, s, public.cmag_program(l.sp, p_zi) g),
  ieri as (select max(d::date) zi from l, generate_series(p_zi - 7, p_zi - 1, interval '1 day') d, public.cmag_program(l.sp, d::date) g where g.deschis),
  m as (select t.zi, k.produs_id, not l.sp = any (k.gata_in) as proaspat, t.ultima_iesire, u.unitate,
      horeca.gv_in_bucati(t.primit, k.kg_pe_bucata, u.unitate) primit, horeca.gv_in_bucati(t.vandut + case when l.sp = any (k.gata_in) then 0 else t.iesit - t.avize end, k.kg_pe_bucata, u.unitate) vandut,
      horeca.gv_in_bucati(t.avize, k.kg_pe_bucata, u.unitate) iesit,
      horeca.gv_in_bucati((select coalesce(sum((e->>1)::numeric), 0) from jsonb_array_elements(t.plecari) e where (e->>0)::time <= pr.plina), k.kg_pe_bucata, u.unitate) inainte
    from l cross join pr cross join ieri join horeca.miscari_zi t on t.organization_id = p_org and t.locatie_id = p_loc and t.zi in (p_zi, ieri.zi)
    join horeca.produse_sursa k on k.organization_id = p_org and k.sursa = 'gesto' and k.cod = t.cod join public.cmd_produse u on u.id = k.produs_id),
  -- ce a rămas ieri: numărat de om, dacă a numărat; altfel „rămas” socotit ieri, din care pâinea mai veche de o zi nu se mai pune. Niciodată din stocul scriptic.
  -- Ieri fără „rămas” socotit: numai din mișcările de ieri. S-a vândut mai mult decât a intrat = nu a rămas nimic; vândut fără nicio intrare = nu se știe.
  i as (select m.produs_id, case when n.numarat then n.ramas else coalesce(case when n.ramas is not null then least(n.ramas, coalesce(n.primit, m.primit)) end, case when m.proaspat and (m.primit > 0 or m.vandut + m.iesit = 0) then greatest(0, m.primit - m.vandut - m.iesit) end) end as n
    from m join ieri on m.zi = ieri.zi cross join l
    left join lateral (select k.ramas, k.primit, c.ramas_la is not null and k.ramas is not null as numarat from public.cmag_linii k join public.cmag_comenzi c on c.zi = k.zi and c.space_id = k.space_id where k.zi = m.zi and k.space_id = l.sp and k.produs_id = m.produs_id limit 1) n on true),
  -- Fără ziua de ieri citită nu se știe ce era deja în magazin, deci „rămas” rămâne lipsă.
  f as (select m.*, case when ieri.zi is null or p_zi - ieri.zi > 2 then 0 else i.n end as vechi from m cross join ieri left join i on i.produs_id = m.produs_id where m.zi = p_zi)
  select coalesce(jsonb_agg(jsonb_build_object('produs_id', f.produs_id, 'vandut', f.vandut, 'vandut_inainte', f.inainte, 'transferat', f.iesit, 'ultima_vanzare', f.ultima_iesire, 'din_ieri', f.vechi,
      'primit', case when f.proaspat then f.primit end,
      'ramas', case when f.proaspat and f.primit + f.vechi - f.vandut - f.iesit >= 0 then f.primit + f.vechi - f.vandut - f.iesit end) order by f.produs_id), '[]')
    -- Un produs fără rând: fișa nu dă cantitatea din vânzări. Pleacă gol, ca o cifră infirmată să nu rămână în comandă.
    || (select coalesce(jsonb_agg(jsonb_build_object('produs_id', k.produs_id) order by k.produs_id), '[]') from horeca.produse_sursa k where k.organization_id = p_org and k.sursa = 'gesto' and not exists (select 1 from f where f.produs_id = k.produs_id))
  from f
$function$;
revoke all on function horeca.gv_miscari_pentru_comanda(p_org uuid, p_zi date, p_loc text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.gv_probleme(p_org uuid, p_acum timestamp with time zone DEFAULT now())
 RETURNS TABLE(cheie text, titlu text, text text, amanat boolean, zi date, dupa date)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with g as (select x.*, o.fus_orar, x.stare = 'de_reconectat' as cazuta from horeca.gesto_legatura x join horeca.organizations o on o.id = x.organization_id where x.organization_id = p_org),
  m as (select l.id, l.nume, horeca.gv_zi_incheiata(p_org, l.id, p_acum) z from horeca.locatii l join horeca.surse_autoritare s on s.organization_id = l.organization_id and s.locatie_id = l.id and s.raport = 'vanzari_zi' and s.sursa = 'gesto' where l.organization_id = p_org and l.activa),
  j as (select v.*, m.nume, m.z from g join m on true join horeca.vanzari_auto_zile v on v.organization_id = p_org and v.locatie_id = m.id and v.zi > m.z - g.zile_istoric),
  a as (select exists (select 1 from g join m on true cross join lateral generate_series(2, g.zile_istoric - 1) i where not exists (select 1 from j where j.locatie_id = m.id and j.zi = m.z - i))
      or (p_acum at time zone (select fus_orar from g))::time < '12:00' and exists (select 1 from horeca.gv_de_lucru(p_org, p_acum) d join j on j.locatie_id = d.locatie_id and j.zi = d.zi and j.stare in ('carantina', 'de_lamurit')) as citeste),
  -- zile oprite sau de lămurit și după a doua citire: una pe magazin și cauză, oricâte zile
  opr as (select j.locatie_id, j.nume, j.stare, j.cauza, array_agg(j.zi) zile, (array_agg(split_part(j.motiv, '. Rămâne în uz', 1) order by j.zi desc))[1] motiv, max(j.zi) zi,
      (select max(b.zi) from horeca.vanzari_auto_zile b where b.organization_id = p_org and b.locatie_id = j.locatie_id and b.stare = 'incarcata' and b.zi < max(j.zi)) dupa from j where j.stare in ('carantina', 'de_lamurit') and j.citiri >= 2 group by 1, 2, 3, 4),
  bune as (select m.id, m.nume, m.z, max(j.zi) filter (where j.stare in ('incarcata', 'fara_vanzare')) ultima, coalesce(bool_or(j.zi = m.z - 1 and j.stare in ('carantina', 'de_lamurit') and (j.citiri >= 2 or j.verificat_la > p_acum - interval '26 hours')), false) explicata
    from m left join j on j.locatie_id = m.id group by 1, 2, 3)
  select 'legatura', 'Vânzările din Gesto s-au oprit', 'Gesto nu mai dă acces la vânzări. Cere un link nou de conectare, deschide-l și intră în contul Gesto.', false, null::date, null::date from g where g.cazuta
  union all
  select 'conectare', 'Legarea de Gesto nu s-a terminat', 'Contul Gesto nu a putut fi verificat. Cere un link nou de conectare și deschide-l din nou.', false, null, null from g where g.nou_esuat is not null
  union all      -- nici ultima zi încheiată, nici cea dinainte nu sunt bune
  select 'magazin|' || b.id, 'Fără vânzări din Gesto: ' || b.nume, format('%s: vânzările nu mai intră%s. Verifică în Gesto dacă magazinul apare și are bonuri; dacă da, cere verificarea legăturii.', b.nume, coalesce(' din ' || to_char(b.ultima + 1, 'DD.MM'), '')), g.cazuta, null, null
    from g, bune b where coalesce(b.ultima, '-infinity') < b.z - 1 and g.legat_la < p_acum - interval '24 hours' and not b.explicata
  union all
  select 'oprita|' || o.locatie_id || '|' || o.cauza, 'Zi oprită la ' || o.nume, format('%s, %s: %s. %s', o.nume, horeca.gv_zile_text(o.zile), left(o.motiv, 180),
    case when o.cauza in ('diferenta', 'cota', 'semn') then 'Verifică în Gesto. Dacă cifra este bună, cere acceptarea ei.' else 'Cere verificarea zilei: așa cum este în Gesto nu se poate accepta.' end), g.cazuta or a.citeste, o.zi, o.dupa from g, a, opr o where o.stare = 'carantina'
  union all
  select 'lamurit|' || o.locatie_id || '|' || o.cauza, 'Zi fără vânzări la ' || o.nume, format('%s, %s: %s. %s', o.nume, horeca.gv_zile_text(o.zile), left(o.motiv, 180), case when o.cauza = 'gol' then 'Dacă a fost închis, cere trecerea zilei ca închisă; dacă a fost deschis, verifică în Gesto.' else 'Spune dacă este magazinul redenumit sau unul nou.' end), g.cazuta or a.citeste, o.zi, o.dupa from g, a, opr o where o.stare = 'de_lamurit' $function$;
revoke all on function horeca.gv_probleme(p_org uuid, p_acum timestamp with time zone) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.gv_pune(p jsonb, p_accept text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare o uuid := (p->>'organization_id')::uuid; loc text := p->>'locatie_id'; z date := (p->>'zi')::date; ru bigint := (p->>'rulare')::bigint;
  tcu numeric := round((p#>>'{total,cu}')::numeric, 2); tfara numeric := round((p#>>'{total,fara}')::numeric, 2); bon int := (p#>>'{total,bonuri}')::int;
  b bytea; amp text; l jsonb; er text[] := '{}'; cz text[] := '{}'; av text[] := '{}'; x record; bun horeca.importuri; opr bigint; i bigint; st text; rez text; goala boolean; are_linii boolean; st_zi text; mot text := ''; rap jsonb;
  j horeca.vanzari_auto_zile; azi date; dcu numeric; dfara numeric; dif text; dif_la date; straine text;
begin
  if not exists (select 1 from horeca.gesto_legatura g where g.organization_id = o and g.firma_gesto = (p->>'firma')::bigint) then raise exception 'altă firmă decât cea legată' using errcode = 'P0001'; end if;
  if not exists (select 1 from horeca.surse_autoritare s join horeca.locatii t on t.organization_id = s.organization_id and t.id = s.locatie_id and t.activa where s.organization_id = o and s.locatie_id = loc and s.raport = 'vanzari_zi' and s.sursa = 'gesto') then
    raise exception 'pentru % vânzările nu vin din Gesto', loc; end if;
  if z is null or z > horeca.gv_zi_incheiata(o, loc) then raise exception 'ziua % nu este încheiată', z; end if;
  if jsonb_typeof(p->'produse') is distinct from 'array' or jsonb_typeof(p->'marja') is distinct from 'array' then raise exception 'lipsesc produsele sau marja'; end if;
  perform pg_advisory_xact_lock(hashtext(loc || '|vanzari'));      -- aceeași încuietoare ca în date-pos/serviciu.py
  select * into j from horeca.vanzari_auto_zile v where v.organization_id = o and v.locatie_id = loc and v.zi = z;
  select (now() at time zone g.fus_orar)::date into azi from horeca.organizations g where g.id = o;

  -- Amprenta: numai cifrele venite din Gesto, în ordine fixă. Conținutul se păstrează, ca orice zi să poată fi refăcută.
  b := convert_to(jsonb_build_object('locatie', loc, 'zi', z, 'total', p->'total',
    'produse', (select coalesce(jsonb_agg(e order by e::text), '[]') from jsonb_array_elements(p->'produse') e), 'marja', (select coalesce(jsonb_agg(e order by e::text), '[]') from jsonb_array_elements(p->'marja') e))::text, 'UTF8');
  amp := encode(sha256(b), 'hex');
  select * into bun from horeca.importuri where organization_id = o and locatie_id = loc and raport in ('vanzari', 'vanzari_zi') and status like 'acceptat%' and de_la <= z and pana_la >= z order by id desc limit 1;
  select id into opr from horeca.importuri where organization_id = o and locatie_id = loc and raport = 'vanzari_zi' and semnatura = 'gesto-mcp' and status = 'carantina' and de_la = z and pana_la = z and sha256 = amp order by id desc limit 1;
  goala := jsonb_array_length(p->'produse') = 0 and coalesce(tcu, 0) = 0 and coalesce(tfara, 0) = 0;
  are_linii := exists (select 1 from horeca.vanzari v where v.organization_id = o and v.locatie_id = loc and v.data_business = z);

  if goala and not are_linii then
    -- Tăcerea Gesto nu este „fără vânzare”: numai calendarul poate spune că magazinul a fost închis.
    select string_agg(distinct e, ', ') into straine from jsonb_array_elements_text(case when tcu is null then coalesce(p->'necunoscute', '[]') else '[]' end) e;
    if straine is null and coalesce(bon, 0) = 0 and horeca.gv_inchis(o, loc, z) then
      rez := 'fara_vanzare'; st_zi := 'fara_vanzare'; mot := 'Închis în program; nici Gesto nu are vânzări'; i := bun.id;
      if i is null then      -- urma zilei închise: un import acceptat, fără linii, ca nimeni să nu o ia drept export lipsă
        insert into horeca.importuri (organization_id, nume_fisier, sha256, continut, locatie_id, sursa, raport, de_la, pana_la, total_control, semnatura, status, raport_validare, acceptat_la)
        values (o, format('%s__gesto__vanzari_zi__%s__%s__T0.json', loc, z, z), amp, b, loc, 'gesto', 'vanzari_zi', z, z, 0, 'gesto-mcp', 'acceptat',
          jsonb_build_object('status', 'acceptat', 'cod', 'INCHIS_IN_PROGRAM', 'erori', '[]'::jsonb, 'nr_erori', 0, 'avertizari', '[]'::jsonb, 'statistici', jsonb_build_object('acceptate', 0, 'total_calculat', '0')), now()) returning id into i;
      end if;
    else
      rez := 'de_lamurit'; st_zi := 'de_lamurit'; cz := array[case when straine is null then 'gol' else 'necunoscut' end];
      mot := case when straine is null and bon > 0 then format('Gesto are %s bonuri, dar niciun produs și niciun leu', bon) when straine is null then 'Gesto nu are nicio vânzare, dar programul nu spune că magazinul a fost închis' else format('Gesto nu are vânzări pentru magazinul acesta, dar are pentru un punct de lucru pe care nu îl știm: %s', left(straine, 120)) end;
      if bun.semnatura = 'gesto-mcp' then update horeca.importuri set status = 'inlocuit' where organization_id = o and id = bun.id; end if;      -- era „închis” și calendarul s-a schimbat
    end if;
  elsif bun.sha256 = amp and bun.de_la = z and bun.pana_la = z then rez := 'neschimbata'; st_zi := 'incarcata'; i := bun.id;
  else
    select coalesce(jsonb_agg(to_jsonb(q)), '[]') into l from horeca.gv_linii(o, z, p) q;
    if goala then er := er || format('Gesto nu mai arată nicio vânzare, dar ziua era încărcată (importul %s)', bun.id); cz := cz || 'disparuta'::text; end if;
    if tcu is null and not goala then er := er || 'Gesto are produse vândute, dar nu are totalul zilei'::text; cz := cz || 'fara_total'::text; end if;
    if bun.id is not null and (bun.de_la <> z or bun.pana_la <> z) then er := er || format('perioada se suprapune parțial cu importul %s (%s – %s)', bun.id, bun.de_la, bun.pana_la); cz := cz || 'suprapunere'::text; end if;
    for x in select * from jsonb_to_recordset(l) q(nr int, cod text, nume text, cant numeric, fara numeric, cu numeric, cota numeric, avans text, tip text) loop
      if coalesce(x.cod, '') = '' or coalesce(x.nume, '') = '' or x.cant is null or x.fara is null or x.cu is null then er := er || format('rândul %s: lipsește codul, numele, cantitatea sau valoarea', x.nr); cz := cz || 'incomplet'::text; continue; end if;
      continue when x.cant = 0 and x.fara = 0 and x.cu = 0;      -- vândut și returnat în aceeași zi
      -- Returul net are și cantitatea, și banii cu minus. Semne amestecate înseamnă un rând greșit.
      if x.avans is null and not (x.cant > 0 and x.cu >= 0 and x.fara >= 0 or x.cant < 0 and x.cu <= 0 and x.fara <= 0) then er := er || format('%s (%s): cantitatea %s nu se potrivește cu valoarea %s lei', x.nume, x.cod, x.cant, x.cu); cz := cz || 'semn'::text; end if;
      if x.cota is null then er := er || format('%s (%s): cota de TVA nu se poate stabili din %s fără TVA și %s cu TVA', x.nume, x.cod, x.fara, x.cu); cz := cz || 'cota'::text; end if;
      if x.avans is null and lower(x.nume) ~ '^(avans|storno)\M' then av := av || format('nume de avans sau storno cu cod necunoscut, socotit produs: %s (%s)', x.nume, x.cod); end if;
    end loop;
    select coalesce(sum(q.cu), 0) cu, coalesce(sum(q.fara), 0) fara, count(*) n, count(*) filter (where q.cota_din in ('istoric', 'apropiata')) cote, count(*) filter (where q.cota_din = 'apropiata' and q.cu <> 0) apropiate,
        count(*) filter (where q.cost_stare in ('lipsa', 'fara_rand')) fara_cost, count(*) filter (where q.cost_stare = 'partial') partial, sum(q.cost) filter (where q.cost_stare = 'complet') cost,
        sum(q.cu) filter (where q.avans is not null) avans, count(*) filter (where q.avans is not null) n_avans, sum(q.cu) filter (where q.tip = 'retur' and q.avans is null) retur,
        coalesce(sum(q.cu) filter (where q.tip in ('bacsis', 'garantie_sgr')), 0) alte_cu, coalesce(sum(q.fara) filter (where q.tip in ('bacsis', 'garantie_sgr')), 0) alte_fara
      into x from jsonb_to_recordset(l) q(cu numeric, fara numeric, cota_din text, cost numeric, cost_stare text, avans text, tip text);
    -- Controlul la ban, cu și fără TVA. Peste 0,50 lei ziua se oprește. Până la 5 lei intră totuși, cu avertizare, dacă aceeași diferență se vede și într-o altă zi.
    dcu := x.cu - tcu; dfara := x.fara - tfara;
    if greatest(abs(dcu), abs(dfara)) > 0.50 then
      dif := dcu || '|' || dfara; dif_la := case when j.dif = dif then coalesce(j.dif_la, azi) else azi end;
      if greatest(abs(dcu), abs(dfara)) <= 5 and dif_la < azi then av := av || format('produsele dau %s lei cu TVA, totalul zilei din Gesto este %s lei; aceeași diferență la două citiri, din %s și %s', x.cu, tcu, dif_la, azi);
      else
        if abs(dcu) > 0.50 then er := er || format('cu TVA: produsele dau %s lei, totalul zilei din Gesto este %s lei', x.cu, tcu); end if;
        if abs(dfara) > 0.50 then er := er || format('fără TVA: produsele dau %s lei, totalul zilei din Gesto este %s lei', x.fara, tfara); end if;
        cz := cz || 'diferenta'::text;
      end if;
    end if;
    if x.n_avans > 0 then av := av || format('avans și storno: %s lei cu TVA. Intră în totalul zilei, dar nu în produse, consum sau rețete', x.avans); end if;
    if x.apropiate > 0 then av := av || format('%s produse sub 1 leu cu cotă nesigură: s-a trecut cea mai apropiată, suma TVA este cea din Gesto', x.apropiate); end if;
    if p_accept is not null then
      if exists (select 1 from unnest(cz) c where c not in ('diferenta', 'cota', 'semn')) then raise exception 'ziua nu se poate accepta: %', array_to_string(er, '; '); end if;
      av := av || array(select 'acceptat de om: ' || e from unnest(er) e);
    end if;
    st := case when cardinality(er) > 0 and p_accept is null then 'carantina' when cardinality(av) > 0 then 'acceptat_cu_avertizari' else 'acceptat' end;
    rap := jsonb_build_object('status', st, 'cod', case when st = 'carantina' then 'CONTROL_GESTO' else 'OK' end, 'erori', case when st = 'carantina' then (select coalesce(jsonb_agg(jsonb_build_object('rand', null, 'motive', jsonb_build_array(e))), '[]') from unnest(er[1:200]) e) else '[]' end,
      'nr_erori', case when st = 'carantina' then cardinality(er) else 0 end, 'avertizari', to_jsonb(av),
      'statistici', jsonb_build_object('acceptate', x.n, 'total_calculat', x.cu::text, 'total_fara_tva', x.fara::text, 'bonuri_gesto', bon, 'cote_din_istoric_sau_apropiate', x.cote, 'avans_storno_cu_tva', x.avans::text, 'retur_cu_tva', x.retur::text, 'bacsis_garantie_cu_tva', x.alte_cu::text),
      -- suma liniilor rămâne cea a produselor; totalul Gesto stă aici, alături
      'diferenta', jsonb_build_object('cu_tva', dcu::text, 'fara_tva', dfara::text, 'total_gesto_cu_tva', tcu::text, 'total_gesto_fara_tva', tfara::text),
      'cost_gesto', jsonb_build_object('folosit', false, 'cost_pe_produsele_cu_cost_intreg', x.cost::text, 'produse_fara_cost', x.fara_cost, 'produse_cu_cost_partial', x.partial))
      || case when p_accept is not null then jsonb_build_object('acceptare', jsonb_build_object('motiv', p_accept, 'la', now(), 'cont', session_user, 'peste', to_jsonb(er))) else '{}' end;
    if st = 'carantina' and opr is not null then      -- aceeași zi, oprită din același motiv: nu se adună importuri
      i := opr; update horeca.importuri set raport_validare = rap where organization_id = o and id = i;
    else
      insert into horeca.importuri (organization_id, nume_fisier, sha256, continut, locatie_id, sursa, raport, de_la, pana_la, total_control, semnatura, status, raport_validare, acceptat_la)
      values (o, format('%s__gesto__vanzari_zi__%s__%s%s.json', loc, z, z, '__T' || tcu), amp, b, loc, 'gesto', 'vanzari_zi', z, z, tcu, 'gesto-mcp', st, rap, case when st <> 'carantina' then now() end) returning id into i;
    end if;
    st_zi := case when st = 'carantina' then 'carantina' else 'incarcata' end;
    rez := case when st = 'carantina' then 'oprita' else 'pusa' end;
    mot := case when st = 'carantina' then array_to_string(er, '; ') || case when bun.id is not null then format('. Rămâne în uz încărcarea dinainte (importul %s)', bun.id) else '' end when p_accept is not null then 'Acceptată de om: ' || p_accept else '' end;
    if st <> 'carantina' then
      -- Citirile se fac direct din vanzari, fără să se uite la statutul importului: liniile înlocuite trebuie scoase. Rămân în importuri.continut.
      if bun.id is not null then
        delete from horeca.vanzari where organization_id = o and import_id = bun.id; delete from horeca.totaluri_control where organization_id = o and import_id = bun.id;
        update horeca.importuri set status = 'inlocuit' where organization_id = o and id = bun.id;
      end if;
      -- Costul rămâne gol: rețetele din Gesto nu sunt încă bune. La o cotă acceptată de om, fără una din listă, se scrie cea efectivă, din sumele Gesto.
      insert into horeca.vanzari (organization_id, import_id, locatie_id, sursa, bon_id, linie_nr, data_ora, data_business, cod_sursa, denumire_sursa, categorie_sursa, cantitate, valoare_cu_tva, cota_tva, valoare_fara_tva, tva, tip_linie)
      select o, i, loc, 'gesto', 'AGREGAT', q.nr, z + time '12:00', z, q.cod, normalize(q.nume, nfc), nullif(q.departament, ''), case when q.avans is null then q.cant when q.cu < 0 then -abs(q.cant) else abs(q.cant) end,
        q.cu, coalesce(q.cota, round((q.cu - q.fara) / nullif(q.fara, 0) * 100, 2), 0), q.fara, q.cu - q.fara, q.tip
      from jsonb_to_recordset(l) q(nr int, cod text, nume text, departament text, cant numeric, fara numeric, cu numeric, cota numeric, avans text, tip text);
      -- Totalul de control intră în v_diferente_control numai dacă P&L-ul merge pe linii; altfel vederea ar compara vânzarea cu centralizatorul care lipsește.
      -- Bacșișul și garanția nu sunt venit, deci nici vederea nu le numără. Numărul de bonuri stă în raport_validare.
      insert into horeca.totaluri_control (organization_id, import_id, linie_nr, locatie_id, sursa, data, indicator, valoare)
      select o, i, v.nr, loc, 'gesto', z, v.ind, v.val from (values (1, 'vanzari_cu_tva', tcu - x.alte_cu), (2, 'vanzari_fara_tva', tfara - x.alte_fara)) v(nr, ind, val)
      where exists (select 1 from horeca.locatii t where t.organization_id = o and t.id = loc and t.baza_venituri = 'linii');
    end if;
  end if;
  -- o versiune oprită a aceleiași zile nu mai are rost după ce s-a lămurit
  update horeca.importuri set status = 'inlocuit' where organization_id = o and locatie_id = loc and raport = 'vanzari_zi' and semnatura = 'gesto-mcp' and status = 'carantina' and de_la = z and pana_la = z and id is distinct from i;
  insert into horeca.vanzari_auto_zile as v (organization_id, locatie_id, zi, stare, import_id, motiv, cauza, citiri, dif, dif_la) values (o, loc, z, st_zi, i, left(mot, 1000), coalesce(case when st_zi in ('carantina', 'de_lamurit') then cz[1] end, ''),
    -- citirile se numără pe zile diferite: a doua citire a unei zile oprite înseamnă a doua dimineață
    case when st_zi not in ('carantina', 'de_lamurit') then 0 when j.stare in ('carantina', 'de_lamurit') then j.citiri + (exists (select 1 from horeca.organizations g where g.id = o and (j.verificat_la at time zone g.fus_orar)::date < azi))::int else 1 end,
    case when st_zi = 'carantina' then dif end, case when st_zi = 'carantina' then dif_la end)
  on conflict (organization_id, locatie_id, zi) do update set stare = excluded.stare, import_id = excluded.import_id, motiv = excluded.motiv, cauza = excluded.cauza, citiri = excluded.citiri, dif = excluded.dif, dif_la = excluded.dif_la,
    incercari = 0, incearca_dupa = null, verificat_la = now();
  update horeca.vanzari_auto_rulari set zile_puse = zile_puse + (rez = 'pusa')::int, zile_neschimbate = zile_neschimbate + (rez = 'neschimbata')::int, zile_fara_vanzare = zile_fara_vanzare + (rez = 'fara_vanzare')::int, zile_oprite = zile_oprite + (rez in ('oprita', 'de_lamurit'))::int
    where organization_id = o and id = ru;
  return jsonb_build_object('rezultat', rez, 'import_id', i);
end $function$;
revoke all on function horeca.gv_pune(p jsonb, p_accept text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.gv_seif(p_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select decrypted_secret from vault.decrypted_secrets where id = p_id $function$;
revoke all on function horeca.gv_seif(p_id uuid) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.gv_seif_pune(p_id uuid, p_nume text, p_text text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare i uuid := (select s.id from vault.secrets s where s.id = p_id or s.name = p_nume order by s.id = p_id desc nulls last limit 1);
begin
  if i is null then return vault.create_secret(p_text, p_nume, 'legătura Gesto, vânzări automate'); end if;
  perform vault.update_secret(i, p_text); return i;
end $function$;
revoke all on function horeca.gv_seif_pune(p_id uuid, p_nume text, p_text text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.gv_sha(p text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$ select encode(sha256(convert_to(p, 'UTF8')), 'hex') $function$;
revoke all on function horeca.gv_sha(p text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION horeca.gv_zi_incheiata(p_org uuid, p_loc text, p_acum timestamp with time zone DEFAULT now())
 RETURNS date
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select ((p_acum at time zone o.fus_orar) - greatest(l.ora_inchidere_zi, g.ora_pornire)::interval)::date - 1
  from horeca.locatii l join horeca.organizations o on o.id = l.organization_id join horeca.gesto_legatura g on g.organization_id = l.organization_id where l.organization_id = p_org and l.id = p_loc $function$;
revoke all on function horeca.gv_zi_incheiata(p_org uuid, p_loc text, p_acum timestamp with time zone) from public, anon, authenticated, service_role;
grant execute on function horeca.gv_zi_incheiata(p_org uuid, p_loc text, p_acum timestamp with time zone) to authenticated, horeca_service, service_role;

CREATE OR REPLACE FUNCTION horeca.gv_zile_text(p date[])
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select string_agg(to_char(z, 'DD.MM'), ', ' order by z desc) filter (where n <= 4) || case when cardinality(p) > 4 then format(' și încă %s', cardinality(p) - 4) else '' end from (select z, row_number() over (order by z desc) n from unnest(p) z) x $function$;
revoke all on function horeca.gv_zile_text(p date[]) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.gv_accepta(p_loc text, p_zi date, p_motiv text, p_slug text DEFAULT 'madame-magnifique'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare m text := regexp_replace(trim(coalesce(p_motiv, '')), '\s+', ' ', 'g'); g horeca.gesto_legatura; i horeca.importuri; r jsonb;
begin
  if length(m) < 10 then raise exception 'Scrie motivul acceptării: cine a hotărât și de ce.'; end if;
  select x.* into g from horeca.gesto_legatura x join horeca.organizations o on o.id = x.organization_id where o.slug = p_slug and o.activa;
  perform pg_advisory_xact_lock(hashtext(p_loc || '|vanzari'));
  select f.* into i from horeca.vanzari_auto_zile v join horeca.importuri f on f.organization_id = v.organization_id and f.id = v.import_id and f.status = 'carantina' where v.organization_id = g.organization_id and v.locatie_id = p_loc and v.zi = p_zi and v.stare = 'carantina';
  if i.id is null then raise exception 'Ziua % de la % nu este oprită', p_zi, p_loc; end if;
  r := horeca.gv_pune(convert_from(i.continut, 'UTF8')::jsonb || jsonb_build_object('organization_id', g.organization_id, 'firma', g.firma_gesto, 'locatie_id', p_loc), left(m, 300));
  insert into horeca.vanzari_auto_rulari (organization_id, sfarsit, zile_puse, note) values (g.organization_id, now(), 1, jsonb_build_array(format('%s %s: zi oprită, acceptată de om. Motiv: %s', p_loc, p_zi, left(m, 300))));
  return r;
end $function$;
revoke all on function public.gv_accepta(p_loc text, p_zi date, p_motiv text, p_slug text) from public, anon, authenticated, service_role;
grant execute on function public.gv_accepta(p_loc text, p_zi date, p_motiv text, p_slug text) to service_role;

CREATE OR REPLACE FUNCTION public.gv_cade(p_org uuid, p_rulare bigint, p_motiv text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform 1 from horeca.gesto_legatura where organization_id = p_org for update;
  if exists (select 1 from horeca.vanzari_auto_rulari r where r.organization_id = p_org and r.id = p_rulare and r.sfarsit is null) then
    update horeca.gesto_legatura set stare = 'de_reconectat', motiv = left(p_motiv, 300) where organization_id = p_org and stare = 'legat'; end if;
end $function$;
revoke all on function public.gv_cade(p_org uuid, p_rulare bigint, p_motiv text) from public, anon, authenticated, service_role;
grant execute on function public.gv_cade(p_org uuid, p_rulare bigint, p_motiv text) to service_role;

CREATE OR REPLACE FUNCTION public.gv_cheie()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select decrypted_secret from vault.decrypted_secrets where name = 'gesto_vanzari_cheie' $function$;
revoke all on function public.gv_cheie() from public, anon, authenticated, service_role;
grant execute on function public.gv_cheie() to service_role;

CREATE OR REPLACE FUNCTION public.gv_cod_pornire(p_slug text DEFAULT 'madame-magnifique'::text, p_anunta uuid DEFAULT NULL::uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare cod text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''); g horeca.gesto_legatura;
begin
  select x.* into g from horeca.gesto_legatura x join horeca.organizations o on o.id = x.organization_id where o.slug = p_slug and o.activa for update of x;
  if g.organization_id is null then raise exception 'Organizație inactivă sau fără legătură Gesto: %', p_slug; end if;
  if not exists (select 1 from public.profiles p where p.user_id = coalesce(p_anunta, g.anunta_pe) and p.active) then
    raise exception 'Lipsește persoana anunțată când vânzările se opresc: select public.gv_cod_pornire(p_anunta => user_id-ul unui om activ din public.profiles)'; end if;
  update horeca.gesto_legatura set anunta_pe = coalesce(p_anunta, anunta_pe), cod_sha = horeca.gv_sha(cod), cod_expira = now() + interval '2 hours', nou_esuat = null where organization_id = g.organization_id;
  return g.functie_url || '/leaga?cod=' || cod;
end $function$;
revoke all on function public.gv_cod_pornire(p_slug text, p_anunta uuid) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.gv_dezleaga(p_slug text DEFAULT 'madame-magnifique'::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare g horeca.gesto_legatura;
begin
  select x.* into g from horeca.gesto_legatura x join horeca.organizations o on o.id = x.organization_id where o.slug = p_slug for update of x;
  if not found then raise exception 'Organizație fără legătură Gesto: %', p_slug; end if;
  update horeca.vanzari_auto_rulari set sfarsit = now(), eroare = 'legătura a fost desfăcută în timpul rulării' where organization_id = g.organization_id and sfarsit is null;
  update horeca.gesto_legatura set stare = 'nelegat', motiv = '', jeton_id = null, jeton_nr = null, nou_id = null, nou_nr = null, nou_expira = null, nou_dupa = null, nou_esuat = null, cod_sha = null, cod_expira = null, legat_la = null, ocupat_pana = null, esecuri = 0, refuzuri = 0, incearca_dupa = null
    where organization_id = g.organization_id;
  delete from vault.secrets where id in (g.jeton_id, g.nou_id) or name in ('gesto_jeton_' || g.organization_id, 'gesto_jeton_nou_' || g.organization_id);
  perform horeca.gv_inchide_deschideri(g.organization_id);
  update horeca.vanzari_auto_probleme set inchisa_la = now() where organization_id = g.organization_id and inchisa_la is null;
end $function$;
revoke all on function public.gv_dezleaga(p_slug text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.gv_incepe(p_org uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare g horeca.gesto_legatura; r bigint; z jsonb;
begin
  select * into g from horeca.gesto_legatura where organization_id = p_org for update;
  if g.organization_id is null or not g.pornita or g.stare <> 'legat' or not exists (select 1 from horeca.organizations o where o.id = p_org and o.activa) then return jsonb_build_object('stare', 'oprita'); end if;
  if g.ocupat_pana > now() then return jsonb_build_object('stare', 'ocupata'); end if;
  select jsonb_agg(to_jsonb(x)) into z from (select locatie_id, zi from horeca.gv_de_lucru(p_org) limit g.transa) x;
  if z is null and not exists (select 1 from horeca.gv_miscari_lipsa(p_org)) then return jsonb_build_object('stare', 'la_zi'); end if;
  update horeca.vanzari_auto_rulari set sfarsit = now(), eroare = 'rularea s-a întrerupt' where organization_id = p_org and sfarsit is null;
  insert into horeca.vanzari_auto_rulari (organization_id) values (p_org) returning id into r;
  update horeca.gesto_legatura set ocupat_pana = now() + interval '7 minutes' where organization_id = p_org;
  return jsonb_build_object('stare', 'lucreaza', 'rulare', r, 'firma', g.firma_gesto, 'mcp_url', g.mcp_url, 'jeton', horeca.gv_seif(g.jeton_id)::jsonb, 'zile', coalesce(z, '[]'),
    'locuri', (select jsonb_object_agg(a.nume_sursa, a.locatie_id) from horeca.alias_locatii a where a.organization_id = p_org and a.sursa = 'gesto'));
end $function$;
revoke all on function public.gv_incepe(p_org uuid) from public, anon, authenticated, service_role;
grant execute on function public.gv_incepe(p_org uuid) to service_role;

CREATE OR REPLACE FUNCTION public.gv_incheie(p_org uuid, p_rulare bigint, p_eroare text DEFAULT NULL::text, p_note jsonb DEFAULT '[]'::jsonb, p_minute integer DEFAULT NULL::integer, p_refuz boolean DEFAULT false)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare n int;
begin
  perform 1 from horeca.gesto_legatura where organization_id = p_org for update;
  perform 1 from horeca.vanzari_auto_rulari where organization_id = p_org and id = p_rulare and sfarsit is null; if not found then return; end if;
  -- după o eroare se reia peste 5, 10, 20, 40, apoi 60 de minute, ori când a cerut Gesto
  update horeca.gesto_legatura set ocupat_pana = null, esecuri = case when p_eroare is null then 0 else least(esecuri + 1, 100) end, refuzuri = case when p_refuz then refuzuri + 1 when p_eroare is null then 0 else refuzuri end,
    incearca_dupa = case when p_eroare is null then null else now() + make_interval(mins => least(greatest(coalesce(p_minute, 0), least(5 * 2 ^ least(esecuri, 4), 60)::int), 360)) - interval '30 seconds' end
  where organization_id = p_org returning refuzuri into n;
  if n >= 3 then perform public.gv_cade(p_org, p_rulare, p_eroare); end if;
  update horeca.vanzari_auto_rulari set sfarsit = now(), eroare = left(p_eroare, 500), note = coalesce(p_note, '[]') where organization_id = p_org and id = p_rulare;
end $function$;
revoke all on function public.gv_incheie(p_org uuid, p_rulare bigint, p_eroare text, p_note jsonb, p_minute integer, p_refuz boolean) from public, anon, authenticated, service_role;
grant execute on function public.gv_incheie(p_org uuid, p_rulare bigint, p_eroare text, p_note jsonb, p_minute integer, p_refuz boolean) to service_role;

CREATE OR REPLACE FUNCTION public.gv_jeton_pune(p_org uuid, p_rulare bigint, p_jeton jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare g horeca.gesto_legatura;
begin
  select * into g from horeca.gesto_legatura where organization_id = p_org for update;
  if g.stare is distinct from 'legat' or g.jeton_id is null or not exists (select 1 from horeca.vanzari_auto_rulari r where r.organization_id = p_org and r.id = p_rulare and r.sfarsit is null) then return false; end if;
  perform horeca.gv_seif_pune(g.jeton_id, 'gesto_jeton_' || p_org, p_jeton::text); return true;
end $function$;
revoke all on function public.gv_jeton_pune(p_org uuid, p_rulare bigint, p_jeton jsonb) from public, anon, authenticated, service_role;
grant execute on function public.gv_jeton_pune(p_org uuid, p_rulare bigint, p_jeton jsonb) to service_role;

CREATE OR REPLACE FUNCTION public.gv_la_ora()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare g record;
begin
  for g in select x.* from horeca.gesto_legatura x join horeca.organizations o on o.id = x.organization_id and o.activa where x.pornita loop
    if g.nou_expira <= now() then perform public.gv_nou_sterge(g.organization_id, g.nou_nr, true); g.nou_id := null; end if;      -- două ore fără confirmarea contului
    begin perform horeca.gv_anunta(g.organization_id); exception when others then raise warning 'gesto-vanzari, anunț: %', sqlerrm; end;
    if g.nou_id is not null and g.nou_dupa <= now() or g.stare = 'legat' and (g.ocupat_pana is null or g.ocupat_pana <= now()) and (g.incearca_dupa is null or g.incearca_dupa <= now()) and (exists (select 1 from horeca.gv_de_lucru(g.organization_id)) or exists (select 1 from horeca.gv_miscari_lipsa(g.organization_id))) then
      begin perform net.http_post(url := g.functie_url || '/ruleaza', headers := jsonb_build_object('Content-Type', 'application/json', 'x-gesto-cheie', public.gv_cheie()), body := jsonb_build_object('organization_id', g.organization_id), timeout_milliseconds := 90000);
      exception when others then raise warning 'gesto-vanzari: %', sqlerrm; end;
    end if;
  end loop;
end $function$;
revoke all on function public.gv_la_ora() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.gv_leaga(p_cod text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object('organization_id', g.organization_id, 'mcp_url', g.mcp_url, 'functie_url', g.functie_url) from horeca.gesto_legatura g join horeca.organizations o on o.id = g.organization_id and o.activa
  where g.cod_sha = horeca.gv_sha(p_cod) and g.cod_expira > now() and g.anunta_pe is not null $function$;
revoke all on function public.gv_leaga(p_cod text) from public, anon, authenticated, service_role;
grant execute on function public.gv_leaga(p_cod text) to service_role;

CREATE OR REPLACE FUNCTION public.gv_miscari_gata(p_org uuid, p_rulare bigint, p_zi date, p_eroare text DEFAULT NULL::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare l record; z date; n int := 0; m horeca.miscari_zile; intreg boolean; inainte jsonb; dupa jsonb;
begin
  if not exists (select 1 from horeca.vanzari_auto_rulari where organization_id = p_org and id = p_rulare and sfarsit is null) then raise exception 'Rularea nu mai este deschisă.'; end if;
  select * into m from horeca.miscari_zile where organization_id = p_org and zi = p_zi for update; if m.zi is null then return 0; end if;
  intreg := not exists (select 1 from horeca.produse_sursa p where p.organization_id = p_org and p.sursa = 'gesto' and p.cod <> all (m.coduri));
  update horeca.miscari_zile set gata_la = case when intreg then now() end, incercari = incercari + case when p_eroare is null then 0 else 1 end,
      incearca_dupa = case when p_eroare is null then null else now() + make_interval(mins => 15 * (incercari + 1)) end, motiv = left(concat_ws(' · ', nullif(motiv, ''), p_eroare), 500)
    where organization_id = p_org and zi = p_zi;
  if not intreg then return 0; end if;
  -- „Din ieri” al unei zile se sprijină pe ziua deschisă dinainte, iar zilele se citesc de la nou la vechi: se refac pe rând, până când „rămas” nu se mai schimbă.
  for l in select k.id, k.portal_space_id sp from horeca.locatii k where k.organization_id = p_org and k.activa and k.portal_space_id is not null order by k.id loop
    for z in select x.zi from horeca.miscari_zile x where x.organization_id = p_org and x.zi >= p_zi and x.gata_la is not null and (select deschis from public.cmag_program(l.sp, x.zi)) order by x.zi loop
      select jsonb_agg(jsonb_build_array(k.produs_id, k.ramas) order by k.id) into inainte from public.cmag_linii k where k.zi = z and k.space_id = l.sp;
      n := n + public.cmag_date_zi(z, l.sp, horeca.gv_miscari_pentru_comanda(p_org, z, l.id));
      select jsonb_agg(jsonb_build_array(k.produs_id, k.ramas) order by k.id) into dupa from public.cmag_linii k where k.zi = z and k.space_id = l.sp;
      exit when z > p_zi and dupa is not distinct from inainte;
    end loop;
  end loop;
  return n;
end $function$;
revoke all on function public.gv_miscari_gata(p_org uuid, p_rulare bigint, p_zi date, p_eroare text) from public, anon, authenticated, service_role;
grant execute on function public.gv_miscari_gata(p_org uuid, p_rulare bigint, p_zi date, p_eroare text) to service_role;

CREATE OR REPLACE FUNCTION public.gv_miscari_ia(p_org uuid, p_rulare bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare z record; m horeca.miscari_zile; c jsonb;
begin
  if not exists (select 1 from horeca.vanzari_auto_rulari where organization_id = p_org and id = p_rulare and sfarsit is null) then return null; end if;
  select * into z from horeca.gv_miscari_lipsa(p_org) limit 1; if z.zi is null then return null; end if;
  insert into horeca.miscari_zile as x (organization_id, zi, amprenta) values (p_org, z.zi, z.amprenta)
    on conflict (organization_id, zi) do update set coduri = case when x.amprenta = excluded.amprenta then x.coduri else '{}' end, incercari = case when x.amprenta = excluded.amprenta then x.incercari else 0 end,
      gata_la = null, motiv = '', amprenta = excluded.amprenta returning * into m;
  select jsonb_agg(p.cod order by p.cod) into c from horeca.produse_sursa p where p.organization_id = p_org and p.sursa = 'gesto' and p.cod <> all (m.coduri);
  return jsonb_build_object('zi', z.zi, 'coduri', coalesce(c, '[]'));
end $function$;
revoke all on function public.gv_miscari_ia(p_org uuid, p_rulare bigint) from public, anon, authenticated, service_role;
grant execute on function public.gv_miscari_ia(p_org uuid, p_rulare bigint) to service_role;

CREATE OR REPLACE FUNCTION public.gv_miscari_pune(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare o uuid := (p->>'organization_id')::uuid; z date := (p->>'zi')::date; c text := p->>'cod'; r record; v numeric; dif text[] := '{}';
begin
  if not exists (select 1 from horeca.vanzari_auto_rulari where organization_id = o and id = (p->>'rulare')::bigint and sfarsit is null) then raise exception 'Rularea nu mai este deschisă.'; end if;
  if (p->>'firma')::int is distinct from (select firma_gesto from horeca.gesto_legatura where organization_id = o) then raise exception 'Altă firmă.'; end if;
  if not exists (select 1 from horeca.produse_sursa where organization_id = o and sursa = 'gesto' and cod = c) then raise exception 'Cod nelegat: %', c; end if;
  for r in select l.id, x.* from horeca.locatii l join horeca.surse_autoritare s on s.organization_id = l.organization_id and s.locatie_id = l.id and s.raport = 'vanzari_zi' and s.sursa = 'gesto'
      left join jsonb_to_recordset(p->'randuri') x(locatie_id text, primit numeric, vandut numeric, iesit numeric, avize numeric, stoc numeric, plecari jsonb, ultima_iesire time) on x.locatie_id = l.id
      where l.organization_id = o and l.activa and l.portal_space_id is not null loop
    select coalesce(sum(x.cantitate), 0) into v from horeca.vanzari x join horeca.vanzari_auto_zile j on j.organization_id = x.organization_id and j.locatie_id = x.locatie_id and j.zi = x.data_business and j.import_id = x.import_id
      where x.organization_id = o and x.locatie_id = r.id and x.data_business = z and x.cod_sursa = c;
    delete from horeca.miscari_zi where organization_id = o and locatie_id = r.id and zi = z and cod = c;
    if abs(v - coalesce(r.vandut, 0)) > 0.005 then dif := dif || r.id; continue; end if;
    insert into horeca.miscari_zi (organization_id, locatie_id, zi, cod, primit, vandut, iesit, avize, stoc, plecari, ultima_iesire)
      values (o, r.id, z, c, coalesce(r.primit, 0), coalesce(r.vandut, 0), coalesce(r.iesit, 0), coalesce(r.avize, 0), r.stoc, coalesce(r.plecari, '[]'), r.ultima_iesire);
  end loop;
  update horeca.miscari_zile set coduri = case when c = any (coduri) then coduri else coduri || c end, motiv = concat_ws(' · ', nullif(motiv, ''), case when cardinality(dif) > 0 then c || ': altă cantitate decât în vânzări la ' || array_to_string(dif, ', ') end)
    where organization_id = o and zi = z;
  return to_jsonb(dif);
end $function$;
revoke all on function public.gv_miscari_pune(p jsonb) from public, anon, authenticated, service_role;
grant execute on function public.gv_miscari_pune(p jsonb) to service_role;

CREATE OR REPLACE FUNCTION public.gv_nou_confirma(p_org uuid, p_nr uuid, p_numai_citire boolean DEFAULT NULL::boolean)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare g horeca.gesto_legatura; j uuid;
begin
  select x.* into g from horeca.gesto_legatura x join horeca.organizations o on o.id = x.organization_id and o.activa where x.organization_id = p_org and x.nou_nr = p_nr and x.nou_id is not null for update of x;
  if not found then return exists (select 1 from horeca.gesto_legatura x where x.organization_id = p_org and x.jeton_nr = p_nr and x.stare = 'legat'); end if;      -- a doua cerere, după un răspuns pierdut
  j := horeca.gv_seif_pune(g.jeton_id, 'gesto_jeton_' || p_org, horeca.gv_seif(g.nou_id));
  update horeca.vanzari_auto_rulari set sfarsit = now(), eroare = 'legătura a fost refăcută în timpul rulării' where organization_id = p_org and sfarsit is null;
  update horeca.gesto_legatura set jeton_id = j, jeton_nr = p_nr, stare = 'legat', motiv = '', legat_la = now(), numai_citire = p_numai_citire, esecuri = 0, refuzuri = 0, incearca_dupa = null, ocupat_pana = null, cod_sha = null, cod_expira = null,
    nou_id = null, nou_nr = null, nou_expira = null, nou_dupa = null, nou_esuat = null where organization_id = p_org;
  delete from vault.secrets where id = g.nou_id; perform horeca.gv_inchide_deschideri(p_org);
  return true;
end $function$;
revoke all on function public.gv_nou_confirma(p_org uuid, p_nr uuid, p_numai_citire boolean) from public, anon, authenticated, service_role;
grant execute on function public.gv_nou_confirma(p_org uuid, p_nr uuid, p_numai_citire boolean) to service_role;

CREATE OR REPLACE FUNCTION public.gv_nou_ia(p_org uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare g horeca.gesto_legatura;
begin
  update horeca.gesto_legatura x set nou_dupa = now() + interval '4 minutes' from horeca.organizations o where o.id = x.organization_id and o.activa and x.organization_id = p_org and x.nou_id is not null and x.nou_dupa <= now() and x.nou_expira > now() returning x.* into g;
  if g.organization_id is null then return null; end if;
  return jsonb_build_object('organization_id', p_org, 'nr', g.nou_nr, 'mcp_url', g.mcp_url, 'firma', g.firma_gesto, 'jeton', horeca.gv_seif(g.nou_id)::jsonb);
end $function$;
revoke all on function public.gv_nou_ia(p_org uuid) from public, anon, authenticated, service_role;
grant execute on function public.gv_nou_ia(p_org uuid) to service_role;

CREATE OR REPLACE FUNCTION public.gv_nou_pune(p_org uuid, p_nr uuid, p_jeton jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare g horeca.gesto_legatura;
begin
  select * into g from horeca.gesto_legatura where organization_id = p_org for update;
  if g.nou_nr is distinct from p_nr and not exists (select 1 from horeca.gesto_deschideri d join horeca.organizations o on o.id = d.organization_id and o.activa where d.nr = p_nr and d.organization_id = p_org and d.folosita) then return false; end if;
  -- două minute le are pagina omului; după aceea, dacă nu s-a lămurit, verifică și cron-ul, cel mult două ore
  if g.nou_nr is distinct from p_nr then update horeca.gesto_legatura set nou_nr = p_nr, nou_expira = now() + interval '2 hours', nou_dupa = now() + interval '2 minutes', nou_esuat = null where organization_id = p_org;
    perform horeca.gv_inchide_deschideri(p_org, array(select d.nr from horeca.gesto_deschideri d where d.organization_id = p_org and d.folosita)); end if;
  update horeca.gesto_legatura set nou_id = horeca.gv_seif_pune(g.nou_id, 'gesto_jeton_nou_' || p_org, p_jeton::text) where organization_id = p_org;
  return true;
end $function$;
revoke all on function public.gv_nou_pune(p_org uuid, p_nr uuid, p_jeton jsonb) from public, anon, authenticated, service_role;
grant execute on function public.gv_nou_pune(p_org uuid, p_nr uuid, p_jeton jsonb) to service_role;

CREATE OR REPLACE FUNCTION public.gv_nou_sterge(p_org uuid, p_nr uuid, p_esuat boolean DEFAULT false)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare g horeca.gesto_legatura;
begin
  select * into g from horeca.gesto_legatura where organization_id = p_org and nou_nr = p_nr for update; if not found then return; end if;
  update horeca.gesto_legatura set nou_id = null, nou_nr = null, nou_expira = null, nou_dupa = null, nou_esuat = case when p_esuat then now() end where organization_id = p_org;
  delete from vault.secrets where id = g.nou_id;
end $function$;
revoke all on function public.gv_nou_sterge(p_org uuid, p_nr uuid, p_esuat boolean) from public, anon, authenticated, service_role;
grant execute on function public.gv_nou_sterge(p_org uuid, p_nr uuid, p_esuat boolean) to service_role;

CREATE OR REPLACE FUNCTION public.gv_pornire_ia(p_state text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare d horeca.gesto_deschideri; g horeca.gesto_legatura; j jsonb;
begin
  update horeca.gesto_deschideri x set folosita = true from horeca.organizations o where o.id = x.organization_id and o.activa and x.state_sha = horeca.gv_sha(p_state) and x.expira > now() and not x.folosita returning x.* into d;
  if d.nr is null then return null; end if;
  select * into g from horeca.gesto_legatura where organization_id = d.organization_id;
  j := horeca.gv_seif(d.seif_id)::jsonb; delete from vault.secrets where id = d.seif_id;
  return j || jsonb_build_object('organization_id', g.organization_id, 'nr', d.nr, 'mcp_url', g.mcp_url, 'functie_url', g.functie_url, 'firma', g.firma_gesto);
end $function$;
revoke all on function public.gv_pornire_ia(p_state text) from public, anon, authenticated, service_role;
grant execute on function public.gv_pornire_ia(p_state text) to service_role;

CREATE OR REPLACE FUNCTION public.gv_pornire_pune(p_org uuid, p_state text, p_date jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare n uuid := gen_random_uuid();
begin
  perform 1 from horeca.gesto_legatura g join horeca.organizations o on o.id = g.organization_id and o.activa where g.organization_id = p_org and g.cod_expira > now() for update of g;
  if not found then raise exception 'organizație inactivă, fără legătură Gesto sau cu link expirat'; end if;
  perform horeca.gv_inchide_deschideri(p_org, array(select d.nr from horeca.gesto_deschideri d where d.organization_id = p_org and d.expira <= now()
    union select x.nr from (select d.nr from horeca.gesto_deschideri d where d.organization_id = p_org and d.expira > now() order by d.facuta desc offset 9) x));
  insert into horeca.gesto_deschideri (nr, organization_id, state_sha, seif_id, expira) values (n, p_org, horeca.gv_sha(p_state), horeca.gv_seif_pune(null, 'gesto_pornire_' || n, p_date::text), now() + interval '30 minutes');
end $function$;
revoke all on function public.gv_pornire_pune(p_org uuid, p_state text, p_date jsonb) from public, anon, authenticated, service_role;
grant execute on function public.gv_pornire_pune(p_org uuid, p_state text, p_date jsonb) to service_role;

CREATE OR REPLACE FUNCTION public.gv_pune_zi(p jsonb)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ select horeca.gv_pune(p) $function$;
revoke all on function public.gv_pune_zi(p jsonb) from public, anon, authenticated, service_role;
grant execute on function public.gv_pune_zi(p jsonb) to service_role;

CREATE OR REPLACE FUNCTION public.gv_zi_eroare(p_org uuid, p_rulare bigint, p_loc text, p_zi date, p_motiv text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  insert into horeca.vanzari_auto_zile as j (organization_id, locatie_id, zi, stare, motiv, incercari, incearca_dupa) values (p_org, p_loc, p_zi, 'eroare', left(p_motiv, 500), 1, now() + interval '4 minutes')
  on conflict (organization_id, locatie_id, zi) do update set motiv = case when j.stare = 'eroare' then excluded.motiv else j.motiv end, incercari = j.incercari + 1,
    incearca_dupa = now() + make_interval(mins => least(5 * 2 ^ least(j.incercari, 6), 240)::int) - interval '30 seconds';
  update horeca.vanzari_auto_rulari set zile_cu_eroare = zile_cu_eroare + 1 where organization_id = p_org and id = p_rulare;
end $function$;
revoke all on function public.gv_zi_eroare(p_org uuid, p_rulare bigint, p_loc text, p_zi date, p_motiv text) from public, anon, authenticated, service_role;
grant execute on function public.gv_zi_eroare(p_org uuid, p_rulare bigint, p_loc text, p_zi date, p_motiv text) to service_role;

reset search_path;
reset check_function_bodies;
