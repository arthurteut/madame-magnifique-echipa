-- Datele inventate ale probelor test_vitrina.js și test_vitrina_ecran.js: comanda magazinelor. Se poate rula de oricâte ori, numai pe baza locală.
-- Cere migrările „horeca” și cea a comenzii magazinelor (tools/banc/adauga_horeca.sh).
create schema if not exists proba; create table if not exists proba.ceas (t timestamptz); create table if not exists proba.prod (vazut jsonb, pornita boolean); grant usage on schema proba to public; grant all on all tables in schema proba to public;
create or replace function public.cmag_acum() returns timestamptz language sql stable set search_path = '' as $$ select coalesce((select max(t) from proba.ceas), now()) $$;   -- ceasul probei; restul bazei rămâne la ora ei
set session_replication_role = replica;
truncate proba.ceas, proba.prod, public.cmag_oameni, public.cmag_fixa, public.cmag_minim, public.cmag_istoric, public.cmag_zile, public.cmag_comenzi, public.cmag_linii;
delete from public.checklist_marks; delete from public.checklist_runs; delete from public.clockings; delete from public.shifts; delete from public.livrari; delete from public.cmd_linii; delete from public.cmd_comenzi; delete from public.agenda_bife;
delete from public.semnalari; delete from public.notifications; delete from public.activitate; delete from public.notificari_trimise; delete from public.raspunde_de; delete from horeca.zile_program where locatie_id is not null or motiv <> 'sărbătoare legală';
update horeca.zile_program set stare = 'propus', deschide = null, inchide = null; update public.profiles set active = true;
delete from public.cmag_setari; insert into public.cmag_setari (id) values (1);
insert into public.cmd_produse (id, nume, sectie, unitate, position) overriding system value values (901, 'Croissant de probă', 'patiserie', 'buc', 1), (902, 'Melc de probă', 'patiserie', 'buc', 2), (903, 'Pâine de probă', 'brutarie', 'buc', 3) on conflict (id) do nothing;
delete from public.space_hours where space_id in ('porumbescu', 'dumbravita', 'fructus');
insert into public.space_hours (space_id, weekday, opens, closes) select s, z, '08:00', '18:00' from unnest(array['porumbescu', 'dumbravita', 'fructus']) s, generate_series(1, 7) z where not (s = 'fructus' and z = 7);
insert into public.cmag_fixa (space_id, valabil_de_la, produs_id, produs_nume, sectie, unitate, cantitati, position)
select s, '2026-11-02', p.id, p.nume, p.sectie, p.u, array_fill(p.n, array[7]), p.o from unnest(array['porumbescu', 'dumbravita', 'fructus']) s,
  (values (901::bigint, 'Croissant de probă', 'patiserie', 'buc', 20::numeric, 1), (902, 'Melc de probă', 'patiserie', 'buc', 5, 2), (903, 'Pâine de probă', 'brutarie', 'buc', 10, 3), (null, 'Focaccia de probă', 'brutarie', 'kg', 1.2, 4)) p(id, nume, sectie, u, n, o);
set session_replication_role = default;
select horeca.zi_program(z::date, 'inchis', l, 'probă') from generate_series(date '2027-01-01', '2027-01-06', '1 day') z, unnest(array['PORUMBESCU', 'DUMBRAVITA', 'FRUCTUS']) l;
select horeca.zi_program('2027-01-07', 'deschis', l, 'probă') from unnest(array['PORUMBESCU', 'DUMBRAVITA', 'FRUCTUS']) l;
select horeca.zi_program('2026-12-31', 'deschis', l, 'probă') from unnest(array['PORUMBESCU', 'DUMBRAVITA', 'FRUCTUS']) l; update horeca.zile_program set inchide = '16:00' where zi = '2026-12-31';
-- Echipa: responsabil și om de vitrină la Porumbescu, responsabili la celelalte două.
insert into public.raspunde_de (user_id, space_id) values ('00000000-0000-0000-0000-0000000000e1', 'porumbescu'), ('00000000-0000-0000-0000-0000000000e5', 'dumbravita'), ('00000000-0000-0000-0000-0000000000e6', 'fructus');
insert into public.shifts (user_id, space_id, day, starts, ends, opens, closes) select ('00000000-0000-0000-0000-0000000000' || u)::uuid, 'porumbescu', d::date, a::time, b::time, o, c
  from unnest(array['2026-12-31', '2027-01-07']) d, (values ('e1', '07:00', '15:00', false, false), ('e2', '07:30', '18:30', true, true)) t(u, a, b, o, c);
delete from public.notifications; delete from public.notificari_trimise; delete from public.activitate;
