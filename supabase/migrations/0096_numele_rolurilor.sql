-- 0096 (draft, neverificat, neaplicat pe live) · Pe ecran apar numai numele clare ale rolurilor; codurile rămân în bază.
-- Numele sunt hotărâte de Arthur (31.12.2026) și sunt aceleași cu GH_ROL din src/ghid-motor.js. Drepturile nu se schimbă: se schimbă numai texte.
begin;
update public.roles r set name = v.nume from (values ('GM', 'Manager'), ('RL', 'Responsabil magazin'), ('SP', 'Șef secție'), ('GD', 'Depozit'), ('LOG', 'Livrator'), ('EC', 'Contabilitate'), ('ADM', 'Administrativ'),
  ('CB2B', 'Comenzi B2B'), ('PP + B', 'Artizan')) v(cod, nume) where r.code = v.cod;
-- Rolul nu poartă numele unui om.
update public.roles set responsibilities = 'Strategie, buget, decizii de personal, guvernanță.' where code = 'GM';
update public.roles set responsibilities = regexp_replace(responsibilities, '^Nicoleta\. ', '') where code = 'CB2B';

-- „Ana (RL)” devine „Ana”, în toate notificările, jurnalul și listele care folosesc funcția.
create or replace function public.nume_om(u uuid) returns text language sql stable security definer set search_path to 'public' as $f$ select full_name from public.profiles where user_id = u $f$;

create function pg_temp.schimba(f regproc, vechi text, nou text) returns void language plpgsql as $f$
declare d text := pg_get_functiondef(f);
begin
  if position(vechi in d) = 0 then raise exception '%: textul „%” nu mai există', f, vechi; end if;
  execute replace(d, vechi, nou);
end $f$;
select pg_temp.schimba('public.bonus_porneste', 'o pornește GM sau AE', 'o pornește managerul sau asistentul executiv');
select pg_temp.schimba('public.bonus_evalueaza', 'le bifează GM sau AE', 'le bifează managerul sau asistentul executiv');
select pg_temp.schimba('public.bonus_inchide', 'îl închide GM sau AE', 'îl închide managerul sau asistentul executiv');
select pg_temp.schimba('public.inchide_luna', 'o închide GM sau AE', 'o închide managerul sau asistentul executiv');

-- Cele câteva texte scrise cu cod în fișe și ghiduri.
update public.tasks set verification = regexp_replace(verification, '\mRL\M', 'responsabil magazin', 'g') where verification ~ '\mRL\M';
do $$ begin
  if to_regclass('public.ghid_randuri') is not null then update public.ghid_randuri set verificare = replace(verificare, 'a ajuns la EC', 'a ajuns la Contabilitate') where verificare like '%a ajuns la EC%'; end if;
  if to_regclass('public.pl_guide') is not null then update public.pl_guide set body = replace(body, 'doar GM, AE, EC și ADM', 'doar managerul, asistentul executiv, Contabilitatea și Administrativul') where body like '%doar GM, AE, EC și ADM%'; end if;
end $$;
commit;
