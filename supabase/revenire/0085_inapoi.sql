-- Întoarcerea lui 0085: funcțiile revin cuvânt cu cuvânt la forma dinainte. Se rulează numai dacă trebuie dat înapoi, după ce pagina și funcția Edge v2 sunt puse la loc.
-- 0086 și 0087 pot rămâne: adaugă numai tabele și funcții pe care pagina veche nu le cheamă.
begin;
create function pg_temp.schimba(f regproc, vechi text, nou text, cate int default 1) returns void language plpgsql as $f$
declare d text := pg_get_functiondef(f); n int := (length(d) - length(replace(d, vechi, ''))) / length(vechi);
begin
  if n <> cate then raise exception '%: locul de schimbat apare de % ori, trebuia de %: %', f, n, cate, left(vechi, 80); end if;
  execute replace(d, vechi, nou);
end $f$;
select pg_temp.schimba('public.zi_locatie', '''pot_incasari'', false', '''pot_incasari'', p_zi <= azi and (p_zi >= azi - 1 or public.vede_echipa())');
select pg_temp.schimba('public.cupa_scor', 'from horeca.v_incasari_incheiate x', 'from public.incasari_zi x');
select pg_temp.schimba('public.cupa_scor', 'from horeca.v_incasari_incheiate i
    join lateral', 'from public.incasari_zi i
    join lateral');
select pg_temp.schimba('public.cupa_scor', '''incasari_zile'', null, ''incasari_toate'', null', '''incasari_zile'', inc_f, ''incasari_toate'', inc_t');
select pg_temp.schimba('public.cupa_scor', 'null::numeric', 'case when inc_t > 0 then 100.0 * inc_f / inc_t end');
select pg_temp.schimba('public.tablou_luni', 'horeca.v_incasari_incheiate i', 'public.incasari_zi i', 3);
select pg_temp.schimba('public.tablou_bord', 'horeca.v_incasari i', 'public.incasari_zi i', 3);
select pg_temp.schimba('public.bilant_text', 'case when public.loc_inchis(l ->> ''id'', (d ->> ''zi'')::date) then ''închis'' else ''încasări: nu știm, Gesto nu a fost citit'' end', '''încasări nescrise''');
select pg_temp.schimba('public.bilant_text', '(l -> ''incasari'' ->> ''bonuri'') || '' bonuri'' || case when l -> ''incasari'' ->> ''final'' = ''false'' then '' la '' || to_char((l -> ''incasari'' ->> ''la'')::timestamptz at time zone ''Europe/Bucharest'', ''HH24:MI'') else '''' end', '(l -> ''incasari'' ->> ''bonuri'') || '' bonuri''');
select pg_temp.schimba('public.gv_la_ora', 'or exists (select 1 from horeca.gv_miscari_lipsa(g.organization_id)) or exists (select 1 from horeca.gv_ore_lipsa(g.organization_id)))', 'or exists (select 1 from horeca.gv_miscari_lipsa(g.organization_id)))');
select pg_temp.schimba('public.gv_incepe', $t$  with x as (select * from horeca.gv_ore_lipsa(p_org)), s as (insert into horeca.gesto_ore as t (organization_id, locatie_id, fel, de_la, pana_la) select p_org, x.locatie_id, x.fel, x.de_la, x.pana_la from x
    on conflict (organization_id, locatie_id, fel) do update set incercat_la = now(), de_la = excluded.de_la, pana_la = excluded.pana_la, ore = case when t.pana_la = excluded.pana_la then t.ore else '[]' end,
      lei = case when t.pana_la = excluded.pana_la then t.lei end, bonuri = case when t.pana_la = excluded.pana_la then t.bonuri end, citit_la = case when t.pana_la = excluded.pana_la then t.citit_la end returning 1)
  select jsonb_agg(to_jsonb(x)) into ore from x;
  return jsonb_build_object('stare', 'lucreaza', 'ore', coalesce(ore, '[]'),$t$, '  return jsonb_build_object(''stare'', ''lucreaza'',');
select pg_temp.schimba('public.gv_incepe', 'declare g horeca.gesto_legatura; r bigint; z jsonb; ore jsonb;', 'declare g horeca.gesto_legatura; r bigint; z jsonb;');
select pg_temp.schimba('public.gv_incepe', 'not exists (select 1 from horeca.gv_miscari_lipsa(p_org)) and not exists (select 1 from horeca.gv_ore_lipsa(p_org)) then', 'not exists (select 1 from horeca.gv_miscari_lipsa(p_org)) then');
do $$ begin if to_regproc('public.rezumat_linii') is not null then perform pg_temp.schimba('public.rezumat_linii', '->''incasari''->>''incasari'' is null then '''' else', '->''incasari''->>''incasari'' is null then '' · încasări nescrise'' else'); end if; end $$;
do $$ declare d text := pg_get_functiondef('public.ziua_omului'::regproc); begin execute regexp_replace(d, 'if p_zi < ''[0-9-]+''::date and \(t\.closes or rl\) and exists', 'if (t.closes or rl) and exists'); end $$;
update public.agenda_sarcini set activ = true where auto = 'incasari';
CREATE OR REPLACE FUNCTION public.incasari_j(p_space text, p_zi date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('zi', i.zi, 'incasari', i.incasari, 'bonuri', i.bonuri, 'medie', case when i.bonuri > 0 then round(i.incasari / i.bonuri, 2) end,
    'nota', i.nota, 'de', public.nume_om(i.scris_de), 'la', i.scris_la)
  from public.incasari_zi i where i.space_id = p_space and i.zi = p_zi
$function$;
CREATE OR REPLACE FUNCTION public.incasari_pune(p_space text, p_zi date, p_incasari numeric, p_bonuri integer, p_nota text DEFAULT ''::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare azi date := (now() at time zone 'Europe/Bucharest')::date;
begin
  if not public.is_member() or not public.can_see_space(p_space) then raise exception 'Nu lucrezi la locația asta.'; end if;
  if p_zi is null or p_zi > azi then raise exception 'Ziua nu a venit încă.'; end if;
  if p_zi < azi - 1 and not public.vede_echipa() then raise exception 'Pentru zile mai vechi de ieri, vorbește cu responsabilul.'; end if;
  if p_incasari is null or p_incasari < 0 or p_bonuri is null or p_bonuri < 0 then raise exception 'Scrie încasările și numărul de bonuri.'; end if;
  if p_incasari > 0 and p_bonuri = 0 then raise exception 'Cu încasări, numărul de bonuri nu poate fi zero.'; end if;
  insert into public.incasari_zi (space_id, zi, incasari, bonuri, nota, scris_de)
  values (p_space, p_zi, p_incasari, p_bonuri, trim(coalesce(p_nota, '')), auth.uid())
  on conflict (space_id, zi) do update set incasari = excluded.incasari, bonuri = excluded.bonuri, nota = excluded.nota, scris_de = auth.uid(), scris_la = now();
end $function$;
drop function public.cifre_gesto(), horeca.cifre_gesto_la(uuid, timestamptz), public.loc_inchis(text, date), public.gv_ore_pune(jsonb), horeca.gv_ore_lipsa(uuid, timestamptz);
drop view horeca.v_incasari_incheiate, horeca.v_incasari;
drop table horeca.gesto_ore;
commit;
