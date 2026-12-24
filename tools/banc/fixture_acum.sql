-- Datele inventate ale probei test_acum.js: fișe, sarcini, ture, comenzi, livrări, agendă. Se poate rula de oricâte ori.
\set v '''00000000-0000-0000-0000-0000000000e2'''
\set rl '''00000000-0000-0000-0000-0000000000e5'''
\set ppt '''00000000-0000-0000-0000-0000000000a1'''
\set log '''00000000-0000-0000-0000-0000000000a4'''
\set b2b '''00000000-0000-0000-0000-0000000000a3'''
set session_replication_role = replica;   -- fără notificări și pontaje în P&L pentru datele de pornire
delete from public.checklist_marks; delete from public.checklist_runs; delete from public.clockings; delete from public.shifts;
delete from public.livrari; delete from public.cmd_linii; delete from public.cmd_comenzi; delete from public.agenda_bife; delete from public.semnalari;
delete from public.evenimente_oameni; delete from public.evenimente; delete from public.procedure_docs where source_file like '%_Proba.pdf'; delete from public.tasks where id between 9001 and 9010;
set session_replication_role = default;
insert into public.domains (code, name, stake, position) values ('ZZ', 'Domeniu de probă', '', 99) on conflict do nothing;
insert into public.processes (code, name, domain_code, stake, position) values ('ZZ1', 'Proces de probă', 'ZZ', '', 99) on conflict do nothing;
insert into public.space_processes (space_id, process_code, position) select s, 'ZZ1', 99 from unnest(array['porumbescu', 'dumbravita']) s on conflict do nothing;
insert into public.tasks (id, process_code, subprocess, text, role_code, schedule, verification) values
  (9001, 'ZZ1', 'Probă', 'Numără tăvile de probă', 'V', 'Zilnic, 12:00', 'Numărul e trecut pe foaie'), (9002, 'ZZ1', 'Probă', 'Ordonează raftul de probă', 'V', 'Zilnic', '');
insert into public.procedure_docs (space_id, title, module, body, source_file, position) values
 ('porumbescu', 'Procedura de deschidere — Locația Porumbescu', '', E'## Vitrină\n1. Aprinde lumina de probă\n- întrerupătorul din stânga\n2. Recepționează marfa de probă\nMarfa e în regulă: ☐ DA ☐ NU\nTemperatura vitrinei de probă: ____ °C\nLumina merge: ☐ DA ☐ NU\n3. Pune eticheta de probă', 'Procedura_Deschidere_Proba.pdf', 900),
 ('porumbescu', 'Procedura de închidere — Locația Porumbescu', '', E'## Final\n1. Stinge lumina de probă\nSold în casa de probă: ____ lei', 'Procedura_Inchidere_Proba.pdf', 901);
select (now() at time zone 'Europe/Bucharest')::date as azi \gset
insert into public.shifts (user_id, space_id, day, starts, ends, opens, closes) values
  (:v, 'porumbescu', :'azi', '07:30', '19:30', true, true), (:v, 'porumbescu', :'azi'::date + 1, '08:00', '16:00', false, false),
  (:rl, 'dumbravita', :'azi', '08:00', '17:00', false, false), (:ppt, 'peciu-nou', :'azi', '05:00', '13:00', false, false);
insert into public.cmd_comenzi (id, fel, client_nume, space_id, zi, ora, livrare, created_by) overriding system value values
  (9101, 'b2b', 'Client de probă A', null, :'azi', '11:00', 'Strada Probei 1', :b2b), (9102, 'b2b', 'Client de probă B', null, :'azi'::date + 1, '', 'Strada Probei 2', :b2b);
insert into public.cmd_linii (comanda_id, produs_nume, sectie, cantitate, unitate) values (9101, 'Croissant de probă', 'patiserie', 30, 'buc'), (9101, 'Pateu de probă', 'patiserie', 12, 'buc'), (9102, 'Foietaj de probă', 'patiserie', 2.5, 'kg');
update public.livrari set sofer = :log where comanda_id = 9101;
insert into public.semnalari (space_id, user_id, categorie, text, urgent) values ('dumbravita', :v, 'echipament', 'Frigiderul de probă face zgomot', true);
insert into public.evenimente (id, titlu, zi, ora_start, loc, creat_de) overriding system value values (9201, 'Eveniment de probă', :'azi'::date + 2, '18:00', 'Sala de probă', :b2b);
