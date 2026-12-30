-- 0071: ecranul „Firma azi” al conducerii, etapa 1. Numai funcții de citire peste tabelele care există; niciun tabel, nicio dată schimbată.
-- Vine după 0057-0070. Lipsa datelor dă „gri”, niciodată „verde” și niciodată 0.
-- Singura ușă este public.gm_azi(): cine nu are dreptul „complet” la rezultate primește refuz.
begin;

-- Starea unei locații într-o zi: excepția ei, apoi excepția tuturor, apoi programul săptămânal; o zi fără rând în programul săptămânal este zi închisă.
create or replace function horeca.gm_program(p_org uuid, p_loc text, p_zi date)
returns table (stare text, deschide time, inchide time, motiv text) language sql stable security definer set search_path to '' as $f$
  select coalesce(e.stare, case when exists (select 1 from horeca.location_schedule v where v.organization_id = p_org and v.location_id = p_loc and v.zi is null) then 'inchis' end), e.deschide, e.inchide, e.motiv
  from (select 1) x left join lateral (
    select v.stare, coalesce(v.deschide, h.opens) deschide, coalesce(v.inchide, h.closes) inchide, v.motiv
    from horeca.location_schedule v join horeca.locatii l on l.organization_id = v.organization_id and l.id = v.location_id
    left join public.space_hours h on h.space_id = l.portal_space_id and h.weekday = extract(isodow from p_zi)
    where v.organization_id = p_org and v.location_id = p_loc and (v.zi = p_zi or v.zi is null and v.zi_saptamana = extract(isodow from p_zi))
    order by v.zi is null, not v.specific limit 1) e on true $f$;

-- Prezența pe cele 8 blocuri. Magazinul se ia din locul turei; laboratorul, din secția omului sau din rolul lui.
create or replace function horeca.gm_prezenta(p_org uuid, p_acum timestamptz default now()) returns jsonb language sql stable security definer set search_path to '' as $f$
with p as (select p_acum at time zone 'Europe/Bucharest' loc),
rb (rol, bloc) as (values ('BRT','brutarie'),('PBR','brutarie'),('PBP','brutarie'),('PPT','patiserie'),('PCF','cofetarie'),('GD','depozit'),('LOG','logistica')),
om as (select f.user_id, f.full_name, coalesce((select min(s.sectie) from public.cmd_sectii_oameni s where s.user_id = f.user_id), rb.bloc,
      case when f.role_code = 'SP' then coalesce((select min(x.bloc) from public.profile_roles r join rb x on x.rol = r.role_code where r.user_id = f.user_id), 'de_stabilit') end) bloc
  from public.profiles f left join rb on rb.rol = f.role_code where f.active and f.role_code not in ('GM','AE','EC','ADM')),
tz as (select t.user_id, o.full_name, coalesce(o.bloc, t.space_id) bloc, t.starts, t.ends, c.venit, p.loc::time > t.starts + interval '10 minutes' and c.venit is null lipsa
  from p join public.shifts t on t.day = p.loc::date and not t.fara_pontaj join om o using (user_id)
  left join lateral (select min(c.clock_in) venit from public.clockings c where c.user_id = t.user_id and (c.clock_in at time zone 'Europe/Bucharest')::date = p.loc::date and c.clock_in <= p_acum) c on true),
pz as (select o.user_id, o.full_name, coalesce(o.bloc, c.space_id) bloc, min(c.clock_in) venit, bool_or(c.clock_out is null or c.clock_out > p_acum) inauntru
  from p join public.clockings c on (c.clock_in at time zone 'Europe/Bucharest')::date = p.loc::date and c.clock_in <= p_acum join om o using (user_id) group by 1, 2, 3),
-- o ieșire nepontată se vede și a doua zi, până o închide cineva
ie as (select o.full_name, coalesce(o.bloc, c.space_id) bloc, c.clock_in from public.clockings c join om o using (user_id) where c.clock_out is null and c.clock_in < p_acum - interval '14 hours' and c.clock_in > p_acum - interval '7 days'),
r as (select b.*, g.stare program, g.deschide, g.inchide, g.motiv, p.loc::time ora,
    (select count(*) from tz where tz.bloc = b.bloc) in_orar, (select count(*) from pz where pz.bloc = b.bloc and pz.inauntru) in_tura,
    (select min(pz.venit) at time zone 'Europe/Bucharest' from pz where pz.bloc = b.bloc)::time(0) primul,
    (select coalesce(jsonb_agg(jsonb_build_object('nume', tz.full_name, 'de_la', to_char(tz.starts, 'HH24:MI')) order by tz.starts, tz.full_name), '[]') from tz where tz.bloc = b.bloc and tz.lipsa) lipsesc,
    (select coalesce(jsonb_agg(jsonb_build_object('nume', ie.full_name, 'de_la', to_char(ie.clock_in at time zone 'Europe/Bucharest', 'DD.MM HH24:MI')) order by ie.clock_in), '[]') from ie where ie.bloc = b.bloc) iesiri
  from p cross join (values (1,'porumbescu','Porumbescu'),(2,'dumbravita','Dumbrăvița'),(3,'fructus','Fructus'),(4,'brutarie','Brutărie'),(5,'patiserie','Patiserie'),(6,'cofetarie','Cofetărie'),(7,'depozit','Depozit'),(8,'logistica','Logistică'),(9,'de_stabilit','Secție de stabilit')) b (ord, bloc, nume)
  left join horeca.locatii l on l.organization_id = p_org and l.portal_space_id = b.bloc and l.activa and l.tip = 'magazin'
  left join lateral horeca.gm_program(p_org, l.id, p.loc::date) g on l.id is not null)
select jsonb_agg(jsonb_build_object('bloc', bloc, 'nume', nume, 'magazin', ord <= 3, 'in_orar', in_orar, 'in_tura', in_tura, 'primul', to_char(primul, 'HH24:MI'), 'deschide', to_char(deschide, 'HH24:MI'), 'inchide', to_char(inchide, 'HH24:MI'), 'motiv', coalesce(motiv, ''), 'lipsesc', lipsesc, 'iesiri', iesiri,
  'stare', case when ord = 9 then 'gri'
    when ord <= 3 and program is null or program = 'propus' then 'gri'
    when ord <= 3 and program = 'inchis' then case when iesiri <> '[]' then 'galben' else 'inchis' end
    when ord <= 3 and primul is null and ora >= deschide and ora < inchide then 'rosu'
    when lipsesc <> '[]' or iesiri <> '[]' or ord <= 3 and (in_orar = 0 or primul > deschide) then 'galben'
    when ord <= 3 and primul is null then 'urmeaza'
    when ord > 3 and in_orar = 0 and primul is null then 'gri'
    when primul is null then 'urmeaza' else 'verde' end) order by ord)
from r where ord < 9 or in_orar > 0 or primul is not null $f$;

-- Ultima zi încheiată, cu TVA. Fără prag stabilit („vanzari_sub_medie_pct”) se arată diferența, fără verdict.
create or replace function horeca.gm_vanzari(p_org uuid, p_acum timestamptz default now()) returns jsonb language sql stable security definer set search_path to '' as $f$
with p as (select (p_acum at time zone 'Europe/Bucharest')::date azi, (select x.valoare from horeca.parametri x where x.organization_id = p_org and x.cod = 'vanzari_sub_medie_pct' and x.valabil_de_la <= (p_acum at time zone 'Europe/Bucharest')::date order by x.valabil_de_la desc limit 1) prag),
z as (select v.locatie_id, v.data_business zi, sum(v.valoare_cu_tva) lei from p join horeca.vanzari v on v.organization_id = p_org and v.tip_linie in ('vanzare','retur') and v.data_business < p.azi group by 1, 2),
u as (select max(zi) zi from z),
m as (select l.id, l.nume, (select lei from z, u where z.locatie_id = l.id and z.zi = u.zi) lei, (select avg(q.lei) from (select z.lei from z, u where z.locatie_id = l.id and z.zi < u.zi and extract(isodow from z.zi) = extract(isodow from u.zi) order by z.zi desc limit 4) q) medie,
    (select count(*) from (select 1 from z, u where z.locatie_id = l.id and z.zi < u.zi and extract(isodow from z.zi) = extract(isodow from u.zi) limit 4) q) zile, (select g.stare from u, horeca.gm_program(p_org, l.id, u.zi) g) program
  from horeca.locatii l where l.organization_id = p_org and l.activa and l.tip = 'magazin'),
-- un magazin închis în ziua aceea nu intră în comparație; unul deschis fără vânzări lasă totalul necunoscut
t as (select count(*) filter (where lei is null and program is distinct from 'inchis') fara, sum(lei) lei, sum(medie) filter (where lei is not null) medie, bool_and(medie is not null) filter (where lei is not null) tot_medie, min(zile) filter (where lei is not null) zile from m),
d as (select t.*, case when fara = 0 then t.lei end total, case when fara = 0 and tot_medie then round(100 * (t.lei / nullif(t.medie, 0) - 1), 1) end pct from t)
select jsonb_build_object('zi', u.zi, 'total', round(d.total, 2), 'pct', d.pct, 'zile_in_medie', d.zile, 'fara', d.fara,
  'inainte', (select jsonb_build_object('zi', q.zi, 'total', q.lei) from (select z.zi, round(sum(z.lei), 2) lei from z, u where z.zi < u.zi group by 1 order by 1 desc limit 1) q),
  'magazine', (select coalesce(jsonb_agg(jsonb_build_object('nume', nume, 'lei', round(lei, 2), 'pct', case when lei is not null then round(100 * (lei / nullif(medie, 0) - 1), 1) end, 'inchis', program = 'inchis') order by nume), '[]') from m),
  'stare', case when d.total is null then 'gri' when p.prag is null or d.pct is null then 'info' when d.pct < -p.prag then 'galben' else 'verde' end) from p, u, d $f$;

-- Planul de azi pe secție. Patiseria coaptă la Porumbescu și Fructus ține de artizani. Realizatul rămâne gol: nu se scrie încă nicăieri (cmag_linii.trimis este cantitatea comandată, nu cea făcută).
create or replace function horeca.gm_productie(p_org uuid, p_acum timestamptz default now()) returns jsonb language sql stable security definer set search_path to '' as $f$
with p as (select (p_acum at time zone 'Europe/Bucharest')::date zi),
l as (select case when m.sectie = 'patiserie' and m.space_id in ('porumbescu','fructus') then 'artizani' else m.sectie end sectie, m.unitate, coalesce(m.schimbat, m.aprobat, m.fix) plan, null::numeric realizat from p join public.cmag_linii m on m.zi = p.zi
  union all select k.sectie, k.unitate, k.cantitate, null::numeric from p join public.cmd_comenzi c on c.zi = p.zi and c.stare = 'trimisa' and c.fel <> 'magazin' join public.cmd_linii k on k.comanda_id = c.id and k.stare <> 'refuzata'),
g as (select s.ord, s.nume, l.unitate, sum(l.plan) plan, count(l.plan) linii, count(l.realizat) confirmate, sum(l.realizat) realizat
  from (values (1,'brutarie','Brutărie'),(2,'patiserie','Patiserie'),(3,'cofetarie','Cofetărie'),(4,'artizani','Artizani, coacere')) s (ord, cod, nume) left join l on l.sectie = s.cod group by 1, 2, 3)
select jsonb_agg(jsonb_build_object('nume', nume, 'unitate', unitate, 'plan', plan, 'realizat', case when linii > 0 and confirmate = linii then realizat end,
  'stare', case when linii = 0 or confirmate < linii then 'gri' when realizat < plan then 'galben' else 'verde' end) order by ord, unitate) from g $f$;

-- Livrările de azi, cele rămase deschise din urmă și diferențele din comanda de mâine.
create or replace function horeca.gm_livrari(p_org uuid, p_acum timestamptz default now()) returns jsonb language sql stable security definer set search_path to '' as $f$
with p as (select (p_acum at time zone 'Europe/Bucharest')::date azi),
v as (select v.*, f.full_name sofer_nume, coalesce(nullif(v.titlu, ''), nullif(v.unde, ''), s.name, 'fără loc') loc from p join public.livrari v on v.stare <> 'anulata' and (v.zi = p.azi or v.zi < p.azi and v.stare in ('de_facut','pe_drum','problema')) left join public.profiles f on f.user_id = v.sofer left join public.spaces s on s.id = v.space_id)
select jsonb_build_object('azi', (select count(*) from v where zi = p.azi), 'livrate', (select count(*) from v where zi = p.azi and stare = 'livrat'), 'pe_drum', (select count(*) from v where zi = p.azi and stare = 'pe_drum'),
  'probleme', (select coalesce(jsonb_agg(jsonb_build_object('loc', loc, 'sofer', sofer_nume, 'ce', problema)), '[]') from v where zi = p.azi and stare = 'problema'),
  'vechi', (select coalesce(jsonb_agg(jsonb_build_object('loc', loc, 'sofer', sofer_nume, 'zi', zi) order by zi, id), '[]') from v where zi < p.azi),
  'comanda', (select jsonb_build_object('mod', c.mod, 'pornit', c.agent_pornit, 'vizibila', public.cmag_vizibil(p.azi + 1), 'diferente', case when public.cmag_vizibil(p.azi + 1) then (select count(*) from public.cmag_diferente(p.azi + 1)) end, 'ora_limita', (select to_char(ora_limita, 'HH24:MI') from public.cmd_setari where id = 1)) from public.cmag_setari c where c.id = 1)) from p $f$;

-- Zilele deschise ale lunii, baza pragului de rentabilitate. O zi „propusă” nu se numără până nu e confirmată.
create or replace function horeca.gm_zile_deschise(p_org uuid, p_acum timestamptz default now()) returns jsonb language sql stable security definer set search_path to '' as $f$
with p as (select date_trunc('month', p_acum at time zone 'Europe/Bucharest')::date luna),
z as (select l.id, l.nume, d::date zi, g.stare from p join horeca.locatii l on l.organization_id = p_org and l.activa and l.tip = 'magazin' cross join generate_series(p.luna, p.luna + interval '1 month - 1 day', interval '1 day') d left join lateral horeca.gm_program(p_org, l.id, d::date) g on true)
select jsonb_build_object('luna', (select luna from p), 'magazine', coalesce((select jsonb_agg(jsonb_build_object('nume', nume, 'deschise', d, 'fara_program', f, 'de_confirmat', c) order by nume)
  from (select nume, count(*) filter (where stare = 'deschis') d, count(*) filter (where stare is null) f, coalesce(jsonb_agg(zi order by zi) filter (where stare = 'propus'), '[]') c from z group by id, nume) q), '[]'),
  'investitii', (select count(*) from horeca.location_investments i where i.organization_id = p_org and i.status = 'activa')) $f$;

-- P&L 4 + 1: numai starea ultimului calcul. Cifrele rămân în „Rezultatele”, o singură sursă.
create or replace function horeca.gm_pnl(p_org uuid, p_acum timestamptz default now()) returns jsonb language sql stable security definer set search_path to '' as $f$
with p as (select date_trunc('month', p_acum at time zone 'Europe/Bucharest')::date luna),
u (ord, nivel, id, nume) as (values (1,'magazin','PORUMBESCU','Porumbescu'),(2,'magazin','FRUCTUS','Fructus + Cafe'),(3,'magazin','DUMBRAVITA','Dumbrăvița + Perla'),(4,'b2b_evenimente','B2B','B2B și Evenimente'),(5,'consolidat',null,'Consolidat')),
s as (select u.*, x.id snap, x.status, x.reconciliat, x.perioada_end, x.progres_breakeven_pct, x.roi_operational_simplu_pct, x.indicatori -> 'scurt' ->> 'ebitda' rezultat from u cross join p left join lateral (select * from horeca.pnl_snapshots q
  where q.organization_id = p_org and q.perioada_start = p.luna and q.nivel = u.nivel and coalesce(q.location_id, q.production_unit) is not distinct from u.id order by q.calculat_la desc limit 1) x on true)
select jsonb_agg(jsonb_build_object('nume', nume, 'pana_la', perioada_end, 'rezultat', rezultat::numeric, 'progres', progres_breakeven_pct, 'roi', roi_operational_simplu_pct,
  'stare', case when snap is null then 'gri' when status <> 'verificat' or not reconciliat or exists (select 1 from horeca.pnl_lines l where l.snapshot_id = snap and l.status_sursa <> 'ok') then 'galben' else 'verde' end) order by ord) from s $f$;

create or replace function horeca.gm_rebut(p_org uuid, p_acum timestamptz default now()) returns jsonb language sql stable security definer set search_path to '' as $f$
select coalesce(jsonb_agg(jsonb_build_object('loc', s.name, 'ce', b.nume, 'cantitate', b.cantitate, 'unitate', b.unitate) order by s.position, b.id), '[]')
from public.rebut_linii b join public.spaces s on s.id = b.space_id where b.zi = (p_acum at time zone 'Europe/Bucharest')::date $f$;

-- Gatekeeper: ce e de lămurit și ce sursă nu a adus încă nimic.
create or replace function horeca.gm_date(p_org uuid) returns jsonb language sql stable security definer set search_path to '' as $f$
with n as (select (select count(*) from horeca.pnl_snapshots x where x.organization_id = p_org) calcule,
  (select count(*) from horeca.pnl_lines l where l.organization_id = p_org and l.status_sursa <> 'ok' and l.snapshot_id in (select distinct on (nivel, coalesce(location_id, production_unit)) id from horeca.pnl_snapshots where organization_id = p_org order by nivel, coalesce(location_id, production_unit), perioada_start desc, calculat_la desc)) de_stabilit,
  (select count(*) from horeca.bonuri_corectie b where b.organization_id = p_org and b.rezolvat_la is null) bonuri,
  (select coalesce(jsonb_agg(jsonb_build_object('titlu', v.titlu, 'text', v.text, 'zi', v.zi) order by v.zi), '[]') from horeca.vanzari_auto_probleme v where v.organization_id = p_org and v.inchisa_la is null) probleme,
  (select coalesce(jsonb_agg(jsonb_build_object('nume', v.nume, 'zile', v.zile_lipsa + v.zile_oprite) order by v.nume) filter (where v.zile_lipsa + v.zile_oprite > 0), '[]') from horeca.v_vanzari_la_zi v where v.organization_id = p_org) zile_lipsa,
  (select coalesce(jsonb_agg(distinct a.sursa || ', ' || replace(a.raport, '_', ' ')), '[]') from horeca.surse_autoritare a where a.organization_id = p_org and not exists (select 1 from horeca.importuri i where i.organization_id = p_org and i.sursa = a.sursa and i.raport = a.raport and i.status like 'acceptat%')) surse_goale)
select to_jsonb(n) || jsonb_build_object('stare', case when zile_lipsa <> '[]' then 'rosu' when bonuri + de_stabilit > 0 or probleme <> '[]' then 'galben' when calcule = 0 or surse_goale <> '[]' then 'gri' else 'verde' end) from n $f$;

-- Alertele critice de azi, cel mult 3, și dacă fiecare paznic este setat: „nicio alertă” spune ceva numai când paznicii pot suna.
create or replace function horeca.gm_alerte(p_org uuid, p_acum timestamptz default now()) returns jsonb language sql stable security definer set search_path to '' as $f$
with p as (select (p_acum at time zone 'Europe/Bucharest')::date azi)
select jsonb_build_object('critice', (select coalesce(jsonb_agg(jsonb_build_object('unde', q.unitate, 'ce', q.mesaj, 'la', to_char(q.creat_la at time zone 'Europe/Bucharest', 'HH24:MI')) order by q.creat_la), '[]') from (select s.* from horeca.semnale s where s.organization_id = p_org and s.nivel = 'critical' and p.azi = any (s.pe_loc_zile) order by s.creat_la limit 3) q),
  'nesetate', (select coalesce(jsonb_agg(x.nume order by x.ord), '[]') from (values (1, 'stoc 0 la un ingredient critic', exists (select 1 from horeca.ingrediente_critice i where i.organization_id = p_org and i.activ)),
      (2, 'pierdere peste prag', exists (select 1 from horeca.parametri a where a.organization_id = p_org and split_part(a.cod, '.', 1) = 'pierdere_zi_prag')),
      (3, 'locație închisă neanunțat', exists (select 1 from horeca.parametri a where a.organization_id = p_org and a.cod = 'inchis_dupa_minute'))) x (ord, nume, setat) where not x.setat)) from p $f$;

-- 30 de zile: evenimente, comenzile clienților, traininguri, program special. Ce nu e confirmat se spune.
create or replace function horeca.gm_calendar(p_org uuid, p_acum timestamptz default now()) returns jsonb language sql stable security definer set search_path to '' as $f$
with p as (select (p_acum at time zone 'Europe/Bucharest')::date azi),
x as (select e.zi, to_char(e.ora_start, 'HH24:MI') ora, 'eveniment' fel, e.titlu, coalesce(nullif(e.client, ''), '') cine, e.loc unde, false de_confirmat, null::bigint id from public.evenimente e where not e.anulat
  union all select c.zi, c.ora, 'comanda', coalesce(nullif(c.client_nume, ''), 'Client'), coalesce(f.full_name, ''), case when c.livrare <> '' then 'livrare, ' || c.livrare else 'ridicare' end, exists (select 1 from public.cmd_linii l where l.comanda_id = c.id and l.stare = 'noua'), c.id
    from public.cmd_comenzi c left join public.profiles f on f.user_id = c.created_by where c.stare = 'trimisa' and c.fel not in ('magazin','intern')
  union all select t.day, to_char(min(t.starts), 'HH24:MI'), 'training', coalesce(nullif(t.note, ''), 'Training'), count(*) || case when count(*) = 1 then ' om' when count(*) % 100 between 1 and 19 then ' oameni' else ' de oameni' end, s.name, false, null from public.shifts t join public.spaces s on s.id = t.space_id where t.fara_pontaj group by t.day, t.note, s.name
  union all select z.zi, null, 'program', case when z.motiv <> '' then z.motiv when z.stare = 'inchis' then 'închis' else 'program special' end, '', string_agg(l.nume, ', ' order by l.nume), false, null
    from horeca.zile_program z join horeca.locatii l on l.organization_id = z.organization_id and l.id = z.locatie_id where z.organization_id = p_org and z.stare <> 'propus' group by z.zi, z.motiv, z.stare
  -- o sărbătoare propusă contează numai dacă nu există deja o hotărâre pe magazin
  union all select z.zi, null, 'program', z.motiv, '', 'deschis sau închis?', true, null from horeca.zile_program z where z.organization_id = p_org and z.stare = 'propus' and z.locatie_id is null
    and exists (select 1 from horeca.locatii l, horeca.gm_program(p_org, l.id, z.zi) g where l.organization_id = p_org and l.activa and l.tip = 'magazin' and g.stare = 'propus'))
select coalesce(jsonb_agg(to_jsonb(x) order by x.zi, x.ora nulls last, x.fel, x.unde), '[]') from x, p where x.zi between p.azi and p.azi + 30 $f$;

-- Același pas nefăcut de cel puțin 3 ori în 14 zile.
create or replace function horeca.gm_se_repeta(p_org uuid, p_acum timestamptz default now()) returns jsonb language sql stable security definer set search_path to '' as $f$
with q as (select s.name unde, r.title fisa, r.steps -> m.idx ->> 't' pas, count(*) ori, (array_agg(m.note order by r.day desc) filter (where m.note <> ''))[1] motiv
  from public.checklist_runs r join public.checklist_marks m on m.run_id = r.id and m.status = 'nefacut' join public.spaces s on s.id = r.space_id
  where r.day > (p_acum at time zone 'Europe/Bucharest')::date - 14 and r.day <= (p_acum at time zone 'Europe/Bucharest')::date group by 1, 2, 3 having count(*) >= 3)
select coalesce(jsonb_agg(to_jsonb(q) order by q.ori desc, q.unde, q.pas), '[]') from q $f$;

create or replace function public.gm_azi() returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare o uuid := horeca.cifre_org();
begin
  if o is null or horeca.pnl_drept(o) is distinct from 'complet' then raise exception 'Pagina este numai pentru conducere.' using errcode = '42501'; end if;
  return jsonb_build_object('citit_la', now(), 'prezenta', horeca.gm_prezenta(o), 'vanzari', horeca.gm_vanzari(o), 'productie', horeca.gm_productie(o), 'livrari', horeca.gm_livrari(o),
    'zile', horeca.gm_zile_deschise(o), 'pnl', horeca.gm_pnl(o), 'rebut', horeca.gm_rebut(o), 'date', horeca.gm_date(o), 'alerte', horeca.gm_alerte(o), 'calendar', horeca.gm_calendar(o), 'repeta', horeca.gm_se_repeta(o));
end $f$;

do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where p.proname like 'gm\_%' and n.nspname = 'horeca' or p.proname = 'gm_azi' and n.nspname = 'public' loop
    execute format('revoke all on function %s from public, anon, authenticated', f); end loop; end $$;
grant execute on function public.gm_azi() to authenticated;
commit;
