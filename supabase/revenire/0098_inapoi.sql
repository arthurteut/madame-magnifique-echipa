-- Întoarcerea la dinainte de 0098. Întâi pagina (git revert pe main), apoi acest fișier. Comenzile, prețurile și avansurile rămân; se pierd orele-limită, cantitățile din plan și istoricul lor.
begin;
do $$ begin if exists (select 1 from pg_extension where extname = 'pg_cron') then perform cron.unschedule('b2b-ora-limita'); end if; end $$;
-- Funcțiile dinainte: aceleași înlocuiri ca în 0098, în sens invers.
do $$ declare d text; n text; x record; begin
  for x in select t.* from (values
    ('horeca.fabrica_plan(text,date)', 'join public.cmd_linii k on', 'join horeca.b2b_plan_linii k on'),
    ('horeca.cb2b_stare(bigint,timestamptz)', 'p_acum at time zone ''Europe/Bucharest'' >= c.zi - 1 + s.ora_limita', 'p_acum >= horeca.b2b_inchide_comanda(c.id)'),
    ('horeca.cb2b_comenzi(timestamptz)', 'when etapa = ''asteapta_productia'' and zi <= azi + 1 then', 'when etapa = ''asteapta_productia'' and (zi <= azi + 1 or exists (select 1 from public.cmd_linii q where q.comanda_id = b.id and q.stare = ''noua'' and q.tarzie)) then'),
    ('horeca.cb2b_comenzi(timestamptz)', 'when etapa = ''de_confirmat_client'' and cardinality(lipsa) > 0', 'when etapa = ''de_confirmat_client'' and exists (select 1 from horeca.b2b_scapate(b.id, p_acum)) then ''cere_tarziu'' when etapa = ''de_confirmat_client'' and cardinality(lipsa) > 0'),
    ('horeca.cb2b_stare(bigint,timestamptz)', 'or not (horeca.cb2b_avans(c.id)->>''ok'')::boolean then', 'or not (horeca.cb2b_avans(c.id)->>''ok'')::boolean or exists (select 1 from horeca.b2b_scapate(c.id, p_acum)) then'),
    ('horeca.cb2b_comenzi(timestamptz)', '''reconfirmare'', confirmat_amprenta <> horeca.cb2b_amprenta(id) and etapa = ''de_confirmat_client''', '''reconfirmare'', coalesce(confirmat_amprenta <> horeca.cb2b_amprenta(id), false) and etapa = ''de_confirmat_client'''),
    ('horeca.cb2b_comenzi(timestamptz)', '''etapa'', etapa,', '''etapa'', etapa, ''inchide_la'', horeca.b2b_inchide_comanda(s.id),'),
    ('horeca.cb2b_comenzi(timestamptz)', '''detalii'', l.detalii, ''raspuns'', l.raspuns)', '''detalii'', l.detalii, ''raspuns'', l.raspuns, ''ceruta'', l.cerere_refuzata)'),
    ('public.cb2b_ecran(timestamptz)', '''preturi'', (select', '''limite'', horeca.b2b_limite(), ''preturi'', (select'),
    ('public.cmd_salveaza(jsonb)', 'v_tarzie := public.cmd_tarzie(v_zi);', 'v_tarzie := case when v_fel = ''b2b'' then horeca.b2b_tarzie(p) else public.cmd_tarzie(v_zi) end;'),
    ('public.cmd_zi(date)', '''sectiile_mele'', to_jsonb(ale_mele)', '''limite_b2b'', case when birou then horeca.b2b_limite() else ''[]'' end, ''sectiile_mele'', to_jsonb(ale_mele)'),
    ('public.cmd_zi(date)', '''gata_la'', l.gata_la)', '''gata_la'', l.gata_la, ''in_plan'', case when l.stare = ''noua'' and l.tarzie then l.plan_cantitate end)'),
    ('public.cb2b_afla()', 'case when new.stare = ''refuzata'' then', 'case when new.stare = ''refuzata'' or new.cerere_refuzata is not null then')) t(f, vechi, nou) loop
    d := pg_get_functiondef(x.f::regprocedure); n := replace(d, x.nou, x.vechi); if n = d then raise exception '% s-a schimbat; verifică de mână.', x.f; end if; execute n; end loop; end $$;
drop trigger cmd_linie_b2b on public.cmd_linii; drop trigger cmd_linie_plan_urma on public.cmd_linii; drop trigger cmd_comanda_b2b_ora on public.cmd_comenzi; drop trigger cmd_comanda_b2b_plan on public.cmd_comenzi; drop trigger cmd_avans_b2b_plan on public.cmd_avansuri;
drop view horeca.b2b_plan_linii;
do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname in ('horeca','public') and p.proname in ('b2b_limita_la','b2b_inchis','b2b_inchide_comanda','b2b_scapate','b2b_tarzie','b2b_pune_in_plan','b2b_limite','b2b_semnale','cmd_linie_b2b','cmd_linie_plan_urma','cmd_comanda_b2b_ora','cmd_comanda_b2b_plan','cmd_avans_b2b_plan','cmd_limite_mele','cmd_limita_propune','cmd_limita_decide','cmd_limita_opreste','cmd_cere_tarziu') loop
    execute format('drop function %s', f); end loop; end $$;
alter table public.cmd_linii drop column plan_cantitate, drop column plan_detalii, drop column plan_la, drop column cerere_refuzata;
drop table public.cmd_plan_istoric; drop table public.cmd_limite_b2b;
commit;
