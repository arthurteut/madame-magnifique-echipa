-- 0106 · Controlul calității în laborator: checklistul zilei, jurnalul de batch al brutăriei și abaterile. DRAFT, NEVERIFICAT, neaplicat pe live.
-- Un singur motor pentru toate secțiile: ce se bifează, limitele și orele sunt rânduri în bază, nu cod. Jurnalul de croissant rămâne croissant_batches (0018, 0105); aici numai se citește.
-- Lipsa nu este zero și nici „în regulă”: ce nu e scris sau nu are limită rămâne „de stabilit” și ziua nu e verde.
-- Cere 0076, 0091, 0092, 0094, 0099, 0100, 0104 și 0105. Întoarcere: supabase/revenire/0106_inapoi.sql. Lista punctelor se încarcă separat, numai în bază.
begin;
set local lock_timeout = '5s';

-- ===== 1. Ce se verifică zilnic =====
create table public.cq_puncte (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), sectie text not null references public.cmd_sectii(cod), cod text not null check (cod ~ '^[a-z_]+$'), pozitie int not null default 0, titlu text not null, ajutor text not null default '',
  fel text not null check (fel in ('bifa','poza','aparate','miez','ora','grade')),      -- aparate: o temperatură pentru fiecare frigider; miez: produsul și temperatura lui; ora: bifă cu ora la care s-a făcut
  critic boolean not null default false, poza text not null default 'nu' check (poza in ('nu','voie','da')), pana_la time,      -- pana_la gol = de stabilit: fără mementou
  activ boolean not null default true, unique (organization_id, sectie, cod));
create table public.cq_aparate (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), sectie text not null references public.cmd_sectii(cod), nume text not null check (length(trim(nume)) between 2 and 60), activ boolean not null default true,
  pus_de uuid default auth.uid() references public.profiles(user_id) on delete set null, pus_la timestamptz not null default now());
create unique index on public.cq_aparate (organization_id, sectie, lower(nume)) where activ;
create table public.cq_verificari (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), sectie text not null references public.cmd_sectii(cod), zi date not null, punct_id bigint not null references public.cq_puncte(id), aparat_id bigint references public.cq_aparate(id), produs text,
  valoare numeric, ora time, poza text, cheie uuid not null unique, de uuid default auth.uid() references public.profiles(user_id) on delete set null, la timestamptz not null default now(), anulat_la timestamptz, anulat_de uuid references public.profiles(user_id) on delete set null);
create index on public.cq_verificari (organization_id, sectie, zi) where anulat_la is null;

-- ===== 2. Jurnalul de batch al brutăriei: un rând pe batch, câmpurile în data =====
create table public.cq_batch (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), sectie text not null references public.cmd_sectii(cod), zi date not null, produs_id bigint not null references public.cmd_produse(id), produs text not null, data jsonb not null default '{}',
  cheie uuid not null unique, de uuid default auth.uid() references public.profiles(user_id) on delete set null, inceput_la timestamptz not null default now(), inchis_la timestamptz, inchis_de uuid references public.profiles(user_id) on delete set null);
create index on public.cq_batch (organization_id, sectie, zi);

-- ===== 3. Abaterile și istoricul =====
create table public.cq_abateri (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), sectie text not null references public.cmd_sectii(cod), sursa text not null check (sursa in ('croissant','batch','punct')), sursa_id bigint not null, cod text not null, text text not null, unde text not null default '',
  deschisa_la timestamptz not null default now(), rezolvata_la timestamptz, rezolvata_de uuid references public.profiles(user_id) on delete set null, masura text, unique (sursa, sursa_id, cod));
create index on public.cq_abateri (organization_id, sectie) where rezolvata_la is null;
create table public.cq_jurnal (id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), sectie text not null, fel text not null, sursa_id bigint, detalii jsonb not null default '{}', de uuid default auth.uid() references public.profiles(user_id) on delete set null, la timestamptz not null default clock_timestamp());
create function public.cq_jurnal_fix() returns trigger language plpgsql set search_path to '' as $f$ begin raise exception 'Istoricul controlului nu se schimbă și nu se șterge.' using errcode = '42501'; end $f$;
create trigger cq_jurnal_fix before delete or update of organization_id, sectie, fel, sursa_id, detalii, la on public.cq_jurnal for each row execute function public.cq_jurnal_fix();
do $$ declare t text; begin foreach t in array array['cq_puncte','cq_aparate','cq_verificari','cq_batch','cq_abateri','cq_jurnal'] loop
  execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from public, anon, authenticated', t); end loop; end $$;   -- fără politici: numai prin funcții
-- Limitele brutăriei stau pe procedură, scrise de șeful secției. „jurnal” leagă o procedură de jurnalul de croissant.
alter table public.lab_proceduri add column limite jsonb not null default '{}', add column jurnal text check (jurnal in ('croissant'));
update public.lab_proceduri set jurnal = 'croissant' where sectie = 'patiserie' and sarcina_id in (select id from public.agenda_sarcini where titlu ~* '^(laminare|formare)');
insert into horeca.parametri (organization_id, cod, valoare, valabil_de_la, descriere) select o.id, 'termen_ore.lab_abatere', 24, '2027-01-01', 'Ore până se rezolvă o abatere de calitate în laborator; apoi află conducerea. Cerut de conducere la 01.01.2027, intenționat mai scurt decât cele 48 de ore ale contabilității.' from horeca.organizations o where o.activa and horeca.are_portal(o.id);

-- ===== 4. Dreptul: echipa secției scrie, șeful ei lămurește, conducerea vede =====
create function horeca.cq_drept(p_sectie text) returns text language sql stable security definer set search_path to '' as $f$
  select case when not public.is_member() or p_sectie = 'depozit' then null when p_sectie = any (public.cmd_sectiile_mele()) then case when 'SP' in (select public.my_roles()) then 'sef' else 'echipa' end when public.my_role() = 'GM' then 'vede' end $f$;
create function horeca.cq_poate(p_sectie text, p_sef boolean default false) returns void language plpgsql stable security definer set search_path to '' as $f$
begin if coalesce(horeca.cq_drept(p_sectie), '') not in ('sef', case when p_sef then 'sef' else 'echipa' end) then raise exception '%', case when p_sef then 'Aici hotărăște șeful secției.' else 'Secția aceasta nu este a ta.' end using errcode = '42501'; end if; end $f$;
create function horeca.cq_scrie(p_sectie text, p_fel text, p_id bigint, p_detalii jsonb) returns void language sql security definer set search_path to '' as $f$ insert into public.cq_jurnal (organization_id, sectie, fel, sursa_id, detalii) values (public.cmag_org(), p_sectie, p_fel, p_id, coalesce(p_detalii, '{}')) $f$;
create function horeca.cq_act(p_sectie text, p_text text) returns void language sql security definer set search_path to '' as $f$ select public.act(auth.uid(), s.space_id, 'fabrica', p_text, '#/calitate?s=' || p_sectie) from public.cmd_sectii s where s.cod = p_sectie $f$;

-- ===== 5. Regulile: fiecare întoarce ok, abatere sau nestiut, cu cuvintele ei =====
create function horeca.cq_nr(t text) returns numeric language sql immutable set search_path to '' as $f$ select case when replace(trim(t), ',', '.') ~ '^-?\d+(\.\d+)?$' then replace(trim(t), ',', '.')::numeric end $f$;
create function horeca.cq_scris(n numeric, p_um text) returns text language sql immutable set search_path to '' as $f$ select case when p_um = 'min' and n >= 60 then floor(n / 60) || ' h' || case when n::int % 60 > 0 then ' ' || n::int % 60 || ' min' else '' end else replace(trim_scale(n)::text, '.', ',') || ' ' || p_um end $f$;
create function horeca.cq_ora(t text) returns time language sql immutable set search_path to '' as $f$ select case when t ~ '^([01]\d|2[0-3]):[0-5]\d' then left(t, 5)::time end $f$;
-- Minutele dintre două ore; peste miezul nopții trece în ziua următoare.
create function horeca.cq_minute(a text, b text) returns numeric language sql immutable set search_path to '' as $f$ select ((extract(epoch from horeca.cq_ora(b) - horeca.cq_ora(a)) / 60)::int + 1440) % 1440 $f$;
create function horeca.cq_limita(p_cod text, p_nume text, p_val numeric, p_lim jsonb, p_um text) returns table (cod text, text text, stare text) language sql immutable set search_path to '' as $f$
  select p_cod, p_nume || ': ' || case when p_val is null then 'nescris' when l.mn is null and l.mx is null then horeca.cq_scris(p_val, p_um) || ', limita este de stabilit'
      else horeca.cq_scris(p_val, p_um) || case when p_val > l.mx then ', cel mult ' || horeca.cq_scris(l.mx, p_um) when p_val < l.mn then ', cel puțin ' || horeca.cq_scris(l.mn, p_um) else '' end end,
    case when p_val is null or (l.mn is null and l.mx is null) then 'nestiut' when p_val > l.mx or p_val < l.mn then 'abatere' else 'ok' end
  from (select (p_lim->>'min')::numeric mn, (p_lim->>'max')::numeric mx) l $f$;

-- Croissantul: limitele vin din fișa batch-ului; un batch liber se măsoară cu fișa activă. Termenul la congelator vine din prod_semi (0104).
create function horeca.cq_reguli_croissant(p_id bigint, p_azi date) returns table (cod text, text text, stare text) language plpgsql stable security definer set search_path to '' as $f$
declare d jsonb; r jsonb; t int; pus date; scos date; z int;
begin
  select b.data into d from public.croissant_batches b where b.id = p_id; if not found then return; end if;
  select coalesce(f.data->'repere', '{}') || coalesce((select m->'repere' from jsonb_array_elements(f.data->'marimi') m where m->>'id' = split_part(d->>'fisa', ':', 2)), '{}') into r
    from public.croissant_fise f where f.activa or f.id = split_part(d->>'fisa', ':', 1) order by (f.id = split_part(coalesce(d->>'fisa', ''), ':', 1)) desc, f.pus_la desc limit 1;
  r := coalesce(r, '{}'); t := (select s.termen_zile from public.prod_semi s where s.cod = r->'scosZi'->>'semi');
  return query select * from horeca.cq_limita('ambient', 'Temperatura laboratorului', horeca.cq_nr(d->>'tempAmbient'), r->'tempAmbient', '°C') union all select * from horeca.cq_limita('aluat', 'Aluatul după détrempe', horeca.cq_nr(d->>'detrempeTempFinala'), r->'detrempeTempFinala', '°C')
    union all select * from horeca.cq_limita('frig', 'Fermentarea la rece', horeca.cq_nr(d->>'detrempeFermentareTimpFrig'), r->'detrempeFermentareTimpFrig', 'ore') union all select * from horeca.cq_limita('dospire', 'Dospirea', horeca.cq_nr(d->>'dospireDurata'), r->'dospireDurata', 'min');
  if horeca.cq_nr(d->>'rebutFormare') is null then return query select 'rebut', 'Rebutul la formare nu este scris', 'abatere'; end if;
  if (d->>'congelat')::boolean then
    pus := (d->>'congelatZi')::date; scos := (d->>'scosZi')::date; z := coalesce(scos, p_azi) - pus;
    return query select 'congelator', case when pus is null or d->>'congelatOra' is null then 'Ziua sau ora intrării în congelator nu este scrisă' when t is null then 'Termenul la congelator este de stabilit' when z > t then 'La congelator de ' || z || ' zile, cel mult ' || t when scos is null then 'Ziua scoaterii din congelator nu este scrisă' else 'Congelator: ' || z || ' zile' end,
      case when pus is not null and z > t then 'abatere' when pus is null or d->>'congelatOra' is null or t is null or scos is null then 'nestiut' else 'ok' end;
  elsif d->>'congelat' is null then return query select 'congelator', 'Nu este scris dacă a mers la congelator', 'nestiut'; end if;
end $f$;
-- Brutăria: limitele vin din procedura produsului. Maiaua se cere numai unde produsul are maia.
create function horeca.cq_reguli_batch(p_id bigint) returns table (cod text, text text, stare text) language plpgsql stable security definer set search_path to '' as $f$
declare b public.cq_batch; d jsonb; r jsonb;
begin
  select * into b from public.cq_batch where id = p_id; if not found then return; end if; d := b.data;
  select coalesce(jsonb_object_agg(l.key, l.value), '{}') into r from public.lab_proceduri p cross join jsonb_each(p.limite) l where p.organization_id = b.organization_id and p.sectie = b.sectie and p.activ and b.produs_id = any (p.produse);
  return query select * from horeca.cq_limita('aluat', 'Temperatura aluatului', horeca.cq_nr(d->>'tempAluat'), r->'aluat', '°C') union all select * from horeca.cq_limita('dospire', 'Dospirea', horeca.cq_minute(d->>'dospireStart', d->>'dospireStop'), r->'dospire', 'min');
  if d->>'maia' = 'da' then return query select * from horeca.cq_limita('maia', 'Maiaua la utilizare', horeca.cq_nr(d->>'maiaTemp'), r->'maia', '°C') union all select * from horeca.cq_limita('fermentare', 'Fermentarea în total', horeca.cq_minute(d->>'framantareOra', d->>'coacereOra'), r->'fermentare', 'min')
    union all select 'hranire', 'Ora hrănirii maialei: ' || coalesce(left(d->>'maiaOra', 5), 'nescrisă'), case when horeca.cq_ora(d->>'maiaOra') is null then 'nestiut' else 'ok' end; end if;
  if horeca.cq_nr(d->>'rebutFormare') is null then return query select 'rebut', 'Rebutul la formare nu este scris', 'abatere'; end if;
end $f$;
create function horeca.cq_reguli_punct(p_id bigint) returns table (cod text, text text, stare text) language sql stable security definer set search_path to '' as $f$
  select l.* from public.cq_verificari v join public.cq_puncte p on p.id = v.punct_id left join public.cq_aparate a on a.id = v.aparat_id join public.cmd_sectii s on s.cod = v.sectie
    left join lateral (select jsonb_build_object('min', t.min_c, 'max', t.max_c) j from horeca.limite_temperatura t where t.organization_id = v.organization_id and t.tipar = case p.fel when 'aparate' then 'cq:aparat:' || a.id else 'cq:' || v.sectie || ':' || p.cod end order by t.id desc limit 1) q on true
    cross join lateral horeca.cq_limita(p.cod, coalesce(a.nume, v.produs, p.titlu), v.valoare, q.j, '°C') l
  where v.id = p_id and v.anulat_la is null and p.fel in ('aparate','miez','grade') $f$;

-- Cel mult trei mesaje pe loc pe zi, pentru o secție; restul se văd pe ecran. Aceeași abatere nu anunță de două ori.
create function horeca.cq_anunta(p_sectie text, p_titlu text, p_text text) returns void language sql security definer set search_path to '' as $f$
  insert into public.notifications (user_id, kind, title, body, url, space_id)
    select u.id, 'memento', p_titlu, left(p_text, 300), '#/calitate?s=' || p_sectie, s.space_id from public.cmd_sectii s cross join lateral horeca.urmarire_cui('SP', s.space_id, p_sectie, null) u(id)
    where s.cod = p_sectie and u.id is distinct from auth.uid() and (select count(*) from public.notifications n where n.user_id = u.id and n.url = '#/calitate?s=' || p_sectie and (n.created_at at time zone 'Europe/Bucharest')::date = (now() at time zone 'Europe/Bucharest')::date) < 3 $f$;
-- Scrie abaterile unui batch sau ale unei temperaturi. Ce s-a corectat în jurnal se închide singur, cu urmă.
create function horeca.cq_controleaza(p_org uuid, p_sectie text, p_sursa text, p_id bigint, p_unde text) returns int language plpgsql security definer set search_path to '' as $f$
declare x record; noi text[] := '{}'; r jsonb;
begin
  select coalesce(jsonb_agg(to_jsonb(q)), '[]') into r from (select * from horeca.cq_reguli_croissant(p_id, (now() at time zone 'Europe/Bucharest')::date) where p_sursa = 'croissant' union all select * from horeca.cq_reguli_batch(p_id) where p_sursa = 'batch' union all select * from horeca.cq_reguli_punct(p_id) where p_sursa = 'punct') q;
  update public.cq_abateri a set rezolvata_la = now(), rezolvata_de = auth.uid(), masura = 'Valoarea a fost corectată.' where a.sursa = p_sursa and a.sursa_id = p_id and a.rezolvata_la is null and not exists (select 1 from jsonb_array_elements(r) e where e->>'cod' = a.cod and e->>'stare' = 'abatere');
  for x in select e->>'cod' cod, e->>'text' text from jsonb_array_elements(r) e where e->>'stare' = 'abatere' loop
    insert into public.cq_abateri as a (organization_id, sectie, sursa, sursa_id, cod, text, unde) values (p_org, p_sectie, p_sursa, p_id, x.cod, x.text, p_unde)
      on conflict (sursa, sursa_id, cod) do update set text = excluded.text, unde = excluded.unde, deschisa_la = now(), rezolvata_la = null, rezolvata_de = null, masura = null where a.rezolvata_la is not null and (a.text <> excluded.text or a.masura = 'Valoarea a fost corectată.');
    if found then noi := noi || x.text; else update public.cq_abateri set text = x.text, unde = p_unde where sursa = p_sursa and sursa_id = p_id and cod = x.cod and text <> x.text; end if;
  end loop;
  if cardinality(noi) > 0 then perform horeca.cq_scrie(p_sectie, 'abatere', p_id, jsonb_build_object('sursa', p_sursa, 'ce', noi)); perform horeca.cq_anunta(p_sectie, 'Cu abatere: ' || p_unde, array_to_string(noi, '. ') || '.'); perform horeca.cq_act(p_sectie, 'cu abatere: ' || p_unde); end if;
  return cardinality(noi);
end $f$;
-- Jurnalul de croissant rămâne al lui: aici se ține istoricul și, la încheiere (scorul pus), se controlează. O greșeală a controlului nu oprește salvarea.
create function horeca.cq_croissant() returns trigger language plpgsql security definer set search_path to '' as $f$
declare o uuid := public.cmag_org(); v jsonb := case when tg_op = 'INSERT' then '{}' else old.data end; n jsonb := case when tg_op = 'DELETE' then '{}' else new.data end; i bigint := case when tg_op = 'DELETE' then old.id else new.id end; dif jsonb;
begin
  begin
    select jsonb_object_agg(k, jsonb_build_array(v->k, n->k)) into dif from (select jsonb_object_keys(v || n) k) q where v->k is distinct from n->k;
    if dif is not null or tg_op = 'DELETE' then insert into public.cq_jurnal (organization_id, sectie, fel, sursa_id, detalii) values (o, 'patiserie', case tg_op when 'DELETE' then 'batch_sters' else 'batch_croissant' end, i, coalesce(dif, '{}')); end if;
    -- poza tăvii făcută în jurnal ține și de checklist: nu se cere a doua oară
    if coalesce(n->>'pozaCuptor', '') <> '' and v->>'pozaCuptor' is distinct from n->>'pozaCuptor' then insert into public.cq_verificari (organization_id, sectie, zi, punct_id, poza, cheie)
      select o, 'patiserie', public.fabrica_zi('patiserie'), p.id, n->>'pozaCuptor', gen_random_uuid() from public.cq_puncte p where p.organization_id = o and p.sectie = 'patiserie' and p.cod = 'cuptor' and p.activ and not exists (select 1 from public.cq_verificari x where x.punct_id = p.id and x.zi = public.fabrica_zi('patiserie') and x.anulat_la is null); end if;
    if tg_op = 'DELETE' then update public.cq_abateri set rezolvata_la = now(), rezolvata_de = auth.uid(), masura = 'Batch-ul a fost șters din jurnal.' where sursa = 'croissant' and sursa_id = i and rezolvata_la is null;
    elsif new.score is not null then perform horeca.cq_controleaza(o, 'patiserie', 'croissant', i, 'batch-ul ' || coalesce(nullif(new.name, ''), to_char(new.day, 'DD.MM'))); end if;
  exception when others then raise warning 'cq_croissant %: %', i, sqlerrm; end;
  return null;
end $f$;
create trigger cq_croissant after insert or update or delete on public.croissant_batches for each row execute function horeca.cq_croissant();

-- ===== 6. Starea zilei: verde numai când totul este scris, în limite și lămurit =====
create function horeca.cq_lipsa(p_org uuid, p_sectie text, p_zi date) returns table (punct_id bigint, aparat_id bigint, titlu text, critic boolean, pana_la time) language sql stable security definer set search_path to '' as $f$
  select p.id, a.id, case when a.id is not null then a.nume else p.titlu end, p.critic, p.pana_la from public.cq_puncte p left join public.cq_aparate a on p.fel = 'aparate' and a.organization_id = p.organization_id and a.sectie = p.sectie and a.activ and (a.pus_la at time zone 'Europe/Bucharest')::date <= p_zi
  where p.organization_id = p_org and p.sectie = p_sectie and p.activ and not exists (select 1 from public.cq_verificari v where v.punct_id = p.id and v.zi = p_zi and v.anulat_la is null and v.aparat_id is not distinct from a.id) order by p.pozitie, a.id $f$;
create function horeca.cq_batchuri(p_org uuid, p_sectie text) returns table (sursa text, id bigint, zi date, nume text, inchis boolean) language sql stable security definer set search_path to '' as $f$
  select 'batch', b.id, b.zi, b.produs, b.inchis_la is not null from public.cq_batch b where b.organization_id = p_org and b.sectie = p_sectie union all select 'croissant', c.id, c.day, coalesce(nullif(c.name, ''), 'fără nume'), c.score is not null from public.croissant_batches c where p_sectie = 'patiserie' and p_org = public.cmag_org() $f$;
create function horeca.cq_stare(p_org uuid, p_sectie text, p_zi date) returns jsonb language sql stable security definer set search_path to '' as $f$
  with b as (select * from horeca.cq_batchuri(p_org, p_sectie) where zi between p_zi - 7 and p_zi), az as (select * from b where zi = p_zi),
  r as (select x.*, b.nume from b cross join lateral (select * from horeca.cq_reguli_croissant(b.id, p_zi) where b.sursa = 'croissant' union all select * from horeca.cq_reguli_batch(b.id) where b.sursa = 'batch') x where b.inchis and b.zi = p_zi),
  n as (select 'batch' fel, nume || ': ' || text t from r where stare = 'nestiut' union all select 'deschis', nume || ': fără rezultat' from b where not inchis
    union all select 'bon', 'Bon de corecție deschis: ' || c.raport from horeca.bonuri_corectie c join horeca.locatii l on l.organization_id = p_org and l.id = c.locatie_id join public.cmd_sectii s on s.cod = p_sectie and s.space_id = l.portal_space_id where c.organization_id = p_org and c.rezolvat_la is null
    union all select 'aparate', 'Lista frigiderelor este de stabilit' where exists (select 1 from public.cq_puncte p where p.organization_id = p_org and p.sectie = p_sectie and p.activ and p.fel = 'aparate') and not exists (select 1 from public.cq_aparate a where a.organization_id = p_org and a.sectie = p_sectie and a.activ)
    union all select 'limita', x.text from public.cq_verificari v cross join lateral horeca.cq_reguli_punct(v.id) x where v.organization_id = p_org and v.sectie = p_sectie and v.zi = p_zi and v.anulat_la is null and x.stare = 'nestiut'),
  q as (select (select count(*) from public.cq_abateri a where a.organization_id = p_org and a.sectie = p_sectie and a.rezolvata_la is null) abateri, (select count(*) from horeca.cq_lipsa(p_org, p_sectie, p_zi)) lipsa, (select count(*) from public.cq_puncte p where p.organization_id = p_org and p.sectie = p_sectie and p.activ) puncte)
  select jsonb_build_object('stare', case when q.abateri > 0 then 'abateri' when q.puncte = 0 then 'de_stabilit' when q.lipsa > 0 then 'in_lucru' when exists (select 1 from n) then 'de_stabilit' else 'verde' end, 'abateri', q.abateri, 'lipsa', q.lipsa, 'nestiut', (select coalesce(jsonb_agg(distinct n.t), '[]') from n)) from q $f$;
-- Media rebutului la formare: numai după 28 de zile de batch-uri scrise; se arată, nu se aplică.
create function horeca.cq_rebut_mediu(p_org uuid, p_sectie text) returns jsonb language sql stable security definer set search_path to '' as $f$
  with x as (select b.zi, horeca.cq_nr(b.data->>'rebutFormare') r, horeca.cq_nr(b.data->>'bucati') q from public.cq_batch b where b.organization_id = p_org and b.sectie = p_sectie and b.inchis_la is not null and b.zi > current_date - 42
    union all select c.day, horeca.cq_nr(c.data->>'rebutFormare'), horeca.cq_nr(c.data->>'nrBucati') from public.croissant_batches c where p_sectie = 'patiserie' and c.score is not null and c.day > current_date - 42)
  select case when max(zi) - min(zi) >= 27 then jsonb_build_object('medie', round(avg(r), 1), 'unitate', case when p_sectie = 'patiserie' then 'g' else 'buc' end, 'batchuri', count(*)) end from x where r is not null $f$;

-- ===== 7. Ecranul =====
create function public.cq_ecran(p_sectie text default null) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare s public.cmd_sectii; dr text; o uuid := public.cmag_org(); z date;
begin
  select c.* into s from public.cmd_sectii c where horeca.cq_drept(c.cod) is not null and (p_sectie is null or c.cod = p_sectie) order by exists (select 1 from public.cq_puncte p where p.organization_id = o and p.sectie = c.cod and p.activ) desc, c.position limit 1;
  if s.cod is null then raise exception 'Controlul este pentru echipa secției.' using errcode = '42501'; end if;
  dr := horeca.cq_drept(s.cod); z := public.fabrica_zi(s.cod);
  return jsonb_build_object('sectie', s.cod, 'nume', s.nume, 'space_id', s.space_id, 'zi', z, 'drept', dr, 'jurnal', case s.cod when 'patiserie' then 'croissant' when 'brutarie' then 'batch' end, 'stare', horeca.cq_stare(o, s.cod, z),
    'sectii', (select coalesce(jsonb_agg(jsonb_build_object('id', c.cod, 'nume', c.nume) order by c.position), '[]') from public.cmd_sectii c where horeca.cq_drept(c.cod) is not null and exists (select 1 from public.cq_puncte p where p.organization_id = o and p.sectie = c.cod and p.activ)),
    'puncte', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'cod', p.cod, 'titlu', p.titlu, 'ajutor', p.ajutor, 'fel', p.fel, 'critic', p.critic, 'poza', p.poza, 'pana_la', p.pana_la, 'scrise', (select coalesce(jsonb_agg(jsonb_build_object('id', v.id, 'aparat', v.aparat_id, 'produs', v.produs, 'valoare', v.valoare, 'ora', v.ora, 'cu_poza', v.poza is not null, 'de', public.nume_om(v.de), 'la', v.la, 'rau', exists (select 1 from horeca.cq_reguli_punct(v.id) r where r.stare = 'abatere'), 'pot_anula', dr = 'sef' or v.de = auth.uid()) order by v.id), '[]') from public.cq_verificari v where v.punct_id = p.id and v.zi = z and v.anulat_la is null)) order by p.pozitie), '[]') from public.cq_puncte p where p.organization_id = o and p.sectie = s.cod and p.activ),
    'aparate', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'nume', a.nume, 'limita', (select jsonb_build_object('min', t.min_c, 'max', t.max_c) from horeca.limite_temperatura t where t.organization_id = o and t.tipar = 'cq:aparat:' || a.id order by t.id desc limit 1)) order by a.id), '[]') from public.cq_aparate a where a.organization_id = o and a.sectie = s.cod and a.activ),
    'limite', (select coalesce(jsonb_object_agg(p.cod, (select jsonb_build_object('min', t.min_c, 'max', t.max_c) from horeca.limite_temperatura t where t.organization_id = o and t.tipar = 'cq:' || s.cod || ':' || p.cod order by t.id desc limit 1)), '{}') from public.cq_puncte p where p.organization_id = o and p.sectie = s.cod and p.activ and p.fel in ('miez','grade')),
    'abateri', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'text', a.text, 'unde', a.unde, 'la', a.deschisa_la, 'sursa', a.sursa, 'sursa_id', a.sursa_id) order by a.id), '[]') from public.cq_abateri a where a.organization_id = o and a.sectie = s.cod and a.rezolvata_la is null),
    'batchuri', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'sursa', b.sursa, 'nume', b.nume, 'zi', b.zi, 'inchis', b.inchis) order by b.inchis, b.zi desc, b.id desc), '[]') from horeca.cq_batchuri(o, s.cod) b where (b.zi = z or not b.inchis) and b.zi > z - 8),
    'stoc', (select coalesce(jsonb_agg(e.nume order by e.nume), '[]') from public.prod_semi e join public.prod_semi_prag g on g.semi = e.cod and g.sectie = s.cod cross join lateral (select k.cantitate from public.prod_stoc k where k.semi = e.cod order by k.numarat_la desc, k.id desc limit 1) q where e.sectie = s.cod and q.cantitate < g.minim),
    'rebut_neoperat', (select count(*) from public.rebut_linii r where r.sectie = s.cod and r.bon_id is null and r.zi between z - 7 and z), 'rebut_mediu', horeca.cq_rebut_mediu(o, s.cod),
    -- zilele trecute în care secția a lucrat și ceva a rămas nescris; numai șeful secției
    'zile_lipsa', case when dr = 'sef' then (select coalesce(jsonb_agg(jsonb_build_object('zi', d.zi, 'ce', l.ce) order by d.zi desc), '[]') from (select g::date zi from generate_series(z - 7, z - 1, interval '1 day') g) d cross join lateral (select jsonb_agg(x.titlu) ce from horeca.cq_lipsa(o, s.cod, d.zi) x) l where l.ce is not null
      and exists (select 1 from public.cq_verificari v where v.organization_id = o and v.sectie = s.cod and v.zi <= d.zi) and exists (select 1 from public.clockings c where c.space_id = s.space_id and (c.clock_in at time zone 'Europe/Bucharest' + make_interval(hours => s.decalaj_ore))::date = d.zi and s.cod = any (public.cmd_sectiile_omului(c.user_id)))) else '[]' end,
    'proceduri', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'nume', p.nume, 'limite', p.limite, 'produse', cardinality(p.produse)) order by p.nume), '[]') from public.lab_proceduri p where p.organization_id = o and p.sectie = s.cod and p.activ and s.cod <> 'patiserie'),
    'produse', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'nume', c.nume) order by c.position, c.nume), '[]') from public.cmd_produse c where c.sectie = s.cod and c.activ));
end $f$;

-- ===== 8. Ce apasă omul =====
create function horeca.cq_grade(p numeric) returns numeric language plpgsql immutable set search_path to '' as $f$ begin if p is null or p not between -60 and 320 then raise exception 'Verifică temperatura.'; end if; return p; end $f$;
create function public.cq_gata(p_punct bigint, p_cheie uuid, p_valoare numeric default null, p_ora time default null, p_poza text default null, p_aparat bigint default null, p_produs bigint default null) returns bigint language plpgsql security definer set search_path to '' as $f$
declare p public.cq_puncte; i bigint; z date; n text; loc text; a text;
begin
  select * into p from public.cq_puncte where id = p_punct and organization_id = public.cmag_org() and activ; if not found then raise exception 'Punctul nu mai este în listă.'; end if; perform horeca.cq_poate(p.sectie);
  select v.id into i from public.cq_verificari v where v.cheie = p_cheie; if found then return i; end if;      -- aceeași apăsare, retrimisă
  z := public.fabrica_zi(p.sectie); select space_id into loc from public.cmd_sectii where cod = p.sectie; perform pg_advisory_xact_lock(hashtextextended('cq:' || p.id || ':' || z, 0));
  if p.fel in ('aparate','miez','grade') then perform horeca.cq_grade(p_valoare); end if; if p.fel = 'ora' and p_ora is null then raise exception 'Scrie ora.'; end if;
  if p.fel = 'aparate' then select nume into a from public.cq_aparate where id = p_aparat and sectie = p.sectie and organization_id = p.organization_id and activ; if not found then raise exception 'Aparatul nu mai este în listă.'; end if; end if;
  if p.fel = 'miez' then select nume into n from public.cmd_produse where id = p_produs and sectie = p.sectie; if not found then raise exception 'Alege produsul.'; end if; end if;
  if (p.fel = 'poza' or p.poza = 'da' or p_poza is not null) and not horeca.poza_buna(p_poza, loc) then raise exception 'Aici trebuie o poză făcută acum.'; end if;
  if p.fel <> 'miez' then select v.id into i from public.cq_verificari v where v.punct_id = p.id and v.zi = z and v.anulat_la is null and v.aparat_id is not distinct from p_aparat; if found then return i; end if; end if;      -- bifa unui coleg nu se suprascrie
  insert into public.cq_verificari (organization_id, sectie, zi, punct_id, aparat_id, produs, valoare, ora, poza, cheie) values (p.organization_id, p.sectie, z, p.id, case when p.fel = 'aparate' then p_aparat end, n, case when p.fel in ('aparate','miez','grade') then p_valoare end, case when p.fel = 'ora' then p_ora end, p_poza, p_cheie) returning id into i;
  perform horeca.cq_scrie(p.sectie, 'bifa', i, jsonb_build_object('punct', p.cod, 'valoare', p_valoare, 'ora', p_ora)); perform horeca.cq_act(p.sectie, 'a verificat: ' || coalesce(a, n, p.titlu));
  perform horeca.cq_controleaza(p.organization_id, p.sectie, 'punct', i, coalesce(a, n, p.titlu)); return i;
end $f$;
create function public.cq_anuleaza(p_id bigint) returns void language plpgsql security definer set search_path to '' as $f$
declare v public.cq_verificari;
begin
  select * into v from public.cq_verificari where id = p_id and organization_id = public.cmag_org() for update; if not found then raise exception 'Nu mai este în listă.'; end if; perform horeca.cq_poate(v.sectie); if v.anulat_la is not null then return; end if;
  if horeca.cq_drept(v.sectie) <> 'sef' and v.de is distinct from auth.uid() then raise exception 'O anulează cine a scris-o sau șeful secției.'; end if; if v.zi <> public.fabrica_zi(v.sectie) then raise exception 'Ziua s-a încheiat. Rămâne cum a fost scrisă.'; end if;
  update public.cq_verificari set anulat_la = now(), anulat_de = auth.uid() where id = p_id; perform horeca.cq_scrie(v.sectie, 'anulat', p_id, '{}'); perform horeca.cq_act(v.sectie, 'a dat înapoi o verificare');
  perform horeca.cq_controleaza(v.organization_id, v.sectie, 'punct', p_id, coalesce(v.produs, 'verificarea'));
end $f$;
create function public.cq_rezolva(p_id bigint, p_masura text) returns void language plpgsql security definer set search_path to '' as $f$
declare a public.cq_abateri;
begin
  select * into a from public.cq_abateri where id = p_id and organization_id = public.cmag_org() for update; if not found then raise exception 'Abaterea nu mai este în listă.'; end if; perform horeca.cq_poate(a.sectie, true); if a.rezolvata_la is not null then return; end if;
  if length(trim(coalesce(p_masura, ''))) < 3 then raise exception 'Scrie ce ai făcut.'; end if;
  update public.cq_abateri set rezolvata_la = now(), rezolvata_de = auth.uid(), masura = left(trim(p_masura), 300) where id = p_id; perform horeca.cq_scrie(a.sectie, 'rezolvat', p_id, jsonb_build_object('text', a.text, 'masura', p_masura)); perform horeca.cq_act(a.sectie, 'a lămurit abaterea: ' || a.unde);
end $f$;
create function public.cq_aparat(p_sectie text, p_nume text) returns bigint language plpgsql security definer set search_path to '' as $f$
declare i bigint; begin perform horeca.cq_poate(p_sectie, true); if length(trim(coalesce(p_nume, ''))) not between 2 and 60 then raise exception 'Scrie numele.'; end if;
  insert into public.cq_aparate (organization_id, sectie, nume) values (public.cmag_org(), p_sectie, trim(p_nume)) returning id into i; perform horeca.cq_scrie(p_sectie, 'aparat', i, jsonb_build_object('nume', trim(p_nume))); perform horeca.cq_act(p_sectie, 'a pus pe listă: ' || trim(p_nume)); return i;
exception when unique_violation then raise exception 'Este deja în listă.'; end $f$;
create function public.cq_aparat_scos(p_id bigint) returns void language plpgsql security definer set search_path to '' as $f$
declare a public.cq_aparate; begin select * into a from public.cq_aparate where id = p_id and organization_id = public.cmag_org(); if not found then raise exception 'Nu mai este în listă.'; end if; perform horeca.cq_poate(a.sectie, true); update public.cq_aparate set activ = false where id = p_id; perform horeca.cq_scrie(a.sectie, 'aparat_scos', p_id, jsonb_build_object('nume', a.nume)); perform horeca.cq_act(a.sectie, 'a scos de pe listă: ' || a.nume); end $f$;
create function public.cq_ora(p_punct bigint, p_ora time) returns void language plpgsql security definer set search_path to '' as $f$
declare p public.cq_puncte; begin select * into p from public.cq_puncte where id = p_punct and organization_id = public.cmag_org() and activ; if not found then raise exception 'Punctul nu mai este în listă.'; end if; perform horeca.cq_poate(p.sectie, true); update public.cq_puncte set pana_la = p_ora where id = p_punct; perform horeca.cq_scrie(p.sectie, 'ora', p_punct, jsonb_build_object('vechi', p.pana_la, 'nou', p_ora)); perform horeca.cq_act(p.sectie, 'a pus ora la: ' || p.titlu); end $f$;
-- Limita: p_ce = 'aparat:<id>', 'punct:<id>' sau 'procedura:<id>:<cheie>'.
create function public.cq_limita_pune(p_sectie text, p_ce text, p_min numeric, p_max numeric) returns void language plpgsql security definer set search_path to '' as $f$
declare k text[] := string_to_array(p_ce, ':'); t text; l text; o uuid := public.cmag_org();
begin
  perform horeca.cq_poate(p_sectie, true); if p_min is null and p_max is null then raise exception 'Scrie cel puțin o limită.'; end if; if p_min > p_max then raise exception 'Minimul este peste maxim.'; end if;
  if k[1] = 'procedura' then if k[3] not in ('aluat','dospire','maia','fermentare') then raise exception 'Limită necunoscută.'; end if; update public.lab_proceduri set limite = limite || jsonb_build_object(k[3], jsonb_strip_nulls(jsonb_build_object('min', p_min, 'max', p_max))) where id = k[2]::bigint and sectie = p_sectie and organization_id = o and activ; if not found then raise exception 'Procedura nu mai este în listă.'; end if;
  else
    t := case k[1] when 'aparat' then (select 'cq:aparat:' || id from public.cq_aparate where id = k[2]::bigint and sectie = p_sectie and organization_id = o and activ) when 'punct' then (select 'cq:' || sectie || ':' || cod from public.cq_puncte where id = k[2]::bigint and sectie = p_sectie and organization_id = o and activ and fel in ('miez','grade')) end; if t is null then raise exception 'Nu mai este în listă.'; end if;
    select x.id into l from horeca.locatii x join public.cmd_sectii s on s.cod = p_sectie and s.space_id = x.portal_space_id where x.organization_id = o limit 1;
    insert into horeca.limite_temperatura (organization_id, locatie_id, tipar, min_c, max_c, confirmat_de, confirmat_la) values (o, l, t, p_min, p_max, public.nume_om(auth.uid()), now());      -- rând nou: limita veche rămâne în istoric
  end if;
  perform horeca.cq_scrie(p_sectie, 'limita', null, jsonb_build_object('ce', p_ce, 'min', p_min, 'max', p_max)); perform horeca.cq_act(p_sectie, 'a scris o limită de calitate');
end $f$;

-- Batch-ul brutăriei
create function public.cq_batch_nou(p_sectie text, p_produs bigint, p_cheie uuid) returns bigint language plpgsql security definer set search_path to '' as $f$
declare i bigint; n text;
begin
  perform horeca.cq_poate(p_sectie); if p_sectie = 'patiserie' then raise exception 'Batch-ul de croissant se scrie în jurnalul lui.'; end if; select id into i from public.cq_batch where cheie = p_cheie; if found then return i; end if;
  select nume into n from public.cmd_produse where id = p_produs and sectie = p_sectie and activ; if not found then raise exception 'Alege produsul.'; end if;
  insert into public.cq_batch (organization_id, sectie, zi, produs_id, produs, data, cheie) values (public.cmag_org(), p_sectie, public.fabrica_zi(p_sectie), p_produs, n, case when n ~* '\mmaia\M' then '{"maia":"da"}' else '{}' end::jsonb, p_cheie) returning id into i;
  perform horeca.cq_scrie(p_sectie, 'batch_nou', i, jsonb_build_object('produs', n)); perform horeca.cq_act(p_sectie, 'a început un batch: ' || n); return i;
end $f$;
create function horeca.cq_batch_al_meu(p_id bigint) returns public.cq_batch language plpgsql security definer set search_path to '' as $f$ declare b public.cq_batch; begin select * into b from public.cq_batch where id = p_id and organization_id = public.cmag_org() for update; if not found then raise exception 'Batch-ul nu mai este în jurnal.'; end if; perform horeca.cq_poate(b.sectie); return b; end $f$;
create function public.cq_batch(p_id bigint) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare b public.cq_batch; begin select * into b from public.cq_batch where id = p_id and organization_id = public.cmag_org(); if not found or horeca.cq_drept(b.sectie) is null then raise exception 'Batch-ul nu este în jurnalul secției tale.' using errcode = '42501'; end if;
  return jsonb_build_object('id', b.id, 'sectie', b.sectie, 'zi', b.zi, 'produs', b.produs, 'data', b.data, 'inchis_la', b.inchis_la, 'scrie', horeca.cq_drept(b.sectie) <> 'vede', 'reguli', (select coalesce(jsonb_agg(to_jsonb(r)), '[]') from horeca.cq_reguli_batch(b.id) r where b.inchis_la is not null)); end $f$;
create function public.cq_batch_scrie(p_id bigint, p_camp text, p_val text) returns void language plpgsql security definer set search_path to '' as $f$
declare b public.cq_batch := horeca.cq_batch_al_meu(p_id); v text := nullif(left(trim(coalesce(p_val, '')), 300), '');
begin
  if p_camp not in ('maia','maiaOra','maiaTemp','framantareOra','tempAluat','dospireStart','dospireStop','rebutFormare','rebutMotiv','coacereOra','tempMiez','bucati','note') then raise exception 'Câmp necunoscut.'; end if;
  if v is not null and (p_camp ~ 'Ora$|^dospire' and horeca.cq_ora(v) is null or p_camp ~ '^temp|Temp$|^rebutF|^bucati' and horeca.cq_nr(v) is null or p_camp in ('rebutFormare','bucati') and horeca.cq_nr(v) < 0 or p_camp = 'maia' and v not in ('da','nu')) then raise exception 'Verifică ce ai scris.'; end if;
  update public.cq_batch set data = case when v is null then data - p_camp else data || jsonb_build_object(p_camp, v) end where id = p_id; perform horeca.cq_scrie(b.sectie, 'batch', p_id, jsonb_build_object(p_camp, jsonb_build_array(b.data->p_camp, v)));
  if b.inchis_la is not null then perform horeca.cq_controleaza(b.organization_id, b.sectie, 'batch', p_id, b.produs); end if;
end $f$;
create function public.cq_batch_incheie(p_id bigint) returns jsonb language plpgsql security definer set search_path to '' as $f$
declare b public.cq_batch := horeca.cq_batch_al_meu(p_id);
begin
  if b.inchis_la is null then if horeca.cq_nr(b.data->>'bucati') is null then raise exception 'Scrie câte bucăți au ieșit.'; end if; update public.cq_batch set inchis_la = now(), inchis_de = auth.uid() where id = p_id; perform horeca.cq_scrie(b.sectie, 'batch_incheiat', p_id, '{}'); perform horeca.cq_act(b.sectie, 'a încheiat batch-ul: ' || b.produs); perform horeca.cq_controleaza(b.organization_id, b.sectie, 'batch', p_id, b.produs); end if;
  return public.cq_batch(p_id);
end $f$;

-- ===== 9. Planificatorul: șarja începută nu se mai mută, zilele confirmate și maiaua =====
create function horeca.cq_inceput(p_sectie text, p_produs bigint, p_zi date) returns boolean language sql stable security definer set search_path to '' as $f$
  select exists (select 1 from public.cq_batch b where b.organization_id = public.cmag_org() and b.sectie = p_sectie and b.produs_id = p_produs and b.zi = p_zi)
    or exists (select 1 from public.lab_proceduri p join public.croissant_batches c on c.day between p_zi - 1 and p_zi where p.organization_id = public.cmag_org() and p.sectie = p_sectie and p.activ and p.jurnal = 'croissant' and p_produs = any (p.produse)) $f$;
create function horeca.cq_zi_rea(p_sectie text, p_produs bigint, p_zi date) returns text language sql stable security definer set search_path to '' as $f$      -- zilele sunt cele ale sarcinii din „Fabrica”; null = ziua e bună
  select p.nume || ' se face numai ' || (select string_agg((array['luni','marți','miercuri','joi','vineri','sâmbătă','duminică'])[q], ', ' order by q) from unnest(a.zile) q) from public.lab_proceduri p join public.agenda_sarcini a on a.id = p.sarcina_id and a.activ
  where p.organization_id = public.cmag_org() and p.sectie = p_sectie and p.activ and p_produs = any (p.produse) and a.zile is not null and not extract(isodow from p_zi)::int = any (a.zile)
    -- produsul care are și o lucrare din altă zi (coacerea din congelator) se poate face: nu se semnalează
    and not exists (select 1 from public.lab_proceduri q left join public.agenda_sarcini b on b.id = q.sarcina_id and b.activ where q.organization_id = p.organization_id and q.sectie = p_sectie and q.activ and p_produs = any (q.produse) and (b.zile is null or extract(isodow from p_zi)::int = any (b.zile))) order by p.id limit 1 $f$;
-- Maiaua nu are stoc folosibil în Gesto (codul există numai la magazine, trecut prin rețetă). Contează ce a scris brutăria: hrănită azi sau nu.
create function horeca.cq_maia(p_sectie text, p_produs text) returns text language sql stable security definer set search_path to '' as $f$
  select case when p_sectie <> 'brutarie' or p_produs !~* '\mmaia\M' then null when q.zi is null then 'nu este scris când a fost hrănită maiaua' when q.zi < public.fabrica_zi(p_sectie) then 'maiaua nu este hrănită azi' end
  from (select max(v.zi) zi from public.cq_verificari v join public.cq_puncte p on p.id = v.punct_id and p.cod = 'maia_hranita' where v.organization_id = public.cmag_org() and v.sectie = p_sectie and v.anulat_la is null) q $f$;
create or replace function pg_temp.schimba(p_f regprocedure, p_vechi text, p_nou text) returns void language plpgsql as $f$
declare d text := pg_get_functiondef(p_f); begin if length(d) - length(replace(d, p_vechi, '')) <> length(p_vechi) then raise exception '% s-a schimbat între timp. Se verifică înainte de rulare: %', p_f, p_vechi; end if; execute replace(d, p_vechi, p_nou); end $f$;
do $$ begin
  perform pg_temp.schimba('horeca.lab_linii(text,date,date)', 'z.asteapta, z.gata_la is not null', 'z.asteapta, z.gata_la is not null or horeca.cq_inceput(p_sectie, z.produs_id, z.zi)');
  perform pg_temp.schimba('horeca.lab_plan(text,date)', 'when bon.m is not null then ''bon'' when', 'when bon.m is not null then ''bon'' when zr.z is not null then ''zi'' when zr.m is not null then ''maia'' when');
  perform pg_temp.schimba('horeca.lab_plan(text,date)', 'when bon.m is not null then bon.m when', 'when bon.m is not null then bon.m when zr.z is not null then zr.z when zr.m is not null then zr.m when');
  perform pg_temp.schimba('horeca.lab_plan(text,date)', '    cross join lateral (select case when (x.v->>''asteapta'')::boolean then ''tarzie''', '    cross join lateral (select case when not (x.v->>''inceput'')::boolean then horeca.cq_zi_rea(p_sectie, (x.v->>''produs_id'')::bigint, p_zi) end z, case when not (x.v->>''inceput'')::boolean then horeca.cq_maia(p_sectie, x.v->>''produs'') end m) zr
    cross join lateral (select case when (x.v->>''asteapta'')::boolean then ''tarzie''');
  perform pg_temp.schimba('horeca.lab_propune(text,date,text,numeric)', 'and not exists (select 1 from t join public.cmd_comenzi', 'and not exists (select 1 from t where horeca.cq_zi_rea(p_sectie, t.produs_id, d::date) is not null) and not exists (select 1 from t join public.cmd_comenzi');
  perform pg_temp.schimba('public.lab_muta(text,date,jsonb,date,text,boolean)', '    if p_in > p_zi then
      if l.fel', '    if horeca.cq_zi_rea(p_sectie, l.produs_id, p_in) is not null then raise exception ''%.'', horeca.cq_zi_rea(p_sectie, l.produs_id, p_in); end if;
    if p_in > p_zi then
      if l.fel');
  -- ===== 10. Urmărirea (0091): abaterea nerezolvată în 24 de ore ajunge la conducere, prin digestul care există. Mementoul, numai la punctele critice =====
  perform pg_temp.schimba('horeca.urmarire_deschise(uuid,timestamptz)', '  -- închiderea de zi (0090), dacă există', $n$  return query select 'lab_abatere', a.id::text, s.space_id, a.sectie, 'SP', null::uuid, left('Abatere de calitate: ' || a.unde, 120), a.deschisa_la, t.la, coalesce(p_acum >= t.la, false),
      (select case when x.fapta = 'blocat' then x.motiv end from horeca.urmarire_jurnal x where x.organization_id = p_org and x.fel = 'lab_abatere' and x.sursa_id = a.id::text and x.fapta in ('blocat', 'deblocat') order by x.id desc limit 1), '#/calitate?s=' || a.sectie
    from public.cq_abateri a join public.cmd_sectii s on s.cod = a.sectie cross join lateral (select horeca.termen_ore(p_org, 'lab_abatere', a.deschisa_la) la) t where a.organization_id = p_org and a.rezolvata_la is null;
  -- închiderea de zi (0090), dacă există$n$);
end $$;
-- Un mesaj pe punct și pe zi, la oamenii aflați în tură pe secție; dacă nu e nimeni, la șeful ei. Fără oră scrisă de șef nu sună.
create function horeca.cq_memento(p_org uuid, p_acum timestamptz default now()) returns int language plpgsql security definer set search_path to '' as $f$
declare x record; oameni uuid[]; n int := 0;
begin
  for x in select s.cod, s.space_id, z.zi, l.punct_id, min(p.titlu) titlu from public.cmd_sectii s cross join lateral (select public.fabrica_zi(s.cod) zi) z cross join lateral horeca.cq_lipsa(p_org, s.cod, z.zi) l join public.cq_puncte p on p.id = l.punct_id
      where l.critic and l.pana_la is not null and p_acum >= (z.zi + l.pana_la - case when l.pana_la >= time '24:00' - make_interval(hours => s.decalaj_ore) and s.decalaj_ore > 0 then interval '1 day' else interval '0' end) at time zone 'Europe/Bucharest'
        and p_acum < (z.zi + l.pana_la - case when l.pana_la >= time '24:00' - make_interval(hours => s.decalaj_ore) and s.decalaj_ore > 0 then interval '1 day' else interval '0' end) at time zone 'Europe/Bucharest' + interval '3 hours' group by 1, 2, 3, 4 loop
    oameni := array(select t.user_id from horeca.fabrica_in_tura(x.cod, p_acum) t); if cardinality(oameni) = 0 then oameni := array(select u from horeca.urmarire_cui('SP', x.space_id, x.cod, null) u where not horeca.e_liber(u, x.zi)); end if;
    if cardinality(oameni) = 0 or not public.o_data('cq:' || x.punct_id || ':' || x.zi) then continue; end if;
    insert into public.notifications (user_id, kind, title, body, url, space_id) select u, 'memento', 'Așteaptă: ' || x.titlu, 'Scrie valoarea și apasă Done.', '#/calitate?s=' || x.cod, x.space_id from unnest(oameni) u; n := n + cardinality(oameni);
  end loop; return n;
end $f$;
do $$ begin perform pg_temp.schimba('public.urmarire_la_ora(timestamptz)', 'perform horeca.memento_in_urma(o.id, p_acum);', 'perform horeca.memento_in_urma(o.id, p_acum); perform horeca.cq_memento(o.id, p_acum);'); end $$;

do $$ declare f record; begin
  for f in select p.oid::regprocedure r, n.nspname, p.prorettype = 'trigger'::regtype t from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname in ('public','horeca') and p.proname like 'cq\_%' loop
    execute format('revoke all on function %s from public, anon, authenticated', f.r); if f.nspname = 'public' and not f.t then execute format('grant execute on function %s to authenticated', f.r); end if; end loop; end $$;
commit;
