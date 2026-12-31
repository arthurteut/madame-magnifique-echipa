-- Întoarcerea lui 0090 (închiderea zilei). Întâi se publică pagina de dinainte. ȘTERGE închiderile și procesele-verbale scrise: se rulează numai dacă nu trebuie păstrate.
-- Pentru o oprire simplă nu e nevoie de el: conducerea oprește magazinul din „Reguli la închidere” și totul rămâne.
-- Spațiul de poze „casa” rămâne, privat și fără nicio politică de citire, ca să nu se piardă dovezi.
begin;
do $$ declare c text; f text; n text; r record; begin
  delete from public.agenda_sarcini where auto = 'inchidere';
  select conname into strict c from pg_constraint where conrelid = 'public.agenda_sarcini'::regclass and contype = 'c' and pg_get_constraintdef(oid) like 'CHECK ((auto = ANY%';
  execute format('alter table public.agenda_sarcini drop constraint %I, add constraint %I check (auto in (''incasari'', ''nota''))', c, c);
  f := pg_get_functiondef('public.agenda_stare(public.agenda_sarcini,text,date)'::regprocedure);
  n := regexp_replace(f, '  elsif s\.auto = ''inchidere'' then\n[^\n]*\n', '');
  if n = f then raise exception 'agenda_stare s-a schimbat între timp. Se verifică înainte de rulare.'; end if; execute n;
  drop policy "casa: încarcă cine închide ziua" on storage.objects; drop policy "casa: vede responsabilul locului și contabilitatea" on storage.objects;
  -- „zidurile” rămân, legate de false: pozele nu se mai citesc și nu se mai scriu de nimeni din portal
  drop policy "casa: zid la citire" on storage.objects; drop policy "casa: zid la scriere" on storage.objects;
  create policy "casa: zid la citire" on storage.objects as restrictive for select to anon, authenticated using (bucket_id is distinct from 'casa');
  create policy "casa: zid la scriere" on storage.objects as restrictive for insert to anon, authenticated with check (bucket_id is distinct from 'casa');
  drop table horeca.casa_jurnal, horeca.casa_pv_motive, horeca.casa_pv, horeca.casa_inchideri, horeca.casa_motive, horeca.casa_cupiuri, horeca.casa_setari cascade;
  for r in select p.oid::regprocedure x from pg_proc p join pg_namespace s on s.oid = p.pronamespace where (s.nspname = 'horeca' and p.proname like 'casa\_%') or (s.nspname = 'public' and (p.proname like 'inchidere\_%' or p.proname = 'inchideri_ec')) loop execute format('drop function if exists %s cascade', r.x); end loop;
end $$;
notify pgrst, 'reload schema';
commit;
