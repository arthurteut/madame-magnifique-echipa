-- Probe pentru 0106, cu date inventate. Se rulează ca postgres pe baza locală; totul se anulează la sfârșit.
\set ON_ERROR_STOP 1
\pset format unaligned
\pset tuples_only on
begin;
create or replace function pg_temp.eu(k text) returns text language plpgsql as $$ begin perform set_config('role','authenticated',true); perform set_config('request.jwt.claims', json_build_object('sub','00000000-0000-0000-0000-0000000000'||k,'role','authenticated')::text, true); perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-0000000000'||k,true); return '--- ' || k; end $$;
create or replace function pg_temp.trebuie_refuz(q text, ce text) returns text language plpgsql as $$ declare e text; begin begin execute q; exception when others then e := sqlerrm; end; if e is null then raise exception 'NU A FOST REFUZAT: %', ce; end if; return 'ok refuz · ' || ce || ' → ' || e; end $$;
create or replace function pg_temp.egal(a text, b text, ce text) returns text language plpgsql as $$ begin if a is distinct from b then raise exception 'GREȘIT %: așteptat %, primit %', ce, b, a; end if; return 'ok · ' || ce || ' = ' || coalesce(a,'null'); end $$;
create or replace function pg_temp.v(k text) returns text language sql as $$ select current_setting('t.'||k) $$;
create or replace function pg_temp.z(n int default 0) returns date language sql as $$ select pg_temp.v('zi')::date + n $$;
-- f2 GM, f3 AE + CB2B, e1 responsabil, a1 șef la patiserie, a2 brutar; în partea a doua a2 devine șef la brutărie
select set_config('t.zi',(now() at time zone 'Europe/Bucharest')::date::text,true);
create or replace function pg_temp.ec(s text default 'patiserie') returns jsonb language sql as $$ select public.cq_ecran(s) $$;
create or replace function pg_temp.pct(c text, s text default 'patiserie') returns bigint language sql security definer as $$ select id from public.cq_puncte where cod=c and sectie=s $$;
create or replace function pg_temp.ab(s text default 'patiserie') returns text language sql as $$ select coalesce(string_agg(x->>'text',' | ' order by n),'-') from jsonb_array_elements(pg_temp.ec(s)->'abateri') with ordinality q(x,n) $$;
create or replace function pg_temp.note(u text) returns text language sql security definer as $$ select count(*)::text from public.notifications where url like '#/calitate%' and user_id=('00000000-0000-0000-0000-0000000000'||u)::uuid $$;
set local session_replication_role = replica;
insert into public.profile_roles(user_id,role_code) values ('00000000-0000-0000-0000-0000000000f3','CB2B'),('00000000-0000-0000-0000-0000000000a1','SP') on conflict do nothing;
insert into horeca.organizations(id,slug,nume,activa) values ('10000000-0000-0000-0000-000000000001','madame-magnifique','Proba',true) on conflict do nothing;
insert into horeca.locatii(organization_id,id,nume,tip,portal_space_id) values ('10000000-0000-0000-0000-000000000001','LAB','Lab','laborator','peciu-nou'),('10000000-0000-0000-0000-000000000001','PORUMBESCU','Porumbescu','magazin','porumbescu') on conflict do nothing;
select set_config('t.o',public.cmag_org()::text,true);
insert into horeca.parametri(organization_id,cod,valoare,valabil_de_la) select pg_temp.v('o')::uuid,'termen_ore.lab_abatere',24,'2027-01-01' where not exists (select 1 from horeca.parametri where cod='termen_ore.lab_abatere');
insert into public.cmd_produse(nume,unitate,sectie) values ('Alfa','buc','patiserie'),('Omega','buc','brutarie'),('Beta cu maia','buc','brutarie');
insert into public.cq_puncte(organization_id,sectie,cod,pozitie,titlu,fel,critic,poza) select pg_temp.v('o')::uuid,* from (values ('patiserie','igiena',1,'Igiena','bifa',false,'nu'),('patiserie','frigidere',2,'Frigidere','aparate',true,'nu'),('patiserie','miez',3,'Miez','miez',true,'nu'),('patiserie','cuptor',4,'Tava','poza',false,'da'),
  ('brutarie','maia_hranita',1,'Maia hrănită azi','ora',true,'nu'),('brutarie','maia_temp',2,'Maia la utilizare','grade',true,'nu')) v;
update public.croissant_fise set activa=false;
insert into public.croissant_fise(id,nume,data,activa) values ('proba','Proba','{"repere":{"tempAmbient":{"max":22},"detrempeTempFinala":{"max":26},"detrempeFermentareTimpFrig":{"min":12,"max":14},"dospireDurata":{"min":150,"max":180},"scosZi":{"semi":"proba-semi"}},"marimi":[]}',true);
insert into public.prod_semi(cod,nume,sectie,termen_zile) values ('proba-semi','Proba','patiserie',3);
alter table storage.objects add column if not exists created_at timestamptz not null default now();
insert into storage.objects(bucket_id,name,owner) values ('standarde','pasi/peciu-nou/a.jpg','00000000-0000-0000-0000-0000000000a1');
set local session_replication_role = origin;

\echo --- A. Cine
select pg_temp.eu('e1'); select pg_temp.trebuie_refuz('select public.cq_ecran()','responsabilul de magazin'); select pg_temp.eu('f3'); select pg_temp.trebuie_refuz('select public.cq_ecran()','B2B');
select pg_temp.eu('a2'); select pg_temp.trebuie_refuz('select public.cq_ecran(''patiserie'')','altă secție'); select pg_temp.egal(pg_temp.ec('brutarie')->>'drept','echipa','brutarul scrie'); select pg_temp.trebuie_refuz('select public.cq_aparat(''brutarie'',''Frigider'')','brutarul nu pune aparate');
select pg_temp.eu('f2'); select pg_temp.egal(pg_temp.ec()->>'drept','vede','conducerea vede'); select pg_temp.trebuie_refuz(format('select public.cq_gata(%s,gen_random_uuid())',pg_temp.pct('igiena')),'conducerea nu bifează'); select pg_temp.trebuie_refuz('select * from public.cq_abateri','tabela direct');
select pg_temp.eu('a1'); select pg_temp.egal(pg_temp.ec()->>'drept','sef','șeful'); select pg_temp.egal((pg_temp.ec()::text ~* 'pret|cost|valoare_lei')::text,'false','fără bani');

\echo --- B. Checklistul
select pg_temp.egal(pg_temp.ec()->'stare'->>'stare','in_lucru','ziua nu e verde la început');
select public.cq_gata(pg_temp.pct('igiena'),'11111111-1111-4111-8111-111111111111'); select public.cq_gata(pg_temp.pct('igiena'),'11111111-1111-4111-8111-111111111111'); select pg_temp.egal((pg_temp.ec()->'puncte'->0->'scrise')::jsonb->>1,null,'a doua apăsare nu dublează');
select pg_temp.trebuie_refuz(format('select public.cq_gata(%s,gen_random_uuid())',pg_temp.pct('cuptor')),'fără poză'); select public.cq_gata(pg_temp.pct('cuptor'),gen_random_uuid(),p_poza=>'pasi/peciu-nou/a.jpg');
select public.cq_gata(pg_temp.pct('miez'),gen_random_uuid(),p_valoare=>90,p_produs=>(select id from public.cmd_produse where nume='Alfa'));
select pg_temp.egal(pg_temp.ec()->'stare'->>'lipsa','1','fără listă, frigiderele lipsesc'); select set_config('t.ap',public.cq_aparat('patiserie','Frigider proba')::text,true);
select public.cq_gata(pg_temp.pct('frigidere'),'22222222-2222-4222-8222-222222222222',p_valoare=>9,p_aparat=>pg_temp.v('ap')::bigint);
select pg_temp.egal(pg_temp.ec()->'stare'->>'stare','de_stabilit','temperatură fără limită: nici verde, nici abatere'); select pg_temp.egal(pg_temp.ab(),'-','fără limită nu e abatere');
select public.cq_limita_pune('patiserie','aparat:'||pg_temp.v('ap'),0,4); select public.cq_limita_pune('patiserie','punct:'||pg_temp.pct('miez'),85,null);
select public.cq_anuleaza((pg_temp.ec()->'puncte'->1->'scrise'->0->>'id')::bigint); select public.cq_gata(pg_temp.pct('frigidere'),gen_random_uuid(),p_valoare=>9,p_aparat=>pg_temp.v('ap')::bigint);
select pg_temp.egal(pg_temp.ab(),'Frigider proba: 9 °C, cel mult 4 °C','peste limită');
select pg_temp.trebuie_refuz(format('select public.cq_rezolva(%s,'''')',pg_temp.ec()->'abateri'->0->>'id'),'rezolvat fără măsură'); select public.cq_rezolva((pg_temp.ec()->'abateri'->0->>'id')::bigint,'am mutat marfa'); select pg_temp.egal(pg_temp.ec()->'stare'->>'stare','verde','totul scris și lămurit');

\echo --- C. Croissantul, la închidere
insert into public.croissant_batches(day,name,data) values (pg_temp.z(),'Lot','{"tempAmbient":"24","detrempeTempFinala":"25,5","detrempeFermentareTimpFrig":"13","dospireDurata":"160","congelat":true,"congelatZi":"2020-01-01","congelatOra":"10:00","fisa":"proba:S"}');
select pg_temp.egal(pg_temp.ab(),'-','neînchis: nu se controlează'); select pg_temp.egal(pg_temp.ec()->'stare'->>'stare','de_stabilit','batch fără rezultat');
update public.croissant_batches set score=8 where name='Lot'; select pg_temp.egal((select count(*)::text from jsonb_array_elements(pg_temp.ec()->'abateri')),'3','ambient, rebut nescris, congelator'); select pg_temp.egal((pg_temp.ab() like '%24 °C, cel mult 22 °C%')::text,'true','cuvintele');
update public.croissant_batches set data=data||'{"tempAmbient":"21","rebutFormare":"0","congelat":false}' where name='Lot'; select pg_temp.egal(pg_temp.ab(),'-','corectat în jurnal'); select pg_temp.egal(pg_temp.ec()->'stare'->>'stare','verde','verde după corectură');
update public.croissant_batches set data=data||'{"tempAmbient":"24"}' where name='Lot'; select pg_temp.egal(pg_temp.ab(),'Temperatura laboratorului: 24 °C, cel mult 22 °C','iese iar din limite');
savepoint pz; select public.cq_anuleaza((pg_temp.ec()->'puncte'->3->'scrise'->0->>'id')::bigint); update public.croissant_batches set data=data||'{"pozaCuptor":"batch/x.jpg"}' where name='Lot'; select pg_temp.egal(jsonb_array_length(pg_temp.ec()->'puncte'->3->'scrise')::text,'1','poza din jurnal ține și de checklist'); rollback to pz;
reset role; select pg_temp.trebuie_refuz('delete from public.cq_jurnal','istoricul');

\echo --- D. După 24 de ore, la conducere
select pg_temp.egal((select count(*)::text from horeca.urmarire_deschise(pg_temp.v('o')::uuid,now()) where fel='lab_abatere' and not depasit),'1','deschisă, în termen'); select pg_temp.egal((select count(*)::text from horeca.urmarire_deschise(pg_temp.v('o')::uuid,now()+interval '25 hours') where fel='lab_abatere' and depasit),'1','după 24h, depășită');

\echo --- E. Brutaria
set local session_replication_role = replica; insert into public.profile_roles(user_id,role_code) values ('00000000-0000-0000-0000-0000000000a2','SP') on conflict do nothing; insert into public.lab_proceduri(organization_id,sectie,nume,produse,limite) select pg_temp.v('o')::uuid,'brutarie','Proba pâine',array_agg(id),'{"aluat":{"min":22,"max":26},"dospire":{"min":60,"max":120}}' from public.cmd_produse where nume in ('Omega','Beta cu maia'); set local session_replication_role = origin;
select pg_temp.egal(horeca.cq_maia('brutarie','Beta cu maia'),'nu este scris când a fost hrănită maiaua','maia nescrisă'); select pg_temp.egal(horeca.cq_maia('brutarie','Omega'),null,'fără maia');
select pg_temp.eu('a2'); select public.cq_gata(pg_temp.pct('maia_hranita','brutarie'),gen_random_uuid(),p_ora=>'05:00'); select set_config('t.b',public.cq_batch_nou('brutarie',(select id from public.cmd_produse where nume='Beta cu maia'),'33333333-3333-4333-8333-333333333333')::text,true);
select pg_temp.egal(public.cq_batch(pg_temp.v('b')::bigint)->'data'->>'maia','da','maia din numele produsului'); select pg_temp.trebuie_refuz(format('select public.cq_batch_scrie(%s,''pret'',''1'')',pg_temp.v('b')),'alt câmp'); select pg_temp.trebuie_refuz(format('select public.cq_batch_scrie(%s,''tempAluat'',''cald'')',pg_temp.v('b')),'text la temperatură');
select public.cq_batch_scrie(pg_temp.v('b')::bigint,k,x) from (values ('tempAluat','28'),('dospireStart','23:30'),('dospireStop','01:00'),('rebutFormare','0'),('bucati','40')) q(k,x); select public.cq_batch_incheie(pg_temp.v('b')::bigint);
select pg_temp.egal(pg_temp.ab('brutarie'),'Temperatura aluatului: 28 °C, cel mult 26 °C','peste miezul nopții dospirea e de 90 min; doar aluatul iese'); reset role; select pg_temp.egal(horeca.cq_maia('brutarie','Beta cu maia'),null,'maia hrănită azi');
select pg_temp.egal(horeca.cq_inceput('brutarie',(select id from public.cmd_produse where nume='Beta cu maia'),public.fabrica_zi('brutarie'))::text,'true','șarja începută nu se mută');

\echo --- F. Mesaje și puncte critice
set local session_replication_role = replica; update public.profiles set role_code='SP' where user_id::text ~ '0a[12]$'; set local session_replication_role = origin; select set_config('request.jwt.claims','{}',true);
select horeca.cq_anunta('patiserie','t','x') from generate_series(1,6); select pg_temp.egal(pg_temp.note('a1'),'3','cel mult trei pe zi');
update public.cq_puncte set pana_la='00:01' where cod='maia_temp'; select pg_temp.egal((horeca.cq_memento(pg_temp.v('o')::uuid,(public.fabrica_zi('brutarie')+time '00:30') at time zone 'Europe/Bucharest')>0)::text,'true','mementoul la punctul critic'); select pg_temp.egal(horeca.cq_memento(pg_temp.v('o')::uuid,(public.fabrica_zi('brutarie')+time '00:40') at time zone 'Europe/Bucharest')::text,'0','o singură dată');

\echo --- G. Zilele confirmate
set local session_replication_role = replica; insert into public.agenda_sarcini(rol,titlu,ritm,zile,activ) values ('SP','Proba zile','zilnic',array[(extract(isodow from pg_temp.z())::int % 7)+1],true); insert into public.lab_proceduri(organization_id,sectie,nume,produse,sarcina_id) select pg_temp.v('o')::uuid,'patiserie','Formare proba',array[p.id],a.id from public.cmd_produse p, public.agenda_sarcini a where p.nume='Alfa' and a.titlu='Proba zile'; set local session_replication_role = origin;
select pg_temp.egal((horeca.cq_zi_rea('patiserie',(select id from public.cmd_produse where nume='Alfa'),pg_temp.z()) like 'Formare proba se face numai %')::text,'true','altă zi'); select pg_temp.egal(horeca.cq_zi_rea('patiserie',(select id from public.cmd_produse where nume='Alfa'),pg_temp.z(1)),null,'ziua bună');
rollback;
\echo TOATE PROBELE AU TRECUT
