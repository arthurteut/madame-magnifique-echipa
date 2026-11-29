-- Datele minime pentru baza locală de probă: rolurile de bază și locațiile. Se rulează după 0001, înainte de 0002.
-- Nu conține nimic intern: doar coduri de rol, nume de locații și, mai jos, conturi inventate.
insert into public.roles (code, name, responsibilities, is_admin, position) values
  ('GM', 'Conducere / Board', 'Conduce firma.', true, 10), ('DP', 'Coordonator Producție', 'Coordonează producția.', false, 20),
  ('SP', 'Șef de secție producție', 'Conduce o secție.', false, 30), ('GD', 'Gestionar depozit și expediție', 'Depozit.', false, 40),
  ('LOG', 'Logistică și distribuție', 'Livrări.', false, 50), ('RL', 'Responsabil Locație', 'Câte unul pe fiecare magazin.', false, 60),
  ('VT', 'Vânzător de Tură (senior)', 'Conduce tura.', false, 70), ('V', 'Vânzător', 'Vinde.', false, 80),
  ('PP + B', 'Preparator patiserie și bucătar', 'Coace și gătește.', false, 90), ('BAR', 'Barista', 'Cafea.', false, 100),
  ('CB2B', 'Coordonator B2B și Evenimente', 'B2B.', false, 110), ('MKT', 'Marketing și comunicare', 'Marketing.', false, 120),
  ('ADM', 'Administrativ', 'Administrativ.', false, 130), ('EC', 'Expert contabil (intern)', 'Contabilitate.', false, 140)
on conflict do nothing;
insert into public.spaces (id, type, name, title, position) values
  ('porumbescu', 'magazin', 'Porumbescu', 'Locația Porumbescu', 10), ('dumbravita', 'magazin', 'Dumbrăvița', 'Locația Dumbrăvița', 20),
  ('fructus', 'magazin', 'Fructus', 'Locația Fructus', 30), ('peciu-nou', 'productie', 'Peciu Nou', 'Laboratorul Peciu Nou', 40),
  ('laborator-fructus', 'productie', 'Fructus', 'Laboratorul Fructus', 50), ('b2b', 'b2b', 'B2B', 'B2B și evenimente', 60),
  ('birou', 'birou', 'Birou central', 'Biroul central', 70)
on conflict do nothing;
