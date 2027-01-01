-- Întoarcerea lui 0106. Șterge checklistul, jurnalul de batch al brutăriei și abaterile; întâi se întoarce pagina. Jurnalul de croissant rămâne neatins. Conține drop: pe live se confirmă la Supabase.
begin;
create or replace function pg_temp.schimba(p_f regprocedure, p_vechi text, p_nou text) returns void language plpgsql as $f$
declare d text := pg_get_functiondef(p_f); begin if length(d) - length(replace(d, p_vechi, '')) <> length(p_vechi) then raise exception '% s-a schimbat între timp: %', p_f, p_vechi; end if; execute replace(d, p_vechi, p_nou); end $f$;
do $$ begin
  perform pg_temp.schimba('public.urmarire_la_ora(timestamptz)', ' perform horeca.cq_memento(o.id, p_acum);', '');
  perform pg_temp.schimba('horeca.lab_linii(text,date,date)', ' or horeca.cq_inceput(p_sectie, z.produs_id, z.zi)', '');
  perform pg_temp.schimba('horeca.lab_plan(text,date)', ' when zr.z is not null then ''zi'' when zr.m is not null then ''maia''', '');
  perform pg_temp.schimba('horeca.lab_plan(text,date)', ' when zr.z is not null then zr.z when zr.m is not null then zr.m', '');
  perform pg_temp.schimba('horeca.lab_plan(text,date)', '    cross join lateral (select case when not (x.v->>''inceput'')::boolean then horeca.cq_zi_rea(p_sectie, (x.v->>''produs_id'')::bigint, p_zi) end z, case when not (x.v->>''inceput'')::boolean then horeca.cq_maia(p_sectie, x.v->>''produs'') end m) zr
', '');
  perform pg_temp.schimba('horeca.lab_propune(text,date,text,numeric)', 'and not exists (select 1 from t where horeca.cq_zi_rea(p_sectie, t.produs_id, d::date) is not null) ', '');
  perform pg_temp.schimba('public.lab_muta(text,date,jsonb,date,text,boolean)', '    if horeca.cq_zi_rea(p_sectie, l.produs_id, p_in) is not null then raise exception ''%.'', horeca.cq_zi_rea(p_sectie, l.produs_id, p_in); end if;
', '');
  perform pg_temp.schimba('horeca.urmarire_deschise(uuid,timestamptz)', $n$  return query select 'lab_abatere', a.id::text, s.space_id, a.sectie, 'SP', null::uuid, left('Abatere de calitate: ' || a.unde, 120), a.deschisa_la, t.la, coalesce(p_acum >= t.la, false),
      (select case when x.fapta = 'blocat' then x.motiv end from horeca.urmarire_jurnal x where x.organization_id = p_org and x.fel = 'lab_abatere' and x.sursa_id = a.id::text and x.fapta in ('blocat', 'deblocat') order by x.id desc limit 1), '#/calitate?s=' || a.sectie
    from public.cq_abateri a join public.cmd_sectii s on s.cod = a.sectie cross join lateral (select horeca.termen_ore(p_org, 'lab_abatere', a.deschisa_la) la) t where a.organization_id = p_org and a.rezolvata_la is null;
$n$, '');
end $$;
drop trigger cq_croissant on public.croissant_batches;
do $$ declare f record; begin for f in select p.oid::regprocedure r from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname in ('public','horeca') and p.proname like 'cq\_%' and p.proname <> 'cq_jurnal_fix' loop execute format('drop function %s cascade', f.r); end loop; end $$;
drop table public.cq_verificari, public.cq_aparate, public.cq_puncte, public.cq_batch, public.cq_abateri, public.cq_jurnal;
drop function public.cq_jurnal_fix();
delete from horeca.limite_temperatura where tipar like 'cq:%';
delete from horeca.parametri where cod = 'termen_ore.lab_abatere';
alter table public.lab_proceduri drop column limite, drop column jurnal;
commit;
