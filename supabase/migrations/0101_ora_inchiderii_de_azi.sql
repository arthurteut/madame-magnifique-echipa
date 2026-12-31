-- 0101: ora la care se închide magazinul azi, pentru rândul „Închiderea zilei” de pe „Acum”. Aplicată pe live la 31.12.2026.
-- Până acum rândul ținea cont numai de programul obișnuit: la 31.12.2026, cu închidere la 16:00, apărea abia la 17:00.
-- Nu schimbă nicio tabelă și nicio funcție existentă. Programul zilei vine din cmag_program (excepția zilei, apoi programul obișnuit).
-- Întoarcere: supabase/revenire/0101_inapoi.sql. Fără funcția aceasta, pagina rămâne la programul obișnuit.
begin;
create function public.inchidere_ora(p_space text) returns time language sql stable security definer set search_path to '' as $f$
  select o.inchide from public.cmag_program(p_space, (now() at time zone 'Europe/Bucharest')::date) o where horeca.casa_drept(p_space) is not null $f$;
revoke all on function public.inchidere_ora(text) from public, anon;
grant execute on function public.inchidere_ora(text) to authenticated;
commit;
