-- 0097 · Mesajul important: un anunț care stă cu roșu pe „Acum” până când omul apasă „Am citit”. Extinde anunțurile (0021), nu face alt mecanism.
-- În plus față de un anunț: pașii, la o apăsare, și oameni sau roluri alese (tinta = 'alesi'). Îl trimite numai conducerea (sees_all). Fără puncte pierdute la 24 de ore.
begin;
alter table public.anunturi add column important boolean not null default false, add column pasi text not null default '' check (length(pasi) <= 4000),
  add column catre uuid[] not null default '{}', add column roluri text[] not null default '{}';
do $m$ declare c text; begin
  select conname into strict c from pg_constraint where conrelid = 'public.anunturi'::regclass and contype = 'c' and pg_get_constraintdef(oid) ~ 'tinta';
  execute format('alter table public.anunturi drop constraint %I', c); end $m$;
alter table public.anunturi add constraint anunturi_tinta_check check (case when tinta is null then true when tinta = 'b2b' then space_id is not distinct from 'b2b'
  when tinta = 'alesi' then space_id is null and cardinality(catre) + cardinality(roluri) > 0 else false end);

-- cine primește: oamenii aleși și cei care au unul dintre rolurile alese (și ca rol în plus), niciodată cel care trimite
create function public.anunt_alesi(p_catre uuid[], p_roluri text[], p_de uuid) returns setof uuid language sql stable security definer set search_path to '' as $f$
  select p.user_id from public.profiles p where p.active and p.user_id is distinct from p_de
    and (p.user_id = any (p_catre) or p.role_code = any (p_roluri) or exists (select 1 from public.profile_roles x where x.user_id = p.user_id and x.role_code = any (p_roluri))) $f$;
create function public.anunt_pentru_mine(p_id bigint) returns boolean language sql stable security definer set search_path to '' as $f$
  select exists (select 1 from public.anunturi_citiri c where c.anunt_id = p_id and c.user_id = auth.uid()) $f$;
-- lista de ales, numai pentru cine poate anunța toată firma
create function public.anunt_oameni() returns jsonb language plpgsql stable security definer set search_path to '' as $f$
begin
  if not public.sees_all() then raise exception 'Mesajele importante le trimite conducerea.' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', p.user_id, 'nume', p.full_name, 'roluri', array[p.role_code] || array(select x.role_code from public.profile_roles x where x.user_id = p.user_id and x.role_code <> p.role_code)) order by p.full_name)
    from public.profiles p where p.active and p.user_id <> auth.uid()), '[]'); end $f$;

create or replace function public.anunt_protejat() returns trigger language plpgsql set search_path to 'public' as $f$
begin
  if current_user = 'authenticated' then
    new.from_user := auth.uid(); new.created_at := now();
    if (new.important or new.tinta is not distinct from 'alesi') and not public.sees_all() then raise exception 'Mesajele importante le trimite conducerea.' using errcode = '42501'; end if;
  end if;
  if new.tinta is distinct from 'alesi' then new.catre := '{}'; new.roluri := '{}'; end if;
  if not new.important then new.pasi := ''; end if;
  return new;
end $f$;
create or replace function public.anunt_trimis() returns trigger language plpgsql security definer set search_path to 'public' as $f$
begin
  if new.tinta = 'alesi' then insert into public.anunturi_citiri (anunt_id, user_id) select new.id, u from public.anunt_alesi(new.catre, new.roluri, new.from_user) u;
  else insert into public.anunturi_citiri (anunt_id, user_id) select new.id, u from public.anunt_cine(new.space_id, new.tinta, new.from_user) u; end if;
  if new.important and not exists (select 1 from public.anunturi_citiri where anunt_id = new.id) then raise exception 'Nimeni nu ar primi mesajul. Alege cel puțin un om activ.'; end if;
  insert into public.notifications (user_id, kind, title, body, url, space_id)
  select c.user_id, 'anunt', case when new.important then 'Important: ' else 'Anunț: ' end || new.title,
         case when new.body <> '' then left(new.body, 140) || ' · ' else '' end || case when new.important then 'confirmă cu „Am citit”' else coalesce(public.nume_om(new.from_user), '') || ' · confirmă cu „Am citit” în 24 de ore' end,
         case when new.important then '#/acum' else '#/mesaje' end, new.space_id
  from public.anunturi_citiri c where c.anunt_id = new.id;
  if new.important then perform public.act(new.from_user, new.space_id, 'anunt', 'a trimis un mesaj important: ' || new.title, '#/mesaje'); end if;
  return new;
end $f$;

alter policy "anunțurile locațiilor mele și ale firmei" on public.anunturi using (public.is_member() and (from_user = auth.uid() or public.is_admin()
  or (tinta is null and (space_id is null or public.can_see_space(space_id))) or (tinta = 'b2b' and public.my_role() in ('CB2B', 'AE')) or (tinta = 'alesi' and public.anunt_pentru_mine(id))));

-- „Acum”: ale mele neconfirmate, cele vechi întâi; la conducere și cele trimise la care mai lipsește cineva
create function public.mesaje_importante() returns jsonb language sql stable security definer set search_path to '' as $f$
  select jsonb_build_object(
    'ale_mele', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'titlu', a.title, 'text', a.body, 'pasi', a.pasi) order by a.created_at), '[]')
      from public.anunturi a join public.anunturi_citiri c on c.anunt_id = a.id and c.user_id = auth.uid() and c.read_at is null where a.important),
    'urmarite', case when public.is_admin() then (select coalesce(jsonb_agg(x.j order by x.la desc), '[]') from (
      select a.created_at la, jsonb_build_object('id', a.id, 'titlu', a.title, 'da', coalesce(jsonb_agg(jsonb_build_object('nume', p.full_name, 'la', c.read_at) order by c.read_at) filter (where c.read_at is not null), '[]'),
        'nu', coalesce(jsonb_agg(p.full_name order by p.full_name) filter (where c.read_at is null), '[]')) j
      from public.anunturi a join public.anunturi_citiri c on c.anunt_id = a.id join public.profiles p on p.user_id = c.user_id and p.active
      where a.important group by a.id having bool_or(c.read_at is null) or max(c.read_at) > now() - interval '12 hours') x) end)
  where public.is_member() $f$;

-- „Mesaje” arată și felul, pașii și cine a confirmat; punctele nu se pierd la un mesaj important
do $m$ declare f text; g text; begin
  f := pg_get_functiondef('public.mesajele_mele()'::regprocedure);
  g := replace(f, 'a.id, a.title, a.body, a.space_id,', 'a.id, a.title, a.body, a.important, a.pasi, a.space_id,'); if g = f then raise exception 'mesajele_mele: altă formă'; end if; f := g;
  g := replace(f, '''citite'', count(*) filter (where k.read_at is not null),', '''citite'', count(*) filter (where k.read_at is not null), ''au_citit'', coalesce(jsonb_agg(public.nume_om(k.user_id) order by k.read_at) filter (where k.read_at is not null), ''[]''),');
  if g = f then raise exception 'mesajele_mele: altă formă'; end if; execute g;
  f := pg_get_functiondef('public.xp_evenimente(date,date,uuid)'::regprocedure);
  g := replace(f, 'where now() > a.created_at + interval ''24 hours'' and (c.read_at', 'where not a.important and now() > a.created_at + interval ''24 hours'' and (c.read_at'); if g = f then raise exception 'xp_evenimente: altă formă'; end if; execute g;
end $m$;

revoke all on function public.anunt_alesi(uuid[], text[], uuid), public.anunt_pentru_mine(bigint), public.anunt_oameni(), public.mesaje_importante() from public, anon, authenticated;
grant execute on function public.anunt_pentru_mine(bigint), public.anunt_oameni(), public.mesaje_importante() to authenticated;
commit;
