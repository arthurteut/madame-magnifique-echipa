-- Containerele de poze (WhatsApp, recepții) și programările automate
-- Reconstituită din structura bazei live (citire, 29 decembrie 2026). Conține doar structură, fără date.
-- ATENȚIE: pe baza live aceste obiecte există deja. Fișierul se rulează numai pe o bază nouă, după 0056.
do $garda$ begin
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    if exists (select 1 from supabase_migrations.schema_migrations where version = '20261224010304') then
      raise exception 'Structura din 0070_fisiere_si_programari există deja în această bază. Nu se rulează aici.';
    end if;
  end if;
end $garda$;
set check_function_bodies = off;
set search_path = public, extensions;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('whatsapp-media', 'whatsapp-media', false, 10485760, array['image/jpeg']),
  ('receptii', 'receptii', false, 5242880, array['image/jpeg'])
on conflict (id) do nothing;
create policy "poze WhatsApp: cine vede comanda" on storage.objects for select to authenticated
  using (bucket_id = 'whatsapp-media' and (public.wa_poza_firmei(name) or public.wa_vede_poza(name)
    or exists (select 1 from public.cmd_poze z where z.path = objects.name)));
create policy "pozele recepției: le vede gestiunea" on storage.objects for select to authenticated
  using (bucket_id = 'receptii' and public.rec_eu());
create policy "pozele recepției: încarcă echipa locației" on storage.objects for insert to authenticated
  with check (bucket_id = 'receptii' and public.rec_pot(split_part(name, '/', 1)));

do $$ begin
  if to_regnamespace('cron') is null then raise notice 'pg_cron lipsește: programările nu au fost create.'; return; end if;
  perform cron.unschedule('mementouri-fise') where exists (select 1 from cron.job where jobname = 'mementouri-fise');
  perform cron.schedule('mementouri-fise', '*/5 * * * *', $c$select horeca.mementouri_fise()$c$);
  perform cron.unschedule('comanda-magazinelor') where exists (select 1 from cron.job where jobname = 'comanda-magazinelor');
  perform cron.schedule('comanda-magazinelor', '*/5 * * * *', $c$select public.cmag_la_ora()$c$);
  perform cron.unschedule('productie-neclare') where exists (select 1 from cron.job where jobname = 'productie-neclare');
  perform cron.schedule('productie-neclare', '*/5 * * * *', $c$select public.prod_la_ora()$c$);
  perform cron.unschedule('receptii-agent') where exists (select 1 from cron.job where jobname = 'receptii-agent');
  perform cron.schedule('receptii-agent', '*/5 * * * *', $c$select public.rec_cheama_agentul()$c$);
  perform cron.unschedule('receptii-expira') where exists (select 1 from cron.job where jobname = 'receptii-expira');
  perform cron.schedule('receptii-expira', '5 5,6 * * *', $c$select public.rec_expira_anunta() where extract(hour from now() at time zone 'Europe/Bucharest') = 8$c$);
  perform cron.unschedule('gesto-vanzari') where exists (select 1 from cron.job where jobname = 'gesto-vanzari');
  perform cron.schedule('gesto-vanzari', '*/5 * * * *', $c$select public.gv_la_ora()$c$);
  perform cron.unschedule('semnale-rezumat') where exists (select 1 from cron.job where jobname = 'semnale-rezumat');
  perform cron.schedule('semnale-rezumat', '*/5 * * * *', $c$select public.semnale_la_ora()$c$);
end $$;

reset search_path;
reset check_function_bodies;
