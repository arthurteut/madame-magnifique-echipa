-- 0084: comanda unui client, luată în magazin. Vânzătorul spune prețul și încasează avansul la casă; în portal răspunde numai la „Ai luat avans de 20%?”.
-- Comanda pleacă la secții și cu Da, și cu Nu; la Nu, motivul este obligatoriu. Fără total și fără sumă în portal. Nu depinde de 0073.
-- Se aplică înaintea paginii. Pagina veche merge în continuare: comanda ei rămâne fără răspuns, nu este refuzată. Coloana veche cmd_comenzi.avans rămâne numai pentru comenzile vechi.
begin;
alter table public.cmd_comenzi add column avans_luat boolean, add column avans_motiv text not null default '' check (length(avans_motiv) <= 300),
  add column avans_de uuid, add column avans_la timestamptz;

-- Cine și când a răspuns. Se scrie numai când răspunsul se schimbă, deci o altă schimbare a comenzii nu trece răspunsul pe numele altcuiva.
create function public.cmd_avans_raspuns() returns trigger language plpgsql security definer set search_path to '' as $f$
begin
  if new.fel <> 'client' then new.avans_luat := null; end if;
  new.avans_motiv := case when new.avans_luat = false then trim(coalesce(new.avans_motiv, '')) else '' end;
  if new.avans_luat = false and new.avans_motiv = '' then raise exception 'Scrie de ce nu ai luat avans.'; end if;
  if tg_op = 'INSERT' or (new.avans_luat, new.avans_motiv) is distinct from (old.avans_luat, old.avans_motiv) then
    new.avans_de := case when new.avans_luat is not null then auth.uid() end; new.avans_la := case when new.avans_luat is not null then now() end; end if;
  return new;
end $f$;
create trigger cmd_avans_raspuns before insert or update on public.cmd_comenzi for each row execute function public.cmd_avans_raspuns();
revoke all on function public.cmd_avans_raspuns() from public, anon, authenticated;

-- Salvarea primește răspunsul; dacă nu vine (schimbarea rapidă a cantității), rămâne cel dinainte, la fel și suma veche. Citirea zilei îl arată cui vede și telefonul clientului. Orice nepotrivire oprește migrarea.
do $$ declare x record; d text; n text; begin
  for x in select * from (values
    ('public.cmd_salveaza(jsonb)', 'telefon, avans, space_id', 'telefon, avans, avans_luat, avans_motiv, space_id'),
    ('public.cmd_salveaza(jsonb)', 'nullif(p ->> ''avans'', '''')::numeric, v_space', 'nullif(p ->> ''avans'', '''')::numeric, (p ->> ''avans_luat'')::boolean, coalesce(p ->> ''avans_motiv'', ''''), v_space'),
    ('public.cmd_salveaza(jsonb)', 'avans = nullif(p ->> ''avans'', '''')::numeric,', 'avans = case when p ? ''avans'' then nullif(p ->> ''avans'', '''')::numeric else avans end, avans_luat = case when p ? ''avans_luat'' then (p ->> ''avans_luat'')::boolean else avans_luat end, avans_motiv = case when p ? ''avans_luat'' then coalesce(p ->> ''avans_motiv'', '''') else avans_motiv end,'),
    ('public.cmd_zi(date)', '''avans'', c.avans,', '''avans'', c.avans, ''avans_raspuns'', case when c.avans_luat is not null and (birou or c.created_by = auth.uid() or (c.space_id is not null and public.can_see_space(c.space_id) and cardinality(ale_mele) = 0)) then jsonb_build_object(''luat'', c.avans_luat, ''motiv'', c.avans_motiv, ''de'', public.nume_om(c.avans_de), ''la'', c.avans_la) end,')) v(f, vechi, nou) loop
    d := pg_get_functiondef(x.f::regprocedure); n := replace(d, x.vechi, x.nou);
    if n = d then raise exception '% s-a schimbat; verifică de mână.', x.f; end if; execute n; end loop; end $$;
commit;
