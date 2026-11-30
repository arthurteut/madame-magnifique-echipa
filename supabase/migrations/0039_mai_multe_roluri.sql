-- 0039 · Un om poate avea mai multe roluri
--
-- Fiecare cont are un rol principal (cel din profil) și oricâte roluri în plus (profile_roles).
--   · Rolul principal dă locul în organigramă: cine îi e șef, pe cine conduce, ce notificări de șef primește.
--   · Rolurile în plus aduc responsabilitățile lor: procedurile, task-urile și fișele rolului, cursurile,
--     secțiunile din ghid, locațiile rolului și sarcinile din agendă.
-- Exemplu: responsabilul de locație care lucrează și la vânzare și la bar are rolul principal RL și, în plus, V și BAR.
-- Rolurile de conducere (admin, „vede tot”) nu se pot da ca rol în plus: autoritatea vine doar din rolul principal.
-- Se poate rula de mai multe ori.

create table if not exists public.profile_roles (
  user_id   uuid not null references public.profiles (user_id) on delete cascade,
  role_code text not null,          -- fără cheie străină spre roles: o a doua cale profiles–roles strică funcția admin-users (vezi 0040)
  primary key (user_id, role_code)
);
alter table public.profile_roles enable row level security;
revoke all on public.profile_roles from anon, authenticated;
grant select, insert, delete on public.profile_roles to authenticated;
grant all on public.profile_roles to service_role;
drop policy if exists "rolurile mele; șefii le văd pe ale echipei" on public.profile_roles;
create policy "rolurile mele; șefii le văd pe ale echipei" on public.profile_roles for select to authenticated
  using (user_id = auth.uid() or public.is_admin() or public.vede_echipa());
drop policy if exists "adminul dă rolurile în plus" on public.profile_roles;
create policy "adminul dă rolurile în plus" on public.profile_roles for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Un rol în plus nu poate fi rolul principal al omului și nici un rol de conducere.
create or replace function public.profile_roles_verifica()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from public.roles r where r.code = new.role_code and (r.is_admin or coalesce(r.sees_all, false))) then
    raise exception 'Rolurile de conducere se dau doar ca rol principal.';
  end if;
  if exists (select 1 from public.profiles p where p.user_id = new.user_id and p.role_code = new.role_code) then
    raise exception 'Acesta e deja rolul principal al contului.';
  end if;
  return new;
end $$;
drop trigger if exists profile_roles_verifica on public.profile_roles;
create trigger profile_roles_verifica before insert on public.profile_roles for each row execute function public.profile_roles_verifica();
-- Când rolul principal se schimbă într-unul pe care omul îl avea în plus, dublura dispare.
create or replace function public.profile_roles_curata()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  delete from public.profile_roles where user_id = new.user_id and role_code = new.role_code;
  return new;
end $$;
drop trigger if exists profile_roles_curata on public.profiles;
create trigger profile_roles_curata after update of role_code on public.profiles for each row execute function public.profile_roles_curata();

-- Toate rolurile unui om activ: principalul, apoi cele în plus.
create or replace function public.rolurile_omului(u uuid)
returns setof text language sql stable security definer set search_path = public as $$
  select p.role_code from public.profiles p where p.user_id = u and p.active
  union
  select pr.role_code from public.profile_roles pr join public.profiles p on p.user_id = pr.user_id where pr.user_id = u and p.active
$$;
revoke all on function public.rolurile_omului(uuid) from public, anon, authenticated;
create or replace function public.my_roles()
returns setof text language sql stable security definer set search_path = public as $$
  select public.rolurile_omului(auth.uid())
$$;
revoke all on function public.my_roles() from public, anon;
grant execute on function public.my_roles() to authenticated;

-- Accesul la conținut ține cont de toate rolurile omului.
create or replace function public.can_see_role(r text)
returns boolean language sql stable security definer set search_path = public as $$
  select public.sees_all()
      or r in (select public.my_roles())
      or exists (select 1 from public.role_role_access where viewer_role in (select public.my_roles()) and sees_role = r)
$$;
create or replace function public.can_see_section(s text)
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_admin() or (public.is_member() and exists (
    select 1 from public.role_section_access where role_code in (select public.my_roles()) and section = s))
$$;
create or replace function public.vede_locatia(u uuid, s text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.role_space_access a where a.space_id = s and a.role_code in (select public.rolurile_omului(u)))
     and (not exists (select 1 from public.profile_spaces where user_id = u)
          or exists (select 1 from public.profile_spaces where user_id = u and space_id = s))
$$;

-- Matricea de acces: fiecare își vede rândurile pentru toate rolurile lui.
drop policy if exists "matricea rolului" on public.role_space_access;
create policy "matricea rolului" on public.role_space_access for select to authenticated
  using (public.is_admin() or (public.is_member() and role_code in (select public.my_roles())));
drop policy if exists "matricea rolului" on public.role_section_access;
create policy "matricea rolului" on public.role_section_access for select to authenticated
  using (public.is_admin() or (public.is_member() and role_code in (select public.my_roles())));
drop policy if exists "matricea rolului" on public.role_role_access;
create policy "matricea rolului" on public.role_role_access for select to authenticated
  using (public.is_admin() or (public.is_member() and viewer_role in (select public.my_roles())));

-- Agenda: sarcinile oricăruia dintre rolurile omului.
do $$ begin
  if to_regclass('public.agenda_sarcini') is null then return; end if;
  execute $f$
    create or replace function public.agenda_am()
    returns boolean language sql stable security definer set search_path = public as $b$
      select public.is_member() and exists (select 1 from public.agenda_sarcini where rol in (select public.my_roles()) and activ)
    $b$ $f$;
end $$;

notify pgrst, 'reload schema';
