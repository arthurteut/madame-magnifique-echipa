-- Ecranul contabilității (0082): cine intră, documentele sensibile închise și apoi deschise pe rol, încărcarea, pașii, Gatekeeper-ul, redeschiderea.
-- Rulează după 0082, pe o bază de probă. Date inventate, totul se dă înapoi la final. Ultimul rând: „TOATE PROBELE AU TRECUT”.
\set ON_ERROR_STOP 1
\pset format unaligned
\pset tuples_only on
begin;
create function pg_temp.eu(k text) returns text language plpgsql as $$ declare u uuid; begin reset role; select user_id into strict u from public.profiles where username = k || '.c'; perform set_config('request.jwt.claims', json_build_object('sub',u,'role','authenticated')::text, true), set_config('request.jwt.claim.sub',u::text,true), set_config('role','authenticated',true); return '— ' || k; end $$;
create function pg_temp.refuz(q text, ce text, m text default null) returns text language plpgsql as $$ declare e text; begin begin execute q; exception when others then e := sqlerrm; end; if e is null then raise exception 'NU A FOST REFUZAT: %', ce; end if; if m is not null and e not like '%' || m || '%' then raise exception 'REFUZ DIN ALT MOTIV %: %', ce, e; end if; return 'OK refuz · ' || ce || ' → ' || e; end $$;
create function pg_temp.egal(a text, b text, ce text) returns text language plpgsql as $$ begin if a is distinct from b then raise exception 'GREȘIT %: așteptat %, primit %', ce, b, a; end if; return 'OK · ' || ce || ' = ' || coalesce(a,'null'); end $$;
set local session_replication_role = replica;
insert into horeca.organizations(id,slug,nume,activa) values ('10000000-0000-0000-0000-000000000001','madame-magnifique','Proba',true);
insert into horeca.locatii(organization_id,id,nume,tip,portal_space_id) values ('10000000-0000-0000-0000-000000000001','MAG-A','Magazin A','magazin','porumbescu'),('10000000-0000-0000-0000-000000000001','MAG-B','Magazin B','magazin','dumbravita'),('10000000-0000-0000-0000-000000000001','LAB-A','Laborator A','laborator','peciu-nou');
insert into public.roles(code,name,is_admin,sees_all) values ('PRB','Administrator de probă',true,true);
insert into auth.users(id,email) select ('00000000-0000-0000-0000-0000000002' || lpad(n::text,2,'0'))::uuid, n || '@c' from generate_series(1,14) n;
insert into public.profiles(user_id,username,full_name,role_code) select ('00000000-0000-0000-0000-0000000002' || lpad(n::text,2,'0'))::uuid, u || '.c', 'Om ' || n, r from (values (1,'gm','GM'),(2,'ec','EC'),(3,'adm','ADM'),(4,'ae','AE'),(5,'rl','RL'),(6,'sp','SP'),(7,'gd','GD'),(8,'log','LOG'),(9,'v','V'),(10,'admin','PRB'),(11,'ecafara','EC'),(12,'gmafara','GM'),(13,'ec2','EC'),(14,'admafara','ADM')) v(n,u,r);
insert into horeca.organization_members(organization_id,user_id,rol) select '10000000-0000-0000-0000-000000000001', user_id, case username when 'ec.c' then 'finance' when 'ec2.c' then 'finance' when 'ae.c' then 'finance' else 'owner' end from public.profiles where username in ('gm.c','ec.c','ec2.c','adm.c','admin.c','ae.c');
insert into horeca.conta_cerinte(organization_id,cod,nume,sursa,ritm,pas,pe,multiplu,pastrare_ani,activ,pozitie,sensibil) select '10000000-0000-0000-0000-000000000001', v.*, v.cod <> 'inventar' from (values
 ('balanta','Balanța de verificare','softpro','lunar','balanta','firma',false,5,true,1),('extras','Extras de cont','banca','lunar','extrase','cont',false,5,true,2),('d112','Declarația 112','spv','lunar','salarii','firma',false,5,true,3),('plata_taxe','Dovada plății taxelor','banca','lunar','salarii','firma',true,5,true,4),('inventar','Fișa de inventar','gesto','lunar','inventare','magazin',false,5,true,5),('d100','Declarația 100','spv','trimestrial',null,'firma',false,5,true,6),('situatii_anuale','Bilanțul','softpro','anual',null,'firma',false,10,true,7),('altele','Alt document','alta','la_nevoie',null,'firma',true,5,true,8)) v(cod,nume,sursa,ritm,pas,pe,multiplu,pastrare_ani,activ,pozitie);
set local session_replication_role = origin;
create temp table v(k text primary key, x text); create temp table om as select replace(username,'.c','') k, user_id from public.profiles where username like '%.c'; grant all on v, om to authenticated, anon;
create function pg_temp.tine(kk text, xx text) returns text language sql as $$ insert into v values (kk,xx) on conflict (k) do update set x=excluded.x returning 'ok · ' || k $$;
create function pg_temp.g(kk text) returns text language sql stable as $$ select x from v where k = kk $$;
-- pasii paginii: cale, fișier, confirmare. Rulează cu drepturile celui intrat.
create function pg_temp.bilet(kk text, fel text, luna text, extra jsonb default '{}', continut text default null) returns text language plpgsql as $$ declare j jsonb; begin
 j := public.conta_incarca(jsonb_build_object('fel',fel,'luna',luna,'fisier',kk || '.pdf','sha256',encode(sha256(convert_to(coalesce(continut,kk),'utf8')),'hex')) || extra);
 perform pg_temp.tine(kk,j->>'id'), pg_temp.tine(kk || '#',j->>'cale'); return 'ok · bilet ' || kk; end $$;
create function pg_temp.pune(kk text) returns text language plpgsql as $$ begin insert into storage.objects(bucket_id,name) values ('contabilitate',pg_temp.g(kk || '#')); perform public.conta_incarcat(pg_temp.g(kk)::uuid); return 'ok · încărcat ' || kk; end $$;
create function pg_temp.urca(kk text, fel text, luna text, extra jsonb default '{}') returns text language plpgsql as $$ begin perform pg_temp.bilet(kk,fel,luna,extra); return pg_temp.pune(kk); end $$;
create function pg_temp.verifica(kk text, cu text default null) returns text language plpgsql as $$ begin perform public.conta_deschide(pg_temp.g(kk)::uuid); perform public.conta_valideaza(pg_temp.g(kk)::uuid,(select user_id from om where k = cu)); return 'ok · validat ' || kk; end $$;
create function pg_temp.stare(kk text) returns text language sql stable as $$ select stare from horeca.conta_documente where id = pg_temp.g(kk)::uuid $$;
create function pg_temp.vad(kk text) returns text language sql volatile as $$ select count(*)::text from storage.objects where bucket_id='contabilitate' and name = pg_temp.g(kk || '#') $$;

create function pg_temp.camp(luna text, f text, c text) returns text language sql volatile as $$ select string_agg(distinct x->>c, ',') from jsonb_array_elements(public.conta_ecran(luna::date)->'locuri') x where x->>'fel' = f $$;
\echo --- 0. Până hotărăște conducerea: documentele sensibile sunt închise și pentru EC, și pentru ADM
reset role; insert into horeca.conta_conturi_banca(organization_id,banca,ultimele4,valuta,din_luna) values ('10000000-0000-0000-0000-000000000001','Banca Ascunsă','4321','RON','2026-01-01');
insert into horeca.conta_documente(id,organization_id,cod,luna,multiplu,sursa,nume_fisier,extensie,cale,sha256,stare,incarcat_de) select '30000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','d112','2026-08-01',false,'spv','secret.pdf','pdf','cale-secreta.pdf',repeat('b',64),'incarcat',user_id from om where k='gm';
insert into storage.objects(bucket_id,name) values ('contabilitate','cale-secreta.pdf');
do $$ declare k text; n int; f text; begin foreach k in array array['ec','adm'] loop perform pg_temp.eu(k);
 foreach f in array array['balanta','extras','d112','plata_taxe','d100','situatii_anuale','altele'] loop perform pg_temp.refuz(format('select public.conta_incarca(%L)',jsonb_build_object('fel',f,'luna','2026-12-01','fisier','x.pdf','sha256',repeat('c',64))),k || ' încarcă ' || f,'închis pentru contul tău'); end loop;
 select count(*) into n from horeca.conta_documente; if n <> 0 then raise exception '% vede documente sensibile', k; end if; select count(*) into n from horeca.conta_conturi_banca; if n <> 0 then raise exception '% vede conturi', k; end if;
 perform pg_temp.refuz($q$select public.conta_deschide('30000000-0000-0000-0000-000000000001')$q$,k,'închis pentru contul tău'), pg_temp.refuz($q$select public.conta_valideaza('30000000-0000-0000-0000-000000000001')$q$,k,'închis pentru contul tău');
 perform pg_temp.refuz($q$select public.conta_pas_gata('2026-08-01','salarii')$q$,k,'închis pentru contul tău'), pg_temp.refuz($q$select public.conta_cont_banca('Alta','1111','RON','2026-01-01')$q$,k,'închise pentru contul tău');
 perform pg_temp.refuz($q$insert into horeca.conta_acces(organization_id,cod,rol,hotarat_la) values ('10000000-0000-0000-0000-000000000001','d112','EC','2026-12-30')$q$,k || ' își dă singur acces','permission denied');
 select count(*) into n from storage.objects where bucket_id = 'contabilitate'; if n <> 0 then raise exception '% vede fișiere', k; end if;
 if public.conta_ecran('2026-08-01')::text ~ 'secret|4321|Ascunsă|30000000-0000' then raise exception '% primește date din documente închise', k; end if; end loop; end $$;
select pg_temp.eu('ec'); select pg_temp.egal(pg_temp.camp('2026-08-01','d112','stare') || ' ' || pg_temp.camp('2026-08-01','d112','acces'),'incarcat false','se vede numai starea'); select pg_temp.egal(public.conta_am(),'EC','EC are pagina în meniu'); select pg_temp.egal(public.conta_ecran('2026-08-01')->>'acces_nehotarat','true','ecranul știe că accesul nu e hotărât');
select pg_temp.egal(public.conta_ecran('2026-08-01')->'feluri'->0->>'fel' || jsonb_array_length(public.conta_ecran('2026-08-01')->'feluri'),'inventar1','se poate încărca numai inventarul');
select pg_temp.eu('gm'); select public.conta_deschide('30000000-0000-0000-0000-000000000001')->>'cale'; select pg_temp.egal((select count(*)::text from storage.objects where name='cale-secreta.pdf'),'1','conducerea deschide și acum');
\echo --- 0b. Hotărâre de probă: EC tot, ADM fără salarii, D112 și extrase
reset role; insert into horeca.conta_acces(organization_id,cod,rol,hotarat_la) select organization_id,cod,'EC',date '2026-12-30' from horeca.conta_cerinte where sensibil union all select organization_id,cod,'ADM',date '2026-12-30' from horeca.conta_cerinte where sensibil and cod not in ('d112','extras');
select pg_temp.eu('adm'); select pg_temp.refuz($$select public.conta_deschide('30000000-0000-0000-0000-000000000001')$$,'ADM nu deschide D112','închis pentru contul tău'); select pg_temp.egal((select count(*)::text from storage.objects where name='cale-secreta.pdf'),'0','ADM nu vede fișierul');
select pg_temp.egal(pg_temp.camp('2026-08-01','extras','eticheta') || pg_temp.camp('2026-08-01','extras','acces'),'false','ADM nu vede contul bancar'); select pg_temp.egal(pg_temp.camp('2026-08-01','balanta','acces'),'true','ADM lucrează balanța');
select pg_temp.refuz($$select public.conta_pas_gata('2026-08-01','salarii')$$,'ADM nu bifează salariile','închis pentru contul tău'); select pg_temp.refuz($$select public.conta_pas_gata('2026-08-01','inchisa')$$,'lista de lipsuri nu spune contul bancar','Extras de cont,');
select pg_temp.eu('ec'); select public.conta_deschide('30000000-0000-0000-0000-000000000001')->>'nume'; select pg_temp.egal((select count(*)::text from storage.objects where name='cale-secreta.pdf'),'1','EC deschide D112'); select public.conta_valideaza('30000000-0000-0000-0000-000000000001');
-- un drept luat înapoi închide și linkul deja cerut
reset role; delete from horeca.conta_acces where rol='EC' and cod='d112'; select pg_temp.eu('ec'); select pg_temp.egal((select count(*)::text from storage.objects where name='cale-secreta.pdf'),'0','dreptul retras închide pe loc');
-- restul probelor: amândouă rolurile au acces peste tot
reset role; insert into horeca.conta_acces(organization_id,cod,rol,hotarat_la) select organization_id,cod,x,date '2026-12-30' from horeca.conta_cerinte, unnest(array['EC','ADM']) x where sensibil on conflict do nothing; delete from horeca.conta_conturi_banca;

\echo --- A. Încărcarea
select pg_temp.eu('ec');
select pg_temp.refuz($$select pg_temp.bilet('x','balanta','2026-11-15')$$,'zi în loc de lună','luna și anul');
select pg_temp.refuz($$select pg_temp.bilet('x','extras','2026-11-01')$$,'extras fără cont','contul bancar');
select pg_temp.refuz($$select pg_temp.bilet('x','inventar','2026-11-01')$$,'inventar fără magazin','magazinul');
select pg_temp.refuz($$select pg_temp.bilet('x','inventar','2026-11-01','{"magazin":"LAB-A"}')$$,'inventar pe laborator','nu este în listă');
select pg_temp.refuz($$select pg_temp.bilet('x','balanta','2026-11-01','{"fisier":"virus.exe"}')$$,'alt tip de fișier','PDF, Excel');
select pg_temp.refuz($$select pg_temp.bilet('x','altele','2026-11-01')$$,'alt document fără titlu','ce este documentul');
select pg_temp.refuz($$select pg_temp.bilet('x','d100','2026-11-01')$$,'trimestrial pe altă lună','ultima lună');
select pg_temp.bilet('bal','balanta','2026-11-01');
select pg_temp.refuz(format('select public.conta_incarcat(%L)',pg_temp.g('bal')),'confirmare fără fișier','nu a ajuns');
select pg_temp.refuz($$insert into storage.objects(bucket_id,name) values ('contabilitate','altundeva.pdf')$$,'fișier pus pe altă cale','row-level security');
select pg_temp.pune('bal'); select pg_temp.egal(pg_temp.stare('bal'),'incarcat','starea după încărcare');
select pg_temp.refuz(format('insert into storage.objects(bucket_id,name) values (''contabilitate'',%L)',pg_temp.g('bal#') || 'x'),'al doilea fișier după confirmare','row-level security');
select pg_temp.refuz($$select pg_temp.bilet('dublu','balanta','2026-11-01','{"inlocuieste":true}','bal')$$,'același fișier de două ori','deja încărcat');
select pg_temp.refuz($$select pg_temp.bilet('bal2','balanta','2026-11-01')$$,'al doilea document pe aceeași lună','Înlocuiește');

\echo --- B. Fișierul se deschide numai cu urmă în jurnal
select pg_temp.egal(pg_temp.vad('bal'),'0','EC fără deschidere în jurnal nu vede fișierul');
select pg_temp.refuz(format('select public.conta_valideaza(%L)',pg_temp.g('bal')),'validare fără deschidere','Deschide documentul');
select public.conta_deschide(pg_temp.g('bal')::uuid)->>'secunde';
select pg_temp.egal(pg_temp.vad('bal'),'1','după deschidere fișierul se vede'); select pg_temp.egal(pg_temp.stare('bal'),'in_verificare','starea după deschidere');
select pg_temp.eu('ec2'); select pg_temp.egal(pg_temp.vad('bal'),'0','deschiderea unuia nu deschide pentru altul');
select pg_temp.eu('ec'); select public.conta_valideaza(pg_temp.g('bal')::uuid); select pg_temp.egal(pg_temp.stare('bal'),'validat','starea după Done');
delete from storage.objects where name = pg_temp.g('bal#'); update storage.objects set name = 'mutat.pdf' where name = pg_temp.g('bal#');
reset role; select pg_temp.egal((select count(*)::text from storage.objects where name = pg_temp.g('bal#')),'1','EC nu poate șterge sau muta fișierul');

\echo --- C. Cine nu are ce căuta
do $$ declare k text; t text; n int; begin foreach k in array array['admafara','ae','rl','sp','gd','log','v','admin','ecafara','gmafara'] loop perform pg_temp.eu(k);
 foreach t in array array['conta_cerinte','conta_acces','conta_conturi_banca','conta_termene','conta_documente','conta_pasi','conta_jurnal'] loop execute 'select count(*) from horeca.' || t into n; if n <> 0 then raise exception '% vede %', k, t; end if; end loop;
 select count(*) into n from storage.objects where bucket_id = 'contabilitate'; if n <> 0 then raise exception '% vede fișiere', k; end if;
 if public.conta_am() is not null then raise exception '% are pagina în meniu', k; end if; perform pg_temp.refuz('select public.conta_ecran()',k), pg_temp.refuz(format('select public.conta_deschide(%L)',pg_temp.g('bal')),k), pg_temp.refuz($q$select public.conta_incarca('{"fel":"balanta"}')$q$,k), pg_temp.refuz($q$select public.conta_pas_gata('2026-11-01','balanta')$q$,k), pg_temp.refuz($q$select public.conta_stare('2026-11-01')$q$,k), pg_temp.refuz($q$select public.conta_redeschide('2026-11-01','motiv lung')$q$,k);
 perform pg_temp.refuz($q$insert into storage.objects(bucket_id,name) values ('contabilitate','x.pdf')$q$,k); end loop; end $$;
select 'OK · ADM din afara firmei, AE, RL, SP, GD, LOG, V, un admin care nu e GM și conturile EC/GM din afara firmei: 0 rânduri, 0 fișiere, toate funcțiile refuzate';
reset role; create policy "prea larga" on storage.objects for all to authenticated using (public.is_admin()) with check (public.is_admin());
select pg_temp.eu('admin'); select pg_temp.egal(pg_temp.vad('bal'),'0','o politică largă pentru administratori adăugată mai târziu nu deschide bucketul');
reset role; grant select on storage.objects to anon; set role anon; select pg_temp.egal((select count(*)::text from storage.objects),'0','fără cont, fără eroare și fără fișiere'); select pg_temp.refuz('select public.conta_ecran()','fără cont','permission denied');
reset role;
select pg_temp.eu('gm'); select pg_temp.refuz($$select pg_temp.bilet('x','balanta','2026-10-01')$$,'GM nu încarcă','contabilitatea'); select pg_temp.refuz($$select public.conta_pas_gata('2026-11-01','balanta')$$,'GM nu bifează pașii','contabilitatea');
select public.conta_deschide(pg_temp.g('bal')::uuid)->>'nume'; select pg_temp.egal(pg_temp.vad('bal'),'1','GM deschide documentul');
select pg_temp.eu('ec'); select pg_temp.egal((select count(*)::text from horeca.conta_jurnal),'0','EC nu citește jurnalul deschiderilor');
select pg_temp.refuz($$update horeca.conta_documente set stare='validat'$$,'scriere directă în tabel','permission denied');

\echo --- D. Pașii
select public.conta_pas_gata('2026-11-01','balanta'); select public.conta_pas_gata('2026-11-01','balanta');
select pg_temp.egal(public.conta_ecran('2026-11-01')->'pasi'->0->>'gata','true','balanța bifată, a doua apăsare nu strică nimic');
select pg_temp.refuz($$select public.conta_pas_gata('2026-11-01','extrase')$$,'extrase fără listă de conturi','de_stabilit');
select pg_temp.tine('c1',public.conta_cont_banca('Banca Proba','1234','RON','2026-01-01')::text), pg_temp.tine('c2',public.conta_cont_banca('Banca Proba','5678','EUR','2026-01-01')::text), pg_temp.tine('c3',public.conta_cont_banca('Banca Veche','9999','RON','2026-01-01','2026-06-01')::text);
select pg_temp.refuz($$select public.conta_cont_banca('Banca Proba','RO49AAAA1B31007593840000','RON','2026-01-01')$$,'IBAN întreg');
select pg_temp.urca('e1','extras','2026-11-01',jsonb_build_object('cont',pg_temp.g('c1'))), pg_temp.verifica('e1');
select pg_temp.refuz($$select public.conta_pas_gata('2026-11-01','extrase')$$,'lipsește un cont; contul închis nu se cere','5678 · EUR).');
select pg_temp.urca('e2','extras','2026-11-01',jsonb_build_object('cont',pg_temp.g('c2'))), pg_temp.verifica('e2'); select public.conta_pas_gata('2026-11-01','extrase');
select pg_temp.urca('d1','d112','2026-11-01'), pg_temp.verifica('d1'), pg_temp.urca('t1','plata_taxe','2026-11-01'), pg_temp.urca('t2','plata_taxe','2026-11-01'), pg_temp.verifica('t1');
select pg_temp.refuz($$select public.conta_pas_gata('2026-11-01','salarii')$$,'o dovadă din două neverificată','Dovada'); select pg_temp.verifica('t2'); select public.conta_pas_gata('2026-11-01','salarii');
select pg_temp.urca('i1','inventar','2026-11-01','{"magazin":"MAG-A"}'), pg_temp.urca('i2','inventar','2026-11-01','{"magazin":"MAG-B"}');
select pg_temp.refuz($$select pg_temp.verifica('i1')$$,'inventar fără omul din secție','cu cine'); select pg_temp.refuz($$select pg_temp.verifica('i1','v')$$,'inventar lămurit cu un vânzător','cu cine');
select pg_temp.refuz($$select public.conta_pas_gata('2026-11-01','inchisa')$$,'închidere cu documente nevalidate','Mai trebuie');
select pg_temp.verifica('i1','rl'), pg_temp.verifica('i2','rl');
select pg_temp.refuz($$select public.conta_pas_gata('2026-11-01','inchisa')$$,'închidere cu pas nebifat','inventare'); select public.conta_pas_gata('2026-11-01','inventare');
select pg_temp.refuz($$select public.conta_pas_gata(date_trunc('month',now() at time zone 'Europe/Bucharest')::date,'balanta')$$,'luna în curs','nu s-a terminat');

\echo --- E. Gatekeeper
reset role; insert into horeca.bonuri_corectie(organization_id,locatie_id,raport,sablon,nume_fisier,de_la,pana_la,randuri) values ('10000000-0000-0000-0000-000000000001','MAG-A','vanzari','proba','proba.xlsx','2026-11-01','2026-11-30','[{"rand":1}]');
select pg_temp.eu('ec'); select pg_temp.refuz($$select public.conta_pas_gata('2026-11-01','inchisa')$$,'închidere cu bon de corecție deschis','1 bonuri');
reset role; update horeca.bonuri_corectie set rezolvat_la = now();
set local session_replication_role = replica;
insert into horeca.pnl_snapshots(id,organization_id,perioada_start,perioada_end,nivel,sursa_export,hash_date_intrare) values ('20000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','2026-11-01','2026-11-30','consolidat','proba',repeat('a',64));
insert into horeca.pnl_lines(snapshot_id,organization_id,categorie,subcategorie,suma_neta,sursa,status_sursa,comentariu) values ('20000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','OPEX','chirie',777123,'proba','de_stabilit','lipsește 777123 lei');
set local session_replication_role = origin;
select pg_temp.eu('ec'); select pg_temp.refuz($$select public.conta_pas_gata('2026-11-01','inchisa')$$,'închidere cu linie de_stabilit','1 rânduri');
select pg_temp.egal((public.conta_ecran('2026-11-01')::text like '%777%')::text,'false','EC nu vede nicio sumă din P&L');
select pg_temp.egal((select count(*)::text from horeca.pnl_lines),'0','EC nu citește liniile P&L direct');
select pg_temp.eu('adm'); select pg_temp.egal(public.conta_ecran('2026-11-01')->>'drept','EC','ADM are dreptul de lucru al contabilității');
select pg_temp.egal(public.conta_ecran('2026-11-01')->'gatekeeper'->'de_lamurit'->0->>'ce','chirie','ADM vede rândul neclar'); select pg_temp.egal((public.conta_ecran('2026-11-01')::text like '%777%')::text,'false','ADM nu vede nicio sumă din P&L');
select pg_temp.refuz($$select public.conta_pas_gata('2026-11-01','inchisa')$$,'nici ADM nu închide luna peste un rând neclar','1 rânduri');
select pg_temp.egal((select count(*)::text from horeca.pnl_lines),'0','ADM nu citește liniile P&L'); select pg_temp.egal(coalesce(horeca.pnl_drept('10000000-0000-0000-0000-000000000001'),'niciunul'),'niciunul','dreptul ADM la P&L rămâne zero');
select pg_temp.urca('adm1','balanta','2026-09-01');
select pg_temp.verifica('adm1'); select pg_temp.egal(pg_temp.vad('adm1'),'1','ADM deschide fișierul'); select public.conta_pas_gata('2026-09-01','balanta');
select pg_temp.refuz($$select public.conta_redeschide('2026-11-01','motiv lung')$$,'ADM nu redeschide luna','conducerea'); select pg_temp.egal((select count(*)::text from horeca.conta_jurnal),'0','ADM nu citește jurnalul deschiderilor');
reset role; set local session_replication_role = replica; update horeca.pnl_lines set status_sursa='ok'; set local session_replication_role = origin;
select pg_temp.eu('ec'); select pg_temp.egal(public.conta_ecran('2026-11-01')->'gatekeeper'->>'stare','curat','Gatekeeper după lămurire');

\echo --- F. Închiderea, înlocuirea, redeschiderea
select pg_temp.bilet('tarziu','balanta','2026-11-01','{"inlocuieste":true}');
select public.conta_pas_gata('2026-11-01','inchisa');
select pg_temp.refuz($$select pg_temp.pune('tarziu')$$,'fișier pornit înainte și terminat după închidere','Luna este închisă'); select pg_temp.refuz($$select pg_temp.bilet('b9','balanta','2026-11-01','{"inlocuieste":true}')$$,'înlocuire în luna închisă','Luna este închisă');
select pg_temp.urca('alt','altele','2026-11-01','{"titlu":"Notificare proba"}'); select pg_temp.egal(pg_temp.stare('alt'),'incarcat','un document care nu ține de închidere intră și după');
select pg_temp.refuz($$select public.conta_redeschide('2026-11-01','am greșit balanța')$$,'EC nu redeschide singur','conducerea'); select public.conta_cere_redeschidere('2026-11-01','am greșit balanța');
select pg_temp.eu('gm'); select pg_temp.egal((select count(*)::text from public.notifications where kind='contabilitate'),'2','GM anunțat de închidere și de cerere');
select pg_temp.egal((public.conta_stare('2026-11-01')->>'culoare') || ' ' || (public.conta_stare('2026-10-01')->>'culoare'),'verde gri','starea pentru Firma azi');
select pg_temp.egal(public.conta_ecran('2026-11-01')->'redeschidere_ceruta'->>'motiv','am greșit balanța','GM vede motivul cererii');
select pg_temp.refuz($$select public.conta_redeschide('2026-11-01','')$$,'redeschidere fără motiv','motivul'); select public.conta_redeschide('2026-11-01','balanța era a altei luni');
select pg_temp.eu('ec'); select pg_temp.egal((select count(*)::text from horeca.conta_pasi where luna='2026-11-01'),'4','după redeschidere cei patru pași rămân');
select pg_temp.urca('bal3','balanta','2026-11-01','{"inlocuieste":true}');
select pg_temp.egal(pg_temp.stare('bal') || ' ' || pg_temp.stare('bal3') || ' v' || (select versiune from horeca.conta_documente where id=pg_temp.g('bal3')::uuid),'inlocuit incarcat v2','versiunea veche rămâne');
select pg_temp.egal((select string_agg(pas,', ' order by pas) from horeca.conta_pasi where luna='2026-11-01'),'extrase, inventare, salarii','s-a redeschis numai pasul balanței');
select pg_temp.verifica('bal3'); select public.conta_pas_gata('2026-11-01','balanta'); select public.conta_pas_gata('2026-11-01','inchisa');
select pg_temp.eu('gm'); select pg_temp.egal((select count(*)::text from horeca.conta_jurnal where fapta in ('luna_inchisa','luna_redeschisa')),'3','jurnalul păstrează închis, redeschis, închis');
select pg_temp.egal((select x->>'pastrat_pana' from jsonb_array_elements(public.conta_ecran('2026-11-01')->'istoric') x where x->>'id'=pg_temp.g('bal3')),'2032-06-30','păstrare 5 ani pentru 2026');
reset role; select pg_temp.refuz('delete from horeca.conta_jurnal','jurnalul nu se șterge nici de proprietarul bazei','nu se modifică'); select pg_temp.refuz('truncate horeca.conta_jurnal','jurnalul nu se golește','nu se modifică'); select pg_temp.refuz(format('delete from horeca.conta_documente where id=%L',pg_temp.g('bal')),'documentul nu se șterge','se înlocuiește');

\echo --- G. Lună fără Gatekeeper
select pg_temp.eu('ec'); select pg_temp.egal(public.conta_ecran('2026-10-01')->'gatekeeper'->>'stare','nerulat','fără P&L pe lună se spune nerulat, nu curat');
select pg_temp.egal((select string_agg(x->>'termen',',') from jsonb_array_elements(public.conta_ecran('2026-11-01')->'locuri') x where x->>'fel'='d112'),'de_stabilit','termen nescris'); select public.conta_termen('d112','2026-11-01','2026-12-21');
select pg_temp.egal((select string_agg(x->>'termen',',') from jsonb_array_elements(public.conta_ecran('2026-11-01')->'locuri') x where x->>'fel'='d112'),'2026-12-21','termen scris de EC');
reset role; rollback;
\echo TOATE PROBELE AU TRECUT
