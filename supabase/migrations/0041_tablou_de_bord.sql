-- 0041 · Tabloul de bord, prima pagină
--
-- Pentru șefi: vânzările (azi, ieri, față de aceeași zi de săptămâna trecută, ultimele 7 zile), oamenii
-- (în tură, lipsă, urmează) și problemele și comenzile (semnalări deschise, comenzi de confirmat sau
-- refuzate, livrările zilei). Conducerea vede toate locațiile; responsabilul, locația în care lucrează.
-- Ceilalți au pe prima pagină tura și orarul lor (din orarul_meu), fără cifre.
-- Se poate rula de mai multe ori. Cere 0037.

create or replace function public.tablou_bord(p_space text default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; ora time := (now() at time zone 'Europe/Bucharest')::time; L text[];
begin
  if not public.vede_echipa() then raise exception 'Tabloul cu cifre e pentru șefi.'; end if;
  select coalesce(array_agg(s.id order by s.type, s.position), '{}') into L from public.spaces s
   where s.type in ('magazin', 'productie') and (p_space is null or s.id = p_space) and public.can_see_space(s.id)
     and (p_space is not null or public.anunta_la(auth.uid(), s.id));
  return jsonb_build_object('azi', azi, 'acum', to_char(ora, 'HH24:MI'),
    'locatii', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'nume', public.nume_loc(s.id), 'tip', s.type,
        'incasari', case when s.type = 'magazin' then public.incasari_j(s.id, azi) end,
        'incasari_ieri', case when s.type = 'magazin' then public.incasari_j(s.id, azi - 1) end,
        'incasari_sapt', case when s.type = 'magazin' then public.incasari_j(s.id, azi - 7) end,
        'incasari_ieri_sapt', case when s.type = 'magazin' then public.incasari_j(s.id, azi - 8) end,
        'in_tura', coalesce((select jsonb_agg(p.full_name order by c.clock_in) from public.clockings c join public.profiles p on p.user_id = c.user_id
            where c.space_id = s.id and c.clock_out is null and c.clock_in > now() - interval '18 hours'), '[]'),
        'lipsesc', coalesce((select jsonb_agg(p.full_name || ' (' || to_char(t.starts, 'HH24:MI') || ')' order by t.starts) from public.shifts t join public.profiles p on p.user_id = t.user_id
            where t.space_id = s.id and t.day = azi and t.starts <= ora and t.ends > ora
              and not exists (select 1 from public.clockings c where c.user_id = t.user_id and (c.clock_in at time zone 'Europe/Bucharest')::date = azi)), '[]'),
        'urmeaza', coalesce((select jsonb_agg(p.full_name || ' ' || to_char(t.starts, 'HH24:MI') order by t.starts) from public.shifts t join public.profiles p on p.user_id = t.user_id
            where t.space_id = s.id and t.day = azi and t.starts > ora), '[]'),
        'semnalari', (select jsonb_build_object('deschise', count(*), 'urgente', count(*) filter (where g.urgent)) from public.semnalari g
            where g.space_id = s.id and not g.privata and g.status in ('deschisa', 'in_lucru')),
        'comenzi', (select jsonb_build_object('de_confirmat', count(*) filter (where l.stare = 'noua'),
              'refuzate', count(*) filter (where l.stare = 'refuzata' and (l.raspuns_la at time zone 'Europe/Bucharest')::date = azi))
            from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id where c.space_id = s.id and c.stare = 'trimisa' and c.zi >= azi),
        'livrari', (select jsonb_build_object('toate', count(*), 'livrate', count(*) filter (where v.stare = 'livrat'), 'probleme', count(*) filter (where v.stare = 'problema'))
            from public.livrari v where v.space_id = s.id and v.zi = azi and v.stare <> 'anulata')) order by s.type, s.position)
      from public.spaces s where s.id = any (L)), '[]'),
    -- comenzile fără locație (B2B), doar când se văd toate locațiile
    'b2b_de_confirmat', case when p_space is null then (select count(*) from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id
        where c.space_id is null and c.stare = 'trimisa' and c.zi >= azi and l.stare = 'noua') end,
    'zile', (select jsonb_agg(jsonb_build_object('zi', z.zi, 'incasari', (select sum(i.incasari) from public.incasari_zi i where i.zi = z.zi and i.space_id = any (L)),
          'bonuri', (select sum(i.bonuri) from public.incasari_zi i where i.zi = z.zi and i.space_id = any (L)),
          'magazine', (select count(*) from public.incasari_zi i where i.zi = z.zi and i.space_id = any (L))) order by z.zi)
      from (select (azi - d)::date as zi from generate_series(0, 6) d) z));
end $$;
revoke all on function public.tablou_bord(text) from public, anon;
grant execute on function public.tablou_bord(text) to authenticated;

notify pgrst, 'reload schema';
