-- Câte zile se ține un semifabricat: un singur loc, prod_semi.termen_zile. Ecranele citesc de aici, nu își scriu termenul lor.
-- Gol = de stabilit. Zilele se numără de la data facerii. Valorile sunt date interne și nu stau în depozit.
-- Înainte: 0076, 0083, 0099. Înapoi: supabase/revenire/0104_inapoi.sql
begin;
set local lock_timeout = '5s';
alter table public.prod_semi add column termen_zile int check (termen_zile between 1 and 365);
comment on column public.prod_semi.termen_zile is 'Zile de la data facerii; gol = de stabilit. Sursa unică a termenului.';
do $do$
declare d text := pg_get_functiondef('public.fabrica_ecran(text)'::regprocedure); vechi text := '''unitate'', e.unitate_stoc, ''cantitate'''; begin
  if (length(d) - length(replace(d, vechi, ''))) <> length(vechi) then raise exception 'Corpul funcției fabrica_ecran diferă de cel cunoscut.'; end if;
  execute replace(d, vechi, '''unitate'', e.unitate_stoc, ''termen_zile'', e.termen_zile, ''cantitate''');
end $do$;
commit;
