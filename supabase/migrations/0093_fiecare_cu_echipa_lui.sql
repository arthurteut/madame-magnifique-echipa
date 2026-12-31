-- 0093 · Fiecare cu echipa lui. Aprobat de conducere la 31.12.2026. Aplicată pe live la 31.12.2026.
-- Omul: numai ale lui, plus fișele zilei din locul în care lucrează azi (pașii se fac împreună, deci trebuie să vadă ce e bifat).
-- RL: oamenii care lucrează în magazinul lui. SP: oamenii secției lui. GM: tot. Orarul nu se schimbă: turele se văd ca până acum.
-- Nu șterge nimic. Întoarcerea: supabase/revenire/0093_inapoi.sql.
begin;

-- O singură regulă pentru „echipa mea”. Trainingul comun nu face pe nimeni omul unui magazin.
create or replace function horeca.echipa_mea(p_sef uuid) returns setof uuid language sql stable security definer set search_path to '' as $f$
  select o.user_id from public.profiles s join public.profiles o on o.active and o.user_id <> s.user_id where s.user_id = p_sef and s.active and case s.role_code
    when 'RL' then o.role_code in (select public.subordonatii('RL')) and exists (select 1 from public.profile_spaces m where m.user_id = s.user_id
      and (exists (select 1 from public.profile_spaces x where x.user_id = o.user_id and x.space_id = m.space_id)
        or exists (select 1 from public.shifts t where t.user_id = o.user_id and t.space_id = m.space_id and not t.fara_pontaj and t.day between current_date - 30 and current_date + 7)))
    when 'SP' then exists (select 1 from public.cmd_sectii c where c.cod = any (public.cmd_sectiile_omului(s.user_id)) and c.cod = any (public.cmd_sectiile_omului(o.user_id)) and o.role_code = any (c.roluri))
    else false end $f$;

create or replace function public.conduce_omul(u uuid) returns boolean language sql stable security definer set search_path to 'public' as $f$
  select public.is_member() and u is distinct from auth.uid() and (public.sees_all() or u in (select horeca.echipa_mea(auth.uid()))) $f$;

create or replace function public.echipa_mea() returns table(user_id uuid, full_name text, role_code text, active boolean) language sql stable security definer set search_path to 'public' as $f$
  select p.user_id, p.full_name, p.role_code, p.active from public.profiles p
  where public.is_member() and (p.user_id = auth.uid() or public.sees_all() or p.user_id in (select horeca.echipa_mea(auth.uid())))
  order by p.full_name $f$;

-- Locul pe care îl conduc: RL magazinul lui, SP laboratorul secției lui.
create function public.conduce_locul(s text) returns boolean language sql stable security definer set search_path to '' as $f$
  select public.is_member() and (public.sees_all()
    or (public.my_role() = 'RL' and exists (select 1 from public.profile_spaces x where x.user_id = auth.uid() and x.space_id = s))
    or (public.my_role() = 'SP' and exists (select 1 from public.cmd_sectii c where c.space_id = s and c.cod = any (public.cmd_sectiile_omului(auth.uid()))))) $f$;

-- Fișa: șeful locului, omul aflat în tură acolo (și fișa de ieri, dacă tura trece de miezul nopții) și cine are tură acolo azi.
-- Zilele trecute în care a lucrat acolo le vede numai cine vedea locul și înainte: migrarea restrânge, nu deschide.
create function public.vede_fisa(s text, zi date) returns boolean language sql stable security definer set search_path to '' as $f$
  select public.is_member() and (public.conduce_locul(s)
    or (zi >= (now() at time zone 'Europe/Bucharest')::date - 1 and public.in_tura(s))
    or (zi = (now() at time zone 'Europe/Bucharest')::date and public.am_tura(s, zi))
    or (public.can_see_space(s) and (public.am_tura(s, zi) or exists (select 1 from public.clockings c where c.user_id = auth.uid() and c.space_id = s and (c.clock_in at time zone 'Europe/Bucharest')::date = zi)))) $f$;

-- Pontajul: RL vede ce s-a pontat în magazinul lui, SP oamenii secției lui.
create function public.vede_pontaj(u uuid, s text) returns boolean language sql stable security definer set search_path to '' as $f$
  select public.is_member() and (public.sees_all() or (public.my_role() = 'RL' and public.poate_conduce(u) and public.conduce_locul(s)) or (public.my_role() = 'SP' and public.conduce_omul(u) and public.can_see_space(s))) $f$;

alter policy "fișele: echipa locației și șefii" on public.checklist_runs using (public.vede_fisa(space_id, day));
alter policy "pașii: echipa locației și șefii" on public.checklist_marks using (exists (select 1 from public.checklist_runs r where r.id = checklist_marks.run_id and public.vede_fisa(r.space_id, r.day)));
alter policy "rezolvările: echipa locației" on public.probleme_rezolvate using (exists (select 1 from public.checklist_runs r where r.id = probleme_rezolvate.run_id and public.vede_fisa(r.space_id, r.day)));
alter policy "pontajul: al meu, al echipei pentru șefi" on public.clockings using (public.is_member() and (user_id = auth.uid() or public.vede_pontaj(user_id, space_id) or public.in_tura(space_id)));

-- Jurnalul de activitate: aceeași echipă.
create or replace function public.act_il_vede(u uuid, o uuid, s text) returns boolean language sql stable security definer set search_path to 'public' as $f$
  select u <> o and exists (select 1 from public.profiles p join public.roles r on r.code = p.role_code
    where p.user_id = u and p.active and (r.is_admin or r.sees_all or (o in (select horeca.echipa_mea(u)) and (s is null or (public.vede_locatia(u, s) and public.anunta_la(u, s)))))) $f$;

-- Funcțiile mari se schimbă numai la rândul de acces. Dacă rândul nu mai e cel știut, migrarea se oprește.
create function pg_temp.schimba(p_f regprocedure, p_vechi text, p_nou text, p_ori int) returns void language plpgsql as $f$
declare d text := pg_get_functiondef(p_f); n int := (length(d) - length(replace(d, p_vechi, ''))) / length(p_vechi);
begin
  if n <> p_ori then raise exception '% s-a schimbat între timp (% potriviri).', p_f, n; end if;
  execute replace(d, p_vechi, p_nou);
end $f$;
select pg_temp.schimba('public.pontaj_raport(date,date)', 'public.poate_conduce(s.user_id) and public.can_see_space(s.space_id)', 'public.vede_pontaj(s.user_id, s.space_id) and (not s.fara_pontaj or public.conduce_omul(s.user_id))', 1);
select pg_temp.schimba('public.pontaj_raport(date,date)', 'public.poate_conduce(c.user_id) and public.can_see_space(c.space_id)', 'public.vede_pontaj(c.user_id, c.space_id)', 1);
select pg_temp.schimba('public.joc_echipa(text)', 'where p.active and (exists', 'where p.active and (p.user_id = auth.uid() or public.conduce_omul(p.user_id)) and (exists', 1);
select pg_temp.schimba('public.joc_echipa(text)', 'where e.space_id = p_space and e.zi = azi and e.puncte <> 0', 'where e.space_id = p_space and e.zi = azi and e.puncte <> 0 and (e.user_id = auth.uid() or public.conduce_omul(e.user_id))', 1);
select pg_temp.schimba('public.joc_locatii()', 'where s.type = ''magazin''', 'where s.type = ''magazin'' and public.conduce_locul(s.id)', 1);

revoke all on function public.conduce_locul(text), public.vede_fisa(text, date), public.vede_pontaj(uuid, text) from public, anon;
grant execute on function public.conduce_locul(text), public.vede_fisa(text, date), public.vede_pontaj(uuid, text) to authenticated;
notify pgrst, 'reload schema';
commit;
