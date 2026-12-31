-- Termenele contabilității (0094): 48 de ore, Roșu la conducere, factura cu 3 zile înainte. Rulează după 0094, pe o bază de probă. Date inventate, totul se dă înapoi la final.
-- casa_deschise și validare_deschise se pun aici ca înlocuitori, ca proba să meargă și fără 0090 și 0095.
\set ON_ERROR_STOP on
\pset footer off
begin;
set local session_replication_role = replica;
create temp table rez (n serial, test text, ok boolean);
create function pg_temp.o() returns uuid language sql as $$ select '39000000-0000-0000-0000-000000000001'::uuid $$;
create function pg_temp.u(k int) returns uuid language sql as $$ select ('39000000-0000-0000-0000-0000000000' || k)::uuid $$;
create function pg_temp.ca(k int) returns void language sql as $$ select set_config('request.jwt.claim.sub', pg_temp.u(k)::text, true), set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(k), 'role', 'authenticated')::text, true) $$;
create function pg_temp.t(z text) returns timestamptz language sql as $$ select z::timestamp at time zone 'Europe/Bucharest' $$;
delete from horeca.organizations; delete from horeca.locatii; update public.profiles set active = false; delete from public.shifts; delete from public.clockings; delete from public.checklist_runs; delete from public.checklist_marks; delete from public.semnalari;
delete from public.agenda_sarcini; delete from horeca.zile_program; delete from horeca.parametri; delete from horeca.bonuri_corectie; delete from horeca.urmarire_jurnal; delete from horeca.semnale; delete from public.notifications; delete from public.notificari_trimise; delete from public.std_verificari; delete from public.log_diferente; delete from horeca.alerte_checklist; delete from public.fabrica_tipar;
insert into horeca.organizations (id, slug, nume, activa) values (pg_temp.o(), 'madame-magnifique', 'Proba', true);
insert into horeca.locatii (organization_id, id, nume, tip, portal_space_id, activa) values (pg_temp.o(), 'PORUMBESCU', 'Porumbescu', 'magazin', 'porumbescu', true);
insert into auth.users (id, email) select pg_temp.u(k), 'q' || k || '@x' from generate_series(11, 13) k;
insert into public.profiles (user_id, username, full_name, role_code, active) select pg_temp.u(k), 'q' || k, 'Proba ' || k, r, true from (values (11,'GM'),(12,'RL'),(13,'EC')) v(k, r);
insert into public.profile_spaces (user_id, space_id) values (pg_temp.u(12), 'porumbescu');
insert into horeca.organization_members (organization_id, user_id, rol) values (pg_temp.o(), pg_temp.u(11), 'owner');
insert into horeca.parametri (organization_id, cod, valoare, valabil_de_la) values (pg_temp.o(), 'termen_ore.casa_pv', 48, '2026-01-01'), (pg_temp.o(), 'termen_ore.bon_corectie', 48, '2026-01-01'), (pg_temp.o(), 'urmarire_pornita', 1, '2026-01-01');
drop function if exists horeca.casa_deschise(uuid); drop function if exists horeca.validare_deschise(uuid);
create table horeca.t_pv (id bigint, rol text, la timestamptz); create table horeca.t_val (fel text, id text, rol text, titlu text, la timestamptz, termen timestamptz);
-- marți, 12 ianuarie 2027, seara: un proces-verbal; miercuri dimineața: un bon în tabela existentă
insert into horeca.t_pv values (1, 'EC', pg_temp.t('2027-01-12 20:00'));
insert into horeca.bonuri_corectie (organization_id, locatie_id, raport, sablon, nume_fisier, de_la, pana_la, randuri, creat_la) values (pg_temp.o(), 'PORUMBESCU', 'transferuri', 'proba', 'proba.csv', '2027-01-12', '2027-01-12', '["Rândul 3"]', pg_temp.t('2027-01-13 09:00'));

insert into rez (test, ok) select 'Fără închiderea de zi și fără validare, urmărirea merge', count(*) = 1 from horeca.urmarire_deschise(pg_temp.o(), pg_temp.t('2027-01-13 10:00'));
create function horeca.casa_deschise(p_org uuid) returns table (fel text, id bigint, space_id text, zi date, rol text, deschis_la timestamptz, termen timestamptz, depasit boolean, lipsa jsonb) language sql stable as $f$ select 'pv', id, 'porumbescu', la::date, rol, la, null::timestamptz, false, '[]'::jsonb from horeca.t_pv $f$;
create function horeca.validare_deschise(p_org uuid) returns table (fel text, id text, space_id text, rol text, titlu text, deschis_la timestamptz, termen timestamptz, url text) language sql stable as $f$ select fel, id, null::text, rol, titlu, la, termen, '#/contabilitate' from horeca.t_val $f$;
insert into rez (test, ok) select 'Procesul-verbal are 48 de ore de la deschidere', termen = pg_temp.t('2027-01-14 20:00') and not depasit from horeca.urmarire_deschise(pg_temp.o(), pg_temp.t('2027-01-14 19:59')) where fel = 'casa_pv';
insert into rez (test, ok) select 'Înainte de termen, conducerea nu vede roșu', horeca.gm_termene(pg_temp.o(), pg_temp.t('2027-01-14 19:59')) = '[]';
insert into rez (test, ok) select 'La 48 de ore, roșu la conducere, cu locul și rolul', jsonb_array_length(g) = 1 and g -> 0 ->> 'unde' = public.nume_loc('porumbescu') and g -> 0 ->> 'rol' = 'EC' and g -> 0 ->> 'fel' = 'casa_pv' from horeca.gm_termene(pg_temp.o(), pg_temp.t('2027-01-14 20:00')) g;
insert into rez (test, ok) select 'La 48 de ore, bonul e și el roșu', jsonb_array_length(horeca.gm_termene(pg_temp.o(), pg_temp.t('2027-01-15 09:00'))) = 2;

-- mementourile: miercuri nu e nimic aproape, joi procesul-verbal ar trece până vineri dimineața
insert into rez (test, ok) select 'Miercuri niciun memento', horeca.memento_termene(pg_temp.o(), pg_temp.t('2027-01-13 11:00')) = 0;
insert into rez (test, ok) select 'Joi, înainte de termen, contabilitatea află o dată', horeca.memento_termene(pg_temp.o(), pg_temp.t('2027-01-14 10:00')) = 1 and horeca.memento_termene(pg_temp.o(), pg_temp.t('2027-01-14 12:00')) = 0;
insert into rez (test, ok) select 'Mesajul merge numai la EC și spune termenul', bool_and(user_id = pg_temp.u(13) and title = '2 lucruri au termenul aproape' and body like '%14.01, 19:59%') from public.notifications;
select horeca.urmarire_escaladeaza(pg_temp.o(), pg_temp.t('2027-01-15 17:45')) \g /dev/null
insert into rez (test, ok) values ('Roșu nu sună la conducere: rămâne în digestul de la 18:00', not exists (select 1 from public.notifications where user_id = pg_temp.u(11)) and (select count(*) = 1 and bool_and(nivel = 'warning') from horeca.semnale));

-- sfârșitul de săptămână: vineri 15 ianuarie, ora 21:00
insert into rez (test, ok) select 'Fără regula zilelor lucrătoare, ceasul curge și duminica', horeca.termen_ore(pg_temp.o(), 'casa_pv', pg_temp.t('2027-01-15 21:00')) = pg_temp.t('2027-01-17 21:00');
insert into horeca.parametri (organization_id, cod, valoare, valabil_de_la) values (pg_temp.o(), 'termen_zile_lucratoare', 1, '2026-01-01');
insert into rez (test, ok) select 'Cu ea, vineri seara devine marți seara', horeca.termen_ore(pg_temp.o(), 'casa_pv', pg_temp.t('2027-01-15 21:00')) = pg_temp.t('2027-01-19 21:00');
insert into rez (test, ok) select 'Sâmbăta seara devine marți la sfârșitul zilei', horeca.termen_ore(pg_temp.o(), 'casa_pv', pg_temp.t('2027-01-16 21:00')) = pg_temp.t('2027-01-20 00:00');
insert into rez (test, ok) select 'În timpul săptămânii rămân 48 de ore', horeca.termen_ore(pg_temp.o(), 'casa_pv', pg_temp.t('2027-01-12 20:00')) = pg_temp.t('2027-01-14 20:00');
insert into horeca.zile_program (organization_id, zi, locatie_id, stare, motiv) values (pg_temp.o(), '2027-01-13', null, 'inchis', 'probă');
insert into rez (test, ok) select 'Ziua în care firma e închisă nu se numără', horeca.termen_ore(pg_temp.o(), 'casa_pv', pg_temp.t('2027-01-12 20:00')) = pg_temp.t('2027-01-15 20:00');
delete from horeca.zile_program;
-- ca la redeschiderea din ianuarie: magazinele închise 1–6, sărbătorile „propus” pe toată firma, 7 ianuarie deschis
insert into horeca.locatii (organization_id, id, nume, tip, portal_space_id, activa) values (pg_temp.o(), 'FRUCTUS', 'Fructus', 'magazin', 'fructus', true);
insert into horeca.zile_program (organization_id, zi, locatie_id, stare, motiv) select pg_temp.o(), g::date, l, 'inchis', 'probă' from generate_series('2027-01-01'::date, '2027-01-06', '1 day') g, unnest(array['PORUMBESCU', 'FRUCTUS']) l
  union all select pg_temp.o(), z, null, 'propus', 'sărbătoare legală' from unnest(array['2027-01-01', '2027-01-02', '2027-01-06', '2027-01-07']::date[]) z;
insert into rez (test, ok) select 'Deschis pe 31 decembrie la 16:00: roșu abia luni, 11 ianuarie, la 16:00', horeca.termen_ore(pg_temp.o(), 'casa_pv', pg_temp.t('2026-12-31 16:00')) = pg_temp.t('2027-01-11 16:00');
delete from horeca.zile_program where locatie_id = 'FRUCTUS';
insert into rez (test, ok) select 'Un singur magazin închis nu oprește ceasul', horeca.e_zi_lucratoare(pg_temp.o(), '2027-01-05') and not horeca.e_zi_lucratoare(pg_temp.o(), '2027-01-07');
delete from horeca.zile_program; delete from horeca.locatii where id = 'FRUCTUS';
insert into rez (test, ok) select 'Celelalte termene rămân de stabilit', horeca.termen_ore(pg_temp.o(), 'pas', now()) is null;

-- validarea: bon și factură. Factura cu scadența luni, 25 ianuarie, apare vineri 22
delete from horeca.t_pv; delete from horeca.bonuri_corectie; delete from public.notifications; delete from public.notificari_trimise;
insert into horeca.t_val values ('factura', 'f1', 'EC', 'Factură cu scadența 25.01', pg_temp.t('2027-01-22 00:00'), pg_temp.t('2027-01-26 00:00'));
insert into rez (test, ok) select 'Factura se amintește vineri, o singură dată', horeca.memento_termene(pg_temp.o(), pg_temp.t('2027-01-22 10:00')) = 1 and horeca.memento_termene(pg_temp.o(), pg_temp.t('2027-01-23 10:00')) = 0 and horeca.memento_termene(pg_temp.o(), pg_temp.t('2027-01-25 10:00')) = 0;
insert into horeca.t_val values ('factura', 'f2', 'EC', 'Factură introdusă târziu', pg_temp.t('2027-01-22 00:00'), pg_temp.t('2027-01-26 00:00'));
insert into rez (test, ok) select 'Factura introdusă târziu se amintește și ea, o dată', horeca.memento_termene(pg_temp.o(), pg_temp.t('2027-01-25 11:00')) = 1 and horeca.memento_termene(pg_temp.o(), pg_temp.t('2027-01-25 12:00')) = 0;
delete from horeca.t_val where id = 'f2';
insert into rez (test, ok) select 'Factura trecută se amintește și nu e roșie', horeca.memento_termene(pg_temp.o(), pg_temp.t('2027-01-26 10:00')) = 1 and horeca.gm_termene(pg_temp.o(), pg_temp.t('2027-01-26 10:00')) = '[]';
insert into horeca.t_val values ('bon_corectie', 'v1', 'EC', 'Bon de corecție: transfer', pg_temp.t('2027-01-26 09:00'), null);
insert into rez (test, ok) select 'Bonul din validare primește 48 de ore și devine roșu', termen = pg_temp.t('2027-01-28 09:00') and jsonb_array_length(horeca.gm_termene(pg_temp.o(), pg_temp.t('2027-01-28 09:00'))) = 1 from horeca.urmarire_deschise(pg_temp.o(), pg_temp.t('2027-01-27 09:00')) where fel = 'bon_corectie';
select pg_temp.ca(13) \g /dev/null
insert into rez (test, ok) select 'Contabilitatea își vede lucrurile, cu stare', jsonb_array_length(x) = 2 and x -> 0 ? 'stare' from (select public.urmarirea_mea() -> 'lucruri' x) q;
select pg_temp.ca(12) \g /dev/null
insert into rez (test, ok) select 'Responsabilul nu vede lucrurile contabilității', public.urmarirea_mea() -> 'lucruri' = '[]';
select pg_temp.ca(11) \g /dev/null
insert into rez (test, ok) select '„Firma azi” are termenele', public.gm_azi() ? 'termene' and public.gm_azi() ? 'repeta';
update horeca.parametri set valoare = 0 where cod = 'urmarire_pornita';
insert into rez (test, ok) select 'Oprit: conducerea nu vede nimic', horeca.gm_termene(pg_temp.o(), pg_temp.t('2027-02-10 09:00')) = '[]';
insert into rez (test, ok) values ('Nimeni din afară nu are drept', not has_function_privilege('authenticated', 'horeca.gm_termene(uuid,timestamptz)', 'execute') and not has_function_privilege('anon', 'horeca.termen_ore(uuid,text,timestamptz)', 'execute'));
select * from rez where ok is not true; select count(*) filter (where ok) || ' din ' || count(*) as rezultat from rez;
rollback;
