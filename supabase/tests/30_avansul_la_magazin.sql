-- Probe pentru 0084, cu date inventate. Se rulează ca postgres pe baza locală cu 0001-0070 și 0084; totul se anulează la sfârșit. e2 = vânzător, a1 = patiserie.
\set ON_ERROR_STOP 1
\pset format unaligned
\pset tuples_only on
begin;
create or replace function pg_temp.eu(k text) returns text language plpgsql as $$ begin perform set_config('role','authenticated',true); perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-0000000000'||k,true); perform set_config('request.jwt.claims', json_build_object('sub','00000000-0000-0000-0000-0000000000'||k,'role','authenticated')::text, true); return k; end $$;
create or replace function pg_temp.refuz(q text, ce text, cauta text) returns text language plpgsql as $$ declare e text; begin begin execute q; exception when others then e := sqlerrm; end; if e is null or e !~ cauta then raise exception 'NU A FOST REFUZAT CUM TREBUIE: % (%)', ce, e; end if; return 'ok refuz · ' || ce || ' → ' || e; end $$;
create or replace function pg_temp.egal(a text, b text, ce text) returns text language plpgsql as $$ begin if a is distinct from b then raise exception 'GREȘIT %: așteptat %, primit %', ce, b, a; end if; return 'ok · ' || ce; end $$;
create or replace function pg_temp.com(x jsonb) returns text language sql as $$ select format('select public.cmd_salveaza(%L::jsonb)', jsonb_build_object('fel','client','space_id','porumbescu','zi',(now() at time zone 'Europe/Bucharest')::date + 2,'client_nume','Om Exemplu','telefon','0700','linii',jsonb_build_array(jsonb_build_object('produs_nume','Tort exemplu','sectie','cofetarie','cantitate',1,'unitate','kg'))) || x) $$;
insert into public.profile_spaces(user_id,space_id) values ('00000000-0000-0000-0000-0000000000e2','porumbescu') on conflict do nothing;
create or replace function pg_temp.c() returns jsonb language sql as $$ select x from jsonb_array_elements(public.cmd_zi((now() at time zone 'Europe/Bucharest')::date + 2)->'comenzi') x where x->>'client_nume' = 'Om Exemplu' $$;
create or replace function pg_temp.ed(x jsonb) returns text language sql as $$ select pg_temp.com(jsonb_build_object('id',current_setting('t.id'),'linii',jsonb_build_array(jsonb_build_object('id',current_setting('t.l'),'produs_nume','Tort exemplu','sectie','cofetarie','cantitate',2,'unitate','kg'))) || x) $$;
create or replace function pg_temp.r() returns text language sql as $$ select (pg_temp.c()->'avans_raspuns'->>'luat')||'/'||(pg_temp.c()->'avans_raspuns'->>'motiv') $$;
select pg_temp.eu('e2');
select pg_temp.refuz(pg_temp.com('{"avans_luat":false}'),'Nu, fără motiv','Scrie de ce'); select pg_temp.refuz(pg_temp.com('{"avans_luat":false,"avans_motiv":"  "}'),'Nu, cu motiv gol','Scrie de ce');
savepoint a; do $$ begin execute pg_temp.com('{}'); end $$; select pg_temp.egal(pg_temp.c()->>'stare','trimisa','pagina veche, fără răspuns: comanda pleacă'); select pg_temp.egal(pg_temp.c()->>'avans_raspuns',null,'fără răspuns nu se inventează unul'); rollback to a;
savepoint b; do $$ begin execute pg_temp.com('{"avans_luat":true,"avans_motiv":"nu contează"}'); end $$; select pg_temp.egal(pg_temp.r(),'true/','Da: comanda pleacă, fără motiv'); rollback to b;
do $$ begin execute pg_temp.com('{"avans_luat":false,"avans_motiv":" Client vechi "}'); end $$;
select pg_temp.egal(pg_temp.c()->>'stare','trimisa','Nu, cu motiv: comanda pleacă la fel'); select pg_temp.egal(pg_temp.r(),'false/Client vechi','motivul se păstrează');
select pg_temp.egal((pg_temp.c()->'avans_raspuns'->>'de' is not null and pg_temp.c()->'avans_raspuns'->>'la' is not null)::text,'true','se vede cine și când');
select set_config('t.id',pg_temp.c()->>'id',true) is not null, set_config('t.l',pg_temp.c()->'linii'->0->>'id',true) is not null;
reset role; update public.cmd_comenzi set avans = 50, avans_la = '2026-01-01' where id = current_setting('t.id')::bigint;
select pg_temp.eu('f2'); do $$ begin execute pg_temp.ed('{}'); end $$; reset role;
select pg_temp.egal((select avans_luat||'/'||avans_motiv||'/'||avans||'/'||(avans_de='00000000-0000-0000-0000-0000000000e2')||'/'||(avans_la='2026-01-01') from public.cmd_comenzi where id=current_setting('t.id')::bigint),'false/Client vechi/50/true/true','cantitatea schimbată de altcineva: răspunsul, suma veche și numele rămân');
select pg_temp.eu('f2'); do $$ begin execute pg_temp.ed('{"avans_luat":true}'); end $$; reset role;
select pg_temp.egal((select avans_luat||'/'||avans_motiv||'/'||(avans_de='00000000-0000-0000-0000-0000000000f2')||'/'||(avans_la='2026-01-01') from public.cmd_comenzi where id=current_setting('t.id')::bigint),'true//true/false','răspuns schimbat: cine și când se schimbă, motivul cade');
select pg_temp.eu('a1'); select pg_temp.egal((select count(*)::text from jsonb_array_elements(public.cmd_zi((now() at time zone 'Europe/Bucharest')::date + 2)->'comenzi') x where x->>'avans_raspuns' is not null),'0','secția nu vede răspunsul');
select pg_temp.eu('e2'); select public.cmd_anuleaza(current_setting('t.id')::bigint,'Clientul a renunțat'); select pg_temp.egal(pg_temp.c()->>'stare','anulata','anularea merge ca înainte');
do $$ begin perform public.cmd_salveaza(jsonb_build_object('fel','magazin','space_id','porumbescu','avans_luat',false,'zi',(now() at time zone 'Europe/Bucharest')::date + 2,'linii',jsonb_build_array(jsonb_build_object('produs_nume','Pâine exemplu','sectie','brutarie','cantitate',1)))); end $$; select 'ok · comanda magazinului nu are întrebarea';
rollback;
