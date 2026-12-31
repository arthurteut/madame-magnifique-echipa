-- Întoarcerea lui 0097. Mesajele importante trimise se șterg întâi, cu confirmările lor. Se rulează după ce pagina dinainte e pe live.
begin;
delete from public.anunturi where important or tinta = 'alesi';
drop function public.mesaje_importante(), public.anunt_oameni();
alter policy "anunțurile locațiilor mele și ale firmei" on public.anunturi using (public.is_member() and (from_user = auth.uid() or public.is_admin() or (tinta is null and (space_id is null or public.can_see_space(space_id))) or (tinta = 'b2b' and public.my_role() in ('CB2B', 'AE'))));
create or replace function public.anunt_protejat() returns trigger language plpgsql set search_path to 'public' as $f$
begin if current_user = 'authenticated' then new.from_user := auth.uid(); new.created_at := now(); end if; return new; end $f$;
create or replace function public.anunt_trimis() returns trigger language plpgsql security definer set search_path to 'public' as $f$
begin
  insert into public.anunturi_citiri (anunt_id, user_id) select new.id, u from public.anunt_cine(new.space_id, new.tinta, new.from_user) u;
  insert into public.notifications (user_id, kind, title, body, url, space_id)
  select c.user_id, 'anunt', 'Anunț: ' || new.title, case when new.body <> '' then left(new.body, 140) || ' · ' else '' end || coalesce(public.nume_om(new.from_user), '') || ' · confirmă cu „Am citit” în 24 de ore', '#/mesaje', new.space_id
  from public.anunturi_citiri c where c.anunt_id = new.id;
  return new;
end $f$;
drop function public.anunt_alesi(uuid[], text[], uuid), public.anunt_pentru_mine(bigint);
do $m$ begin
  execute replace(replace(pg_get_functiondef('public.mesajele_mele()'::regprocedure), 'a.important, a.pasi, ', ''), ' ''au_citit'', coalesce(jsonb_agg(public.nume_om(k.user_id) order by k.read_at) filter (where k.read_at is not null), ''[]''),', '');
  execute replace(pg_get_functiondef('public.xp_evenimente(date,date,uuid)'::regprocedure), 'not a.important and ', ''); end $m$;
alter table public.anunturi drop constraint anunturi_tinta_check, drop column important, drop column pasi, drop column catre, drop column roluri;
alter table public.anunturi add constraint anunturi_tinta_check check (tinta is null or (tinta = 'b2b' and space_id = 'b2b'));
commit;
