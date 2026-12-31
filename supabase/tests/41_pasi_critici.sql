-- Pașii critici (0100): reminderul pleacă numai pentru pașii marcați, înainte și după termen; restul se urmărește la fel. Rulează după 0100, pe o bază de probă. Date inventate, totul se dă înapoi la final.
\set ON_ERROR_STOP on
\pset footer off
begin;
set local session_replication_role = replica;
create temp table rez (n serial, test text, ok boolean); grant all on rez to authenticated, anon; grant all on sequence rez_n_seq to authenticated, anon;
create function pg_temp.o() returns uuid language sql as $$ select '36000000-0000-0000-0000-000000000001'::uuid $$;
create function pg_temp.u(k int) returns uuid language sql as $$ select ('36000000-0000-0000-0000-0000000000' || k)::uuid $$;
create function pg_temp.pica(q text, cod text) returns boolean language plpgsql as $$ begin execute q; return false; exception when others then return sqlstate = cod; end $$;
create function pg_temp.ca(k int) returns void language sql as $$ select set_config('request.jwt.claim.sub', pg_temp.u(k)::text, true), set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(k), 'role', 'authenticated')::text, true) $$;
create function pg_temp.t(z text) returns timestamptz language sql as $$ select z::timestamp at time zone 'Europe/Bucharest' $$;
delete from horeca.organizations; delete from horeca.locatii; update public.profiles set active = false;
delete from public.shifts; delete from public.clockings; delete from public.checklist_runs; delete from public.checklist_marks; delete from public.semnalari; delete from public.agenda_sarcini; delete from public.agenda_bife; delete from public.space_hours; delete from horeca.zile_program; delete from horeca.parametri; delete from public.procedure_docs where space_id is not null; delete from public.notifications; delete from public.notificari_trimise; delete from public.cmd_sectii_oameni; delete from public.std_verificari;
insert into horeca.organizations (id, slug, nume, activa) values (pg_temp.o(), 'madame-magnifique', 'Proba', true);
insert into horeca.locatii (organization_id, id, nume, tip, portal_space_id, activa) values (pg_temp.o(), 'PORUMBESCU', 'Porumbescu', 'magazin', 'porumbescu', true), (pg_temp.o(), 'FRUCTUS', 'Fructus', 'magazin', 'fructus', true), (pg_temp.o(), 'DUMBRAVITA', 'Dumbrăvița', 'magazin', 'dumbravita', true), (pg_temp.o(), 'LAB-PECIU', 'Peciu', 'laborator', 'peciu-nou', true), (pg_temp.o(), 'LAB-FRUCTUS', 'Lab Fructus', 'laborator', 'laborator-fructus', true);
insert into public.space_hours (space_id, weekday, opens, closes) select s, d, '08:00', '18:00' from unnest(array['porumbescu','fructus','dumbravita']) s, generate_series(1, 7) d;
insert into auth.users (id, email) select pg_temp.u(k), 'p' || k || '@x' from generate_series(11, 22) k;
insert into public.profiles (user_id, username, full_name, role_code, active) select pg_temp.u(k), 'p' || k, n, r, true from (values (11,'Gina Proba','GM'),(12,'Radu Proba','RL'),(13,'Rodica Proba','RL'),(14,'Vera Proba','V'),(15,'Vlad Proba','V'),(16,'Sorin Proba','SP'),(17,'Silvia Proba','SP'),(18,'Bogdan Proba','BRT'),(19,'Paul Proba','PPT'),(20,'Ema Proba','EC'),(21,'Ada Proba','AE'),(22,'Mara Proba','ADM')) x(k, n, r);
insert into public.profile_spaces (user_id, space_id) values (pg_temp.u(12), 'porumbescu'), (pg_temp.u(13), 'fructus');
insert into public.cmd_sectii_oameni (user_id, sectie) values (pg_temp.u(16), 'brutarie'), (pg_temp.u(17), 'patiserie');
insert into horeca.organization_members (organization_id, user_id, rol) values (pg_temp.o(), pg_temp.u(11), 'owner');
insert into public.procedure_docs (procedure_code, role_code, space_id, title, body, source_file) values (null, null, 'porumbescu', 'Deschidere', '', 'Procedura_Deschidere_Porumbescu_v3.pdf');
-- marți, 12 ianuarie 2027: Vera deschide la Porumbescu, Vlad e la Fructus
insert into public.shifts (user_id, space_id, day, starts, ends, opens) values (pg_temp.u(14), 'porumbescu', '2027-01-12', '07:30', '15:30', true), (pg_temp.u(12), 'porumbescu', '2027-01-12', '09:00', '17:00', false), (pg_temp.u(15), 'fructus', '2027-01-12', '08:00', '16:00', false), (pg_temp.u(13), 'fructus', '2027-01-11', '08:00', '16:00', false);
insert into public.clockings (user_id, space_id, clock_in) values (pg_temp.u(14), 'porumbescu', pg_temp.t('2027-01-12 07:25')), (pg_temp.u(12), 'porumbescu', pg_temp.t('2027-01-12 08:10'));
insert into public.checklist_runs (cheie, doc_id, title, space_id, day, steps, due_at, started_at) select 'doc:' || id, id, 'Deschidere', 'porumbescu', '2027-01-12', '[{"t":"Aprinde vitrina"},{"t":"Verifică frigiderul"},{"t":"Pornește cuptorul"}]', pg_temp.t('2027-01-12 08:00'), pg_temp.t('2027-01-12 07:30') from public.procedure_docs where space_id = 'porumbescu';
insert into public.checklist_marks (run_id, idx, status, value, note, marked_by, at) select id, i, 'facut', '', '', pg_temp.u(14), pg_temp.t('2027-01-12 07:40') from public.checklist_runs, unnest(array[0, 2]) i;

delete from public.checklist_marks; delete from horeca.pasi_reminder;
create function pg_temp.k() returns text language sql as $$ select cheie from public.checklist_runs limit 1 $$;

insert into rez (test, ok) select 'Fără listă nu sună nimic, nici înainte, nici după termen', horeca.alerte_memento(pg_temp.o(), pg_temp.t('2027-01-12 07:55')) = 0 and horeca.memento_in_urma(pg_temp.o(), pg_temp.t('2027-01-12 08:16')) = 0;
insert into rez (test, ok) select 'Pașii rămân în urmărire, toți trei', count(*) = 3 and bool_and(intarziat) from horeca.pasi_in_urma(pg_temp.o(), pg_temp.t('2027-01-12 08:16')) where space_id = 'porumbescu';
insert into horeca.pasi_reminder (organization_id, cheie, pas, critic) values (pg_temp.o(), pg_temp.k(), 'Verifică frigiderul', true), (pg_temp.o(), pg_temp.k(), 'Aprinde vitrina', false);
insert into rez (test, ok) select 'Înainte de termen sună pasul critic', horeca.alerte_memento(pg_temp.o(), pg_temp.t('2027-01-12 07:55')) = 1;
insert into rez (test, ok) select 'Mesajul numește pasul critic și nu numără restul', count(*) = 1 and bool_and(user_id = pg_temp.u(14) and body = 'Urmează: „Verifică frigiderul”.') from public.notifications;
insert into rez (test, ok) select 'După termen sună o dată, numai pentru pasul critic', horeca.memento_in_urma(pg_temp.o(), pg_temp.t('2027-01-12 08:16')) = 1 and horeca.memento_in_urma(pg_temp.o(), pg_temp.t('2027-01-12 08:21')) = 0;
insert into rez (test, ok) select 'Și după termen numără un singur pas', count(*) = 1 from public.notifications where title like '%un pas așteaptă%' and body like '%Verifică frigiderul%';
delete from public.notifications; delete from public.notificari_trimise;
insert into public.checklist_marks (run_id, idx, status, value, note, marked_by, at) select id, 1, 'facut', '', '', pg_temp.u(14), pg_temp.t('2027-01-12 07:50') from public.checklist_runs;
insert into rez (test, ok) select 'Pasul critic e făcut: nu sună, chiar dacă restul nu e gata', horeca.alerte_memento(pg_temp.o(), pg_temp.t('2027-01-12 07:55')) = 0 and horeca.memento_in_urma(pg_temp.o(), pg_temp.t('2027-01-12 08:16')) = 0;
delete from public.checklist_marks; update horeca.pasi_reminder set pas = 'Verifică frigiderul mare' where critic;
insert into rez (test, ok) select 'Textul schimbat în procedură face pasul de stabilit', horeca.memento_in_urma(pg_temp.o(), pg_temp.t('2027-01-12 08:16')) = 0;
insert into rez (test, ok) values ('Tabela nu se citește din aplicație', not has_table_privilege('authenticated', 'horeca.pasi_reminder', 'select') and not has_function_privilege('authenticated', 'horeca.pas_critic(uuid,text,text)', 'execute'));

select n, test, ok from rez where ok is not true;
select count(*) filter (where ok) || ' din ' || count(*) as rezultat from rez;
rollback;
