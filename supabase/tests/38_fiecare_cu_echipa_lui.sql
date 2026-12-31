-- Fiecare cu echipa lui (0093). Rulează după 0093, pe o bază de probă. Date inventate, totul se dă înapoi la final.
\set ON_ERROR_STOP on
\pset footer off
begin;
set local session_replication_role = replica;
create temp table rez (n serial, test text, ok boolean); grant all on rez to authenticated; grant all on sequence rez_n_seq to authenticated;
create function pg_temp.u(k int) returns uuid language sql as $$ select ('38000000-0000-0000-0000-0000000000' || k)::uuid $$;
create function pg_temp.pica(q text) returns boolean language plpgsql as $$ begin execute q; return false; exception when others then return true; end $$;
create function pg_temp.ca(k int) returns void language sql as $$ select set_config('request.jwt.claim.sub', pg_temp.u(k)::text, true), set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(k), 'role', 'authenticated')::text, true) $$;
create function pg_temp.azi() returns date language sql as $$ select (now() at time zone 'Europe/Bucharest')::date $$;
update public.profiles set active = false; delete from public.shifts; delete from public.clockings; delete from public.checklist_marks; delete from public.checklist_runs; delete from public.cmd_sectii_oameni; delete from public.activitate;
insert into auth.users (id, email) select pg_temp.u(k), 'r' || k || '@x' from generate_series(11, 22) k;
insert into public.profiles (user_id, username, full_name, role_code, active) select pg_temp.u(k), 'r' || k, 'Proba ' || k, r, true from (values (11,'GM'),(12,'RL'),(13,'RL'),(14,'V'),(15,'V'),(16,'PP + B'),(17,'SP'),(18,'SP'),(19,'BRT'),(20,'PPT'),(21,'LOG'),(22,'EC')) x(k, r);
insert into public.profile_spaces (user_id, space_id) values (pg_temp.u(12), 'porumbescu'), (pg_temp.u(13), 'fructus');
insert into public.cmd_sectii_oameni (user_id, sectie) values (pg_temp.u(17), 'brutarie'), (pg_temp.u(18), 'patiserie');
-- 14 lucrează la Porumbescu, 15 la Fructus, 16 (artizan) la amândouă; trainingul comun e la Porumbescu
insert into public.shifts (user_id, space_id, day, starts, ends, fara_pontaj) values (pg_temp.u(14), 'porumbescu', pg_temp.azi(), '07:00', '15:00', false), (pg_temp.u(15), 'fructus', pg_temp.azi() - 1, '07:00', '15:00', false), (pg_temp.u(15), 'porumbescu', pg_temp.azi() - 3, '10:00', '12:00', true),
  (pg_temp.u(16), 'porumbescu', pg_temp.azi() - 2, '07:00', '15:00', false), (pg_temp.u(16), 'fructus', pg_temp.azi(), '07:00', '15:00', false);
insert into public.clockings (user_id, space_id, clock_in, clock_out) values (pg_temp.u(14), 'porumbescu', now() - interval '1 minute', null), (pg_temp.u(15), 'fructus', now() - interval '1 day', now() - interval '20 hours'), (pg_temp.u(19), 'peciu-nou', now() - interval '1 day', now() - interval '20 hours'), (pg_temp.u(20), 'peciu-nou', now() - interval '1 day', now() - interval '20 hours');
insert into public.checklist_runs (cheie, title, space_id, day, steps, started_at) select 'proba', 'Fișă ' || s || z, s, pg_temp.azi() - z, '[{"t":"Pas"},{"t":"Alt pas"}]', now() from unnest(array['porumbescu','fructus','dumbravita']) s, generate_series(0, 2) z;
insert into public.checklist_marks (run_id, idx, status, marked_by) select id, 0, 'facut', pg_temp.u(15) from public.checklist_runs;
insert into public.activitate (user_id, space_id, fel, text, url) values (pg_temp.u(14), 'porumbescu', 'proba', 'a', ''), (pg_temp.u(15), 'fructus', 'proba', 'b', ''), (pg_temp.u(19), 'peciu-nou', 'proba', 'c', ''), (pg_temp.u(20), 'peciu-nou', 'proba', 'd', '');
set local session_replication_role = origin;
create temp table asteptat (k int, fise int, bife int, oameni int); grant all on asteptat to authenticated;
-- fișele: 3 magazine × 3 zile; omul aflat acum în tură (14) vede și fișa de ieri
insert into asteptat values (11, 9, 9, (select count(*) from public.profiles)), (12, 3, 3, 3), (13, 3, 3, 3), (14, 2, 2, 1), (15, 1, 1, 1), (16, 2, 2, 1), (17, 0, 0, 2), (18, 0, 0, 2), (19, 0, 0, 1), (20, 0, 0, 1), (21, 0, 0, 1), (22, 0, 0, 1);
do $$ declare a record; f int; b int; o int; begin
  for a in select * from asteptat loop
    perform pg_temp.ca(a.k); set local role authenticated;
    select count(*) into f from public.checklist_runs; select count(*) into b from public.checklist_marks; select count(*) into o from public.echipa_mea();
    insert into rez (test, ok) values (format('Contul %s: fișe %s/%s, bife %s/%s, oameni %s/%s', a.k, f, a.fise, b, a.bife, o, a.oameni), (f, b, o) = (a.fise, a.bife, a.oameni));
    reset role;
  end loop; end $$;

set local role authenticated;
select pg_temp.ca(14) \g /dev/null
insert into rez (test, ok) select 'În tură: vede ce a bifat colegul și bifează mai departe', exists (select 1 from public.checklist_marks m join public.checklist_runs r on r.id = m.run_id where r.day = pg_temp.azi() and m.marked_by <> auth.uid());
insert into public.checklist_marks (run_id, idx, status, marked_by) select id, 1, 'facut', auth.uid() from public.checklist_runs where space_id = 'porumbescu' and day = pg_temp.azi();
insert into rez (test, ok) select 'Bifa lui a intrat', count(*) = 1 from public.checklist_marks where marked_by = auth.uid();
with x as (insert into public.checklist_runs (cheie, title, space_id, day, steps) values ('proba-noua', 'Nouă', 'porumbescu', pg_temp.azi(), '[{"t":"Pas"}]') returning id) insert into rez (test, ok) select 'Pornește o fișă și o citește înapoi', count(*) = 1 from x;
insert into rez (test, ok) values ('Nu vede progresul colegei', pg_temp.pica(format('select public.joc_om(%L)', pg_temp.u(15))));
select pg_temp.ca(12) \g /dev/null
insert into rez (test, ok) select 'RL: conduce vânzătoarea și artizanul lui, nu pe cei din alt magazin', public.conduce_omul(pg_temp.u(14)) and public.conduce_omul(pg_temp.u(16)) and not public.conduce_omul(pg_temp.u(15)) and not public.conduce_omul(pg_temp.u(13));
insert into rez (test, ok) values ('RL: progresul omului lui se deschide, al altuia nu', public.joc_om(pg_temp.u(14)) is not null and pg_temp.pica(format('select public.joc_om(%L)', pg_temp.u(15))));
insert into rez (test, ok) select 'RL: pontajul magazinului lui, nu și al altuia', count(*) = 1 and bool_and(space_id = 'porumbescu') from public.clockings;
insert into rez (test, ok) values ('RL: tabloul altui magazin nu are oamenii lui', not exists (select 1 from jsonb_array_elements(public.joc_echipa('porumbescu') -> 'oameni') x where x ->> 'user_id' = pg_temp.u(15)::text));
insert into rez (test, ok) values ('RL: numai nota magazinului lui', jsonb_array_length(public.joc_locatii()) = 1);
insert into rez (test, ok) values ('RL: activitatea echipei lui', (select count(*) = 1 from jsonb_array_elements(public.activitate_echipa(null) -> 'randuri')));
insert into rez (test, ok) values ('RL: raportul de pontaj merge și nu are alt magazin', not public.pontaj_raport(pg_temp.azi() - 5, pg_temp.azi()) -> 'randuri' @> '[{"u":"38000000-0000-0000-0000-000000000015"}]');
insert into rez (test, ok) select 'RL: orarul rămâne vizibil pe toate locațiile', count(*) = 5 from public.shifts;
select pg_temp.ca(17) \g /dev/null
insert into rez (test, ok) select 'SP: numai secția lui, din același laborator', public.conduce_omul(pg_temp.u(19)) and not public.conduce_omul(pg_temp.u(20));
insert into rez (test, ok) select 'SP: pontajul secției lui', count(*) = 1 and bool_and(user_id = pg_temp.u(19)) from public.clockings;
insert into rez (test, ok) values ('SP: activitatea secției lui', (select count(*) = 1 from jsonb_array_elements(public.activitate_echipa(null) -> 'randuri')));
select pg_temp.ca(11) \g /dev/null
insert into rez (test, ok) select 'GM: vede tot ca înainte', count(*) = 4 from public.clockings;
insert into rez (test, ok) values ('GM: toate magazinele', jsonb_array_length(public.joc_locatii()) = (select count(*) from public.spaces where type = 'magazin'));
reset role;
insert into rez (test, ok) values ('Anonimul nu are drept', not has_function_privilege('anon', 'public.vede_fisa(text,date)', 'execute') and not has_function_privilege('anon', 'public.vede_pontaj(uuid,text)', 'execute'));
select * from rez where not ok; select count(*) filter (where ok) || ' din ' || count(*) as rezultat from rez;
rollback;
