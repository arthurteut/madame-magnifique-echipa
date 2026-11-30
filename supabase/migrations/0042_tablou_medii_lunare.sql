-- 0042 · Tabloul de bord: mediile lunii curente față de luna precedentă
--
-- Media zilnică a încasărilor și valoarea medie pe bon, luna asta (până azi) față de toată luna trecută,
-- pe total și pe fiecare magazin. Media zilnică = încasările lunii împărțite la zilele în care s-au scris
-- încasări; valoarea medie pe bon = încasările lunii împărțite la bonurile lunii.
-- Se poate rula de mai multe ori. Cere 0041.

create or replace function public.tablou_luni(p_space text default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; l1 date := date_trunc('month', azi)::date; l0 date := (date_trunc('month', azi) - interval '1 month')::date; L text[];
begin
  if not public.vede_echipa() then raise exception 'Tabloul cu cifre e pentru șefi.'; end if;
  select coalesce(array_agg(s.id order by s.position), '{}') into L from public.spaces s
   where s.type = 'magazin' and (p_space is null or s.id = p_space) and public.can_see_space(s.id)
     and (p_space is not null or public.anunta_la(auth.uid(), s.id));
  return jsonb_build_object('luna', l1, 'luna_trecuta', l0,
    'total', (select jsonb_build_object(
        'acum', jsonb_build_object('incasari', sum(i.incasari) filter (where i.zi >= l1), 'bonuri', sum(i.bonuri) filter (where i.zi >= l1), 'zile', count(distinct i.zi) filter (where i.zi >= l1)),
        'inainte', jsonb_build_object('incasari', sum(i.incasari) filter (where i.zi < l1), 'bonuri', sum(i.bonuri) filter (where i.zi < l1), 'zile', count(distinct i.zi) filter (where i.zi < l1)))
      from public.incasari_zi i where i.space_id = any (L) and i.zi >= l0 and i.zi <= azi),
    'locatii', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'nume', public.nume_loc(s.id),
        'acum', (select jsonb_build_object('incasari', sum(i.incasari), 'bonuri', sum(i.bonuri), 'zile', count(*)) from public.incasari_zi i where i.space_id = s.id and i.zi >= l1 and i.zi <= azi),
        'inainte', (select jsonb_build_object('incasari', sum(i.incasari), 'bonuri', sum(i.bonuri), 'zile', count(*)) from public.incasari_zi i where i.space_id = s.id and i.zi >= l0 and i.zi < l1)) order by s.position)
      from public.spaces s where s.id = any (L)), '[]'));
end $$;
revoke all on function public.tablou_luni(text) from public, anon;
grant execute on function public.tablou_luni(text) to authenticated;

notify pgrst, 'reload schema';
