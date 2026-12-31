-- Întoarcerea lui 0093: accesul de dinainte de 31.12.2026. Nu șterge date.
begin;
create or replace function public.conduce_omul(u uuid) returns boolean language sql stable security definer set search_path to 'public' as $f$
  select public.is_member() and u is distinct from auth.uid() and (public.sees_all() or (public.poate_conduce(u)
    and exists (select 1 from public.spaces s where public.vede_locatia(u, s.id) and public.vede_locatia(auth.uid(), s.id)))) $f$;
create or replace function public.echipa_mea() returns table(user_id uuid, full_name text, role_code text, active boolean) language sql stable security definer set search_path to 'public' as $f$
  select p.user_id, p.full_name, p.role_code, p.active from public.profiles p
  where public.is_member() and (p.user_id = auth.uid() or public.sees_all() or p.role_code in (select public.subordonatii(public.my_role()))) order by p.full_name $f$;
create or replace function public.act_il_vede(u uuid, o uuid, s text) returns boolean language sql stable security definer set search_path to 'public' as $f$
  select u <> o and exists (select 1 from public.profiles p join public.roles r on r.code = p.role_code where p.user_id = u and p.active
    and (r.is_admin or r.sees_all or (p.role_code in (select public.sefii((select role_code from public.profiles where user_id = o))) and (s is null or (public.vede_locatia(u, s) and public.anunta_la(u, s)))))) $f$;
alter policy "fișele: echipa locației și șefii" on public.checklist_runs using (is_member() and (can_see_space(space_id) or sees_all()));
alter policy "pașii: echipa locației și șefii" on public.checklist_marks using (exists (select 1 from public.checklist_runs r where r.id = checklist_marks.run_id and is_member() and (can_see_space(r.space_id) or sees_all())));
alter policy "rezolvările: echipa locației" on public.probleme_rezolvate using (exists (select 1 from public.checklist_runs r where r.id = probleme_rezolvate.run_id and is_member() and (can_see_space(r.space_id) or sees_all())));
alter policy "pontajul: al meu, al echipei pentru șefi" on public.clockings using (is_member() and (user_id = auth.uid() or sees_all() or (poate_conduce(user_id) and can_see_space(space_id)) or in_tura(space_id)));
do $$ begin
  execute replace(replace(pg_get_functiondef('public.pontaj_raport(date,date)'::regprocedure), 'public.vede_pontaj(s.user_id, s.space_id) and (not s.fara_pontaj or public.conduce_omul(s.user_id))', 'public.poate_conduce(s.user_id) and public.can_see_space(s.space_id)'), 'public.vede_pontaj(c.user_id, c.space_id)', 'public.poate_conduce(c.user_id) and public.can_see_space(c.space_id)');
  execute replace(replace(pg_get_functiondef('public.joc_echipa(text)'::regprocedure), '(p.user_id = auth.uid() or public.conduce_omul(p.user_id)) and (exists', '(exists'), ' and (e.user_id = auth.uid() or public.conduce_omul(e.user_id))', '');
  execute replace(pg_get_functiondef('public.joc_locatii()'::regprocedure), ' and public.conduce_locul(s.id)', '');
end $$;
drop function public.vede_fisa(text, date), public.vede_pontaj(uuid, text), public.conduce_locul(text);
notify pgrst, 'reload schema';
commit;
