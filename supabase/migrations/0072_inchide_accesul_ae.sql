-- 0072: rolul AE nu mai este rol de conducere: fără bonusuri, încasări, conturi, roluri și parametrii P&L. Comenzile, livrările și evenimentele rămân.
-- Aplicată pe baza live la 30.12.2026, cu aprobarea proprietarului (în istoric: inchide_accesul_ae). Nu se rulează a doua oară.
begin;
-- 1. AE nu mai e rol de conducere: pierde bonusurile, încasările, conturile, rolurile și deciziile GM. Comenzile, livrările și evenimentele rămân (AE în cmd_birou, CB2B în evenimente_sef).
update public.roles set is_admin = false, sees_all = false where code = 'AE';
-- 2. Rolul AE nu mai aduce acces de „finance” în horeca (acum citește și poate schimba parametrii și liniile P&L).
do $$ declare d text := pg_get_functiondef('public.pontaj_sincron_acces()'::regprocedure); n text := replace(d, $q$when p.role_code in ('AE','EC') then 'finance'$q$, $q$when p.role_code = 'EC' then 'finance'$q$);
begin if n = d then raise exception 'pontaj_sincron_acces s-a schimbat; verifică de mână.'; end if; execute n; end $$;
update horeca.organization_members m set activ = false from public.profiles p where p.user_id = m.user_id and p.role_code = 'AE';
-- 3. Plasă de siguranță: un rol cu P&L zero nu poate redeveni rol de conducere din greșeală.
alter table public.roles add constraint roles_fara_cifre check (code not in ('AE','CB2B') or not (is_admin or sees_all));
commit;
