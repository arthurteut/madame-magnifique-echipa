-- Ecranul responsabilului de locație (0074): orele, zilele închise, dovezile, cine are acces. Rulează după 0071, 0072, 0073 și 0074, pe o bază de probă. Date inventate, totul se dă înapoi la final.
\set ON_ERROR_STOP 1
\pset format unaligned
\pset tuples_only on
begin;
set local session_replication_role = replica;
insert into horeca.organizations(id,slug,nume,activa) values ('10000000-0000-0000-0000-000000000001','proba','Proba',true);
insert into horeca.locatii(organization_id,id,nume,tip,portal_space_id) values ('10000000-0000-0000-0000-000000000001','PORUMBESCU','Porumbescu','magazin','porumbescu'),('10000000-0000-0000-0000-000000000001','FRUCTUS','Fructus','magazin','fructus'),('10000000-0000-0000-0000-000000000001','DUMBRAVITA','Dumbrăvița','magazin','dumbravita');
insert into horeca.zile_program(organization_id,zi,locatie_id,stare) select '10000000-0000-0000-0000-000000000001', d, l, 'inchis' from unnest(array['2026-12-25','2026-12-26','2026-12-27','2027-01-31']::date[]) d, unnest(array['PORUMBESCU','FRUCTUS','DUMBRAVITA']) l;
delete from public.space_hours; insert into public.space_hours(space_id,weekday,opens,closes) select l, z, case when z<6 then '08:00'::time when z=6 then '09:00' else '10:00' end, case when z<6 then '18:00'::time when z=6 then '16:00' else '15:00' end from unnest(array['porumbescu','fructus','dumbravita']) l, generate_series(1,7) z where not (l='fructus' and z=7);
set local session_replication_role = origin;
create temp table r(n serial, ce text, ok boolean, vazut text); grant all on r to public; grant all on sequence r_n_seq to public;
create function pg_temp.s(t text) returns public.agenda_sarcini language sql as $$ select x from public.agenda_sarcini x where rol='RL' and titlu like t $$;
create function pg_temp.st(t text, sp text, z date) returns text language sql as $$ select public.agenda_stare(pg_temp.s(t), sp, z)->>'stare' $$;
create function pg_temp.v(ce text, a text, b text) returns void language sql as $$ insert into r(ce,ok,vazut) values (ce, a is not distinct from b, a) $$;
-- 17:00
select pg_temp.v('stoc: marti la 17:00', public.agenda_ora(pg_temp.s('Stocul de pr%'),'porumbescu','2027-01-12')::text, '17:00:00');
select pg_temp.v('stoc: sambata la 15:00', public.agenda_ora(pg_temp.s('Stocul de pr%'),'porumbescu','2027-01-16')::text, '15:00:00');
select pg_temp.v('stoc: duminica la 14:00', public.agenda_ora(pg_temp.s('Stocul de pr%'),'dumbravita','2027-01-17')::text, '14:00:00');
select pg_temp.v('comanda: marti 18:15, dupa inchidere si inainte de 19:00', public.agenda_ora(pg_temp.s('Comanda de pr%'),'porumbescu','2027-01-12')::text, '18:15:00');
select pg_temp.v('comanda: sambata 16:15', public.agenda_ora(pg_temp.s('Comanda de bis%'),'porumbescu','2027-01-16')::text, '16:15:00');
select pg_temp.v('comanda: duminica 15:15', public.agenda_ora(pg_temp.s('Comanda de p_ine%'),'dumbravita','2027-01-17')::text, '15:15:00');
select pg_temp.v('inventar: sambata 16:15', public.agenda_ora(pg_temp.s('Inventarul%'),'fructus','2027-02-27')::text, '16:15:00');
select pg_temp.v('ecran: stocul se deschide la 16:00', (select x->>'de_la' from jsonb_array_elements(public.rl_ecran_la('porumbescu','2027-01-12 10:00+02')->'tab_azi') x where x->>'dovada' is not null and x->>'titlu' like 'Stocul de pr%'), '16:00');
select pg_temp.v('ecran: la 17:05 suna, la 10:00 nu', (select string_agg((select x->>'suna' from jsonb_array_elements(public.rl_ecran_la('porumbescu',t)->'tab_azi') x where x->>'titlu' like 'Stocul de pr%'), ',' order by t) from unnest(array['2027-01-12 10:00+02','2027-01-12 17:05+02']::timestamptz[]) t), 'false,true');
-- zile inchise
select pg_temp.v('Fructus inchis duminica', public.agenda_zi_inchisa('fructus','2027-01-17')::text, 'true');
select pg_temp.v('Dumbravita deschis duminica', public.agenda_zi_inchisa('dumbravita','2027-01-17')::text, 'false');
select pg_temp.v('inchis: tab Azi gol', jsonb_array_length(public.rl_ecran_la('fructus','2027-01-17 12:00+02')->'tab_azi')::text, '0');
-- lunar
select pg_temp.v('necesar: 25 decembrie inchis, devine 24', public.agenda_stare(pg_temp.s('Necesarul%'),'porumbescu','2026-12-10')->>'termen', '2026-12-24');
select pg_temp.v('necesar: de azi pe 24', pg_temp.st('Necesarul%','porumbescu','2026-12-24'), 'azi');
select pg_temp.v('inventar: februarie 2027 pe 28 duminica', public.agenda_stare(pg_temp.s('Inventarul%'),'porumbescu','2027-02-10')->>'termen', '2027-02-28');
select pg_temp.v('inventar: februarie la Fructus pe 27', public.agenda_stare(pg_temp.s('Inventarul%'),'fructus','2027-02-10')->>'termen', '2027-02-27');
select pg_temp.v('inventar: februarie bisect', public.agenda_stare(pg_temp.s('Inventarul%'),'porumbescu','2028-02-10')->>'termen', '2028-02-29');
select pg_temp.v('inventar: aprilie pe 30', public.agenda_stare(pg_temp.s('Inventarul%'),'porumbescu','2027-04-10')->>'termen', '2027-04-30');
select pg_temp.v('inventar: ianuarie, 31 inchis, devine 30', public.agenda_stare(pg_temp.s('Inventarul%'),'porumbescu','2027-01-10')->>'termen', '2027-01-30');
-- program duminica
select pg_temp.v('program: Fructus sambata', public.agenda_stare(pg_temp.s('Programul pers%'),'fructus','2027-01-12')->>'termen', '2027-01-16');
select pg_temp.v('program: Porumbescu duminica', pg_temp.st('Programul pers%','porumbescu','2027-01-17'), 'azi');
-- de 3-4 ori, fara alarma falsa
select pg_temp.v('prajituri: luni fara alarma', pg_temp.st('Comanda de pr%','porumbescu','2027-01-11'), 'in_curs');
select pg_temp.v('prajituri: joi, 0 din 3, inca fara alarma', pg_temp.st('Comanda de pr%','porumbescu','2027-01-14'), 'in_curs');
select pg_temp.v('prajituri: vineri, 0 din 3, de azi', pg_temp.st('Comanda de pr%','porumbescu','2027-01-15'), 'azi');
select pg_temp.v('prajituri: Fructus de joi (duminica inchis)', pg_temp.st('Comanda de pr%','fructus','2027-01-14'), 'azi');
-- dupa cerere
select pg_temp.v('biscuiti: duminica, 0, tot fara alarma', pg_temp.st('Comanda de bis%','porumbescu','2027-01-17'), 'in_curs');
insert into public.agenda_date(sarcina_id,space_id,zi) select (pg_temp.s('Comanda de bis%')).id,'porumbescu','2027-01-13';
select pg_temp.v('biscuiti: ziua aleasa de RL suna', pg_temp.st('Comanda de bis%','porumbescu','2027-01-13'), 'azi');
-- comanda trimisa bifeaza singura
insert into public.cmd_comenzi(id,fel,space_id,zi,stare,created_at) overriding system value values (900001,'magazin','porumbescu','2027-01-13','trimisa','2027-01-12 17:30+02');
insert into public.cmd_linii(comanda_id,produs_nume,sectie,cantitate) values (900001,'Tort','cofetarie',2);
insert into public.agenda_bife(sarcina_id,space_id,zi,user_id) select (pg_temp.s('Comanda de pr%')).id,'porumbescu','2027-01-12','00000000-0000-0000-0000-0000000000e1';
select pg_temp.v('prajituri: comanda si bifa in aceeasi zi = 1', public.agenda_stare(pg_temp.s('Comanda de pr%'),'porumbescu','2027-01-12')->>'facute', '1');
select pg_temp.v('prajituri: comanda altui magazin nu conteaza', public.agenda_stare(pg_temp.s('Comanda de pr%'),'fructus','2027-01-12')->>'facute', '0');
-- dovezi
select pg_temp.v('avize fara citire: de stabilit', public.rl_dovada(pg_temp.s('Avizele de d%'),'porumbescu','2027-01-12')->>'stare', 'de_stabilit');
insert into horeca.gesto_documente(organization_id,id_gesto,locatie_id,tip,fel,numar,partener,facut_la,data_document,linii) values ('10000000-0000-0000-0000-000000000001',1,'PORUMBESCU','aviz','donatie','A1','Partener proba','2027-01-11 17:50+02','2027-01-12',6),('10000000-0000-0000-0000-000000000001',2,'FRUCTUS','aviz','donatie','A2','Partener proba','2027-01-11 17:50+02','2027-01-12',3);
insert into horeca.gesto_documente_zile(organization_id,locatie_id,zi) values ('10000000-0000-0000-0000-000000000001','PORUMBESCU','2027-01-11'),('10000000-0000-0000-0000-000000000001','FRUCTUS','2027-01-11'),('10000000-0000-0000-0000-000000000001','DUMBRAVITA','2027-01-11');
select pg_temp.v('aviz datat maine, gasit dupa ziua facerii', public.rl_dovada(pg_temp.s('Avizele de d%'),'porumbescu','2027-01-12')->>'text', '1 aviz în Gesto pentru 11.01');
select pg_temp.v('zi citita, zero avize = bine', public.rl_dovada(pg_temp.s('Avizele de d%'),'dumbravita','2027-01-12')->>'stare', 'bine');
insert into horeca.stoc_vitrina values ('10000000-0000-0000-0000-000000000001','PORUMBESCU','2027-01-12 16:55+02','X1','Prajitura 1','buc',0),('10000000-0000-0000-0000-000000000001','PORUMBESCU','2027-01-12 16:55+02','X2','Prajitura 2','buc',5),('10000000-0000-0000-0000-000000000001','FRUCTUS','2027-01-12 16:55+02','X1','Prajitura 1','buc',7);
select pg_temp.v('vitrina: una la zero', public.rl_dovada(pg_temp.s('Stocul de pr%'),'porumbescu','2027-01-12')->>'text', '1 la zero sau sub zero, citit la 16:55');
select pg_temp.v('vitrina: citirea de ieri nu conteaza', public.rl_dovada(pg_temp.s('Stocul de pr%'),'porumbescu','2027-01-13')->>'stare', 'de_stabilit');
insert into public.shifts(user_id,space_id,day,starts,ends) values ('00000000-0000-0000-0000-0000000000e2','porumbescu','2027-01-11','08:00','16:00'),('00000000-0000-0000-0000-0000000000e2','porumbescu','2027-01-18','08:00','16:00'),('00000000-0000-0000-0000-0000000000e3','porumbescu','2027-01-19','08:00','16:00');
select pg_temp.v('pontaj: o tura fara intrare', public.rl_dovada(pg_temp.s('Pontajul%'),'porumbescu','2027-01-12')->>'text', '1 tură fără intrare sau ieșire');
select pg_temp.v('program: 2 din 7', public.rl_dovada(pg_temp.s('Programul pers%'),'porumbescu','2027-01-12')->>'text', '2 din 7 zile deschise au tură');
select pg_temp.v('artizan: 1 din 7', public.rl_dovada(pg_temp.s('Programul art%'),'porumbescu','2027-01-12')->>'text', '1 din 7 zile deschise au artizan');
-- nimic despre bani in raspuns
select pg_temp.v('ecran fara cuvinte despre bani', (public.rl_ecran_la('porumbescu','2027-01-12 17:05+02')::text ~* 'cost|marj|profit|valoare|pret|lei|p&l')::text, 'false');
select pg_temp.v('GM primeste trei magazine', jsonb_array_length(public.rl_pentru_gm('2027-01-12 17:05+02'))::text, '3');
insert into public.agenda_plan(sarcina_id,space_id,ora) values ((pg_temp.s('Stocul de pr%')).id,'porumbescu','23:59');
insert into public.space_hours(space_id,weekday,opens,closes) select 'porumbescu', z, '00:00', '23:59' from generate_series(1,7) z on conflict do nothing;
create temp table stocul as select (pg_temp.s('Stocul de pr%')).id; grant all on stocul to public;
create temp table ids as select (pg_temp.s('Necesarul%')).id; grant all on ids to public;
select pg_temp.v('mementoul si lista de seara ruleaza', (public.agenda_mementouri() >= 0 and public.agenda_nefacute() >= 0)::text, 'true');
-- izolarea pe locatie, cu identitatea contului
create function pg_temp.incerc(q text) returns text language plpgsql as $$ begin execute q; return 'a mers'; exception when others then return sqlstate; end $$;
grant execute on all functions in schema pg_temp to public;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000000e1","role":"authenticated"}',true) is not null, set_config('request.jwt.claim.sub','00000000-0000-0000-0000-0000000000e1',true) is not null; set local role authenticated;
select pg_temp.v('RL Porumbescu isi vede ecranul', public.rl_ecran('porumbescu')->>'space_id', 'porumbescu');
select pg_temp.v('RL Porumbescu nu vede Fructus', pg_temp.incerc($$select public.rl_ecran('fructus')$$), '42501');
select pg_temp.v('Done la magazinul lui', pg_temp.incerc(format('select public.rl_done(%s,%L)', (select id from ids), 'porumbescu')), 'a mers');
select pg_temp.v('Done la Fructus: refuz', pg_temp.incerc(format('select public.rl_done(%s,%L)', (select id from ids), 'fructus')), 'P0001');
select pg_temp.v('stocul de seara: refuz inainte de ora lui, merge dupa', pg_temp.incerc(format('select public.rl_done(%s,%L)', (select id from stocul), 'porumbescu')), case when (now() at time zone 'Europe/Bucharest')::time < '22:59' then 'P0001' else 'a mers' end);
select pg_temp.v('RL vede in agenda aceeasi ora', (select x->>'ora' from jsonb_array_elements(public.agenda_zi('porumbescu')->'sarcini') x where (x->>'id')::bigint = (select id from stocul)), '23:59');
reset role; update public.agenda_plan set ora = '01:00' where space_id = 'porumbescu'; set local role authenticated;
select pg_temp.v('stocul de seara, la ora lui: merge', pg_temp.incerc(format('select public.rl_done(%s,%L)', (select id from stocul), 'porumbescu')), 'a mers');
select pg_temp.v('RL nu cheama functia interna', pg_temp.incerc($$select public.rl_ecran_la('fructus',now())$$), '42501');
select pg_temp.v('RL nu cheama functia GM', pg_temp.incerc($$select public.rl_pentru_gm(now())$$), '42501');
select pg_temp.v('RL nu citeste documentele Gesto', pg_temp.incerc('select * from horeca.gesto_documente'), '42501');
select pg_temp.v('RL nu citeste vitrina direct', pg_temp.incerc('select * from horeca.stoc_vitrina'), '42501');
reset role;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000000e2","role":"authenticated"}',true) is not null, set_config('request.jwt.claim.sub','00000000-0000-0000-0000-0000000000e2',true) is not null; set local role authenticated;
select pg_temp.v('vanzatorul din acelasi magazin nu vede ecranul RL', pg_temp.incerc($$select public.rl_ecran('porumbescu')$$), '42501');
reset role; select set_config('request.jwt.claims','',true) is not null; set local role anon;
select pg_temp.v('fara cont: refuz', pg_temp.incerc($$select public.rl_ecran('porumbescu')$$), '42501');
reset role;
select pg_temp.v('bifa este numai la Porumbescu', (select string_agg(space_id, ',') from public.agenda_bife where sarcina_id = (select id from ids)), 'porumbescu');
-- programul: RL numai la magazinul lui; seful de productie peste tot
select set_config('request.jwt.claims','',true) is not null;
create temp table tz(k text, id bigint); grant all on tz to public;
with x as (insert into public.shifts(user_id,space_id,day,starts,ends) values ('00000000-0000-0000-0000-0000000000e2','porumbescu','2027-03-01','08:00','12:00'),('00000000-0000-0000-0000-0000000000e2','dumbravita','2027-03-02','08:00','12:00') returning space_id,id) insert into tz select * from x;
create function pg_temp.cine(u text) returns void language sql as $$ select set_config('request.jwt.claims',json_build_object('sub',u,'role','authenticated')::text,true), set_config('request.jwt.claim.sub',u,true) $$;
create function pg_temp.pune(l text, z text, i bigint default null) returns text language sql as $$ select format('select public.orar_pune(%L::jsonb)', jsonb_build_object('id',i,'user_id','00000000-0000-0000-0000-0000000000e2','space_id',l,'day',z,'starts','13:00','ends','17:00')::text) $$;
select pg_temp.cine((select user_id::text from public.profiles where role_code='RL' and public.vede_locatia(user_id,'porumbescu') limit 1)); set local role authenticated;
select pg_temp.v('program: RL pune la el', pg_temp.incerc(pg_temp.pune('porumbescu','2027-03-01')), 'a mers');
select pg_temp.v('program: RL nu pune la alt magazin', pg_temp.incerc(pg_temp.pune('dumbravita','2027-03-01')), '42501');
select pg_temp.v('program: RL nu pune in laborator', pg_temp.incerc(pg_temp.pune('peciu-nou','2027-03-01')), '42501');
select pg_temp.v('program: RL nu trage la el o tura straina', pg_temp.incerc(pg_temp.pune('porumbescu','2027-03-02',(select id from tz where k='dumbravita'))), '42501');
select pg_temp.v('program: RL nu isi muta tura in alt magazin', pg_temp.incerc(pg_temp.pune('dumbravita','2027-03-01',(select id from tz where k='porumbescu'))), '42501');
select pg_temp.v('program: RL nu sterge tura straina', pg_temp.incerc((select format('select public.orar_sterge(%s)',id) from tz where k='dumbravita')), '42501');
select pg_temp.v('program: direct in tabel, refuz', pg_temp.incerc($$insert into public.shifts(user_id,space_id,day,starts,ends) values ('00000000-0000-0000-0000-0000000000e2','dumbravita','2027-03-03','08:00','12:00')$$), '42501');
with x as (delete from public.shifts where id in (select id from tz where k='dumbravita') returning 1) select pg_temp.v('program: stergere directa, niciun rand', count(*)::text, '0') from x;
select pg_temp.v('program: RL vede in continuare tura straina', count(*)::text, '1') from public.shifts where id in (select id from tz where k='dumbravita');
select pg_temp.v('program: ecranul stie ce este al lui', (select string_agg(l->>'id',',') from jsonb_array_elements(public.orar_saptamana('2027-03-01')->'locatii') l where (l->>'al_meu')::boolean), 'porumbescu');
select public.orar_copiaza('2027-03-08') is not null;
select pg_temp.v('program: copierea ia numai magazinul lui', (select string_agg(distinct space_id,',') from public.shifts where day between '2027-03-08' and '2027-03-14'), 'porumbescu');
reset role; update public.profiles set role_code='SP' where user_id='00000000-0000-0000-0000-0000000000e2'; delete from public.profile_spaces where user_id='00000000-0000-0000-0000-0000000000e2';
select pg_temp.cine('00000000-0000-0000-0000-0000000000e2'); set local role authenticated;
select pg_temp.v('program: seful de productie pune in laborator', pg_temp.incerc(pg_temp.pune('peciu-nou','2027-03-04')), 'a mers');
select pg_temp.v('program: seful de productie pune si in magazin', pg_temp.incerc(pg_temp.pune('dumbravita','2027-03-05')), 'a mers');
reset role;
select case when ok then 'bine   ' else 'GRESIT ' end || n || ' ' || ce || case when ok then '' else '  -> ' || coalesce(vazut,'null') end from r order by n;
select count(*) filter (where ok) || ' din ' || count(*) from r;
rollback;
