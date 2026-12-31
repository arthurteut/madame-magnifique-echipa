-- Întoarcerea lui 0096: numele dinainte ale rolurilor și codul în paranteză după nume. Textele din fișe pot rămâne.
begin;
update public.roles r set name = v.nume from (values ('GM', 'Conducere / Board'), ('RL', 'Responsabil Locație'), ('SP', 'Șef de secție producție'), ('GD', 'Gestionar depozit și expediție'), ('LOG', 'Logistică și distribuție'),
  ('EC', 'Expert contabil (intern)'), ('ADM', 'Administrativ / Contabilitate internă'), ('CB2B', 'Coordonator B2B și Evenimente'), ('PP + B', 'Preparator patiserie si bucatar')) v(cod, nume) where r.code = v.cod;
create or replace function public.nume_om(u uuid) returns text language sql stable security definer set search_path to 'public' as $f$ select full_name || ' (' || role_code || ')' from public.profiles where user_id = u $f$;
commit;
