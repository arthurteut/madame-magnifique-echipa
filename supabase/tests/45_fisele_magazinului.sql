-- Probe pentru 0102, cu date inventate. Se rulează ca postgres pe baza locală (tools/banc/refa_baza.sh); totul se anulează la sfârșit.
\set ON_ERROR_STOP 1
\pset format unaligned
\pset tuples_only on
-- e1 responsabil la Porumbescu, e2 vânzător la Porumbescu, e5 responsabil la Dumbrăvița, f2 GM, a4 șofer
begin;
create or replace function pg_temp.eu(k text) returns text language plpgsql as $$ begin perform set_config('role','authenticated',true); perform set_config('request.jwt.claims', json_build_object('sub','00000000-0000-0000-0000-0000000000'||k,'role','authenticated')::text, true); perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-0000000000'||k,true); return '· '||k; end $$;
create or replace function pg_temp.refuz(q text, ce text) returns text language plpgsql as $$ declare e text; begin begin execute q; exception when others then e := sqlerrm; end; if e is null then raise exception 'NU A FOST REFUZAT: %', ce; end if; return 'ok refuz · '||ce||' → '||e; end $$;
create or replace function pg_temp.egal(a text, b text, ce text) returns text language plpgsql as $$ begin if a is distinct from b then raise exception 'GREȘIT %: așteptat %, primit %', ce, b, a; end if; return 'ok · '||ce||' = '||coalesce(a,'null'); end $$;
create or replace function pg_temp.n(r text, g text default null) returns text language sql as $$ select count(*)::text from jsonb_array_elements(public.fm_ecran('porumbescu')->'curatenie') c where c->>'ritm'=r and (g is null or c->>'gata'=g) $$;
create or replace function pg_temp.pr(t text) returns bigint language sql security definer as $$ select id from horeca.fm_produse where nume=t $$;
set local session_replication_role = replica;
insert into horeca.organizations(id,slug,nume,activa) values ('10000000-0000-0000-0000-000000000001','madame-magnifique','Proba',true) on conflict do nothing;
insert into horeca.locatii(organization_id,id,nume,tip,portal_space_id) values ('10000000-0000-0000-0000-000000000001','PORUMBESCU','Porumbescu','magazin','porumbescu') on conflict do nothing;
insert into public.clockings(user_id,space_id,clock_in) values ('00000000-0000-0000-0000-0000000000e2','porumbescu',now()),('00000000-0000-0000-0000-0000000000a4','porumbescu',now());
delete from public.space_hours where space_id='porumbescu';
insert into horeca.fm_puncte(organization_id,zona,titlu,ritm,ordine,acoperit_in) select '10000000-0000-0000-0000-000000000001',z,t,r,o,a::text[] from (values ('sala','Zilnic unu','zilnic',1,'{}'),('sala','Zilnic doi','zilnic',2,'{}'),('sala','Deja în fișă','zilnic',3,'{porumbescu}'),('terasa','Terasa','zilnic',4,'{}'),('sala','Luna','lunar',30,'{}')) v(z,t,r,o,a);
insert into horeca.fm_puncte(organization_id,zona,titlu,ritm,ordine) select '10000000-0000-0000-0000-000000000001','sala','Sapt '||g,'saptamanal',10+g from generate_series(1,14) g;
insert into horeca.fm_produse(organization_id,fisa,nume,unitate,ordine) values ('10000000-0000-0000-0000-000000000001','paine','Pâine K','kg',1),('10000000-0000-0000-0000-000000000001','paine','Baghetă B','buc',2),('10000000-0000-0000-0000-000000000001','patiserie','Croissant P','buc',3);
set local session_replication_role = origin;

\echo --- A. Cine
select pg_temp.eu('e5'); select pg_temp.refuz($$select public.fm_ecran('porumbescu')$$,'responsabilul altui magazin');
select pg_temp.eu('a4'); select pg_temp.refuz($$select public.fm_ecran('porumbescu')$$,'șoferul, chiar pontat aici');
select pg_temp.eu('e4'); select pg_temp.refuz($$select public.fm_ecran('porumbescu')$$,'nu e în tură');
select pg_temp.eu('f2'); select pg_temp.egal(public.fm_ecran('porumbescu')->>'drept','vede','conducerea vede'); select pg_temp.refuz($$select public.fm_zona('porumbescu','sala',true)$$,'conducerea nu completează'); select pg_temp.refuz($$select * from horeca.fm_bife$$,'tabelul direct');
select pg_temp.refuz($$select horeca.fm_curatenie(null,'porumbescu',current_date)$$,'funcția internă');
select pg_temp.eu('e2'); select pg_temp.egal(public.fm_ecran('porumbescu')->>'drept','scrie','omul din tură'); select pg_temp.refuz($$select public.fm_zona('porumbescu','sala',true)$$,'zonele le spune responsabilul');

\echo --- B. Curatenia
select pg_temp.egal(public.fm_ecran('porumbescu')->'zone'->0->>'are',null,'zona e de stabilit'); select pg_temp.egal(jsonb_array_length(public.fm_ecran('porumbescu')->'curatenie')::text,'0','nimic până nu răspunde responsabilul');
select pg_temp.eu('e1'); select public.fm_zona('porumbescu','sala',true); select public.fm_zona('porumbescu','terasa',false);
select pg_temp.eu('e2'); select pg_temp.egal(pg_temp.n('zilnic'),'2','fără terasă și fără ce e deja în altă fișă'); select pg_temp.egal(pg_temp.n('lunar'),'1','lunarul');
reset role; select pg_temp.egal((select count(*)::text from horeca.fm_curatenie('10000000-0000-0000-0000-000000000001','porumbescu','2027-03-01') where ritm='saptamanal'),'2','luni: 14 pe 7 zile'); select pg_temp.egal((select count(*)::text from horeca.fm_curatenie('10000000-0000-0000-0000-000000000001','porumbescu','2027-03-07') where ritm='saptamanal'),'14','duminică: tot ce a rămas');
insert into horeca.fm_bife(organization_id,punct_id,space_id,zi,facut_de) select organization_id,id,'porumbescu',case when ordine<13 then date '2027-03-01' else '2027-03-02' end,'00000000-0000-0000-0000-0000000000e2' from horeca.fm_puncte where ritm='saptamanal' and ordine<14;
select pg_temp.egal((select count(*) filter (where gata)||'/'||count(*) from horeca.fm_curatenie('10000000-0000-0000-0000-000000000001','porumbescu','2027-03-02') where ritm='saptamanal'),'1/2','marți: unul făcut, încă unul'); select pg_temp.egal((select string_agg(titlu,',') from horeca.fm_curatenie('10000000-0000-0000-0000-000000000001','porumbescu','2027-03-03') where ritm='saptamanal'),'Sapt 4,Sapt 5,Sapt 6','miercuri: 11 pe 5 zile');
select pg_temp.egal((select count(*)::text from horeca.fm_curatenie('10000000-0000-0000-0000-000000000001','porumbescu','2027-03-08') where ritm='saptamanal' and gata),'0','săptămâna nouă o ia de la capăt');
select pg_temp.eu('e2'); select set_config('t.p',(public.fm_ecran('porumbescu')->'curatenie'->0->>'id'),true); select public.fm_curat('porumbescu',current_setting('t.p')::bigint,true); select public.fm_curat('porumbescu',current_setting('t.p')::bigint,true);
select pg_temp.egal(pg_temp.n('zilnic','true'),'1','bifat o dată'); select public.fm_curat('porumbescu',current_setting('t.p')::bigint,false); select pg_temp.egal(pg_temp.n('zilnic','true'),'0','scos'); reset role; select pg_temp.egal((select count(*)::text from horeca.fm_bife where punct_id=current_setting('t.p')::bigint),'1','bifa scoasă rămâne în istoric');

\echo --- C. Numaratorile
select pg_temp.eu('e2');
select pg_temp.refuz(format($$select public.fm_trimite('porumbescu','paine',gen_random_uuid(),'[{"id":%s,"gasit":4,"hartie":5}]')$$,pg_temp.pr('Pâine K')),'kilogram fără bucăți');
select pg_temp.refuz(format($$select public.fm_trimite('porumbescu','paine',gen_random_uuid(),'[{"id":%s,"gasit":4}]')$$,pg_temp.pr('Baghetă B')),'lipsă, nu 0'); select pg_temp.refuz(format($$select public.fm_trimite('porumbescu','paine',gen_random_uuid(),'[{"id":%s,"gasit":4.5,"hartie":5}]')$$,pg_temp.pr('Baghetă B')),'jumătate de bucată');
select pg_temp.refuz(format($$select public.fm_trimite('porumbescu','paine',gen_random_uuid(),'[{"id":%s,"gasit":4,"hartie":5}]')$$,pg_temp.pr('Croissant P')),'produs din altă fișă'); select pg_temp.refuz($$select public.fm_trimite('porumbescu','paine',gen_random_uuid(),'[]')$$,'fișă goală');
select set_config('t.f',public.fm_trimite('porumbescu','paine','20000000-0000-4000-8000-000000000001',jsonb_build_array(jsonb_build_object('id',pg_temp.pr('Pâine K'),'gasit',11.4,'hartie',12,'bucati',9),jsonb_build_object('id',pg_temp.pr('Baghetă B'),'gasit',20,'hartie',20)))::text,true);
select pg_temp.egal(public.fm_trimite('porumbescu','paine','20000000-0000-4000-8000-000000000001','[]')::text,current_setting('t.f'),'a doua apăsare: aceeași fișă'); select pg_temp.egal(public.fm_ecran('porumbescu')->'azi'->0->'linii'->0->>'diferenta','-0.600','diferența o socotește baza');
reset role; select pg_temp.egal((select count(*)::text from public.notifications where user_id='00000000-0000-0000-0000-0000000000e1' and body like 'Diferență: Pâine K −0,6 kg'),'1','află responsabilul'); select pg_temp.egal((select nivel from horeca.semnale where motiv='fisa_diferenta'),'warning','în rezumat, nu roșu');
select pg_temp.eu('e2'); select public.fm_trimite('porumbescu','patiserie','20000000-0000-4000-8000-000000000002',jsonb_build_array(jsonb_build_object('id',pg_temp.pr('Croissant P'),'gasit',6,'hartie',6))); reset role; select pg_temp.egal((select count(*)::text from horeca.semnale where motiv='fisa_diferenta'),'1','fără diferență, fără semnal');
select pg_temp.eu('f2'); select pg_temp.refuz(format($$select public.fm_anuleaza(%s)$$,current_setting('t.f')),'conducerea nu anulează'); select pg_temp.eu('e2'); select public.fm_anuleaza(current_setting('t.f')::bigint); select pg_temp.egal(jsonb_array_length(public.fm_ecran('porumbescu')->'azi')::text,'1','rămâne cea bună'); reset role; select pg_temp.egal((select count(*)::text from horeca.fm_linii where numaratoare_id=current_setting('t.f')::bigint),'2','cea anulată rămâne în istoric');

\echo --- D. Degustarea
select pg_temp.eu('e2'); select public.mesaj_trimite('{"fel":"neconform","space_id":"porumbescu","motiv":"degustare","cheie":"20000000-0000-4000-8000-000000000003","text":"Pus la degustare: 2 buc Proba","linii":[{"nume":"Proba","unitate":"buc","cantitate":2}]}') > 0; select public.mesaj_trimite('{"fel":"neconform","space_id":"porumbescu","motiv":"rupt","cheie":"20000000-0000-4000-8000-000000000004","text":"Am scos de la vânzare: 1 buc Alta","linii":[{"nume":"Alta","unitate":"buc","cantitate":1}]}') > 0;
reset role; select pg_temp.egal((select string_agg(motiv,',' order by motiv) from public.rebut_linii where nume in ('Proba','Alta')),'degustare,rupt','motivul se păstrează');
select pg_temp.egal((select string_agg(e->>'ce',',') from jsonb_array_elements(horeca.gm_rebut('10000000-0000-0000-0000-000000000001',now())) e where e->>'ce' in ('Proba','Alta')),'Alta','la conducere numai rebutul');
do $$ begin if to_regprocedure('horeca.rebut_estimat(uuid,date,date)') is null then raise notice 'rebut_estimat lipsește aici, valoarea nu se probează'; else perform pg_temp.egal((select string_agg(produs,',') from horeca.rebut_estimat('10000000-0000-0000-0000-000000000001',current_date-2,current_date+1) where produs in ('Proba','Alta')),'Alta','valoarea rebutului fără degustare'); end if; end $$;
rollback;
