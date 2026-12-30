-- 0073: ecranul comenzilor B2B și al evenimentelor. Vine după 0071 (Firma azi) și 0072 (închiderea accesului AE).
-- Starea comenzii se calculează din ce au făcut oamenii și nu se scrie nicăieri. Fără preț aprobat, valoarea este „de_stabilit”; fără capacitate maximă, alerta este gri.
-- Nimic nu se trimite clientului. Facturarea nu este aici.
begin;
-- ===== 1. Structura: numai ce lipsește, pe tabelele care există =====
-- Calendarul și capacitatea: coloanele propuse în ecranul GM care nu au intrat în 0071.
alter table public.evenimente add column if not exists tip text not null default 'intern' check (tip in ('b2b','comanda_speciala','sarbatoare','intern','sezon')), add column if not exists valoare numeric(14,2),
  add column if not exists status text not null default 'propus' check (status in ('propus','confirmat','livrat','anulat')), add column if not exists space_id text references public.spaces(id), add column if not exists comanda_id bigint references public.cmd_comenzi(id);
alter table public.cmd_comenzi add column if not exists valoare numeric(14,2);
create table if not exists public.capacitate_sectie (organization_id uuid not null references horeca.organizations(id), sectie text not null references public.cmd_sectii(cod), unitate text not null default 'buc', maxim_pe_zi numeric not null check (maxim_pe_zi > 0), primary key (organization_id, sectie, unitate));
alter table public.capacitate_sectie enable row level security; revoke all on public.capacitate_sectie from public, anon, authenticated;
-- Comanda: ora predării către șofer și confirmarea scrisă a clientului. „amprenta” spune ce variantă a confirmat clientul.
alter table public.cmd_comenzi add column ora_predare time, add column if not exists contact text not null default '', add column if not exists pentru_sofer text not null default '', add column confirmat_la timestamptz, add column confirmat_de uuid references public.profiles(user_id) on delete set null,
  add column confirmat_amprenta text,
  add check ((confirmat_la is null) = (confirmat_amprenta is null));
-- Linia: Done-ul secției, lângă răspunsul ei.
alter table public.cmd_linii add column gata_de uuid references public.profiles(user_id) on delete set null, add column gata_la timestamptz;
-- Avansul: fără minimul din setări (cel puțin 20% din total, cu TVA) comanda B2B nu se confirmă. Coloana veche cmd_comenzi.avans rămâne a comenzilor din magazin; formularul B2B o golește la fiecare salvare.
alter table public.cmd_setari add column avans_b2b_pct numeric(5,2) not null default 20 check (avans_b2b_pct between 20 and 100);
create table public.cmd_avansuri (id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), comanda_id bigint not null references public.cmd_comenzi(id) on delete cascade, suma numeric(12,2) not null check (suma > 0),
  de uuid not null default auth.uid(), la timestamptz not null default now(), anulat_de uuid, anulat_la timestamptz, check ((anulat_de is null) = (anulat_la is null)));
create index on public.cmd_avansuri (comanda_id) where anulat_la is null;
-- Cine nu plătește avans: clientul cu contract ȘI program zilnic, inclusiv la comenzile în plus. Le scrie B2B, le confirmă un GM; nescris sau neconfirmat înseamnă că se cere avans.
-- Un rând nou îl închide pe cel vechi, nimic nu se șterge: se vede cine a scris, cine a confirmat și când.
create table public.cmd_client_conditii (id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), client_id bigint not null references public.cmd_clienti(id), contract boolean not null, program_zilnic boolean not null,
  de uuid not null default auth.uid(), la timestamptz not null default now(), confirmat_de uuid, confirmat_la timestamptz, inchis_de uuid, inchis_la timestamptz, check ((confirmat_de is null) = (confirmat_la is null)), check ((inchis_de is null) = (inchis_la is null)), check (confirmat_la is null or contract and program_zilnic));
create unique index on public.cmd_client_conditii (client_id) where inchis_la is null;

-- Prețuri: client_id gol = preț standard. Orice preț nou așteaptă aprobarea GM.
create table public.cmd_preturi (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), produs_id bigint not null references public.cmd_produse(id), client_id bigint references public.cmd_clienti(id) on delete cascade,
  unitate text not null, pret_fara_tva numeric(12,4) not null check (pret_fara_tva > 0), cota_tva numeric(5,2) not null check (cota_tva between 0 and 30), valabil_de_la date not null,
  status text not null default 'propus' check (status in ('propus','aprobat','respins')), motiv text not null default '', propus_de uuid not null default auth.uid(), propus_la timestamptz not null default now(), decis_de uuid, decis_la timestamptz,
  check ((status = 'propus') = (decis_la is null)));
create index on public.cmd_preturi (produs_id, client_id, valabil_de_la desc) where status = 'aprobat';

-- Întrebarea de după eveniment, la 24-48 de ore.
create table public.cmd_urmarire (comanda_id bigint primary key references public.cmd_comenzi(id) on delete cascade, organization_id uuid not null references horeca.organizations(id), multumit boolean not null, nota text not null default '', de uuid not null default auth.uid(), la timestamptz not null default now(), check (multumit or length(trim(nota)) >= 3));

-- Sarcini cu termen, pe agenda existentă. Comun cu ecranul responsabililor (om) și al fabricii (secție): nu se face alt tabel.
alter table public.agenda_sarcini add column pentru uuid references public.profiles(user_id) on delete cascade, add column sectie text references public.cmd_sectii(cod), add column termen date;
alter table public.agenda_sarcini drop constraint agenda_sarcini_ritm_check, add constraint agenda_sarcini_ritm_check check (ritm in ('zilnic','saptamanal','lunar','la_nevoie','o_data')),
  add check (ritm <> 'o_data' or (termen is not null and num_nonnulls(pentru, sectie) = 1));

do $$ declare t text; begin
  foreach t in array array['public.cmd_preturi','public.cmd_urmarire','public.cmd_avansuri','public.cmd_client_conditii'] loop
    execute format('alter table %s enable row level security', t); execute format('revoke all on %s from public, anon, authenticated', t);   -- fără politici: se intră numai prin funcțiile de mai jos
  end loop; end $$;

-- ===== 2. Cine ce are voie =====
create function public.cb2b_drept() returns text language sql stable security definer set search_path to '' as $f$
  select case when not public.is_member() then null when 'GM' in (select public.my_roles()) then 'gm' when 'CB2B' in (select public.my_roles()) then 'cb2b' end $f$;
create function public.cb2b_anunta(p_rol text, p_kind text, p_titlu text, p_text text, p_url text) returns void language sql security definer set search_path to '' as $f$
  insert into public.notifications (user_id, kind, title, body, url) select p.user_id, p_kind, p_titlu, left(p_text, 400), p_url from public.profiles p
  where p.active and p.user_id is distinct from auth.uid() and p_rol in (select public.rolurile_omului(p.user_id)) $f$;

-- ===== 3. Starea comenzii se calculează din fapte; nu se scrie nicăieri =====
-- Valoarea = cantitate x preț aprobat (al clientului, altfel standard), la ziua livrării. Un preț lipsă face valoarea „de stabilit”, nu mai mică.
create function horeca.cb2b_valoare(p_id bigint) returns jsonb language sql stable security definer set search_path to '' as $f$
  with l as (select k.produs_id, k.produs_nume, k.unitate, k.cantitate, r.pret_fara_tva, r.cota_tva from public.cmd_comenzi c join public.cmd_linii k on k.comanda_id = c.id and k.stare <> 'refuzata'
    left join lateral (select x.pret_fara_tva, x.cota_tva from public.cmd_preturi x where x.produs_id = k.produs_id and x.unitate = k.unitate and x.status = 'aprobat' and x.valabil_de_la <= c.zi and (x.client_id = c.client_id or x.client_id is null)
      order by x.client_id is null, x.valabil_de_la desc, x.id desc limit 1) r on true where c.id = p_id)
  select case when count(*) = 0 or count(*) > count(pret_fara_tva) then jsonb_build_object('stare', 'de_stabilit', 'fara_pret', coalesce(jsonb_agg(jsonb_build_object('produs_id', produs_id, 'produs', produs_nume, 'unitate', unitate) order by produs_nume) filter (where pret_fara_tva is null), '[]'))
    else jsonb_build_object('stare', 'ok', 'fara_tva', round(sum(round(cantitate * pret_fara_tva, 2)), 2), 'cu_tva', round(sum(round(cantitate * pret_fara_tva * (1 + cota_tva / 100), 2)), 2)) end from l $f$;

create function horeca.cb2b_amprenta(p_id bigint) returns text language sql stable security definer set search_path to '' as $f$
  select md5(jsonb_build_array(c.zi, c.ora, c.livrare, (select jsonb_agg(jsonb_build_array(l.produs_nume, l.cantitate, l.unitate, l.detalii) order by l.produs_nume, l.id) from public.cmd_linii l where l.comanda_id = c.id),
    horeca.cb2b_valoare(c.id))::text) from public.cmd_comenzi c where c.id = p_id $f$;

-- Avansul cerut și cel primit. Fără valoare nu există minim, deci nici confirmare. Dacă un contract se încheie, comanda confirmată cât era în vigoare rămâne confirmată; dacă aceea se schimbă, cere avans.
create function horeca.cb2b_avans(p_id bigint) returns jsonb language sql stable security definer set search_path to '' as $f$
  with x as (select s.avans_b2b_pct pct, round(ceil((horeca.cb2b_valoare(p_id)->>'cu_tva')::numeric * s.avans_b2b_pct) / 100, 2) minim, (select coalesce(sum(a.suma), 0) from public.cmd_avansuri a where a.comanda_id = p_id and a.anulat_la is null) primit,
    (select jsonb_build_object('de', public.nume_om(u.confirmat_de), 'la', (u.confirmat_la at time zone 'Europe/Bucharest')::date) from public.cmd_comenzi c join public.cmd_client_conditii u on u.client_id = c.client_id where c.id = p_id and u.confirmat_la is not null
      and (u.inchis_la is null or c.confirmat_la between u.confirmat_la and u.inchis_la and c.confirmat_amprenta = horeca.cb2b_amprenta(c.id)) order by u.id desc limit 1) scutit,
    (select jsonb_build_object('contract', u.contract, 'program_zilnic', u.program_zilnic, 'confirmat', u.confirmat_la is not null) from public.cmd_comenzi c join public.cmd_client_conditii u on u.client_id = c.client_id and u.inchis_la is null where c.id = p_id) conditii
    from public.cmd_setari s where s.id = 1)
  select jsonb_build_object('pct', pct, 'minim', minim, 'primit', primit, 'scutit', scutit, 'conditii', conditii, 'lipsa', case when scutit is null then greatest(minim - primit, 0) else 0 end, 'ok', minim is not null and (scutit is not null or primit >= minim)) from x $f$;

create function horeca.cb2b_stare(p_id bigint, p_acum timestamptz default now()) returns text language sql stable security definer set search_path to '' as $f$
  select case when c.stare = 'anulata' then 'anulat' when v.stare = 'livrat' then 'livrat' when v.stare = 'problema' then 'problema'
    when k.refuzate > 0 then 'refuzat' when k.total = 0 or k.noi > 0 then 'asteapta_productia'
    when c.confirmat_amprenta is distinct from horeca.cb2b_amprenta(c.id) or not (horeca.cb2b_avans(c.id)->>'ok')::boolean then 'de_confirmat_client'
    when k.gata = k.total then 'pregatit'
    when p_acum at time zone 'Europe/Bucharest' >= c.zi - 1 + s.ora_limita then 'in_productie'   -- planul zilei s-a închis la ora-limită din ziua dinainte
    else 'confirmat' end
  from public.cmd_comenzi c join public.cmd_setari s on s.id = 1 left join public.livrari v on v.comanda_id = c.id
  cross join lateral (select count(*) total, count(*) filter (where l.stare = 'refuzata') refuzate, count(*) filter (where l.stare = 'noua') noi, count(*) filter (where l.gata_la is not null) gata from public.cmd_linii l where l.comanda_id = c.id) k
  where c.id = p_id $f$;

-- ===== 4. Încărcarea secțiilor: o singură socoteală, pentru calendarul B2B și pentru alerta conducerii =====
create function horeca.incarcare_sectii(p_de date, p_pana date) returns table (zi date, sectie text, nume text, unitate text, obisnuit numeric, zile_in_medie int, b2b numeric, maxim numeric, stare text) language sql stable security definer set search_path to '' as $f$
  with o as (select public.cmag_org() org),
  prag as (select (select x.valoare from horeca.parametri x, o where x.organization_id = o.org and x.cod = 'capacitate_atentie_pct' order by x.valabil_de_la desc limit 1) pct),
  mag as (select l.zi, l.sectie, l.unitate, sum(coalesce(l.schimbat, l.aprobat, l.fix)) q from public.cmag_linii l where l.zi between p_de - 35 and p_pana group by 1, 2, 3),
  com as (select c.zi, l.sectie, l.unitate, sum(l.cantitate) q from public.cmd_comenzi c join public.cmd_linii l on l.comanda_id = c.id and l.stare <> 'refuzata' where c.zi between p_de and p_pana and c.stare = 'trimisa' group by 1, 2, 3),
  -- producția obișnuită: comanda magazinelor, dacă există deja; altfel media ultimelor cel mult 4 zile la fel
  z as (select d::date zi, u.sectie, u.unitate from generate_series(p_de, p_pana, interval '1 day') d cross join (select sectie, unitate from mag union select sectie, unitate from com) u),
  r as (select z.*, coalesce((select m.q from mag m where (m.zi, m.sectie, m.unitate) = (z.zi, z.sectie, z.unitate)), h.q) obisnuit, case when exists (select 1 from mag m where (m.zi, m.sectie, m.unitate) = (z.zi, z.sectie, z.unitate)) then 0 else h.n end::int n,
      coalesce((select c.q from com c where (c.zi, c.sectie, c.unitate) = (z.zi, z.sectie, z.unitate)), 0) b2b, (select k.maxim_pe_zi from public.capacitate_sectie k, o where k.organization_id = o.org and k.sectie = z.sectie and k.unitate = z.unitate) maxim
    from z left join lateral (select round(avg(y.q), 1) q, count(*) n from (select m.q from mag m where m.sectie = z.sectie and m.unitate = z.unitate and m.zi < z.zi and m.zi < p_de and extract(isodow from m.zi) = extract(isodow from z.zi) order by m.zi desc limit 4) y) h on true)
  select r.zi, r.sectie, s.nume, r.unitate, r.obisnuit, r.n, r.b2b, r.maxim, case when r.maxim is null or r.obisnuit is null then 'gri' when r.obisnuit + r.b2b > r.maxim then 'rosu' when r.obisnuit + r.b2b >= r.maxim * prag.pct / 100 then 'galben' else 'verde' end
  from r join public.cmd_sectii s on s.cod = r.sectie cross join prag where r.b2b > 0 or r.maxim is not null $f$;

-- Aliniere cu ecranul GM: aceleași nume și aceeași formă, cu starea adevărată în loc de „de_stabilit” și cu aceeași socoteală de capacitate.
create or replace function horeca.gm_capacitate(p_acum timestamptz default now()) returns jsonb language sql stable security definer set search_path to '' as $f$
  with p as (select public.cmag_org() org, (p_acum at time zone 'Europe/Bucharest')::date azi)
  select jsonb_build_object('sectii_fara_maxim', (select count(*) from public.cmd_sectii s, p where s.cod <> 'depozit' and not exists (select 1 from public.capacitate_sectie m where m.organization_id = p.org and m.sectie = s.cod)),
    'depasiri', (select coalesce(jsonb_agg(jsonb_build_object('zi', i.zi, 'sectie', i.sectie, 'unitate', i.unitate, 'cerut', i.obisnuit + i.b2b, 'maxim', i.maxim) order by i.zi, i.sectie), '[]') from p, horeca.incarcare_sectii(p.azi, p.azi + 30) i where i.stare = 'rosu')) $f$;
-- Definiția din 0071, cu aceleași chei și valori; în plus numai comanda_id și stare.
create or replace function horeca.gm_calendar(p_org uuid, p_acum timestamptz default now()) returns jsonb language sql stable security definer set search_path to '' as $f$
with p as (select (p_acum at time zone 'Europe/Bucharest')::date azi),
x as (select e.zi, to_char(e.ora_start, 'HH24:MI') ora, 'eveniment' fel, e.titlu, coalesce(nullif(e.client, ''), '') cine, e.loc unde, false de_confirmat, null::bigint id, e.comanda_id, coalesce(horeca.cb2b_stare(e.comanda_id, p_acum), e.status) stare from public.evenimente e where not e.anulat
  union all select c.zi, c.ora, 'comanda', coalesce(nullif(c.client_nume, ''), 'Client'), coalesce(f.full_name, ''), case when c.livrare <> '' then 'livrare, ' || c.livrare else 'ridicare' end, exists (select 1 from public.cmd_linii l where l.comanda_id = c.id and l.stare = 'noua'), c.id, c.id, case when c.fel = 'b2b' then horeca.cb2b_stare(c.id, p_acum) else c.stare end
    from public.cmd_comenzi c left join public.profiles f on f.user_id = c.created_by where c.stare = 'trimisa' and c.fel not in ('magazin','intern')
      -- comanda legată de un eveniment apare o singură dată, ca eveniment
      and not exists (select 1 from public.evenimente e where e.comanda_id = c.id and not e.anulat)
  union all select t.day, to_char(min(t.starts), 'HH24:MI'), 'training', coalesce(nullif(t.note, ''), 'Training'), count(*) || case when count(*) = 1 then ' om' when count(*) % 100 between 1 and 19 then ' oameni' else ' de oameni' end, s.name, false, null, null, null from public.shifts t join public.spaces s on s.id = t.space_id where t.fara_pontaj group by t.day, t.note, s.name
  union all select z.zi, null, 'program', case when z.motiv <> '' then z.motiv when z.stare = 'inchis' then 'închis' else 'program special' end, '', string_agg(l.nume, ', ' order by l.nume), false, null, null, null
    from horeca.zile_program z join horeca.locatii l on l.organization_id = z.organization_id and l.id = z.locatie_id where z.organization_id = p_org and z.stare <> 'propus' group by z.zi, z.motiv, z.stare
  -- o sărbătoare propusă contează numai dacă nu există deja o hotărâre pe magazin
  union all select z.zi, null, 'program', z.motiv, '', 'deschis sau închis?', true, null, null, null from horeca.zile_program z where z.organization_id = p_org and z.stare = 'propus' and z.locatie_id is null
    and exists (select 1 from horeca.locatii l, horeca.gm_program(p_org, l.id, z.zi) g where l.organization_id = p_org and l.activa and l.tip = 'magazin' and g.stare = 'propus'))
select coalesce(jsonb_agg(to_jsonb(x) order by x.zi, x.ora nulls last, x.fel, x.unde), '[]') from x, p where x.zi between p.azi and p.azi + 30 $f$;

-- ===== 5. Citirea ecranului: o singură ușă =====
create function horeca.cb2b_comenzi(p_acum timestamptz) returns jsonb language sql stable security definer set search_path to '' as $f$
  with p as (select (p_acum at time zone 'Europe/Bucharest')::date azi),
  b as (select c.*, p.azi, horeca.cb2b_stare(c.id, p_acum) etapa, horeca.cb2b_valoare(c.id) val, v.stare liv, v.sofer, v.facut_la, v.problema, e.id eveniment_id, u.comanda_id is not null urmarit,
      array_remove(array[case when trim(c.contact) = '' then 'contact' end, case when trim(c.telefon) = '' then 'telefon' end, case when trim(c.ora) = '' then 'ora' end, case when trim(c.livrare) = '' then 'loc' end, case when c.ora_predare is null then 'ora_predare' end], null) lipsa
    from p join public.cmd_comenzi c on c.fel = 'b2b' and c.stare = 'trimisa' and c.zi between p.azi - 90 and p.azi + 30 left join public.livrari v on v.comanda_id = c.id
    left join public.cmd_urmarire u on u.comanda_id = c.id left join lateral (select min(q.id) id from public.evenimente q where q.comanda_id = c.id and not q.anulat) e on true),
  s as (select b.*, case when etapa = 'problema' and not urmarit then 'suna_clientul' when etapa = 'refuzat' then 'alege_altceva' when zi < azi and etapa not in ('livrat','problema') then 'lamureste_livrarea' when etapa = 'asteapta_productia' and zi <= azi + 1 then 'intreaba_sectia'
      when etapa = 'de_confirmat_client' and cardinality(lipsa) > 0 then 'completeaza' when etapa = 'de_confirmat_client' and val->>'stare' <> 'ok' then 'cere_pret' when etapa = 'de_confirmat_client' then 'confirma_clientul'
      when etapa = 'livrat' and eveniment_id is not null and not urmarit and p_acum >= facut_la + interval '24 hours' then 'intreaba_cum_a_fost' end pas from b)
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'client', client_nume, 'zi', zi, 'ora', ora, 'loc', livrare, 'contact', contact, 'telefon', telefon, 'pentru_sofer', pentru_sofer, 'nota', nota, 'preluata_de', public.nume_om(created_by), 'client_id', client_id, 'ora_predare', to_char(ora_predare, 'HH24:MI'), 'eveniment_id', eveniment_id,
      'etapa', etapa, 'pas', pas, 'lipsa', to_jsonb(lipsa), 'valoare', val, 'avans', horeca.cb2b_avans(id), 'amprenta', horeca.cb2b_amprenta(id), 'reconfirmare', confirmat_amprenta <> horeca.cb2b_amprenta(id) and etapa = 'de_confirmat_client', 'livrare', jsonb_build_object('stare', liv, 'sofer', public.nume_om(sofer), 'la', facut_la, 'problema', problema),
      'termen_intrebare', case when pas = 'intreaba_cum_a_fost' then facut_la + interval '48 hours' end,
      'sectii', (select jsonb_agg(jsonb_build_object('sectie', x.sectie, 'raspuns', x.raspuns, 'gata', x.gata, 'linii', x.linii) order by x.sectie) from (
         select case when l.sectie = 'patiserie' and s.pregatit_la is not null then 'artizani' else l.sectie end sectie, case when bool_or(l.stare = 'refuzata') then 'refuzata' when bool_or(l.stare = 'noua') then 'noua' else 'confirmata' end raspuns, bool_and(l.gata_la is not null) gata,
           jsonb_agg(jsonb_build_object('id', l.id, 'produs', l.produs_nume, 'cantitate', l.cantitate, 'unitate', l.unitate, 'detalii', l.detalii, 'raspuns', l.raspuns) order by l.id) linii from public.cmd_linii l where l.comanda_id = s.id group by 1) x)) order by zi, ora, id), '[]')
  from s where zi between azi and azi + 2 or pas is not null and (zi >= azi - 14 or pas = 'lamureste_livrarea') or zi >= azi and etapa in ('asteapta_productia','de_confirmat_client') $f$;

create function public.cb2b_ecran(p_acum timestamptz default now()) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare azi date := (p_acum at time zone 'Europe/Bucharest')::date;
begin
  if public.cb2b_drept() is null then raise exception 'Ecranul este pentru comenzile B2B.' using errcode = '42501'; end if;
  return jsonb_build_object('citit_la', p_acum, 'azi', azi, 'drept', public.cb2b_drept(), 'ora_limita', (select to_char(ora_limita, 'HH24:MI') from public.cmd_setari where id = 1),
    'preturi', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'produs_id', x.produs_id, 'produs', q.nume, 'client_id', x.client_id, 'client', k.nume, 'unitate', x.unitate, 'pret', x.pret_fara_tva, 'cota', x.cota_tva, 'de_la', x.valabil_de_la, 'motiv', x.motiv, 'propus_de', public.nume_om(x.propus_de)) order by x.id), '[]')
      from public.cmd_preturi x join public.cmd_produse q on q.id = x.produs_id left join public.cmd_clienti k on k.id = x.client_id where x.status = 'propus'),
    'conditii', (select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'client_id', u.client_id, 'client', k.nume, 'de', public.nume_om(u.de)) order by u.id), '[]') from public.cmd_client_conditii u join public.cmd_clienti k on k.id = u.client_id where u.inchis_la is null and u.confirmat_la is null and u.contract and u.program_zilnic),
    'oameni', case when public.cb2b_drept() = 'gm' then (select coalesce(jsonb_agg(jsonb_build_object('id', p.user_id, 'nume', p.full_name) order by p.full_name), '[]') from public.profiles p where p.active and p.user_id <> auth.uid() and 'CB2B' in (select public.rolurile_omului(p.user_id))) else '[]' end, 'comenzi', horeca.cb2b_comenzi(p_acum),
    'sarcini', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'titlu', s.titlu, 'detaliu', s.detaliu, 'termen', s.termen, 'de_la', public.nume_om(s.creat_de)) order by s.termen, s.id) from public.agenda_sarcini s
      where s.activ and s.ritm = 'o_data' and s.pentru = auth.uid() and not exists (select 1 from public.agenda_bife b where b.sarcina_id = s.id)), '[]'),
    'calendar', (select coalesce(jsonb_agg(x), '[]') from jsonb_array_elements(horeca.gm_calendar(public.cmag_org(), p_acum)) x where x->>'fel' in ('eveniment','comanda','program')),
    'incarcare', (select coalesce(jsonb_agg(to_jsonb(i) order by i.zi, i.sectie), '[]') from horeca.incarcare_sectii(azi, azi + 30) i where i.b2b > 0 or i.stare in ('rosu','galben')));
end $f$;

-- ===== 6. Done-urile. Fiecare scrie în jurnal și anunță omul următor. =====
-- Clientul a răspuns „da” la mesajul trimis de B2B și avansul a intrat. Portalul nu trimite nimic clientului. p_avans = cât a intrat acum.
create function public.cmd_client_confirmat(p_id bigint, p_amprenta text, p_avans numeric default null) returns void language plpgsql security definer set search_path to '' as $f$
declare c public.cmd_comenzi; v jsonb; a jsonb;
begin
  if public.cb2b_drept() is null then raise exception 'Confirmarea o scrie B2B.' using errcode = '42501'; end if;
  select * into c from public.cmd_comenzi where id = p_id and fel = 'b2b' and stare = 'trimisa' for update; if not found then raise exception 'Comanda nu mai este activă.'; end if;
  if exists (select 1 from public.cmd_linii where comanda_id = p_id and stare <> 'confirmata') then raise exception 'Întâi răspunde producția, apoi confirmăm clientului.'; end if;
  if p_amprenta is distinct from horeca.cb2b_amprenta(p_id) then raise exception 'Comanda s-a schimbat între timp. Uită-te din nou.'; end if;
  v := horeca.cb2b_valoare(p_id); if v->>'stare' <> 'ok' then raise exception 'Lipsește un preț aprobat: %.', (select string_agg(x->>'produs', ', ') from jsonb_array_elements(v->'fara_pret') x); end if;
  a := horeca.cb2b_avans(p_id); if c.confirmat_amprenta = p_amprenta and (a->>'ok')::boolean then return; end if;   -- aceeași apăsare, trimisă de două ori, nu scrie avansul de două ori
  if p_avans is not null then
    if (a->>'primit')::numeric + p_avans > (v->>'cu_tva')::numeric then raise exception 'Avansul e mai mare decât totalul comenzii. Verifică suma.'; end if;
    insert into public.cmd_avansuri (organization_id, comanda_id, suma) values (public.cmag_org(), p_id, p_avans); a := horeca.cb2b_avans(p_id); end if;
  if not (a->>'ok')::boolean then raise exception 'Avansul este prea mic: mai trebuie % lei până la minimul de % lei.', replace(a->>'lipsa', '.', ','), replace(a->>'minim', '.', ','); end if;
  update public.cmd_comenzi set confirmat_la = now(), confirmat_de = auth.uid(), confirmat_amprenta = p_amprenta, valoare = (v->>'cu_tva')::numeric where id = p_id;
  perform public.act(auth.uid(), null, 'comanda', 'a confirmat cu clientul comanda ' || c.client_nume || ' pentru ' || to_char(c.zi, 'DD.MM'), '#/comenzi?zi=' || c.zi || '&c=' || p_id);
  perform public.cb2b_anunta('LOG', 'livrare', 'Livrare B2B · ' || public.cmd_zi_text(c.zi), c.client_nume || ' · ' || c.livrare || coalesce(' · predare ' || to_char(c.ora_predare, 'HH24:MI'), ''), '#/livrari?zi=' || c.zi);
end $f$;

-- Un avans scris greșit se scoate, cu urmă; comanda se întoarce la „de confirmat” până intră minimul.
create function public.cmd_avans_scoate(p_id bigint) returns void language plpgsql security definer set search_path to '' as $f$
declare c public.cmd_comenzi;
begin
  if public.cb2b_drept() is null then raise exception 'Avansul îl scrie B2B.' using errcode = '42501'; end if;
  select * into c from public.cmd_comenzi where id = p_id and fel = 'b2b' and stare = 'trimisa' for update; if not found then raise exception 'Comanda nu mai este activă.'; end if;
  update public.cmd_avansuri set anulat_de = auth.uid(), anulat_la = now() where comanda_id = p_id and anulat_la is null; if not found then return; end if;
  perform public.act(auth.uid(), null, 'comanda', 'a scos avansul scris la comanda ' || c.client_nume || ' pentru ' || to_char(c.zi, 'DD.MM'), '#/comenzi?zi=' || c.zi || '&c=' || p_id);
  perform public.cb2b_anunta('GM', 'important', 'Avans scos · ' || c.client_nume, 'Comanda pentru ' || public.cmd_zi_text(c.zi) || ' nu mai este confirmată.', '#/b2b?c=' || p_id);
end $f$;

-- B2B scrie dacă clientul are contract și program zilnic. Cu amândouă, un GM confirmă; scrise direct de un GM, sunt confirmate. Fără una din ele, avansul se cere pe loc.
create function public.cmd_client_conditii_scrie(p_client bigint, p_contract boolean, p_program boolean) returns void language plpgsql security definer set search_path to '' as $f$
declare n text; gm boolean := public.cb2b_drept() = 'gm'; da boolean := p_contract and p_program; v public.cmd_client_conditii;
begin
  if public.cb2b_drept() is null then raise exception 'Contractul și programul le scrie B2B.' using errcode = '42501'; end if;
  if da is null then raise exception 'Spune dacă are contract și dacă are program zilnic.'; end if;
  select nume into n from public.cmd_clienti where id = p_client for update; if n is null then raise exception 'Clientul nu mai e în listă.'; end if;
  select * into v from public.cmd_client_conditii where client_id = p_client and inchis_la is null;
  if (v.contract, v.program_zilnic) = (p_contract, p_program) and (v.confirmat_la is not null or not da or not gm) then return; end if;   -- nimic nou
  update public.cmd_client_conditii set inchis_de = auth.uid(), inchis_la = now() where id = v.id;
  insert into public.cmd_client_conditii (organization_id, client_id, contract, program_zilnic, confirmat_de, confirmat_la) values (public.cmag_org(), p_client, p_contract, p_program, case when gm and da then auth.uid() end, case when gm and da then now() end);
  perform public.act(auth.uid(), null, 'client', 'a scris la ' || n || ': ' || case when p_contract then 'cu contract' else 'fără contract' end || ', ' || case when p_program then 'cu program zilnic' else 'fără program zilnic' end, '#/b2b');
  if gm then perform public.cb2b_anunta('CB2B', 'comanda', case when da then 'Fără avans · ' else 'Se cere avans · ' end || n, '', '#/b2b');
  elsif da then perform public.cb2b_anunta('GM', 'important', 'De confirmat: contract și program zilnic · ' || n, 'După confirmare, clientul nu mai plătește avans.', '#/b2b'); end if;
end $f$;
create function public.cmd_client_conditii_decide(p_id bigint, p_da boolean) returns void language plpgsql security definer set search_path to '' as $f$
declare v public.cmd_client_conditii; n text;
begin
  if public.cb2b_drept() is distinct from 'gm' then raise exception 'Contractul și programul le confirmă conducerea.' using errcode = '42501'; end if;
  select * into v from public.cmd_client_conditii where id = p_id for update; n := (select nume from public.cmd_clienti where id = v.client_id);
  if p_da and v.confirmat_la is not null and v.inchis_la is null then return; end if;
  if p_da is null or v.id is null or v.inchis_la is not null or v.confirmat_la is not null or not (v.contract and v.program_zilnic) then raise exception 'Datele clientului s-au schimbat între timp. Uită-te din nou.'; end if;
  if p_da then update public.cmd_client_conditii set confirmat_de = auth.uid(), confirmat_la = now() where id = p_id;
  else update public.cmd_client_conditii set inchis_de = auth.uid(), inchis_la = now() where id = p_id; end if;
  perform public.act(auth.uid(), null, 'client', case when p_da then 'a confirmat contractul și programul zilnic la ' else 'nu a confirmat contractul și programul zilnic la ' end || n, '#/b2b');
  perform public.cb2b_anunta('CB2B', 'comanda', case when p_da then 'Fără avans · ' else 'Neconfirmat, se cere avans · ' end || n, '', '#/b2b');
end $f$;

-- Un client B2B nu se servește din stocul magazinului, prin comanda de magazin: comanda lui o ia numai CB2B.
create function public.cb2b_nu_din_magazin() returns trigger language plpgsql security definer set search_path to '' as $f$
begin
  if new.fel = 'client' and (tg_op = 'INSERT' or (new.client_id, new.client_nume) is distinct from (old.client_id, old.client_nume))
    and exists (select 1 from public.cmd_clienti k where k.activ and (k.id = new.client_id or lower(trim(k.nume)) = lower(trim(new.client_nume)))) then
    raise exception '% este client B2B. Comanda o ia coordonatorul B2B, nu se dă din stocul magazinului.', new.client_nume; end if; return new; end $f$;
create trigger cb2b_nu_din_magazin before insert or update on public.cmd_comenzi for each row execute function public.cb2b_nu_din_magazin();

-- Ce mai lipsește de pe comandă: ora la client, locul, telefonul, ora predării la șofer. Restul comenzii se schimbă tot din pagina Comenzi.
create function public.cmd_completeaza(p_id bigint, p jsonb) returns void language plpgsql security definer set search_path to '' as $f$
declare c public.cmd_comenzi; n public.cmd_comenzi;
begin
  if public.cb2b_drept() is null then raise exception 'Comanda o completează B2B.' using errcode = '42501'; end if;
  select * into c from public.cmd_comenzi where id = p_id and fel = 'b2b' and stare = 'trimisa' for update; if not found then raise exception 'Comanda nu mai este activă.'; end if;
  update public.cmd_comenzi set ora = coalesce(nullif(trim(p->>'ora'), ''), ora), livrare = coalesce(nullif(trim(p->>'loc'), ''), livrare), telefon = coalesce(nullif(trim(p->>'telefon'), ''), telefon), ora_predare = coalesce(nullif(p->>'ora_predare', '')::time, ora_predare),
    contact = coalesce(nullif(trim(p->>'contact'), ''), contact), pentru_sofer = coalesce(trim(p->>'pentru_sofer'), pentru_sofer), updated_at = now() where id = p_id returning * into n;
  if c.confirmat_la is not null and n.ora_predare is distinct from c.ora_predare then
    perform public.cb2b_anunta('LOG', 'livrare', 'Altă oră de predare · ' || c.client_nume, public.cmd_zi_text(c.zi) || ', la șofer la ' || to_char(n.ora_predare, 'HH24:MI'), '#/livrari?zi=' || c.zi); end if;
end $f$;

-- Done-ul secției. La patiserie cu loc de pregătire îl apasă artizanul acelui magazin.
create function public.cmd_linii_gata(p_linii bigint[], p_gata boolean default true) returns int language plpgsql security definer set search_path to '' as $f$
declare n int; r record;
begin
  -- secția închide ce a confirmat; artizanul închide ce a terminat, chiar dacă laboratorul nu a apucat să răspundă
  if exists (select 1 from unnest(p_linii) u left join public.cmd_linii l on l.id = u left join public.cmd_comenzi c on c.id = l.comanda_id where l.id is null or c.fel <> 'b2b' or c.stare = 'anulata' or l.stare = 'refuzata'
     or not case when l.sectie = 'patiserie' and c.pregatit_la is not null then auth.uid() in (select public.cmd_oamenii_locului(c.pregatit_la, c.zi)) else l.stare = 'confirmata' and l.sectie = any (public.cmd_sectiile_mele()) end) then raise exception 'Poți apăsa Done numai pe ce ai confirmat în secția ta.' using errcode = '42501'; end if;
  if not p_gata then update public.cmd_linii set gata_de = null, gata_la = null where id = any (p_linii) and gata_de = auth.uid(); get diagnostics n = row_count; return n; end if;
  update public.cmd_linii set gata_de = auth.uid(), gata_la = now() where id = any (p_linii) and gata_la is null; get diagnostics n = row_count;
  for r in select distinct c.id, c.zi, c.client_nume from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id where l.id = any (p_linii) and n > 0 loop
    perform public.act(auth.uid(), null, 'comanda', 'a pregătit comanda ' || r.client_nume || ' pentru ' || to_char(r.zi, 'DD.MM'), '#/comenzi?zi=' || r.zi || '&c=' || r.id);
    if not exists (select 1 from public.cmd_linii where comanda_id = r.id and gata_la is null) then
      perform public.cb2b_anunta(x, 'livrare', 'Comanda e pregătită · ' || r.client_nume, 'Toate secțiile au terminat.', '#/livrari?zi=' || r.zi) from unnest(array['LOG','CB2B']) x; end if;
  end loop; return n;
end $f$;
-- O linie schimbată după Done se face din nou.
create function public.cmd_linie_schimbata() returns trigger language plpgsql set search_path to '' as $f$
begin if (new.produs_nume, new.cantitate, new.unitate, new.detalii) is distinct from (old.produs_nume, old.cantitate, old.unitate, old.detalii) or new.stare is distinct from old.stare and new.stare <> 'confirmata' then new.gata_de := null; new.gata_la := null; end if; return new; end $f$;
create trigger cmd_linie_schimbata before update on public.cmd_linii for each row execute function public.cmd_linie_schimbata();
-- Comanda preluată de altcineva : B2B află imediat; la fel când răspunde secția.
create function public.cb2b_afla() returns trigger language plpgsql security definer set search_path to '' as $f$
declare c public.cmd_comenzi;
begin
  if tg_table_name = 'cmd_comenzi' then
    if new.fel = 'b2b' then perform public.cb2b_anunta('CB2B', 'comanda', 'Comandă nouă de la ' || public.nume_om(new.created_by), new.client_nume || ' · ' || public.cmd_zi_text(new.zi), '#/comenzi?zi=' || new.zi || '&c=' || new.id); end if; return new; end if;
  select * into c from public.cmd_comenzi where id = new.comanda_id;
  if c.fel = 'b2b' and new.stare is distinct from old.stare and new.stare <> 'noua' and not exists (select 1 from public.cmd_linii l where l.comanda_id = c.id and l.stare = 'noua') and 'CB2B' not in (select public.rolurile_omului(c.created_by)) then
    perform public.cb2b_anunta('CB2B', 'comanda', case when new.stare = 'refuzata' then 'Producția nu poate' else 'Producția a confirmat' end || ' · ' || c.client_nume, new.raspuns, '#/comenzi?zi=' || c.zi || '&c=' || c.id); end if; return new;
end $f$;
create trigger cb2b_afla after insert on public.cmd_comenzi for each row execute function public.cb2b_afla();
create trigger cb2b_afla after update of stare on public.cmd_linii for each row execute function public.cb2b_afla();

-- Prețul: B2B propune, numai GM aprobă.
create function public.cmd_pret_propune(p_produs bigint, p_client bigint, p_unitate text, p_pret numeric, p_cota numeric, p_de_la date, p_motiv text) returns bigint language plpgsql security definer set search_path to '' as $f$
declare v bigint; n text := (select nume from public.cmd_produse where id = p_produs);
begin
  if public.cb2b_drept() is null then raise exception 'Prețul îl propune B2B.' using errcode = '42501'; end if;
  insert into public.cmd_preturi (organization_id, produs_id, client_id, unitate, pret_fara_tva, cota_tva, valabil_de_la, motiv) values (public.cmag_org(), p_produs, p_client, p_unitate, p_pret, p_cota, p_de_la, trim(coalesce(p_motiv, ''))) returning id into v;
  if public.cb2b_drept() = 'gm' then update public.cmd_preturi set status = 'aprobat', decis_de = auth.uid(), decis_la = now() where id = v; perform public.act(auth.uid(), null, 'pret', 'a pus prețul pentru ' || n, '#/b2b'); return v; end if;
  perform public.act(auth.uid(), null, 'pret', 'a propus un preț pentru ' || n, '#/comenzi'); perform public.cb2b_anunta('GM', 'important', 'Preț de aprobat · ' || n, coalesce((select nume from public.cmd_clienti where id = p_client), 'preț standard') || ' · ' || p_pret || ' lei fără TVA', '#/b2b'); return v;
end $f$;
create function public.cmd_pret_decide(p_id bigint, p_da boolean) returns void language plpgsql security definer set search_path to '' as $f$
declare r public.cmd_preturi; n text;
begin
  if public.cb2b_drept() is distinct from 'gm' then raise exception 'Prețurile le aprobă numai conducerea.' using errcode = '42501'; end if;
  update public.cmd_preturi set status = case when p_da then 'aprobat' else 'respins' end, decis_de = auth.uid(), decis_la = now() where id = p_id and status = 'propus' returning * into r; if not found then raise exception 'Prețul are deja un răspuns.'; end if;
  n := (select nume from public.cmd_produse where id = r.produs_id);
  perform public.act(auth.uid(), null, 'pret', case when p_da then 'a aprobat' else 'a respins' end || ' prețul pentru ' || n, '#/comenzi'); perform public.cb2b_anunta('CB2B', 'comanda', case when p_da then 'Preț aprobat · ' else 'Preț respins · ' end || n, '', '#/b2b');
end $f$;

create function public.cmd_urmarire_pune(p_comanda bigint, p_multumit boolean, p_nota text) returns void language plpgsql security definer set search_path to '' as $f$
declare c public.cmd_comenzi;
begin
  if public.cb2b_drept() is null then raise exception 'Întrebarea o pune B2B.' using errcode = '42501'; end if;
  select * into c from public.cmd_comenzi where id = p_comanda; if horeca.cb2b_stare(p_comanda) not in ('livrat','problema') then raise exception 'Comanda nu este livrată încă.'; end if;
  insert into public.cmd_urmarire (comanda_id, organization_id, multumit, nota) values (p_comanda, public.cmag_org(), p_multumit, trim(coalesce(p_nota, ''))) on conflict (comanda_id) do update set multumit = excluded.multumit, nota = excluded.nota, de = auth.uid(), la = now();
  perform public.act(auth.uid(), null, 'client', 'a întrebat clientul ' || c.client_nume || ': ' || case when p_multumit then 'mulțumit' else 'nemulțumit' end, '#/comenzi?zi=' || c.zi || '&c=' || c.id);
  if not p_multumit then perform public.cb2b_anunta('GM', 'important', 'Client nemulțumit · ' || c.client_nume, p_nota, '#/comenzi?zi=' || c.zi || '&c=' || c.id); end if;
end $f$;

-- Sarcina cu termen, pe agendă: o dă GM, o închide omul (sau secția) cu Done.
create function public.sarcina_da(p jsonb) returns bigint language plpgsql security definer set search_path to '' as $f$
declare v bigint; om uuid := nullif(p->>'pentru', '')::uuid; s text := nullif(p->>'sectie', '');
begin
  if public.my_role() is distinct from 'GM' then raise exception 'Sarcina o dă conducerea.' using errcode = '42501'; end if;
  insert into public.agenda_sarcini (rol, titlu, detaliu, ritm, termen, pentru, sectie, creat_de, space_id) values (coalesce((select role_code from public.profiles where user_id = om), 'SP'), trim(p->>'titlu'), trim(coalesce(p->>'detaliu', '')), 'o_data', (p->>'termen')::date, om, s, auth.uid(), coalesce(nullif(p->>'space_id', ''), 'birou')) returning id into v;
  perform public.act(auth.uid(), null, 'sarcina', 'a dat o sarcină: ' || trim(p->>'titlu'), '#/b2b');
  insert into public.notifications (user_id, kind, title, body, url) select x.user_id, 'sarcina', 'Sarcină nouă · până ' || public.cmd_zi_text((p->>'termen')::date), trim(p->>'titlu'), '#/acum' from public.profiles x where x.active and x.user_id <> auth.uid() and (x.user_id = om or s = any (public.cmd_sectiile_omului(x.user_id))); return v;
end $f$;
create function public.sarcina_gata(p_id bigint, p_nota text default '') returns void language plpgsql security definer set search_path to '' as $f$
declare s public.agenda_sarcini;
begin
  select * into s from public.agenda_sarcini where id = p_id and activ and ritm = 'o_data' for update; if not found then raise exception 'Sarcina nu mai e în listă.'; end if;
  if not public.is_member() or not (s.pentru is not distinct from auth.uid() or coalesce(s.sectie = any (public.cmd_sectiile_mele()), false)) then raise exception 'Sarcina este a altui coleg.' using errcode = '42501'; end if;
  if exists (select 1 from public.agenda_bife where sarcina_id = p_id) then return; end if;
  insert into public.agenda_bife (sarcina_id, space_id, zi, user_id, nota) values (p_id, s.space_id, (now() at time zone 'Europe/Bucharest')::date, auth.uid(), left(trim(coalesce(p_nota, '')), 300));   -- jurnalul îl scrie declanșatorul existent
  insert into public.notifications (user_id, kind, title, body, url) select s.creat_de, 'sarcina', 'Făcut · ' || s.titlu, public.nume_om(auth.uid()), '#/acum' where s.creat_de is distinct from auth.uid();
end $f$;

-- Agenda care se repetă nu amestecă sarcinile date unui om sau unei secții. Orice nepotrivire oprește migrarea.
do $$ declare x record; d text; n text; begin
  for x in select * from (values
    ('public.agenda_am()', 'and activ)', 'and activ and ritm <> ''o_data'')'),
    ('public.agenda_zi(text)', 'from public.agenda_sarcini s where (s.activ', 'from public.agenda_sarcini s where s.ritm <> ''o_data'' and (s.activ'),
    ('public.agenda_panou()', 'where s.activ and (s.space_id', 'where s.activ and s.ritm <> ''o_data'' and (s.space_id'),
    ('public.agenda_nefacute()', 'where s.activ and (s.space_id', 'where s.activ and s.ritm <> ''o_data'' and (s.space_id'),
    ('public.bilant_date(date)', 'where a.activ and (a.space_id', 'where a.activ and a.ritm <> ''o_data'' and (a.space_id'),
    ('public.ziua_omului(uuid,date)', 'where a.activ and a.rol in', 'where a.activ and a.ritm <> ''o_data'' and a.rol in'),
    ('public.agenda_bifeaza(bigint,text,boolean,text)', 'where id = p_sarcina and activ and', 'where id = p_sarcina and activ and ritm <> ''o_data'' and'),
    -- foaia comenzilor arată și ce este gata
    ('public.cmd_zi(date)', '''a_mea'', l.sectie = any (ale_mele))', '''a_mea'', l.sectie = any (ale_mele), ''gata_la'', l.gata_la)')) v(f, vechi, nou) loop
    d := pg_get_functiondef(x.f::regprocedure); n := replace(d, x.vechi, x.nou);
    if n = d then raise exception '% s-a schimbat; verifică de mână.', x.f; end if; execute n; end loop; end $$;

do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname in ('horeca','public') and (p.proname ~ '^(cb2b_|gm_ca)' or p.proname in ('incarcare_sectii','cmd_client_confirmat','cmd_avans_scoate','cmd_client_conditii_scrie','cmd_client_conditii_decide','cmd_completeaza','cmd_linii_gata','cmd_linie_schimbata','cmd_pret_propune','cmd_pret_decide','cmd_urmarire_pune','sarcina_da','sarcina_gata')) loop
    execute format('revoke all on function %s from public, anon, authenticated', f); end loop; end $$;
grant execute on function public.cb2b_ecran(timestamptz), public.cmd_client_confirmat(bigint, text, numeric), public.cmd_avans_scoate(bigint), public.cmd_client_conditii_scrie(bigint, boolean, boolean), public.cmd_client_conditii_decide(bigint, boolean), public.cmd_completeaza(bigint, jsonb), public.cmd_linii_gata(bigint[], boolean), public.cmd_pret_propune(bigint, bigint, text, numeric, numeric, date, text), public.cmd_pret_decide(bigint, boolean),
  public.cmd_urmarire_pune(bigint, boolean, text), public.sarcina_da(jsonb), public.sarcina_gata(bigint, text) to authenticated;
commit;
