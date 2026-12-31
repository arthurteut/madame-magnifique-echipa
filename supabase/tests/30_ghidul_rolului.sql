-- Ghidul rolului meu (0078): omul potrivit pentru locul și secția mea, roluri unite, cine citește, cine editează.
-- Rulează după 0057–0070, 0078 și 0089, pe o bază de probă. Oameni și texte inventate; totul se dă înapoi la final.
\set ON_ERROR_STOP 1
\pset format unaligned
\pset tuples_only on
begin;
set local session_replication_role = replica;
create temp table r(n serial, ce text, ok boolean, vazut text); grant all on r to public; grant all on sequence r_n_seq to public;
create function pg_temp.v(ce text, a text, b text) returns void language sql as $$ insert into r(ce, ok, vazut) values (ce, a is not distinct from b, a) $$;
create function pg_temp.eu(k text) returns void language plpgsql as $$ declare u uuid; begin reset role; select user_id into strict u from public.profiles where username = k; perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true), set_config('request.jwt.claim.sub', u::text, true), set_config('role', 'authenticated', true); end $$;
create function pg_temp.nu(ce text, q text) returns void language plpgsql as $$ declare e text; begin begin execute q; exception when others then e := sqlerrm; end; insert into r(ce, ok, vazut) values ('refuz: ' || ce, e is not null, e); end $$;
create function pg_temp.cui(t text) returns text language sql as $$ select string_agg(o->>'nume' || coalesce(' @' || nullif(o->>'loc', ''), ''), ', ' order by o->>'nume') from jsonb_array_elements(public.ghidul_meu()->'anunt') a, jsonb_array_elements(a->'oameni') o where a->>'daca' = t $$;
insert into public.roles(code, name, position) select * from (values ('GM', 'Conducere', 1), ('AE', 'Asistent executiv', 2), ('DP', 'Coordonator', 3), ('SP', 'Șef de secție', 4), ('LOG', 'Logistică', 6), ('RL', 'Responsabil', 7), ('V', 'Vânzător', 8), ('BAR', 'Barista', 9), ('PP + B', 'Artizan', 10), ('PBR', 'Brutărie', 16)) v(c, n, p) on conflict (code) do nothing;
insert into public.spaces(id, name, type, title) values ('porumbescu', 'Porumbescu', 'magazin', ''), ('fructus', 'Fructus', 'magazin', '') on conflict do nothing;
update public.profiles set active = false;
insert into auth.users(id, email) select ('00000000-0000-0000-0000-0000000078' || lpad(n::text, 2, '0'))::uuid, 't78.' || n || '@x' from generate_series(1, 11) n;
insert into public.profiles(user_id, username, full_name, role_code) select ('00000000-0000-0000-0000-0000000078' || lpad(n::text, 2, '0'))::uuid, u, f, c from (values (1, 't.gm1', 'Gm Unu', 'GM'), (2, 't.gm2', 'Gm Doi', 'GM'), (3, 't.ae', 'Birou', 'AE'), (4, 't.rlp', 'Rl P', 'RL'), (5, 't.rlf', 'Rl F', 'RL'), (6, 't.v1', 'V Unu', 'V'), (7, 't.v2', 'V Doi', 'V'), (8, 't.pp', 'Artizan', 'PP + B'), (9, 't.sp', 'Sef Brutarie', 'SP'), (10, 't.pbr', 'Brutar', 'PBR'), (11, 't.log', 'Sofer', 'LOG')) v(n, u, f, c);
insert into public.profile_roles select user_id, x from public.profiles, unnest(array['V', 'BAR']) x where username like 't.rl_';
insert into public.profile_roles select user_id, 'DP' from public.profiles where username = 't.sp';
insert into public.raspunde_de select user_id, s from public.profiles, (values ('t.rlp', 'porumbescu'), ('t.rlf', 'fructus')) v(k, s) where username = k;
insert into public.profile_spaces select user_id, space_id from public.raspunde_de where user_id::text like '%000078__' on conflict do nothing;
insert into public.cmd_sectii_oameni(sectie, user_id) select 'brutarie', user_id from public.profiles where username = 't.sp';
insert into public.shifts(user_id, space_id, day, starts, ends) select user_id, s, (now() at time zone 'Europe/Bucharest')::date, '06:00', '14:00' from public.profiles, (values ('t.v1', 'porumbescu'), ('t.pp', 'porumbescu'), ('t.v2', 'fructus')) v(k, s) where username = k;
update public.roles set is_admin = true where code = 'LOG';   -- un administrator care nu e conducere
set local session_replication_role = origin;
insert into public.ghid_randuri(rol, fel, cheie, text, cand, cat, verificare, unde, catre, rezerva, urgent) values
  ('V', 'regula', 'regula', 'Regula inventată la vânzare', '', '', '', 'oriunde', '{}', '{GM}', false), ('SP', 'regula', 'regula', 'Regula inventată la secție', '', '', '', 'oriunde', '{}', '{GM}', false),
  ('V', 'fac', 'proba-a', 'Fac o probă', 'zilnic', 'una', 'Done', 'eu', '{}', '{GM}', false), ('RL', 'raspund', 'proba-a', 'Răspund de probă', 'zilnic', 'una', 'Done', 'loc', '{}', '{GM}', false),
  ('V', 'anunt', 'stricat', 'S-a stricat ceva', '', '', '', 'loc', '{RL}', '{GM}', true), ('RL', 'anunt', 'stricat', 'S-a stricat ceva la mine', '', '', '', 'oriunde', '{GM}', '{GM}', true), ('V', 'anunt', 'gol', 'Se golește raftul', '', '', '', 'loc', '{"PP + B"}', '{RL}', false),
  ('PBR', 'anunt', 'lipsa', 'Se termină ceva', '', '', '', 'sectie', '{SP}', '{GM}', false), ('SP', 'anunt', 'cuptor', 'S-a oprit cuptorul', '', '', '', 'oriunde', '{DP}', '{GM}', true), ('GM', 'anunt', 'absent', 'Lipsesc azi', '', '', '', 'oriunde', '{GM}', '{GM}', false);

-- Omul potrivit pentru locul și secția mea
select pg_temp.eu('t.v1'); select pg_temp.v('vânzător la primul magazin', pg_temp.cui('S-a stricat ceva'), 'Rl P @Porumbescu'); select pg_temp.v('artizanul în tură', pg_temp.cui('Se golește raftul'), 'Artizan');
select pg_temp.v('codul rolului, pentru etichete', (public.ghidul_meu()->'coduri')::text || (public.ghidul_meu()->'anunt'->0->'oameni'->0->>'cod'), '["V"]RL');
select pg_temp.eu('t.v2'); select pg_temp.v('fără artizan în tură: rezerva', pg_temp.cui('Se golește raftul'), 'Rl F @Fructus');
reset role; insert into public.clockings(user_id, space_id, clock_in) select user_id, 'porumbescu', now() - interval '1 hour' from public.profiles where username = 't.v2';
select pg_temp.eu('t.v2'); select pg_temp.v('pontajul bate tura', pg_temp.cui('S-a stricat ceva'), 'Rl P @Porumbescu');
select pg_temp.eu('t.pbr'); select pg_temp.v('șeful secției mele', left(pg_temp.cui('Se termină ceva'), 12), 'Sef Brutarie');
select pg_temp.eu('t.gm1'); select pg_temp.v('nu mă trimite la mine', pg_temp.cui('Lipsesc azi'), 'Gm Doi');
-- Roluri unite
select pg_temp.eu('t.sp'); select pg_temp.v('șef și coordonator: urcă la conducere', pg_temp.cui('S-a oprit cuptorul'), 'Gm Doi, Gm Unu');
select pg_temp.eu('t.rlp'); select pg_temp.v('un singur rând pe situație', (select count(*)::text from jsonb_array_elements(public.ghidul_meu()->'anunt') a where a->>'daca' like 'S-a stricat%'), '1'); select pg_temp.v('nu se anunță singur', pg_temp.cui('S-a stricat ceva la mine'), 'Gm Doi, Gm Unu'); select pg_temp.v('răspund de el, nu îl mai văd la „fac”', (public.ghidul_meu()->'fac')::text, '[]');
-- Cine citește, cine editează
select pg_temp.eu('t.v1'); select pg_temp.nu('tabelul, direct', 'select * from public.ghid_randuri'); select pg_temp.nu('istoricul, direct', 'select * from public.ghid_istoric'); select pg_temp.nu('editorul', 'select public.ghid_editor(''V'')'); select pg_temp.nu('ghidul altuia', 'select public.ghid_ca_om(gen_random_uuid())'); select pg_temp.nu('proba', 'select public.ghid_proba(''{"rol":"V"}'')'); select pg_temp.nu('scrierea', 'select public.ghid_salveaza(''{"rol":"V","fel":"fac","text":"Altceva"}'')');
select pg_temp.eu('t.log'); select pg_temp.nu('un administrator fără rolul GM', 'select public.ghid_salveaza(''{"rol":"V","fel":"fac","text":"Altceva"}'')'); select pg_temp.eu('t.ae'); select pg_temp.nu('AE, scrierea', 'select public.ghid_salveaza(''{"rol":"V","fel":"fac","text":"Altceva"}'')'); select pg_temp.nu('AE, proba', 'select public.ghid_proba(''{"rol":"V"}'')');
reset role; set local role anon; select pg_temp.nu('fără cont', 'select public.ghidul_meu()');
-- Editarea
reset role; select set_config('t.id', (select id::text from public.ghid_randuri where rol = 'V' and cheie = 'stricat'), true);
select pg_temp.eu('t.gm1');
select pg_temp.v('proba, nesalvat', p->>'om' || ': ' || (p->'oameni'->0->>'nume'), 'V Doi: Rl P') from (select public.ghid_proba('{"rol":"V","catre":["RL"],"unde":"loc","rezerva":["GM"]}') p) x;
select public.ghid_salveaza(jsonb_build_object('id', current_setting('t.id')::bigint, 'text', 'S-a stricat ceva la pult')); select public.ghid_salveaza(jsonb_build_object('id', current_setting('t.id')::bigint, 'urgent', false));
select pg_temp.nu('al doilea răspunzător', 'select public.ghid_salveaza(''{"rol":"LOG","fel":"raspund","cheie":"PROBA-A","text":"Răspund și eu","cand":"zilnic","cat":"una","verificare":"Done"}'')'); select pg_temp.nu('fără destinatar', 'select public.ghid_salveaza(''{"rol":"LOG","fel":"anunt","text":"Apare ceva"}'')'); select pg_temp.nu('rol inexistent', 'select public.ghid_salveaza(''{"rol":"LOG","fel":"anunt","text":"Apare ceva","catre":["XYZ"]}'')'); select pg_temp.nu('fără când și cât', 'select public.ghid_salveaza(''{"rol":"LOG","fel":"fac","text":"Fac ceva"}'')');
select public.ghid_salveaza(jsonb_build_object('rol', 'LOG', 'fel', 'fac', 'text', 'Fac lucrul ' || n, 'cand', 'zilnic', 'cat', 'unu', 'verificare', 'Done')) from generate_series(1, 5) n; select pg_temp.nu('al șaselea rând', 'select public.ghid_salveaza(''{"rol":"LOG","fel":"fac","text":"Fac al șaselea","cand":"zilnic","cat":"unu","verificare":"Done"}'')');
select public.ghid_salveaza(jsonb_build_object('id', current_setting('t.id')::bigint, 'activ', false)); select pg_temp.eu('t.v1'); select pg_temp.v('scos din ghid', pg_temp.cui('S-a stricat ceva la pult'), null);
select pg_temp.eu('t.gm1'); select public.ghid_salveaza(jsonb_build_object('id', current_setting('t.id')::bigint, 'activ', true)); select pg_temp.eu('t.v1'); select pg_temp.v('pus la loc', pg_temp.cui('S-a stricat ceva la pult'), 'Rl P @Porumbescu');
-- Un singur GM în ghid (0089)
reset role; insert into public.ghid_randuri(rol, fel, cheie, text, cand, cat, verificare) values ('GM', 'raspund', 'pret-proba', 'Prețul inventat', 'zilnic', 'unul', 'Done');
insert into public.ghid_din_umbra(user_id) select user_id from public.profiles where username = 't.gm2';
select pg_temp.eu('t.sp'); select pg_temp.v('conducerea este un singur om', pg_temp.cui('S-a oprit cuptorul'), 'Gm Unu');
select pg_temp.eu('t.gm1'); select pg_temp.v('titularul răspunde', jsonb_array_length(public.ghidul_meu()->'raspund')::text, '1'); select pg_temp.v('când lipsește titularul: omul din umbră', pg_temp.cui('Lipsesc azi'), 'Gm Doi');
select pg_temp.v('editorul nu mai cere hotărâre', (select count(*)::text from jsonb_array_elements_text(public.ghid_editor('GM')->'atentie') x where x like 'Conducerea are%'), '0'); select pg_temp.nu('lista din umbră, direct', 'select * from public.ghid_din_umbra');
select pg_temp.eu('t.gm2'); select pg_temp.v('din umbră: niciun A', (public.ghidul_meu()->'raspund')::text, '[]'); select pg_temp.v('din umbră: poate edita', public.ghid_pot_edita()::text, 'true');
reset role; select pg_temp.v('un singur anunț pe zi, spre ghid', (select count(*) || ' ' || max(url) from public.notifications n join public.profiles p using (user_id) where kind = 'ghid' and username = 't.v1'), '1 #/ghidul-meu'); select pg_temp.v('alt rol nu primește', (select count(*)::text from public.notifications n join public.profiles p using (user_id) where kind = 'ghid' and username = 't.pbr'), '0');
select pg_temp.v('istoricul ține varianta veche', (select inainte->>'text' from public.ghid_istoric where rand_id = current_setting('t.id')::bigint and inainte is not null order by id limit 1), 'S-a stricat ceva'); select pg_temp.nu('ștergerea', 'delete from public.ghid_randuri');
select case when ok then 'ok   ' else 'PICĂ ' end || ce || case when ok then '' else ' → ' || coalesce(vazut, 'null') end from r order by n;
select count(*) filter (where ok) || ' din ' || count(*) from r;
rollback;
