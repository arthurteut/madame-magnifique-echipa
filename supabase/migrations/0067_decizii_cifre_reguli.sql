-- Decizii, cifre, reguli de teren, semnale, formular
-- Reconstituită din structura bazei live (citire, 29 decembrie 2026). Conține doar structură, fără date.
-- ATENȚIE: pe baza live aceste obiecte există deja. Fișierul se rulează numai pe o bază nouă, după 0056.
do $garda$ begin
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    if exists (select 1 from supabase_migrations.schema_migrations where version = '20261224010304') then
      raise exception 'Structura din 0067_decizii_cifre_reguli există deja în această bază. Nu se rulează aici.';
    end if;
  end if;
end $garda$;
set check_function_bodies = off;
set search_path = public, extensions;

CREATE OR REPLACE FUNCTION public.cifre_date(p_luna date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare o uuid := horeca.cifre_org(); d text := horeca.pnl_drept(o); azi date := (now() at time zone 'Europe/Bucharest')::date; luni date[]; m date; r jsonb;
begin
  if d is null then raise exception 'Nu ai acces.'; end if;
  if d = 'productie' then
    return jsonb_build_object('drept', d, 'azi', azi, 'laboratoare', coalesce((select jsonb_agg(jsonb_build_object('id', l.id, 'nume', l.nume,
        -- fără un export de mișcări care acoperă ziua, rebutul nu este zero, este necunoscut
        'rebut', case when exists (select 1 from horeca.importuri i where i.organization_id = o and i.locatie_id = l.id and i.raport = 'miscari_stoc' and i.status like 'acceptat%' and azi between i.de_la and i.pana_la)
          then coalesce((select jsonb_agg(jsonb_build_object('ce', x.denumire_sursa, 'cat', x.q, 'um', x.um) order by x.denumire_sursa) from (select denumire_sursa, um, sum(cantitate) q from horeca.miscari_stoc where organization_id = o and locatie_id = l.id and tip_miscare = 'pierdere' and data = azi group by 1, 2) x), '[]') end,
        'critic', (select jsonb_agg(jsonb_build_object('ce', c.denumire, 'cat', c.cantitate, 'um', c.um, 'minim', c.minim, 'la', c.la, 'stare', case when c.cantitate is null then 'necunoscut' when c.cantitate <= 0 then 'zero' when c.minim is null then 'de_stabilit' when c.cantitate < c.minim then 'sub' else 'bine' end) order by c.denumire) from horeca.stoc_critic(o) c where c.locatie_id = l.id)) order by l.nume)
      from horeca.locatii l where l.organization_id = o and l.activa and l.tip = 'laborator'), '[]'),
      -- marfa trimisă și neconfirmată la primire, din comenzile magazinelor; gol până când pornesc comenzile
      'transferuri', case when (select mod from public.cmag_setari limit 1) = 'pornit' then coalesce((select jsonb_agg(jsonb_build_object('catre', s.name, 'zi', c.zi, 'produse', c.n) order by c.zi, s.name)
        from (select m.zi, m.space_id, count(*) n from public.cmag_comenzi m join public.cmag_linii n on n.zi = m.zi and n.space_id = m.space_id and n.trimis > 0 where m.primit_la is null and m.zi between azi - 7 and azi group by 1, 2) c join public.spaces s on s.id = c.space_id), '[]') end);
  end if;

  select array_agg(x order by x desc) into luni from (select date_trunc('month', azi)::date x
    union select distinct date_trunc('month', perioada_start)::date from horeca.pnl_snapshots where organization_id = o and perioada_start <= azi and (d <> 'control' or indicatori ? 'scurt')) t;
  -- Fără lună cerută: conducerea vede luna de azi, cu vânzările la zi; ceilalți, ultima lună calculată.
  m := coalesce(date_trunc('month', p_luna)::date, case when d = 'complet' then luni[1] end, (select max(date_trunc('month', perioada_start)::date) from horeca.pnl_snapshots where organization_id = o and indicatori ? 'scurt'), luni[1]);
  if not m = any (luni) then raise exception 'Luna nu are cifre.'; end if;
  r := jsonb_build_object('drept', d, 'luna', m, 'luni', to_jsonb(luni), 'azi', azi);

  if d = 'control' then
    return r || jsonb_build_object(
      'linii', coalesce((select jsonb_agg(jsonb_build_object('unitate', p.unitate, 'categorie', p.categorie, 'ce', p.ce, 'stare', p.stare, 'comentariu', p.comentariu)) from horeca.pnl_probleme(o) p where p.perioada_start = m), '[]'),
      'bonuri', coalesce((select jsonb_agg(jsonb_build_object('id', b.id, 'unitate', l.nume, 'sablon', b.sablon, 'fisier', b.nume_fisier, 'de_la', b.de_la, 'pana_la', b.pana_la, 'randuri', b.randuri, 'inca', b.inca) order by b.creat_la desc)
        from horeca.bonuri_corectie b join horeca.locatii l on l.organization_id = o and l.id = b.locatie_id where b.organization_id = o and b.rezolvat_la is null), '[]'));
  end if;

  return r || jsonb_build_object(
    'unitati', (select jsonb_agg(jsonb_build_object('id', u.id, 'nume', u.nume, 'nivel', u.nivel, 'pl', p.j, 'be', b.indicatori->'breakeven', 'be_pana_la', b.perioada_end,
        'linii', coalesce((select jsonb_agg(jsonb_build_object('categorie', n.categorie, 'ce', n.subcategorie, 'suma', n.suma_neta, 'stare', n.status_sursa, 'comentariu', n.comentariu) order by n.id) from horeca.pnl_lines n where n.organization_id = o and n.snapshot_id = p.id), '[]'),
        -- vânzările lunii, direct din citirea automată Gesto
        'vandut', case when u.nivel = 'magazin' then (select jsonb_build_object('lei', round(sum(v.valoare_fara_tva), 2), 'pana_la', max(v.data_business), 'zile', count(distinct v.data_business)) from horeca.vanzari v where v.organization_id = o and v.locatie_id = u.id and v.tip_linie in ('vanzare','retur')
          and v.data_business >= m and v.data_business < m + interval '1 month' having count(*) > 0) end) order by u.pozitie, u.nume)
      from (select id, case when tip = 'b2b' then 'B2B & Evenimente' else nume end nume, case tip when 'magazin' then 'magazin' when 'b2b' then 'b2b_evenimente' else 'productie' end nivel, case tip when 'magazin' then 1 when 'b2b' then 2 else 3 end pozitie from horeca.locatii where organization_id = o and activa and tip in ('magazin','b2b','laborator')
            union all select null, (select nume from horeca.organizations where id = o), 'consolidat', 0) u
      left join lateral (select s.id, jsonb_build_object('pana_la', s.perioada_end, 'verificat', s.status = 'verificat', 'reconciliat', s.reconciliat, 'scurt', s.indicatori->'scurt', 'indicatori', case when s.nivel = 'productie' then s.indicatori - 'scurt' end) j from horeca.pnl_snapshots s
        where s.organization_id = o and s.nivel = u.nivel and coalesce(s.location_id, s.production_unit) is not distinct from u.id and s.perioada_start = m and s.indicatori ? 'scurt' order by s.calculat_la desc limit 1) p on true
      left join lateral (select s.* from horeca.pnl_snapshots s where s.organization_id = o and s.nivel = u.nivel and coalesce(s.location_id, s.production_unit) is not distinct from u.id and s.perioada_start = m and s.indicatori ? 'breakeven' order by s.perioada_end desc, s.calculat_la desc limit 1) b on true),
    'semnale', coalesce((select jsonb_agg(jsonb_build_object('nivel', x.nivel, 'unitate', x.unitate, 'mesaj', x.mesaj, 'zi', (x.creat_la at time zone 'Europe/Bucharest')::date) order by x.nivel, x.creat_la desc) from horeca.semnale x where x.organization_id = o and x.creat_la > now() - interval '30 days'), '[]'));
end $function$;
revoke all on function public.cifre_date(p_luna date) from public, anon, authenticated, service_role;
grant execute on function public.cifre_date(p_luna date) to authenticated;

CREATE OR REPLACE FUNCTION public.cifre_drept()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ select horeca.pnl_drept(horeca.cifre_org()) $function$;
revoke all on function public.cifre_drept() from public, anon, authenticated, service_role;
grant execute on function public.cifre_drept() to authenticated;

CREATE OR REPLACE FUNCTION public.decizie_ia(p_org uuid, p_sursa text, p_id text, p_decizie text, p_nota text DEFAULT ''::text, p_date jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if p_sursa = 'comanda' then
    if p_org is distinct from public.cmag_org() then raise exception 'Comanda nu există.'; end if;
    return public.cmag_aproba(p_id, p_decizie, p_date);
  end if;
  return horeca.decizie_ia_baza(p_org, p_sursa, p_id, p_decizie, p_nota, p_date);
end $function$;
revoke all on function public.decizie_ia(p_org uuid, p_sursa text, p_id text, p_decizie text, p_nota text, p_date jsonb) from public, anon, authenticated, service_role;
grant execute on function public.decizie_ia(p_org uuid, p_sursa text, p_id text, p_decizie text, p_nota text, p_date jsonb) to authenticated;

CREATE OR REPLACE FUNCTION public.decizii_de_luat()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare b jsonb := horeca.decizii_de_luat_baza(); c jsonb;
begin
  begin c := public.cmag_card(); exception when others then raise warning 'decizii_de_luat comanda: %', sqlerrm; c := '[{"sursa": "eroare", "titlu": "Comanda de mâine nu s-a putut citi."}]'; end;
  if to_regprocedure('public.prod_neclare_card()') is not null then execute 'select $1 || public.prod_neclare_card()' into c using c; end if;
  return c || b;
end $function$;
revoke all on function public.decizii_de_luat() from public, anon, authenticated, service_role;
grant execute on function public.decizii_de_luat() to authenticated;

CREATE OR REPLACE FUNCTION public.lead_din_formular(p_token text, p_cerere text, p_nume text, p_email text, p_telefon text, p_oras text, p_date jsonb)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_org uuid; v_id bigint;
begin
  select t.organization_id into v_org from horeca.api_tokens t
   where t.sha256 = encode(extensions.digest(coalesce(p_token,''), 'sha256'), 'hex') and t.rol = 'formular_site' and t.activ;
  if v_org is null then raise exception 'cheie_invalida' using errcode = '28000'; end if;
  if length(btrim(coalesce(p_cerere,''))) < 3 then raise exception 'cerere_goala' using errcode = '22023'; end if;
  if (select count(*) from horeca.project_leads l where l.organization_id = v_org and l.sursa = 'formular_site' and l.creat_la > now() - interval '24 hours') >= 50 then
    raise exception 'prea_multe_cereri' using errcode = '54000';
  end if;
  insert into horeca.project_leads (organization_id, sursa, cerere, nume_contact, email, telefon, oras, date_brute)
  values (v_org, 'formular_site', left(btrim(p_cerere), 4000), left(p_nume, 200), left(p_email, 200), left(p_telefon, 60), left(p_oras, 120),
          case when length(coalesce(p_date,'{}'::jsonb)::text) <= 20000 then coalesce(p_date,'{}'::jsonb) else '{"nota":"date brute prea mari, omise"}'::jsonb end)
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.lead_din_formular(p_token text, p_cerere text, p_nume text, p_email text, p_telefon text, p_oras text, p_date jsonb) from public, anon, authenticated, service_role;
grant execute on function public.lead_din_formular(p_token text, p_cerere text, p_nume text, p_email text, p_telefon text, p_oras text, p_date jsonb) to service_role;

CREATE OR REPLACE FUNCTION public.lead_din_site(p_obiectiv text, p_ambitie text, p_oras text, p_stadiu text, p_nume text, p_telefon text, p_email text, p_limba text, p_ip_hash text)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_org uuid; v_id bigint;
begin
  select id into v_org from horeca.organizations where slug = 'firma-mea';
  if v_org is null then raise exception 'fara_organizatie'; end if;
  if p_obiectiv is null or p_obiectiv not in ('concept_nou','audit_7_zile','interventie_rd','interventie_operatiuni','interventie_marketing') then
    raise exception 'obiectiv_invalid' using errcode = '22023'; end if;
  if length(btrim(coalesce(p_ambitie,''))) < 10 then raise exception 'ambitie_prea_scurta' using errcode = '22023'; end if;
  if length(btrim(coalesce(p_nume,''))) < 2 then raise exception 'nume_lipsa' using errcode = '22023'; end if;
  if coalesce(p_email,'') !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'email_invalid' using errcode = '22023'; end if;
  if length(regexp_replace(coalesce(p_telefon,''), '\D', '', 'g')) < 7 then raise exception 'telefon_invalid' using errcode = '22023'; end if;
  if (select count(*) from horeca.project_leads l where l.organization_id = v_org and l.sursa = 'formular_site'
        and l.creat_la > now() - interval '1 hour' and l.date_brute->>'ip_hash' = p_ip_hash) >= 5
     or (select count(*) from horeca.project_leads l where l.organization_id = v_org and l.sursa = 'formular_site'
        and l.creat_la > now() - interval '24 hours') >= 50 then
    raise exception 'prea_multe_cereri' using errcode = '54000';
  end if;
  insert into horeca.project_leads (organization_id, sursa, cerere, nume_contact, email, telefon, oras, date_brute)
  values (v_org, 'formular_site', left(btrim(p_ambitie), 4000), left(btrim(p_nume), 200), left(btrim(p_email), 200), left(btrim(p_telefon), 60),
          nullif(left(btrim(coalesce(p_oras,'')), 120), ''),
          jsonb_build_object('obiectiv', p_obiectiv, 'stadiu_buget', nullif(left(btrim(coalesce(p_stadiu,'')), 300), ''),
                             'limba', case when p_limba = 'en' then 'en' else 'ro' end, 'ip_hash', p_ip_hash, 'canal', 'generatorul_de_ambitie'))
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.lead_din_site(p_obiectiv text, p_ambitie text, p_oras text, p_stadiu text, p_nume text, p_telefon text, p_email text, p_limba text, p_ip_hash text) from public, anon, authenticated, service_role;
grant execute on function public.lead_din_site(p_obiectiv text, p_ambitie text, p_oras text, p_stadiu text, p_nume text, p_telefon text, p_email text, p_limba text, p_ip_hash text) to service_role;

CREATE OR REPLACE FUNCTION public.pazeste_rolurile_cu_cifre()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare vechi text := case when tg_op <> 'INSERT' then to_jsonb(old)->>'role_code' end; nou text := case when tg_op <> 'DELETE' then to_jsonb(new)->>'role_code' end; tinta uuid;
begin
  if tg_table_name = 'role_section_access' then       -- „pl” deschide pagina P&L
    if auth.uid() is not null and public.my_role() is distinct from 'GM' and 'pl' in (coalesce(to_jsonb(new)->>'section', ''), coalesce(to_jsonb(old)->>'section', '')) then raise exception 'Accesul la P&L îl schimbă numai conducerea.'; end if;
    return coalesce(new, old);
  end if;
  tinta := coalesce(to_jsonb(new)->>'user_id', to_jsonb(old)->>'user_id')::uuid;
  if auth.uid() is not null and public.my_role() is distinct from 'GM' and (public.rol_cu_cifre(vechi) or public.rol_cu_cifre(nou)
      or tg_table_name = 'profiles' and exists (select 1 from public.profile_roles r where r.user_id = tinta and public.rol_cu_cifre(r.role_code))) then
    raise exception 'Conturile conducerii și al contabilei le schimbă numai conducerea.';
  end if;
  return coalesce(new, old);
end $function$;
revoke all on function public.pazeste_rolurile_cu_cifre() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.pl_calculat()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object('de_la', p.de_la, 'pana_la', p.pana_la, 'status', p.status, 'venit', p.rezultat->'fapte'->'TOTAL.venit'->'valoare', 'prime_pct', p.rezultat->'fapte'->'TOTAL.prime_pct'->'valoare', 'profit_net', p.rezultat->'fapte'->'TOTAL.profit_net'->'valoare')
  from horeca.pl_rulari p where public.can_use_pl() and horeca.are_portal(p.organization_id) and horeca.are_rol(p.organization_id, array['owner','finance']) and p.status <> 'incomplet'
    and coalesce((select r.status from horeca.rapoarte_agenti r where r.organization_id = p.organization_id and r.rulare_id = p.id order by r.id desc limit 1), '') <> 'respins'
  order by p.pana_la desc, p.de_la, p.id desc limit 1
$function$;
revoke all on function public.pl_calculat() from public, anon, authenticated, service_role;
grant execute on function public.pl_calculat() to authenticated;

CREATE OR REPLACE FUNCTION public.reguli_teren(p_space text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.is_member() or not public.can_see_space(p_space) or not exists (select 1 from public.spaces where id = p_space and type in ('magazin','productie')) then return null; end if;
  return jsonb_build_object('space_id', p_space, 'zi', (now() at time zone 'Europe/Bucharest')::date, 'sef', horeca.regula_teren_sef(p_space),
    'stari', coalesce((select jsonb_object_agg(regula, stare) from public.reguli_teren_zile where space_id = p_space and zi = (now() at time zone 'Europe/Bucharest')::date), '{}'));
end $function$;
revoke all on function public.reguli_teren(p_space text) from public, anon, authenticated, service_role;
grant execute on function public.reguli_teren(p_space text) to authenticated;

CREATE OR REPLACE FUNCTION public.reguli_teren_bifa(p_space text, p_regula integer, p_stare text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; o uuid; nume text; vechi text;
begin
  if not coalesce(horeca.regula_teren_sef(p_space), false) or public.reguli_teren(p_space) is null then raise exception 'Regulile zilei le bifează șeful de tură.'; end if;
  select stare into vechi from public.reguli_teren_zile where space_id = p_space and zi = azi and regula = p_regula for update;
  if vechi is distinct from p_stare then
    insert into public.reguli_teren_zile (space_id, zi, regula, stare, de) values (p_space, azi, p_regula, p_stare, auth.uid()) on conflict (space_id, zi, regula) do update set stare = excluded.stare, de = excluded.de, la = now();
    perform public.act(auth.uid(), p_space, 'reguli_teren', format('Regula %s din teren: %s', p_regula, case p_stare when 'facut' then 'făcut' else 'lipsă' end), '#/acum');
    select l.organization_id, l.nume into o, nume from horeca.locatii l where l.portal_space_id = p_space and l.activa limit 1;
    if o is not null then
      if p_stare = 'lipsa' then perform horeca.semnal(o, 'warning', nume, 'regula_teren', azi || '|' || p_regula, format('Regula %s din teren a lipsit azi: %s.', p_regula, (array['bonul de transfer', 'rebutul operat pe loc', 'butonul Done la finalul sarcinii'])[p_regula]));
      else delete from horeca.semnale where organization_id = o and unitate = nume and motiv = 'regula_teren' and cheie = azi || '|' || p_regula and trimis_la is null; end if;
    end if;
  end if;
  return public.reguli_teren(p_space);
end $function$;
revoke all on function public.reguli_teren_bifa(p_space text, p_regula integer, p_stare text) from public, anon, authenticated, service_role;
grant execute on function public.reguli_teren_bifa(p_space text, p_regula integer, p_stare text) to authenticated;

CREATE OR REPLACE FUNCTION public.rol_cu_cifre(p_rol text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$ select coalesce(p_rol in ('GM', 'EC'), false) $function$;
revoke all on function public.rol_cu_cifre(p_rol text) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.semnale_la_ora()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare acum timestamp := now() at time zone 'Europe/Bucharest'; o record;
begin
  for o in select id from horeca.organizations where activa and horeca.are_portal(id) loop
    begin perform horeca.urgente(o.id); exception when others then raise warning 'urgențe: %', sqlerrm; end;      -- o urgență greșită nu oprește rezumatul
  end loop;
  if acum::time < '18:00' or acum::time >= '18:30' or not public.o_data('semnale:' || acum::date) then return; end if;
  for o in select id from horeca.organizations where activa and horeca.are_portal(id) loop perform horeca.semnale_rezumat(o.id); end loop;
end $function$;
revoke all on function public.semnale_la_ora() from public, anon, authenticated, service_role;

reset search_path;
reset check_function_bodies;
