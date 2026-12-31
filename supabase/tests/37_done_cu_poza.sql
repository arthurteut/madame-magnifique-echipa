-- Done cu poză (0092). Rulează după 0092, pe o bază de probă. Date inventate, totul se dă înapoi la final.
\set ON_ERROR_STOP on
\pset footer off
begin;
set local session_replication_role = replica;
create temp table rez (n serial, test text, ok boolean); grant all on rez to authenticated; grant all on sequence rez_n_seq to authenticated;
create temp table ctx (run bigint, ag bigint, agm bigint); grant all on ctx to authenticated;
create function pg_temp.u(k int) returns uuid language sql as $$ select ('37000000-0000-0000-0000-0000000000' || k)::uuid $$;
create function pg_temp.pica(q text, m text) returns boolean language plpgsql as $$ begin execute q; return false; exception when others then return sqlerrm like m; end $$;
create function pg_temp.ca(k int) returns void language sql as $$ select set_config('request.jwt.claim.sub', pg_temp.u(k)::text, true), set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(k), 'role', 'authenticated')::text, true) $$;
delete from horeca.parametri where cod = 'poza_obligatorie'; delete from public.agenda_sarcini;
insert into horeca.organizations (id, slug, nume, activa) select '37000000-0000-0000-0000-000000000001', 'proba-poza', 'Proba', true where public.cmag_org() is null;
insert into horeca.locatii (organization_id, id, nume, tip, portal_space_id, activa) select '37000000-0000-0000-0000-000000000001', 'PORUMBESCU', 'Porumbescu', 'magazin', 'porumbescu', true where public.cmag_org() is null;
insert into auth.users (id, email) select pg_temp.u(k), 'q' || k || '@x' from generate_series(11, 13) k;
insert into public.profiles (user_id, username, full_name, role_code, active) values (pg_temp.u(11), 'q11', 'Vera Proba', 'V', true), (pg_temp.u(12), 'q12', 'Vlad Proba', 'V', true), (pg_temp.u(13), 'q13', 'Radu Proba', 'RL', true);
insert into public.profile_spaces (user_id, space_id) values (pg_temp.u(13), 'porumbescu');
insert into public.clockings (user_id, space_id, clock_in) select pg_temp.u(k), 'porumbescu', now() - interval '1 minute' from generate_series(11, 13) k;
with r as (insert into public.checklist_runs (cheie, title, space_id, day, steps, started_at) values ('proba-poza', 'Deschidere', 'porumbescu', (now() at time zone 'Europe/Bucharest')::date,
  '[{"t":"Aprinde lumina"},{"t":"Facem poza vitrinei."},{"t":"Trimitem pozele cu încasările."},{"t":"Evaluăm și pozăm produsele."}]', now()) returning id),
a as (insert into public.agenda_sarcini (titlu, rol, ritm, tinta, activ, space_id) values ('Trimitem poză cu vitrina', 'RL', 'zilnic', 1, true, 'porumbescu') returning id),
b as (insert into public.agenda_sarcini (titlu, rol, ritm, tinta, activ, space_id) values ('Verificăm stocul', 'RL', 'zilnic', 1, true, 'porumbescu') returning id)
insert into ctx select r.id, a.id, b.id from r, a, b;
do $$ begin if not exists (select 1 from information_schema.columns where table_schema = 'storage' and table_name = 'objects' and column_name = 'created_at') then alter table storage.objects add column created_at timestamptz default now(); end if; end $$;   -- baza de probă are o stocare redusă
insert into storage.objects (bucket_id, name, owner, created_at) values ('standarde', 'pasi/porumbescu/buna.jpg', pg_temp.u(11), now()), ('standarde', 'pasi/porumbescu/veche.jpg', pg_temp.u(11), now() - interval '2 days'), ('standarde', 'pasi/fructus/altundeva.jpg', pg_temp.u(11), now()),
  ('standarde', 'pasi/porumbescu/colega.jpg', pg_temp.u(12), now()), ('standarde', 'pasi/porumbescu/rl.jpg', pg_temp.u(13), now());
set local session_replication_role = origin;
create function pg_temp.bif(i int, p text default '') returns text language sql as $$ select format('insert into public.checklist_marks (run_id, idx, status, poza, marked_by) values (%s, %s, ''facut'', %L, auth.uid())', (select run from ctx), i, p) $$;

set local role authenticated; select pg_temp.ca(11) \g /dev/null
insert into rez (test, ok) select 'Oprit: niciun pas nu cere poză', public.pasi_cu_poza(array['Facem poza vitrinei.']) = '{}';
savepoint s; select pg_temp.bif(1) \gexec
insert into rez (test, ok) select 'Oprit: bifa merge ca azi', exists (select 1 from public.checklist_marks where idx = 1 and run_id = (select run from ctx));
reset role; delete from public.checklist_marks where run_id = (select run from ctx);
insert into horeca.parametri (organization_id, cod, valoare, valabil_de_la) select id, 'poza_obligatorie', 1, '2026-01-01' from horeca.organizations where id = public.cmag_org();
set local role authenticated;
insert into rez (test, ok) select 'Pornit: numai pașii de vitrină și produse', public.pasi_cu_poza(array['Aprinde lumina', 'Facem poza vitrinei.', 'Trimitem pozele cu încasările.', 'Evaluăm și pozăm produsele.', 'Trimitem poză cu vitrina']) @> array['Facem poza vitrinei.', 'Evaluăm și pozăm produsele.', 'Trimitem poză cu vitrina'] and cardinality(public.pasi_cu_poza(array['Aprinde lumina', 'Trimitem pozele cu încasările.'])) = 0;
insert into rez (test, ok) select 'Fără poză, Done este refuzat', pg_temp.pica(pg_temp.bif(1), '%cere o poză%');
insert into rez (test, ok) select 'O cale inventată este refuzată', pg_temp.pica(pg_temp.bif(1, 'pasi/porumbescu/inventata.jpg'), '%cere o poză%');
insert into rez (test, ok) select 'O poză veche este refuzată', pg_temp.pica(pg_temp.bif(1, 'pasi/porumbescu/veche.jpg'), '%cere o poză%');
insert into rez (test, ok) select 'Poza altui magazin este refuzată', pg_temp.pica(pg_temp.bif(1, 'pasi/fructus/altundeva.jpg'), '%cere o poză%');
insert into rez (test, ok) select 'Poza colegei este refuzată', pg_temp.pica(pg_temp.bif(1, 'pasi/porumbescu/colega.jpg'), '%cere o poză%');
select pg_temp.bif(1, 'pasi/porumbescu/buna.jpg') \gexec
insert into rez (test, ok) select 'Cu poza de azi, Done trece', exists (select 1 from public.checklist_marks where idx = 1 and poza <> '' and run_id = (select run from ctx));
select pg_temp.bif(0) \gexec
select pg_temp.bif(2) \gexec
insert into rez (test, ok) select 'Pașii fără poză merg ca azi', count(*) = 3 from public.checklist_marks where run_id = (select run from ctx);
insert into public.checklist_marks (run_id, idx, status, note, marked_by) select run, 3, 'nefacut', 'Telefon descărcat', auth.uid() from ctx;
insert into rez (test, ok) select '„!” cu motiv merge fără poză', exists (select 1 from public.checklist_marks where idx = 3 and status = 'nefacut' and run_id = (select run from ctx));
select pg_temp.ca(13) \g /dev/null
insert into rez (test, ok) select 'Agenda: fără poză este refuzată', pg_temp.pica(format('select public.agenda_bifeaza(%s, ''porumbescu'', true, '''')', ag), '%cere o poză%') from ctx;
insert into rez (test, ok) select 'Agenda: și pe drumul responsabilului', pg_temp.pica(format('select public.rl_done(%s, ''porumbescu'')', ag), '%cere o poză%') from ctx;
select public.agenda_gata_cu_poza(ag, 'porumbescu', 'pasi/porumbescu/rl.jpg') from ctx \g /dev/null
select public.agenda_bifeaza(ag, 'porumbescu', true, 'notă târzie') from ctx \g /dev/null
select public.rl_done(agm, 'porumbescu') from ctx \g /dev/null
reset role;
insert into rez (test, ok) select 'Agenda: cu poză trece, iar nota păstrează poza', b.poza = 'pasi/porumbescu/rl.jpg' and b.nota = 'notă târzie' from public.agenda_bife b, ctx where b.sarcina_id = ctx.ag;
insert into rez (test, ok) select 'Agenda: restul sarcinilor merg ca azi', exists (select 1 from public.agenda_bife b, ctx where b.sarcina_id = ctx.agm and b.poza = '');
select pg_temp.ca(11) \g /dev/null
insert into rez (test, ok) select 'Un vânzător nu bifează agenda responsabilului', pg_temp.pica(format('select public.agenda_gata_cu_poza(%s, ''porumbescu'', ''pasi/porumbescu/buna.jpg'')', ag), '%bifează%') from ctx;
insert into rez (test, ok) values ('Anonimul nu are drept', not has_function_privilege('anon', 'public.pasi_cu_poza(text[])', 'execute') and not has_function_privilege('anon', 'public.agenda_gata_cu_poza(bigint,text,text)', 'execute'));
select * from rez where not ok; select count(*) filter (where ok) || ' din ' || count(*) as rezultat from rez;
rollback;
