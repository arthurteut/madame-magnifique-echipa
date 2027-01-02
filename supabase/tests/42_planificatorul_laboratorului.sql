-- Probe pentru 0099, cu date inventate. Se rulează ca postgres pe baza locală (tools/banc/refa_baza.sh); totul se anulează la sfârșit.
\set ON_ERROR_STOP 1
\pset format unaligned
\pset tuples_only on
-- Rolurile: f2 GM, f3 AE + CB2B, a1 șef la patiserie, a2 brutărie fără să fie șef, e1 responsabil la Porumbescu
begin;
create or replace function pg_temp.eu(k text) returns text language plpgsql as $$ begin perform set_config('role','authenticated',true); perform set_config('request.jwt.claims', json_build_object('sub','00000000-0000-0000-0000-0000000000'||k,'role','authenticated')::text, true); perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-0000000000'||k,true); return '--- ' || k; end $$;
create or replace function pg_temp.trebuie_refuz(q text, ce text) returns text language plpgsql as $$ declare e text; begin begin execute q; exception when others then e := sqlerrm; end; if e is null then raise exception 'NU A FOST REFUZAT: %', ce; end if; return 'ok refuz · ' || ce || ' → ' || e; end $$;
create or replace function pg_temp.egal(a text, b text, ce text) returns text language plpgsql as $$ begin if a is distinct from b then raise exception 'GREȘIT %: așteptat %, primit %', ce, b, a; end if; return 'ok · ' || ce || ' = ' || coalesce(a,'null'); end $$;
create or replace function pg_temp.v(k text) returns text language sql as $$ select current_setting('t.'||k) $$;
create or replace function pg_temp.z(n int default 0) returns date language sql as $$ select pg_temp.v('zi')::date + n $$;
create or replace function pg_temp.p(z date default null) returns jsonb language sql as $$ select public.lab_ecran('patiserie', coalesce(z, pg_temp.z()))->'plan' $$;
create or replace function pg_temp.sarje() returns text language sql as $$ select string_agg((x->>'produs')||':'||(x->>'clasa')||':'||trim_scale((x->>'cantitate')::numeric)||':'||coalesce(x->>'conflict','-'),' ' order by n) from jsonb_array_elements(pg_temp.p()->'sarje') with ordinality s(x,n) $$;
create or replace function pg_temp.ordine() returns text language sql as $$ select string_agg((x->>'produs')||(x->>'clasa'),' ' order by n) from jsonb_array_elements(pg_temp.p()->'sarje') with ordinality s(x,n) $$;
create or replace function pg_temp.fab(p text, z date) returns text language sql security definer as $$ select trim_scale(f.plan)::text from horeca.fabrica_plan('patiserie',z) f where f.produs=p $$;
create or replace function pg_temp.linie(p text, f text default 'magazin') returns bigint language sql security definer as $$ select l.id from public.cmd_linii l join public.cmd_comenzi c on c.id=l.comanda_id where l.produs_nume=p and c.fel=f order by l.id limit 1 $$;
create or replace function pg_temp.toate() returns void language sql as $$ select public.lab_verificat('patiserie',pg_temp.z(),(select jsonb_agg(jsonb_build_object('cheie',x->>'cheie','cantitate',x->'cantitate')) from jsonb_array_elements(pg_temp.p()->'sarje') x where x->>'conflict'='necunoscut' and x->>'raspuns' is null),true) $$;
select set_config('t.zi',((now() at time zone 'Europe/Bucharest')::date + 3)::text,true);

set local session_replication_role = replica;
insert into public.profile_roles(user_id,role_code) values ('00000000-0000-0000-0000-0000000000f3','CB2B'),('00000000-0000-0000-0000-0000000000a1','SP'),('00000000-0000-0000-0000-0000000000e1','RL') on conflict do nothing;
insert into horeca.organizations(id,slug,nume,activa) values ('10000000-0000-0000-0000-000000000001','madame-magnifique','Proba',true) on conflict do nothing;
insert into horeca.locatii(organization_id,id,nume,tip,portal_space_id) values ('10000000-0000-0000-0000-000000000001','LAB','Lab','laborator','peciu-nou'),('10000000-0000-0000-0000-000000000001','PORUMBESCU','Porumbescu','magazin','porumbescu') on conflict do nothing;
insert into public.cmd_produse(nume,unitate,sectie) values ('Alfa','buc','patiserie'),('Beta','buc','patiserie'),('Gama','buc','patiserie'),('Aluat','kg','patiserie');
insert into public.cmd_comenzi(id,fel,client_nume,space_id,zi,ora_predare) overriding system value values (9001,'b2b','Client Exemplu',null,pg_temp.z(),'08:00'),(9002,'b2b','Alt Client',null,pg_temp.z(1),'23:30'),(9003,'magazin','','porumbescu',pg_temp.z(),null),(9004,'b2b','Nunta Exemplu',null,pg_temp.z(),'08:00');
insert into public.cmd_linii(comanda_id,produs_id,produs_nume,sectie,cantitate,unitate,stare) select x.c,p.id,p.nume,'patiserie',x.q,p.unitate,'confirmata' from (values (9001,'Alfa',30),(9002,'Beta',20),(9003,'Alfa',50),(9003,'Gama',60),(9004,'Gama',10)) x(c,p,q) join public.cmd_produse p on p.nume=x.p;
insert into public.evenimente(comanda_id,titlu,zi,ora_start) values (9004,'Eveniment exemplu',pg_temp.z(),'10:00');
insert into public.recom_comenzi values ('porumbescu',pg_temp.z(),9003);
insert into public.recom_decizii(space_id,de_la,pana_la,produs_id,minim_vitrina,date_folosite,decizie,cantitate) select 'porumbescu',pg_temp.z(),pg_temp.z(2),id,15,'{"necesar_vitrina":20}','aprobat',60 from public.cmd_produse where nume='Gama';
insert into public.lab_mutari(organization_id,linie_id,din,in_zi,cantitate,motiv,propusa) select '10000000-0000-0000-0000-000000000001',id,pg_temp.z(1),pg_temp.z(),20,'făcut mai devreme',false from public.cmd_linii where comanda_id=9002;
set local session_replication_role = origin;

\echo --- A. Cine
select pg_temp.eu('e1'); select pg_temp.egal(public.lab_sectii()::text,'[]','responsabilul nu are planificator'); select pg_temp.trebuie_refuz('select public.lab_ecran(''patiserie'')','responsabilul deschide planul');
select pg_temp.eu('f3'); select pg_temp.trebuie_refuz('select public.lab_ecran(''patiserie'')','B2B deschide planul'); select pg_temp.eu('a2'); select pg_temp.trebuie_refuz('select public.lab_ecran(''patiserie'')','altă secție'); select pg_temp.trebuie_refuz('select public.lab_ecran(''brutarie'')','brutarul, fără să fie șef');
select pg_temp.eu('f2'); select pg_temp.egal(public.lab_ecran('patiserie')->>'drept','vede','conducerea numai vede'); select pg_temp.trebuie_refuz('select public.lab_capacitate(''patiserie'',''buc'',100)','conducerea declară capacitatea');
select pg_temp.eu('a1'); select pg_temp.trebuie_refuz('select * from public.lab_jurnal','jurnalul direct'); select pg_temp.trebuie_refuz('select horeca.lab_plan(''patiserie'',current_date)','funcția internă'); select pg_temp.egal((public.lab_ecran('patiserie')::text ~* 'pret|valoare|avans_')::text,'false','șeful de secție nu vede bani');

\echo --- B. Prioritatea si ce nu se stie
select pg_temp.egal(pg_temp.sarje(),'Alfa:1:30:necunoscut Beta:2:20:necunoscut Gama:3:10:eveniment Alfa:4:50:necunoscut Gama:5:60:necunoscut','B2B în 24h, B2B, eveniment, magazin, magazin cu minim');
select pg_temp.egal(pg_temp.p()->'capacitate'->0->>'maxim',null,'capacitatea e de stabilit'); select pg_temp.egal(pg_temp.p()->'capacitate'->0->>'observat',null,'nici observată'); select pg_temp.egal(pg_temp.p()->'capacitate'->0->>'cerut','170','cerut');
select pg_temp.trebuie_refuz(format('select public.lab_accepta(''patiserie'',%L,%L)',pg_temp.z(),pg_temp.p()->>'amprenta'),'accept fără răspuns');
select pg_temp.toate();
select pg_temp.trebuie_refuz(format('select public.lab_verificat(''patiserie'',%L,%L,true)',pg_temp.z(),jsonb_build_array(jsonb_build_object('cheie','Gama|buc|3','cantitate',10))),'eveniment fără motiv');
select public.lab_verificat('patiserie',pg_temp.z(),'[{"cheie":"Gama|buc|3","cantitate":10}]',false,'neconfirmat');
savepoint acc; select public.lab_accepta('patiserie',pg_temp.z(),pg_temp.p()->>'amprenta'); select public.lab_accepta('patiserie',pg_temp.z(),pg_temp.p()->>'amprenta'); select pg_temp.egal(pg_temp.p()->'accept'->>'bun','true','planul acceptat');
reset role; select pg_temp.egal((select count(*)::text from public.lab_jurnal where fel='accept'),'1','a doua apăsare nu scrie iar'); select pg_temp.egal((select count(*)::text from public.notifications where user_id='00000000-0000-0000-0000-0000000000a2' and title like 'Planul de%'),'0','altă secție nu e anunțată'); select pg_temp.trebuie_refuz('delete from public.lab_jurnal','istoricul se șterge'); select pg_temp.trebuie_refuz('update public.lab_jurnal set cantitate=1','istoricul se schimbă');
select pg_temp.egal(horeca.lab_ordine('patiserie',pg_temp.z(),'Beta','buc')::text,'2','ordinea ajunge în Fabrica');
update public.cmd_linii set cantitate=70 where comanda_id=9003 and produs_nume='Gama'; select pg_temp.eu('a1'); select pg_temp.egal(pg_temp.p()->'accept'->>'bun','false','comandă schimbată: planul se acceptă din nou'); select pg_temp.egal((select x->>'raspuns' from jsonb_array_elements(pg_temp.p()->'sarje') x where x->>'cheie'='Gama|buc|5'),null,'cantitate crescută: se verifică iar'); rollback to acc;

\echo --- C. Capacitatea si mutarea
select public.lab_capacitate('patiserie','buc',140); select pg_temp.egal((pg_temp.p()->'capacitate'->0->>'peste')||'/'||(pg_temp.p()->'capacitate'->0->'propunere'->>'cantitate')||'/'||(pg_temp.p()->'capacitate'->0->'propunere'->>'ramane'),'20/20/0','160 din 140: propune 20'); 
reset role; select pg_temp.egal(pg_temp.fab('Gama',pg_temp.z()),'70','nimic nu se mută singur'); select pg_temp.eu('a1');
select pg_temp.trebuie_refuz(format('select public.lab_accepta(''patiserie'',%L,%L)',pg_temp.z(),pg_temp.p()->>'amprenta'),'accept peste capacitate');
select pg_temp.trebuie_refuz(format('select public.lab_muta(''patiserie'',%L,%L,%L,''loc'')',pg_temp.z(),jsonb_build_array(jsonb_build_object('linie',pg_temp.linie('Gama'),'cantitate',41)),pg_temp.z(1)),'sub minimul de vitrină');
select pg_temp.trebuie_refuz(format('select public.lab_muta(''patiserie'',%L,%L,%L,''loc'')',pg_temp.z(),jsonb_build_array(jsonb_build_object('linie',pg_temp.linie('Alfa'),'cantitate',5)),pg_temp.z(1)),'fără minim cunoscut'); select pg_temp.egal(public.lab_ecran('patiserie',pg_temp.z())->>'fara_minim','1','un rând fără minim: necunoscut, nu zero');
select pg_temp.trebuie_refuz(format('select public.lab_muta(''patiserie'',%L,%L,%L,''loc'')',pg_temp.z(),jsonb_build_array(jsonb_build_object('linie',pg_temp.linie('Alfa','b2b'),'cantitate',5)),pg_temp.z(1)),'clientul mai târziu');
select pg_temp.trebuie_refuz(format('select public.lab_muta(''patiserie'',%L,%L,%L,'''',true)',pg_temp.z(),jsonb_build_array(jsonb_build_object('linie',pg_temp.linie('Gama'),'cantitate',7)),pg_temp.z(1)),'altceva decât propunerea');
savepoint m; select public.lab_muta('patiserie',pg_temp.z(),(select jsonb_agg(jsonb_build_object('linie',y->'linie','cantitate',y->'cantitate')) from jsonb_array_elements(pg_temp.p()->'capacitate'->0->'propunere'->'linii') y),(pg_temp.p()->'capacitate'->0->'propunere'->>'in_zi')::date,'',true);
select pg_temp.egal(pg_temp.p()->'capacitate'->0->>'peste',null,'încape'); reset role; select pg_temp.egal(pg_temp.fab('Gama',pg_temp.z()),'50','planul Fabricii, ziua veche'); select pg_temp.egal((select sum(cantitate)::text from public.cmd_linii where comanda_id=9003),'110','comanda magazinului rămâne cum a fost scrisă');
select pg_temp.egal((select count(*)::text from public.notifications where user_id='00000000-0000-0000-0000-0000000000e1' and title='Vine mai târziu: Gama'),'1','responsabilul află'); select set_config('t.in',(select in_zi::text from public.lab_mutari where propusa),true) is not null; select pg_temp.egal(pg_temp.fab('Gama',pg_temp.v('in')::date),'20','planul Fabricii, ziua nouă');
savepoint an; update public.cmd_comenzi set stare='anulata' where id=9003; select pg_temp.egal(pg_temp.fab('Gama',pg_temp.v('in')::date),null,'comandă anulată: mutarea nu rămâne în plan'); rollback to an;
select pg_temp.eu('a1'); reset role; select set_config('t.m',(select id::text from public.lab_mutari where propusa),true) is not null; select pg_temp.eu('a1'); select public.lab_muta_inapoi(pg_temp.v('m')::bigint); reset role; select pg_temp.egal(pg_temp.fab('Gama',pg_temp.z()),'70','mutarea anulată'); select pg_temp.eu('a1'); rollback to m;
select pg_temp.trebuie_refuz(format('select public.lab_peste(''patiserie'',%L,''buc'',160,'''')',pg_temp.z()),'rămâne așa fără motiv'); select public.lab_peste('patiserie',pg_temp.z(),'buc',160,'vine un om în plus'); select pg_temp.egal(pg_temp.p()->'capacitate'->0->>'lasat','true','lăsat cu motiv');
select public.lab_accepta('patiserie',pg_temp.z(),pg_temp.p()->>'amprenta'); reset role;
savepoint i; insert into public.prod_realizat(organization_id,zi,sectie,produs_nume,cantitate,unitate,facut_de) values (public.cmag_org(),pg_temp.z(),'patiserie','Gama',5,'buc','00000000-0000-0000-0000-0000000000a1'); select pg_temp.eu('a1');
select pg_temp.trebuie_refuz(format('select public.lab_muta(''patiserie'',%L,%L,%L,''loc'')',pg_temp.z(),jsonb_build_array(jsonb_build_object('linie',pg_temp.linie('Gama'),'cantitate',10)),pg_temp.z(1)),'șarjă începută'); select pg_temp.egal(pg_temp.p()->'capacitate'->0->>'propunere',null,'nici nu se propune'); rollback to i;
savepoint f; delete from public.recom_decizii; select pg_temp.eu('a1'); select pg_temp.egal(pg_temp.p()->'capacitate'->0->>'propunere',null,'minim de stabilit: fără propunere, numai semnal'); rollback to f;

\echo --- D. Proceduri si dependente
select pg_temp.eu('a1'); select set_config('t.pa',public.lab_procedura_noua('patiserie','Proba aluat')::text,true) is not null; select set_config('t.pg',public.lab_procedura_noua('patiserie','Proba coacere')::text,true) is not null;
select pg_temp.trebuie_refuz(format('select public.lab_procedura_camp(%s,''pasi'',%L)',pg_temp.v('pa'),(select jsonb_agg('pas '||g) from generate_series(1,11) g)),'11 pași'); select pg_temp.trebuie_refuz(format('select public.lab_procedura_camp(%s,''minute'',''"0"'')',pg_temp.v('pa')),'zero minute'); select pg_temp.trebuie_refuz(format('select public.lab_procedura_camp(%s,''nume'',''"x"'')',pg_temp.v('pa')),'câmp nepermis');
select public.lab_procedura_camp(pg_temp.v('pa')::bigint,'pasi','["Cântărește","Amestecă"]'); select public.lab_procedura_camp(pg_temp.v('pa')::bigint,'minute','"45"'); select public.lab_procedura_camp(pg_temp.v('pa')::bigint,'minute',null); select pg_temp.egal((select x->>'minute' from jsonb_array_elements(public.lab_ecran('patiserie')->'proceduri') x where x->>'id'=pg_temp.v('pa')),null,'iar de stabilit');
select public.lab_procedura_camp(pg_temp.v('pa')::bigint,'produse',(select jsonb_agg((x->>'id')::text) from jsonb_array_elements(public.lab_ecran('patiserie')->'produse') x where x->>'nume'='Gama')); select public.lab_procedura_camp(pg_temp.v('pg')::bigint,'produse',(select jsonb_agg((x->>'id')::text) from jsonb_array_elements(public.lab_ecran('patiserie')->'produse') x where x->>'nume'='Alfa'));
select public.lab_procedura_camp(pg_temp.v('pg')::bigint,'dependente',jsonb_build_array(pg_temp.v('pa'))); select pg_temp.trebuie_refuz(format('select public.lab_procedura_camp(%s,''dependente'',%L)',pg_temp.v('pa'),jsonb_build_array(pg_temp.v('pg'))),'cerc');
select pg_temp.egal(pg_temp.ordine(),'Gama3 Gama5 Alfa1 Beta2 Alfa4','pregătirea urcă înaintea primei șarje care are nevoie de ea');
select pg_temp.trebuie_refuz(format('select public.lab_ordoneaza(''patiserie'',%L,''Gama|buc|5'',''ultima'',''motiv'')',pg_temp.z()),'pregătirea la urmă'); select public.lab_ordoneaza('patiserie',pg_temp.z(),'Beta|buc|2','prima','clientul vine mai devreme'); select pg_temp.egal(split_part(pg_temp.ordine(),' ',1),'Beta2','prima, cu motiv');
select pg_temp.trebuie_refuz(format('select public.lab_muta(''patiserie'',%L,%L,%L,''loc'')',pg_temp.z(),jsonb_build_array(jsonb_build_object('linie',pg_temp.linie('Alfa'),'cantitate',5)),pg_temp.z(-1)),'înaintea pregătirii');
select pg_temp.trebuie_refuz(format('select public.lab_procedura_camp(%s,''exceptie'',''{"peste":0,"unitate":"kg","echipament":"Robot"}'')',pg_temp.v('pa')),'prag zero'); select public.lab_procedura_camp(pg_temp.v('pa')::bigint,'exceptie','{"peste":20,"unitate":"buc","echipament":"Robot"}'); select public.lab_procedura_camp(pg_temp.v('pa')::bigint,'echipament','"manual"');
select pg_temp.egal((select string_agg(x->>'echipament',' ' order by x->>'cheie') from jsonb_array_elements(pg_temp.p()->'sarje') x where x->>'produs'='Gama'),'manual Robot','peste prag, alt echipament');

\echo --- E. Stocul si bonurile de corectie, cu un raspuns inventat in locul lui 0095
reset role; set local session_replication_role = replica;
insert into horeca.importuri(organization_id,id,nume_fisier,sha256,locatie_id,sursa,raport,de_la,pana_la,status) overriding system value values (public.cmag_org(),9001,'proba','x','LAB','gesto','retete','2026-01-01','2026-01-01','acceptat');
insert into public.prod_produse(cod,produs_id,nume,cod_gesto) select 'pr-'||nume,id,nume,'G-'||nume from public.cmd_produse where nume in ('Alfa','Beta');
insert into horeca.retete(organization_id,import_id,linie_nr,locatie_id,sursa,produs_cod,produs_denumire,ingredient_cod,ingredient_denumire,cantitate_neta,um,valabil_de_la) values (public.cmag_org(),9001,1,'LAB','gesto','G-Alfa','Alfa','F','Faina',100,'g','2026-01-01'),(public.cmag_org(),9001,2,'LAB','gesto','G-Beta','Beta','F','Faina',100,'g','2026-01-01');
set local session_replication_role = origin;
create or replace function horeca.validare_stoc(p_org uuid, p_loc text, p_coduri text[]) returns table (cod text, stare text, motiv text, cantitate numeric, um text, data date) language sql as $$ select c, 'bun', null, 6::numeric, 'kg', current_date from unnest(p_coduri) c $$;
create or replace function horeca.validare_comenzi(p_org uuid, p_comenzi bigint[]) returns table (comanda_id bigint, stare text, motiv text) language sql as $$ select c, case c when 9002 then 'bon_deschis' else 'liber' end, case c when 9002 then 'bon de transfer deschis' end from unnest(p_comenzi) c $$;
select pg_temp.eu('a1'); select pg_temp.egal((select string_agg(distinct x->>'motiv',',') from jsonb_array_elements(pg_temp.p()->'sarje') x where x->>'produs'='Alfa'),'cât de vechi poate fi stocul este de stabilit','fără regulă de vechime, stocul nu se folosește');
reset role; insert into horeca.parametri(organization_id,cod,valoare,valabil_de_la) values (public.cmag_org(),'lab_stoc_zile',2,'2026-01-01'); select pg_temp.eu('a1');
select pg_temp.egal((select string_agg((x->>'cheie')||'='||coalesce(x->>'conflict','-'),' ' order by x->>'cheie') from jsonb_array_elements(pg_temp.p()->'sarje') x where x->>'produs'<>'Gama'),'Alfa|buc|1=- Alfa|buc|4=lipsa Beta|buc|2=bon','6 kg: ajung pentru primele, nu și pentru ultima; bonul deschis oprește comanda');
select pg_temp.egal((select x->>'motiv' from jsonb_array_elements(pg_temp.p()->'sarje') x where x->>'cheie'='Alfa|buc|4'),'Faina: trebuie 10 kg, sunt 6','motivul, cu cifre'); select pg_temp.egal((select x->>'raspuns' from jsonb_array_elements(pg_temp.p()->'sarje') x where x->>'cheie'='Alfa|buc|4'),null,'confirmarea dată pe „nu știm” nu acoperă „nu ajunge”');
select pg_temp.trebuie_refuz(format('select public.lab_verificat(''patiserie'',%L,''[{"cheie":"Alfa|buc|4","cantitate":50}]'',true)',pg_temp.z()),'stoc insuficient, fără motiv');

\echo --- F. Productia observata: numai cu 4 saptamani de date
reset role; select pg_temp.egal(horeca.lab_observat('patiserie','buc')::text,null,'fără date'); set local session_replication_role = replica;
insert into horeca.miscari_stoc(organization_id,import_id,linie_nr,locatie_id,sursa,data,tip_miscare,cod_sursa,denumire_sursa,cantitate,um) select public.cmag_org(),9001,g,'LAB','gesto',current_date-g,'productie_intrare','G-Alfa','Alfa',100+g,'buc' from generate_series(1,20) g;
select pg_temp.egal(horeca.lab_observat('patiserie','buc')::text,null,'20 de zile nu ajung');
insert into horeca.miscari_stoc(organization_id,import_id,linie_nr,locatie_id,sursa,data,tip_miscare,cod_sursa,denumire_sursa,cantitate,um) select public.cmag_org(),9001,g,'LAB','gesto',current_date-g,'productie_intrare','G-Alfa','Alfa',100+g,'buc' from generate_series(21,30) g;
select pg_temp.egal(horeca.lab_observat('patiserie','buc')->>'maxim','130.0000','observat'); select pg_temp.eu('a1'); select pg_temp.egal(pg_temp.p()->'capacitate'->0->>'maxim','140','se folosește tot cea declarată');
reset role; rollback;
