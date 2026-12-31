-- Închiderea zilei (0090): sumele, monetarul, inversiunea, procesele-verbale, starea zilei, cine vede ce. Date inventate, totul se dă înapoi la final.
-- Rulează pe o bază de probă în care organizația și magazinele există înainte de 0090. Ultimul rând: „TOATE PROBELE AU TRECUT”.
\set ON_ERROR_STOP 1
\pset format unaligned
\pset tuples_only on
begin;
create function pg_temp.eu(k text) returns text language plpgsql as $$ declare u uuid; begin reset role; select user_id into strict u from public.profiles where username = k || '.i'; perform set_config('request.jwt.claims', json_build_object('sub',u,'role','authenticated')::text, true), set_config('request.jwt.claim.sub',u::text,true), set_config('role','authenticated',true); return '— ' || k; end $$;
create function pg_temp.refuz(q text, ce text, m text) returns text language plpgsql as $$ declare e text; begin begin execute q; exception when others then e := sqlerrm; end; if e is null then raise exception 'NU A FOST REFUZAT: %', ce; end if; if e not like '%' || m || '%' then raise exception 'REFUZ DIN ALT MOTIV %: %', ce, e; end if; return 'OK refuz · ' || ce; end $$;
create function pg_temp.egal(a text, b text, ce text) returns text language plpgsql as $$ begin if a is distinct from b then raise exception 'GREȘIT %: așteptat %, primit %', ce, b, a; end if; return 'OK · ' || ce; end $$;
set local session_replication_role = replica;
insert into auth.users(id,email) select ('00000000-0000-0000-0000-0000000003' || lpad(n::text,2,'0'))::uuid, n || '@i' from generate_series(1,9) n;
insert into public.profiles(user_id,username,full_name,role_code) select ('00000000-0000-0000-0000-0000000003' || lpad(n::text,2,'0'))::uuid, u || '.i', 'Om ' || n, r from (values (1,'gm','GM'),(2,'ec','EC'),(3,'adm','ADM'),(4,'rla','RL'),(5,'rlb','RL'),(6,'v','V'),(7,'v2','V'),(8,'ae','AE'),(9,'rlfara','RL')) v(n,u,r);
insert into horeca.organization_members(organization_id,user_id,rol) select '10000000-0000-0000-0000-000000000001', user_id, case when username in ('ec.i','ae.i') then 'finance' else 'owner' end from public.profiles where username in ('gm.i','ec.i','adm.i','ae.i');
insert into public.profile_spaces(user_id,space_id) select user_id, case username when 'rlb.i' then 'dumbravita' else 'porumbescu' end from public.profiles where username in ('rla.i','rlb.i','v.i','v2.i');
delete from public.space_hours where space_id in ('porumbescu','dumbravita'); delete from horeca.zile_program;
insert into public.shifts(user_id,space_id,day,starts,ends) select user_id, 'porumbescu', (now() at time zone 'Europe/Bucharest')::date, '10:00', '18:00' from public.profiles where username = 'v.i';
set local session_replication_role = origin;
create temp table c(azi date, ieri date); insert into c select (now() at time zone 'Europe/Bucharest')::date, (now() at time zone 'Europe/Bucharest')::date - 1; grant select on c to authenticated;
create function pg_temp.poza(k text, loc text default 'porumbescu') returns text language plpgsql as $$ begin insert into storage.objects(bucket_id,name,owner_id) values ('casa', loc || '/' || k || '.jpg', auth.uid()::text); return loc || '/' || k || '.jpg'; end $$;
-- monetar plin: n bancnote de 100, restul scris, inclusiv zerourile
create function pg_temp.mon(x jsonb) returns jsonb language sql as $$ select '{"500":0,"200":0,"100":0,"50":0,"20":0,"10":0,"5":0,"1":0,"0.5":0,"0.1":0,"0.05":0,"0.01":0}'::jsonb || x $$;
create function pg_temp.z(sp text, d date) returns jsonb language sql as $$ select public.inchidere_ecran(sp, d)->'ziua' $$;

-- cine intră
select pg_temp.eu('rla'); select pg_temp.egal(public.inchidere_am(), null, 'nepornit: responsabilul nu vede nimic nou');
select pg_temp.refuz($$select public.inchidere_ecran('dumbravita')$$, 'RL la alt magazin', 'responsabilul magazinului');
select pg_temp.refuz($$select public.inchidere_card('porumbescu', (select azi from c), 1, 1)$$, 'nepornit', 'nu este pornită');
select pg_temp.eu('rlfara'); select pg_temp.egal(public.inchidere_am(), null, 'RL fără magazin nu intră');
select pg_temp.eu('v'); select pg_temp.egal(public.inchidere_am(), null, 'nepornit: nici vânzătorul');
select pg_temp.eu('adm'); select pg_temp.egal(public.inchidere_am(), null, 'ADM nu intră'); select pg_temp.refuz('select public.inchideri_ec()', 'ADM la PV-uri', 'contabilitatea');
select pg_temp.eu('ae'); select pg_temp.egal(public.inchidere_am(), null, 'AE nu intră');
select pg_temp.eu('ec'); select pg_temp.egal(public.inchidere_am(), 'EC', 'EC intră'); select pg_temp.refuz($$select public.inchidere_setari()$$, 'EC la setări', 'conducerea'); select pg_temp.refuz($$select public.inchidere_card('porumbescu', (select azi from c), 1, 1)$$, 'EC nu scrie sume', 'responsabilul');
select pg_temp.refuz('select * from horeca.casa_pv', 'EC direct în tabel', 'permission denied');
select pg_temp.eu('gm'); select pg_temp.egal(public.inchidere_am(), 'GM', 'GM are setările'); select pg_temp.refuz('select public.inchideri_ec()', 'GM la PV-uri', 'contabilitatea'); select pg_temp.refuz($$select public.inchidere_ecran('porumbescu')$$, 'GM la ziua magazinului', 'responsabilul');
select pg_temp.egal(public.inchidere_setari()->'locatii'->0->>'fond', '300.00', 'fondul implicit 300');
select pg_temp.refuz($$select public.inchidere_setari_pune('porumbescu','{"fond":-1}')$$, 'fond negativ', 'sub zero');
select 'ok' from public.inchidere_setari_pune('porumbescu','{"pornit":true}') x; select 'ok' from public.inchidere_setari_pune('dumbravita','{"pornit":true,"fond":200}') x;
reset role; update horeca.casa_setari set activ_de = (select ieri from c); select pg_temp.egal((select string_agg(space_id || activ, ',' order by space_id) from public.agenda_sarcini where auto = 'inchidere'), 'dumbravitatrue,porumbescutrue', 'sarcina din agendă pornește cu magazinul');

-- ziua care bate: verde numai cu tot
select pg_temp.eu('rla'); select pg_temp.egal(public.inchidere_am(), 'RL', 'responsabilul are pagina');
select 'ok' from public.inchidere_card('porumbescu', (select azi from c), 1500.50, 1500.50) x;
select pg_temp.refuz($$select public.inchidere_z('porumbescu',(select azi from c),820.10,true)$$, 'Z scos fără poză', 'poza Raportului Z');
select 'ok' from public.inchidere_z('porumbescu', (select azi from c), 820.10, false) x;
select 'ok' from public.inchidere_monetar('porumbescu', (select azi from c), pg_temp.mon('{"200":3,"100":4,"20":5,"10":2,"0.1":1}')) x;
select pg_temp.egal(pg_temp.z('porumbescu',(select azi from c))->>'numerar_gasit', '1120.10', 'totalul pe cupiuri');
select pg_temp.egal(pg_temp.z('porumbescu',(select azi from c))->>'numerar_net', '820.10', 'fondul scăzut');
select pg_temp.egal(jsonb_array_length(pg_temp.z('porumbescu',(select azi from c))->'pv')::text, '0', 'fără diferență, fără PV');
select pg_temp.egal(public.inchidere_trimite('porumbescu',(select azi from c), true)->'ziua'->>'stare', 'galben', 'fără poze rămâne galben');
select pg_temp.egal(pg_temp.z('porumbescu',(select azi from c))->>'lipsa', '["z_nescos", "poza_z"]', 'spune ce lipsește');
select pg_temp.refuz($$select public.inchidere_poza('porumbescu',(select azi from c),'z','porumbescu/nu-exista.jpg')$$, 'poză inexistentă', 'nu a ajuns');
select 'ok' from public.inchidere_poza('porumbescu',(select azi from c),'z', pg_temp.poza('z1')) x; select 'ok' from public.inchidere_z('porumbescu',(select azi from c),820.10,true,'Z scos') x;
select pg_temp.egal(pg_temp.z('porumbescu',(select azi from c))->>'stare', 'verde', 'tot bate, tot e scris: verde');
select pg_temp.egal((select x->>'stare' from jsonb_array_elements(public.rl_ecran('porumbescu')->'tab_azi') x where x->>'auto' = 'inchidere'), 'gata', 'agenda se bifează singură');
-- corectura după trimitere cere motiv și lasă urmă
select pg_temp.refuz($$select public.inchidere_card('porumbescu',(select azi from c),1500,1500.50)$$, 'corectură fără motiv', 'de ce corectezi');
select pg_temp.egal(public.inchidere_card('porumbescu',(select azi from c),1500,1500.50,'citit greșit')->'ziua'->>'stare', 'galben', 'corectura cu diferență: galben din nou');
select pg_temp.egal(public.inchidere_card('porumbescu',(select azi from c),1500.50,1500.50,'era bine')->'ziua'->>'stare', 'verde', 'corectura care bate: verde');
reset role; select pg_temp.egal((select string_agg(stare,',') from horeca.casa_pv), 'retras', 'PV-ul retras rămâne în bază');
select pg_temp.egal((select detaliu->>'inainte_vectron' || '|' || motiv from horeca.casa_jurnal where fapta = 'card' and motiv <> '' order by id limit 1), '1500.50|citit greșit', 'jurnalul ține suma veche și motivul');
select pg_temp.refuz('update horeca.casa_jurnal set motiv = motiv', 'jurnalul nu se schimbă', 'nu se modifică');

-- ieri: lipsește o sumă → de stabilit, niciodată zero
select pg_temp.eu('rla');
select pg_temp.egal(public.inchidere_card('porumbescu',(select ieri from c),900,null)->'ziua'->>'dif_card', null, 'POS lipsă: diferența e necunoscută');
select pg_temp.egal(jsonb_array_length(pg_temp.z('porumbescu',(select ieri from c))->'pv')::text, '0', 'sumă lipsă nu deschide PV');
select pg_temp.refuz($$select public.inchidere_z('porumbescu',(select ieri from c),100,true)$$, 'Z fără poză, card necunoscut', 'poza Raportului Z');
select pg_temp.egal(public.inchidere_monetar('porumbescu',(select ieri from c),'{"200":1}')->'ziua'->>'numerar_gasit', null, 'cupiuri nenumărate: total de stabilit');
select pg_temp.refuz($$select public.inchidere_monetar('porumbescu',(select ieri from c),'{"200":1.5}')$$, 'jumătate de bancnotă', 'numere întregi');
select pg_temp.refuz($$select public.inchidere_monetar('porumbescu',(select ieri from c),'{"30":1}')$$, 'cupiură inventată', 'numere întregi');
-- cardul nu bate: PV pe loc, Z blocat, numerarul din Raportul X
select pg_temp.egal(public.inchidere_card('porumbescu',(select ieri from c),900,850)->'ziua'->'pv'->0->>'tip', 'card', 'card diferit: PV de card');
select pg_temp.refuz($$select public.inchidere_z('porumbescu',(select ieri from c),400,true)$$, 'Z fără poză, card diferit', 'poza Raportului Z');
select 'ok' from public.inchidere_z('porumbescu',(select ieri from c),400,false) x;
-- numerarul are 50 în plus: aceeași sumă, semn opus → un singur PV
select pg_temp.egal((select string_agg(v->>'tip' || ':' || (v->>'dif_card') || ':' || (v->>'dif_numerar') || ':' || (v->'motive'->0->>'cod') || ':' || (v->'motive'->0->>'suma') || ':' || (v->>'rest_card') || ':' || (v->>'rest_numerar'), ',') from jsonb_array_elements(public.inchidere_monetar('porumbescu',(select ieri from c),pg_temp.mon('{"100":7,"50":1}'))->'ziua'->'pv') v), 'inversiune:-50.00:50.00:card_nu_cash:50.00:0.00:0.00', 'inversiunea: un singur PV, motiv preales');
-- cu un ban diferență și prag 0 sunt două PV-uri
select pg_temp.egal((select string_agg(v->>'tip', ',' order by v->>'tip') from jsonb_array_elements(public.inchidere_monetar('porumbescu',(select ieri from c),pg_temp.mon('{"100":7,"50":1,"0.01":1}'))->'ziua'->'pv') v), 'card,numerar', 'prag 0: apropiat nu e egal');
reset role; update horeca.casa_setari set prag_inversiune = 1 where locatie_id = 'MAG-A'; select pg_temp.eu('rla');
select pg_temp.egal((select string_agg(v->>'tip', ',') from jsonb_array_elements(public.inchidere_monetar('porumbescu',(select ieri from c),pg_temp.mon('{"100":7,"50":1,"0.01":1}'))->'ziua'->'pv') v), 'inversiune', 'pragul conducerii leagă și diferențele apropiate');
select pg_temp.egal((select (v->>'rest_card') || ',' || (v->>'rest_numerar') from jsonb_array_elements(pg_temp.z('porumbescu',(select ieri from c))->'pv') v), '0.00,0.01', 'inversiune apropiată: banul în plus rămâne neexplicat');
select 'ok' from public.inchidere_monetar('porumbescu',(select ieri from c),pg_temp.mon('{"100":7,"50":1}')) x;
-- semne la fel: nu e inversiune
select pg_temp.egal((select string_agg(v->>'tip', ',' order by v->>'tip') from jsonb_array_elements(public.inchidere_monetar('porumbescu',(select ieri from c),pg_temp.mon('{"100":6,"50":1}'))->'ziua'->'pv') v), 'card,numerar', 'ambele în minus: două PV-uri');
select 'ok' from public.inchidere_monetar('porumbescu',(select ieri from c),pg_temp.mon('{"100":7,"50":1}')) x;
select pg_temp.egal((select v->'motive'->0->>'cod' from jsonb_array_elements(public.inchidere_card('porumbescu',(select ieri from c),900,950)->'ziua'->'pv') v where v->>'tip' = 'card'), null, 'pe card, motivul îl alege omul');
select pg_temp.egal((select v->'motive'->0->>'cod' from jsonb_array_elements(public.inchidere_monetar('porumbescu',(select ieri from c),pg_temp.mon('{"100":6,"50":1}'))->'ziua'->'pv') v), 'cash_nu_card', 'direcția inversă: Cash în loc de Card');
select 'ok' from public.inchidere_card('porumbescu',(select ieri from c),900,850) x; select 'ok' from public.inchidere_monetar('porumbescu',(select ieri from c),pg_temp.mon('{"100":7,"50":1}')) x;
select pg_temp.egal((select string_agg(m->>'cod', ',') from jsonb_array_elements(public.inchidere_ecran('porumbescu')->'motive') m where m->'tipuri' ? 'card'), 'bon_dublu,alt_terminal,livrator,alt', 'la card, numai motivele de card și Alt motiv');
-- RL poate pleca: trimis galben, EC anunțat fără sume
select pg_temp.egal(public.inchidere_trimite('porumbescu',(select ieri from c),true)->'ziua'->>'stare', 'galben', 'pleacă, ziua rămâne galbenă');
reset role; select pg_temp.egal((select count(*)::text from public.notifications n join public.profiles p using (user_id) where p.username = 'ec.i' and n.title = 'Închidere de lămurit' and n.body !~ '50'), '1', 'EC anunțat o dată, fără sume');
select pg_temp.egal((select string_agg(distinct p.username, ',') from public.notifications n join public.profiles p using (user_id) where n.title like 'Închidere%lămurit'), 'ec.i', 'numai EC');
select pg_temp.egal((select fel || ',' || rol || ',' || coalesce(termen::text,'de_stabilit') || ',' || depasit from horeca.casa_deschise('10000000-0000-0000-0000-000000000001') where fel = 'pv'), 'pv,EC,de_stabilit,false', 'urmărire: fără termen nu e nimic depășit');
update horeca.casa_setari set termen_pv_zile = 0; select pg_temp.egal((select depasit::text from horeca.casa_deschise('10000000-0000-0000-0000-000000000001') where fel = 'pv'), 'true', 'urmărire: termenul trecut');
select pg_temp.egal((select string_agg(fel || space_id, ',') from horeca.casa_deschise('10000000-0000-0000-0000-000000000001') where fel = 'zi_neinchisa'), 'zi_neinchisadumbravita', 'urmărire: ziua neînchisă la celălalt magazin');
select pg_temp.egal((select lipsa::text from horeca.casa_deschise('10000000-0000-0000-0000-000000000001') where fel = 'zi_incompleta' and zi = (select ieri from c)), '["z_nescos", "poza_z"]', 'urmărire: ce lipsește, la responsabil');
-- urmărirea comună (0091), dacă există: citește de aici, fără sume și fără motive
select case when to_regprocedure('horeca.urmarire_deschise(uuid,timestamptz)') is null then 'OK · fără 0091' else pg_temp.egal((xpath('/row/x/text()', query_to_xml($$select string_agg(distinct fel || ':' || rol, ',' order by fel || ':' || rol) x from horeca.urmarire_deschise('10000000-0000-0000-0000-000000000001', now()) where fel like 'casa_%'$$, true, true, '')))[1]::text, 'casa_pv:EC,casa_zi_incompleta:RL,casa_zi_neinchisa:RL', 'urmărirea comună vede închiderile') end;
-- EC vede tot ce e deschis și închide cu notă
select pg_temp.eu('ec'); create temp table p as select (v->>'id')::bigint id from jsonb_array_elements(public.inchideri_ec()->'zile') z, jsonb_array_elements(z->'pv') v where v->>'stare' = 'deschis'; select pg_temp.egal((select count(*)::text from p), '1', 'EC vede PV-ul');
select pg_temp.egal((select string_agg(distinct z->'gesto'->>'stare', ',') from jsonb_array_elements(public.inchideri_ec()->'zile') z), 'de_stabilit', 'fără legătura Gesto: reper de stabilit');
select pg_temp.refuz('select public.inchidere_pv_inchide((select id from p),''rezolvat'','''')', 'închidere fără notă', 'cum s-a lămurit'); select pg_temp.refuz('select public.inchidere_pv_inchide((select id from p),''sters'',''abc'')', 'stare inventată', 'rezolvat sau acceptat');
grant select on p to authenticated; select pg_temp.eu('rla'); select pg_temp.refuz('select public.inchidere_pv_inchide((select id from p),''rezolvat'',''eu zic'')', 'RL nu își închide PV-ul', 'contabilitatea');
select pg_temp.eu('ec'); select 'ok' from public.inchidere_pv_inchide((select id from p),'rezolvat','bonul corectat') x; select pg_temp.refuz('select public.inchidere_pv_inchide((select id from p),''acceptat'',''iar'')', 'a doua oară', 'nu mai este deschis');
select pg_temp.egal((select z->>'stare' || (z->>'lipsa') from jsonb_array_elements(public.inchideri_ec()->'zile') z where z->>'nume' = 'Magazin A' and z->>'zi' = (select ieri::text from c)), 'galben["z_nescos", "poza_z"]', 'PV închis, dar Z-ul nemarcat ține ziua galbenă');
-- acum Z-ul se poate marca, iar ziua devine rezolvată, nu verde
select pg_temp.eu('rla'); select 'ok' from public.inchidere_poza('porumbescu',(select ieri from c),'z',pg_temp.poza('z2')) x; select 'ok' from public.inchidere_z('porumbescu',(select ieri from c),400,true,'Z scos dimineața') x;
select pg_temp.egal(pg_temp.z('porumbescu',(select ieri from c))->>'stare', 'rezolvata', 'cu diferențe închise de EC: rezolvată');
select pg_temp.egal(public.inchidere_card('porumbescu',(select ieri from c),900,840,'am recitit')->'ziua'->>'stare', 'galben', 'altă sumă după închidere: PV nou');

-- celălalt magazin: fondul lui, plata din casă cere poză
select pg_temp.eu('rlb'); select 'ok' from public.inchidere_card('dumbravita',(select azi from c),10,10) x; select 'ok' from public.inchidere_poza('dumbravita',(select azi from c),'z',pg_temp.poza('zb','dumbravita')) x; select 'ok' from public.inchidere_z('dumbravita',(select azi from c),500,true) x;
select pg_temp.egal(public.inchidere_monetar('dumbravita',(select azi from c),pg_temp.mon('{"200":3}'))->'ziua'->>'dif_numerar', '-100.00', 'fondul de 200 al magazinului');
create temp table q as select (pg_temp.z('dumbravita',(select azi from c))->'pv'->0->>'id')::bigint id;
select pg_temp.egal(public.inchidere_trimite('dumbravita',(select azi from c),true)->'ziua'->'lipsa'->>0, 'motiv_pv', 'PV fără motiv: de stabilit, dar omul pleacă');
select pg_temp.refuz('select public.inchidere_pv((select id from q),''[{"cod":"plata_casa"}]'')', 'plată din casă fără poză', 'obligatorie'); select pg_temp.refuz('select public.inchidere_pv((select id from q),''[{"cod":"alt"}]'')', 'alt motiv fără text', 'într-o propoziție'); select pg_temp.refuz('select public.inchidere_pv((select id from q),''[{"cod":"bon_dublu"}]'')', 'motiv de card la numerar', 'din listă');
select pg_temp.egal(public.inchidere_pv((select id from q),jsonb_build_array(jsonb_build_object('cod','plata_casa','suma',62.5,'poza',pg_temp.poza('p1','dumbravita'))))->'ziua'->'pv'->0->'motive'->0->>'cod', 'plata_casa', 'cu poză merge');
create function pg_temp.pvn() returns jsonb language sql as $$ select v from jsonb_array_elements(pg_temp.z('dumbravita',(select azi from c))->'pv') v where v->>'tip' = 'numerar' $$;
select pg_temp.egal(pg_temp.pvn()->>'rest_numerar', '-37.50', 'suma plății din casă explică 62,50 din 100');
select pg_temp.refuz('select public.inchidere_pv((select id from q),''[{"cod":"rest","suma":10}]'')', 'sumă fără sens', 'în plus sau în minus'); select pg_temp.refuz('select public.inchidere_pv((select id from q),''[]'')', 'fără motiv', 'cel puțin un motiv'); select pg_temp.refuz('select public.inchidere_pv((select id from q),''[{"cod":"rest","suma":-10,"sens":"plus"}]'')', 'sumă negativă', 'mai mare ca zero');
select 'ok' from public.inchidere_pv((select id from q),'[{"cod":"plata_casa","suma":62.5},{"cod":"rest","suma":47.5,"sens":"minus"},{"cod":"numarat_gresit","suma":10,"sens":"plus"}]') x; select pg_temp.egal(pg_temp.pvn()->>'rest_numerar', '0.00', 'trei motive, plus și minus: explicat tot, poza veche se păstrează');
select 'ok' from public.inchidere_pv((select id from q),'[{"cod":"plata_casa","suma":62.5},{"cod":"rest"}]') x; select pg_temp.egal(pg_temp.pvn()->>'rest_numerar' || (pg_temp.pvn()->'motive'->1->>'suma'), null, 'motiv fără sumă: suma rămâne necunoscută'); select pg_temp.egal(pg_temp.pvn()->>'rest_numerar', '-37.50', 'motivul fără sumă nu explică nimic');
-- card +60 și numerar -100: două PV-uri; inversiunea se bifează la card și scade din amândouă
select 'ok' from public.inchidere_card('dumbravita',(select azi from c),10,70,'recitit') x;
select 'ok' from public.inchidere_pv((select (v->>'id')::bigint from jsonb_array_elements(pg_temp.z('dumbravita',(select azi from c))->'pv') v where v->>'tip' = 'card'),'[{"cod":"cash_nu_card","suma":60}]') x;
select 'ok' from public.inchidere_pv((select id from q),'[{"cod":"rest","suma":40,"sens":"minus"}]') x;
select pg_temp.egal((select string_agg((v->>'tip') || coalesce(v->>'rest_card','') || '/' || coalesce(v->>'rest_numerar',''), ',' order by v->>'tip') from jsonb_array_elements(pg_temp.z('dumbravita',(select azi from c))->'pv') v), 'card0.00/,numerar/0.00', 'inversiune parțială: o sumă, numărată o dată pe fiecare parte');
select 'ok' from public.inchidere_card('dumbravita',(select azi from c),10,10,'la loc') x;
grant select on q to authenticated; select pg_temp.eu('rla'); select pg_temp.refuz('select public.inchidere_pv((select id from q),''[{"cod":"rest"}]'')', 'PV-ul altui magazin', 'nu este al magazinului');

-- pozele
select pg_temp.egal((select count(*)::text from storage.objects where bucket_id = 'casa'), '2', 'RL vede numai pozele locului lui'); select pg_temp.refuz($$select pg_temp.poza('x','dumbravita')$$, 'poză la alt magazin', 'row-level security');
with s as (delete from storage.objects where bucket_id = 'casa' returning 1) select pg_temp.egal((select count(*)::text from s), '0', 'pozele nu se șterg');
select pg_temp.eu('ec'); select pg_temp.egal((select count(*)::text from storage.objects where bucket_id = 'casa'), '4', 'EC vede toate pozele');
select pg_temp.eu('gm'); select pg_temp.egal((select count(*)::text from storage.objects where bucket_id = 'casa'), '0', 'GM nu vede pozele'); select pg_temp.eu('adm'); select pg_temp.egal((select count(*)::text from storage.objects where bucket_id = 'casa'), '0', 'ADM nu vede pozele');

-- vânzătorul de pe tură: numai el, numai azi, numai la magazinul turei; Z-ul se scoate și cu cardul diferit, iar ce rămâne ajunge la responsabil
reset role; delete from public.notifications; update horeca.casa_inchideri set trimisa_la = null, trimisa_de = null, predat_la = null, z_scos_la = null, poza_z = null where locatie_id = 'MAG-A' and zi = (select azi from c);
select pg_temp.eu('v'); select pg_temp.egal(public.inchidere_am(), 'V', 'vânzătorul de pe tură poate închide'); select pg_temp.egal(public.inchidere_ecran(null)->>'space_id', 'porumbescu', 'magazinul îl spune tura'); select pg_temp.refuz($$select public.inchidere_card('dumbravita',(select azi from c),1,1)$$, 'vânzătorul la alt magazin', 'responsabilul magazinului'); select pg_temp.egal(public.inchidere_ecran('porumbescu')->>'zile', '[]', 'fără istoricul zilelor'); select pg_temp.refuz($$select public.inchidere_ecran('porumbescu',(select ieri from c))$$, 'vânzătorul la ziua de ieri', 'ziua de azi');
select 'ok' from public.inchidere_card('porumbescu',(select azi from c),100,90) x; select 'ok' from public.inchidere_poza('porumbescu',(select azi from c),'z',pg_temp.poza('zv')) x;
select pg_temp.egal(public.inchidere_z('porumbescu',(select azi from c),820.10,true)->'ziua'->>'z_scos', 'true', 'Z-ul se scoate și când cardul nu bate');
select pg_temp.egal((select (x->>'stare') || (x->>'lipsa') from (select public.inchidere_trimite('porumbescu',(select azi from c),true)->'ziua' x) q), 'galben["motiv_pv"]', 'diferența ține ziua galbenă, nu Z-ul');
reset role; select pg_temp.egal((select string_agg(p.username || ':' || n.title, ',' order by p.username) from public.notifications n join public.profiles p using (user_id) where n.url like '#/inchidere%' and p.role_code = 'RL' and p.username like '%.i'), 'rla.i:Închidere de completat', 'responsabilul magazinului află ce a rămas');
select pg_temp.eu('v2'); select pg_temp.egal(public.inchidere_am(), null, 'vânzătorul fără tură nu intră');
reset role; set local session_replication_role = replica; update public.shifts set fara_pontaj = true where user_id = (select user_id from public.profiles where username = 'v.i'); select pg_temp.eu('v'); select pg_temp.egal(public.inchidere_am(), null, 'trainingul nu e tură'); reset role; update public.shifts set fara_pontaj = false where user_id = (select user_id from public.profiles where username = 'v.i'); set local session_replication_role = origin;
select pg_temp.eu('gm'); select 'ok' from public.inchidere_setari_pune('porumbescu','{"inchide_vanzator":false}') x; select pg_temp.eu('v'); select pg_temp.egal(public.inchidere_am(), null, 'oprit de conducere: nu mai intră');
-- toleranța conducerii
select pg_temp.eu('gm'); select 'ok' from public.inchidere_setari_pune('dumbravita','{"toleranta":1}') x; reset role; update horeca.casa_inchideri set trimisa_la = null where locatie_id = 'MAG-B';
select pg_temp.eu('rlb'); select pg_temp.egal(jsonb_array_length((select jsonb_agg(v) from jsonb_array_elements(public.inchidere_card('dumbravita',(select azi from c),10,10.99)->'ziua'->'pv') v where v->>'tip' = 'card'))::text, null, 'sub toleranță nu e PV');
select pg_temp.egal((select v->>'tip' from jsonb_array_elements(public.inchidere_card('dumbravita',(select azi from c),10,11.01)->'ziua'->'pv') v where v->>'tip' = 'card'), 'card', 'peste toleranță e PV');
-- cupiura scoasă nu mai cere numărare
select pg_temp.eu('gm'); select 'ok' from public.inchidere_cupiura(0.01, false) x; select pg_temp.eu('rlb');
select pg_temp.egal(public.inchidere_monetar('dumbravita',(select azi from c),pg_temp.mon('{"200":3}') - '0.01')->'ziua'->>'numerar_gasit', '600.00', 'cupiura scoasă din listă');
select 'TOATE PROBELE AU TRECUT';
rollback;
