-- Conturile inventate ale bancului și câteva date de lucru. Se rulează după toate migrările.
create temp table _c (k text, cont text, nume text, rol text, loc text);
insert into _c values ('e1', 'estera.rl', 'Estera Giuchici', 'RL', 'porumbescu'), ('e2', 'anda.v', 'Anda', 'V', 'porumbescu'),
  ('e3', 'robert.pp', 'Robert Szoke', 'PP + B', null), ('e4', 'bianca.bar', 'Bianca Pop', 'BAR', null),
  ('e5', 'raluca.rl', 'Raluca D.', 'RL', 'dumbravita'), ('e6', 'ionela.rl', 'Ionela F.', 'RL', 'fructus'), ('e7', 'dan.vt', 'Dan VT', 'VT', null),
  ('f2', 'arthur.gm', 'Arthur', 'GM', null), ('f3', 'nico.ae', 'Nico AE', 'AE', null),
  ('a1', 'lili.ppt', 'Lili', 'PPT', null), ('a2', 'marius.pbr', 'Marius', 'PBR', null), ('a3', 'nicoleta.b2b', 'Nicoleta', 'CB2B', null),
  ('a4', 'zlatko.log', 'Zlatko', 'LOG', null), ('a5', 'alex.log', 'Alex', 'LOG', null), ('a6', 'giulia.sp', 'Giulia', 'SP', null);
insert into auth.users (id, email) select ('00000000-0000-0000-0000-0000000000' || k)::uuid, cont || '@x' from _c on conflict do nothing;
insert into public.profiles (user_id, username, full_name, role_code) select ('00000000-0000-0000-0000-0000000000' || k)::uuid, cont, nume, rol from _c
  where exists (select 1 from public.roles where code = rol) on conflict do nothing;
insert into public.profile_spaces (user_id, space_id) select ('00000000-0000-0000-0000-0000000000' || k)::uuid, loc from _c where loc is not null on conflict do nothing;
insert into public.agenda_sarcini (rol, titlu, ritm, tinta, zi_sapt, zi_luna, ora, unde, position)
select 'RL', v.t, v.r, v.n, null, v.zl, v.o::time, v.u, v.p from (values
  ('Proba zilnică unu', 'zilnic', 1, null::int, '12:00', '', 10), ('Proba zilnică doi', 'zilnic', 1, null, null, 'SoftPro', 20),
  ('Proba săptămânală de trei ori', 'saptamanal', 3, null, '20:00', '#/comenzi', 30), ('Proba lunară', 'lunar', 1, 25, '10:00', '', 40)) v(t, r, n, zl, o, u, p)
where to_regclass('public.agenda_sarcini') is not null and not exists (select 1 from public.agenda_sarcini s where s.titlu = v.t);
insert into public.cmd_produse (nume, sectie, unitate) select v.n, v.s, 'buc' from (values ('Croissant cu unt', 'patiserie'), ('Pâine tradițională', 'brutarie'), ('Ecler', 'cofetarie')) v(n, s)
where not exists (select 1 from public.cmd_produse p where p.nume = v.n);

-- Conturile de test au văzut deja ecranul de la prima intrare (0055), ca testele să ajungă direct în pagini.
insert into public.valori_vazute (user_id) select user_id from public.profiles on conflict do nothing;
