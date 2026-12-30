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
select pg_temp.eu('e2');
select pg_temp.refuz(pg_temp.com('{}'),'fără total','Scrie totalul'); select pg_temp.refuz(pg_temp.com('{"total":200}'),'fără avans','minim este 40,00 lei. Mai trebuie 40,00');
select pg_temp.refuz(pg_temp.com('{"total":200,"avans":39.99}'),'un ban sub minim','Mai trebuie 0,01'); select pg_temp.refuz(pg_temp.com('{"total":200,"avans":2000}'),'avans peste total','mai mare'); select pg_temp.refuz(pg_temp.com('{"total":0,"avans":0}'),'total zero','.');
reset role; select pg_temp.egal((select count(*)::text from public.cmd_comenzi where client_nume='Om Exemplu'),'0','comanda refuzată nu ajunge la secții'); select pg_temp.eu('e2');
do $$ begin execute pg_temp.com('{"total":200,"avans":40}'); end $$;
select pg_temp.egal(pg_temp.c()->>'total','200.00','comanda cu avans minim pleacă, cu totalul ei'); select pg_temp.egal((public.cmd_zi((now() at time zone 'Europe/Bucharest')::date + 2)->>'avans_pct')::numeric::int::text,'20','procentul ajunge la pagină');
select set_config('t.id',pg_temp.c()->>'id',true) is not null, set_config('t.l',pg_temp.c()->'linii'->0->>'id',true) is not null;
create or replace function pg_temp.ed(x jsonb) returns text language sql as $$ select pg_temp.com(jsonb_build_object('id',current_setting('t.id'),'linii',jsonb_build_array(jsonb_build_object('id',current_setting('t.l'),'produs_nume','Tort exemplu','sectie','cofetarie','cantitate',2,'unitate','kg'))) || x) $$;
select pg_temp.refuz(pg_temp.ed('{"total":300,"avans":40}'),'totalul crește: se cere diferența','minim este 60,00 lei. Mai trebuie 20,00');
do $$ begin execute pg_temp.ed('{"total":300,"avans":60}'); execute pg_temp.ed('{"total":300,"avans":60}'); end $$;
select pg_temp.egal((pg_temp.c()->'avans_scris'->>'de' is not null and pg_temp.c()->'avans_scris'->>'la' is not null)::text,'true','se vede cine și când'); select pg_temp.refuz('select * from public.cmd_avans_urme','urma direct din tabel','permission denied');
reset role; select pg_temp.egal((select string_agg(total||'/'||avans||'/'||(de='00000000-0000-0000-0000-0000000000e2'),' ' order by id) from public.cmd_avans_urme where comanda_id=current_setting('t.id')::bigint),'200.00/40.00/true 300.00/60.00/true','urma are fiecare schimbare, o singură dată');
select pg_temp.refuz('update public.cmd_setari set avans_client_pct = 10','minim sub 20% în setări','violates'); select pg_temp.eu('a1');
select pg_temp.egal((select count(*)::text from jsonb_array_elements(public.cmd_zi((now() at time zone 'Europe/Bucharest')::date + 2)->'comenzi') x where x->>'total' is not null),'0','secția nu vede totalul');
select pg_temp.eu('e2'); select public.cmd_anuleaza(current_setting('t.id')::bigint,'Clientul a renunțat'); select pg_temp.egal(pg_temp.c()->>'stare','anulata','anularea merge ca înainte');
do $$ begin perform public.cmd_salveaza(jsonb_build_object('fel','magazin','space_id','porumbescu','zi',(now() at time zone 'Europe/Bucharest')::date + 2,'linii',jsonb_build_array(jsonb_build_object('produs_nume','Pâine exemplu','sectie','brutarie','cantitate',1)))); end $$; select 'ok · comanda magazinului nu cere avans';
rollback;
