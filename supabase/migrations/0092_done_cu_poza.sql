-- 0092 · Done numai cu poză, la pașii de vitrină și produse care cer poză. „Fără poză obligatorie nu se poate bifa Done.”
-- Aplicată pe live la 31.12.2026, oprită. Pornește singură la 07.01.2027 (horeca.parametri, poza_obligatorie, valabil_de_la); se oprește cu valoarea 0.
-- Regula citește textul pasului, deci se leagă de standard, nu de un magazin sau de un om, și ține și la un magazin nou.
-- Pozele cu încasări nu intră aici: ele țin de închiderea de zi. La livrări și la standardul produsului rămâne motivul scris.
begin;

alter table public.checklist_marks add column poza text not null default '';
alter table public.agenda_bife add column poza text not null default '';

create function horeca.cere_poza(p_text text) returns boolean language sql stable security definer set search_path to '' as $f$
  select coalesce(p_text ~* '(\mpoz(ă|a|e|ăm|ele|ei|ează)\M|fotografi)' and p_text ~* '(vitrin|produs)', false)
    and horeca.parametru(public.cmag_org(), 'poza_obligatorie', (now() at time zone 'Europe/Bucharest')::date, 0) = 1 $f$;

-- Ecranul întreabă o dată, pentru toți pașii zilei, ca Done să deschidă direct camera.
create function public.pasi_cu_poza(p_texte text[]) returns text[] language sql stable security definer set search_path to '' as $f$
  select coalesce(array_agg(distinct t), '{}') from unnest(p_texte) t where public.is_member() and horeca.cere_poza(t) $f$;

-- Poza trebuie să existe, să fie făcută de cel care bifează și să fie de azi: un text oarecare sau o poză veche nu trec.
create function horeca.poza_buna(p_cale text, p_space text) returns boolean language plpgsql stable security definer set search_path to '' as $f$
begin
  if coalesce(p_cale, '') = '' or p_cale not like 'pasi/' || p_space || '/%' then return false; end if;
  return exists (select 1 from storage.objects o where o.bucket_id = 'standarde' and o.name = p_cale and o.owner = auth.uid()
    and (o.created_at at time zone 'Europe/Bucharest')::date = (now() at time zone 'Europe/Bucharest')::date);
end $f$;

create function horeca.bifa_cere_poza() returns trigger language plpgsql security definer set search_path to '' as $f$
declare r public.checklist_runs;
begin
  if tg_op = 'UPDATE' and new.status = old.status and new.poza = old.poza and new.marked_by is not distinct from old.marked_by then return new; end if;
  if new.status <> 'facut' then return new; end if;
  select * into r from public.checklist_runs where id = new.run_id;
  if horeca.cere_poza(r.steps -> new.idx ->> 't') and not horeca.poza_buna(new.poza, r.space_id) then
    raise exception 'Pasul acesta cere o poză. Dacă nu o poți face, apasă „!” și scrie de ce.'; end if;
  return new;
end $f$;
create trigger bifa_cere_poza before insert or update on public.checklist_marks for each row execute function horeca.bifa_cere_poza();

-- Agenda: bifa trece prin funcții, deci poza vine prin agenda_gata_cu_poza. O notă scrisă mai târziu păstrează poza de azi.
create function horeca.agenda_cere_poza() returns trigger language plpgsql security definer set search_path to '' as $f$
declare s public.agenda_sarcini;
begin
  select * into s from public.agenda_sarcini where id = new.sarcina_id;
  if s.sectie is not null or s.ritm = 'o_data' or not horeca.cere_poza(s.titlu) then return new; end if;
  if new.poza = '' then new.poza := coalesce(nullif(current_setting('portal.poza', true), ''), ''); end if;
  if new.poza = '' then select b.poza into new.poza from public.agenda_bife b where b.sarcina_id = new.sarcina_id and b.space_id = new.space_id and b.zi = new.zi and b.poza <> '';
    if found then return new; end if; new.poza := ''; end if;
  if not horeca.poza_buna(new.poza, new.space_id) then raise exception 'Sarcina aceasta cere o poză.'; end if;
  return new;
end $f$;
create trigger agenda_cere_poza before insert on public.agenda_bife for each row execute function horeca.agenda_cere_poza();

create function public.agenda_gata_cu_poza(p_sarcina bigint, p_space text, p_poza text) returns void language plpgsql security definer set search_path to '' as $f$
begin
  perform set_config('portal.poza', coalesce(p_poza, ''), true);
  if exists (select 1 from public.agenda_sarcini where id = p_sarcina and rol = 'RL') then perform public.rl_done(p_sarcina, p_space);
  else perform public.agenda_bifeaza(p_sarcina, p_space, true, ''); end if;   -- dreptul pe rol și pe loc îl verifică ele, ca azi
  perform set_config('portal.poza', '', true);
end $f$;

do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where (n.nspname, p.proname) in (('horeca','cere_poza'),('horeca','poza_buna'),('horeca','bifa_cere_poza'),('horeca','agenda_cere_poza'),('public','pasi_cu_poza'),('public','agenda_gata_cu_poza')) loop
    execute format('revoke all on function %s from public, anon, authenticated', f); end loop;
end $$;
grant execute on function public.pasi_cu_poza(text[]), public.agenda_gata_cu_poza(bigint, text, text) to authenticated;
commit;
