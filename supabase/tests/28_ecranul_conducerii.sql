-- Ecranul „Firma azi” (0071): lipsa datelor dă gri, stările, cine are acces. Rulează după 0071, pe o bază de probă. Date inventate, totul se dă înapoi la final.
\set ON_ERROR_STOP on
\pset footer off
begin;
set local session_replication_role = replica;   -- numai pentru datele de probă
create temp table rez (test text, ok boolean); grant all on rez to authenticated, anon;
create function pg_temp.o() returns uuid language sql as $$ select '28000000-0000-0000-0000-000000000001'::uuid $$;
create function pg_temp.u(k int) returns uuid language sql as $$ select ('28000000-0000-0000-0000-0000000000' || k)::uuid $$;
create function pg_temp.pica(q text, cod text) returns boolean language plpgsql as $$ begin execute q; return false; exception when others then return sqlstate = cod; end $$;
delete from horeca.organizations where slug = 'madame-magnifique';
update public.profiles set active = false; delete from public.shifts; delete from public.clockings; delete from public.livrari; delete from public.evenimente; delete from public.cmag_linii; delete from public.space_hours;
insert into horeca.organizations (id, slug, nume, activa) values (pg_temp.o(), 'madame-magnifique', 'Proba', true);
insert into horeca.locatii (organization_id, id, nume, tip, portal_space_id) values (pg_temp.o(), 'PORUMBESCU', 'Porumbescu', 'magazin', 'porumbescu'), (pg_temp.o(), 'FRUCTUS', 'Fructus', 'magazin', 'fructus'), (pg_temp.o(), 'DUMBRAVITA', 'Dumbrăvița', 'magazin', 'dumbravita');
insert into public.space_hours (space_id, weekday, opens, closes) select s, d, '08:00', '18:00' from unnest(array['porumbescu','fructus','dumbravita']) s, generate_series(1, 7) d where not (s = 'fructus' and d = 7);
insert into auth.users (id, email) select pg_temp.u(k), 'gm.' || k || '@x' from generate_series(11, 17) k;
insert into public.profiles (user_id, username, full_name, role_code, active) values (pg_temp.u(11), 'g11', 'Gina Proba', 'GM', true), (pg_temp.u(12), 'g12', 'Vera Proba', 'V', true), (pg_temp.u(13), 'g13', 'Dan Proba', 'V', true), (pg_temp.u(14), 'g14', 'Paul Proba', 'PPT', true), (pg_temp.u(15), 'g15', 'Ada Proba', 'AE', true), (pg_temp.u(16), 'g16', 'Ema Proba', 'EC', true), (pg_temp.u(17), 'g17', 'Mara Proba', 'ADM', true);
insert into horeca.organization_members (organization_id, user_id, rol) values (pg_temp.o(), pg_temp.u(11), 'owner'), (pg_temp.o(), pg_temp.u(15), 'finance'), (pg_temp.o(), pg_temp.u(16), 'finance'), (pg_temp.o(), pg_temp.u(17), 'owner');
create function pg_temp.pr(b text, t timestamptz) returns jsonb language sql as $$ select x from jsonb_array_elements(horeca.gm_prezenta(pg_temp.o(), t)) x where x ->> 'bloc' = b $$;

-- 1. Fără date: gri, nu verde și nu 0
insert into rez select 'Fără vânzări, totalul e necunoscut', horeca.gm_vanzari(pg_temp.o()) ->> 'stare' = 'gri' and horeca.gm_vanzari(pg_temp.o()) ->> 'total' is null;
insert into rez select 'Fără calcul, P&L-ul e gri pe toate cele 5 rânduri', (select count(*) = 5 and bool_and(x ->> 'stare' = 'gri') from jsonb_array_elements(horeca.gm_pnl(pg_temp.o())) x);
insert into rez select 'Fără nicio sursă, datele nu sunt verzi', horeca.gm_date(pg_temp.o()) ->> 'stare' = 'gri';
insert into rez select 'Laboratorul fără ture și fără pontaj e gri', pg_temp.pr('patiserie', '2027-01-12 12:00+02') ->> 'stare' = 'gri';
insert into rez select 'Cele trei alerte nesetate se spun', jsonb_array_length(horeca.gm_alerte(pg_temp.o()) -> 'nesetate') = 3;

-- 2. Prezența, marți 12 ianuarie
insert into public.shifts (user_id, space_id, day, starts, ends) values (pg_temp.u(12), 'porumbescu', '2027-01-12', '07:30', '15:30'), (pg_temp.u(13), 'dumbravita', '2027-01-12', '08:00', '16:00');
insert into public.clockings (user_id, space_id, clock_in) values (pg_temp.u(12), 'porumbescu', '2027-01-12 07:25+02');
insert into rez select 'Înainte de deschidere, magazinul urmează', pg_temp.pr('dumbravita', '2027-01-12 07:40+02') ->> 'stare' = 'urmeaza';
insert into rez select 'Om venit la timp: verde', pg_temp.pr('porumbescu', '2027-01-12 09:00+02') ->> 'stare' = 'verde' and pg_temp.pr('porumbescu', '2027-01-12 09:00+02') ->> 'primul' = '07:25';
insert into rez select 'Program început, niciun pontaj: roșu, cu numele omului', pg_temp.pr('dumbravita', '2027-01-12 09:00+02') ->> 'stare' = 'rosu' and pg_temp.pr('dumbravita', '2027-01-12 09:00+02') -> 'lipsesc' -> 0 ->> 'nume' = 'Dan Proba';
insert into rez select 'Magazin deschis fără nimeni în orar: roșu în program, galben după', pg_temp.pr('fructus', '2027-01-12 09:00+02') ->> 'stare' = 'rosu' and pg_temp.pr('fructus', '2027-01-12 19:00+02') ->> 'stare' = 'galben';
insert into rez select 'Duminica fără program este zi închisă', pg_temp.pr('fructus', '2027-01-17 12:00+02') ->> 'stare' = 'inchis';
insert into rez select 'Ieșirea nepontată se vede și a doua zi', pg_temp.pr('porumbescu', '2027-01-13 06:00+02') -> 'iesiri' -> 0 ->> 'nume' = 'Vera Proba';
insert into horeca.zile_program (organization_id, zi, locatie_id, stare, motiv) values (pg_temp.o(), '2027-01-12', null, 'inchis', 'sărbătoare'), (pg_temp.o(), '2027-01-12', 'PORUMBESCU', 'deschis', 'hotărât'), (pg_temp.o(), '2027-01-24', null, 'propus', 'Ziua Unirii');
insert into rez select 'Hotărârea pe magazin bate sărbătoarea tuturor', pg_temp.pr('porumbescu', '2027-01-12 09:00+02') ->> 'stare' = 'verde' and pg_temp.pr('dumbravita', '2027-01-12 09:00+02') ->> 'stare' = 'inchis';
insert into rez select 'Ziua propusă nu se numără și se cere confirmată', x -> 'de_confirmat' = '["2027-01-24"]' and (x ->> 'deschise')::int = 30 from jsonb_array_elements(horeca.gm_zile_deschise(pg_temp.o(), '2027-01-12 09:00+02') -> 'magazine') x where x ->> 'nume' = 'Porumbescu';
insert into rez select 'Ziua propusă apare în calendar', exists (select 1 from jsonb_array_elements(horeca.gm_calendar(pg_temp.o(), '2027-01-12 09:00+02')) x where x ->> 'zi' = '2027-01-24' and (x ->> 'de_confirmat')::boolean);

-- 3. Vânzări: luni 11 ianuarie față de 4 luni dinainte; datele se scriu direct, fără import
insert into horeca.vanzari (organization_id, import_id, locatie_id, sursa, bon_id, linie_nr, data_ora, data_business, cod_sursa, denumire_sursa, cantitate, valoare_cu_tva, cota_tva, valoare_fara_tva, tva, tip_linie)
select pg_temp.o(), 1, l, 'gesto', l || d, 1, d, d, 'x', 'x', 1, case when d = '2027-01-11' then 80 else 100 end, 0, case when d = '2027-01-11' then 80 else 100 end, 0, 'vanzare' from unnest(array['PORUMBESCU','FRUCTUS','DUMBRAVITA']) l, unnest(array['2027-01-11','2027-01-09','2027-01-04','2026-12-28','2026-12-21','2026-12-14']::date[]) d;
create function pg_temp.vz() returns jsonb language sql as $$ select horeca.gm_vanzari(pg_temp.o(), '2027-01-12 09:00+02') $$;
insert into rez select 'Total, diferență și ziua dinainte', (pg_temp.vz() ->> 'total')::numeric = 240 and (pg_temp.vz() ->> 'pct')::numeric = -20 and pg_temp.vz() -> 'inainte' ->> 'zi' = '2027-01-09';
insert into rez select 'Fără prag stabilit, fără verdict', pg_temp.vz() ->> 'stare' = 'info';
insert into horeca.parametri (organization_id, cod, valoare) values (pg_temp.o(), 'vanzari_sub_medie_pct', 15);
insert into rez select 'Cu prag 15, scăderea de 20 e galbenă', pg_temp.vz() ->> 'stare' = 'galben';
delete from horeca.vanzari where locatie_id = 'FRUCTUS' and data_business = '2027-01-11';
insert into rez select 'Un magazin deschis fără vânzări: totalul nu se arată', pg_temp.vz() ->> 'total' is null and pg_temp.vz() ->> 'stare' = 'gri';

-- 4. Livrări din urmă
insert into public.livrari (zi, fel, titlu, stare) values ('2027-01-10', 'sarcina', 'Livrare veche', 'de_facut'), ('2027-01-12', 'sarcina', 'Livrare de azi', 'livrat');
insert into rez select 'Livrarea veche rămasă deschisă se vede separat', jsonb_array_length(x -> 'vechi') = 1 and (x ->> 'azi')::int = 1 and (x ->> 'livrate')::int = 1 from horeca.gm_livrari(pg_temp.o(), '2027-01-12 09:00+02') x;

-- 4b. Producția: ce s-a trimis ca și comandă nu este ce s-a făcut
insert into public.cmag_zile (zi) values ('2027-01-12') on conflict do nothing;
insert into public.cmag_comenzi (zi, space_id) values ('2027-01-12', 'dumbravita') on conflict do nothing;
insert into public.cmag_linii (zi, space_id, produs_nume, sectie, fix, propus, trimis) values ('2027-01-12', 'dumbravita', 'Produs de probă', 'brutarie', 10, 10, 10);
insert into rez select 'Comanda trimisă nu trece drept realizat', (x ->> 'plan')::numeric = 10 and x ->> 'realizat' is null and x ->> 'stare' = 'gri' from jsonb_array_elements(horeca.gm_productie(pg_temp.o(), '2027-01-12 09:00+02')) x where x ->> 'nume' = 'Brutărie';

-- 5. Accesul: numai conducerea
set local role authenticated;
select set_config('request.jwt.claim.sub', pg_temp.u(11)::text, true) \g /dev/null
insert into rez select 'Conducerea primește toată pagina', public.gm_azi() ?& array['prezenta','vanzari','productie','livrari','zile','pnl','rebut','date','alerte','calendar','repeta'];
insert into rez select 'Nici conducerea nu ocolește ușa', pg_temp.pica($q$select horeca.gm_pnl(pg_temp.o())$q$, '42501');
select set_config('request.jwt.claim.sub', pg_temp.u(12)::text, true) \g /dev/null
insert into rez select 'Vânzătoarea e refuzată', pg_temp.pica('select public.gm_azi()', '42501');
select set_config('request.jwt.claim.sub', pg_temp.u(15)::text, true) \g /dev/null
insert into rez select 'Asistentul executiv e refuzat', pg_temp.pica('select public.gm_azi()', '42501');
select set_config('request.jwt.claim.sub', pg_temp.u(16)::text, true) \g /dev/null
insert into rez select 'Contabila e refuzată', pg_temp.pica('select public.gm_azi()', '42501');
select set_config('request.jwt.claim.sub', pg_temp.u(17)::text, true) \g /dev/null
insert into rez select 'Administrativul e refuzat', pg_temp.pica('select public.gm_azi()', '42501');
reset role; set local role anon;
insert into rez select 'Fără cont, refuz', pg_temp.pica('select public.gm_azi()', '42501');
reset role;
select case when ok then 'bine' else 'PICAT' end as rezultat, test from rez order by ok, test;
select count(*) filter (where ok) || ' din ' || count(*) || ' probe trecute' as total from rez;
rollback;
