-- Ecranul depozitului (0077). Rulează după 0057-0070, 0075 și 0077, cu sau fără 0071-0074, fabrică și 0078-0081, pe o bază de probă.
-- Date INVENTATE; la sfârșit totul se dă înapoi.
\set ON_ERROR_STOP 1
\pset format unaligned
\pset tuples_only on
begin;
create function pg_temp.eu(k text) returns text language plpgsql as $$ declare u uuid; begin reset role; select user_id into strict u from public.profiles where username = k || '.p'; perform set_config('request.jwt.claims', json_build_object('sub',u,'role','authenticated')::text, true), set_config('request.jwt.claim.sub',u::text,true), set_config('role','authenticated',true); return '— ' || k; end $$;
create function pg_temp.refuz(q text, ce text, m text default null) returns text language plpgsql as $$ declare e text; begin begin execute q; exception when others then e := sqlerrm; end; if e is null then raise exception 'NU A FOST REFUZAT: %', ce; end if; if m is not null and e not like '%' || m || '%' then raise exception 'REFUZ DIN ALT MOTIV %: %', ce, e; end if; return 'OK refuz · ' || ce || ' → ' || e; end $$;
create function pg_temp.egal(a text, b text, ce text) returns text language plpgsql as $$ begin if a is distinct from b then raise exception 'GREȘIT %: așteptat %, primit %', ce, b, a; end if; return 'OK · ' || ce || ' = ' || coalesce(a,'null'); end $$;
set local session_replication_role = replica;
insert into horeca.organizations(id,slug,nume,activa) values ('10000000-0000-0000-0000-000000000001','madame-magnifique','Proba',true);
insert into horeca.locatii(organization_id,id,nume,tip,portal_space_id) values ('10000000-0000-0000-0000-000000000001','PORUMBESCU','Porumbescu','magazin','porumbescu'),('10000000-0000-0000-0000-000000000001','LAB-PECIU','Peciu','laborator','peciu-nou');
insert into auth.users(id,email) select ('00000000-0000-0000-0000-0000000001' || lpad(n::text,2,'0'))::uuid, n || '@x' from generate_series(1,11) n;
insert into public.profiles(user_id,username,full_name,role_code) select ('00000000-0000-0000-0000-0000000001' || lpad(n::text,2,'0'))::uuid, u || '.p', 'Om ' || n, r from (values (1,'gd','GD'),(2,'rl1','RL'),(3,'rl2','RL'),(4,'sp','SP'),(5,'log1','LOG'),(6,'log2','LOG'),(7,'ec','EC'),(8,'adm','ADM'),(9,'vanz','V'),(10,'patiser','PPT'),(11,'inloc','SP')) v(n,u,r);
insert into public.profile_spaces(user_id,space_id) select user_id, case username when 'rl1.p' then 'porumbescu' when 'rl2.p' then 'dumbravita' when 'vanz.p' then 'porumbescu' end from public.profiles where username in ('rl1.p','rl2.p','vanz.p');
insert into public.cmd_sectii_oameni(user_id,sectie) select user_id,'patiserie' from public.profiles where username='sp.p';
insert into public.profile_roles(user_id,role_code) select user_id,'GD' from public.profiles where username='inloc.p';
set local session_replication_role = origin;
create temp table o as select replace(username,'.p','') username, user_id from public.profiles; create temp table v(k text primary key, x text); grant all on o, v to authenticated;
create function pg_temp.tine(kk text, xx text) returns text language sql as $$ insert into v values (kk,xx) on conflict (k) do update set x=excluded.x returning 'ok · ' || k $$;
create function pg_temp.g(kk text) returns text language sql stable as $$ select x from v where k = kk $$;

\echo --- A. Nomenclator
select pg_temp.eu('gd');
select pg_temp.tine('faina', public.dep_articol('Făină proba','materie_prima','kg',50)), pg_temp.tine('cutie', public.dep_articol('Cutie proba','ambalaj','buc',null)), pg_temp.tine('lapte', public.dep_articol('Lapte proba','materie_prima','l',10));
select pg_temp.refuz('select public.dep_articol(''faina  PROBA'',''materie_prima'',''kg'')','același produs scris altfel','există deja');
select pg_temp.eu('rl1'); select pg_temp.refuz('select public.dep_articol(''X proba'',''consumabil'',''buc'')','RL nu schimbă nomenclatorul','gestionarului');

\echo --- B. Necesare din doua locuri, unitati diferite
select public.necesar_trimite('porumbescu',null,'lunar','[{"nume":"faina proba","cantitate":20,"unitate":"kg"},{"nume":"Cutie proba","cantitate":2,"unitate":"bax"}]') > 0;
select public.necesar_trimite('porumbescu',null,'lunar','[{"nume":"Faina Proba","cantitate":25,"unitate":"kg"}]') > 0;
select pg_temp.egal((select string_agg(x->>'nume' || ' ' || (x->>'cantitate'), ', ' order by x->>'nume') from jsonb_array_elements(public.necesar_ale_mele('porumbescu')) x),'Cutie proba 2, Făină proba 25','retrimiterea corectează, nu adună');
select pg_temp.refuz('select public.necesar_trimite(''dumbravita'',null,''punctual'',''[{"nume":"Făină proba","cantitate":1,"unitate":"kg","pana_la":"2099-01-01"}]'')','RL pentru alt magazin','responsabilul');
select pg_temp.refuz('select public.necesar_trimite(''porumbescu'',null,''punctual'',''[{"nume":"Făină proba","cantitate":1,"unitate":"kg"}]'')','punctual fără termen','până când');
select pg_temp.eu('vanz'); select pg_temp.refuz('select public.necesar_trimite(''porumbescu'',null,''lunar'',''[{"nume":"Făină proba","cantitate":1,"unitate":"kg"}]'')','vânzătorul','responsabilul');
select pg_temp.eu('rl2'); select public.necesar_trimite('dumbravita',null,'lunar','[{"nume":"Făină proba","cantitate":500,"unitate":"g"}]') > 0;
select pg_temp.eu('sp'); select public.necesar_trimite('peciu-nou','patiserie','punctual','[{"nume":"Făină proba","cantitate":1,"unitate":"sac","pana_la":"2099-01-01","urgent":true},{"nume":"lapte de proba","cantitate":4,"unitate":"l","pana_la":"2099-01-01","urgent":true}]') > 0;
select pg_temp.refuz('select public.necesar_trimite(''peciu-nou'',''brutarie'',''lunar'',''[{"nume":"Făină proba","cantitate":1,"unitate":"kg"}]'')','SP pentru altă secție','șeful secției');

select pg_temp.eu('rl1'); select pg_temp.egal((select string_agg(x->>'space', ',') from jsonb_array_elements(public.necesar_locurile_mele()) x),'porumbescu','RL cere numai pentru magazinul lui');
select pg_temp.eu('sp'); select pg_temp.egal((select string_agg((x->>'space') || '/' || (x->>'sectie'), ',') from jsonb_array_elements(public.necesar_locurile_mele()) x),'peciu-nou/patiserie','SP cere numai pentru secția lui');
select pg_temp.eu('vanz'); select pg_temp.egal(public.necesar_locurile_mele()::text,'[]','vânzătorul nu are pagina');

\echo --- C. Depozitul lamureste, apoi aduna
select pg_temp.eu('gd');
select pg_temp.egal((select string_agg((x->>'nume') || ' ' || (x->>'unitate'), ', ' order by x->>'nume') from jsonb_array_elements(public.dep_ecran()->'de_lamurit') x),'Cutie proba bax, Făină proba sac, lapte de proba l','ce nu se poate calcula nu se ghicește');
select pg_temp.refuz(format('select public.dep_aduna(%L,''furnizor'')',pg_temp.g('faina')),'adunare cu unitate necunoscută','Lămurește');
select pg_temp.tine('sac',(select x->>'necesar' from jsonb_array_elements(public.dep_ecran()->'de_lamurit') x where x->>'unitate'='sac')), pg_temp.tine('nl',(select x->>'necesar' from jsonb_array_elements(public.dep_ecran()->'de_lamurit') x where x->>'nume'='lapte de proba'));
select public.dep_lamureste(pg_temp.g('sac')::bigint,pg_temp.g('faina'),25); select public.dep_lamureste(pg_temp.g('nl')::bigint,pg_temp.g('lapte'));
select pg_temp.egal((select x->>'total' from jsonb_array_elements(public.dep_ecran()->'de_hotarat') x where x->>'articol'=pg_temp.g('faina')),'50.5','25 kg + 500 g + 1 sac de 25 kg');
select pg_temp.tine('l1',public.dep_aduna(pg_temp.g('faina'),'furnizor')::text);
select pg_temp.egal(jsonb_array_length(public.dep_ecran()->'de_comandat')::text,'1','trei necesare, o singură linie');

\echo --- D. Zero dublari
select pg_temp.eu('rl2'); select public.necesar_trimite('dumbravita',null,'punctual','[{"nume":"Făină proba","cantitate":3,"unitate":"kg","pana_la":"2099-01-01","urgent":true}]') > 0;
select pg_temp.eu('gd');
select pg_temp.refuz(format('select public.dep_aduna(%L,''sofer'')',pg_temp.g('faina')),'același produs și la șofer','pe comanda către furnizor');
select pg_temp.tine('c1',public.dep_comanda('Furnizor proba','RO123',(now() at time zone 'Europe/Bucharest')::date,jsonb_build_array(jsonb_build_object('linie',pg_temp.g('l1')::bigint,'cantitate',75)))::text);
select pg_temp.refuz(format('select public.dep_aduna(%L,''furnizor'')',pg_temp.g('faina')),'după ce comanda a plecat','comandat la furnizor');
select pg_temp.refuz(format('select public.dep_aduna(%L,''sofer'',null,''da'')',pg_temp.g('faina')),'excepție fără motiv adevărat');
select pg_temp.tine('l2',public.dep_aduna(pg_temp.g('faina'),'sofer',null,'Lipsă azi, furnizorul vine mâine')::text);
reset role; select pg_temp.refuz(format('insert into public.aprov_linii(organization_id,cale,articol_id,cantitate_baza,facuta_de) values (%L,''sofer'',%L,1,%L)','10000000-0000-0000-0000-000000000001',pg_temp.g('faina'),(select user_id from o where username='gd')),'dublura scrisă direct în tabel','aprov_zero_dublari');
select pg_temp.egal((select count(*)::text from horeca.dep_dubluri('10000000-0000-0000-0000-000000000001')),'0','controlul de dubluri');

\echo --- E. Soferul
select pg_temp.eu('gd'); select pg_temp.tine('l3',public.dep_aduna(pg_temp.g('lapte'),'sofer')::text);
select pg_temp.refuz(format('select public.dep_aloca_sofer(%L,current_date,array[%s])',(select user_id from o where username='rl1'),pg_temp.g('l2')),'alocare la cineva care nu e șofer','șofer');
select public.dep_aloca_sofer((select user_id from o where username='log1'),(now() at time zone 'Europe/Bucharest')::date,array[pg_temp.g('l2')::bigint,pg_temp.g('l3')::bigint],'Magazin proba') > 0;
select pg_temp.eu('log2'); select pg_temp.egal(public.cumparaturi_mele()::text,'[]','celălalt șofer nu vede lista'); select pg_temp.refuz(format('select public.cumparat(%s,1)',pg_temp.g('l2')),'cumpără altul','lista ta');
select pg_temp.eu('log1'); select pg_temp.egal(jsonb_array_length(public.cumparaturi_mele())::text,'2','lista șoferului');
select pg_temp.egal(public.cumparaturi_mele()->0->>'de_unde','Magazin proba','șoferul vede de unde cumpără');
select pg_temp.refuz('select public.document_pune(''{"fel":"factura","furnizor":"Mag","cui":"1","numar":"5","data":"2026-12-29","total":1}'')','șoferul nu introduce facturi','Nu poți');
select pg_temp.tine('bf',public.document_pune('{"fel":"bon_fiscal","furnizor":"Magazin proba","numar":"77","data":"2026-12-29","total":30}')::text);
select public.cumparat(pg_temp.g('l2')::bigint,2); select public.cumparat(pg_temp.g('l3')::bigint,0);
select public.cumparat(pg_temp.g('l2')::bigint,2), public.cumparat(pg_temp.g('l3')::bigint,0); select pg_temp.egal((select string_agg(x->>'stare' || ' ' || (x->>'cantitate'),',') from jsonb_array_elements(public.cumparaturi_mele()) x),'cumparat 3','aceeași apăsare trimisă de două ori nu schimbă nimic');
select pg_temp.eu('gd'); select pg_temp.egal(jsonb_array_length(public.dep_ecran()->'cumparaturi_fara_bon')::text,'1','bonul care lipsește rămâne la depozit'); select public.dep_leaga_bon(array[pg_temp.g('l2')::bigint],pg_temp.g('bf')::uuid); select pg_temp.egal(jsonb_array_length(public.dep_ecran()->'cumparaturi_fara_bon')::text,'0','bonul adus se leagă de cumpărare'); select pg_temp.refuz(format('select public.dep_leaga_bon(array[%s],%L)',pg_temp.g('l2'),pg_temp.g('bf')),'bon legat de două ori','deja bon');
select pg_temp.egal((select string_agg((x->>'nume') || ' ' || (x->>'total'),', ' order by x->>'nume') from jsonb_array_elements(public.dep_ecran()->'de_hotarat') x),'Făină proba 1, Lapte proba 4','restul de 1 kg și produsul negăsit se întorc la Cerut');

\echo --- F. Receptia
select pg_temp.refuz(format('select public.dep_primeste(%s,''[{"linie":%s,"primit":40}]'')',pg_temp.g('c1'),pg_temp.g('l1')),'recepție fără document','avizului');
select pg_temp.refuz(format('select public.dep_primeste(%s,''[]'')',pg_temp.g('c1')),'recepție fără numărare','fiecare produs');
select pg_temp.tine('av',public.document_pune('{"fel":"aviz","furnizor":"Furnizor proba","cui":"RO123","numar":"A1","data":"2026-12-29"}')::text);
select pg_temp.refuz('select public.document_pune(''{"fel":"aviz","furnizor":"furnizor proba","cui":"123","numar":"A1","data":"2026-12-29"}'')','același aviz de două ori','deja introdus');
select pg_temp.egal(public.dep_primeste(pg_temp.g('c1')::bigint,jsonb_build_array(jsonb_build_object('linie',pg_temp.g('l1')::bigint,'primit',40)),pg_temp.g('av')::uuid)->>'diferente','Făină proba: comandat 75, primit 40 kg','diferența este scrisă');
select pg_temp.refuz(format('select public.dep_primeste(%s,''[{"linie":%s,"primit":40}]'',%L)',pg_temp.g('c1'),pg_temp.g('l1'),pg_temp.g('av')),'a doua apăsare pe Done','deja închisă');
select pg_temp.egal((select string_agg(x->>'loc' || ' ' || (x->>'cantitate'),', ' order by x->>'loc', x->>'cantitate') from jsonb_array_elements(public.dep_ecran()->'de_predat') x where x->>'nume' like 'F%'),'Dumbrăvița 2, Patiserie 25, Porumbescu 15','urgența întâi, apoi în ordinea cererii');
select pg_temp.egal((select x->>'total' from jsonb_array_elements(public.dep_ecran()->'de_hotarat') x where x->>'articol'=pg_temp.g('faina')),'11.5','ce nu a ajuns: 10 + 0,5 + 1');
select pg_temp.tine('fa',public.document_pune(jsonb_build_object('fel','factura','furnizor','Furnizor proba','cui','RO123','numar','F1','data','2026-12-29','total',100,'avize',jsonb_build_array(pg_temp.g('av'))))::text);
select pg_temp.egal(jsonb_array_length(public.dep_ecran()->'avize')::text,'0','factura închide avizul');
select pg_temp.egal((public.dep_ecran()::text ~* 'marja|profit|salar|tarif|vanzari')::text,'false','nicio marjă, vânzare sau salariu pe ecran');

\echo --- G. Predarea si stocul
select pg_temp.tine('n1',(select x->>'necesar' from jsonb_array_elements(public.dep_ecran()->'de_predat') x where x->>'loc'='Porumbescu'));
select pg_temp.refuz(format('select public.dep_preda(''porumbescu'',null,'''',''[{"necesar":%s,"cantitate":15}]'')',pg_temp.g('n1')),'predare fără bon','fără bon');
select pg_temp.refuz(format('select public.dep_preda(''dumbravita'',null,''9001'',''[{"necesar":%s,"cantitate":15}]'')',pg_temp.g('n1')),'marfa altui magazin','acestui loc');
reset role; select pg_temp.tine('ps',(select id::text from public.stoc_produse where articol_id=pg_temp.g('faina'))); insert into public.stoc_zi(produs_id,zi,cantitate,scris_la) values (pg_temp.g('ps')::bigint,current_date-2,10,now()-interval '2 days');
update public.aprov_linii set sosit_la = now() - interval '1 hour' where sosit_baza is not null;
select pg_temp.eu('gd');
select pg_temp.egal(public.dep_ecran()->'stoc'->'sub_minim'->>0,null,'10 numărate + 2 cumpărate + 40 primite = 52, peste minim 50');
select pg_temp.tine('pr',public.dep_preda('porumbescu',null,'9001',jsonb_build_array(jsonb_build_object('necesar',pg_temp.g('n1')::bigint,'cantitate',15)))::text);
reset role; select pg_temp.egal((select trim_scale(cantitate) || ' ' || stare from horeca.dep_stoc('10000000-0000-0000-0000-000000000001', now() + interval '1 second') where articol_id=pg_temp.g('faina')),'37 galben','52 minus 15, sub minim');
select pg_temp.egal((select stare from horeca.dep_stoc('10000000-0000-0000-0000-000000000001') where articol_id=pg_temp.g('lapte')),'gri','nenumărat = gri, nu zero');
select pg_temp.egal((select stare from horeca.dep_stoc('10000000-0000-0000-0000-000000000001', now() + interval '10 days') where articol_id=pg_temp.g('faina')),'gri','numărătoare mai veche de 7 zile');
select pg_temp.eu('gd'); select pg_temp.refuz(format('select public.dep_preda(''porumbescu'',null,''9001'',''[{"articol":"%s","cantitate":1}]'')',pg_temp.g('faina')),'același bon de două ori','deja folosit');
select pg_temp.refuz(format('select public.dep_preda(''porumbescu'',null,''9002'',''[{"articol":"%s","cantitate":60}]'')',pg_temp.g('faina')),'mai mult decât există','Numără din nou');
select pg_temp.egal(public.dep_ecran()->'predari_azi'->0->>'bon','9001','bonul apare în evidența zilei');
select pg_temp.eu('rl1'); select pg_temp.egal((select x->>'stadiu' || ' ' || (x->>'bon') from jsonb_array_elements(public.necesar_ale_mele('porumbescu')) x where x->>'bon' is not null),'plecat 9001','RL vede unde e cererea lui');
reset role; select pg_temp.tine('liv',(select livrare_id::text from public.fabrica_predari where bon_numar='9001')); select pg_temp.egal((select (horeca.log_livrare(l,null,public.cmag_azi())->'produse')->0->>'produs' from public.livrari l where id=pg_temp.g('liv')::bigint),'Făină proba','șoferul și magazinul văd produsele de pe bon');
select pg_temp.eu('log1'); select pg_temp.egal(public.log_ridic('peciu-nou',array[pg_temp.g('liv')::bigint],gen_random_uuid())->>'stare','gata','șoferul ridică marfa depozitului');
select pg_temp.eu('gd'); select pg_temp.egal((public.dep_ecran()->'predari_azi'->0->>'preluat_la' is not null)::text,'true','șoferul preia și bonul depozitului');

\echo --- H. SoftPro si validarea
select public.document_softpro(pg_temp.g('fa')::uuid,'SP-1'); select pg_temp.refuz(format('select public.document_softpro(%L,''SP-2'')',pg_temp.g('fa')),'al doilea număr SoftPro','deja număr');
select pg_temp.refuz(format('select public.document_verifica(%L,''ok'',''2027-01-20'')',pg_temp.g('fa')),'depozitul nu își validează singur documentul','expertul contabil'); select pg_temp.refuz('select public.documente_de_verificat()','lista contabilității','contabilității');
select pg_temp.eu('adm'); select pg_temp.egal(jsonb_array_length(public.documente_de_verificat())::text,'3','ADM vede lista'); select pg_temp.refuz(format('select public.document_verifica(%L,''ok'',''2027-01-20'')',pg_temp.g('fa')),'ADM nu validează','expertul contabil');
select pg_temp.eu('ec'); select pg_temp.egal(jsonb_array_length(public.documente_de_verificat())::text,'3','aviz, factură, bon fiscal'); select pg_temp.refuz(format('select public.document_verifica(%L,''ok'')',pg_temp.g('fa')),'factură validată fără scadență'); select public.document_verifica(pg_temp.g('fa')::uuid,'ok','2027-01-20');
select pg_temp.egal(jsonb_array_length(public.documente_de_verificat())::text,'2','factura validată iese din listă'); select pg_temp.refuz('select public.dep_ecran()','EC nu deschide depozitul','gestionarului');
reset role; 
select to_regprocedure('horeca.gm_scadentar(timestamptz)') is not null as are_scadentar \gset
\if :are_scadentar
select pg_temp.egal((select horeca.gm_scadentar('2026-12-30')->>'nevalidate'),'0','avizul și bonul nu intră în scadențar');
\endif

reset role; select pg_temp.eu('ec'); select public.document_verifica(pg_temp.g('bf')::uuid,'neconcordanta',null,'Totalul nu e cel de pe bon'); select pg_temp.refuz(format('select public.document_verifica(%L,''neconcordanta'')',pg_temp.g('bf')),'întoarcere fără motiv','ce nu se');
select pg_temp.eu('gd'); select pg_temp.egal((select x->>'numar' from jsonb_array_elements(public.dep_ecran()->'documente') x where x->>'status'='neconcordanta'),'77','neconcordanța se întoarce la Laura');
select public.document_corecteaza(pg_temp.g('bf')::uuid,'{"total":31}'); select pg_temp.refuz(format('select public.document_corecteaza(%L,''{"total":1}'')',pg_temp.g('fa')),'factura validată nu se mai schimbă','validat');
select pg_temp.eu('ec'); select pg_temp.egal((select x->>'total' || ' ' || (x->>'status') from jsonb_array_elements(public.documente_de_verificat()) x where x->>'numar'='77'),'31.00 de_stabilit','după corectură se verifică din nou');
\echo --- H2. Stoc sub minim: cererea depozitului
select pg_temp.eu('gd'); select public.necesar_trimite('peciu-nou','depozit','punctual','[{"nume":"Făină proba","cantitate":20,"unitate":"kg","pana_la":"2099-01-01"}]') > 0;
select pg_temp.egal(public.dep_ecran()->'stoc'->'sub_minim'->0->>'in_drum','true','sub minim, dar deja cerut');
select pg_temp.tine('l9',public.dep_aduna(pg_temp.g('faina'),'furnizor')::text); select pg_temp.tine('c9',public.dep_comanda('Furnizor proba','123',(now() at time zone 'Europe/Bucharest')::date,jsonb_build_array(jsonb_build_object('linie',pg_temp.g('l9')::bigint)))::text);
select public.dep_primeste(pg_temp.g('c9')::bigint,jsonb_build_array(jsonb_build_object('linie',pg_temp.g('l9')::bigint,'primit',40)),pg_temp.g('fa')::uuid);
select pg_temp.egal((select count(*)::text from jsonb_array_elements(public.dep_ecran()->'de_predat') x where x->>'sectie'='depozit'),'0','cererea depozitului se închide la recepție, nu cere bon către sine');
\echo --- I. Cine nu intra
select pg_temp.eu(u) || ' ' || pg_temp.refuz('select public.dep_ecran()','ecranul depozitului') from unnest(array['rl1','sp','log1','vanz','patiser','adm']) u;
select pg_temp.eu('gd'); select pg_temp.refuz('select * from public.' || t,'tabel închis ' || t,'permission denied') from unnest(array['aprov_comenzi','aprov_linii','necesar_trimiteri','necesar_linii','predare_linii','fabrica_predari']) t;
select pg_temp.refuz('select * from horeca.dep_stoc(''10000000-0000-0000-0000-000000000001'')','funcție internă','permission denied'); select pg_temp.egal(public.can_use_pl()::text,'false','gestiunea fără P&L');
select pg_temp.egal((select string_agg(public.is_admin()::text||public.sees_all()::text,'')),'falsefalse','gestiunea nu e admin');
select pg_temp.eu('inloc'); select pg_temp.egal((public.dep_ecran() is not null)::text,'true','înlocuitorul cu rol GD intră');
reset role; select set_config('request.jwt.claims','{"role":"anon"}',true), set_config('request.jwt.claim.sub','',true), set_config('role','anon',true); select pg_temp.refuz('select public.dep_ecran()','fără cont'); reset role;
select pg_temp.egal((select count(*)::text from horeca.dep_dubluri('10000000-0000-0000-0000-000000000001')),'0','controlul de dubluri, la final');
\echo --- J. Rezumatul de la 18
select pg_temp.eu('sp'); select public.necesar_trimite('peciu-nou','patiserie','punctual','[{"nume":"Cutie proba","cantitate":4,"unitate":"buc","pana_la":"2099-01-01","urgent":true}]') > 0; reset role;
select horeca.dep_semnale() > 0;
select pg_temp.egal('true' || (select string_agg(distinct nivel,'') from horeca.semnale where unitate='Depozit'),'truewarning','numai avertismente');
\echo --- K. Anunturi si jurnal
create function pg_temp.an(k text, t text) returns text language sql as $$ select count(*)::text from public.notifications n join o using (user_id) where o.username = k and n.title like t $$;
select pg_temp.egal(pg_temp.an('gd','Necesar %'),'6','gestiunea: un mesaj de trimitere, nu de produs'); select pg_temp.egal(pg_temp.an('log1','De cumpărat azi'),'1','șoferul: un singur mesaj pentru două produse'); select pg_temp.egal(pg_temp.an('log2','De cumpărat%'),'0','celălalt șofer nu');
select pg_temp.egal(pg_temp.an('gd','Nu s-a găsit%') || pg_temp.an('gd','S-a găsit mai puțin%'),'11','negăsit și găsit mai puțin'); select pg_temp.egal(pg_temp.an('rl1','Nu a ajuns tot%'),'1','responsabilul află că nu a ajuns tot'); select pg_temp.egal(pg_temp.an('gd','De corectat%'),'1','documentul întors');
select pg_temp.egal((select (count(*) > 12)::text from public.activitate where fel in ('necesar','document','livrare')),'true','totul intră în jurnal');
\echo --- L. Predare in aceeasi cladire: bon da, sofer nu
select pg_temp.egal(pg_temp.an('log1','De ridicat%'),'1','până acum, un drum');
select pg_temp.eu('gd'); select pg_temp.tine('np',(select x->>'necesar' from jsonb_array_elements(public.dep_ecran()->'de_predat') x where x->>'sectie'='patiserie' limit 1));
select public.dep_preda('peciu-nou','patiserie','9100',jsonb_build_array(jsonb_build_object('necesar',pg_temp.g('np')::bigint,'cantitate',5))) > 0;
select pg_temp.egal((select x->>'cu_sofer' from jsonb_array_elements(public.dep_ecran()->'predari_azi') x where x->>'bon'='9100'),'false','fără oprire de șofer'); reset role;
select pg_temp.egal(pg_temp.an('log1','De ridicat%'),'1','șoferii nu sunt chemați'); select pg_temp.egal(pg_temp.an('sp','De la depozit · bon 9100'),'1','șeful secției află');
select pg_temp.refuz(format('insert into public.fabrica_predari(organization_id,zi,space_id,destinatie,catre_space_id,bon_numar,predat_de,apasat_de) values (%L,current_date,''peciu-nou'',''X proba'',''peciu-nou'',''9101'',%L,%L)','10000000-0000-0000-0000-000000000001',(select user_id from o where username='gd'),(select user_id from o where username='gd')),'fără secție, regula veche rămâne','spre locul din care');
\echo --- M. Numarare, completare, produs nou din cerere
select pg_temp.eu('gd'); select pg_temp.egal(public.dep_numara(jsonb_build_array(jsonb_build_object('articol',pg_temp.g('lapte'),'cantitate',3)))::text,'1','numărat'); select pg_temp.egal((select x->>'cantitate' from jsonb_array_elements(public.dep_ecran()->'stoc'->'sub_minim') x where x->>'nume'='Lapte proba'),'3','sub minim după numărare');
select pg_temp.refuz('select public.dep_numara(''[{"articol":"x","cantitate":1}]'')','produs din afara listei','lista depozitului');
select pg_temp.eu('rl2'); select public.necesar_trimite('dumbravita',null,'punctual','[{"nume":"Șervețele proba","cantitate":3,"unitate":"bax","pana_la":"2099-01-01"}]') > 0;
select pg_temp.eu('gd'); select public.dep_lamureste((select (x->>'necesar')::bigint from jsonb_array_elements(public.dep_ecran()->'de_lamurit') x where x->>'nume'='Șervețele proba'),null,24,'{"nume":"Șervețele proba","tip":"consumabil","um":"buc"}');
select pg_temp.egal((select x->>'total' from jsonb_array_elements(public.dep_ecran()->'de_hotarat') x where x->>'nume'='Șervețele proba'),'72','produs nou, 3 baxuri de 24');
select pg_temp.egal((public.dep_completeaza((select x->>'id' from jsonb_array_elements(public.dep_ecran()->'articole') x where x->>'nume'='Șervețele proba'),28,'sofer','2099-01-01') > 0)::text,'true','cererea depozitului și drumul ei'); select pg_temp.egal((select x->>'cantitate' from jsonb_array_elements(public.dep_ecran()->'cumparaturi') x where x->>'nume'='Șervețele proba'),'100','aceeași linie: 72 + 28');
\echo --- N. Documentele responsabilului si pozele
select pg_temp.eu('rl1'); select pg_temp.tine('fr',public.document_pune('{"fel":"factura","furnizor":"Curent proba","cui":"77","numar":"R1","data":"2026-12-29","total":10,"space":"porumbescu"}')::text);
select pg_temp.egal(jsonb_array_length(public.documente_ale_mele('porumbescu')->'documente')::text,'1','RL vede documentul lui'); select pg_temp.refuz('select public.documente_ale_mele(''dumbravita'')','documentele altui magazin','responsabilului'); select pg_temp.refuz('select public.document_pune(''{"fel":"aviz","furnizor":"A","cui":"1","numar":"3","data":"2026-12-29","space":"porumbescu","poza":"altcineva/1.jpg"}'')','poza altcuiva','Poza');
select pg_temp.eu('ec'); select public.document_verifica(pg_temp.g('fr')::uuid,'neconcordanta',null,'Lipsește scadența'); reset role; select pg_temp.egal(pg_temp.an('rl1','De corectat%') || pg_temp.an('gd','De corectat%'),'11','factura magazinului se întoarce la responsabil, nu la depozit');
select pg_temp.egal((select count(*)::text from horeca.dep_dubluri('10000000-0000-0000-0000-000000000001')),'0','controlul de dubluri, la capăt');
rollback;
