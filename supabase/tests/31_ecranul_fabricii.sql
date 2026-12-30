-- Ecranul fabricii (0076), pe baza locală, cu oameni și cifre inventate. Rulează după 0071-0075. La sfârșit totul se dă înapoi.
\set ON_ERROR_STOP 1
\pset format unaligned
\pset tuples_only on
begin;
create function pg_temp.eu(k text) returns text language plpgsql as $$ declare u uuid; begin reset role; select user_id into strict u from public.profiles where username = k; perform set_config('request.jwt.claims', json_build_object('sub',u,'role','authenticated')::text, true), set_config('request.jwt.claim.sub',u::text,true), set_config('role','authenticated',true); return '— ' || k; end $$;
create function pg_temp.refuz(q text, ce text) returns text language plpgsql as $$ declare e text; begin begin execute q; exception when others then e := sqlerrm; end; if e is null then raise exception 'NU A FOST REFUZAT: %', ce; end if; return 'ok refuz · ' || ce || ' → ' || e; end $$;
create function pg_temp.egal(a text, b text, ce text) returns text language plpgsql as $$ begin if a is distinct from b then raise exception 'GREȘIT %: așteptat %, primit %', ce, b, a; end if; return 'ok · ' || ce || ' = ' || coalesce(a,'null'); end $$;
set local session_replication_role = replica;
insert into horeca.organizations(id,slug,nume,activa) values ('10000000-0000-0000-0000-000000000001','madame-magnifique','Proba',true);
insert into horeca.locatii(organization_id,id,nume,tip,portal_space_id) values ('10000000-0000-0000-0000-000000000001','PORUMBESCU','Porumbescu','magazin','porumbescu');
insert into horeca.organization_members(organization_id,user_id,rol) values ('10000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-0000000000f2','owner');
insert into auth.users(id,email) select ('00000000-0000-0000-0000-0000000001' || lpad(n::text,2,'0'))::uuid, n || '@x' from generate_series(1,8) n;
insert into public.profiles(user_id,username,full_name,role_code) select ('00000000-0000-0000-0000-0000000001' || lpad(n::text,2,'0'))::uuid, u, 'Om ' || upper(left(u,1)) || n, r from (values (1,'sef.brut','SP'),(2,'brut.unu','BRT'),(3,'brut.doi','PBR'),(4,'sef.pat','SP'),(5,'pat.unu','PPT'),(6,'pat.doi','PPT'),(7,'pat.trei','PPT'),(8,'sef.cof','SP')) v(n,u,r);
set local session_replication_role = origin;
create temp table o as select username, user_id, public.nume_om(user_id) om from public.profiles; grant select on o to authenticated;
insert into public.agenda_sarcini (rol, titlu, ritm, sectie, space_id, ora_de, ora_pana, zile, position)
select 'SP', titlu, 'zilnic', sectie, 'peciu-nou', de::time, pana::time, zile, poz from (values
  ('brutarie','Aluaturi','00:00',null,null::int[],1), ('brutarie','Cuptor','00:00',null,null,2), ('brutarie','Pâine cu maia','04:00',null,null,3), ('brutarie','Feliere','04:00',null,null,4), ('brutarie','Curățenie','04:00',null,null,5),
  ('patiserie','Babka','06:00','14:00',null,1), ('patiserie','Biscuiți','06:00','14:00',null,2), ('patiserie','Laminare','10:00','18:00',array[2,5],3), ('patiserie','Formare patiserie','10:00','18:00',array[2,5],4)) v(sectie, titlu, de, pana, zile, poz);
insert into public.cmd_sectii_oameni (user_id, sectie) select user_id, s from (values ('sef.brut','brutarie'), ('sef.pat','patiserie'), ('sef.cof','cofetarie')) v(u, s) join public.profiles on username = u on conflict do nothing;
insert into public.fabrica_tipar (organization_id, user_id, sectie, zile, starts, ends, fara_final, daca_lipseste, starts_atunci, ends_atunci)
select public.cmag_org(), p.user_id, v.sectie, v.zile, v.s::time, v.e::time, v.e is null, q.user_id, v.s2::time, v.e2::time from (values
  ('sef.brut','brutarie',array[1,2,3,4,5,6],'00:00','07:00',null,null,null), ('brut.unu','brutarie',array[1,2,3,4,5,6],'00:00','07:00',null,null,null), ('brut.doi','brutarie',array[1,2,3,4,5,6],'04:00',null,null,null,null),
  ('pat.doi','patiserie',array[1,2,3,4,5,6],'06:00','14:00',null,null,null), ('pat.trei','patiserie',array[1,2,3,4,5,6],'06:00','14:00',null,null,null),
  ('sef.pat','patiserie',array[2,5],'10:00','18:00',null,null,null), ('pat.unu','patiserie',array[1,2,3,4,5,6],'10:00','18:00','sef.pat','06:00','14:00')) v(u, sectie, zile, s, e, lipsa, s2, e2)
  join public.profiles p on p.username = v.u left join public.profiles q on q.username = v.lipsa;

-- azi poate fi orice zi: sarcinile cu zile fixe se probează cu date date, iar una se mută pe ziua de azi
select pg_temp.egal((select string_agg(username || '=' || array_to_string(public.cmd_sectiile_omului(user_id),'+'), ' ' order by username) from public.profiles where username in ('sef.brut','brut.unu','sef.pat','pat.unu')), 'brut.unu=brutarie pat.unu=patiserie sef.brut=brutarie sef.pat=patiserie','secțiile oamenilor');

\echo --- A. Ziua de productie
select pg_temp.egal(public.fabrica_zi('brutarie','2027-01-11 23:50+02')::text,'2027-01-12','brutărie, pontaj la 23:50');
select pg_temp.egal(public.fabrica_zi('brutarie','2027-01-12 06:30+02')::text,'2027-01-12','brutărie, 06:30'); select pg_temp.egal(public.fabrica_zi('brutarie','2027-01-12 16:00+02')::text,'2027-01-12','brutărie, tură lungă până la 16:00');
select pg_temp.egal(public.fabrica_zi('patiserie','2027-01-13 02:00+02')::text,'2027-01-12','patiserie, tură terminată la 02:00'); select pg_temp.egal(public.fabrica_zi('brutarie','2027-03-28 05:30+03')::text,'2027-03-28','ziua schimbării orei');

\echo --- B. Marti si vineri
select pg_temp.egal((select string_agg(to_char(d,'DD.MM') || ':' || (select x->>'sarcini_azi' from jsonb_array_elements(horeca.gm_fabrica(d::timestamp at time zone 'Europe/Bucharest' + interval '12 hours')) x where x->>'sectie'='Patiserie'), ' ' order by d) from generate_series('2027-01-11'::date,'2027-01-17','1 day') d),
  '11.01:2 12.01:4 13.01:2 14.01:2 15.01:4 16.01:2 17.01:2','laminarea și formarea apar numai marți și vineri');

\echo --- C. Done, pe telefonul propriu si pe tableta comuna
select set_config('t.al',(select id::text from public.agenda_sarcini where titlu='Aluaturi'),true), set_config('t.cu',(select id::text from public.agenda_sarcini where titlu='Cuptor'),true), set_config('t.ba',(select id::text from public.agenda_sarcini where titlu='Babka'),true), set_config('t.la',(select id::text from public.agenda_sarcini where titlu='Laminare'),true);
select pg_temp.eu('sef.brut'); select pg_temp.refuz(format('select public.fabrica_gata(%s)',current_setting('t.al')),'Done fără pontaj');
reset role; insert into public.clockings(user_id,space_id,clock_in) select user_id,'peciu-nou',now() - interval '2 hours' from o where username in ('sef.brut','brut.unu','pat.unu');
select pg_temp.eu('sef.brut');
select pg_temp.egal(public.fabrica_gata(current_setting('t.al')::bigint)->>'de',(select om from o where username='sef.brut'),'șefa brutăriei face aluaturile (de obicei brutarul)');
select pg_temp.egal(public.fabrica_gata(current_setting('t.cu')::bigint,(select user_id from o where username='brut.unu'))->>'de',(select om from o where username='brut.unu'),'de pe tabletă, contul șefa brutăriei, omul brutarul');
select pg_temp.eu('brut.unu'); select pg_temp.egal(public.fabrica_gata(current_setting('t.al')::bigint)->>'de',(select om from o where username='sef.brut'),'a doua apăsare nu schimbă omul');
select pg_temp.refuz(format('select public.fabrica_gata(%s,%L)',current_setting('t.al'),(select user_id from o where username='brut.doi')),'în numele cuiva care nu e în tură');
select pg_temp.refuz(format('select public.fabrica_gata(%s)',current_setting('t.ba')),'brutăria apasă la patiserie');
select pg_temp.refuz(format('select public.fabrica_anuleaza(%s)',current_setting('t.al')),'altcineva anulează munca lui șefa brutăriei');
select pg_temp.eu('sef.brut'); select public.fabrica_anuleaza(current_setting('t.al')::bigint); select public.fabrica_gata(current_setting('t.al')::bigint) is not null;
select pg_temp.refuz(format('select public.agenda_bifeaza(%s,''peciu-nou'',true)',current_setting('t.al')),'ocolire prin agenda veche');
reset role;
select pg_temp.egal((select string_agg(actiune, ',' order by id) from public.fabrica_istoric where ce='Aluaturi'),'gata,anulat,gata','istoricul păstrează tot'); select pg_temp.egal((select (om <> apasat_de)::text from public.fabrica_istoric where ce='Cuptor'),'true','istoricul ține și omul, și contul');
select pg_temp.refuz('delete from public.fabrica_istoric','ștergerea istoricului'); select pg_temp.refuz('update public.fabrica_istoric set om = apasat_de','schimbarea istoricului');
update public.agenda_sarcini set zile = array[extract(isodow from public.fabrica_zi('patiserie') + 1)::int] where titlu='Laminare';
select pg_temp.eu('pat.unu'); select pg_temp.refuz(format('select public.fabrica_gata(%s)',current_setting('t.la')),'sarcina altei zile');

select pg_temp.eu('proba.f2'); select set_config('t.od',public.sarcina_da(jsonb_build_object('titlu','Probă rețetă exemplu','termen',current_date + 2,'sectie','brutarie','space_id','peciu-nou'))::text,true);
select pg_temp.eu('brut.unu'); select pg_temp.egal(public.fabrica_ecran()->'date_o_data'->0->>'titlu','Probă rețetă exemplu','sarcina dată de GM apare la secție'); select public.sarcina_gata(current_setting('t.od')::bigint); select pg_temp.egal(jsonb_array_length(public.fabrica_ecran()->'date_o_data')::text,'0','și se închide cu Done');
\echo --- D. Semifabricate
select pg_temp.refuz('select public.fabrica_semi_nou(''Aluat exemplu'',''brutarie'',''aluat'',''kg'')','lista o schimbă numai șeful secției');
select pg_temp.eu('sef.brut'); select set_config('t.se',public.fabrica_semi_nou('Aluat exemplu','brutarie','aluat','kg'),true);
select pg_temp.egal(public.fabrica_ecran()->'semifabricate'->0->>'stare','gri','nenumărat și fără minim');
select public.fabrica_stoc(current_setting('t.se'),12), public.fabrica_stoc(current_setting('t.se'),7.5);
reset role; insert into public.prod_semi_prag values ('10000000-0000-0000-0000-000000000001',current_setting('t.se'),'brutarie',10,'kg',null);
select pg_temp.eu('sef.brut'); select pg_temp.egal(public.fabrica_ecran()->'semifabricate'->0->>'cantitate','7.5','ultima numărătoare'); select pg_temp.egal(public.fabrica_ecran()->'semifabricate'->0->>'stare','rosu','sub minim');
select pg_temp.refuz(format('select public.fabrica_stoc(%L,-1)',current_setting('t.se')),'stoc negativ');

\echo --- E. Plan fata de realizat, fara dublare
reset role;
insert into public.cmag_zile(zi) values (public.fabrica_zi('brutarie')) on conflict do nothing;
insert into public.cmag_comenzi(zi,space_id) values (public.fabrica_zi('brutarie'),'porumbescu') on conflict do nothing;
insert into public.cmag_linii(zi,space_id,produs_nume,sectie,unitate,fix,propus,trimis) values (public.fabrica_zi('brutarie'),'porumbescu','Pâine tradițională','brutarie','buc',30,30,30);
with c as (insert into public.cmd_comenzi(fel,client_nume,zi,space_id) values ('magazin','',public.fabrica_zi('brutarie'),'porumbescu'),('client','Client Exemplu',public.fabrica_zi('brutarie'),null) returning id, fel)
insert into public.cmd_linii(comanda_id,produs_nume,sectie,cantitate) select id,'Pâine tradițională','brutarie',case fel when 'magazin' then 30 else 6 end from c;
select pg_temp.eu('brut.unu'); select pg_temp.egal(public.fabrica_ecran()->'productie'->0->>'plan','36','30 magazin + 6 client, copia magazinului nu se adună'); select pg_temp.egal(public.fabrica_ecran()->'productie'->0->>'stare','nescris','nimic scris');
select pg_temp.egal(public.fabrica_productie('brutarie','Pâine tradițională','buc',20)::text,'20','prima șarjă'); select pg_temp.egal(public.fabrica_productie('brutarie','Pâine tradițională','buc',10)::text,'30','a doua șarjă se adună'); select pg_temp.egal(public.fabrica_ecran()->'productie'->0->>'stare','sub_plan','30 din 36');
select public.fabrica_productie_inapoi('brutarie','Pâine tradițională'); select pg_temp.egal(public.fabrica_ecran()->'productie'->0->>'realizat','20','ultima șarjă scoasă'); select public.fabrica_productie('brutarie','Pâine tradițională','buc',10) > 0;
reset role; update public.cmd_linii set stare = 'confirmata', gata_la = now() where cantitate = 6;
select pg_temp.eu('brut.unu'); select pg_temp.egal(public.fabrica_ecran()->'productie'->0->>'realizat','36','linia clientului, gata în fluxul B2B, se adună o dată'); select pg_temp.egal(public.fabrica_ecran()->'productie'->0->>'stare','gata','planul zilei făcut');
reset role; select pg_temp.egal((select x->>'realizat' || '/' || (x->>'plan') || ' ' || (x->>'stare') from jsonb_array_elements(horeca.gm_productie(public.cmag_org())) x where x->>'nume'='Brutărie'),'36/36 verde','aceeași cifră la GM');

\echo --- F. Rebut si predare
select pg_temp.eu('brut.unu'); select public.fabrica_rebut('brutarie','Pâine tradițională','buc',2,'ars'); select pg_temp.refuz('select public.fabrica_rebut(''brutarie'',''Pâine tradițională'',''buc'',2,'''')','rebut fără motiv'); select pg_temp.egal(public.fabrica_ecran()->'rebut'->0->>'motiv','ars','rebutul apare');
select pg_temp.refuz('select public.fabrica_preda(''brutarie'',''Porumbescu'','''')','predare fără bon'); select set_config('t.pr',public.fabrica_preda('brutarie','Porumbescu','1202000001')::text,true); select pg_temp.refuz('select public.fabrica_preda(''brutarie'',''Fructus'',''1202000001'')','același bon a doua oară');
select pg_temp.refuz(format('select public.fabrica_preia(%s)',current_setting('t.pr')),'brutarul confirmă în locul șoferului'); select pg_temp.eu('proba.a4'); select public.fabrica_preia(current_setting('t.pr')::bigint); reset role; select pg_temp.egal((select (preluat_de is not null)::text from public.fabrica_predari),'true','șoferul a confirmat');


\echo --- J. Apasari retrimise si date inapoi
select pg_temp.eu('brut.unu');
select pg_temp.egal(public.fabrica_productie('brutarie','Pâine tradițională','buc',5,null,'20000000-0000-4000-8000-000000000001')::text, public.fabrica_productie('brutarie','Pâine tradițională','buc',5,null,'20000000-0000-4000-8000-000000000001')::text,'aceeași apăsare, retrimisă, nu se adună');
select public.fabrica_rebut('brutarie','Pâine tradițională','buc',3,'rupt',null,'20000000-0000-4000-8000-000000000002'), public.fabrica_rebut('brutarie','Pâine tradițională','buc',3,'rupt',null,'20000000-0000-4000-8000-000000000002');
select pg_temp.egal((select count(*)::text from jsonb_array_elements(public.fabrica_ecran()->'rebut') x where x->>'motiv'='rupt'),'1','rebutul retrimis rămâne unul'); select public.fabrica_rebut_inapoi('20000000-0000-4000-8000-000000000002'); select pg_temp.egal((select count(*)::text from jsonb_array_elements(public.fabrica_ecran()->'rebut') x where x->>'motiv'='rupt'),'0','și se poate scoate');
select set_config('t.p2',public.fabrica_preda('brutarie','Porumbescu','1202000002')::text,true); select pg_temp.egal(public.fabrica_preda('brutarie','Porumbescu','1202000002')::text,current_setting('t.p2'),'predarea retrimisă întoarce același bon');
select pg_temp.refuz('select public.fabrica_preda(''brutarie'',''Fructus'',''1202000002'')','același bon, alt loc');
select pg_temp.eu('pat.unu'); select pg_temp.refuz(format('select public.fabrica_predare_inapoi(%s)',current_setting('t.p2')),'altă secție retrage bonul');
select pg_temp.eu('brut.unu'); select public.fabrica_predare_inapoi(current_setting('t.p2')::bigint); select pg_temp.refuz(format('select public.fabrica_predare_inapoi(%s)',current_setting('t.pr')),'retragerea după ce a plecat');
reset role; select pg_temp.egal((select count(*)::text from public.fabrica_predari where bon_numar='1202000002'),'0','bonul retras nu mai există'); select pg_temp.egal((select (count(*) > 0)::text from public.notifications where title like 'Bon retras%'),'true','șoferii află');
select pg_temp.egal((select string_agg(distinct split_part(text,':',1),', ' order by split_part(text,':',1)) from public.activitate where fel='fabrica'),'a dat înapoi, a numărat, a predat, a scos, rebut','jurnalul șefilor');

\echo --- G. patiserul si șefa patiseriei, din orar
select pg_temp.egal((select string_agg(to_char(zi,'DD.MM') || ' ' || to_char(starts,'HH24:MI') || ' ' || stare, ', ' order by zi) from horeca.fabrica_program('patiserie','2027-01-11','2027-01-13') where user_id=(select user_id from o where username='pat.unu')),'11.01 06:00 orar_nefacut, 12.01 10:00 orar_nefacut, 13.01 06:00 orar_nefacut','fără orar: după zilele șefei');
insert into public.shifts(user_id,space_id,day,starts,ends) select user_id,'peciu-nou','2027-01-12','10:00','18:00' from o where username='pat.unu';
select pg_temp.egal((select to_char(starts,'HH24:MI') || ' ' || stare || ' ' || (motiv <> '')::text from horeca.fabrica_program('patiserie','2027-01-12','2027-01-12') where user_id=(select user_id from o where username='pat.unu')),'06:00 alta_ora true','marți fără șefa patiseriei în orar: patiserul se propune la 06:00');
insert into public.shifts(user_id,space_id,day,starts,ends) select user_id,'peciu-nou','2027-01-12','10:00','18:00' from o where username='sef.pat';
select pg_temp.egal((select to_char(starts,'HH24:MI') || ' ' || stare from horeca.fabrica_program('patiserie','2027-01-12','2027-01-12') where user_id=(select user_id from o where username='pat.unu')),'10:00 ok','marți cu șefa patiseriei: patiserul rămâne la 10:00');
select pg_temp.egal((select stare || ' ' || fara_final from horeca.fabrica_program('brutarie','2027-01-12','2027-01-12') where user_id=(select user_id from o where username='brut.doi')),'orar_nefacut true','brutarul fără final: pleacă când termină');

\echo --- H. Ore
insert into public.clockings(user_id,space_id,clock_in,clock_out) select user_id,'peciu-nou',a::timestamptz,b::timestamptz from o, (values ('pat.doi','2027-01-12 06:00+02','2027-01-12 14:00+02'),('pat.trei','2027-01-12 06:00+02','2027-01-12 17:00+02'),('sef.pat','2027-01-12 10:00+02','2027-01-13 02:00+02'),('brut.doi','2027-01-11 23:50+02','2027-01-12 05:50+02'),('brut.doi','2027-01-12 07:00+02','2027-01-12 14:00+02'),('sef.pat','2027-01-13 10:00+02','2027-01-13 12:00+02')) v(u,a,b) where username=u;
select pg_temp.egal((select string_agg(distinct stare,',') from horeca.fabrica_ore('2027-01-13 12:00+02')),'gri','fără prag nu se dă verde');
insert into horeca.parametri(organization_id,cod,valoare) values ('10000000-0000-0000-0000-000000000001','ore_tura_atentie',10),('10000000-0000-0000-0000-000000000001','ore_tura_maxim',12);
select pg_temp.egal((select string_agg(u.username || ' ' || ore || ' ' || stare, ', ' order by ore) from horeca.fabrica_ore('2027-01-13 12:00+02') f join o u using(user_id) where zi='2027-01-12'),'pat.doi 8.0 verde, pat.trei 11.0 galben, brut.doi 13.0 rosu, sef.pat 16.0 rosu','orele pe ziua de producție, inclusiv două pontaje');
select pg_temp.egal((select odihna_ore::text from horeca.fabrica_ore('2027-01-13 12:00+02') where user_id=(select user_id from o where username='sef.pat') and zi='2027-01-13'),'8.0','odihna dintre ture');
select pg_temp.egal(horeca.fabrica_semnale('2027-01-13 12:00+02')::text,'3','semnale pentru digest'); select pg_temp.egal((select string_agg(distinct nivel,',') from horeca.semnale where motiv='ore_tura'),'warning','numai avertisment');

\echo --- I. Drepturi
select pg_temp.eu('proba.f2'); select pg_temp.egal(public.fabrica_ecran('patiserie')->>'pot_apasa','false','GM vede, nu apasă'); select pg_temp.egal((public.gm_azi() ? 'productie')::text,'true','ecranul GM merge mai departe');
select pg_temp.eu('proba.e2'); select pg_temp.refuz('select public.fabrica_ecran()','vânzarea'); select pg_temp.eu('proba.a4'); select pg_temp.refuz('select public.fabrica_ecran()','logistica');
select pg_temp.eu('brut.unu'); select pg_temp.egal((public.fabrica_ecran()->>'sectie') || ' ' || (public.fabrica_ecran()->>'pot_apasa'),'brutarie true','brutarul deschide secția lui'); select pg_temp.egal(public.fabrica_ecran()->>'pot_lista','false','brutarul nu schimbă lista'); select pg_temp.refuz('select public.fabrica_ecran(''patiserie'')','brutarul la patiserie');
select pg_temp.egal((select string_agg(space_id, ',') from public.role_space_access where role_code = 'BRT'),'peciu-nou','brutarul vede numai laboratorul lui'); select pg_temp.egal((select count(*)::text from horeca.parametri),'0','brutarul, parametrii P&L');
select pg_temp.eu('sef.brut'); select pg_temp.egal((select string_agg(x->>'cod', '+') from jsonb_array_elements(public.fabrica_ecran()->'sectii') x),'brutarie','șefa brutăriei vede numai brutăria');
select pg_temp.eu('sef.pat'); select pg_temp.egal((select string_agg(x->>'cod', '+') from jsonb_array_elements(public.fabrica_ecran()->'sectii') x),'patiserie','șefa patiseriei vede numai patiseria'); select pg_temp.refuz('select public.fabrica_ecran(''brutarie'')','patiseria la brutărie');
select pg_temp.eu('sef.brut'); select pg_temp.refuz('select public.fabrica_ecran(''patiserie'')','brutăria la patiserie'); select pg_temp.refuz('select * from public.fabrica_istoric','istoricul direct'); select pg_temp.refuz('select * from public.fabrica_predari','predările direct'); select pg_temp.refuz('insert into public.prod_realizat(organization_id,zi,sectie,produs_nume,cantitate) values (gen_random_uuid(),current_date,''brutarie'',''x'',1)','scriere directă');
select pg_temp.refuz('select public.gm_azi()','ecranul GM'); select pg_temp.refuz('select horeca.fabrica_ore()','orele colegilor'); select pg_temp.refuz('select horeca.gm_fabrica()','rezumatul GM');
select pg_temp.egal((select count(*)::text from horeca.parametri),'0','parametrii P&L'); select pg_temp.egal((select count(*)::text from horeca.tarife_angajati),'0','tarifele'); select pg_temp.egal((public.fabrica_ecran()::text ~* 'pret|preț|avans|valoare|cost|marj|salar|tarif|Client Exemplu')::text,'false','ecranul nu conține bani sau clienți');
\echo --- Agenda veche nu mai vede sarcinile sectiilor
reset role;
select pg_temp.egal((select count(*)::text from pg_proc where pronamespace = 'public'::regnamespace and proname in ('agenda_zi','agenda_programeaza','agenda_programeaza_data','agenda_bifeaza','ziua_omului') and prosrc ~ 'sectie is null'),'5','cele 5 funcții ale agendei filtrează secția');
select pg_temp.eu('proba.f2');
select pg_temp.egal((select count(*)::text from jsonb_array_elements(public.agenda_zi('peciu-nou')->'sarcini') x where x->>'titlu' in ('Cuptor','Babka','Laminare')),'0','agenda veche la Peciu, fără sarcinile secțiilor');
set local role anon; select pg_temp.refuz('select public.fabrica_ecran()','fără cont');
rollback;
\echo TOATE PROBELE AU TRECUT
