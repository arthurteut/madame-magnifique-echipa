-- 0048 · P&L-ul fiecărui responsabil
--
-- P&L-ul firmei e împărțit în patru (pl_books.settings.bucata: porumbescu, fructus, dumbravita, b2b).
--   - responsabilul unui magazin (RL) vede P&L-ul magazinului lui; coordonatorul B2B (CB2B) îl vede pe al B2B
--   - o lună se vede doar după ce conducerea o publică; atunci fiecare e anunțat
--   - responsabilii de magazin doar citesc; coordonatorul B2B își poate corecta cifrele, iar conducerea află
-- Tabelele rămân închise (doar GM, AE, EC, ADM): ceilalți trec prin funcțiile de mai jos.

alter table public.pl_months add column if not exists publicat boolean not null default false;
alter table public.pl_months add column if not exists publicat_la timestamptz;

-- Bucata de care răspunde omul: magazinul lui (RL) sau B2B (CB2B). Poate fi mai mult de una.
create or replace function public.pl_bucatile_omului(u uuid)
returns setof text language sql stable security definer set search_path = public as $$
  select 'b2b' where exists (select 1 from public.rolurile_omului(u) r where r = 'CB2B')
  union
  select s.id from public.spaces s
  where s.type = 'magazin' and exists (select 1 from public.rolurile_omului(u) r where r = 'RL')
    and (exists (select 1 from public.raspunde_de d where d.user_id = u and d.space_id = s.id)
         or (not exists (select 1 from public.raspunde_de d where d.user_id = u) and public.locatia_omului(u) = s.id))
$$;
revoke all on function public.pl_bucatile_omului(uuid) from public, anon, authenticated;

-- Ce P&L-uri am și lunile lor publicate. Din setări ies doar cotele și țintele, nu potrivirea conturilor.
create or replace function public.pl_meu()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare eu uuid := auth.uid();
begin
  if not public.is_member() then raise exception 'Nu ai acces.'; end if;
  return jsonb_build_object(
    'carti', coalesce((select jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'year', b.year, 'position', b.position, 'scrie', b.settings ->> 'bucata' = 'b2b',
        'settings', (select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) from jsonb_each(b.settings) e (k, v) where jsonb_typeof(v) = 'number' or k = 'bucata')) order by b.year desc, b.position, b.name)
      from public.pl_books b where b.settings ->> 'bucata' in (select public.pl_bucatile_omului(eu))), '[]'::jsonb),
    'luni', coalesce((select jsonb_agg(jsonb_build_object('book_id', m.book_id, 'month', m.month, 'data', m.data, 'note', m.note, 'publicat', true, 'updated_at', m.updated_at) order by m.book_id, m.month)
      from public.pl_months m join public.pl_books b on b.id = m.book_id
      where m.publicat and b.settings ->> 'bucata' in (select public.pl_bucatile_omului(eu))), '[]'::jsonb));
end $$;
revoke all on function public.pl_meu() from public, anon;
grant execute on function public.pl_meu() to authenticated;

-- Coordonatorul B2B își corectează luna (doar una publicată). Se schimbă numai sumele; urmele importului rămân,
-- iar liniile atinse se țin minte în _manual. Conducerea e anunțată o dată pe zi pentru fiecare lună.
create or replace function public.pl_meu_scrie(p_book bigint, p_month int, p_data jsonb, p_note text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare eu uuid := auth.uid(); b public.pl_books; m public.pl_months; nou jsonb; atinse text[]; luna text;
begin
  select * into b from public.pl_books where id = p_book;
  if not found or b.settings ->> 'bucata' is distinct from 'b2b' or not exists (select 1 from public.pl_bucatile_omului(eu) x where x = 'b2b') then
    raise exception 'Poți schimba doar P&L-ul B2B.'; end if;
  select * into m from public.pl_months where book_id = p_book and month = p_month for update;
  if not found or not m.publicat then raise exception 'Luna nu e încă publicată.'; end if;
  if jsonb_typeof(coalesce(p_data, '{}'::jsonb)) <> 'object' then raise exception 'Date greșite.'; end if;
  -- doar sume (numere) pe chei fără „_”
  select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) into nou from jsonb_each(p_data) e (k, v) where left(k, 1) <> '_' and jsonb_typeof(v) = 'number';
  select coalesce(array_agg(distinct k), '{}') into atinse from (
    select k from jsonb_each(nou) e (k, v) where (m.data -> k) is distinct from v
    union select k from jsonb_each(m.data) e (k, v) where left(k, 1) <> '_' and not nou ? k) x;
  if coalesce(array_length(atinse, 1), 0) = 0 and coalesce(p_note, '') = m.note then return m.data; end if;
  nou := (select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) from jsonb_each(m.data) e (k, v) where left(k, 1) = '_') || nou;
  if array_length(atinse, 1) > 0 then
    nou := nou || jsonb_build_object('_manual', jsonb_build_object('la', now(), 'de', (select full_name from public.profiles where user_id = eu),
      'chei', (select to_jsonb(array_agg(distinct x)) from unnest(atinse || coalesce(array(select jsonb_array_elements_text(m.data -> '_manual' -> 'chei')), '{}')) x)));
  end if;
  update public.pl_months set data = nou, note = coalesce(p_note, ''), updated_at = now(), updated_by = eu where book_id = p_book and month = p_month;
  luna := (array['ianuarie','februarie','martie','aprilie','mai','iunie','iulie','august','septembrie','octombrie','noiembrie','decembrie'])[p_month] || ' ' || b.year;
  if array_length(atinse, 1) > 0 then
    perform public.act(eu, null, 'pl', 'a schimbat P&L-ul B2B pe ' || luna || ' (' || array_length(atinse, 1) || case when array_length(atinse, 1) = 1 then ' linie)' else ' linii)' end, '#/pl?b=' || p_book || '&tab=luna&m=' || p_month, true);
    if public.o_data('pl:b2b:' || p_book || ':' || p_month || ':' || (now() at time zone 'Europe/Bucharest')::date) then
      perform public.anunta_conducerea(eu, 'P&L B2B schimbat de mână: ' || luna, (select full_name from public.profiles where user_id = eu) || ' a corectat cifre în P&L-ul B2B. Liniile schimbate sunt marcate în pagina lunii.', '#/pl?b=' || p_book || '&tab=luna&m=' || p_month, null);
    end if;
  end if;
  return nou;
end $$;
revoke all on function public.pl_meu_scrie(bigint, int, jsonb, text) from public, anon;
grant execute on function public.pl_meu_scrie(bigint, int, jsonb, text) to authenticated;

-- Conducerea publică (sau retrage) o lună pentru toate cele patru P&L-uri. La publicare, fiecare responsabil primește
-- un mesaj cu rezumatul lunii lui (textul îl face pagina, din aceleași calcule pe care le vede omul).
create or replace function public.pl_publica(p_an int, p_luna int, p_public boolean, p_rezumate jsonb default '{}')
returns int language plpgsql security definer set search_path = public as $$
declare eu uuid := auth.uid(); r record; n int := 0; luna text;
begin
  if not public.can_use_pl() then raise exception 'Doar conducerea poate publica P&L-ul.'; end if;
  luna := (array['ianuarie','februarie','martie','aprilie','mai','iunie','iulie','august','septembrie','octombrie','noiembrie','decembrie'])[p_luna] || ' ' || p_an;
  for r in select b.id, b.name, b.settings ->> 'bucata' as bucata, m.publicat from public.pl_books b join public.pl_months m on m.book_id = b.id
           where b.year = p_an and m.month = p_luna and b.settings ? 'bucata' and m.data <> '{}'::jsonb loop
    if r.publicat is distinct from p_public then
      update public.pl_months set publicat = p_public, publicat_la = case when p_public then now() end where book_id = r.id and month = p_luna;
      n := n + 1;
      if p_public then
        insert into public.notifications (user_id, kind, title, body, url)
        select p.user_id, 'pl', 'P&L ' || luna || ': ' || r.name, left(coalesce(p_rezumate ->> r.id::text, 'Luna e gata de văzut.'), 400), '#/pl-meu?b=' || r.id || '&tab=luna&m=' || p_luna
        from public.profiles p where p.active and p.user_id is distinct from eu and exists (select 1 from public.pl_bucatile_omului(p.user_id) x where x = r.bucata);
      end if;
    end if;
  end loop;
  if n > 0 then perform public.act(eu, null, 'pl', case when p_public then 'a publicat P&L-ul pe ' else 'a retras P&L-ul pe ' end || luna || ' pentru responsabili', '#/pl?b=t' || p_an || '&tab=raport'); end if;
  return n;
end $$;
revoke all on function public.pl_publica(int, int, boolean, jsonb) from public, anon;
grant execute on function public.pl_publica(int, int, boolean, jsonb) to authenticated;
