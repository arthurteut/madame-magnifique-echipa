-- Întoarcerea lui 0095. Pentru o oprire simplă ajunge valoarea 0 la parametrul validare_pornita.
-- Tabelele, coloanele și jurnalul rămân: nu se șterge nicio dovadă. Bonurile făcute de validare se închid, ca să nu rămână deschise fără cine să le verifice.
begin;
do $c$ begin if exists (select 1 from pg_extension where extname = 'pg_cron') then perform cron.unschedule(jobid) from cron.job where jobname = 'validarea-datelor'; end if; end $c$;
update horeca.parametri set valoare = 0 where cod = 'validare_pornita';
update horeca.bonuri_corectie set rezolvat_la = now() where inregistrari is not null and rezolvat_la is null;
drop trigger if exists verif_pazeste_pl on horeca.pnl_snapshots;
drop function if exists public.verif_am(), public.verif_ecran(), public.verif_bon_gata(bigint, text), public.verif_bon_accepta(bigint, text, jsonb), public.verif_factura_platita(uuid, date), public.verif_la_ora();
notify pgrst, 'reload schema';
commit;
