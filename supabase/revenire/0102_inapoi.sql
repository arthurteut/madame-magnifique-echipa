-- Întoarcerea la dinainte de 0102. Întâi pagina (git revert pe main), apoi acest fișier. Se pierd bifele de curățenie și fișele scrise; rebutul rămâne, iar rândurile de degustare redevin rebut obișnuit.
begin;
do $$ declare d text; n text; x record; begin
  for x in select * from (values
    ('public.mesaj_trimite(jsonb)', $q$'căzut', 'rupt', 'degustare') then$q$, $q$'căzut', 'rupt') then$q$),
    ('horeca.gm_rebut(uuid,timestamptz)', $q$where b.motiv <> 'degustare' and b.zi = $q$, $q$where b.zi = $q$),
    ('horeca.rebut_estimat(uuid,date,date)', $q$where r.motiv <> 'degustare' and r.zi between p_de and p_la$q$, $q$where r.zi between p_de and p_la$q$)) v(f, nou, vechi) where to_regprocedure(f) is not null loop
    d := pg_get_functiondef(x.f::regprocedure); n := replace(d, x.nou, x.vechi); if n = d then raise exception '% s-a schimbat; verifică de mână.', x.f; end if; execute n; end loop;
  for x in select p.oid::regprocedure f from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname in ('horeca','public') and p.proname like 'fm\_%' loop execute format('drop function %s', x.f); end loop; end $$;
drop table horeca.fm_linii, horeca.fm_numaratori, horeca.fm_produse, horeca.fm_bife, horeca.fm_zone, horeca.fm_puncte;
commit;
