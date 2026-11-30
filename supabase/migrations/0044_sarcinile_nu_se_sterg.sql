-- 0044 · Responsabilii nu își pot șterge sarcinile din agendă
--
-- O sarcină proprie a magazinului, odată adăugată, rămâne: o poate șterge doar conducerea (cine vede tot).
-- Responsabilul o poate în continuare programa și bifa. Se poate rula de mai multe ori. Cere 0043.

create or replace function public.agenda_sterge_proprie(p_id bigint)
returns void language plpgsql security definer set search_path = public as $$
declare s public.agenda_sarcini;
begin
  if not public.sees_all() then raise exception 'Sarcinile din agendă le șterge doar conducerea.'; end if;
  select * into s from public.agenda_sarcini where id = p_id and space_id is not null;
  if not found then raise exception 'Doar sarcinile proprii ale unui magazin se șterg de aici; pe celelalte le scoți din agendă.'; end if;
  delete from public.agenda_sarcini where id = p_id;
  if to_regprocedure('public.act(uuid, text, text, text, text, boolean)') is not null then
    perform public.act(auth.uid(), s.space_id, 'plan', 'a șters sarcina magazinului: ' || s.titlu, '#/agenda?s=' || s.space_id);
  end if;
end $$;
revoke all on function public.agenda_sterge_proprie(bigint) from public, anon;
grant execute on function public.agenda_sterge_proprie(bigint) to authenticated;

notify pgrst, 'reload schema';
