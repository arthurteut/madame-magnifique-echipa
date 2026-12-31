-- Întoarcerea lui 0094: cele cinci funcții, exact cum erau. Funcțiile și tabela noi rămân, nefolosite; valorile termenelor se opresc separat, din parametri.
begin;
CREATE OR REPLACE FUNCTION public.gm_azi()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare o uuid := horeca.cifre_org();
begin
  if o is null or horeca.pnl_drept(o) is distinct from 'complet' then raise exception 'Pagina este numai pentru conducere.' using errcode = '42501'; end if;
  return jsonb_build_object('citit_la', now(), 'prezenta', horeca.gm_prezenta(o), 'vanzari', horeca.gm_vanzari(o), 'productie', horeca.gm_productie(o), 'livrari', horeca.gm_livrari(o),
    'zile', horeca.gm_zile_deschise(o), 'pnl', horeca.gm_pnl(o), 'rebut', horeca.gm_rebut(o), 'date', horeca.gm_date(o), 'alerte', horeca.gm_alerte(o), 'calendar', horeca.gm_calendar(o), 'repeta', horeca.gm_se_repeta(o));
end $function$
;
CREATE OR REPLACE FUNCTION horeca.memento_termene(p_org uuid, p_acum timestamp with time zone DEFAULT now())
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare azi date := (p_acum at time zone 'Europe/Bucharest')::date; r record; n int := 0;
begin
  for r in select u.id, count(*)::int cate, (array_agg(d.titlu order by d.termen nulls last))[1] prima, (array_agg(d.url order by d.termen nulls last))[1] url
      from horeca.urmarire_deschise(p_org, p_acum) d cross join lateral horeca.urmarire_cui(d.rol, d.space_id, d.sectie, d.om) u(id) where d.depasit and d.blocat is null group by u.id loop
    if horeca.e_liber(r.id, azi) or not public.o_data('termene:' || r.id || ':' || azi) then continue; end if;
    insert into public.notifications (user_id, kind, title, body, url) values (r.id, 'memento', case when r.cate = 1 then 'Un lucru a trecut de termen' else r.cate || ' lucruri au trecut de termen' end,
      '„' || left(r.prima, 140) || '”. Închide-l sau scrie ce te blochează.', r.url);
    n := n + 1;
  end loop;
  return n;
end $function$
;
CREATE OR REPLACE FUNCTION horeca.termen_ore(p_org uuid, p_fel text, p_de timestamp with time zone)
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select p_de + make_interval(mins => (60 * horeca.parametru(p_org, 'termen_ore.' || p_fel, (now() at time zone 'Europe/Bucharest')::date, null))::int) $function$
;
CREATE OR REPLACE FUNCTION horeca.urmarire_deschise(p_org uuid, p_acum timestamp with time zone DEFAULT now())
 RETURNS TABLE(fel text, sursa_id text, space_id text, sectie text, rol text, om uuid, titlu text, deschis_la timestamp with time zone, termen timestamp with time zone, depasit boolean, blocat text, url text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare azi date := (p_acum at time zone 'Europe/Bucharest')::date;
begin
  return query with loc as (select l.portal_space_id s, l.tip from horeca.locatii l where l.organization_id = p_org and l.portal_space_id is not null),
  brut (fel, sursa_id, space_id, sectie, rol, om, titlu, deschis_la, termen, sigur, url) as (
    -- sarcina cu termen: termenul este sfârșitul zilei hotărâte la dare; ziua din care e deschisă nu se ține în agendă
    select 'sarcina', a.id::text, a.space_id, a.sectie, a.rol, a.pentru, a.titlu, null::timestamptz, (a.termen + 1)::timestamp at time zone 'Europe/Bucharest', false, '#/acum'
      from public.agenda_sarcini a where a.activ and a.ritm = 'o_data' and a.space_id in (select s from loc) and not exists (select 1 from public.agenda_bife b where b.sarcina_id = a.id)
    union all   -- săptămânalul și lunarul magazinului, numai când agenda însăși le spune întârziate
    select 'agenda', a.id || ':' || l.s || ':' || case a.ritm when 'lunar' then to_char(azi, 'YYYY-MM') else to_char(azi, 'IYYY-IW') end, l.s, null, a.rol, null, a.titlu, null, (((public.agenda_stare(a, l.s, azi) ->> 'termen')::date) + 1)::timestamp at time zone 'Europe/Bucharest', true, '#/agenda?s=' || l.s
      from public.agenda_sarcini a join loc l on l.tip = 'magazin' and (a.space_id is null or a.space_id = l.s) where a.activ and a.sectie is null and a.ritm in ('saptamanal', 'lunar') and public.agenda_stare(a, l.s, azi) ->> 'stare' = 'intarziata'
    union all
    select 'semnalare', g.id::text, g.space_id, null, case l.tip when 'laborator' then 'SP' else 'RL' end, null, case when g.privata then 'Semnalare privată' else left(g.text, 120) end, g.created_at,
        horeca.termen_ore(p_org, case when g.urgent then 'semnalare_urgenta' else 'semnalare' end, g.created_at), false, '#/semnalari'
      from public.semnalari g join loc l on l.s = g.space_id where g.status in ('deschisa', 'in_lucru')
    union all   -- pasul marcat „nu”, până când cineva scrie că s-a rezolvat
    select 'pas', r.id || ':' || m.idx, r.space_id, null, case l.tip when 'laborator' then 'SP' else 'RL' end, null, left(r.steps -> m.idx ->> 't', 120), m.at, horeca.termen_ore(p_org, 'pas', m.at), false, '#/echipa'
      from public.checklist_marks m join public.checklist_runs r on r.id = m.run_id join loc l on l.s = r.space_id where m.status = 'nefacut' and r.day > azi - 30
        and not exists (select 1 from public.probleme_rezolvate z where z.run_id = m.run_id and z.idx = m.idx)
    union all
    select 'standard', v.id::text, v.space_id, null, 'RL', null, 'Produs sub standard: ' || d.nume, v.created_at, horeca.termen_ore(p_org, 'standard', v.created_at), false, '#/standarde'
      from public.std_verificari v join public.std_produse d on d.id = v.produs_id join loc l on l.s = v.space_id where not v.ok and v.decizie is null
    union all
    select 'diferenta', x.id::text, l.space_id, null, 'RL', null, 'Diferență la marfă: ' || coalesce(x.produs, x.fel), x.la, horeca.termen_ore(p_org, 'diferenta', x.la), false, '#/marfa'
      from public.log_diferente x join public.livrari l on l.id = x.livrare_id where x.organization_id = p_org and x.lamurit_la is null
    union all
    select 'bon_corectie', b.id::text, o.portal_space_id, null, 'EC', null, 'Bon de corecție: ' || b.raport, b.creat_la, horeca.termen_ore(p_org, 'bon_corectie', b.creat_la), false, '#/contabilitate'
      from horeca.bonuri_corectie b left join horeca.locatii o on o.organization_id = p_org and o.id = b.locatie_id where b.organization_id = p_org and b.rezolvat_la is null
    union all
    select 'alerta', c.id::text, o.portal_space_id, null, case o.tip when 'laborator' then 'SP' else 'RL' end, null, left(c.titlu, 120), c.detectata_la, horeca.termen_ore(p_org, 'alerta', c.detectata_la), false, '#/acum'
      from horeca.alerte_checklist c join horeca.locatii o on o.organization_id = p_org and o.id = c.locatie_id where c.organization_id = p_org and c.rezolvata_la is null)
  select b.fel, b.sursa_id, b.space_id, b.sectie, b.rol, b.om, b.titlu, b.deschis_la, b.termen, b.sigur or coalesce(p_acum >= b.termen, false), j.motiv, b.url from brut b
    left join lateral (select case when x.fapta = 'blocat' then x.motiv end motiv from horeca.urmarire_jurnal x where x.organization_id = p_org and x.fel = b.fel and x.sursa_id = b.sursa_id and x.fapta in ('blocat', 'deblocat') order by x.id desc limit 1) j on true;
  -- închiderea de zi (0090), dacă există: starea și termenul sunt ale ei; de aici nu iese nicio sumă și niciun motiv
  if to_regprocedure('horeca.casa_deschise(uuid)') is not null then
    return query execute $q$ select 'casa_' || c.fel, c.id::text, c.space_id, null::text, c.rol, null::uuid,
        case c.fel when 'pv' then 'Proces-verbal la închiderea zilei ' else 'Închiderea zilei ' end || to_char(c.zi, 'DD.MM'), c.deschis_la::timestamptz, c.termen::timestamptz, coalesce(c.depasit, false),
        (select case when x.fapta = 'blocat' then x.motiv end from horeca.urmarire_jurnal x where x.organization_id = $1 and x.fel = 'casa_' || c.fel and x.sursa_id = c.id::text and x.fapta in ('blocat', 'deblocat') order by x.id desc limit 1),
        case c.rol when 'EC' then '#/contabilitate' else '#/agenda' end from horeca.casa_deschise($1) c $q$ using p_org;
  end if;
end $function$
;
CREATE OR REPLACE FUNCTION public.urmarirea_mea()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare o uuid := public.cmag_org(); gm boolean := public.my_role() = 'GM';
begin
  if not public.is_member() then raise exception 'Contul nu este activ.' using errcode = '42501'; end if;
  return jsonb_build_object('pornita', horeca.urmarire_pornita(o), 'lucruri', coalesce((select jsonb_agg(jsonb_build_object('fel', d.fel, 'id', d.sursa_id, 'unde', coalesce(c.nume, public.nume_loc(d.space_id)), 'rol', d.rol, 'titlu', d.titlu, 'deschis_la', d.deschis_la,
      'termen', coalesce(to_jsonb(d.termen), case when d.depasit then 'null' else '"de_stabilit"' end::jsonb), 'depasit', d.depasit, 'blocat', case when gm and d.fel like 'casa_%' and d.blocat is not null then 'blocat' else d.blocat end, 'url', d.url) order by d.depasit desc, d.termen nulls last, d.deschis_la)
    from horeca.urmarire_deschise(o) d left join public.cmd_sectii c on c.cod = d.sectie
    where case when gm then d.depasit or d.blocat is not null else auth.uid() in (select horeca.urmarire_cui(d.rol, d.space_id, d.sectie, d.om)) end), '[]'));
end $function$
;
commit;
