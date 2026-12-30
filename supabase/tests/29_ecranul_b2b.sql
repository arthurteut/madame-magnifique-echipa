-- Probe pentru 0072 și 0073, cu date inventate. Se rulează ca postgres pe baza locală care are 0001-0073; totul se anulează la sfârșit.
\set ON_ERROR_STOP 1
\pset format unaligned
\pset tuples_only on
-- Date inventate. Rolurile: f2 GM, f3 AE + CB2B, a1 patiserie, a2 brutărie, a4 șofer, e3 artizan, m1 ADM, c1 EC
begin;
create or replace function pg_temp.eu(k text) returns text language plpgsql as $$ begin perform set_config('role','authenticated',true); perform set_config('request.jwt.claims', json_build_object('sub','00000000-0000-0000-0000-0000000000'||k,'role','authenticated')::text, true); perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-0000000000'||k,true); return k; end $$;
create or replace function pg_temp.trebuie_refuz(q text, ce text) returns text language plpgsql as $$ declare e text; begin begin execute q; exception when others then e := sqlerrm; end; if e is null then raise exception 'NU A FOST REFUZAT: %', ce; end if; return 'ok refuz · ' || ce || ' → ' || e; end $$;
create or replace function pg_temp.egal(a text, b text, ce text) returns text language plpgsql as $$ begin if a is distinct from b then raise exception 'GREȘIT %: așteptat %, primit %', ce, b, a; end if; return 'ok · ' || ce || ' = ' || coalesce(a,'null'); end $$;
set local session_replication_role = replica;
insert into auth.users(id,email) values ('00000000-0000-0000-0000-0000000000b1','m@x'),('00000000-0000-0000-0000-0000000000c1','c@x') on conflict do nothing;
insert into public.profiles(user_id,username,full_name,role_code) values ('00000000-0000-0000-0000-0000000000b1','proba.m1','Proba M1','ADM'),('00000000-0000-0000-0000-0000000000c1','proba.c1','Proba C1','EC');
insert into public.profile_roles(user_id,role_code) values ('00000000-0000-0000-0000-0000000000f3','CB2B');
insert into public.profile_spaces(user_id,space_id) values ('00000000-0000-0000-0000-0000000000e3','porumbescu') on conflict do nothing;
insert into horeca.organizations(id,slug,nume,activa) values ('10000000-0000-0000-0000-000000000001','madame-magnifique','Proba',true) on conflict do nothing;
insert into horeca.locatii(organization_id,id,nume,tip,portal_space_id) values ('10000000-0000-0000-0000-000000000001','PORUMBESCU','Porumbescu','magazin','porumbescu') on conflict do nothing;
insert into horeca.organization_members(organization_id,user_id,rol) values ('10000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-0000000000f2','owner') on conflict do nothing;
insert into public.bonus_vanzari(space_id,an,luna,vanzari,medie_zilnica) values ('porumbescu',2025,1,1000,50) on conflict do nothing;
insert into horeca.parametri(organization_id,cod,valoare) values ('10000000-0000-0000-0000-000000000001','tinta_profit',1) on conflict do nothing;
set local session_replication_role = origin;
select set_config('t.cr',(select id::text from public.cmd_produse where nume='Croissant cu unt'),true), set_config('t.pa',(select id::text from public.cmd_produse where nume='Pâine tradițională'),true);
select set_config('t.zi',((now() at time zone 'Europe/Bucharest')::date + 3)::text,true);
select set_config('t.ecran', horeca.cb2b_comenzi(now())::text, true) is not null;
select pg_temp.egal(current_setting('t.ecran'),'[]','fără comenzi, lista e goală');

select pg_temp.eu('f3');
\echo --- A. Accesul AE
select pg_temp.egal((select count(*)::text from public.bonus_vanzari),'0','AE nu mai vede vânzările');
select pg_temp.egal((select count(*)::text from horeca.parametri),'0','AE nu mai vede parametrii'); select pg_temp.egal((select count(*)::text from horeca.linii_pl),'0','AE nu mai vede liniile P&L');
select pg_temp.egal(public.can_use_pl()::text,'false','P&L închis'); select pg_temp.egal(public.cmd_birou()::text || public.evenimente_sef()::text,'truetrue','AE păstrează comenzile și evenimentele');
select pg_temp.trebuie_refuz('select public.tablou_bord()','tabloul cu încasări'); select pg_temp.trebuie_refuz('select public.bilant_zi()','bilanțul zilei'); select pg_temp.trebuie_refuz('select public.bonus_calcul(''porumbescu'')','bonusurile'); select pg_temp.trebuie_refuz('select public.decizii_de_luat()','deciziile GM');
select pg_temp.trebuie_refuz('select public.gm_azi()','ecranul GM'); select pg_temp.trebuie_refuz('select * from public.cmd_preturi','tabela de prețuri direct'); select pg_temp.trebuie_refuz('select horeca.gm_calendar(null::uuid)','funcția internă');
with u as (update public.profiles set role_code = 'GM' where username = 'proba.a1' returning 1) select pg_temp.egal((select count(*)::text from u),'0','AE nu poate schimba roluri');
reset role; select pg_temp.trebuie_refuz('update public.roles set is_admin = true where code = ''AE''','AE redevine conducere');

\echo --- C. Comanda preluata de conducere, de la inceput pana la livrare
select pg_temp.eu('f2');
select set_config('t.id', public.cmd_salveaza(jsonb_build_object('fel','b2b','zi',current_setting('t.zi'),'client_nume','Client Exemplu','ora','10:00','livrare','Strada Exemplu 1','telefon','0700','pregatit_la','porumbescu','linii',jsonb_build_array(jsonb_build_object('produs_id',current_setting('t.cr'),'cantitate',40),jsonb_build_object('produs_id',current_setting('t.pa'),'cantitate',6))))::text, true);
reset role; select pg_temp.egal((select count(*)::text from public.notifications where user_id='00000000-0000-0000-0000-0000000000f3' and title like 'Comandă nouă de la%'),'1','B2B află de comanda preluată de conducere');
select pg_temp.egal(horeca.cb2b_stare(current_setting('t.id')::bigint),'asteapta_productia','stare');
select pg_temp.eu('f3'); select pg_temp.trebuie_refuz(format('select public.cmd_client_confirmat(%s,''x'')',current_setting('t.id')),'confirmare înaintea producției');
reset role; select set_config('t.cl',(select client_id::text from public.cmd_comenzi where id=current_setting('t.id')::bigint),true);
select set_config('t.lcr',(select id::text from public.cmd_linii where comanda_id=current_setting('t.id')::bigint and sectie='patiserie'),true), set_config('t.lpa',(select id::text from public.cmd_linii where comanda_id=current_setting('t.id')::bigint and sectie='brutarie'),true);
select pg_temp.eu('a1'); select public.cmd_raspunde(array[current_setting('t.lcr')::bigint],'confirmata');
select pg_temp.eu('a2'); select public.cmd_raspunde(array[current_setting('t.lpa')::bigint],'confirmata');
reset role; select pg_temp.egal(horeca.cb2b_stare(current_setting('t.id')::bigint),'de_confirmat_client','stare'); select pg_temp.egal(horeca.cb2b_valoare(current_setting('t.id')::bigint)->>'stare','de_stabilit','valoare fără preț');
select pg_temp.eu('f3'); select pg_temp.egal(public.cb2b_ecran()->'comenzi'->0->>'pas','completeaza','pas: lipsește ora predării');
select public.cmd_completeaza(current_setting('t.id')::bigint,'{"ora_predare":"09:00","contact":"Om Exemplu"}'); 
select pg_temp.egal(public.cb2b_ecran()->'comenzi'->0->>'pas','cere_pret','pas: lipsește prețul');
select set_config('t.p1',public.cmd_pret_propune(current_setting('t.cr')::bigint,null,'buc',10,11,'2026-01-01','')::text,true), set_config('t.p2',public.cmd_pret_propune(current_setting('t.pa')::bigint,null,'buc',20,11,'2026-01-01','')::text,true);
select pg_temp.trebuie_refuz(format('select public.cmd_pret_decide(%s,true)',current_setting('t.p1')),'B2B își aprobă singur prețul');
select pg_temp.eu('f2'); select public.cmd_pret_decide(current_setting('t.p1')::bigint,true), public.cmd_pret_decide(current_setting('t.p2')::bigint,true);
select pg_temp.eu('f3'); select pg_temp.egal(public.cb2b_ecran()->'comenzi'->0->'valoare'->>'cu_tva','577.20','valoare 40x10 + 6x20, TVA 11%');
select pg_temp.egal(jsonb_array_length(public.cb2b_ecran()->'preturi')::text,'0','prețurile aprobate nu mai așteaptă'); select public.cmd_pret_propune(current_setting('t.cr')::bigint,current_setting('t.cl')::bigint,'buc',5,11,'2026-01-01','reducere') is not null;
select pg_temp.egal(public.cb2b_ecran()->'comenzi'->0->'valoare'->>'cu_tva','577.20','reducerea neaprobată nu schimbă valoarea');
select pg_temp.egal(public.cb2b_ecran()->'comenzi'->0->>'pas','confirma_clientul','pas');
-- Avansul de minim 20%: 20% din 577,20 este 115,44
select pg_temp.egal(((public.cb2b_ecran()->'comenzi'->0->'avans'->>'minim')::numeric = 115.44)::text,'true','avansul minim: 20% din total');
select set_config('t.am',public.cb2b_ecran()->'comenzi'->0->>'amprenta',true) is not null;
select pg_temp.trebuie_refuz(format('select public.cmd_client_confirmat(%s,%L)',current_setting('t.id'),current_setting('t.am')),'confirmare fără avans');
select pg_temp.trebuie_refuz(format('select public.cmd_client_confirmat(%s,%L,115.43)',current_setting('t.id'),current_setting('t.am')),'avans sub 20%');
select pg_temp.trebuie_refuz(format('select public.cmd_client_confirmat(%s,%L,600)',current_setting('t.id'),current_setting('t.am')),'avans peste total');
select pg_temp.trebuie_refuz('select * from public.cmd_avansuri','tabela de avansuri direct');
select pg_temp.eu('f2'); select pg_temp.trebuie_refuz(format('select public.cmd_client_confirmat(%s,%L)',current_setting('t.id'),current_setting('t.am')),'nici conducerea nu confirmă fără avans');
select pg_temp.eu('a1'); select pg_temp.trebuie_refuz(format('select public.cmd_client_confirmat(%s,%L,200)',current_setting('t.id'),current_setting('t.am')),'producția confirmă clientul');
reset role; select pg_temp.egal((select count(*)::text from public.cmd_avansuri),'0','refuzurile nu lasă avansuri în urmă'); select pg_temp.trebuie_refuz('update public.cmd_setari set avans_b2b_pct = 10','minim sub 20% în setări');
-- Contract și program zilnic: scrise de B2B, confirmate de GM
select pg_temp.egal((select count(*)::text from public.cmd_client_conditii),'0','niciun client fără avans din start');
select pg_temp.eu('a1'); select pg_temp.trebuie_refuz(format('select public.cmd_client_conditii_scrie(%s,true,true)',current_setting('t.cl')),'producția scrie contractul');
select pg_temp.eu('f3'); select pg_temp.trebuie_refuz('select * from public.cmd_client_conditii','tabela de condiții direct'); select pg_temp.trebuie_refuz(format('select public.cmd_client_conditii_scrie(%s,true,null)',current_setting('t.cl')),'program nespus');
savepoint sc; select public.cmd_client_conditii_scrie(current_setting('t.cl')::bigint,true,false); select pg_temp.trebuie_refuz(format('select public.cmd_client_confirmat(%s,%L)',current_setting('t.id'),current_setting('t.am')),'numai contract, fără program: se cere avans');
select public.cmd_client_conditii_scrie(current_setting('t.cl')::bigint,false,true); select pg_temp.trebuie_refuz(format('select public.cmd_client_confirmat(%s,%L)',current_setting('t.id'),current_setting('t.am')),'numai program, fără contract: se cere avans'); select pg_temp.egal(jsonb_array_length(public.cb2b_ecran()->'conditii')::text,'0','fără amândouă nu ajunge la GM');
select public.cmd_client_conditii_scrie(current_setting('t.cl')::bigint,true,true); select public.cmd_client_conditii_scrie(current_setting('t.cl')::bigint,true,true); select pg_temp.trebuie_refuz(format('select public.cmd_client_confirmat(%s,%L)',current_setting('t.id'),current_setting('t.am')),'neconfirmate de GM: se cere avans');
select set_config('t.co',public.cb2b_ecran()->'conditii'->0->>'id',true) is not null; select pg_temp.trebuie_refuz(format('select public.cmd_client_conditii_decide(%s,true)',current_setting('t.co')),'B2B își confirmă singur');
reset role; select pg_temp.egal((select count(*)::text from public.notifications where user_id='00000000-0000-0000-0000-0000000000f2' and title like 'De confirmat: contract%'),'1','GM află o singură dată');
savepoint nu; select pg_temp.eu('f2'); select public.cmd_client_conditii_decide(current_setting('t.co')::bigint,false); select pg_temp.trebuie_refuz(format('select public.cmd_client_conditii_decide(%s,true)',current_setting('t.co')),'confirmat după refuz'); select pg_temp.eu('f3'); select pg_temp.trebuie_refuz(format('select public.cmd_client_confirmat(%s,%L)',current_setting('t.id'),current_setting('t.am')),'refuzat de GM: se cere avans'); rollback to nu;
select pg_temp.eu('f2'); select public.cmd_client_conditii_decide(current_setting('t.co')::bigint,true); select public.cmd_client_conditii_decide(current_setting('t.co')::bigint,true);
reset role; select pg_temp.egal((select bool_and(de='00000000-0000-0000-0000-0000000000f3' and confirmat_de='00000000-0000-0000-0000-0000000000f2' and confirmat_la is not null)::text from public.cmd_client_conditii where inchis_la is null),'true','se vede cine a scris și cine a confirmat'); select pg_temp.egal((select count(*)::text from public.notifications where user_id='00000000-0000-0000-0000-0000000000f3' and title like 'Fără avans%'),'1','B2B află o dată');
select pg_temp.eu('f3'); select public.cmd_client_confirmat(current_setting('t.id')::bigint,current_setting('t.am')); reset role; select pg_temp.egal(horeca.cb2b_stare(current_setting('t.id')::bigint),'confirmat','contract și program confirmate: comanda trece fără avans');
savepoint pl; update public.cmd_linii set cantitate=80 where id=current_setting('t.lcr')::bigint; select pg_temp.eu('f3'); select pg_temp.egal(public.cb2b_ecran()->'comenzi'->0->'avans'->>'ok','true','cantitate în plus: tot fără avans'); rollback to pl;
reset role; update public.cmd_comenzi set confirmat_la = now() - interval '1 minute' where id=current_setting('t.id')::bigint; update public.cmd_client_conditii set confirmat_la = now() - interval '2 minutes' where confirmat_la is not null;
select pg_temp.eu('f3'); select public.cmd_client_conditii_scrie(current_setting('t.cl')::bigint,true,false);
reset role; select pg_temp.egal((select count(*)||'/'||count(inchis_la) from public.cmd_client_conditii),'4/3','programul se încheie: urma rămâne'); select pg_temp.egal(horeca.cb2b_stare(current_setting('t.id')::bigint),'confirmat','comanda deja confirmată rămâne confirmată');
update public.cmd_linii set cantitate=41 where id=current_setting('t.lcr')::bigint; select pg_temp.eu('f3'); select pg_temp.egal(public.cb2b_ecran()->'comenzi'->0->'avans'->>'ok','false','schimbată după încheiere: cere avans'); rollback to sc;
savepoint sd; reset role; insert into public.cmd_clienti(nume) values ('Alt Client Exemplu'); select set_config('t.c2',(select id::text from public.cmd_clienti where nume='Alt Client Exemplu'),true) is not null; select pg_temp.eu('f2'); select public.cmd_client_conditii_scrie(current_setting('t.c2')::bigint,true,true); reset role; select pg_temp.egal((select (confirmat_de='00000000-0000-0000-0000-0000000000f2')::text from public.cmd_client_conditii),'true','scris de GM: confirmat pe loc');
select pg_temp.eu('f3'); select pg_temp.trebuie_refuz(format('select public.cmd_client_confirmat(%s,%L)',current_setting('t.id'),current_setting('t.am')),'contractul altui client nu ajută'); rollback to sd;
select pg_temp.eu('f3'); select public.cmd_client_confirmat(current_setting('t.id')::bigint,current_setting('t.am'),115.44); select public.cmd_client_confirmat(current_setting('t.id')::bigint,current_setting('t.am'),115.44);
reset role; select pg_temp.egal((select count(*)||'/'||sum(suma) from public.cmd_avansuri),'1/115.44','trimis de două ori, scris o dată');
savepoint av; select pg_temp.eu('f3'); select public.cmd_avans_scoate(current_setting('t.id')::bigint); select pg_temp.egal(public.cb2b_ecran()->'comenzi'->0->>'pas','confirma_clientul','avans scos: comanda nu mai e confirmată'); select pg_temp.egal(public.cb2b_ecran()->'comenzi'->0->>'reconfirmare','false','dar comanda nu s-a schimbat');
reset role; select pg_temp.egal((select count(*)::text from public.notifications where user_id='00000000-0000-0000-0000-0000000000f2' and title like 'Avans scos%'),'1','conducerea află'); rollback to av;
savepoint cr; update public.cmd_linii set cantitate=80 where id=current_setting('t.lcr')::bigint; select pg_temp.eu('f3'); select pg_temp.egal((((public.cb2b_ecran()->'comenzi'->0->'avans'->>'lipsa')::numeric) = 204.24-115.44)::text,'true','comanda crește: se cere diferența de avans');
select pg_temp.trebuie_refuz(format('select public.cmd_client_confirmat(%s,%L)',current_setting('t.id'),public.cb2b_ecran()->'comenzi'->0->>'amprenta'),'reconfirmare fără diferența de avans'); select public.cmd_client_confirmat(current_setting('t.id')::bigint,public.cb2b_ecran()->'comenzi'->0->>'amprenta',88.80); rollback to cr;
\echo --- C2. Clientul B2B nu se serveste din magazin
select pg_temp.eu('f2'); select pg_temp.trebuie_refuz(format('select public.cmd_salveaza(%L)',jsonb_build_object('fel','client','space_id','porumbescu','zi',current_setting('t.zi'),'client_nume',' client exemplu ','linii',jsonb_build_array(jsonb_build_object('produs_id',current_setting('t.cr'),'cantitate',5)))),'client B2B servit din magazin');
savepoint mg; select public.cmd_salveaza(jsonb_build_object('fel','client','space_id','porumbescu','zi',current_setting('t.zi'),'client_nume','Un om oarecare','total',100,'avans',20,'linii',jsonb_build_array(jsonb_build_object('produs_id',current_setting('t.cr'),'cantitate',5)))) is not null; rollback to mg;
reset role; select pg_temp.egal(horeca.cb2b_stare(current_setting('t.id')::bigint),'confirmat','stare'); select pg_temp.egal(horeca.cb2b_stare(current_setting('t.id')::bigint,((current_setting('t.zi')::date-1)+time '19:00') at time zone 'Europe/Bucharest'),'in_productie','stare după ora 19 din ajun');
select pg_temp.eu('a2'); select pg_temp.trebuie_refuz(format('select public.cmd_linii_gata(array[%s])',current_setting('t.lcr')),'brutarul apasă Done la patiserie'); select public.cmd_linii_gata(array[current_setting('t.lpa')::bigint]);
select pg_temp.eu('a1'); select pg_temp.trebuie_refuz(format('select public.cmd_linii_gata(array[%s])',current_setting('t.lcr')),'patiseria închide ce termină artizanul');
select pg_temp.eu('e3'); select public.cmd_linii_gata(array[current_setting('t.lcr')::bigint]);
select public.cmd_linii_gata(array[current_setting('t.lcr')::bigint],false); reset role; select pg_temp.egal(horeca.cb2b_stare(current_setting('t.id')::bigint),'confirmat','Done dat înapoi'); select pg_temp.eu('e3'); select public.cmd_linii_gata(array[current_setting('t.lcr')::bigint]);
select pg_temp.egal((select l->>'gata_la' is not null from jsonb_array_elements(public.cmd_zi(current_setting('t.zi')::date)->'comenzi') c, jsonb_array_elements(c->'linii') l where l->>'id'=current_setting('t.lcr'))::text,'true','foaia comenzilor spune ce e gata');
reset role; select pg_temp.egal(horeca.cb2b_stare(current_setting('t.id')::bigint),'pregatit','stare');
savepoint s; update public.cmd_linii set cantitate=50 where id=current_setting('t.lcr')::bigint; select pg_temp.egal(horeca.cb2b_stare(current_setting('t.id')::bigint),'de_confirmat_client','cantitate schimbată: se reconfirmă'); select pg_temp.egal((select (gata_la is null)::text from public.cmd_linii where id=current_setting('t.lcr')::bigint),'true','și Done-ul secției cade'); rollback to s;
insert into public.evenimente(titlu,zi,ora_start,tip,status,comanda_id) values ('Eveniment Exemplu',current_setting('t.zi')::date,'11:00','b2b','confirmat',current_setting('t.id')::bigint);
select pg_temp.egal((select string_agg(x->>'fel'||':'||(x->>'stare'),',') from jsonb_array_elements(horeca.gm_calendar(public.cmag_org())) x where x->>'comanda_id'=current_setting('t.id')),'eveniment:pregatit','calendarul GM arată evenimentul o dată, cu starea adevărată');
select pg_temp.egal((select (count(*) > 0 and bool_and(x ?& array['zi','ora','fel','titlu','cine','unde','de_confirmat','id','comanda_id','stare']))::text from jsonb_array_elements(horeca.gm_calendar(public.cmag_org())) x),'true','cheile din 0071 rămân toate');
savepoint k; update public.evenimente set anulat=true where comanda_id=current_setting('t.id')::bigint; select pg_temp.egal((select string_agg(x->>'fel'||':'||(x->>'id'),',') from jsonb_array_elements(horeca.gm_calendar(public.cmag_org())) x where x->>'comanda_id'=current_setting('t.id')),'comanda:'||current_setting('t.id'),'fără eveniment, comanda apare cu numărul ei'); rollback to k;
select set_config('t.lv',(select id::text from public.livrari where comanda_id=current_setting('t.id')::bigint),true);
select pg_temp.eu('a4'); select public.liv_stare(current_setting('t.lv')::bigint,'livrat','{"primit_de":"Om Exemplu","fara_poza":"proba"}');
reset role; select pg_temp.egal(horeca.cb2b_stare(current_setting('t.id')::bigint),'livrat','stare');
update public.livrari set facut_la = now() - interval '25 hours' where comanda_id=current_setting('t.id')::bigint;
select pg_temp.eu('f3'); select pg_temp.egal(public.cb2b_ecran()->'comenzi'->0->>'pas','intreaba_cum_a_fost','pas după 24 de ore');
select public.cmd_urmarire_pune(current_setting('t.id')::bigint,false,'Exemplu de nemulțumire'); select pg_temp.egal(public.cb2b_ecran()->'comenzi'->0->>'pas',null,'nu mai cere nimic');
reset role; select pg_temp.egal((select count(*)::text from public.notifications where user_id='00000000-0000-0000-0000-0000000000f2' and title like 'Client nemulțumit%'),'1','GM află imediat');
\echo --- D. Capacitate
reset role; select pg_temp.egal((select stare from horeca.incarcare_sectii(current_setting('t.zi')::date,current_setting('t.zi')::date) where sectie='patiserie'),'gri','fără maxim: gri');
insert into public.capacitate_sectie values ('10000000-0000-0000-0000-000000000001','patiserie','buc',100);
set local session_replication_role = replica;
insert into public.cmag_linii(zi,space_id,produs_nume,sectie,fix,propus) select current_setting('t.zi')::date-7*k,'porumbescu','Croissant','patiserie',50+k*4,50 from generate_series(1,2) k;
set local session_replication_role = origin;
select pg_temp.egal((select obisnuit::text||'/'||zile_in_medie||'/'||stare from horeca.incarcare_sectii(current_setting('t.zi')::date,current_setting('t.zi')::date) where sectie='patiserie'),'56.0/2/verde','56 + 40 sub 100, fără prag de atenție');
insert into horeca.parametri(organization_id,cod,valoare) values ('10000000-0000-0000-0000-000000000001','capacitate_atentie_pct',90); select pg_temp.egal((select stare from horeca.incarcare_sectii(current_setting('t.zi')::date,current_setting('t.zi')::date) where sectie='patiserie'),'galben','96 din 100');
update public.capacitate_sectie set maxim_pe_zi=90; select pg_temp.egal(horeca.gm_capacitate()->'depasiri'->0->>'cerut','96.0','alerta GM din aceeași socoteală');

\echo --- E. Sarcina de la GM
select pg_temp.eu('f2'); select set_config('t.s',public.sarcina_da(jsonb_build_object('titlu','Sarcină exemplu','termen',current_setting('t.zi'),'pentru','00000000-0000-0000-0000-0000000000f3'))::text,true);
select set_config('t.s2',public.sarcina_da(jsonb_build_object('titlu','Sarcină de secție','termen',current_setting('t.zi'),'sectie','brutarie','space_id','peciu-nou'))::text,true);
select pg_temp.eu('a1'); select pg_temp.trebuie_refuz(format('select public.sarcina_gata(%s)',current_setting('t.s')),'alt om închide sarcina'); select pg_temp.trebuie_refuz(format('select public.sarcina_gata(%s)',current_setting('t.s2')),'altă secție închide sarcina');
select pg_temp.eu('a2'); select public.sarcina_gata(current_setting('t.s2')::bigint);
select pg_temp.eu('f3'); select pg_temp.trebuie_refuz('select public.sarcina_da(''{"titlu":"abc","termen":"2027-01-10"}'')','AE dă sarcini'); select pg_temp.egal(jsonb_array_length(public.cb2b_ecran()->'sarcini')::text,'1','o sarcină pe ecran'); select public.sarcina_gata(current_setting('t.s')::bigint); select pg_temp.egal(public.cb2b_ecran()->>'sarcini','[]','după Done dispare');
reset role; select pg_temp.egal((select count(*)::text from public.agenda_bife where sarcina_id=current_setting('t.s')::bigint),'1','bifa sarcinii');
select pg_temp.eu('f2'); select public.sarcina_da(jsonb_build_object('titlu','Altă sarcină','termen',current_setting('t.zi'),'pentru','00000000-0000-0000-0000-0000000000f3')) is not null; select pg_temp.egal((position('Altă sarcină' in public.agenda_zi('birou')::text)=0)::text,'true','agenda care se repetă nu arată sarcina');
select public.cmd_pret_propune(current_setting('t.cr')::bigint,null,'kg',30,11,'2026-01-01','') is not null; select pg_temp.egal(jsonb_array_length(public.cb2b_ecran()->'preturi')::text,'1','prețul pus de conducere e deja aprobat; rămâne doar reducerea propusă');
\echo --- F. Alti oameni
select pg_temp.eu('e2'); select pg_temp.trebuie_refuz('select public.cb2b_ecran()','vânzătorul'); set local role anon; select pg_temp.trebuie_refuz('select public.cb2b_ecran()','fără cont');
reset role; select 'chei în ecran: '||string_agg(k,', ') from (select jsonb_object_keys(horeca.cb2b_comenzi(now()-interval '1 day')->0) k) q;
rollback;
