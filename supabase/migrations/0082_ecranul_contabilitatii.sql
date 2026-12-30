-- 0082: ecranul contabilității: documentele lunii, închiderea în cinci pași, jurnalul.
-- Vine după 0057-0070. Nu depinde de celelalte ecrane; dacă registrul facturilor din depozit există, îl numără.
-- Cine intră: conducerea (GM), expertul contabil (EC) și administrativul (ADM) care fac parte din firmă. Nu contează is_admin, sees_all sau „owner” fără unul dintre cele trei roluri.
-- DOCUMENTELE SENSIBILE SUNT ÎNCHISE PENTRU EC ȘI PENTRU ADM. Se deschid numai prin rânduri în horeca.conta_acces, după ce conducerea hotărăște ce vede fiecare. Conducerea le deschide mereu, cu urmă în jurnal.
-- Fișierele sunt numai păstrate. Nicio cifră nu se citește din ele și nimic nu se calculează din ele. Nicio valoare de P&L nu ajunge în ecran.
begin;

-- 1. CE SE CERE ÎN FIECARE LUNĂ (lista o hotărăște EC, nu codul) ---------------------------------------------------------
create table horeca.conta_cerinte (
  organization_id uuid not null references horeca.organizations (id), cod text not null check (cod ~ '^[a-z0-9_]{2,40}$'),
  nume text not null, sursa text not null check (sursa in ('softpro', 'banca', 'spv', 'gesto', 'alta')),
  ritm text not null check (ritm in ('lunar', 'trimestrial', 'anual', 'la_nevoie')),
  pas text check (pas in ('balanta', 'extrase', 'salarii', 'inventare')),       -- pasul de închidere la care contează; null = nu oprește luna
  pe text not null default 'firma' check (pe in ('firma', 'cont', 'magazin')),  -- un document pe firmă, pe cont bancar sau pe magazin
  multiplu boolean not null default false,                                      -- mai multe fișiere în aceeași lună
  pastrare_ani integer not null default 5 check (pastrare_ani in (5, 10)), activ boolean not null default true, pozitie integer not null default 0,
  sensibil boolean not null default true,                                       -- un fel nou pornește închis
  confirmat_de uuid, confirmat_la timestamptz,                                  -- gol = propunerea noastră, neconfirmată de EC
  primary key (organization_id, cod), check (pas is null or ritm <> 'la_nevoie'), check (not multiplu or pe = 'firma'));

-- cine lucrează cu un fel sensibil: rând = da, fără rând = nu. Se scrie numai după hotărârea conducerii.
create table horeca.conta_acces (
  organization_id uuid not null, cod text not null, rol text not null check (rol in ('EC', 'ADM')), hotarat_la date not null, nota text not null default '',
  primary key (organization_id, cod, rol), foreign key (organization_id, cod) references horeca.conta_cerinte (organization_id, cod));

create table horeca.conta_conturi_banca (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations (id),
  banca text not null check (length(trim(banca)) > 1), ultimele4 text not null check (ultimele4 ~ '^[0-9A-Z]{4}$'),   -- IBAN-ul întreg nu se păstrează
  valuta text not null default 'RON' check (valuta ~ '^[A-Z]{3}$'), din_luna date not null check (extract(day from din_luna) = 1), pana_luna date check (pana_luna >= din_luna),
  unique (organization_id, id), unique (organization_id, banca, ultimele4, valuta));

-- termenele se scriu din calendarul ANAF, nu se ghicesc („25 ale lunii” are excepții: în decembrie 2026 a fost 21)
create table horeca.conta_termene (
  organization_id uuid not null, cod text not null, luna date not null check (extract(day from luna) = 1), termen date not null check (termen > luna),
  scris_de uuid not null, scris_la timestamptz not null default now(), primary key (organization_id, cod, luna), foreign key (organization_id, cod) references horeca.conta_cerinte (organization_id, cod));

-- 2. DOCUMENTELE ---------------------------------------------------------------------------------------------------------
create table horeca.conta_documente (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null, cod text not null, luna date not null check (extract(day from luna) = 1),
  cont_id bigint, locatie_id text, titlu text, multiplu boolean not null,
  sursa text not null check (sursa in ('softpro', 'banca', 'spv', 'gesto', 'alta')), cale_intrare text not null default 'manual' check (cale_intrare in ('manual', 'automat')),
  nume_fisier text not null check (length(nume_fisier) between 3 and 200), extensie text not null check (extensie in ('pdf', 'xlsx', 'xls', 'csv', 'xml')),
  cale text not null unique, sha256 text not null check (sha256 ~ '^[0-9a-f]{64}$'), marime bigint check (marime > 0),
  stare text not null default 'asteapta_fisier' check (stare in ('asteapta_fisier', 'incarcat', 'in_verificare', 'validat', 'inlocuit')),
  versiune integer not null default 1 check (versiune > 0), inlocuieste uuid references horeca.conta_documente (id),
  incarcat_de uuid not null, incarcat_la timestamptz not null default now(), validat_de uuid, validat_la timestamptz,
  lamurit_cu uuid references public.profiles (user_id),                         -- la inventar: responsabilul sau șeful de secție cu care s-au lămurit diferențele
  foreign key (organization_id, cod) references horeca.conta_cerinte (organization_id, cod), foreign key (organization_id, cont_id) references horeca.conta_conturi_banca (organization_id, id),
  foreign key (organization_id, locatie_id) references horeca.locatii (organization_id, id), check (stare <> 'validat' or (validat_de is not null and validat_la is not null)));
-- un singur document în vigoare pe loc; versiunile vechi rămân cu starea „inlocuit”
create unique index conta_documente_unul on horeca.conta_documente (organization_id, cod, luna, coalesce(cont_id, 0), coalesce(locatie_id, '')) where not multiplu and stare in ('incarcat', 'in_verificare', 'validat');
create unique index conta_documente_fara_dubluri on horeca.conta_documente (organization_id, sha256) where stare in ('incarcat', 'in_verificare', 'validat');
create index conta_documente_luna on horeca.conta_documente (organization_id, luna);

-- 3. ÎNCHIDEREA ȘI JURNALUL ----------------------------------------------------------------------------------------------
create table horeca.conta_pasi (
  organization_id uuid not null references horeca.organizations (id), luna date not null check (extract(day from luna) = 1),
  pas text not null check (pas in ('balanta', 'extrase', 'salarii', 'inventare', 'inchisa')), gata_de uuid not null, gata_la timestamptz not null default now(),
  gatekeeper text check (gatekeeper in ('curat', 'nerulat')), primary key (organization_id, luna, pas), check ((pas = 'inchisa') = (gatekeeper is not null)));
create table horeca.conta_jurnal (
  id bigint generated always as identity primary key, organization_id uuid not null, la timestamptz not null default clock_timestamp(), user_id uuid,
  fapta text not null check (fapta in ('incarcat', 'deschis', 'validat', 'inlocuit', 'pas_gata', 'pas_redeschis', 'luna_inchisa', 'redeschidere_ceruta', 'luna_redeschisa', 'lista_schimbata')),
  luna date, document_id uuid references horeca.conta_documente (id), detaliu text not null default '');
create index conta_jurnal_deschis on horeca.conta_jurnal (user_id, document_id, la desc) where fapta = 'deschis';
create function horeca.conta_jurnal_fix() returns trigger language plpgsql set search_path to '' as $f$ begin raise exception 'Jurnalul contabilității nu se modifică și nu se șterge.' using errcode = '42501'; end $f$;
create trigger conta_jurnal_fix before update or delete on horeca.conta_jurnal for each row execute function horeca.conta_jurnal_fix();
create trigger conta_jurnal_gol before truncate on horeca.conta_jurnal for each statement execute function horeca.conta_jurnal_fix();
-- documentul nu se șterge și, după închiderea lunii, nu se mai schimbă nici prin funcții
create function horeca.conta_document_fix() returns trigger language plpgsql set search_path to '' as $f$ begin
  if tg_op = 'DELETE' then if old.stare <> 'asteapta_fisier' then raise exception 'Documentul contabil nu se șterge; se înlocuiește.' using errcode = '42501'; end if; return old; end if;
  if exists (select 1 from horeca.conta_pasi p where p.organization_id = new.organization_id and p.luna = new.luna and p.pas = 'inchisa') and (select c.pas is not null from horeca.conta_cerinte c where c.organization_id = new.organization_id and c.cod = new.cod)
    then raise exception 'Luna este închisă. Conducerea o poate redeschide, cu motiv.' using errcode = '42501'; end if;
  if tg_op = 'UPDATE' and (new.cale, new.sha256, new.luna, new.cod, new.organization_id) is distinct from (old.cale, old.sha256, old.luna, old.cod, old.organization_id) then raise exception 'Fișierul și luna unui document nu se schimbă; se încarcă o versiune nouă.' using errcode = '42501'; end if;
  return new; end $f$;
create trigger conta_document_fix before insert or update or delete on horeca.conta_documente for each row execute function horeca.conta_document_fix();

-- 4. DREPTURI: citire directă numai contabilitatea (EC, ADM) și GM; scrierea numai prin funcțiile de mai jos -------------------------------------
-- răspunsul 'EC' = dreptul de lucru al contabilității: rolul EC sau rolul ADM. Jurnalul spune mereu care om a făcut pasul.
create function horeca.conta_drept(p_org uuid) returns text language sql stable security definer set search_path to '' as $f$
  select case when horeca.pnl_drept(p_org) = 'complet' then 'GM' when horeca.pnl_drept(p_org) = 'control' then 'EC'
    when horeca.are_rol(p_org, array['owner', 'finance']) and exists (select 1 from public.rolurile_omului(auth.uid()) r where r = 'ADM') then 'EC' end where public.is_member() $f$;
-- are voie la felul acesta de document? Conducerea da; EC și ADM la cele obișnuite, iar la cele sensibile numai cu rând în conta_acces pentru rolul lor
create function horeca.conta_poate(p_org uuid, p_cod text) returns boolean language sql stable security definer set search_path to '' as $f$
  select case horeca.conta_drept(p_org) when 'GM' then true when 'EC' then exists (select 1 from horeca.conta_cerinte c where c.organization_id = p_org and c.cod = p_cod and (not c.sensibil
    or exists (select 1 from horeca.conta_acces a where a.organization_id = p_org and a.cod = p_cod and (a.rol = 'EC' and horeca.pnl_drept(p_org) = 'control' or a.rol = 'ADM' and exists (select 1 from public.rolurile_omului(auth.uid()) r where r = 'ADM'))))) else false end $f$;
create function horeca.conta_poate_conturi(p_org uuid) returns boolean language sql stable security definer set search_path to '' as $f$
  select horeca.conta_drept(p_org) = 'GM' or exists (select 1 from horeca.conta_cerinte c where c.organization_id = p_org and c.pe = 'cont' and horeca.conta_poate(p_org, c.cod)) $f$;
create function horeca.conta_cere_acces(p_org uuid, p_cod text) returns void language plpgsql stable security definer set search_path to '' as $f$ begin
  if not coalesce(horeca.conta_poate(p_org, p_cod), false) then raise exception 'Documentul acesta este închis pentru contul tău. Accesul îl hotărăște conducerea.' using errcode = '42501'; end if; end $f$;

do $p$ declare t text; begin foreach t in array array['conta_cerinte', 'conta_acces', 'conta_conturi_banca', 'conta_termene', 'conta_documente', 'conta_pasi', 'conta_jurnal'] loop
  execute format('alter table horeca.%I enable row level security', t); execute format('revoke all on horeca.%I from public, anon, authenticated', t); execute format('grant select on horeca.%I to authenticated', t);
  execute format('create policy numai_ec_si_gm on horeca.%I for select to authenticated using (%s)', t, case t when 'conta_jurnal' then 'horeca.conta_drept(organization_id) = ''GM''' when 'conta_documente' then 'horeca.conta_poate(organization_id, cod)'
    when 'conta_conturi_banca' then 'horeca.conta_poate_conturi(organization_id)' else 'horeca.conta_drept(organization_id) in (''EC'', ''GM'')' end); end loop; end $p$;

create function horeca.conta_org(p_rol text default null) returns uuid language plpgsql stable security definer set search_path to '' as $f$ declare o uuid := (select x.id from horeca.organizations x where x.activa and horeca.are_portal(x.id) and horeca.conta_drept(x.id) is not null order by x.slug limit 1); d text := horeca.conta_drept(o); begin
  if d is null then raise exception 'Documentele contabile le văd numai contabilitatea și conducerea.' using errcode = '42501'; end if;
  if p_rol is not null and d <> p_rol then raise exception '%', case p_rol when 'EC' then 'Pasul acesta îl face contabilitatea.' else 'Redeschiderea o face conducerea.' end using errcode = '42501'; end if;
  return o; end $f$;
create function horeca.conta_scrie(p_org uuid, p_fapta text, p_luna date, p_doc uuid default null, p_detaliu text default '') returns void language sql security definer set search_path to '' as $f$
  insert into horeca.conta_jurnal (organization_id, user_id, fapta, luna, document_id, detaliu) values (p_org, auth.uid(), p_fapta, p_luna, p_doc, coalesce(p_detaliu, '')) $f$;

-- 5. BUCKETUL PRIVAT -----------------------------------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values ('contabilitate', 'contabilitate', false, 52428800,
  array['application/pdf', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', 'application/vnd.ms-excel', 'text/csv', 'application/xml', 'text/xml']);
-- încarcă: numai EC, numai pe calea primită de la conta_incarca, cel mult o oră
create function horeca.conta_fisier_incarca(p_cale text) returns boolean language sql stable security definer set search_path to '' as $f$
  select exists (select 1 from horeca.conta_documente d where d.cale = p_cale and d.stare = 'asteapta_fisier' and d.incarcat_de = auth.uid() and d.incarcat_la > now() - interval '1 hour' and horeca.conta_drept(d.organization_id) = 'EC' and horeca.conta_poate(d.organization_id, d.cod)) $f$;
-- deschide: numai contabilitatea (EC, ADM) și GM, numai după ce deschiderea a intrat în jurnal, în următoarele 2 minute
create function horeca.conta_fisier_citeste(p_cale text) returns boolean language sql stable security definer set search_path to '' as $f$
  select exists (select 1 from horeca.conta_documente d join horeca.conta_jurnal j on j.document_id = d.id and j.fapta = 'deschis' and j.user_id = auth.uid() and j.la > now() - interval '2 minutes'
    where d.cale = p_cale and horeca.conta_poate(d.organization_id, d.cod)) $f$;
create policy "contabilitate: încarcă EC" on storage.objects for insert to authenticated with check (bucket_id = 'contabilitate' and horeca.conta_fisier_incarca(name));
create policy "contabilitate: deschide cine are acces, cu urmă în jurnal" on storage.objects for select to authenticated using (bucket_id = 'contabilitate' and (horeca.conta_fisier_citeste(name) or horeca.conta_fisier_incarca(name)));  -- a doua parte: cine tocmai încarcă își poate confirma fișierul
-- nu există politică de modificare sau ștergere. Zidul de mai jos ține și dacă cineva adaugă mai târziu o politică prea largă pentru administratori.
create policy "contabilitate: zid" on storage.objects as restrictive for all to anon, authenticated
  using (bucket_id is distinct from 'contabilitate' or horeca.conta_fisier_citeste(name) or horeca.conta_fisier_incarca(name)) with check (bucket_id is distinct from 'contabilitate' or horeca.conta_fisier_incarca(name));

-- 6. CE LIPSEȘTE ȘI CE A OPRIT GATEKEEPER-UL -------------------------------------------------------------------------------
create function horeca.conta_se_cere(p_ritm text, p_luna date) returns boolean language sql immutable set search_path to '' as $f$
  select case p_ritm when 'lunar' then true when 'trimestrial' then extract(month from p_luna)::int % 3 = 0 when 'anual' then extract(month from p_luna) = 12 else false end $f$;
create function horeca.conta_locuri(p_org uuid, p_luna date) returns table (cod text, pas text, cont_id bigint, locatie_id text, eticheta text, document_id uuid, stare text) language sql stable security definer set search_path to '' as $f$
  select c.cod, c.pas, l.cont_id, l.locatie_id, l.eticheta, d.id, coalesce(d.stare, 'lipseste') from horeca.conta_cerinte c
  cross join lateral (select null::bigint cont_id, null::text locatie_id, ''::text eticheta where c.pe = 'firma'
    union all select b.id, null, case when horeca.conta_poate(p_org, c.cod) then b.banca || ' · ' || b.ultimele4 || ' · ' || b.valuta else '' end from horeca.conta_conturi_banca b where c.pe = 'cont' and b.organization_id = p_org and p_luna >= b.din_luna and (b.pana_luna is null or p_luna <= b.pana_luna)
    union all select null, k.id, k.nume from horeca.locatii k where c.pe = 'magazin' and k.organization_id = p_org and k.activa and k.tip = 'magazin'
    union all select null, null, 'de_stabilit: niciun cont bancar în listă' where c.pe = 'cont' and not exists (select 1 from horeca.conta_conturi_banca b where b.organization_id = p_org and p_luna >= b.din_luna and (b.pana_luna is null or p_luna <= b.pana_luna))) l
  -- la documentele multiple contează cel mai puțin verificat
  left join lateral (select x.id, x.stare from horeca.conta_documente x where x.organization_id = p_org and x.cod = c.cod and x.luna = p_luna and x.cont_id is not distinct from l.cont_id and x.locatie_id is not distinct from l.locatie_id and x.stare in ('incarcat', 'in_verificare', 'validat')
    order by array_position(array['incarcat', 'in_verificare', 'validat'], x.stare), x.incarcat_la limit 1) d on true
  where c.organization_id = p_org and c.activ and horeca.conta_se_cere(c.ritm, p_luna) $f$;

-- numai numărători: niciun leu. „nerulat” = P&L-ul lunii nu a fost încă pus prin Gatekeeper; nu înseamnă curat.
-- aceeași listă ca horeca.pnl_probleme, fără sume, dar fără să ceară dreptul la P&L: altfel ADM ar primi o listă goală și ar închide luna pe nevăzute
create function horeca.conta_probleme(p_org uuid, p_luna date) returns table (unitate text, categorie text, ce text, stare text, comentariu text) language sql stable security definer set search_path to '' as $f$
  select coalesce(l.nume, 'Firma'), n.categorie, n.subcategorie, n.status_sursa, regexp_replace(regexp_replace(n.comentariu, '-?\d[\d.,\s\u00a0]*(lei|RON|%)', '…', 'gi'), '\m\d{1,3}([.\s]\d{3})+(,\d+)?(?!\d)|\m\d+,\d+', '…', 'g')
  from (select distinct on (x.nivel, coalesce(x.location_id, x.production_unit), x.perioada_start) x.* from horeca.pnl_snapshots x where x.organization_id = p_org and x.perioada_start >= p_luna and x.perioada_start < (p_luna + interval '1 month')::date
      and exists (select 1 from horeca.pnl_lines y where y.organization_id = p_org and y.snapshot_id = x.id) order by x.nivel, coalesce(x.location_id, x.production_unit), x.perioada_start, x.calculat_la desc) s
  join horeca.pnl_lines n on n.organization_id = p_org and n.snapshot_id = s.id and n.status_sursa <> 'ok' left join horeca.locatii l on l.organization_id = p_org and l.id = coalesce(s.location_id, s.production_unit)
  order by 1, n.id $f$;
create function horeca.conta_gatekeeper(p_org uuid, p_luna date) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare s date := (p_luna + interval '1 month')::date; l int; b int; f int := 0; r boolean; begin
  select count(*) into l from horeca.conta_probleme(p_org, p_luna);
  select count(*) into b from horeca.bonuri_corectie x where x.organization_id = p_org and x.rezolvat_la is null and x.de_la < s and x.pana_la >= p_luna;
  if to_regclass('horeca.facturi_furnizori') is not null then execute 'select count(*) from horeca.facturi_furnizori where organization_id = $1 and data_factura >= $2 and data_factura < $3 and status_sursa <> ''ok''' into f using p_org, p_luna, s; end if;
  r := exists (select 1 from horeca.pnl_snapshots x join horeca.pnl_lines y on y.organization_id = p_org and y.snapshot_id = x.id where x.organization_id = p_org and x.nivel = 'consolidat' and x.perioada_start = p_luna and x.perioada_end >= s - 1);   -- luna întreagă, pe toată firma
  return jsonb_build_object('linii', l, 'bonuri', b, 'documente', f, 'stare', case when l + b + f > 0 then 'deschis' when r then 'curat' else 'nerulat' end); end $f$;

create function horeca.conta_pastrare(p_luna date, p_ani integer) returns date language sql immutable set search_path to '' as $f$
  select case p_ani when 5 then make_date(extract(year from p_luna)::int + 6, 6, 30) else make_date(extract(year from p_luna)::int + p_ani, 12, 31) end $f$;  -- 5 ani de la 1 iulie a anului următor; 10 ani de la sfârșitul exercițiului

-- 7. ÎNCĂRCAREA: întâi calea, apoi fișierul, apoi confirmarea că a ajuns ----------------------------------------------------
create function public.conta_incarca(p jsonb) returns jsonb language plpgsql security definer set search_path to '' as $f$
declare o uuid := horeca.conta_org('EC'); c horeca.conta_cerinte; l date := (p->>'luna')::date; k bigint := (p->>'cont')::bigint; m text := nullif(p->>'magazin', ''); e text := lower(substring(p->>'fisier' from '\.([A-Za-z]+)$')); i uuid := gen_random_uuid(); v horeca.conta_documente; cale text; begin
  select * into c from horeca.conta_cerinte where organization_id = o and cod = p->>'fel' and activ; if c.cod is null then raise exception 'Alege felul documentului.'; end if; perform horeca.conta_cere_acces(o, c.cod);
  if l is null or extract(day from l) <> 1 or l > (now() at time zone 'Europe/Bucharest')::date or l < date '2020-01-01' then raise exception 'Alege luna și anul documentului.'; end if;
  if c.ritm <> 'la_nevoie' and not horeca.conta_se_cere(c.ritm, l) then raise exception '% se încarcă pe ultima lună a perioadei.', c.nume; end if;
  if (c.pe = 'cont') <> (k is not null) then raise exception '%', case when c.pe = 'cont' then 'Alege contul bancar.' else 'Contul bancar se alege numai la extrase.' end; end if;
  if (c.pe = 'magazin') <> (m is not null) then raise exception '%', case when c.pe = 'magazin' then 'Alege magazinul.' else 'Magazinul se alege numai la inventar.' end; end if;
  if k is not null and not exists (select 1 from horeca.conta_conturi_banca b where b.organization_id = o and b.id = k) or m is not null and not exists (select 1 from horeca.locatii t where t.organization_id = o and t.id = m and t.tip = 'magazin') then raise exception 'Contul sau magazinul nu este în listă.'; end if;
  if e is null or e not in ('pdf', 'xlsx', 'xls', 'csv', 'xml') then raise exception 'Se primesc PDF, Excel, CSV și XML.'; end if;
  if c.ritm = 'la_nevoie' and length(trim(coalesce(p->>'titlu', ''))) < 3 then raise exception 'Scrie pe scurt ce este documentul.'; end if;
  select * into v from horeca.conta_documente where organization_id = o and sha256 = p->>'sha256' and stare in ('incarcat', 'in_verificare', 'validat'); if v.id is not null and not horeca.conta_poate(o, v.cod) then raise exception 'Fișierul acesta este deja încărcat.'; end if; if v.id is not null then raise exception 'Fișierul acesta este deja încărcat, la % din %.', (select nume from horeca.conta_cerinte where organization_id = o and cod = v.cod), to_char(v.luna, 'MM.YYYY'); end if;
  if not c.multiplu then select * into v from horeca.conta_documente where organization_id = o and cod = c.cod and luna = l and cont_id is not distinct from k and locatie_id is not distinct from m and stare in ('incarcat', 'in_verificare', 'validat'); end if;
  if v.id is not null and not coalesce((p->>'inlocuieste')::boolean, false) then raise exception 'Există deja un document pentru luna aceasta. Alege „Înlocuiește”.' using errcode = 'P0002'; end if;
  delete from horeca.conta_documente where organization_id = o and incarcat_de = auth.uid() and stare = 'asteapta_fisier' and incarcat_la < now() - interval '1 day';
  cale := o || '/' || to_char(l, 'YYYY-MM') || '/' || i || '.' || e;          -- calea nu spune ce este fișierul
  insert into horeca.conta_documente (id, organization_id, cod, luna, cont_id, locatie_id, titlu, multiplu, sursa, nume_fisier, extensie, cale, sha256, versiune, inlocuieste, incarcat_de)
    values (i, o, c.cod, l, k, m, nullif(trim(p->>'titlu'), ''), c.multiplu, c.sursa, p->>'fisier', e, cale, p->>'sha256', coalesce(v.versiune, 0) + 1, v.id, auth.uid());
  return jsonb_build_object('id', i, 'cale', cale); end $f$;

create function public.conta_incarcat(p_id uuid) returns void language plpgsql security definer set search_path to '' as $f$
declare o uuid := horeca.conta_org('EC'); d horeca.conta_documente; s bigint; pp text; begin
  select * into d from horeca.conta_documente where id = p_id and organization_id = o and incarcat_de = auth.uid() and stare = 'asteapta_fisier' for update; if d.id is null then raise exception 'Încărcarea nu mai este deschisă.'; end if; perform horeca.conta_cere_acces(o, d.cod);
  if not exists (select 1 from storage.objects x where x.bucket_id = 'contabilitate' and x.name = d.cale) then raise exception 'Fișierul nu a ajuns. Încearcă din nou.'; end if;
  select (to_jsonb(x)->'metadata'->>'size')::bigint into s from storage.objects x where x.bucket_id = 'contabilitate' and x.name = d.cale;
  if d.inlocuieste is not null then update horeca.conta_documente set stare = 'inlocuit' where id = d.inlocuieste; perform horeca.conta_scrie(o, 'inlocuit', d.luna, d.inlocuieste, 'versiunea ' || d.versiune || ' îi ia locul'); end if;
  update horeca.conta_documente set stare = 'incarcat', marime = nullif(s, 0) where id = p_id; perform horeca.conta_scrie(o, 'incarcat', d.luna, p_id);
  -- pasul bifat pe versiunea veche se redeschide singur
  select pas into pp from horeca.conta_cerinte where organization_id = o and cod = d.cod;
  delete from horeca.conta_pasi where organization_id = o and luna = d.luna and pas = pp; if found then perform horeca.conta_scrie(o, 'pas_redeschis', d.luna, p_id, pp); end if; end $f$;

-- 8. DESCHIDEREA ȘI VALIDAREA ----------------------------------------------------------------------------------------------
create function public.conta_deschide(p_id uuid) returns jsonb language plpgsql security definer set search_path to '' as $f$ declare o uuid := horeca.conta_org(); d horeca.conta_documente; begin
  select * into d from horeca.conta_documente where id = p_id and organization_id = o and stare <> 'asteapta_fisier' for update; if d.id is null then raise exception 'Documentul nu există.'; end if; perform horeca.conta_cere_acces(o, d.cod);
  perform horeca.conta_scrie(o, 'deschis', d.luna, p_id);
  if d.stare = 'incarcat' and horeca.conta_drept(o) = 'EC' then update horeca.conta_documente set stare = 'in_verificare' where id = p_id; end if;
  return jsonb_build_object('cale', d.cale, 'nume', d.nume_fisier, 'secunde', 60); end $f$;         -- pagina cere apoi un link semnat de 60 de secunde

create function public.conta_valideaza(p_id uuid, p_lamurit_cu uuid default null) returns void language plpgsql security definer set search_path to '' as $f$ declare o uuid := horeca.conta_org('EC'); d horeca.conta_documente; begin
  select * into d from horeca.conta_documente where id = p_id and organization_id = o for update; if d.id is null then raise exception 'Documentul nu există.'; end if; perform horeca.conta_cere_acces(o, d.cod);
  if d.stare = 'incarcat' then raise exception 'Deschide documentul înainte să îl validezi.'; end if;
  if d.stare is distinct from 'in_verificare' then raise exception 'Documentul nu așteaptă validare.'; end if;
  if d.locatie_id is not null and not exists (select 1 from public.profiles p cross join lateral public.rolurile_omului(p.user_id) r where p.user_id = p_lamurit_cu and p.active and r in ('RL', 'SP', 'DP')) then raise exception 'Alege cu cine ai lămurit diferențele: responsabilul sau șeful de secție.'; end if;
  update horeca.conta_documente set stare = 'validat', validat_de = auth.uid(), validat_la = now(), lamurit_cu = case when d.locatie_id is not null then p_lamurit_cu end where id = p_id; perform horeca.conta_scrie(o, 'validat', d.luna, p_id); end $f$;

-- 9. CEI CINCI PAȘI: un singur Done pe pas ---------------------------------------------------------------------------------
create function public.conta_pas_gata(p_luna date, p_pas text) returns void language plpgsql security definer set search_path to '' as $f$
declare o uuid := horeca.conta_org('EC'); n text; g jsonb; begin
  if p_pas not in ('balanta', 'extrase', 'salarii', 'inventare', 'inchisa') or extract(day from p_luna) <> 1 then raise exception 'Pas necunoscut.'; end if;
  perform pg_advisory_xact_lock(hashtextextended('conta' || o || p_luna, 0));
  if (p_luna + interval '1 month')::date > (now() at time zone 'Europe/Bucharest')::date then raise exception 'Luna nu s-a terminat.'; end if;
  if exists (select 1 from horeca.conta_pasi where organization_id = o and luna = p_luna and pas = 'inchisa') then raise exception 'Luna este deja închisă.'; end if;
  -- Done pe un pas îl apasă numai cine poate deschide toate documentele lui
  perform horeca.conta_cere_acces(o, c.cod) from horeca.conta_cerinte c where c.organization_id = o and c.activ and c.pas = p_pas;
  select string_agg(distinct c.nume || case when l.eticheta <> '' then ' (' || l.eticheta || ')' else '' end, ', ') into n from horeca.conta_locuri(o, p_luna) l join horeca.conta_cerinte c on c.organization_id = o and c.cod = l.cod where l.stare <> 'validat' and (l.pas = p_pas or p_pas = 'inchisa' and l.pas is not null);
  if n is not null then raise exception 'Mai trebuie validat: %.', n; end if;
  if p_pas = 'inchisa' then
    select string_agg(x, ', ') into n from unnest(array['balanta', 'extrase', 'salarii', 'inventare']) x where not exists (select 1 from horeca.conta_pasi where organization_id = o and luna = p_luna and pas = x); if n is not null then raise exception 'Pași neterminați: %.', n; end if;
    g := horeca.conta_gatekeeper(o, p_luna); if g->>'stare' = 'deschis' then raise exception 'Gatekeeper: % rânduri neclare, % bonuri de corecție, % documente nevalidate.', g->>'linii', g->>'bonuri', g->>'documente'; end if; end if;
  insert into horeca.conta_pasi (organization_id, luna, pas, gata_de, gatekeeper) values (o, p_luna, p_pas, auth.uid(), case when p_pas = 'inchisa' then g->>'stare' end) on conflict do nothing; if not found then return; end if;
  perform horeca.conta_scrie(o, case when p_pas = 'inchisa' then 'luna_inchisa' else 'pas_gata' end, p_luna, null, case when p_pas = 'inchisa' then 'gatekeeper ' || (g->>'stare') else p_pas end);
  if p_pas = 'inchisa' then insert into public.notifications (user_id, kind, title, body, url) select m.user_id, 'contabilitate', 'Luna ' || to_char(p_luna, 'MM.YYYY') || ' este închisă', case when g->>'stare' = 'nerulat' then 'Documentele sunt validate. P&L-ul lunii nu a trecut încă prin Gatekeeper.' else 'Documentele sunt validate și Gatekeeper-ul este curat.' end, '#/contabilitate'
    from horeca.organization_members m join public.profiles p on p.user_id = m.user_id and p.active and p.role_code = 'GM' where m.organization_id = o and m.activ and m.rol = 'owner'; end if; end $f$;

create function public.conta_cere_redeschidere(p_luna date, p_motiv text) returns void language plpgsql security definer set search_path to '' as $f$ declare o uuid := horeca.conta_org('EC'); begin
  if length(trim(coalesce(p_motiv, ''))) < 5 then raise exception 'Scrie motivul.'; end if;
  if not exists (select 1 from horeca.conta_pasi where organization_id = o and luna = p_luna and pas = 'inchisa') then raise exception 'Luna nu este închisă.'; end if;
  perform horeca.conta_scrie(o, 'redeschidere_ceruta', p_luna, null, trim(p_motiv));
  insert into public.notifications (user_id, kind, title, body, url) select m.user_id, 'contabilitate', 'Contabilitatea cere redeschiderea lunii ' || to_char(p_luna, 'MM.YYYY'), 'Motivul este în ecranul de contabilitate.', '#/contabilitate' from horeca.organization_members m join public.profiles p on p.user_id = m.user_id and p.active and p.role_code = 'GM' where m.organization_id = o and m.activ and m.rol = 'owner'; end $f$;
create function public.conta_redeschide(p_luna date, p_motiv text) returns void language plpgsql security definer set search_path to '' as $f$ declare o uuid := horeca.conta_org('GM'); begin
  if length(trim(coalesce(p_motiv, ''))) < 5 then raise exception 'Scrie motivul redeschiderii.'; end if;
  delete from horeca.conta_pasi where organization_id = o and luna = p_luna and pas = 'inchisa'; if not found then raise exception 'Luna nu este închisă.'; end if;
  perform horeca.conta_scrie(o, 'luna_redeschisa', p_luna, null, trim(p_motiv));
  insert into public.notifications (user_id, kind, title, body, url) select m.user_id, 'contabilitate', 'Luna ' || to_char(p_luna, 'MM.YYYY') || ' a fost redeschisă', 'Pașii bifați rămân; se redeschide doar pasul al cărui document îl înlocuiești.', '#/contabilitate' from horeca.organization_members m join public.profiles p on p.user_id = m.user_id and p.active and exists (select 1 from public.rolurile_omului(p.user_id) r where r in ('EC', 'ADM')) where m.organization_id = o and m.activ; end $f$;

-- 10. LISTELE EC ------------------------------------------------------------------------------------------------------------
create function public.conta_cont_banca(p_banca text, p_ultimele4 text, p_valuta text, p_din_luna date, p_pana_luna date default null) returns bigint language plpgsql security definer set search_path to '' as $f$ declare o uuid := horeca.conta_org('EC'); i bigint; begin
  if not horeca.conta_poate_conturi(o) then raise exception 'Conturile bancare sunt închise pentru contul tău. Accesul îl hotărăște conducerea.' using errcode = '42501'; end if;
  insert into horeca.conta_conturi_banca as b (organization_id, banca, ultimele4, valuta, din_luna, pana_luna) values (o, trim(p_banca), upper(trim(p_ultimele4)), upper(trim(p_valuta)), p_din_luna, p_pana_luna)
    on conflict (organization_id, banca, ultimele4, valuta) do update set din_luna = excluded.din_luna, pana_luna = excluded.pana_luna returning b.id into i;
  perform horeca.conta_scrie(o, 'lista_schimbata', null, null, 'cont ' || trim(p_banca) || ' ' || upper(trim(p_ultimele4))); return i; end $f$;
create function public.conta_cerinta(p_cod text, p_activ boolean, p_ritm text) returns void language plpgsql security definer set search_path to '' as $f$ declare o uuid := horeca.conta_org('EC'); begin
  update horeca.conta_cerinte set activ = p_activ, ritm = p_ritm, confirmat_de = auth.uid(), confirmat_la = now() where organization_id = o and cod = p_cod; if not found then raise exception 'Felul acesta nu există.'; end if;
  perform horeca.conta_scrie(o, 'lista_schimbata', null, null, p_cod || ': ' || case when p_activ then p_ritm else 'nu se cere' end); end $f$;
create function public.conta_termen(p_cod text, p_luna date, p_termen date) returns void language plpgsql security definer set search_path to '' as $f$ declare o uuid := horeca.conta_org('EC'); begin
  insert into horeca.conta_termene (organization_id, cod, luna, termen, scris_de) values (o, p_cod, p_luna, p_termen, auth.uid()) on conflict (organization_id, cod, luna) do update set termen = excluded.termen, scris_de = excluded.scris_de, scris_la = now();
  perform horeca.conta_scrie(o, 'lista_schimbata', p_luna, null, p_cod || ' termen ' || to_char(p_termen, 'DD.MM.YYYY')); end $f$;

-- cine vede pagina în meniu: EC (lucrează), GM (se uită și redeschide) sau nimic
create function public.conta_am() returns text language sql stable security definer set search_path to '' as $f$
  select horeca.conta_drept(x.id) from horeca.organizations x where x.activa and horeca.are_portal(x.id) and horeca.conta_drept(x.id) is not null order by x.slug limit 1 $f$;

-- 11. ECRANUL: o singură citire --------------------------------------------------------------------------------------------
create function public.conta_ecran(p_luna date default null) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare o uuid := horeca.conta_org(); d text := horeca.conta_drept(o); azi date := (now() at time zone 'Europe/Bucharest')::date; l date := coalesce(date_trunc('month', p_luna)::date, (date_trunc('month', azi) - interval '1 month')::date); begin
  return jsonb_build_object('drept', d, 'luna', l, 'azi', azi, 'inchisa', (select jsonb_build_object('la', gata_la, 'de', public.nume_om(gata_de), 'gatekeeper', gatekeeper) from horeca.conta_pasi where organization_id = o and luna = l and pas = 'inchisa'),
   'pasi', (select jsonb_agg(jsonb_build_object('pas', x.p, 'gata', g.gata_la is not null, 'gata_la', g.gata_la, 'cer', q.cer, 'validate', q.ok, 'acces', not exists (select 1 from horeca.conta_cerinte c where c.organization_id = o and c.activ and c.pas = x.p and not horeca.conta_poate(o, c.cod))) order by x.n) from unnest(array['balanta', 'extrase', 'salarii', 'inventare', 'inchisa']) with ordinality x(p, n)
      left join horeca.conta_pasi g on g.organization_id = o and g.luna = l and g.pas = x.p left join lateral (select count(*) cer, count(*) filter (where z.stare = 'validat') ok from horeca.conta_locuri(o, l) z where z.pas = x.p) q on true),
   'locuri', (select coalesce(jsonb_agg(jsonb_build_object('fel', z.cod, 'nume', c.nume, 'pas', z.pas, 'sursa', c.sursa, 'cont', z.cont_id, 'magazin', z.locatie_id, 'eticheta', z.eticheta, 'pe', c.pe, 'multiplu', c.multiplu, 'acces', horeca.conta_poate(o, z.cod), 'document', case when horeca.conta_poate(o, z.cod) then z.document_id end, 'stare', z.stare, 'termen', coalesce(to_char(t.termen, 'YYYY-MM-DD'), 'de_stabilit'), 'confirmat', c.confirmat_la is not null) order by c.pozitie, z.eticheta), '[]') from horeca.conta_locuri(o, l) z join horeca.conta_cerinte c on c.organization_id = o and c.cod = z.cod left join horeca.conta_termene t on t.organization_id = o and t.cod = z.cod and t.luna = l),
   'istoric', (select coalesce(jsonb_agg(jsonb_build_object('id', k.id, 'fel', k.cod, 'nume', c.nume, 'titlu', k.titlu, 'fisier', k.nume_fisier, 'sursa', k.sursa, 'intrare', k.cale_intrare, 'stare', k.stare, 'versiune', k.versiune, 'cont', k.cont_id, 'magazin', k.locatie_id, 'la', k.incarcat_la, 'de', public.nume_om(k.incarcat_de), 'validat_la', k.validat_la, 'pastrat_pana', horeca.conta_pastrare(k.luna, c.pastrare_ani)) order by k.incarcat_la desc), '[]') from horeca.conta_documente k join horeca.conta_cerinte c on c.organization_id = o and c.cod = k.cod where k.organization_id = o and k.luna = l and k.stare <> 'asteapta_fisier' and horeca.conta_poate(o, k.cod)),
   'gatekeeper', horeca.conta_gatekeeper(o, l) || jsonb_build_object('de_lamurit', (select coalesce(jsonb_agg(to_jsonb(z)), '[]') from horeca.conta_probleme(o, l) z),
      'lista_bonuri', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'unitate', k.nume, 'fisier', x.nume_fisier, 'de_la', x.de_la, 'pana_la', x.pana_la, 'randuri', x.randuri, 'inca', x.inca) order by x.creat_la), '[]') from horeca.bonuri_corectie x left join horeca.locatii k on k.organization_id = o and k.id = x.locatie_id where x.organization_id = o and x.rezolvat_la is null and x.de_la < (l + interval '1 month')::date and x.pana_la >= l)), 'conturi', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'banca', banca, 'ultimele4', ultimele4, 'valuta', valuta) order by banca, ultimele4), '[]') from horeca.conta_conturi_banca where organization_id = o and horeca.conta_poate_conturi(o) and l >= din_luna and (pana_luna is null or l <= pana_luna)),
   'feluri', (select coalesce(jsonb_agg(jsonb_build_object('fel', cod, 'nume', nume, 'ritm', ritm, 'pe', pe) order by pozitie), '[]') from horeca.conta_cerinte where organization_id = o and activ and horeca.conta_poate(o, cod) and (ritm = 'la_nevoie' or horeca.conta_se_cere(ritm, l))),
   'lista', (select coalesce(jsonb_agg(jsonb_build_object('fel', cod, 'nume', nume, 'ritm', ritm, 'activ', activ, 'pas', pas) order by pozitie), '[]') from horeca.conta_cerinte where organization_id = o),
   'conturi_acces', horeca.conta_poate_conturi(o), 'acces_nehotarat', exists (select 1 from horeca.conta_cerinte where organization_id = o and activ and sensibil) and not exists (select 1 from horeca.conta_acces where organization_id = o),
   'cu_cine', (select coalesce(jsonb_agg(jsonb_build_object('id', p.user_id, 'nume', public.nume_om(p.user_id)) order by p.full_name), '[]') from public.profiles p where p.active and exists (select 1 from public.rolurile_omului(p.user_id) r where r in ('RL', 'SP', 'DP'))),
   'redeschidere_ceruta', (select jsonb_build_object('la', j.la, 'motiv', j.detaliu) from horeca.conta_jurnal j where j.organization_id = o and j.luna = l and j.fapta = 'redeschidere_ceruta' and exists (select 1 from horeca.conta_pasi where organization_id = o and luna = l and pas = 'inchisa') and not exists (select 1 from horeca.conta_jurnal r where r.organization_id = o and r.luna = l and r.fapta = 'luna_redeschisa' and r.la > j.la) order by j.la desc limit 1),
   'jurnal', case when d = 'GM' then (select coalesce(jsonb_agg(to_jsonb(q) order by q.la desc), '[]') from (select j.la, public.nume_om(j.user_id) cine, j.fapta, j.detaliu, k.nume_fisier fisier from horeca.conta_jurnal j left join horeca.conta_documente k on k.id = j.document_id where j.organization_id = o and j.luna = l order by j.la desc limit 100) q) end); end $f$;
-- pentru „Firma azi” (GM): numai starea, fără documente
create function public.conta_stare(p_luna date) returns jsonb language plpgsql stable security definer set search_path to '' as $f$ declare o uuid := horeca.conta_org('GM'); g jsonb := horeca.conta_gatekeeper(o, p_luna); i horeca.conta_pasi; n int; begin
  select * into i from horeca.conta_pasi where organization_id = o and luna = p_luna and pas = 'inchisa'; select count(*) into n from horeca.conta_pasi where organization_id = o and luna = p_luna;
  return jsonb_build_object('luna', p_luna, 'pasi_gata', n, 'inchisa_la', i.gata_la, 'gatekeeper', g, 'culoare', case when n = 0 then 'gri' when i.gata_la is null or g->>'stare' <> 'curat' then 'galben' else 'verde' end); end $f$;

-- 12. NIMENI NU CHEAMĂ FUNCȚIILE FĂRĂ CONT ---------------------------------------------------------------------------------
do $p$ declare f regprocedure; begin for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname in ('public', 'horeca') and p.proname like 'conta\_%' loop
  execute format('revoke all on function %s from public, anon, authenticated', f); if f::text !~ '^horeca\.' or f::text ~ '^horeca\.conta_(drept|poate|poate_conturi|fisier_incarca|fisier_citeste)\(' then execute format('grant execute on function %s to authenticated', f); end if; end loop; end $p$;
grant execute on function horeca.conta_fisier_incarca(text), horeca.conta_fisier_citeste(text) to anon;   -- „zidul” se evaluează și pentru vizitatori; fără cont răspunsul este mereu nu

-- 13. LISTA DE PORNIRE: propunere, de confirmat de EC (confirmat_la este gol) ------------------------------------------------
insert into horeca.conta_cerinte (organization_id, cod, nume, sursa, ritm, pas, pe, multiplu, pastrare_ani, pozitie, sensibil) select o.id, v.*, v.cod not in ('inventar', 'receptii', 'transferuri') from horeca.organizations o cross join (values
  ('balanta', 'Balanța de verificare', 'softpro', 'lunar', 'balanta', 'firma', false, 5, 10), ('jurnal_cumparari', 'Jurnalul de cumpărări (TVA)', 'softpro', 'lunar', 'balanta', 'firma', false, 5, 20), ('jurnal_vanzari', 'Jurnalul de vânzări (TVA)', 'softpro', 'lunar', 'balanta', 'firma', false, 5, 30),
  ('extras', 'Extras de cont', 'banca', 'lunar', 'extrase', 'cont', false, 5, 40),
  ('stat_plata', 'Stat de plată și centralizator salarii', 'softpro', 'lunar', 'salarii', 'firma', false, 5, 50), ('d112', 'Declarația 112 cu recipisa', 'spv', 'lunar', 'salarii', 'firma', false, 5, 60), ('plata_taxe', 'Dovada plății taxelor', 'banca', 'lunar', 'salarii', 'firma', true, 5, 70),
  ('inventar', 'Fișa de diferențe de inventar', 'gesto', 'lunar', 'inventare', 'magazin', false, 5, 80), ('receptii', 'Lista recepțiilor', 'gesto', 'lunar', 'inventare', 'firma', true, 5, 90), ('transferuri', 'Bonurile de transfer', 'gesto', 'lunar', 'inventare', 'firma', true, 5, 100),
  ('d300', 'Decontul de TVA (300)', 'spv', 'lunar', null, 'firma', false, 5, 110), ('d394', 'Declarația 394', 'spv', 'lunar', null, 'firma', false, 5, 120), ('d406', 'D406 (SAF-T)', 'spv', 'lunar', null, 'firma', false, 5, 130), ('d100', 'Declarația 100', 'spv', 'trimestrial', null, 'firma', false, 5, 140),
  ('situatii_anuale', 'Situațiile financiare anuale (bilanțul)', 'softpro', 'anual', null, 'firma', false, 10, 150), ('raportare_semestriala', 'Raportarea semestrială', 'softpro', 'la_nevoie', null, 'firma', false, 5, 160), ('altele', 'Alt document sau notă contabilă', 'alta', 'la_nevoie', null, 'firma', true, 5, 170)
) v (cod, nume, sursa, ritm, pas, pe, multiplu, pastrare_ani, pozitie) where o.activa and horeca.are_portal(o.id);
-- Cum se deschide un fel sensibil, după hotărârea conducerii (exemplu, nu se rulează aici):
--   insert into horeca.conta_acces (organization_id, cod, rol, hotarat_la) select organization_id, cod, 'EC', date 'AAAA-LL-ZZ' from horeca.conta_cerinte where sensibil;
notify pgrst, 'reload schema';
commit;
