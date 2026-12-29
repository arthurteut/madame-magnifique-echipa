-- Ecranul șoferilor (0075): bonul, ridicarea, predarea, confirmarea magazinului, diferențele, mașina, cine ce vede.
-- Rulează după 0057-0070 și 0075, cu sau fără 0071-0074 și migrările fabricii și depozitului, pe o bază de probă. Date inventate, totul se dă înapoi la final.
\set ON_ERROR_STOP 1
\pset format unaligned
\pset tuples_only on
begin;
create function pg_temp.eu(k text) returns text language plpgsql as $$ declare u uuid; begin reset role; select user_id into strict u from public.profiles where username = k; perform set_config('request.jwt.claims', json_build_object('sub',u,'role','authenticated')::text, true), set_config('request.jwt.claim.sub',u::text,true), set_config('role','authenticated',true); return '— ' || k; end $$;
create function pg_temp.refuz(q text, ce text) returns text language plpgsql as $$ declare e text; begin begin execute q; exception when others then e := sqlerrm; end; if e is null then raise exception 'NU A FOST REFUZAT: %', ce; end if; return 'ok refuz · ' || ce || ' → ' || e; end $$;
create function pg_temp.egal(a text, b text, ce text) returns text language plpgsql as $$ begin if a is distinct from b then raise exception 'GREȘIT %: așteptat %, primit %', ce, b, a; end if; return 'ok · ' || ce || ' = ' || coalesce(a,'null'); end $$;
create function pg_temp.k(n int) returns uuid language sql as $$ select ('00000000-0000-0000-0000-' || lpad(n::text,12,'0'))::uuid $$;
set local session_replication_role = replica;
insert into horeca.organizations(id,slug,nume,activa) values ('10000000-0000-0000-0000-000000000001','madame-magnifique','Proba',true),('10000000-0000-0000-0000-000000000002','alta','Alta firmă',true);
insert into horeca.locatii(organization_id,id,nume,tip,portal_space_id) values ('10000000-0000-0000-0000-000000000001','PORUMBESCU','Porumbescu','magazin','porumbescu'),('10000000-0000-0000-0000-000000000001','DUMBRAVITA','Dumbrăvița','magazin','dumbravita'),('10000000-0000-0000-0000-000000000001','PECIU','Peciu Nou','laborator','peciu-nou');
insert into auth.users(id,email) select ('00000000-0000-0000-0000-0000000001' || lpad(n::text,2,'0'))::uuid, n || '@x' from generate_series(1,8) n;
insert into public.profiles(user_id,username,full_name,role_code) select ('00000000-0000-0000-0000-0000000001' || lpad(n::text,2,'0'))::uuid, u, 'Om ' || n, r from (values (1,'sofer.unu','LOG'),(2,'sofer.doi','LOG'),(3,'rl.porumbescu','RL'),(4,'rl.dumbravita','RL'),(5,'sp.brutarie','SP'),(6,'birou.b2b','AE'),(7,'depozit','GD'),(8,'gm.proba','GM')) v(n,u,r);
insert into public.profile_spaces(user_id,space_id) select user_id, substr(username,4) from public.profiles where username in ('rl.porumbescu','rl.dumbravita');
insert into public.log_setari(organization_id) values ('10000000-0000-0000-0000-000000000001'); insert into horeca.parametri(organization_id,cod,valoare) values ('10000000-0000-0000-0000-000000000001','livrare_confirmare_minute',30),('10000000-0000-0000-0000-000000000001','itp_zile_inainte',30);
set local session_replication_role = origin;
create temp table o as select username, user_id, public.nume_om(user_id) om from public.profiles; grant select on o to authenticated;
insert into public.clockings(user_id,space_id,clock_in) select user_id,'peciu-nou',now() - interval '2 hours' from o where username = 'sp.brutarie';

\echo --- A. Bonul isi gaseste oprirea
select set_config('t.azi',public.cmag_azi()::text,true);
insert into public.cmd_comenzi(fel,zi,space_id,tura,created_by) values ('magazin',public.cmag_azi(),'porumbescu',1,(select user_id from o where username='rl.porumbescu'));
insert into public.cmd_linii(comanda_id,produs_nume,sectie,cantitate) select max(id),'Pâine tradițională','brutarie',30 from public.cmd_comenzi;
insert into public.cmd_linii(comanda_id,produs_nume,sectie,cantitate) select max(id),'Ecler','cofetarie',12 from public.cmd_comenzi;
insert into public.cmd_comenzi(fel,client_nume,zi,ora,livrare,telefon,contact,pentru_sofer,nota,avans,created_by) values ('b2b','Client Exemplu',public.cmag_azi(),'23:59','Strada Exemplu 1','0700 000 000','Persoana Exemplu','Intrarea din spate','avans 200 lei',200,(select user_id from o where username='birou.b2b'));
insert into public.cmd_linii(comanda_id,produs_nume,sectie,cantitate) select max(id),'Croissant cu unt','patiserie',40 from public.cmd_comenzi;
select pg_temp.eu('sofer.unu'); select pg_temp.egal(jsonb_array_length(public.log_ecran()->'de_ridicat'->0->'livrari')::text,'2','magazinul și clientul, încă fără bon');
select set_config('t.mag',(select x->>'id' from jsonb_array_elements(public.log_ecran()->'de_ridicat') g, jsonb_array_elements(g->'livrari') x where x->>'fel'='magazin'),true), set_config('t.cli',(select x->>'id' from jsonb_array_elements(public.log_ecran()->'de_ridicat') g, jsonb_array_elements(g->'livrari') x where x->>'fel'='comanda'),true);
select pg_temp.refuz(format('select public.log_ridic(''peciu-nou'',array[%s],%L)',current_setting('t.mag'),pg_temp.k(1)),'ridicare fără bon');
select pg_temp.eu('sp.brutarie'); select pg_temp.egal(public.log_transfer('peciu-nou','porumbescu','111001',pg_temp.k(90))::text,current_setting('t.mag'),'bonul laboratorului intră la oprirea făcută de comandă'); select pg_temp.refuz(format('select public.log_transfer(''peciu-nou'',''porumbescu'',''111001'',%L)',pg_temp.k(91)),'același bon de două ori');
select pg_temp.eu('sofer.unu'); select pg_temp.refuz(format('select public.liv_stare(%s,''pe_drum'',''{}'')',current_setting('t.cli')),'butonul vechi, fără bon'); reset role;
select pg_temp.egal((select count(*)::text from public.notifications join o using (user_id) where title = 'De ridicat de la Laboratorul Peciu Nou' and username like 'sofer%'),'2','ambii șoferi află');

\echo --- B. Ridicarea: un singur Done, bonul de hartie scris de sofer
select pg_temp.eu('sofer.unu');
select pg_temp.refuz(format('select public.log_ridic(''peciu-nou'',array[%s,%s],%L)',current_setting('t.mag'),current_setting('t.cli'),pg_temp.k(2)),'clientul nu are încă bon');
select pg_temp.egal(public.log_ridic('peciu-nou',array[current_setting('t.mag'),current_setting('t.cli')]::bigint[],pg_temp.k(3),now() - interval '20 minutes',format('[{"livrare":%s,"numar":"111002"}]',current_setting('t.cli'))::jsonb)->>'stare','gata','ridicare cu bon de hârtie');
select pg_temp.egal(public.log_ridic('peciu-nou',array[current_setting('t.mag'),current_setting('t.cli')]::bigint[],pg_temp.k(3),now(),format('[{"livrare":%s,"numar":"111002"}]',current_setting('t.cli'))::jsonb)->>'stare','deja','aceeași apăsare trimisă din nou');
select pg_temp.egal(jsonb_array_length(public.log_ecran()->'pe_drum')::text,'2','amândouă sunt pe drum');
reset role; select pg_temp.egal((select round(extract(epoch from now() - preluat_la)/60)::text from public.fabrica_predari where bon_numar='111002'),'20','se ține ora apăsării, nu ora semnalului');
select to_regprocedure('horeca.cb2b_stare(bigint,timestamptz)') is not null b2b, to_regclass('horeca.gesto_documente') is not null gesto, to_regprocedure('public.cumparaturi_mele(date)') is null fara_depozit \gset
\if :b2b
select pg_temp.egal(horeca.cb2b_stare(comanda_id),'in_livrare','statusul B2B') from public.livrari where id = current_setting('t.cli')::bigint;
\endif
select pg_temp.egal((select count(*)::text from public.activitate where text like 'a plecat cu livrarea%'),'2','câte un rând în jurnal pe oprire, nu două');

\echo --- C. Ce vede soferul: contact da, bani nu
select pg_temp.eu('sofer.unu');
select pg_temp.egal((select x->>'telefon' || ' · ' || (x->>'contact') || ' · ' || (x->>'detalii') from jsonb_array_elements(public.log_ecran()->'pe_drum') x where x->>'fel'='comanda'),'0700 000 000 · Persoana Exemplu · Intrarea din spate','contactul la oprirea lui');
select pg_temp.egal((public.log_ecran()::text ~* '(avans|valoare|pret|preț|cost|tva|marj|lei)')::text,'false','niciun câmp cu bani în ecran');
select pg_temp.egal((public.liv_zi(current_setting('t.azi')::date)::text ~* 'avans 200')::text,'false','nota biroului nu mai ajunge la șofer nici prin pagina veche');
select pg_temp.egal((select string_agg(p->>'produs', ',') from jsonb_array_elements(public.log_ecran()->'pe_drum') x, jsonb_array_elements(x->'produse') p where x->>'fel'='magazin'),'Pâine tradițională','de la Peciu Nou se văd numai produsele făcute acolo');
select pg_temp.eu('sofer.doi'); select pg_temp.egal(jsonb_array_length(public.log_ecran()->'pe_drum')::text,'0','celălalt șofer nu vede opririle și clienții lui'); select pg_temp.egal(jsonb_array_length(public.liv_zi(current_setting('t.azi')::date)->'livrari')::text,'0','nici prin pagina veche');
select pg_temp.refuz(format('select public.log_predau(%s,%L)',current_setting('t.mag'),pg_temp.k(4)),'predă altcineva');
select pg_temp.egal((select count(*)::text from public.cmd_clienti),'0','fișele clienților închise');
select pg_temp.refuz('select * from public.livrari','livrari direct'); select pg_temp.refuz('select avans from public.cmd_comenzi limit 1','comenzile direct');
select pg_temp.refuz('select * from public.log_diferente','diferențele direct'); select pg_temp.refuz('select * from public.log_masini','mașinile direct'); select pg_temp.refuz('select horeca.log_semnale()','semnalele direct'); select pg_temp.refuz('select public.tablou_bord()','tabloul de bord'); select pg_temp.refuz('select public.bilant_date()','bilanțul');

\echo --- D. Predarea si cele doua confirmari
select pg_temp.eu('sofer.unu');
select pg_temp.refuz(format('select public.log_predau(%s,%L)',current_setting('t.cli'),pg_temp.k(5)),'client fără nume'); select pg_temp.refuz(format('select public.log_predau(%s,%L,now(),''{"primit_de":"Persoana"}'')',current_setting('t.cli'),pg_temp.k(6)),'client fără poză și fără motiv');
select public.log_predau(current_setting('t.cli')::bigint,pg_temp.k(7),now(),'{"primit_de":"Persoana Exemplu","fara_poza":"nu a fost lumină"}')->>'stare', public.log_predau(current_setting('t.mag')::bigint,pg_temp.k(8),now() - interval '5 minutes')->>'stare';
select pg_temp.egal((select x ? 'telefon' from jsonb_array_elements(public.log_ecran()->'gata') x where x->>'fel'='comanda')::text,'false','după predare telefonul clientului dispare');
select pg_temp.egal((select x->>'primit' from jsonb_array_elements(public.log_ecran()->'gata') x where x->>'fel'='magazin'),'false','predat, dar neconfirmat de magazin');
select pg_temp.refuz(format('select public.log_primesc(%s,%L)',current_setting('t.mag'),pg_temp.k(9)),'șoferul își confirmă singur');
select pg_temp.eu('rl.dumbravita'); select pg_temp.refuz(format('select public.log_primesc(%s,%L)',current_setting('t.mag'),pg_temp.k(10)),'responsabilul altui magazin'); select pg_temp.refuz('select public.log_de_primit(''porumbescu'')','lista altui magazin');
reset role;
update public.livrari set facut_la = (public.cmag_azi() + time '10:00') at time zone 'Europe/Bucharest' where id = current_setting('t.mag')::bigint;
select horeca.log_semnale((public.cmag_azi() + time '10:20') at time zone 'Europe/Bucharest') >= 0; select pg_temp.egal((select count(*)::text from public.notifications join o using (user_id) where title='Confirmă ce ai primit' and username = 'rl.porumbescu'),'0','la 20 de minute, liniște');
select horeca.log_semnale((public.cmag_azi() + time '10:40') at time zone 'Europe/Bucharest') >= 0, horeca.log_semnale((public.cmag_azi() + time '10:50') at time zone 'Europe/Bucharest') >= 0; select pg_temp.egal((select count(*)::text from public.notifications join o using (user_id) where title='Confirmă ce ai primit' and username = 'rl.porumbescu'),'1','o singură reamintire');
select horeca.log_semnale((public.cmag_azi() + time '17:45') at time zone 'Europe/Bucharest') >= 0; select pg_temp.egal((select string_agg(nivel, ',') from horeca.semnale where motiv='primire_neconfirmata'),'warning','rămâne neconfirmat: un avertisment în rezumat, nimic critic');

\echo --- E. Diferenta si rebut, o singura data
select pg_temp.eu('sofer.unu'); select pg_temp.egal(public.log_diferenta(current_setting('t.mag')::bigint,pg_temp.k(11),'{"fel":"rebut","produs":"Pâine tradițională","unitate":"buc","cantitate":2,"motiv":"căzut"}')->>'stare','gata','rebut spus de șofer');
select pg_temp.eu('rl.porumbescu'); select pg_temp.egal(public.log_diferenta(current_setting('t.mag')::bigint,pg_temp.k(12),'{"fel":"rebut","produs":"Pâine tradițională","unitate":"buc","cantitate":2,"motiv":"căzut"}')->>'stare','scrisa_deja','magazinul spune același lucru');
select pg_temp.refuz(format('select public.log_diferenta(%s,%L,''{"fel":"lipsa","produs":"Produs inventat","unitate":"buc","cantitate":2}'')',current_setting('t.mag'),pg_temp.k(14)),'produs care nu există');
select public.log_diferenta(current_setting('t.mag')::bigint,pg_temp.k(15),'{"fel":"lipsa","produs":"Pâine tradițională","unitate":"buc","cantitate":3}')->>'stare', public.log_primesc(current_setting('t.mag')::bigint,pg_temp.k(16))->>'stare', public.log_primesc(current_setting('t.mag')::bigint,pg_temp.k(17))->>'stare';
reset role; select pg_temp.egal((select count(*) || ' · ' || sum(cantitate) || ' · ' || min(space_id) from public.rebut_linii),'1 · 2 · porumbescu','rebutul intră o dată, la magazinul unde este marfa');
select pg_temp.egal((select string_agg(distinct o.username, ',' order by o.username) from public.notifications n join o using (user_id) where n.title like 'Problemă la marfă%' and username not like 'proba%'),'rl.porumbescu,sofer.unu,sp.brutarie','află cine primește, cine a trimis și șoferul');
select pg_temp.egal((select count(*)::text from horeca.semnale where motiv='marfa_diferenta' and nivel='warning'),'2','câte un rând în rezumatul de la 18:00');
select pg_temp.eu('gm.proba'); select pg_temp.egal(jsonb_array_length(public.log_diferente_deschise())::text,'2','GM le vede pe loc în ecran'); select pg_temp.eu('rl.dumbravita'); select pg_temp.egal(jsonb_array_length(public.log_diferente_deschise())::text,'0','alt magazin nu le vede');
select pg_temp.refuz('select public.log_lamurit(1,''am refăcut bonul'')','o închide altcineva'); reset role; select set_config('t.d',(select id::text from public.log_diferente where fel='lipsa'),true); select pg_temp.eu('sp.brutarie'); select public.log_lamurit(current_setting('t.d')::bigint,'am refăcut bonul'); select pg_temp.egal(jsonb_array_length(public.log_diferente_deschise())::text,'1','lămurită de cine a trimis');

\echo --- F. Transfer intre magazine, telefon fara semnal, soferul intarzie cu Done
select pg_temp.eu('sofer.unu'); select pg_temp.refuz(format('select public.log_transfer(''porumbescu'',''dumbravita'',''222001'',%L)',pg_temp.k(20)),'transfer pornit de șofer');
select pg_temp.eu('rl.porumbescu'); select pg_temp.refuz(format('select public.log_transfer(''porumbescu'',''dumbravita'','''',%L)',pg_temp.k(21)),'transfer fără bon');
select set_config('t.tr',public.log_transfer('porumbescu','dumbravita','222001',pg_temp.k(22))::text,true); select pg_temp.egal(public.log_transfer('porumbescu','dumbravita','222001',pg_temp.k(22))::text,current_setting('t.tr'),'transferul trimis din nou');
select pg_temp.eu('rl.dumbravita'); select pg_temp.egal(public.log_primesc(current_setting('t.tr')::bigint,pg_temp.k(23))->>'stare','gata','magazinul confirmă înaintea telefonului șoferului');
select pg_temp.eu('sofer.doi'); select pg_temp.egal(public.log_ridic('porumbescu',array[current_setting('t.tr')]::bigint[],pg_temp.k(24),now() - interval '1 hour')->>'stare','gata','ridicarea ajunge târziu') ; select pg_temp.egal(public.log_predau(current_setting('t.tr')::bigint,pg_temp.k(25),now() - interval '30 minutes')->>'stare','deja','predarea ajunge târziu, nimic nu se strică');
reset role; select pg_temp.egal((select stare || ' · ' || (sofer = (select user_id from o where username='sofer.doi')) from public.livrari where id = current_setting('t.tr')::bigint),'livrat · true','rămâne livrat, cu șoferul lui');

\echo --- G. Masina, cumparaturi, vitrina, Gesto
select pg_temp.eu('sofer.doi'); select public.log_masina('problema',pg_temp.k(30),'{"nu_pot_pleca":true,"text":"nu pornește"}'), public.log_masina('problema',pg_temp.k(30),'{"nu_pot_pleca":true,"text":"nu pornește"}'); select pg_temp.egal(jsonb_array_length(public.log_ecran()->'masina_semne')::text,'1','un singur semn'); select pg_temp.egal((public.log_ecran()->'cumparaturi')::text,'[]','fără lista depozitului ecranul merge'); select pg_temp.refuz('select public.log_masina_gata(1)','șoferul închide semnul');
reset role; select pg_temp.egal((select string_agg(distinct o.username, ',' order by o.username) from public.notifications n join o using (user_id) where n.title='Problemă la mașină: nu poate pleca' and username not like 'proba%'),'birou.b2b,depozit,gm.proba,sofer.unu','află cine trebuie să reașeze livrările'); select pg_temp.egal((select count(*)::text from horeca.semnale where nivel='critical'),'0','niciun semnal critic nou');
\if :fara_depozit
create function public.cumparaturi_mele(p_zi date) returns jsonb language sql as $$ select '[{"articol":"Exemplu","stare":"alocat"}]'::jsonb $$;
select pg_temp.eu('sofer.unu'); select pg_temp.egal(public.log_ecran()->'cumparaturi'->0->>'stare','alocat','lista depozitului apare când există');
\endif
reset role; insert into public.fabrica_predari(organization_id,zi,space_id,destinatie,bon_numar,predat_de,apasat_de) select public.cmag_org(),public.cmag_azi(),'peciu-nou','Porumbescu','333001',user_id,user_id from o where username='sp.brutarie';
\if :gesto
insert into horeca.alias_locatii(organization_id,sursa,nume_sursa,locatie_id) values (public.cmag_org(),'gesto','Magazin Exemplu','DUMBRAVITA'); insert into horeca.gesto_documente(organization_id,id_gesto,locatie_id,tip,fel,numar,partener,facut_la,data_document) values (public.cmag_org(),1,'PECIU','aviz','transfer','333001','Porumbescu',now(),current_date),(public.cmag_org(),2,'PECIU','aviz','transfer','333002','Magazin Exemplu',now(),current_date);
select pg_temp.egal(horeca.log_din_gesto()->>'pornit','false','citirea din Gesto este oprită până la aprobare'); update public.log_setari set bonuri_din_gesto = true where organization_id = public.cmag_org(); select pg_temp.egal(horeca.log_din_gesto()::text,'{"puse": 1, "pornit": true, "confirmate": 1}','bonul scris de om se confirmă, cel nescris se pune'); select pg_temp.egal(horeca.log_din_gesto()->>'puse','0','a doua citire nu dublează');
select pg_temp.egal((select l.stare || ' · ' || l.space_id from public.fabrica_predari p join public.livrari l on l.id = p.livrare_id where bon_numar='333002'),'de_facut · dumbravita','bonul din Gesto face singur oprirea');
\endif
select pg_temp.egal((select l.fel from public.fabrica_predari p join public.livrari l on l.id = p.livrare_id where bon_numar='333001'),'transfer','bon nou după livrare: oprire nouă, nu o strică pe cea încheiată');
insert into public.livrari(organization_id,zi,fel,titlu) values ('10000000-0000-0000-0000-000000000002',public.cmag_azi(),'sarcina','A altei firme'); select pg_temp.eu('sofer.unu'); select pg_temp.egal((public.log_ecran()::text like '%altei firme%')::text,'false','altă organizație nu se vede');
\echo --- H. Clientul: ora trecuta si date lipsa pentru maine
reset role; insert into public.cmd_comenzi(fel,client_nume,zi,ora,created_by) values ('b2b','Client Târziu',public.cmag_azi(),'10:00',(select user_id from o where username='birou.b2b')),('b2b','Client Incomplet',public.cmag_azi() + 1,'10:00',(select user_id from o where username='birou.b2b'));
select horeca.log_semnale((public.cmag_azi() + time '09:50') at time zone 'Europe/Bucharest') >= 0; select pg_temp.egal((select count(*)::text from public.notifications where title like '%Client Târziu'),'0','înainte de oră, liniște');
select horeca.log_semnale((public.cmag_azi() + time '19:30') at time zone 'Europe/Bucharest') >= 0, horeca.log_semnale((public.cmag_azi() + time '19:40') at time zone 'Europe/Bucharest') >= 0;
select pg_temp.egal((select string_agg(title || ' → ' || body, ' | ' order by title) from public.notifications join o using (user_id) where username='birou.b2b' and title like 'Problemă%Client %' and title not like '%marfă%'),'Problemă la livrare: ora a trecut · Client Târziu → Trebuia predat la 10:00. Nu a plecat încă. | Problemă: livrarea de mâine nu e completă · Client Incomplet → Lipsește: adresa, cine primește, telefonul','biroul află o singură dată fiecare');
select pg_temp.egal((select string_agg(distinct motiv, ',' order by motiv) from horeca.semnale where motiv = 'fara_sofer'),'fara_sofer','mâine sunt livrări și niciun șofer în tură');
\echo --- I. Vitrina confirma o singura data; pozele raman inchise
select set_config('t.v',(select p.livrare_id::text from public.fabrica_predari p where bon_numar='333001'),true);
insert into public.cmag_zile(zi) values (public.cmag_azi()) on conflict do nothing; insert into public.cmag_comenzi(zi,space_id) values (public.cmag_azi(),'porumbescu') on conflict do nothing;
update public.livrari set fel='magazin', tura=2, stare='livrat', facut_la=now() where id=current_setting('t.v')::bigint; update public.cmag_comenzi set primit_la=now(), primit_de=(select user_id from o where username='rl.porumbescu') where zi=public.cmag_azi() and space_id='porumbescu';
select pg_temp.egal((select (primit_la is not null)::text from public.fabrica_predari where bon_numar='333001'),'true','„Ce ai primit” din vitrină închide și livrarea');
insert into storage.objects(bucket_id,name,owner) select 'livrari','proba.jpg',user_id from o where username='sofer.unu';
select pg_temp.eu('sofer.unu'); select pg_temp.egal((select count(*)::text from storage.objects where bucket_id='livrari'),'1','șoferul își vede poza'); select pg_temp.eu('sofer.doi'); select pg_temp.egal((select count(*)::text from storage.objects where bucket_id='livrari'),'0','celălalt șofer nu'); select pg_temp.eu('birou.b2b'); select pg_temp.egal((select count(*)::text from storage.objects where bucket_id='livrari'),'1','biroul da');
select pg_temp.eu('rl.porumbescu'); select pg_temp.refuz(format('select public.log_diferenta(%s,%L,''{"fel":"rebut","produs":"Ecler","unitate":"buc","cantitate":2}'')',current_setting('t.mag'),pg_temp.k(40)),'rebut fără motiv');
\echo --- J. Nu s-a putut preda, sarcina simpla, datele pentru sofer, cine inchide semnele
select pg_temp.eu('rl.porumbescu'); select set_config('t.n',public.log_transfer('porumbescu','dumbravita','444001',pg_temp.k(50))::text,true);
select pg_temp.eu('sofer.unu'); select pg_temp.egal(public.log_ridic('porumbescu',array[current_setting('t.n')]::bigint[],pg_temp.k(51))->>'stare','gata','ridicat'); select public.liv_stare(current_setting('t.n')::bigint,'problema','{"problema":"magazinul era închis"}');
select pg_temp.egal((select x->>'problema' from jsonb_array_elements(public.log_ecran()->'gata') x where x->>'id'=current_setting('t.n')),'magazinul era închis','oprirea cu problemă rămâne în listă, cu motivul'); select public.liv_stare(current_setting('t.n')::bigint,'de_facut','{}');
select pg_temp.egal(public.log_ridic('porumbescu',array[current_setting('t.n')]::bigint[],pg_temp.k(52))->>'stare','gata','reluată cu același bon'); select pg_temp.egal(public.log_predau(current_setting('t.n')::bigint,pg_temp.k(53))->>'stare','gata','predată a doua oară');
select pg_temp.eu('birou.b2b'); select set_config('t.s',public.liv_adauga(jsonb_build_object('titlu','Sarcină de probă','zi',current_setting('t.azi')))::text,true);
select pg_temp.eu('sofer.doi'); select pg_temp.egal(public.log_predau(current_setting('t.s')::bigint,pg_temp.k(54))->>'stare','gata','sarcina liberă o face oricare șofer'); select pg_temp.refuz(format('select public.log_pentru_sofer(%s,''X'',''Y'')',current_setting('t.cli')),'șoferul scrie datele clientului');
select pg_temp.eu('birou.b2b'); select public.log_pentru_sofer(current_setting('t.cli')::bigint,'Altă Persoană','Ușa verde'); select pg_temp.egal((select pentru_sofer from public.log_livrare_date(current_setting('t.cli')::bigint)),'Ușa verde','biroul recitește ce a scris');
select pg_temp.egal(jsonb_array_length(public.log_masina_deschise())::text,'1','biroul vede semnul mașinii'); select public.log_masina_gata((public.log_masina_deschise()->0->>'id')::bigint); select pg_temp.egal(jsonb_array_length(public.log_masina_deschise())::text,'0','și îl închide'); select pg_temp.eu('rl.porumbescu'); select pg_temp.egal(public.log_masina_deschise()::text,'[]','magazinul nu vede mașina');
rollback;
