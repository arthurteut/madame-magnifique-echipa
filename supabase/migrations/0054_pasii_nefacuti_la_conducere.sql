-- 0054 · Un pas nefăcut, cu motivul lui, ajunge pe loc și la conducere
--
-- În fișa zilei, „NU” la o întrebare (de exemplu „Marfa ajunsă la magazin”) și „Nu s-a putut face” cer acum motivul.
-- Până aici, un pas nefăcut ajungea la conducere doar în bilanț; dacă îl nota chiar responsabilul magazinului,
-- nu afla nimeni pe loc. De acum ajunge imediat la toți cei care văd tot, cu motivul scris.
-- Restul rutinei (fișe gata, agendă, comenzi obișnuite) rămâne doar în bilanț.

create or replace function public.notificari_conducere()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not public.e_conducere(new.user_id) then return new; end if;
  if new.kind in ('fisa_gata', 'agenda', 'rezumat', 'comanda')
     or (new.kind = 'orar' and new.url is distinct from '#/tura')
     or (new.kind = 'livrare' and new.title not like 'Problemă%')
     or (new.kind = 'standard' and new.title not like 'Produs sub standard%') then
    return null;
  end if;
  return new;
end $$;
revoke all on function public.notificari_conducere() from public, anon, authenticated;
