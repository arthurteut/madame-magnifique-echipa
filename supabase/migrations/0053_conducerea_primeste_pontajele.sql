-- 0053 · Conducerea primește pe loc fiecare clock-in și clock-out
--
-- Din 0038, conducerea nu mai primea rutina una câte una, ci doar în bilanț. Clock-in-urile și clock-out-urile
-- ies din această regulă: ajung pe loc la toți cei care văd tot (GM, AE, ADM…), de la toate locațiile.
-- Restul rutinei (fișe gata, pași nefăcuți, agendă, comenzi obișnuite) rămâne doar în bilanț.

create or replace function public.notificari_conducere()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not public.e_conducere(new.user_id) then return new; end if;
  if new.kind in ('fisa_gata', 'pas_nefacut', 'agenda', 'rezumat', 'comanda')
     or (new.kind = 'orar' and new.url is distinct from '#/tura')
     or (new.kind = 'livrare' and new.title not like 'Problemă%')
     or (new.kind = 'standard' and new.title not like 'Produs sub standard%') then
    return null;
  end if;
  return new;
end $$;
revoke all on function public.notificari_conducere() from public, anon, authenticated;
