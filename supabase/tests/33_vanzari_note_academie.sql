-- Vânzările din Gesto, notele zilei și Academia la conducere (0085–0087). Rulează pe o bază de probă, după migrări. Date inventate, totul se dă înapoi.
\set ON_ERROR_STOP on
\pset footer off
begin;
set local session_replication_role = replica;
create temp table rez (test text, ok boolean); grant all on rez to authenticated, anon;
create function pg_temp.o() returns uuid language sql as $$ select '33000000-0000-0000-0000-000000000001'::uuid $$;
create function pg_temp.u(k int) returns uuid language sql as $$ select ('33000000-0000-0000-0000-0000000000' || k)::uuid $$;
create function pg_temp.pica(q text, cod text) returns boolean language plpgsql as $$ begin execute q; return false; exception when others then return sqlstate = cod; end $$;
create function pg_temp.eu(k int) returns void language sql as $$ select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(k), 'role', 'authenticated')::text, true), set_config('request.jwt.claim.sub', pg_temp.u(k)::text, true) $$;
delete from horeca.organizations; delete from public.space_hours; update public.profiles set active = false; delete from public.incasari_zi; delete from public.nota_zilei; delete from public.lesson_progress; delete from public.quiz_attempts;
insert into horeca.organizations (id, slug, nume, activa) values (pg_temp.o(), 'madame-magnifique', 'Proba', true);
insert into horeca.locatii (organization_id, id, nume, tip, portal_space_id) values (pg_temp.o(), 'PORUMBESCU', 'Porumbescu', 'magazin', 'porumbescu'), (pg_temp.o(), 'FRUCTUS', 'Fructus', 'magazin', 'fructus');
insert into horeca.surse_autoritare (organization_id, locatie_id, raport, sursa) values (pg_temp.o(), 'PORUMBESCU', 'vanzari_zi', 'gesto'), (pg_temp.o(), 'FRUCTUS', 'vanzari_zi', 'gesto');
insert into horeca.gesto_legatura (organization_id, firma_gesto, mcp_url, functie_url, stare) values (pg_temp.o(), 1, 'https://x', 'https://x', 'legat');
insert into public.space_hours (space_id, weekday, opens, closes) select s, d, '08:00', '18:00' from unnest(array['porumbescu', 'fructus']) s, generate_series(1, 7) d;
-- Fructus are o zi închisă după program: 11 ianuarie
create or replace function horeca.gm_program(p_org uuid, p_loc text, p_zi date) returns table (stare text, deschide time, inchide time, motiv text) language sql stable set search_path to '' as $$ select case when p_loc = 'FRUCTUS' and p_zi = '2027-01-11' then 'inchis' else 'deschis' end, '08:00'::time, '18:00'::time, '' $$;
insert into auth.users (id, email) select pg_temp.u(k), 'u.' || k || '@x' from generate_series(11, 14) k;
insert into public.profiles (user_id, username, full_name, role_code, active) values (pg_temp.u(11), 'g11', 'Gina Proba', 'GM', true), (pg_temp.u(12), 'g12', 'Vera Proba', 'V', true), (pg_temp.u(13), 'g13', 'Radu Proba', 'RL', true), (pg_temp.u(14), 'g14', 'Doi Proba', 'GM', true);
insert into horeca.organization_members (organization_id, user_id, rol) values (pg_temp.o(), pg_temp.u(11), 'owner'), (pg_temp.o(), pg_temp.u(14), 'owner');

create or replace function horeca.gv_seif(p_id uuid) returns text language sql as $$ select '{}'::text $$;  -- pe baza de probă nu există seif

-- 1. Ce se citește și când. T = 12 ianuarie, 12:00.
create function pg_temp.t(x text) returns timestamptz language sql as $$ select (x)::timestamp at time zone 'Europe/Bucharest' $$;
insert into rez select 'la 12:00 se cer azi și perioada, la ambele', (select count(*) from horeca.gv_ore_lipsa(pg_temp.o(), pg_temp.t('2027-01-12 12:00'))) = 4;
insert into rez select 'înainte de deschidere nu se cere ziua de azi', not exists (select 1 from horeca.gv_ore_lipsa(pg_temp.o(), pg_temp.t('2027-01-12 07:00')) where fel = 'azi');
insert into rez select 'un magazin închis nu se citește', (select array_agg(locatie_id) from horeca.gv_ore_lipsa(pg_temp.o(), pg_temp.t('2027-01-11 12:00')) where fel = 'azi') = array['PORUMBESCU'];
insert into horeca.gesto_ore values (pg_temp.o(), 'PORUMBESCU', 'azi', '2027-01-12', '2027-01-12', '[{"h":8,"lei":100.5,"bonuri":4},{"h":11,"lei":50,"bonuri":2}]', 150.5, 6, pg_temp.t('2027-01-12 11:55'), pg_temp.t('2027-01-12 11:55'));
insert into rez select 'nu mai des de un sfert de oră', not exists (select 1 from horeca.gv_ore_lipsa(pg_temp.o(), pg_temp.t('2027-01-12 12:05')) where fel = 'azi' and locatie_id = 'PORUMBESCU') and exists (select 1 from horeca.gv_ore_lipsa(pg_temp.o(), pg_temp.t('2027-01-12 12:10')) where fel = 'azi' and locatie_id = 'PORUMBESCU');
insert into rez select 'după închidere se mai citește o dată, apoi se oprește', exists (select 1 from horeca.gv_ore_lipsa(pg_temp.o(), pg_temp.t('2027-01-12 18:40')) where fel = 'azi' and locatie_id = 'PORUMBESCU');
update horeca.gesto_ore set citit_la = pg_temp.t('2027-01-12 18:35'), incercat_la = citit_la;
insert into rez select 'citirea finală ajunge', not exists (select 1 from horeca.gv_ore_lipsa(pg_temp.o(), pg_temp.t('2027-01-12 21:00')) where fel = 'azi' and locatie_id = 'PORUMBESCU');
insert into rez select 'după închidere ziua e finală', (select final from horeca.v_incasari where space_id = 'porumbescu' and zi = '2027-01-12');

-- 2. Rularea: încercarea se scrie la pornire, orele numai în rularea ei
do $$ declare j jsonb; r bigint; begin
  update horeca.gesto_ore set citit_la = now() - interval '1 hour', incercat_la = now() - interval '1 hour', de_la = (now() at time zone 'Europe/Bucharest' - interval '330 minutes')::date, pana_la = (now() at time zone 'Europe/Bucharest' - interval '330 minutes')::date;
  begin j := public.gv_incepe(pg_temp.o()); exception when others then j := jsonb_build_object('stare', sqlerrm); end; r := (j ->> 'rulare')::bigint;
  insert into rez values ('rularea spune ce ore se citesc', j ->> 'stare' = 'lucreaza' and jsonb_array_length(j -> 'ore') >= 2);
  insert into rez select 'încercarea e scrisă', not exists (select 1 from horeca.gv_ore_lipsa(pg_temp.o()));
  insert into rez select 'orele se pun', public.gv_ore_pune(jsonb_build_object('organization_id', pg_temp.o(), 'rulare', r, 'locatie_id', 'FRUCTUS', 'fel', 'perioada', 'de_la', x ->> 'de_la', 'pana_la', x ->> 'pana_la', 'ore', '[{"h":9,"lei":10,"bonuri":1},{"h":10,"lei":20,"bonuri":3}]'::jsonb)) from jsonb_array_elements(j -> 'ore') x where x ->> 'fel' = 'perioada' and x ->> 'locatie_id' = 'FRUCTUS';
  insert into rez select 'suma orelor', lei = 30 and bonuri = 4 from horeca.gesto_ore where locatie_id = 'FRUCTUS' and fel = 'perioada';
  insert into rez values ('altă rulare nu scrie', not public.gv_ore_pune(jsonb_build_object('organization_id', pg_temp.o(), 'rulare', r + 99, 'locatie_id', 'FRUCTUS', 'fel', 'perioada', 'ore', '[]'::jsonb)));
  insert into rez values ('o oră dublă se refuză', pg_temp.pica(format('select public.gv_ore_pune(%L)', jsonb_build_object('organization_id', pg_temp.o(), 'rulare', r, 'locatie_id', 'FRUCTUS', 'fel', 'perioada', 'ore', '[{"h":9,"lei":1,"bonuri":1},{"h":9,"lei":1,"bonuri":1}]'::jsonb)), 'P0001'));
end $$;
delete from horeca.gesto_ore;

-- 3. Cifrele, la 12 ianuarie, 12:00. Zile încheiate: Porumbescu 5–11 (fără 8, necitită), Fructus 5–10, 11 închis.
insert into horeca.importuri (organization_id, nume_fisier, sha256, locatie_id, sursa, raport, de_la, pana_la, total_control, status, raport_validare)
  select pg_temp.o(), l || d, md5(l || d), l, 'gesto', 'vanzari_zi', d, d, case l when 'PORUMBESCU' then 1000 else 500 end, 'acceptat', '{"statistici":{"bonuri_gesto":20}}' from unnest(array['PORUMBESCU', 'FRUCTUS']) l, (select generate_series('2027-01-05'::date, '2027-01-11', '1 day')::date d) q where not (l = 'PORUMBESCU' and d = '2027-01-08') and not (l = 'FRUCTUS' and d = '2027-01-11');
insert into horeca.vanzari_auto_zile (organization_id, locatie_id, zi, stare, import_id) select organization_id, locatie_id, de_la, 'incarcata', id from horeca.importuri where organization_id = pg_temp.o();
insert into horeca.vanzari_auto_zile (organization_id, locatie_id, zi, stare) values (pg_temp.o(), 'FRUCTUS', '2027-01-11', 'fara_vanzare');
insert into horeca.vanzari (organization_id, import_id, locatie_id, sursa, bon_id, linie_nr, data_ora, data_business, cod_sursa, denumire_sursa, categorie_sursa, cantitate, valoare_cu_tva, cota_tva, valoare_fara_tva, tva, tip_linie)
  select pg_temp.o(), i.id, i.locatie_id, 'gesto', 'AGREGAT', k.n, i.de_la, i.de_la, k.cod, k.nume, k.cat, k.q, k.lei, 11, k.lei, 0, k.tip from horeca.importuri i, (values (1, '7', 'Croasant', 'Patiserie', 10, 90, 'vanzare'), (2, '8', 'Paine', 'Paine', 5, 100, 'vanzare'), (3, '8', 'Paine', 'Paine', -1, -20, 'retur'), (4, '1000', 'Avans 11', 'Avans', 1, 5000, 'vanzare')) k (n, cod, nume, cat, q, lei, tip) where i.organization_id = pg_temp.o();
insert into horeca.gesto_ore values (pg_temp.o(), 'PORUMBESCU', 'azi', '2027-01-12', '2027-01-12', '[{"h":8,"lei":100.5,"bonuri":4},{"h":11,"lei":50,"bonuri":2}]', 150.5, 6, pg_temp.t('2027-01-12 11:55'), pg_temp.t('2027-01-12 11:55')),
  (pg_temp.o(), 'PORUMBESCU', 'perioada', '2026-12-15', '2027-01-11', '[{"h":8,"lei":10,"bonuri":1}]', 10, 1, pg_temp.t('2027-01-12 06:00'), pg_temp.t('2027-01-12 06:00'));
insert into public.incasari_zi (space_id, zi, incasari, bonuri, scris_de) values ('porumbescu', '2027-01-10', 900, 20, pg_temp.u(13)), ('porumbescu', '2027-01-09', 1000.4, 20, pg_temp.u(13)), ('porumbescu', '2027-01-08', 700, 10, pg_temp.u(13)), ('fructus', '2027-01-11', 999, 5, pg_temp.u(13));
create temp table c as select g ->> 'id' id, g from jsonb_array_elements(horeca.cifre_gesto_la(pg_temp.o(), pg_temp.t('2027-01-12 12:00')) -> 'grupe') g; grant select on c to authenticated;
insert into rez select 'azi, până acum, cu ora citirii', (g #>> '{zile,0,lei}')::numeric = 150.5 and g #>> '{zile,0,bonuri}' = '6' and g #>> '{zile,0,medie}' = '25.08' and g #>> '{zile,0,stare}' = 'pana_acum' and (g #>> '{zile,0,la}')::timestamptz = pg_temp.t('2027-01-12 11:55') from c where id = 'PORUMBESCU';
insert into rez select 'azi necitit = lipsă, nu zero', g #>> '{zile,0,stare}' = 'lipsa' and g #>> '{zile,0,lei}' is null from c where id = 'FRUCTUS';
insert into rez select 'totalul spune din câte magazine', g #>> '{zile,0,cu}' = '1' and g #>> '{zile,0,deschise}' = '2' from c where id = 'toate';
insert into rez select 'ziua închisă nu e zero și nu ia suma scrisă de mână', g #>> '{zile,1,stare}' = 'inchis' and g #>> '{zile,1,lei}' is null from c where id = 'FRUCTUS';
insert into rez select 'închis la unul: totalul e întreg', g #>> '{zile,1,stare}' = 'intreaga' and g #>> '{zile,1,cu}' = '1' and g #>> '{zile,1,deschise}' = '1' and (g #>> '{zile,1,lei}')::numeric = 1000 from c where id = 'toate';
insert into rez select 'ziua necitită din Gesto rămâne lipsă în „Cifre”', g #>> '{zile,4,stare}' = 'lipsa' from c where id = 'PORUMBESCU';
insert into rez select '7 zile: suma, zilele și ce lipsește', (g #>> '{sapte,lei}')::numeric = 6000 and g #>> '{sapte,zile}' = '6' and g #>> '{sapte,lipsa}' = '1' from c where id = 'PORUMBESCU';
insert into rez select 'orele de azi', (g #> '{ore,azi,ore}')::jsonb = '[{"h":8,"lei":100.5,"bonuri":4},{"h":11,"lei":50,"bonuri":2}]' from c where id = 'PORUMBESCU';
insert into rez select 'topul: fără avansuri, cu retururile scăzute', g #>> '{produse,0,nume}' = 'Croasant' and (g #>> '{produse,0,lei}')::numeric = 540 and (g #>> '{produse,1,cant}')::numeric = 24 and jsonb_array_length(g -> 'produse') = 2 from c where id = 'PORUMBESCU';
insert into rez select 'diferența față de scrisul de mână: numai cea reală', jsonb_array_length(g -> 'diferente') = 1 and (g #>> '{diferente,0,scris}')::numeric = 900 from c where id = 'PORUMBESCU';
insert into rez select 'datele scrise de mână rămân', count(*) = 4 from public.incasari_zi;
insert into rez select 'unde Gesto lipsește, sursa comună păstrează scrisul de mână', sursa = 'mana' and incasari = 700 from horeca.v_incasari where space_id = 'porumbescu' and zi = '2027-01-08';

-- 4. Bilanțul de seară
insert into rez select 'bilanț: cu ora citirii', public.bilant_text('seara', jsonb_build_object('zi', '2027-01-12', 'locatii', jsonb_build_array(jsonb_build_object('id', 'porumbescu', 'nume', 'P', 'tip', 'magazin', 'incasari', public.incasari_j('porumbescu', '2027-01-12'), 'prezenta', '[]'::jsonb, 'fise', '[]'::jsonb)))) like '%6 bonuri la 11:55%';
insert into rez select 'bilanț: fără citire, nu știm', public.bilant_text('seara', jsonb_build_object('zi', '2027-01-12', 'locatii', jsonb_build_array(jsonb_build_object('id', 'fructus', 'nume', 'F', 'tip', 'magazin', 'incasari', public.incasari_j('fructus', '2027-01-12'), 'prezenta', '[]'::jsonb, 'fise', '[]'::jsonb)))) like '%nu știm%';
insert into rez select 'bilanț: închis', public.bilant_text('seara', jsonb_build_object('zi', '2027-01-11', 'locatii', jsonb_build_array(jsonb_build_object('id', 'fructus', 'nume', 'F', 'tip', 'magazin', 'incasari', null, 'prezenta', '[]'::jsonb, 'fise', '[]'::jsonb)))) like 'F: închis';

insert into rez select 'rezumatul de seară nu mai cere încasări', coalesce(pg_get_functiondef(to_regproc('public.rezumat_linii')) not like '%nescrise%', true);

-- 5. Notele zilei
insert into public.nota_zilei (space_id, zi, text, scris_de, scris_la) values ('porumbescu', (now() at time zone 'Europe/Bucharest')::date - 1, 'Notă inventată unu', pg_temp.u(13), now() - interval '1 day'), ('fructus', (now() at time zone 'Europe/Bucharest')::date - 2, 'Notă inventată doi', pg_temp.u(13), now() - interval '2 days'), ('fructus', (now() at time zone 'Europe/Bucharest')::date - 60, 'Veche', pg_temp.u(13), now() - interval '60 days');
insert into public.courses (id, title, published, is_common) overriding system value values (9001, 'Curs inventat', true, true); insert into public.lessons (id, course_id, title) overriding system value values (9001, 9001, 'Lecția unu'), (9002, 9001, 'Lecția doi');
select pg_temp.eu(11); set local role authenticated;
insert into rez select 'două note necitite, cea nouă întâi', jsonb_array_length(n) = 2 and n #>> '{0,text}' = 'Notă inventată unu' from public.note_conducere() n;
insert into rez select 'citită', public.nota_citita('porumbescu', (n #>> '{0,zi}')::date, (n #>> '{0,la}')::timestamptz) from public.note_conducere() n;
insert into rez select 'rămâne una', jsonb_array_length(public.note_conducere()) = 1; insert into rez select 'lista le are pe toate', jsonb_array_length(public.note_conducere(true)) = 3;
insert into rez select 'conducerea vede „Cifre”', public.cifre_gesto() ? 'grupe';
reset role; select pg_temp.eu(14); set local role authenticated; insert into rez select 'celălalt GM le are încă pe amândouă', jsonb_array_length(public.note_conducere()) = 2;
reset role; update public.nota_zilei set text = 'Schimbată', scris_la = clock_timestamp() + interval '1 second' where text = 'Notă inventată unu'; select pg_temp.eu(11); set local role authenticated; insert into rez select 'o notă schimbată este din nou necitită', jsonb_array_length(public.note_conducere()) = 2;

-- 6. Academia
reset role; select pg_temp.eu(12); set local role authenticated;
select public.academie_intrare(); select public.academie_intrare(9001); select public.academie_intrare(9001); select public.academie_intrare(9002); select public.academie_intrare(777777);
insert into public.lesson_progress (user_id, lesson_id) values (pg_temp.u(12), 9001);
insert into rez select 'vânzătorul nu vede ' || f, pg_temp.pica('select ' || f, '42501') from unnest(array['public.cifre_gesto()', 'public.note_conducere()', 'public.academie_conducere()', $q$public.nota_citita('fructus', current_date, now())$q$]) f;
insert into rez select 'nici tabelul: ' || t, pg_temp.pica('select 1 from ' || t, '42501') from unnest(array['public.academie_zile', 'public.note_citite', 'horeca.gesto_ore', 'horeca.v_incasari']) t;
insert into rez values ('încasările nu se mai scriu', pg_temp.pica($q$select public.incasari_pune('porumbescu', current_date, 1, 1, '')$q$, 'P0001'));
reset role; select pg_temp.eu(13); set local role authenticated; insert into rez select 'nici responsabilul nu vede ' || f, pg_temp.pica('select ' || f, '42501') from unnest(array['public.cifre_gesto()', 'public.note_conducere()', 'public.academie_conducere()']) f;
reset role; insert into public.quiz_attempts (user_id, course_id, answers, score, total, passed) values (pg_temp.u(12), 9001, '{1}', 8, 10, true); select pg_temp.eu(11); set local role authenticated;
insert into rez select 'un om, o zi: intrarea, lecția deschisă, cea terminată și testul', jsonb_array_length(a -> 'oameni') = 1 and a #>> '{oameni,0,intrat}' is not null and a #> '{oameni,0,deschise}' = '[{"curs":"Curs inventat","titlu":"Lecția doi"}]' and a #>> '{oameni,0,terminate,0,titlu}' = 'Lecția unu' and a #>> '{oameni,0,teste,0,scor}' = '8' and a ->> 'din' is not null from public.academie_conducere() a;
reset role;
select case when ok then '  bine ' else '  PICAT ' end || test as "Vânzări, note, Academie" from rez where ok is distinct from true;
select count(*) || ' probe, picate: ' || count(*) filter (where ok is distinct from true) from (select * from rez) x;
do $$ begin if exists (select 1 from rez where ok is distinct from true) then raise exception 'probe picate'; end if; end $$;
rollback;
