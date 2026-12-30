-- Pornește alertele la livrări. Funcția horeca.log_semnale există din 0075, dar nu o chema nimeni.
-- Aprobat de proprietar la 31.12.2026: magazinul primește reamintirea la 30 de minute după predare, dacă nu a confirmat.
-- Zilele dinainte de ITP și revizie rămân de stabilit: fără valoare, regula aceea nu pornește.
-- Întoarcere: select cron.unschedule('livrari-semnale');
begin;
insert into horeca.parametri (organization_id, cod, valoare, descriere)
  select o, 'livrare_confirmare_minute', 30, 'După câte minute de la predare i se amintește magazinului să confirme marfa' from public.cmag_org() o where o is not null
  on conflict (organization_id, cod, valabil_de_la) do update set valoare = excluded.valoare, descriere = excluded.descriere;

do $$ begin
  perform cron.unschedule('livrari-semnale') where exists (select 1 from cron.job where jobname = 'livrari-semnale');
  perform cron.schedule('livrari-semnale', '*/5 * * * *', 'select horeca.log_semnale()');
exception when undefined_table or undefined_function or invalid_schema_name then
  raise notice 'pg_cron nu e disponibil: alertele la livrări nu pleacă singure';
end $$;
commit;
