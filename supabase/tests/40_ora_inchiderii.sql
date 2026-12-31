-- Ora închiderii de azi (0101): excepția zilei are întâietate, apoi programul obișnuit; cine nu închide nu o primește. Totul se dă înapoi.
-- Rulează pe o bază cu un magazin pornit la închidere și un om care îl poate închide azi. Ultimul rând: „TOATE PROBELE AU TRECUT”.
\set ON_ERROR_STOP 1
begin;
do $p$ declare azi date := (now() at time zone 'Europe/Bucharest')::date; l record; om uuid; t time; begin
  select x.organization_id o, x.id, x.portal_space_id s into strict l from horeca.locatii x join horeca.casa_setari c on c.organization_id = x.organization_id and c.locatie_id = x.id where c.activ_de is not null order by 2 limit 1;
  select p.user_id into strict om from public.profiles p where p.role_code = 'RL' and p.space_id = l.s limit 1;
  update horeca.zile_program set inchide = '16:00', stare = 'deschis' where organization_id = l.o and locatie_id = l.id and zi = azi;
  if not found then insert into horeca.zile_program (organization_id, zi, locatie_id, stare, motiv, inchide) values (l.o, azi, l.id, 'deschis', 'probă', '16:00'); end if;
  if public.inchidere_ora(l.s) is not null then raise exception 'GREȘIT: fără cont nu se spune ora'; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', om, 'role', 'authenticated')::text, true), set_config('request.jwt.claim.sub', om::text, true);
  t := public.inchidere_ora(l.s); if t is distinct from '16:00' then raise exception 'GREȘIT: excepția zilei, primit %', t; end if;
  update horeca.zile_program set inchide = null where organization_id = l.o and locatie_id = l.id and zi = azi; t := public.inchidere_ora(l.s);
  if t is distinct from (select h.closes from public.space_hours h where h.space_id = l.s and h.weekday = extract(isodow from azi)) then raise exception 'GREȘIT: programul obișnuit, primit %', t; end if;
  if has_function_privilege('anon', 'public.inchidere_ora(text)', 'execute') then raise exception 'GREȘIT: anon'; end if;
end $p$;
select 'TOATE PROBELE AU TRECUT';
rollback;
