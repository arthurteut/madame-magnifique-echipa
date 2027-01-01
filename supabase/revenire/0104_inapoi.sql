-- Întoarce 0104. Conține drop: se rulează cu patronul la aplicație. Termenele scrise se pierd, deci se copiază înainte.
begin;
do $do$
declare d text := pg_get_functiondef('public.fabrica_ecran(text)'::regprocedure); nou text := '''termen_zile'', e.termen_zile, '; begin
  if (length(d) - length(replace(d, nou, ''))) <> length(nou) then raise exception 'Corpul funcției fabrica_ecran diferă de cel cunoscut.'; end if;
  execute replace(d, nou, '');
end $do$;
alter table public.prod_semi drop column termen_zile;
commit;
