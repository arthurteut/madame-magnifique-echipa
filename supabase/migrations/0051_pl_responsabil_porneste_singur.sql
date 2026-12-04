-- 0051 · P&L-ul responsabilului pornește singur
--
-- Până acum responsabilul avea în ce scrie doar după ce conducerea împărțea P&L-ul firmei în patru.
-- De acum, la prima deschidere a paginii, P&L-ul lui (magazinul lui sau B2B) se creează singur, pe anul în curs
-- și pe anul lunii încheiate. Conducerea nu trebuie să facă nimic înainte.
-- Tot aici: magazinul unui responsabil se alege mai sigur când nu are rând în raspunde_de.

create or replace function public.pl_bucatile_omului(u uuid)
returns setof text language sql stable security definer set search_path = public as $$
  select 'b2b' where exists (select 1 from public.rolurile_omului(u) r where r = 'CB2B')
  union
  select s.id from public.spaces s
  where s.type = 'magazin' and exists (select 1 from public.rolurile_omului(u) r where r = 'RL')
    and case
      -- 1. magazinele de care răspunde, dacă sunt trecute
      when exists (select 1 from public.raspunde_de d where d.user_id = u) then exists (select 1 from public.raspunde_de d where d.user_id = u and d.space_id = s.id)
      -- 2. singurul magazin la care are acces
      when (select count(*) from public.profile_spaces ps join public.spaces m on m.id = ps.space_id and m.type = 'magazin' where ps.user_id = u) = 1
        then exists (select 1 from public.profile_spaces ps where ps.user_id = u and ps.space_id = s.id)
      -- 3. magazinul în care a lucrat cel mai des în ultimele 60 de zile
      else s.id = (select c.space_id from public.clockings c join public.spaces m on m.id = c.space_id and m.type = 'magazin'
                   where c.user_id = u and c.clock_in > now() - interval '60 days' group by c.space_id order by count(*) desc, c.space_id limit 1)
    end
$$;
revoke all on function public.pl_bucatile_omului(uuid) from public, anon, authenticated;

-- Creează, dacă lipsesc, P&L-urile omului pe anul în curs și pe anul lunii încheiate.
create or replace function public.pl_asigura(u uuid)
returns void language plpgsql security definer set search_path = public as $$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; bk text; an int; nume text; baza jsonb;
begin
  for bk in select public.pl_bucatile_omului(u) loop
    nume := case when bk = 'b2b' then 'B2B' else (select name from public.spaces where id = bk) end;
    for an in select distinct y from (values (extract(year from azi)::int), (extract(year from azi - interval '1 month')::int)) v (y) loop
      if not exists (select 1 from public.pl_books b where b.year = an and b.settings ->> 'bucata' = bk) then
        -- cotele și țintele se iau de la un P&L existent din același an, dacă e vreunul
        select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) into baza from jsonb_each(coalesce((select settings from public.pl_books where year = an order by (settings ? 'bucata') desc, id limit 1), '{}'::jsonb)) e (k, v) where jsonb_typeof(v) = 'number';
        if exists (select 1 from public.pl_books b where b.year = an and lower(b.name) = lower(nume)) then
          update public.pl_books b set settings = b.settings || jsonb_build_object('bucata', bk) where b.year = an and lower(b.name) = lower(nume);
        else
          insert into public.pl_books (name, year, settings) values (nume, an, coalesce(baza, '{}'::jsonb) || jsonb_build_object('bucata', bk));
        end if;
      end if;
    end loop;
  end loop;
end $$;
revoke all on function public.pl_asigura(uuid) from public, anon, authenticated;

-- Pentru toți responsabilii, înainte de sarcina de pe 1 (o cheamă pg_cron).
create or replace function public.pl_asigura_toti()
returns void language plpgsql security definer set search_path = public as $$
declare r record;
begin
  for r in select p.user_id from public.profiles p where p.active and exists (select 1 from public.pl_bucatile_omului(p.user_id)) loop perform public.pl_asigura(r.user_id); end loop;
end $$;
revoke all on function public.pl_asigura_toti() from public, anon, authenticated;

create or replace function public.pl_meu()
returns jsonb language plpgsql security definer set search_path = public as $$
declare eu uuid := auth.uid();
begin
  if not public.is_member() then raise exception 'Nu ai acces.'; end if;
  perform public.pl_asigura(eu);
  return jsonb_build_object(
    'bucati', coalesce((select jsonb_agg(x) from public.pl_bucatile_omului(eu) x), '[]'::jsonb),
    'carti', coalesce((select jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'year', b.year, 'position', b.position,
        'settings', (select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) from jsonb_each(b.settings) e (k, v) where jsonb_typeof(v) = 'number' or k = 'bucata')) order by b.year desc, b.position, b.name)
      from public.pl_books b where b.settings ->> 'bucata' in (select public.pl_bucatile_omului(eu))), '[]'::jsonb),
    'luni', '[]'::jsonb);
end $$;
revoke all on function public.pl_meu() from public, anon;
grant execute on function public.pl_meu() to authenticated;

do $$ begin
  perform cron.unschedule('pl-evidenta') where exists (select 1 from cron.job where jobname = 'pl-evidenta');
  perform cron.schedule('pl-evidenta', '*/15 * * * *', 'select public.pl_asigura_toti(); select public.pl_evidenta_mementouri()');
exception when undefined_table or undefined_function or invalid_schema_name then
  raise notice 'pg_cron nu e disponibil: mementourile de P&L nu pleacă singure';
end $$;
