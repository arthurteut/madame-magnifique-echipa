-- 0055 · De ce existăm și la ce nu facem rabat: o dată fiecăruia, la prima intrare
--
-- Ține minte, pe cont (nu pe telefon), cine a văzut ecranul cu viziunea, felul de lucru și valorile.
-- Fără această migrare, pagina ține minte doar pe telefonul sau calculatorul de pe care a fost văzut.

create table if not exists public.valori_vazute (
  user_id uuid primary key references public.profiles (user_id) on delete cascade,
  la      timestamptz not null default now()
);
alter table public.valori_vazute enable row level security;   -- doar prin funcția de mai jos

-- Le-am văzut deja? Cu p_marcheaza = true notează că le-am văzut acum.
create or replace function public.valori_vazute(p_marcheaza boolean default false)
returns boolean language plpgsql security definer set search_path = public as $$
declare eu uuid := auth.uid(); deja boolean;
begin
  if not public.is_member() then return true; end if;
  deja := exists (select 1 from public.valori_vazute where user_id = eu);
  if p_marcheaza and not deja then insert into public.valori_vazute (user_id) values (eu) on conflict do nothing; end if;
  return deja;
end $$;
revoke all on function public.valori_vazute(boolean) from public, anon;
grant execute on function public.valori_vazute(boolean) to authenticated;
