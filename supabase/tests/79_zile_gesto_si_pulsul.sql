-- Zilele Gesto oprite și pulsul (0079). Rulează după 0079, pe baza locală. Date inventate; totul se dă înapoi la final.
-- Paznicul vine din alt depozit și pg_cron nu există local: tabelele lor sunt făcute aici, cu aceleași coloane.
\set ON_ERROR_STOP on
\pset footer off
begin;
create temp table r (nr serial, ce text, ok boolean, vazut text);
create temp table c as select '00000000-0000-4000-8000-000000000079'::uuid o, horeca_z.z from (select ((now() at time zone 'Europe/Bucharest') - interval '5 hours 30 minutes')::date - 1 z) horeca_z;
insert into auth.users (id, email) select ('00000000-0000-0000-0000-0000000079' || k)::uuid, 't79.' || k || '@x' from unnest(array['a1','a2','a3','a4']) k;
insert into public.profiles (user_id, username, full_name, role_code) select ('00000000-0000-0000-0000-0000000079' || k)::uuid, 't79.' || k, n, ro from (values ('a1','Gina GM','GM'),('a2','Ema EC','EC'),('a3','Rica RL','RL'),('a4','Mara ADM','ADM')) v(k,n,ro) where exists (select 1 from public.roles where code = ro);
insert into horeca.organizations (id, slug, nume) select o, 'aaa-proba', 'Proba' from c;
insert into horeca.organization_members (organization_id, user_id, rol) select c.o, ('00000000-0000-0000-0000-0000000079' || k)::uuid, ro from c, (values ('a1','owner'),('a2','finance'),('a4','owner')) v(k,ro) where exists (select 1 from public.profiles where username = 't79.' || k);
insert into horeca.locatii (organization_id, id, nume, tip, portal_space_id) select o, 'M1', 'Magazin Unu', 'magazin', 'porumbescu' from c union all select o, 'M2', 'Magazin Doi', 'magazin', 'fructus' from c;
insert into horeca.surse_autoritare (organization_id, locatie_id, raport, sursa) select o, m, 'vanzari_zi', 'gesto' from c, unnest(array['M1','M2']) m;
insert into horeca.gesto_legatura (organization_id, firma_gesto, pornita, mcp_url, functie_url, stare, anunta_pe, legat_la, zile_istoric) select o, 1, true, 'https://x', 'https://x', 'legat', '00000000-0000-0000-0000-0000000079a1', now() - interval '60 days', 30 from c;
insert into horeca.cote_tva (organization_id, cod, procent, valabil_de_la) select o, 'redusa', 11, '2025-01-01' from c;
create function pg_temp.pune(m text, zile int, cu numeric, total numeric) returns jsonb language sql as $$
  select horeca.gv_pune(jsonb_build_object('organization_id', o, 'locatie_id', m, 'zi', z - zile, 'firma', 1, 'rulare', 1, 'total', case when total is null then null else jsonb_build_object('cu', total, 'fara', round(total / 1.11, 2), 'bonuri', 3) end,
    'produse', case when cu is null then '[]' else jsonb_build_array(jsonb_build_object('cod', 'P1', 'nume', 'Paine', 'departament', 'x', 'cant', 10, 'fara', round(cu / 1.11, 2), 'cu', cu)) end, 'marja', '[]'::jsonb)) from c $$;
create function pg_temp.s(ch text) returns int language sql as $$ select count(*)::int from horeca.semnale, c where organization_id = o and (motiv || '|' || cheie) like ch $$;
-- ora fixă din ziua de lucru a probei
create function pg_temp.la(t time, plus int default 0) returns timestamptz language sql as $$ select ((z + 1 + plus) + t) at time zone 'Europe/Bucharest' from c $$;

-- toate zilele vechi sunt bune, ultima se probează
insert into horeca.vanzari_auto_zile (organization_id, locatie_id, zi, stare) select o, m, z - n, 'incarcata' from c, unnest(array['M1','M2']) m, generate_series(1, 29) n;

-- 1. necitit
select horeca.gesto_veghe(o, pg_temp.la('07:00')) from c;
insert into r (ce, ok, vazut) select 'Înainte de 8:00 nu se anunță ziua necitită', pg_temp.s('gesto_veghe|%') = 0, pg_temp.s('gesto_veghe|%')::text;
select horeca.gesto_veghe(o, pg_temp.la('08:10')) from c; select horeca.gesto_veghe(o, pg_temp.la('09:10')) from c;
insert into r (ce, ok, vazut) select 'După 8:00 se anunță o singură dată pe magazin', pg_temp.s('gesto_veghe|necitita|%') = 2, pg_temp.s('gesto_veghe|necitita|%')::text;
insert into r (ce, ok, vazut) select 'Ziua necitită nu este folosibilă', stare = 'necitita' and not folosibila, stare from horeca.v_zile_gesto v, c where v.organization_id = o and locatie_id = 'M1' and zi = z;

-- 2. o zi bună și una care nu se leagă
select pg_temp.pune('M1', 0, 111, 111); select pg_temp.pune('M2', 0, 111, 133.20);
insert into r (ce, ok, vazut) select 'Ziua care se leagă este bună și folosibilă', stare = 'buna' and folosibila and total_gesto_cu_tva = 111, stare from horeca.v_zile_gesto v, c where v.organization_id = o and locatie_id = 'M1' and zi = z;
insert into r (ce, ok, vazut) select 'Ziua care nu se leagă este în carantină, cu diferența', stare = 'carantina' and not folosibila and diferenta_cu_tva = -22.20 and total_gesto_cu_tva = 133.20 and total_produse_cu_tva = 111 and not ramane_versiunea_veche, format('%s %s', stare, diferenta_cu_tva) from horeca.v_zile_gesto v, c where v.organization_id = o and locatie_id = 'M2' and zi = z;
insert into r (ce, ok, vazut) select 'Este prima citire', citiri = 1, citiri::text from horeca.vanzari_auto_zile v, c where v.organization_id = o and locatie_id = 'M2' and zi = z;
select horeca.gesto_veghe(o, pg_temp.la('10:10')) from c;
insert into r (ce, ok, vazut) select 'Ce s-a citit între timp nu mai pleacă la 18:00', pg_temp.s('gesto_veghe|%') = 0, pg_temp.s('gesto_veghe|%')::text;
select horeca.gv_anunta(o, pg_temp.la('13:00')) from c;
insert into r (ce, ok, vazut) select 'Carantina se anunță din prima zi', pg_temp.s('vanzari_gesto|%') = 1, pg_temp.s('vanzari_gesto|%')::text;
select horeca.semnale_rezumat(o, pg_temp.la('18:00')) from c;
insert into r (ce, ok, vazut) select 'Pleacă la GM, în rezumatul de la 18:00, nu ca urgență', count(*) = 1 and bool_and(title like 'Rezumatul zilei%' and body like '%Magazin Doi%'), string_agg(title || ' / ' || body, ';') from public.notifications where user_id = '00000000-0000-0000-0000-0000000079a1';

-- 3. reamintirea
update horeca.vanzari_auto_probleme set anuntata_la = pg_temp.la('18:00') from c where organization_id = o;
select horeca.gesto_veghe(o, pg_temp.la('17:00', 6)) from c;
insert into r (ce, ok, vazut) select 'Înainte de 7 zile nu se reamintește', pg_temp.s('gesto_veghe|amintire%') = 0, pg_temp.s('gesto_veghe|amintire%')::text;
select horeca.gesto_veghe(o, pg_temp.la('19:00', 7)) from c; select horeca.gesto_veghe(o, pg_temp.la('19:00', 8)) from c;
insert into r (ce, ok, vazut) select 'După 7 zile se reamintește o dată', pg_temp.s('gesto_veghe|amintire%') = 1, pg_temp.s('gesto_veghe|amintire%')::text;
update horeca.semnale set trimis_la = now() from c where organization_id = o;
select horeca.gesto_veghe(o, pg_temp.la('19:00', 14)) from c;
insert into r (ce, ok, vazut) select 'După încă 7 zile, încă o dată', pg_temp.s('gesto_veghe|amintire%') = 2, pg_temp.s('gesto_veghe|amintire%')::text;
delete from horeca.semnale using c where organization_id = o and motiv = 'gesto_veghe';
update horeca.vanzari_auto_probleme set inchisa_la = now() from c where organization_id = o;

-- 4. eroarea repetată și mișcările abandonate
update horeca.vanzari_auto_zile set stare = 'eroare', incercari = case locatie_id when 'M1' then 5 else 4 end from c where organization_id = o and zi = z - 3;
insert into horeca.miscari_zile (organization_id, zi, amprenta, incercari, gata_la) select o, z - 2, 'x', 6, null::timestamptz from c union all select o, z - 4, 'x', 6, now() from c union all select o, z - 5, 'x', 5, null from c;
select horeca.gesto_veghe(o, pg_temp.la('09:00')) from c;
insert into r (ce, ok, vazut) select 'Eroarea se anunță de la a cincea încercare', pg_temp.s('gesto_veghe|eroare|M1%') = 1 and pg_temp.s('gesto_veghe|eroare|M2%') = 0, pg_temp.s('gesto_veghe|eroare%')::text;
insert into r (ce, ok, vazut) select 'Mișcările abandonate se anunță, cele citite nu', pg_temp.s('gesto_veghe|miscari%') = 1, pg_temp.s('gesto_veghe|miscari%')::text;
update horeca.gesto_legatura set stare = 'de_reconectat' from c where organization_id = o;
insert into r (ce, ok, vazut) select 'Cu legătura căzută veghea tace: are deja anunțul ei', horeca.gesto_veghe(o, pg_temp.la('09:00', 1)) = 0, '' from c;
update horeca.gesto_legatura set stare = 'legat' from c where organization_id = o;

-- 5. ziua închisă în program
delete from horeca.vanzari_auto_zile using c where organization_id = o and zi = z - 6 and locatie_id = 'M1';
select pg_temp.pune('M1', 6, null, null);
insert into r (ce, ok, vazut) select 'Fără vânzări și fără program: de lămurit', stare = 'de_lamurit' and not folosibila, stare from horeca.v_zile_gesto v, c where v.organization_id = o and locatie_id = 'M1' and zi = z - 6;
insert into horeca.zile_program (organization_id, zi, locatie_id, stare, motiv) select o, z - 6, 'M1', 'inchis', 'proba' from c;
select pg_temp.pune('M1', 6, null, null);
insert into r (ce, ok, vazut) select 'Trecută închisă în program: închisă, nu cerere zero', stare = 'inchisa' and not folosibila, stare from horeca.v_zile_gesto v, c where v.organization_id = o and locatie_id = 'M1' and zi = z - 6;

-- 6. cine vede raportul
create function pg_temp.ca(k text) returns text language plpgsql as $$ declare x jsonb; begin perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000079' || k, true); x := public.gesto_carantina(); return x::text; exception when insufficient_privilege then return 'refuzat'; end $$;
insert into r (ce, ok, vazut) select 'GM vede diferența', t like '%"diferenta_cu_tva": -22.20%', left(t, 200) from pg_temp.ca('a1') t;
insert into r (ce, ok, vazut) select 'EC vede cauza, fără nicio valoare', t like '%"cauza": "diferenta"%' and t not like '%22.2%' and t not like '%133%' and t not like '%motiv%', left(t, 200) from pg_temp.ca('a2') t;
insert into r (ce, ok, vazut) select 'Responsabilul de magazin este refuzat', t = 'refuzat', t from pg_temp.ca('a3') t;
insert into r (ce, ok, vazut) select 'ADM este refuzat, ca la Rezultate', t = 'refuzat', t from pg_temp.ca('a4') t where exists (select 1 from public.profiles where username = 't79.a4');
insert into r (ce, ok, vazut) select 'Fără cont nu se citește nimic din Gesto', not has_function_privilege('anon', 'public.gesto_carantina()', 'execute') and not has_table_privilege('authenticated', 'horeca.v_zile_gesto', 'select') and not has_function_privilege('authenticated', 'horeca.gesto_veghe(uuid,timestamptz)', 'execute'), '';

-- 7. pulsul
create schema cron; create table cron.job (jobid bigint, jobname text, active boolean); create table cron.job_run_details (runid bigserial, jobid bigint, status text, start_time timestamptz);
create table if not exists public.paznic_alerte (cheie text primary key, la timestamptz default now(), mesaj text, notificare bigint, rezolvata_la timestamptz);
create table if not exists public.livrari_push (notificare bigint primary key, user_id uuid, kind text, la timestamptz default now(), cerere bigint, stare text, detaliu text, alertat_la timestamptz);
insert into cron.job values (1, 'paznic-livrare', true); insert into cron.job_run_details (jobid, status, start_time) values (1, 'succeeded', now() - interval '16 minutes');
insert into r (ce, ok, vazut) select 'Paznicul tăcut de 16 minute: nu e bine', p = '{"bine": false, "paznicul_merge": false, "alerte_neajunse": 0}', p::text from public.rapoarte_puls() p;
insert into cron.job_run_details (jobid, status, start_time) values (1, 'failed', now());
insert into r (ce, ok, vazut) select 'Paznicul care cade la fiecare rulare: nu e bine', not (p->>'bine')::boolean, p::text from public.rapoarte_puls() p;
insert into cron.job_run_details (jobid, status, start_time) values (1, 'succeeded', now() - interval '1 minute');
insert into r (ce, ok, vazut) select 'Paznicul merge și nu are alerte: bine', (p->>'bine')::boolean, p::text from public.rapoarte_puls() p;
insert into public.paznic_alerte (cheie, la, mesaj, notificare) values ('lipsa:t', now() - interval '1 hour', 'Nume Secret', 900001);
insert into public.livrari_push (notificare, stare) values (900001, 'ajunsa');
insert into r (ce, ok, vazut) select 'Alerta ajunsă pe telefon nu se repetă pe e-mail', (p->>'bine')::boolean, p::text from public.rapoarte_puls() p;
update public.livrari_push set stare = 'esuata' where notificare = 900001;
insert into r (ce, ok, vazut) select 'Alerta care nu a ajuns se vede din afară, fără nume', not (p->>'bine')::boolean and (p->>'alerte_neajunse')::int = 1 and p::text not like '%Secret%', p::text from public.rapoarte_puls() p;
update public.paznic_alerte set la = now() - interval '6 hours';
insert into r (ce, ok, vazut) select 'În afara ferestrei nu se repetă', (p->>'bine')::boolean, p::text from public.rapoarte_puls(5) p;
delete from public.livrari_push where notificare = 900001;
insert into r (ce, ok, vazut) select 'Alerta fără nicio notificare scrisă se numără', not (p->>'bine')::boolean, p::text from public.rapoarte_puls(8) p;
update cron.job set active = false;
insert into r (ce, ok, vazut) select 'Paznicul oprit din programare: nu e bine', not (p->>'paznicul_merge')::boolean, p::text from public.rapoarte_puls() p;

select nr, case when ok then 'bine' else 'PICAT' end as rez, ce, case when ok is true then '' else vazut end as vazut from r order by nr;
select count(*) filter (where ok) || ' din ' || count(*) || ' trec' as total from r;
rollback;
