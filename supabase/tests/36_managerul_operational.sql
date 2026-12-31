-- Managerul operațional (0091): pași săriți și întârziați, abateri, urmărire până la închidere, escaladare, progres și acces. Rulează după 0091, pe o bază de probă. Date inventate, totul se dă înapoi la final.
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
-- după 0100, reminderul pleacă numai pentru pașii marcați critici
do $q$ begin if to_regclass('horeca.pasi_reminder') is not null then execute $i$ insert into horeca.pasi_reminder (organization_id, cheie, pas, critic) select pg_temp.o(), cheie, 'Verifică frigiderul', true from public.checklist_runs $i$; end if; end $q$;
insert into public.checklist_marks (run_id, idx, status, value, note, marked_by, at) select id, i, 'facut', '', '', pg_temp.u(14), pg_temp.t('2027-01-12 07:40') from public.checklist_runs, unnest(array[0, 2]) i;

-- 1. Pași săriți și întârziați
insert into rez (test, ok) select 'Înainte de termen, pasul sărit se vede, dar nu e întârziat', count(*) = 1 and bool_and(sarit and not intarziat and pas = 'Verifică frigiderul') from horeca.pasi_in_urma(pg_temp.o(), pg_temp.t('2027-01-12 07:50')) where space_id = 'porumbescu';
insert into rez (test, ok) select 'Înainte de termen nu pleacă niciun mesaj', horeca.memento_in_urma(pg_temp.o(), pg_temp.t('2027-01-12 07:50')) = 0;
insert into rez (test, ok) select 'La 16 minute după termen e întârziat', bool_and(intarziat) from horeca.pasi_in_urma(pg_temp.o(), pg_temp.t('2027-01-12 08:16')) where space_id = 'porumbescu';
insert into rez (test, ok) select 'Mementoul pleacă o dată', horeca.memento_in_urma(pg_temp.o(), pg_temp.t('2027-01-12 08:16')) = 1;
insert into rez (test, ok) values ('Merge la cine deschide, nu la toți', (select array_agg(user_id) = array[pg_temp.u(14)] from public.notifications));
insert into rez (test, ok) select 'A doua rulare nu trimite iar', horeca.memento_in_urma(pg_temp.o(), pg_temp.t('2027-01-12 08:21')) = 0;
insert into horeca.zile_program (organization_id, zi, locatie_id, stare, motiv) values (pg_temp.o(), '2027-01-12', 'PORUMBESCU', 'inchis', 'probă');
insert into rez (test, ok) select 'Locația închisă nu are pași în urmă', not exists (select 1 from horeca.pasi_in_urma(pg_temp.o(), pg_temp.t('2027-01-12 09:00')) where space_id = 'porumbescu');
delete from horeca.zile_program;

-- 2. Abateri repetate
insert into public.checklist_runs (cheie, title, space_id, day, steps, started_at, finished_at) select 'taskuri:V', 'Task-urile zilei · V', 'fructus', d, '[{"t":"Etichete"},{"t":"Podea"}]', d, d from unnest(array['2027-01-07','2027-01-08','2027-01-09']::date[]) d;
insert into public.checklist_marks (run_id, idx, status, value, note, marked_by, at) select id, 0, 'nefacut', '', 'lipsă etichete', pg_temp.u(15), day from public.checklist_runs where cheie = 'taskuri:V';
insert into rez (test, ok) select 'De trei ori „nu” și de trei ori sărit: două abateri, cu rolul lor', count(*) = 2 and bool_and(ori = 3 and rol = 'V') and array_agg(fel order by fel) = array['pas_nefacut', 'pas_sarit'] from horeca.abateri_repetate(pg_temp.o(), pg_temp.t('2027-01-12 09:00'));
insert into rez (test, ok) select '„Firma azi” vede numai pașii „nu”, ca înainte', horeca.gm_se_repeta(pg_temp.o(), pg_temp.t('2027-01-12 09:00')) = '[{"unde":"Fructus","fisa":"Task-urile zilei · V","pas":"Etichete","ori":3,"motiv":"lipsă etichete"}]'::jsonb or (horeca.gm_se_repeta(pg_temp.o(), pg_temp.t('2027-01-12 09:00')) -> 0 ->> 'pas' = 'Etichete' and jsonb_array_length(horeca.gm_se_repeta(pg_temp.o(), pg_temp.t('2027-01-12 09:00'))) = 1);

-- 3. Urmărire: deschis, fără termen, depășit, blocat, închis
insert into public.semnalari (space_id, user_id, text, status, created_at) values ('porumbescu', pg_temp.u(14), 'Vitrina nu mai răcește', 'deschisa', pg_temp.t('2027-01-10 09:00'));
insert into public.agenda_sarcini (rol, titlu, ritm, termen, pentru, space_id, activ) values ('EC', 'Trimite situația', 'o_data', '2027-01-11', pg_temp.u(20), 'birou', true);
insert into horeca.locatii (organization_id, id, nume, tip, portal_space_id, activa) values (pg_temp.o(), 'FIRMA', 'Firma', 'firma', 'birou', true);
create function pg_temp.dep(f text) returns boolean language sql as $$ select bool_or(depasit) from horeca.urmarire_deschise(pg_temp.o(), pg_temp.t('2027-01-12 17:50')) where fel = f $$;
insert into rez (test, ok) values ('Fără termen confirmat, semnalarea e deschisă, dar nu depășită', pg_temp.dep('semnalare') = false), ('Sarcina trecută de ziua ei e depășită', pg_temp.dep('sarcina'));
insert into horeca.parametri (organization_id, cod, valoare, valabil_de_la) values (pg_temp.o(), 'termen_ore.semnalare', 24, '2026-01-01');
insert into rez (test, ok) values ('Cu termen de 24 de ore, semnalarea veche e depășită', pg_temp.dep('semnalare'));
insert into rez (test, ok) select 'Mementoul de termen: RL-ul locului și EC, câte unul', horeca.memento_termene(pg_temp.o(), pg_temp.t('2027-01-12 11:00')) = 2;
insert into rez (test, ok) values ('Celălalt RL nu primește nimic', not exists (select 1 from public.notifications where user_id = pg_temp.u(13)));
insert into rez (test, ok) values ('Nimic la conducere pe loc', not exists (select 1 from public.notifications where user_id = pg_temp.u(11)));
insert into rez (test, ok) select 'Escaladare: trei locuri, trei rânduri', horeca.urmarire_escaladeaza(pg_temp.o(), pg_temp.t('2027-01-12 17:50')) = 3;
insert into rez (test, ok) values ('Rândurile așteaptă digestul de la 18:00, niciunul roșu', (select count(*) = 3 and count(distinct unitate) = 3 and bool_and(nivel = 'warning' and trimis_la is null) from horeca.semnale where motiv = 'urmarire'));
insert into rez (test, ok) select 'A doua oară nu mai e nimic nou', horeca.urmarire_escaladeaza(pg_temp.o(), pg_temp.t('2027-01-13 17:50')) = 0;
insert into rez (test, ok) select 'RL liber nu primește memento', horeca.e_liber(pg_temp.u(13), '2027-01-12') and not horeca.e_liber(pg_temp.u(12), '2027-01-12');
insert into public.shifts (user_id, space_id, day, starts, ends, fara_pontaj) values (pg_temp.u(13), 'fructus', '2027-01-12', '09:00', '12:00', true);
insert into rez (test, ok) values ('Trainingul nu e tură de lucru', horeca.e_liber(pg_temp.u(13), '2027-01-12'));

-- 4. Blocat: numai cine ține lucrul, cu motiv
select pg_temp.ca(14) \g /dev/null
insert into rez (test, ok) select 'Vânzătorul nu poate bloca lucrul responsabilului', pg_temp.pica(format('select public.urmarire_blocat(%L, %L, true, %L)', 'semnalare', id, 'nu vine piesa'), '42501') from public.semnalari;
select pg_temp.ca(12) \g /dev/null
insert into rez (test, ok) select 'Fără motiv nu se poate', pg_temp.pica(format('select public.urmarire_blocat(%L, %L, true, %L)', 'semnalare', id, ''), 'P0001') from public.semnalari;
select public.urmarire_blocat('semnalare', id::text, true, 'nu vine piesa'), public.urmarire_blocat('semnalare', id::text, true, 'nu vine piesa') from public.semnalari \g /dev/null
insert into rez (test, ok) values ('A doua apăsare nu scrie încă un rând', (select count(*) = 1 from horeca.urmarire_jurnal where fapta = 'blocat' and de = pg_temp.u(12)));
insert into rez (test, ok) select 'Blocat urcă o dată la conducere', horeca.urmarire_escaladeaza(pg_temp.o(), pg_temp.t('2027-01-13 17:50')) = 1 and horeca.urmarire_escaladeaza(pg_temp.o(), pg_temp.t('2027-01-14 17:50')) = 0;
insert into rez (test, ok) select 'Responsabilul își vede lucrul, cu motivul', public.urmarirea_mea() -> 'lucruri' @> '[{"fel":"semnalare","blocat":"nu vine piesa"}]';
select pg_temp.ca(13) \g /dev/null
insert into rez (test, ok) select 'Celălalt responsabil nu îl vede', not public.urmarirea_mea() -> 'lucruri' @> '[{"fel":"semnalare"}]';
select pg_temp.ca(11) \g /dev/null
insert into rez (test, ok) select 'Conducerea vede numai depășit sau blocat', (select bool_and((x ->> 'depasit')::boolean or x ->> 'blocat' is not null) from jsonb_array_elements(public.urmarirea_mea() -> 'lucruri') x);
update public.semnalari set status = 'rezolvata', rezolvat_la = now();
insert into rez (test, ok) values ('Închis la sursă, dispare de aici', pg_temp.dep('semnalare') is null);

-- 5. Închiderea de zi, dacă există: fără motiv și fără sumă la conducere
do $q$ begin if to_regprocedure('horeca.casa_deschise(uuid)') is null then
  create function horeca.casa_deschise(p_org uuid) returns table (fel text, id bigint, space_id text, zi date, rol text, deschis_la timestamptz, termen timestamptz, depasit boolean, lipsa text) language sql stable as $$ select 'pv', 7::bigint, 'porumbescu', '2027-01-11'::date, 'EC', now() - interval '3 days', now() - interval '1 day', true, 'motivul diferenței' $$; end if; end $q$;
insert into rez (test, ok) select 'PV-ul depășit ajunge în urmărire, la EC, numai cu locul și ziua', titlu = 'Proces-verbal la închiderea zilei 11.01' and rol = 'EC' and depasit from horeca.urmarire_deschise(pg_temp.o(), now()) where fel = 'casa_pv';

-- 6. Progres și acces
insert into rez (test, ok) select 'Rutina: fișa neterminată la termen nu e la timp', (horeca.progres_om(pg_temp.o(), pg_temp.u(14), pg_temp.t('2027-01-12 12:00')) -> 'rutina') = '{"facut":0,"total":1}'::jsonb;
insert into rez (test, ok) select 'Fără praguri, culoarea este de_stabilit; fără date, fara_date', horeca.progres_om(pg_temp.o(), pg_temp.u(14), pg_temp.t('2027-01-12 12:00')) ->> 'stare' = 'de_stabilit' and horeca.progres_om(pg_temp.o(), pg_temp.u(18), pg_temp.t('2027-01-12 12:00')) ->> 'stare' = 'fara_date';
update public.checklist_runs set finished_at = pg_temp.t('2027-01-12 07:55') where space_id = 'porumbescu';
insert into horeca.parametri (organization_id, cod, valoare, valabil_de_la) values (pg_temp.o(), 'progres_verde_pct', 90, '2026-01-01'), (pg_temp.o(), 'progres_galben_pct', 70, '2026-01-01');
insert into rez (test, ok) select 'Cu praguri, fișa la timp dă verde', horeca.progres_om(pg_temp.o(), pg_temp.u(14), pg_temp.t('2027-01-12 12:00')) ->> 'stare' = 'verde';
insert into horeca.zile_program (organization_id, zi, locatie_id, stare, motiv) values (pg_temp.o(), '2027-01-12', 'PORUMBESCU', 'inchis', 'probă');
insert into rez (test, ok) select 'Magazinul închis azi apare „inchis”', (select x ->> 'stare' = 'inchis' from jsonb_array_elements(horeca.progres_ansamblu(pg_temp.o(), pg_temp.t('2027-01-12 12:00'))) x where x ->> 'cod' = 'porumbescu');
insert into rez (test, ok) values ('Ansamblul conducerii nu are oameni', horeca.progres_ansamblu(pg_temp.o(), pg_temp.t('2027-01-12 12:00'))::text !~ 'Proba|user_id');
insert into rez (test, ok) select 'Echipa brutăriei: numai brutarul; a patiseriei: numai patiserul', array(select horeca.echipa_mea(pg_temp.u(16))) = array[pg_temp.u(18)] and array(select horeca.echipa_mea(pg_temp.u(17))) = array[pg_temp.u(19)];
insert into rez (test, ok) select 'Nici EC, AE, ADM, GM sau vânzătorul nu au echipă', not exists (select 1 from unnest(array[11, 14, 20, 21, 22]) k cross join lateral horeca.echipa_mea(pg_temp.u(k)));
set local role authenticated;
do $$ declare k int; begin
  foreach k in array array[11, 14, 18, 20, 21, 22] loop perform pg_temp.ca(k);
    insert into rez (test, ok) values ('Progresul echipei refuzat contului ' || k, pg_temp.pica('select public.progresul_echipei()', '42501')); end loop;
  foreach k in array array[12, 14, 16, 20, 21, 22] loop perform pg_temp.ca(k);
    insert into rez (test, ok) values ('Ansamblul refuzat contului ' || k, pg_temp.pica('select public.progresul_firmei()', '42501')), ('Progresul propriu merge la contul ' || k, public.progresul_meu() ? 'rutina'); end loop;
  perform pg_temp.ca(11); insert into rez (test, ok) values ('Conducerea vede ansamblul', jsonb_array_length(public.progresul_firmei()) = 7);
  insert into rez (test, ok) values ('Jurnalul nu se citește direct', pg_temp.pica('select * from horeca.urmarire_jurnal', '42501')), ('Motorul nu se cheamă de pe telefon', pg_temp.pica('select public.urmarire_la_ora()', '42501'));
end $$;
reset role;

-- 6b. Închiderea are o oră după program
insert into public.procedure_docs (procedure_code, role_code, space_id, title, body, source_file) values (null, null, 'fructus', 'Închidere', '', 'Procedura_Inchidere_Fructus_v1.pdf');
insert into public.shifts (user_id, space_id, day, starts, ends, closes) values (pg_temp.u(15), 'fructus', '2027-01-11', '10:00', '18:30', true);
insert into public.checklist_runs (cheie, doc_id, title, space_id, day, steps, due_at, started_at, finished_at) select 'doc:' || id, id, 'Închidere', 'fructus', '2027-01-11', '[{"t":"Oprește cuptorul"}]', pg_temp.t('2027-01-11 18:00'), pg_temp.t('2027-01-11 17:30'), null from public.procedure_docs where space_id = 'fructus';
insert into rez (test, ok) select 'La 30 de minute după program, închiderea nu e întârziată; la 61, da', not exists (select 1 from horeca.pasi_in_urma(pg_temp.o(), pg_temp.t('2027-01-11 18:30')) where space_id = 'fructus' and intarziat) and exists (select 1 from horeca.pasi_in_urma(pg_temp.o(), pg_temp.t('2027-01-11 19:01')) where space_id = 'fructus' and intarziat);
update public.checklist_runs set finished_at = pg_temp.t('2027-01-11 18:40') where title = 'Închidere';
insert into rez (test, ok) select 'Închisă la 40 de minute după program: la timp', horeca.progres_om(pg_temp.o(), pg_temp.u(15), pg_temp.t('2027-01-12 12:00')) -> 'rutina' = '{"facut":1,"total":1}'::jsonb;

-- 7. Oprit până la hotărârea conducerii; zgomotul la conducere se oprește numai cu parametru
delete from public.notifications; delete from public.notificari_trimise; delete from horeca.semnale; delete from horeca.zile_program;
update public.checklist_runs set finished_at = null;
select public.urmarire_la_ora(pg_temp.t('2027-01-12 17:50')) \g /dev/null
insert into rez (test, ok) values ('Nepornit: niciun mesaj, niciun semnal', not exists (select 1 from public.notifications) and not exists (select 1 from horeca.semnale));
insert into horeca.parametri (organization_id, cod, valoare, valabil_de_la) values (pg_temp.o(), 'urmarire_pornita', 1, '2026-01-01');
select public.urmarire_la_ora(pg_temp.t('2027-01-12 08:20')) \g /dev/null
insert into rez (test, ok) values ('Pornit: pleacă mementoul fișei', exists (select 1 from public.notifications where user_id = pg_temp.u(14)));
set local session_replication_role = origin;
delete from public.notifications;
insert into public.notifications (user_id, kind, title, body, url) values (pg_temp.u(11), 'pas_nefacut', 'x', '', '');
insert into horeca.parametri (organization_id, cod, valoare, valabil_de_la) values (pg_temp.o(), 'gm_fara_pasi', 1, '2026-01-01');
insert into public.notifications (user_id, kind, title, body, url) values (pg_temp.u(11), 'pas_nefacut', 'y', '', ''), (pg_temp.u(12), 'pas_nefacut', 'y', '', '');
insert into rez (test, ok) values ('Fără parametru conducerea primește pasul, cu parametru nu; responsabilul da', (select array_agg(title || user_id order by title, user_id) = array['x' || pg_temp.u(11), 'y' || pg_temp.u(12)] from public.notifications));

select n, test, ok from rez where ok is not true;
select count(*) filter (where ok) || ' din ' || count(*) as rezultat from rez;
rollback;
