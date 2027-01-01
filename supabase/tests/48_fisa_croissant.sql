-- Fișa aluatului de croissant (0105): o citește cine are jurnalul, nu o scrie nimeni din pagină, iar termenul vine din prod_semi. Rulează după 0104 și 0105; se întoarce singură.
begin;
create temp table rez (test text, ok boolean); grant all on rez to authenticated;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000c1', 'fisa.c1@x'), ('00000000-0000-0000-0000-0000000000c3', 'fisa.c3@x') on conflict do nothing;
insert into public.profiles (user_id, username, full_name, role_code) values ('00000000-0000-0000-0000-0000000000c1', 'fisa.c1', 'Șef Demo', 'SP'), ('00000000-0000-0000-0000-0000000000c3', 'fisa.c3', 'Vânzare Demo', 'V') on conflict do nothing;
insert into public.prod_semi (cod, nume, termen_zile) values ('proba-formate', 'Formate de probă', 4), ('proba-gol', 'Fără termen', null);
insert into public.croissant_fise (id, nume, activa, data) values ('proba', 'Fișă de probă', true, '{"marimi": [{"id": "S", "nume": "S", "cantitati": {"flourWeight": "1000"}}], "repere": {"scosZi": {"semi": "proba-formate"}, "x": {"semi": "proba-gol"}, "tempAmbient": {"max": 23}}}');
create function pg_temp.ca(k text) returns void language sql as $$ select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000000' || k, 'role', 'authenticated')::text, true), set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000' || k, true) $$;
set local role authenticated;
select pg_temp.ca('c1');
insert into rez select 'șeful de secție citește fișa', exists (select 1 from jsonb_array_elements(public.batch_fise()) f where f ->> 'id' = 'proba');
insert into rez select 'termenul vine din prod_semi, gol rămâne gol', (select f -> 'termene' from jsonb_array_elements(public.batch_fise()) f where f ->> 'id' = 'proba') = '{"scosZi": 4, "x": null}';
do $$ begin perform 1 from public.croissant_fise; insert into rez values ('tabela nu se citește direct', false); exception when insufficient_privilege then insert into rez values ('tabela nu se citește direct', true); end $$;
do $$ begin update public.croissant_fise set nume = 'x'; insert into rez values ('fișa nu se scrie din pagină', false); exception when insufficient_privilege then insert into rez values ('fișa nu se scrie din pagină', true); end $$;
select pg_temp.ca('c3');
do $$ begin perform public.batch_fise(); insert into rez values ('vânzarea nu vede rețeta', false); exception when insufficient_privilege then insert into rez values ('vânzarea nu vede rețeta', true); end $$;
reset role;
select case when ok then 'PASS' else 'FAIL' end, test from rez;
rollback;
