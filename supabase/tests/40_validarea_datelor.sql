-- Validarea datelor (0095): fiecare flux cu un rând bun și rânduri rele, bonul de cel mult 3 rânduri, semnalarea, acceptarea, poarta spre P&L, scadențele, cine intră.
-- Rulează după 0095, pe o bază de probă (0090 trebuie să existe). Date inventate, totul se dă înapoi la final. Ultimul rând: „TOATE PROBELE AU TRECUT”.
\set ON_ERROR_STOP 1
\pset format unaligned
\pset tuples_only on
begin;
create function pg_temp.eu(k text) returns text language plpgsql as $$ declare u uuid; begin reset role; select user_id into strict u from public.profiles where username = k || '.c'; perform set_config('request.jwt.claims', json_build_object('sub',u,'role','authenticated')::text, true), set_config('request.jwt.claim.sub',u::text,true), set_config('role','authenticated',true); return '— ' || k; end $$;
create function pg_temp.refuz(q text, ce text, m text default null) returns text language plpgsql as $$ declare e text; begin begin execute q; exception when others then e := sqlerrm; end; if e is null then raise exception 'NU A FOST REFUZAT: %', ce; end if; if m is not null and e not like '%' || m || '%' then raise exception 'REFUZ DIN ALT MOTIV %: %', ce, e; end if; return 'OK refuz · ' || ce; end $$;
create function pg_temp.egal(a text, b text, ce text) returns text language plpgsql as $$ begin if a is distinct from b then raise exception 'GREȘIT %: așteptat %, primit %', ce, b, a; end if; return 'OK · ' || ce || ' = ' || coalesce(a,'null'); end $$;
\set o '''10000000-0000-0000-0000-000000000001'''
create function pg_temp.r(f text, t text) returns text language sql stable security definer as $$ select string_agg(rezultat || case when motive <> '{}' then ': ' || array_to_string(motive, '; ') else '' end, ' | ' order by cheie) from horeca.verif_inregistrari where organization_id = '10000000-0000-0000-0000-000000000001' and flux = f and titlu like t $$;
create function pg_temp.z(n int) returns date language sql stable as $$ select (now() at time zone 'Europe/Bucharest')::date + n $$;
create function pg_temp.ruleaza() returns text language sql security definer as $$ select horeca.verif_ruleaza('10000000-0000-0000-0000-000000000001'); select 'rulat' $$;
set local session_replication_role = replica;
insert into horeca.organizations(id,slug,nume,activa) values (:o,'madame-magnifique','Proba',true);
insert into horeca.locatii(organization_id,id,nume,tip,portal_space_id) values (:o,'MAG-A','Magazin A','magazin','porumbescu'),(:o,'MAG-B','Magazin B','magazin','dumbravita'),(:o,'LAB-A','Laborator A','laborator','peciu-nou'),(:o,'FIRMA','Costuri comune','firma','birou');
insert into auth.users(id,email) select ('00000000-0000-0000-0000-0000000002' || lpad(n::text,2,'0'))::uuid, n || '@c' from generate_series(1,8) n;
insert into public.profiles(user_id,username,full_name,role_code) select ('00000000-0000-0000-0000-0000000002' || lpad(n::text,2,'0'))::uuid, u || '.c', 'Om ' || n, r from (values (1,'gm','GM'),(2,'ec','EC'),(3,'adm','ADM'),(4,'ae','AE'),(5,'rl','RL'),(6,'sp','SP'),(7,'gd','GD'),(8,'v','V')) x(n,u,r);
insert into horeca.organization_members(organization_id,user_id,rol) select :o, user_id, case username when 'ec.c' then 'finance' else 'owner' end from public.profiles where username in ('gm.c','ec.c','adm.c');
insert into horeca.importuri(organization_id,id,nume_fisier,sha256,locatie_id,sursa,raport,de_la,pana_la,status,raport_validare,total_control) overriding system value values (:o,1,'proba','x','FIRMA','gesto','miscari_stoc',pg_temp.z(-9),pg_temp.z(0),'acceptat','{}',null),
  (:o,2,'v','x','MAG-A','gesto','vanzari_zi',pg_temp.z(-2),pg_temp.z(-2),'acceptat','{"statistici":{"bonuri_gesto":10}}',100),(:o,3,'v','x','MAG-A','gesto','vanzari_zi',pg_temp.z(-3),pg_temp.z(-3),'acceptat','{"statistici":{}}',100),(:o,4,'v','x','MAG-A','gesto','vanzari_zi',pg_temp.z(-4),pg_temp.z(-4),'carantina','{}',100);
insert into horeca.gesto_legatura(organization_id,firma_gesto,mcp_url,functie_url,zile_istoric) values (:o,1,'x','x',5); insert into horeca.surse_autoritare(organization_id,locatie_id,raport,sursa,frecventa) values (:o,'MAG-A','vanzari_zi','gesto','zilnic');
insert into horeca.vanzari_auto_zile(organization_id,locatie_id,zi,stare,import_id) values (:o,'MAG-A',pg_temp.z(-2),'incarcata',2),(:o,'MAG-A',pg_temp.z(-3),'incarcata',3),(:o,'MAG-A',pg_temp.z(-4),'carantina',4),(:o,'MAG-A',pg_temp.z(-5),'fara_vanzare',null);
-- transferuri: 100 bun; 101 cantitate; 102 fără intrare; 103 azi, pe drum; fără număr; 104 aviz fără pereche; 105 predare neconfirmată, dar bun în Gesto
insert into horeca.miscari_stoc(organization_id,import_id,linie_nr,locatie_id,sursa,data,locatie_pereche_id,tip_miscare,cod_sursa,denumire_sursa,cantitate,um,document_nr,cost_unitar_fara_tva)
  select :o,1,row_number() over (),l,'gesto',pg_temp.z(d),p,case when i then 'transfer_iesire' else 'transfer_intrare' end,c,c,q,'buc',nr,k from (values ('LAB-A','MAG-A',true,'Ecler',10,'100',-2,2),('MAG-A','LAB-A',false,'Ecler',10,'100',-1,2),('LAB-A','MAG-A',true,'Tarta',10,'101',-2,2),('MAG-A','LAB-A',false,'Tarta',8.5,'101',-2,2),
   ('LAB-A','MAG-A',true,'Ecler',5,'102',-2,2),('LAB-A','MAG-A',true,'Ecler',5,'103',0,2),('LAB-A','MAG-A',true,'Choux',5,null,-2,2),('LAB-A','MAG-A',true,'Ecler',10,'106',-2,2),('MAG-A','LAB-A',false,'Ecler',10,'106',-2,3),('LAB-A','MAG-A',true,'Ecler',4,'105',-2,2),('MAG-A','LAB-A',false,'Ecler',4,'105',-2,2)) x(l,p,i,c,q,nr,d,k);
insert into horeca.gesto_documente(organization_id,id_gesto,locatie_id,tip,fel,numar,partener,facut_la,data_document,linii,pereche_id) values (:o,1,'LAB-A','aviz','transfer','104','x',now(),pg_temp.z(-2),3,null),(:o,2,'LAB-A','aviz','transfer','107','x',now(),pg_temp.z(-2),3,3),(:o,3,'MAG-A','receptie','laborator','107','x',now(),pg_temp.z(-2),3,2),(:o,4,'MAG-A','aviz','donatie','108','x',now(),pg_temp.z(-2),3,null);
insert into public.fabrica_predari(organization_id,zi,space_id,destinatie,bon_numar,catre_space_id,predat_de,apasat_de) select :o,pg_temp.z(d),'peciu-nou','Magazin A',n,'porumbescu',u,u from (values (-2,'105'),(0,'109')) x(d,n), gen_random_uuid() u;
-- recepții: f1 bună; f2 numărat altceva; f3 fără comandă; f4 chirie; f5 aviz fără factură
insert into horeca.articole(organization_id,id,denumire,tip,um_baza) values (:o,'FAINA','Făină','materie_prima','kg');
insert into horeca.facturi_furnizori(id,organization_id,sursa,furnizor,furnizor_cui,numar,data_factura,scadenta,total_cu_tva,locatie_id,fel,marfa_ok) select ('20000000-0000-0000-0000-00000000000' || n)::uuid,:o,s,'Moara Proba','RO1',nr,pg_temp.z(-6),pg_temp.z(sc),t,'LAB-A',fel,ok from (values (1,'depozit','F-111',2,100.50,'factura',true),(2,'depozit','F-222',-1,200,'factura',true),(3,'depozit','F-333',20,300,'factura',null),(4,'adm','F-444',null,400,'factura',null),(5,'depozit','A-555',null,null,'aviz',true)) x(n,s,nr,sc,t,fel,ok);
insert into public.aprov_linii(organization_id,cale,comanda_id,articol_id,cantitate_baza,stare,sosit_baza,sosit_la,document_id,facuta_de) select :o,'furnizor',1,'FAINA',c,'primit',q,now(),('20000000-0000-0000-0000-00000000000' || n)::uuid,gen_random_uuid() from (values (1,50,50),(2,50,45),(5,10,10)) x(n,c,q);
-- rebut, producție, inventar, cost, salarii
insert into horeca.costuri_estimate values (:o,'P1','buc',1,true,'x','x'),(:o,'P2','buc',1,false,'x','x');
insert into public.rebut_linii(space_id,zi,cod,nume,unitate,cantitate,motiv) values ('porumbescu',pg_temp.z(-2),'P1','Rebut bun','buc',2,'expirat'),('porumbescu',pg_temp.z(-2),'P1','Rebut mut','buc',2,''),('porumbescu',pg_temp.z(-2),'P2','Rebut cost','buc',2,'ars'),('porumbescu',pg_temp.z(-2),'P9','Rebut nou','buc',2,'ars');
insert into public.cmd_produse(id,nume,sectie,unitate) overriding system value select 9000 + n, p, (select cod from public.cmd_sectii order by cod limit 1), 'buc' from (values (1,'Produs cu cod'),(2,'Produs dublu')) x(n,p);
insert into public.prod_produse(cod,produs_id,nume,cod_gesto,baza) values ('zz1',9001,'Produs cu cod','G1','buc'),('zz2',9002,'Produs dublu','G2','buc'),('zz3',null,'Produs dublu','G3','buc');
insert into public.prod_realizat(organization_id,zi,sectie,produs_nume,cantitate,facut_de) select :o,pg_temp.z(-2),(select cod from public.cmd_sectii order by cod limit 1),p,5,gen_random_uuid() from unnest(array['Produs cu cod','Produs dublu','Produs necunoscut']) p;
insert into horeca.stocuri(organization_id,import_id,linie_nr,locatie_id,sursa,data,tip_stoc,cod_sursa,denumire_sursa,cantitate,um) select :o,1,row_number() over (),'MAG-B','gesto',pg_temp.z(-3),t,c,c,q,'buc' from (values ('faptic','I1',5),('scriptic','I1',5),('faptic','I2',4),('scriptic','I2',5),('faptic','I3',4),('scriptic','I3',5),('faptic','I4',4),('scriptic','I4',5),('faptic','I5',1),('scriptic','I5',5),('faptic','I6',1)) x(t,c,q);
insert into horeca.harta_conturi(organization_id,prefix_cont,linie) values (:o,'612','chirie'); insert into horeca.harta_locuri_munca(organization_id,cod_locm,departament,locatie_id,metoda) values (:o,'1','regie','FIRMA','direct');
insert into horeca.balanta(organization_id,import_id,linie_nr,locatie_id,sursa,luna,cont,denumire,suma) values (:o,1,1,'FIRMA','softpro',date_trunc('month',pg_temp.z(0)),'612.01','Chirii',10),(:o,1,2,'FIRMA','softpro',date_trunc('month',pg_temp.z(0)),'699','Altele',10),(:o,1,3,'FIRMA','softpro',date_trunc('month',pg_temp.z(0)),'707','Venituri',10);
insert into horeca.cost_personal(organization_id,import_id,linie_nr,locatie_id,sursa,luna,cod_locm,oameni,brut) values (:o,1,1,'FIRMA','softpro',date_trunc('month',pg_temp.z(0)),'1',2,1000),(:o,1,2,'FIRMA','softpro',date_trunc('month',pg_temp.z(0)),'9',2,0);
-- casă: o plată cu poză, una fără; un total de card pentru extras
insert into horeca.casa_inchideri(id,organization_id,locatie_id,zi,card_pos,fond,toleranta,prag_inversiune,creata_de) overriding system value values (1,:o,'MAG-A',pg_temp.z(-3),777.70,300,0,0,gen_random_uuid()),(2,:o,'MAG-A',pg_temp.z(-2),1,300,0,0,gen_random_uuid());
insert into horeca.casa_pv(id,inchidere_id,tip) overriding system value values (1,1,'numerar'),(2,2,'numerar'); insert into horeca.casa_pv_motive(pv_id,organization_id,cod,suma,semn,poza) values (1,:o,'plata_casa',10,-1,'p.jpg'),(2,:o,'plata_casa',10,-1,null);
insert into horeca.conta_conturi_banca(id,organization_id,banca,ultimele4,valuta,din_luna) overriding system value values (1,:o,'Banca Proba','1234','RON','2026-01-01');
set local session_replication_role = origin;

\echo --- 1. Fiecare flux
select pg_temp.ruleaza();
select pg_temp.egal((select string_agg(flux || ' ' || eroare, ' | ') from horeca.verif_rulari), null, 'nicio regulă căzută');
select pg_temp.egal((select count(*)::text from horeca.verif_rulari), '11', 'toate fluxurile au rulat');
select pg_temp.egal(pg_temp.r('vanzare','Vânzările din ' || to_char(pg_temp.z(-2),'DD.MM')), 'trece', 'ziua bună');
select pg_temp.egal(pg_temp.r('vanzare','Vânzările din ' || to_char(pg_temp.z(-3),'DD.MM')), 'de_stabilit: lipsește numărul de bonuri', 'ziua fără bonuri');
select pg_temp.egal(pg_temp.r('vanzare','Vânzările din ' || to_char(pg_temp.z(-4),'DD.MM')), 'carantina: totalul pe produse nu este egal cu totalul din Gesto', 'ziua în carantină');
select pg_temp.egal(pg_temp.r('vanzare','Vânzările din ' || to_char(pg_temp.z(-5),'DD.MM')), null, 'ziua închisă nu se verifică');
select pg_temp.egal(pg_temp.r('transfer','Bonul 100'), 'trece', 'transfer simetric, primit a doua zi');
select pg_temp.egal(pg_temp.r('transfer','Bonul 101'), 'corectie: Tarta: ieșit 10, intrat 8,5; valoarea de ieșire nu este egală cu cea de intrare', 'transfer cu altă cantitate');
select pg_temp.egal(pg_temp.r('transfer','Bonul 102'), 'corectie: a plecat, dar intrarea lipsește', 'transfer fără intrare');
select pg_temp.egal(pg_temp.r('transfer','Bonul 103'), 'de_stabilit: marfa este pe drum', 'transfer de azi');
select pg_temp.egal(pg_temp.r('transfer','Bonul 104'), 'corectie: avizul nu are recepția pereche în Gesto', 'aviz fără pereche');
select pg_temp.egal(pg_temp.r('transfer','Bonul 105'), 'corectie: primirea nu a fost confirmată', 'două urme ale aceluiași bon, un singur rând');
select pg_temp.egal(pg_temp.r('transfer','Bonul 106'), 'corectie: valoarea de ieșire nu este egală cu cea de intrare', 'valoarea diferă cu peste 1 leu');
select pg_temp.egal(pg_temp.r('transfer','Bonul 107'), 'trece', 'aviz cu pereche');
select pg_temp.egal(pg_temp.r('transfer','Bonul 108'), null, 'donația nu este transfer');
select pg_temp.egal(pg_temp.r('transfer','Bonul 109'), 'de_stabilit: marfa este pe drum; bonul nu a fost găsit încă în Gesto', 'predare de azi');
select pg_temp.egal(pg_temp.r('transfer','Choux%'), 'corectie: transferul nu are număr de bon', 'mișcare fără document');
select pg_temp.egal(pg_temp.r('receptie','%F-111%'), 'trece', 'comandă = numărătoare = factură');
select pg_temp.egal(pg_temp.r('receptie','%F-222%'), 'carantina: Făină: comandat 50, numărat 45 kg', 'numărat mai puțin');
select pg_temp.egal(pg_temp.r('receptie','%F-333%'), 'carantina: marfa nu are comandă', 'marfă fără comandă');
select pg_temp.egal(pg_temp.r('receptie','%F-444%'), 'de_stabilit: nu se știe dacă este marfă sau serviciu', 'chiria nu intră în carantină');
select pg_temp.egal(pg_temp.r('receptie','%A-555%'), 'de_stabilit: factura nu a sosit', 'aviz fără factură');
select pg_temp.egal(pg_temp.r('rebut','Rebut: Rebut bun%'), 'de_stabilit: produsul nu are rețetă cu versiune', 'o estimare de cost nu ține loc de rețetă');
insert into horeca.retete(organization_id,import_id,linie_nr,locatie_id,sursa,produs_cod,produs_denumire,ingredient_cod,ingredient_denumire,cantitate_neta,um,valabil_de_la) select :o,1,row_number() over (),'MAG-A','gesto',c,c,'X','X',1,'kg',pg_temp.z(d) from (values ('P1',-9),('P2',-9),('P9',5)) x(c,d);
select horeca.verif_ruleaza(:o,null,array['rebut']); select pg_temp.egal(pg_temp.r('rebut','Rebut: Rebut bun%'), 'trece', 'rebut complet, cu rețetă cu versiune'); select pg_temp.egal(pg_temp.r('rebut','Rebut: Rebut mut%'), 'corectie: lipsește motivul', 'rebut fără motiv');
select pg_temp.egal(pg_temp.r('rebut','Rebut: Rebut cost%'), 'de_stabilit: costul din rețetă este incomplet', 'rebut cu cost incomplet'); select pg_temp.egal(pg_temp.r('rebut','Rebut: Rebut nou%'), 'de_stabilit: produsul nu are rețetă cu versiune', 'rețeta începe abia mai târziu');
delete from horeca.retete where organization_id = :o; select horeca.verif_ruleaza(:o,null,array['rebut']);
select pg_temp.egal(pg_temp.r('productie','Produs cu cod%'), 'de_stabilit: rețeta nu are încă versiune cu dată', 'producție fără rețete încărcate');
select pg_temp.egal(pg_temp.r('productie','Produs dublu%'), 'corectie: produsul are mai multe coduri în nomenclator; rețeta nu are încă versiune cu dată', 'cod dublu'); select pg_temp.egal(pg_temp.r('productie','Produs necunoscut%'), 'corectie: produsul nu are cod în nomenclator', 'fără cod');
select pg_temp.egal(pg_temp.r('inventar','I1'), 'trece', 'inventar egal'); select pg_temp.egal(pg_temp.r('inventar','I2'), 'corectie: numărat 4, stoc teoretic 5 buc', 'inventar diferit'); select pg_temp.egal(pg_temp.r('inventar','I6'), 'de_stabilit: lipsește stocul teoretic', 'fără stoc teoretic');
select pg_temp.egal(pg_temp.r('cost','Contul 612%'), 'trece', 'cont cu centru'); select pg_temp.egal(pg_temp.r('cost','Contul 699%'), 'de_stabilit: contul nu are centru de cost', 'cont fără centru'); select pg_temp.egal(pg_temp.r('cost','%707%'), null, 'veniturile nu sunt cost');
select pg_temp.egal(pg_temp.r('salarii','%muncă 1'), 'trece', 'salarii bune'); select pg_temp.egal(pg_temp.r('salarii','%muncă 9'), 'corectie: lipsește suma; locul de muncă nu are centru de cost', 'salarii fără sumă');
select pg_temp.egal(pg_temp.r('plata_casa','%'), 'trece | corectie: lipsește poza bonului', 'plata din casă');
select pg_temp.egal(pg_temp.r('factura','%F-222%'), 'de_stabilit: nu se știe dacă a fost plătită: extrasul nu ajunge până la scadență', 'fără extras nu se spune „neplătită”');
select pg_temp.egal(pg_temp.r('factura','%F-444%'), 'de_stabilit: lipsește scadența; nu este legată de o recepție', 'factură fără scadență');

\echo --- 2. Extrasul
select pg_temp.refuz($$select horeca.banca_pune('10000000-0000-0000-0000-000000000001',1,null,0,1,'[{"zi":"2026-12-01","suma":5,"referinta":"a"}]')$$, 'extras care nu se închide', 'nu se închide');
select horeca.banca_pune(:o,1,null,1000,1000-100.50-9+777.70,jsonb_build_array(jsonb_build_object('zi',pg_temp.z(-1),'suma',-100.50,'referinta','R1','detalii','plata F-111'),jsonb_build_object('zi',pg_temp.z(0),'suma',-9,'referinta','R2','detalii','comision'),jsonb_build_object('zi',pg_temp.z(-1),'suma',777.70,'referinta','R3')));
select pg_temp.ruleaza();
select pg_temp.egal(pg_temp.r('banca','Plata R1'), 'trece', 'plata și-a găsit factura'); select pg_temp.egal(pg_temp.r('banca','Plata R2'), 'de_stabilit: plata nu are factura pereche', 'comisionul nu e greșeală'); select pg_temp.egal(pg_temp.r('banca','Încasarea R3'), 'trece', 'încasarea = cardul zilei');
select pg_temp.egal(pg_temp.r('factura','%F-111%'), 'trece', 'factura plătită'); select pg_temp.egal(pg_temp.r('factura','%F-222%'), 'corectie: scadența a trecut și plata nu apare în extras', 'factura restantă');

\echo --- 3. Bonurile: unul pe loc, flux și zi, cel mult 3 rânduri
select pg_temp.egal((select jsonb_array_length(randuri) || '+' || inca from horeca.bonuri_corectie where raport = 'inventar'), '3+1', 'inventar: 4 diferențe');
select pg_temp.egal((select count(*)::text from horeca.bonuri_corectie where raport = 'vanzare'), '0', 'ziua Gesto oprită nu face bon');
select pg_temp.egal((select locatie_id from horeca.bonuri_corectie where raport = 'salarii'), 'FIRMA', 'fără loc merge la firmă');
create temp table inainte as select id, creat_la, randuri from horeca.bonuri_corectie; select pg_temp.ruleaza();
select pg_temp.egal((select count(*)::text from horeca.bonuri_corectie b full join inainte i using (id) where b.id is null or i.id is null or b.randuri <> i.randuri), '0', 'a doua rulare nu schimbă nimic');

\echo --- 4. Cine intră
select pg_temp.egal((select public.verif_am()), null, 'fără cont'); insert into horeca.parametri(organization_id,cod,valoare,valabil_de_la,descriere) values (:o,'validare_pornita',1,'2026-01-01','x'),(:o,'termen_ore.bon_corectie',48,'2026-01-01','x');
grant select on inainte to authenticated;
do $$ declare k text; begin foreach k in array array['adm','ae','rl','sp','gd','v'] loop perform pg_temp.eu(k); if public.verif_am() is not null then raise exception '% intră', k; end if; perform pg_temp.refuz('select public.verif_ecran()', k, 'numai contabilitatea'), pg_temp.refuz('select public.verif_bon_gata(1)', k, 'numai contabilitatea'), pg_temp.refuz('select * from horeca.verif_inregistrari', k), pg_temp.refuz('select horeca.verif_ruleaza(null)', k), pg_temp.refuz('select * from horeca.banca_linii', k); end loop; end $$;
select pg_temp.eu('gm'); select pg_temp.egal(public.verif_am(), 'GM', 'conducerea vede'); select pg_temp.refuz('select public.verif_bon_gata(1)', 'GM nu închide bonuri', 'contabilitatea');
select pg_temp.eu('ec'); select pg_temp.egal(public.verif_ecran()->>'drept', 'EC', 'contabilitatea');
select pg_temp.egal((select bool_and((b->>'termen')::timestamptz = (b->>'deschis_la')::timestamptz + interval '48 hours')::text from jsonb_array_elements(public.verif_ecran()->'bonuri') b), 'true', 'termenul din parametrul urmăririi');
select pg_temp.egal((select string_agg(distinct s->>'stare', ',') from jsonb_array_elements(public.verif_ecran()->'surse') s), 'merge', 'surse');

\echo --- 5. „Am corectat la sursă” și „Diferența rămâne”
create function pg_temp.bon(f text) returns bigint language sql stable security definer as $$ select id from horeca.bonuri_corectie where raport = f and rezolvat_la is null order by id limit 1 $$;
create function pg_temp.rand(f text) returns jsonb language sql stable security definer as $$ select randuri from horeca.bonuri_corectie where id = pg_temp.bon(f) $$;
select pg_temp.egal(public.verif_bon_gata(pg_temp.bon('rebut'),'am vorbit')->>'inchis', 'false', 'sursa arată la fel: bonul rămâne deschis');
reset role; select pg_temp.egal((select semnalat_nota from horeca.bonuri_corectie where id = pg_temp.bon('rebut')), 'am vorbit', 'semnalarea are urmă'); update public.rebut_linii set motiv = 'ars' where nume = 'Rebut mut';
select pg_temp.eu('ec'); select pg_temp.egal(public.verif_bon_gata(pg_temp.bon('rebut'))->>'inchis', 'true', 'sursa corectată: bonul se închide');
select pg_temp.refuz($$select public.verif_bon_accepta(pg_temp.bon('inventar'),'da',pg_temp.rand('inventar'))$$, 'fără motiv', 'de ce'); select pg_temp.refuz($$select public.verif_bon_accepta(pg_temp.bon('inventar'),'pierdere reală','["altceva"]')$$, 'alt bon decât cel văzut', 's-a schimbat'); select pg_temp.refuz($$select public.verif_bon_accepta(pg_temp.bon('plata_casa'),'nu am poză',pg_temp.rand('plata_casa'))$$, 'plata fără poză nu se acceptă', 'poza');
select pg_temp.egal(public.verif_bon_accepta(pg_temp.bon('inventar'),'pierdere reală',pg_temp.rand('inventar'))->>'inchis', 'false', 'rândul nevăzut nu s-a acceptat'); select pg_temp.egal(jsonb_array_length(pg_temp.rand('inventar'))::text, '1', 'rămâne al patrulea');
select pg_temp.egal(public.verif_bon_accepta(pg_temp.bon('inventar'),'pierdere reală',pg_temp.rand('inventar'))->>'inchis', 'true', 'toate acceptate'); select pg_temp.ruleaza(); select pg_temp.egal(pg_temp.r('inventar','I2'), 'acceptat: numărat 4, stoc teoretic 5 buc', 'acceptarea ține la rulare');
reset role; update horeca.stocuri set cantitate = 3 where cod_sursa = 'I2' and tip_stoc = 'faptic'; select pg_temp.ruleaza(); select pg_temp.egal(pg_temp.r('inventar','I2'), 'corectie: numărat 3, stoc teoretic 5 buc', 'sursa schimbată se verifică din nou');
delete from horeca.stocuri where cod_sursa = 'I2'; select pg_temp.ruleaza(); select pg_temp.egal(pg_temp.r('inventar','I2'), 'retras', 'dispărut din sursă'); select pg_temp.egal(pg_temp.bon('inventar')::text, null, 'bonul se închide');
select pg_temp.refuz('delete from horeca.verif_jurnal', 'jurnalul nu se șterge', 'nu se șterge');

\echo --- 6. Scadențele pentru urmărire
select pg_temp.egal((select string_agg(titlu, '; ' order by titlu) from horeca.validare_deschise(:o)), 'Factura F-222, Moara Proba, scadentă pe ' || to_char(pg_temp.z(-1),'DD.MM'), 'cea plătită prin bancă nu apare, cea de peste 20 de zile nici');
select pg_temp.eu('ec'); select pg_temp.refuz(format('select public.verif_factura_platita(%L,%L)','20000000-0000-0000-0000-000000000002',pg_temp.z(1)), 'plată în viitor', 'Data plății'); select public.verif_factura_platita('20000000-0000-0000-0000-000000000002',pg_temp.z(-1));
reset role; select pg_temp.egal((select count(*)::text from horeca.validare_deschise(:o)), '0', 'dispare la plată'); select pg_temp.egal(pg_temp.r('factura','%F-222%'), 'trece', 'factura trece');

\echo --- 6b. Ce citește planificatorul laboratorului
create function pg_temp.s(l text, c text) returns text language sql as $$ select concat_ws(': ', stare, motiv, cantitate::float8) from horeca.validare_stoc((select organization_id from horeca.verif_rulari limit 1), l, array[c]) $$;
select pg_temp.egal(pg_temp.s('MAG-B','I1'), 'bun: 5', 'stoc numărat, fără bon'); select pg_temp.egal(pg_temp.s('MAG-B','I6'), 'de_stabilit: ultimul inventar nu este complet', 'fără stoc teoretic'); select pg_temp.egal(pg_temp.s('MAG-B','NU'), 'de_stabilit: stocul nu a ajuns din Gesto', 'lipsa nu e zero'); select pg_temp.egal(pg_temp.s('ALTUL','I1'), 'de_stabilit: locul nu este cunoscut', 'loc necunoscut');
update horeca.stocuri set cantitate = 9 where cod_sursa = 'I1' and tip_stoc = 'scriptic'; select pg_temp.ruleaza(); select pg_temp.egal(pg_temp.s('MAG-B','I1'), 'bon_deschis: bon de corecție deschis: Inventar', 'bon deschis: stocul nu se folosește'); update horeca.stocuri set cantitate = 5 where cod_sursa = 'I1'; select pg_temp.ruleaza();
insert into horeca.miscari_stoc(organization_id,import_id,linie_nr,locatie_id,sursa,data,locatie_pereche_id,tip_miscare,cod_sursa,denumire_sursa,cantitate,um,document_nr) values (:o,1,900,'MAG-A','gesto',pg_temp.z(-2),'MAG-B','transfer_iesire','I1','I1',2,'buc','900'); select pg_temp.ruleaza(); select pg_temp.egal(pg_temp.s('MAG-B','I1'), 'bon_deschis: bon de corecție deschis: Transferuri', 'transfer deschis, la primitor'); delete from horeca.miscari_stoc where linie_nr = 900; select pg_temp.ruleaza(); select pg_temp.egal(pg_temp.s('MAG-B','I1'), 'bun: 5', 'bonul s-a închis');
set local session_replication_role = replica; insert into public.cmd_comenzi(id,fel,space_id,zi) overriding system value values (990001,'magazin','porumbescu',pg_temp.z(1)),(990002,'magazin','porumbescu',pg_temp.z(1)); insert into public.livrari(id,zi,fel,comanda_id,titlu) overriding system value values (990001,pg_temp.z(-2),'comanda',990001,'x'); update public.fabrica_predari set livrare_id = 990001 where bon_numar = '105'; set local session_replication_role = origin; select pg_temp.ruleaza();
select pg_temp.egal((select string_agg(stare, ',' order by comanda_id) from horeca.validare_comenzi(:o, array[990001,990002]::bigint[])), 'bon_deschis,liber', 'comanda cu bon deschis');
update horeca.parametri set valoare = 0 where organization_id = :o and cod = 'validare_pornita'; select pg_temp.egal(pg_temp.s('MAG-B','I1'), 'de_stabilit: validarea nu este pornită', 'oprită: nu se știe'); select pg_temp.egal((select min(stare) from horeca.validare_comenzi(:o, array[990002]::bigint[])), 'de_stabilit', 'oprită: comanda la fel'); update horeca.parametri set valoare = 1 where organization_id = :o and cod = 'validare_pornita';

\echo --- 7. Poarta spre P&L
-- pnl_poarta (0059) cere și ea toate unitățile reconciliate; aici se probează numai poarta validării, așa că cealaltă se oprește în tranzacția probei.
alter table horeca.pnl_snapshots disable trigger pnl_poarta;
insert into horeca.pnl_snapshots(id,organization_id,perioada_start,perioada_end,nivel,location_id,sursa_export,hash_date_intrare) values ('40000000-0000-0000-0000-000000000001',:o,pg_temp.z(-40),pg_temp.z(0),'magazin','MAG-A','x',repeat('a',64)); select 'OK · schița rămâne posibilă';
create function pg_temp.pl() returns void language sql as $$ update horeca.pnl_snapshots set status = 'verificat', reconciliat = true where id = '40000000-0000-0000-0000-000000000001' $$;
select pg_temp.egal(horeca.verif_poarta(:o,pg_temp.z(-40),pg_temp.z(0))->>'stare', 'oprit', 'cu bonuri deschise'); select pg_temp.refuz('select pg_temp.pl()', 'P&L verificat peste bonuri', 'nu au trecut toate');
select pg_temp.egal(horeca.verif_poarta(:o,'2026-01-01','2026-01-31')->>'stare', 'de_stabilit', 'o lună fără date nu este curată');
set local session_replication_role = replica; update horeca.verif_inregistrari set rezultat = 'trece', motive = '{}' where rezultat <> 'retras'; update horeca.bonuri_corectie set rezolvat_la = now(); set local session_replication_role = origin;
select pg_temp.egal(horeca.verif_poarta(:o,pg_temp.z(-40),pg_temp.z(0))->>'stare', 'trece', 'totul curat'); select pg_temp.pl(); select 'OK · P&L-ul se poate verifica';
\echo --- 8. O regulă căzută închide poarta, nu o deschide
create or replace function horeca.verif_rebut(p_org uuid, p_de date) returns setof horeca.verif_rand language plpgsql as $$ begin raise exception 'căzut'; end $$; select pg_temp.ruleaza();
select pg_temp.egal((select x->>'stare' from jsonb_array_elements(horeca.verif_poarta(:o,pg_temp.z(-40),pg_temp.z(0))->'fluxuri') x where x->>'cod'='rebut'), 'de_stabilit', 'regula căzută');
rollback;
\echo TOATE PROBELE AU TRECUT
