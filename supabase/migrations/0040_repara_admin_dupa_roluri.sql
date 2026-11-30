-- 0040 · Repară gestionarea conturilor din Admin după 0039
--
-- Ce s-a stricat: tabela profile_roles lega conturile de roluri printr-o a doua cale. Funcția care
-- gestionează conturile (creare, ștergere, resetare de parolă) citește „rolul contului” și, cu două căi
-- între profiles și roles, nu mai știa pe care s-o aleagă, deci refuza pe toată lumea cu
-- „Doar administratorii pot gestiona conturile”.
-- Reparația: profile_roles nu mai are legătură directă (cheie străină) cu roles; rămâne o singură cale.
-- Corectitudinea o țin triggerele de mai jos. Se poate rula de mai multe ori.

alter table public.profile_roles drop constraint if exists profile_roles_role_code_fkey;

create or replace function public.profile_roles_verifica()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.roles r where r.code = new.role_code) then
    raise exception 'Rolul % nu există.', new.role_code;
  end if;
  if exists (select 1 from public.roles r where r.code = new.role_code and (r.is_admin or coalesce(r.sees_all, false))) then
    raise exception 'Rolurile de conducere se dau doar ca rol principal.';
  end if;
  if exists (select 1 from public.profiles p where p.user_id = new.user_id and p.role_code = new.role_code) then
    raise exception 'Acesta e deja rolul principal al contului.';
  end if;
  return new;
end $$;

-- Un rol redenumit sau șters se oglindește și în rolurile în plus (ce făcea înainte cheia străină).
create or replace function public.profile_roles_dupa_rol()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'DELETE' then delete from public.profile_roles where role_code = old.code; return old; end if;
  if new.code is distinct from old.code then update public.profile_roles set role_code = new.code where role_code = old.code; end if;
  return new;
end $$;
drop trigger if exists profile_roles_dupa_rol on public.roles;
create trigger profile_roles_dupa_rol after update of code or delete on public.roles for each row execute function public.profile_roles_dupa_rol();

notify pgrst, 'reload schema';
