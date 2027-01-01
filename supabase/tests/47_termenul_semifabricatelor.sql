-- Termenul semifabricatelor (0104), cu nume inventate. La sfârșit totul se dă înapoi.
\set ON_ERROR_STOP 1
\pset format unaligned
\pset tuples_only on
begin;
set local session_replication_role = replica;
insert into auth.users(id,email) values ('00000000-0000-0000-0000-000000000191','t@x');
insert into public.profiles(user_id,username,full_name,role_code) values ('00000000-0000-0000-0000-000000000191','sef.termen','Om Termen','SP');
set local session_replication_role = origin;
insert into public.cmd_sectii_oameni(user_id,sectie) values ('00000000-0000-0000-0000-000000000191','patiserie');
insert into public.prod_semi(cod,nume,sectie,fel,unitate_stoc,termen_zile) values ('t-cu','Proba cu termen','patiserie','aluat','kg',2), ('t-fara','Proba fără termen','patiserie','aluat','kg',null);
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000191","role":"authenticated"}',true), set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000191',true), set_config('role','authenticated',true);
do $$ declare j jsonb; begin
  select jsonb_object_agg(x->>'cod', x->'termen_zile') into j from jsonb_array_elements(public.fabrica_ecran('patiserie')->'semifabricate') x where x->>'cod' like 't-%';
  if j is distinct from '{"t-cu": 2, "t-fara": null}'::jsonb then raise exception 'GREȘIT: %', j; end if; raise notice 'ok · termenul se citește, iar cel lipsă rămâne gol';
end $$;
reset role;
do $$ begin begin update public.prod_semi set termen_zile = 0 where cod = 't-cu'; exception when check_violation then raise notice 'ok refuz · termen de 0 zile'; return; end; raise exception 'GREȘIT: 0 zile a trecut'; end $$;
rollback;
