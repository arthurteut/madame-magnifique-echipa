-- 0081 · Scoate modulul „Pâinea clienților, introdusă de brutărie”
-- Regula unică: orice comandă de client trece prin coordonatorul B2B. Modulul nu a fost pornit niciodată și nu a primit nicio comandă.
-- Rămân neatinse comenzile B2B ale biroului, comenzile magazinelor și ora-limită. Funcțiile comune pierd numai ramurile modulului;
-- dacă una nu mai e cea știută, migrarea se oprește fără urme. A doua aplicare nu schimbă nimic.
do $m$
declare x record; d text;
begin
  if to_regprocedure('public.cmd_paine()') is null then return; end if;
  if exists (select 1 from public.cmd_setari where paine_direct) then raise exception 'Modulul e pornit. Verifică întâi comenzile.'; end if;
  for x in select * from (values
    ('public.cmd_anuleaza(bigint, text)', 1, $v$is distinct from auth.uid() and not public.cmd_birou() and not (c.fel = 'b2b' and public.cmd_paine()) then raise$v$, $n$is distinct from auth.uid() and not public.cmd_birou() then raise$n$),
    ('public.cmd_anuleaza(bigint, text)', 2, $v$  if c.fel = 'b2b' and public.cmd_paine() then perform public.cmd_paine_verifica(p_id, null); end if;
  if length(trim($v$, $n$  if length(trim($n$),
    ('public.cmd_anuleaza(bigint, text)', 3, $v$'#/comenzi?zi=' || c.zi || '&v=foaie');
  if c.fel = 'b2b' and public.cmd_paine() then perform public.cmd_paine_anunta(p_id, 'comandă anulată'); end if;
end$v$, $n$'#/comenzi?zi=' || c.zi || '&v=foaie');
end$n$),
    ('public.cmd_salveaza(jsonb)', 1, $v$is distinct from auth.uid() and not public.cmd_birou() and not (c.fel = 'b2b' and public.cmd_paine()) then raise$v$, $n$is distinct from auth.uid() and not public.cmd_birou() then raise$n$),
    ('public.cmd_salveaza(jsonb)', 2, $v$  if v_fel = 'b2b' and public.cmd_paine() then perform public.cmd_paine_verifica(v_id, p);
  elsif v_fel = 'b2b' and not public.cmd_birou()$v$, $n$  if v_fel = 'b2b' and not public.cmd_birou()$n$),
    ('public.cmd_salveaza(jsonb)', 3, $v$telefon = case when c.created_by is distinct from auth.uid() and public.cmd_paine() then c.telefon else trim(coalesce(p ->> 'telefon', '')) end, avans$v$, $n$telefon = trim(coalesce(p ->> 'telefon', '')), avans$n$),
    ('public.cmd_salveaza(jsonb)', 4, $v$  if v_fel = 'b2b' and public.cmd_paine() and (nou or cardinality(atinse) > 0 or exists (select 1 from public.cmd_comenzi x where x.id = v_id
      and (x.zi, x.client_id, x.livrare, x.ora, x.tura, x.aviz_pe, x.nota, x.avans) is distinct from (c.zi, c.client_id, c.livrare, c.ora, c.tura, c.aviz_pe, c.nota, c.avans))) then
    perform public.cmd_paine_anunta(v_id, case when nou then 'comandă nouă' else 'comandă schimbată' end); end if;
  return v_id;$v$, $n$  return v_id;$n$),
    ('public.cmd_tine_minte_clientul()', 1, $v$trim(new.client_nume) = '' or public.cmd_paine() then return new;$v$, $n$trim(new.client_nume) = '' then return new;$n$),
    ('public.cmd_zi(date)', 1, $v$return case when public.cmd_paine() then '{"paine": "brutarie"}'::jsonb else '{}' end || jsonb_build_object('zi', p_zi,$v$, $n$return jsonb_build_object('zi', p_zi,$n$),
    ('public.cmd_zi(date)', 2, $v$'pot_schimba', (case when c.fel = 'b2b' and public.cmd_paine() then not exists (select 1 from public.cmd_linii x where x.comanda_id = c.id and x.sectie <> 'brutarie') else c.created_by = auth.uid() or birou end) and$v$, $n$'pot_schimba', (c.created_by = auth.uid() or birou) and$n$)) v(f, nr, vechi, nou) loop
    d := pg_get_functiondef(x.f::regprocedure);
    if (length(d) - length(replace(d, x.vechi, ''))) <> length(x.vechi) then raise exception '% nu mai e cea știută (bucata %). Nu am schimbat nimic.', x.f, x.nr; end if;
    execute replace(d, x.vechi, x.nou);
  end loop;
end $m$;

drop function if exists public.cmd_paine_anunta(bigint, text);
drop function if exists public.cmd_paine_verifica(bigint, jsonb);
drop function if exists public.cmd_paine();
alter table public.cmd_setari drop column if exists paine_direct, drop column if exists paine_afla;
