-- 0056 · Poze și filmări scurte în proceduri
--
-- Conducerea atașează poze și filmări la o procedură verificată, la secțiunea la care se referă
-- (titlul „## …” din text; gol = sus, înainte de prima secțiune). Oamenii care folosesc procedura le văd
-- în pagina ei și în fișa de bifat, lângă pașii secțiunii. Fișierele stau într-un bucket privat.
-- Cine primește o poză sau o filmare nouă e anunțat o dată pe zi pentru fiecare procedură.

create table if not exists public.procedure_media (
  id         bigint generated always as identity primary key,
  doc_id     bigint not null references public.procedure_docs(id) on delete cascade,
  sectiune   text not null default '',
  path       text not null unique,
  mime       text not null default '',
  descriere  text not null default '',
  position   int not null default 0,
  creat_de   uuid default auth.uid(),
  creat_la   timestamptz not null default now()
);
create index if not exists procedure_media_doc on public.procedure_media (doc_id, position, id);

alter table public.procedure_media enable row level security;
revoke all on public.procedure_media from anon, authenticated;
grant select on public.procedure_media to authenticated;
grant all on public.procedure_media to service_role;
drop policy if exists "pozele procedurii: le vede cine vede procedura" on public.procedure_media;
create policy "pozele procedurii: le vede cine vede procedura" on public.procedure_media for select to authenticated
  using (exists (select 1 from public.procedure_docs d where d.id = doc_id and public.can_see_procedure_doc(d.role_code, d.space_id)));

-- Cine are voie să pună și să scoată poze: conducerea și administratorul.
create or replace function public.procedura_media_pot()
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_admin() or public.e_conducere(auth.uid())
$$;
revoke all on function public.procedura_media_pot() from public, anon;
grant execute on function public.procedura_media_pot() to authenticated;

create or replace function public.procedura_media_pune(p_doc bigint, p_sectiune text, p_path text, p_mime text, p_descriere text)
returns bigint language plpgsql security definer set search_path = public as $$
declare d record; v_id bigint; v_fel text; v_url text;
begin
  if not public.procedura_media_pot() then raise exception 'Doar conducerea poate adăuga poze și filmări la proceduri.'; end if;
  select * into d from public.procedure_docs where id = p_doc;
  if not found then raise exception 'Procedura nu există.'; end if;
  if coalesce(p_path, '') = '' or p_path not like p_doc || '/%' then raise exception 'Fișierul nu e al acestei proceduri.'; end if;
  insert into public.procedure_media (doc_id, sectiune, path, mime, descriere, position)
  values (p_doc, coalesce(trim(p_sectiune), ''), p_path, coalesce(p_mime, ''), left(coalesce(trim(p_descriere), ''), 200),
          coalesce((select max(position) + 1 from public.procedure_media where doc_id = p_doc), 0))
  returning id into v_id;
  v_fel := case when p_mime like 'video/%' then 'o filmare nouă' else 'o poză nouă' end;
  v_url := '#/d/' || p_doc;
  perform public.act(auth.uid(), d.space_id, 'procedura', 'A adăugat ' || v_fel || ' la „' || d.title || '”', v_url, true);
  -- oamenii rolului (și ai locației, dacă procedura e a unei locații): o singură notificare pe zi pentru o procedură
  insert into public.notifications (user_id, kind, title, body, url, space_id)
  select p.user_id, 'procedura', 'Procedura „' || d.title || '” are ' || v_fel,
         'Deschide procedura și uită-te la ' || case when p_mime like 'video/%' then 'filmare' else 'poză' end || coalesce(nullif(': ' || nullif(trim(p_sectiune), ''), ': '), '') || '.', v_url, d.space_id
  from public.profiles p
  where p.user_id <> auth.uid()
    and d.role_code is not null and d.role_code in (select public.rolurile_omului(p.user_id))
    and (d.space_id is null or exists (select 1 from public.profile_spaces s where s.user_id = p.user_id and s.space_id = d.space_id))
    and not exists (select 1 from public.notifications n where n.user_id = p.user_id and n.kind = 'procedura' and n.url = v_url
                    and n.created_at > date_trunc('day', now() at time zone 'Europe/Bucharest') at time zone 'Europe/Bucharest');
  return v_id;
end $$;
revoke all on function public.procedura_media_pune(bigint, text, text, text, text) from public, anon;
grant execute on function public.procedura_media_pune(bigint, text, text, text, text) to authenticated;

create or replace function public.procedura_media_sterge(p_id bigint)
returns text language plpgsql security definer set search_path = public as $$
declare m record; d record;
begin
  if not public.procedura_media_pot() then raise exception 'Doar conducerea poate scoate poze și filmări din proceduri.'; end if;
  delete from public.procedure_media where id = p_id returning * into m;
  if not found then return null; end if;
  select * into d from public.procedure_docs where id = m.doc_id;
  perform public.act(auth.uid(), d.space_id, 'procedura', 'A scos ' || case when m.mime like 'video/%' then 'o filmare' else 'o poză' end || ' din „' || d.title || '”', '#/d/' || m.doc_id, true);
  return m.path;   -- pagina șterge apoi fișierul din bucket
end $$;
revoke all on function public.procedura_media_sterge(bigint) from public, anon;
grant execute on function public.procedura_media_sterge(bigint) to authenticated;

-- Fișierele: bucket privat, până la 50 MB. Le vede echipa logată; le pune și le scoate conducerea.
do $$
begin
  if to_regclass('storage.buckets') is null then
    raise notice 'Proiectul nu are Storage: pozele și filmările procedurilor nu se pot încărca.';
    return;
  end if;
  insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
  values ('proceduri-media', 'proceduri-media', false, 52428800, array['image/jpeg', 'image/png', 'image/webp', 'video/mp4', 'video/quicktime', 'video/webm'])
  on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
  execute 'drop policy if exists "media procedurilor: o vede echipa" on storage.objects';
  execute 'create policy "media procedurilor: o vede echipa" on storage.objects for select to authenticated
           using (bucket_id = ''proceduri-media'' and public.is_member())';
  execute 'drop policy if exists "media procedurilor: o pune conducerea" on storage.objects';
  execute 'create policy "media procedurilor: o pune conducerea" on storage.objects for insert to authenticated
           with check (bucket_id = ''proceduri-media'' and public.procedura_media_pot())';
  execute 'drop policy if exists "media procedurilor: o scoate conducerea" on storage.objects';
  execute 'create policy "media procedurilor: o scoate conducerea" on storage.objects for delete to authenticated
           using (bucket_id = ''proceduri-media'' and public.procedura_media_pot())';
end $$;
