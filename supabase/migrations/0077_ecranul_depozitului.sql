-- 0077: ecranul depozitului: recepții și documente primare, stoc și necesare, lista unică de cumpărături a șoferilor, predări cu bon.
-- Vine după 0057-0070, 0075 (șoferii) și, dacă există, după 0076 (fabrica). Merge și fără 0071-0074 și 0078-0082.
-- Un articol are o singură linie deschisă, ori la furnizor, ori la șofer (aprov_zero_dublari). Ce nu se știe (unitate, produs, stoc) se întreabă, nu devine zero.
-- [azi: manual] omul scrie numărul din SoftPro și numerele de bon; [țintă: automatizat] importul completează aceleași coloane.
-- Nicio funcție nu întoarce vânzări, marjă, P&L, salarii sau tarife. Tabelele sunt închise; se intră numai prin funcții care verifică rolul și locația.
-- Se aplică înainte de publicarea paginii. Fără ea, pagina rămâne cum era.
begin;

-- 1. NOMENCLATOR: un articol, un nume, o unitate de bază ---------------------------------------------------------------
create or replace function horeca.nume_curat(t text) returns text language sql immutable set search_path to '' as $f$
  select translate(lower(regexp_replace(trim(t), '\s+', ' ', 'g')), 'ăâîșşțţ', 'aaisstt') $f$;
create unique index if not exists articole_nume_unic on horeca.articole (organization_id, horeca.nume_curat(denumire)) where activ and tip <> 'vandabil';
create sequence if not exists horeca.articole_dep_nr;

create table horeca.articole_unitati (
  organization_id uuid not null, articol_id text not null, unitate text not null check (length(trim(unitate)) > 0),
  factor numeric not null check (factor > 0),                                  -- 1 sac = 25 (kg)
  scris_de uuid default auth.uid(), scris_la timestamptz not null default now(),
  primary key (organization_id, articol_id, unitate),
  foreign key (organization_id, articol_id) references horeca.articole (organization_id, id) on delete cascade);

-- cantitatea în unitatea de bază; null = conversie necunoscută (nu se ghicește)
create or replace function horeca.in_baza(p_org uuid, p_articol text, p_cant numeric, p_um text) returns numeric language sql stable security definer set search_path to '' as $f$
  select case when a.um_baza = p_um then p_cant when a.um_baza = 'kg' and p_um = 'g' or a.um_baza = 'l' and p_um = 'ml' then p_cant / 1000
    else p_cant * (select u.factor from horeca.articole_unitati u where u.organization_id = p_org and u.articol_id = p_articol and u.unitate = p_um) end
  from horeca.articole a where a.organization_id = p_org and a.id = p_articol $f$;

alter table public.stoc_produse add column if not exists organization_id uuid, add column if not exists articol_id text;
alter table public.stoc_produse add constraint stoc_produse_articol_fk foreign key (organization_id, articol_id) references horeca.articole (organization_id, id);
create unique index stoc_produse_articol_unic on public.stoc_produse (space_id, articol_id) where activ and articol_id is not null;

-- 2. DOCUMENTELE PRIMARE: registrul din ecranul conducerii, lărgit ------------------------------------------------------
create table if not exists horeca.facturi_furnizori (                          -- aceeași formă ca în propunerea pentru conducere; 0071 nu îl creează
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references horeca.organizations (id), sursa text not null, furnizor text not null, furnizor_cui text not null, numar text not null,
  data_factura date not null, scadenta date, total_cu_tva numeric(14,2) not null check (total_cu_tva <> 0), locatie_id text, critica boolean not null default false,
  status_sursa text not null default 'de_stabilit' check (status_sursa in ('ok', 'de_stabilit', 'neconcordanta')), introdusa_de uuid default auth.uid(), introdusa_la timestamptz not null default now(), validata_de uuid, validata_la timestamptz,
  check (validata_de is distinct from introdusa_de or validata_de is null), unique (organization_id, furnizor_cui, numar, data_factura), foreign key (organization_id, locatie_id) references horeca.locatii (organization_id, id));
alter table horeca.facturi_furnizori enable row level security; revoke all on horeca.facturi_furnizori from public, anon, authenticated;
alter table horeca.facturi_furnizori
  add column fel text not null default 'factura' check (fel in ('factura', 'aviz', 'bon_fiscal')),
  add column poza text not null default '', add column rec_factura_id bigint,             -- poza: calea din bucketul „documente”; rec_factura_id: ținta, factura din SPV
  add column factura_id uuid references horeca.facturi_furnizori (id),          -- pe aviz: factura care îl acoperă
  add column marfa_ok boolean, add column diferente text, add column verificare_nota text not null default '',
  add column softpro_nr text check (softpro_nr is null or length(trim(softpro_nr)) > 0), add column softpro_de uuid, add column softpro_la timestamptz,
  alter column total_cu_tva drop not null, alter column furnizor_cui drop not null,
  drop constraint if exists facturi_furnizori_sursa_check, add constraint facturi_furnizori_sursa_check check (sursa in ('spv', 'adm', 'depozit', 'magazin', 'sofer')),
  drop constraint if exists facturi_furnizori_check, add constraint facturi_furnizori_ok check (status_sursa <> 'ok' or (validata_de is not null and validata_la is not null and (fel <> 'factura' or scadenta is not null))),
  add constraint facturi_furnizori_complet check (fel = 'aviz' or total_cu_tva is not null),
  add constraint facturi_furnizori_cui check (fel = 'bon_fiscal' or furnizor_cui is not null),
  add constraint facturi_furnizori_aviz check (factura_id is null or fel = 'aviz');
create unique index facturi_furnizori_bon_unic on horeca.facturi_furnizori (organization_id, horeca.nume_curat(furnizor), numar, data_factura) where furnizor_cui is null;
-- scadențarul conducerii, dacă există, numără numai facturile
do $p$ declare d text; n text; begin
  if to_regprocedure('horeca.gm_scadentar(timestamptz)') is null then return; end if; d := pg_get_functiondef('horeca.gm_scadentar(timestamptz)'::regprocedure);
  n := replace(d, 'on x.organization_id = p.org)', 'on x.organization_id = p.org and x.fel = ''factura'')');
  if n = d then raise exception 'gm_scadentar s-a schimbat: verifică filtrul pe facturi'; end if; execute n; end $p$;

-- 3. CELE DOUĂ FLUXURI ---------------------------------------------------------------------------------------------------
create table public.aprov_comenzi (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations (id),
  cale text not null check (cale in ('furnizor', 'sofer')), furnizor text, furnizor_cui text, sofer uuid references public.profiles (user_id),
  zi date not null,                                                            -- ziua livrării sau ziua cumpărăturilor
  stare text not null default 'deschisa' check (stare in ('deschisa', 'incheiata')),
  facuta_de uuid not null, facuta_la timestamptz not null default now(), incheiata_de uuid, incheiata_la timestamptz,
  unique (id, cale, organization_id), check ((cale = 'furnizor') = (furnizor is not null)), check ((cale = 'sofer') = (sofer is not null)));
create unique index aprov_comenzi_sofer_zi on public.aprov_comenzi (organization_id, sofer, zi) where cale = 'sofer' and stare = 'deschisa';

create table public.aprov_linii (
  id bigint generated always as identity primary key, organization_id uuid not null, cale text not null check (cale in ('furnizor', 'sofer')),
  comanda_id bigint, articol_id text not null, cantitate_baza numeric not null check (cantitate_baza > 0),
  stare text not null default 'cerut' check (stare in ('cerut', 'alocat', 'comandat', 'cumparat', 'primit', 'anulat')),
  de_unde text,                                                               -- numai pentru șofer: magazinul sau furnizorul unde merge
  exceptie_motiv text check (length(trim(exceptie_motiv)) > 4), sosit_baza numeric check (sosit_baza > 0), sosit_la timestamptz,
  document_id uuid references horeca.facturi_furnizori (id), bon_poza text not null default '', motiv_anulare text, facuta_de uuid not null, facuta_la timestamptz not null default now(),
  foreign key (comanda_id, cale, organization_id) references public.aprov_comenzi (id, cale, organization_id),
  foreign key (organization_id, articol_id) references horeca.articole (organization_id, id),
  check (stare in ('cerut', 'anulat') or comanda_id is not null),
  check (stare not in ('alocat', 'cumparat') or cale = 'sofer'), check (stare not in ('comandat', 'primit') or cale = 'furnizor'),
  check ((stare in ('cumparat', 'primit')) = (sosit_baza is not null)), check (stare <> 'primit' or document_id is not null), check (stare not in ('cumparat', 'primit') or sosit_la is not null));
-- ZERO DUBLĂRI: un articol are o singură linie deschisă, oricare ar fi calea. A doua cere motiv scris.
create unique index aprov_zero_dublari on public.aprov_linii (organization_id, articol_id) where stare in ('cerut', 'alocat', 'comandat') and exceptie_motiv is null;

create table public.necesar_trimiteri (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations (id), space_id text not null references public.spaces (id),
  sectie text references public.cmd_sectii (cod), fel text not null check (fel in ('lunar', 'punctual')), luna date check (extract(day from luna) = 1),
  trimis_de uuid not null, trimis_la timestamptz not null default now(), check ((fel = 'lunar') = (luna is not null)));
create unique index necesar_lunar_unic on public.necesar_trimiteri (organization_id, space_id, coalesce(sectie, ''), luna) where fel = 'lunar';

create table public.necesar_linii (
  id bigint generated always as identity primary key, trimitere_id bigint not null references public.necesar_trimiteri (id), organization_id uuid not null,
  space_id text not null references public.spaces (id), sectie text, fel text not null, articol_id text, nume text not null check (length(trim(nume)) > 1),
  cantitate numeric not null check (cantitate > 0), unitate text not null, cantitate_baza numeric check (cantitate_baza > 0),
  pana_la date, urgent boolean not null default false, motiv text,
  linie_id bigint references public.aprov_linii (id),                          -- o singură cheie: un necesar stă într-un singur flux
  rest_din bigint references public.necesar_linii (id), predat boolean not null default false, anulat boolean not null default false,
  foreign key (organization_id, articol_id) references horeca.articole (organization_id, id), check (fel <> 'punctual' or pana_la is not null));
create unique index necesar_deschis_unic on public.necesar_linii (organization_id, space_id, coalesce(sectie, ''), fel, coalesce(articol_id, horeca.nume_curat(nume))) where linie_id is null and not predat and not anulat;

-- 4. PREDĂRILE INTERNE: bonul comun cu fabrica, plus rândurile lui ----------------------------------------------------
alter table public.fabrica_predari add column if not exists sectie text, add column if not exists catre_space_id text references public.spaces (id),
  add column if not exists catre_sectie text, add column if not exists primit_de uuid references public.profiles (user_id), add column if not exists primit_la timestamptz;
-- ecranul fabricii arată numai predările fabricii, nu și pe cele ale depozitului din aceeași clădire
do $p$ declare d text; n text; begin select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace k on k.oid = p.pronamespace where k.nspname = 'public' and p.proname = 'fabrica_ecran';
  if d is null or position('is distinct from ''depozit''' in d) > 0 then return; end if;          -- fabrica nu e încă aici sau are deja filtrul (0076)
  n := replace(d, 'where p.space_id = s.space_id and p.zi = z', 'where p.space_id = s.space_id and p.sectie is distinct from ''depozit'' and p.zi = z');
  if n = d then raise exception 'fabrica_ecran s-a schimbat: verifică filtrul pe depozit'; end if; execute n; end $p$;
create table public.predare_linii (
  id bigint generated always as identity primary key, predare_id bigint not null references public.fabrica_predari (id), organization_id uuid not null, articol_id text not null,
  cantitate_baza numeric not null check (cantitate_baza > 0), necesar_id bigint unique references public.necesar_linii (id),
  foreign key (organization_id, articol_id) references horeca.articole (organization_id, id));
create index on public.predare_linii (predare_id);
-- Depozit către o secție din aceeași clădire: bon da, șofer nu. Restul regulilor din 0075 rămân.
do $p$ declare d text; n text; v text := 'if new.catre_space_id = new.space_id then raise exception'; begin
  d := pg_get_functiondef('public.log_bon_pune()'::regprocedure); if position(v in d) = 0 then raise exception 'log_bon_pune s-a schimbat: verifică de mână predarea în aceeași clădire'; end if;
  execute replace(d, v, 'if new.catre_space_id = new.space_id and new.sursa = ''depozit'' and to_jsonb(new)->>''catre_sectie'' is not null then return new; end if;' || chr(10) || '  ' || v);
  d := pg_get_functiondef('public.log_bon_anunta()'::regprocedure); v := 'if new.sursa <> ''sofer'' then'; if position(v in d) = 0 then raise exception 'log_bon_anunta s-a schimbat: verifică de mână'; end if;
  execute replace(d, v, 'if new.sursa <> ''sofer'' and new.livrare_id is not null then');
  -- șoferul și magazinul văd și produsele de pe bonul depozitului
  d := pg_get_functiondef('public.liv_continut(public.livrari)'::regprocedure); if position('predare_linii' in d) = 0 then
    execute format('create function horeca.liv_continut_comenzi(l public.livrari) returns jsonb language sql stable security definer set search_path to ''public'' as $x$ %s $x$', (select prosrc from pg_proc where oid = 'public.liv_continut(public.livrari)'::regprocedure));
    execute $x$create or replace function public.liv_continut(l public.livrari) returns jsonb language sql stable security definer set search_path to '' as $y$
      select horeca.liv_continut_comenzi(l) || coalesce((select jsonb_agg(jsonb_build_object('produs', a.denumire, 'cantitate', trim_scale(q.c), 'unitate', a.um_baza, 'detalii', '', 'confirmat', true, 'pentru', '') order by a.denumire)
        from (select p.organization_id, p.articol_id, sum(p.cantitate_baza) c from public.predare_linii p join public.fabrica_predari f on f.id = p.predare_id where f.livrare_id = l.id group by 1, 2) q
        join horeca.articole a on a.organization_id = q.organization_id and a.id = q.articol_id), '[]') $y$$x$; end if; end $p$;
alter table public.log_diferente drop constraint log_diferente_unitate_check, add constraint log_diferente_unitate_check check (unitate in ('buc', 'kg', 'l'));
alter table public.rebut_linii drop constraint rebut_linii_unitate_check, add constraint rebut_linii_unitate_check check (unitate in ('buc', 'kg', 'l'));

do $p$ declare t text; begin foreach t in array array['public.aprov_comenzi', 'public.aprov_linii', 'public.necesar_trimiteri', 'public.necesar_linii', 'public.predare_linii', 'horeca.articole_unitati'] loop
  execute format('alter table %s enable row level security', t); execute format('revoke all on %s from public, anon, authenticated', t); end loop; end $p$;

-- 5. CINE ARE VOIE --------------------------------------------------------------------------------------------------------
create or replace function horeca.dep_loc() returns text language sql stable security definer set search_path to '' as $f$ select space_id from public.cmd_sectii where cod = 'depozit' $f$;
-- rolul, nu persoana: înlocuitorul primește rolul GD ca rol suplimentar
create or replace function horeca.dep_org() returns uuid language plpgsql stable security definer set search_path to '' as $f$ begin
  if not public.is_member() or not 'GD' in (select public.my_roles()) then raise exception 'Ecranul depozitului este al gestionarului de depozit.' using errcode = '42501'; end if;
  return public.cmag_org(); end $f$;
create or replace function horeca.necesar_voie(p_space text, p_sectie text) returns uuid language plpgsql stable security definer set search_path to '' as $f$ begin
  if not public.is_member() or not coalesce(public.can_see_space(p_space), false) or not coalesce(
       p_sectie is null and 'RL' in (select public.my_roles()) and exists (select 1 from public.spaces where id = p_space and type = 'magazin')
    or p_sectie = 'depozit' and p_space = horeca.dep_loc() and 'GD' in (select public.my_roles())
    or p_sectie <> 'depozit' and 'SP' in (select public.my_roles()) and p_sectie = any (public.cmd_sectiile_mele()), false)
  then raise exception 'Necesarul îl trimite responsabilul locației sau șeful secției.' using errcode = '42501'; end if;
  return public.cmag_org(); end $f$;

-- Un singur mesaj de om, și la acțiunile cu mai multe rânduri. Cine a apăsat nu se anunță pe sine.
create or replace function horeca.dep_anunta(p_cui uuid[], p_titlu text, p_text text, p_url text, p_space text default null) returns void language sql security definer set search_path to '' as $f$
  insert into public.notifications (user_id, kind, title, body, url, space_id) select distinct u, 'livrare', left(p_titlu, 200), left(p_text, 400), p_url, p_space from unnest(p_cui) u join public.profiles p on p.user_id = u and p.active where u is distinct from auth.uid() $f$;
create or replace function horeca.dep_unde(p_space text, p_sectie text) returns text language sql stable security definer set search_path to '' as $f$ select coalesce((select nume from public.cmd_sectii where cod = p_sectie), (select name from public.spaces where id = p_space)) $f$;
create or replace function horeca.dep_cat(n numeric, um text) returns text language sql immutable set search_path to '' as $f$ select replace(trim_scale(n)::text, '.', ',') || ' ' || um $f$;

-- 6. STOCUL DEPOZITULUI = ultima numărătoare + ce a sosit după ea − ce a plecat după ea ---------------------------------
create or replace function horeca.dep_stoc(p_org uuid, p_acum timestamptz default now())
returns table (articol_id text, denumire text, tip text, um text, minim numeric, numarat_la timestamptz, cantitate numeric, stare text) language sql stable security definer set search_path to '' as $f$
  select a.id, a.denumire, a.tip, a.um_baza, m.minim, n.la, q.c,
    case when q.c is null or n.la < p_acum - interval '7 days' then 'gri' when q.c <= 0 then 'rosu' when m.minim is null then 'gri' when q.c < m.minim then 'galben' else 'verde' end
  from public.stoc_produse s join horeca.articole a on a.organization_id = s.organization_id and a.id = s.articol_id
  cross join lateral (select horeca.in_baza(p_org, a.id, s.minim, s.unitate) minim) m
  left join lateral (select z.scris_la la, horeca.in_baza(p_org, a.id, z.cantitate, s.unitate) c from public.stoc_zi z where z.produs_id = s.id and z.scris_la <= p_acum order by z.scris_la desc limit 1) n on true
  cross join lateral (select n.c + coalesce((select sum(l.sosit_baza) from public.aprov_linii l where l.organization_id = p_org and l.articol_id = a.id and l.sosit_la > n.la and l.sosit_la <= p_acum), 0)
    - coalesce((select sum(p.cantitate_baza) from public.predare_linii p join public.fabrica_predari f on f.id = p.predare_id where p.organization_id = p_org and p.articol_id = a.id and f.predat_la > n.la and f.predat_la <= p_acum), 0) c) q
  where s.organization_id = p_org and s.space_id = horeca.dep_loc() and s.activ $f$;
-- alerta roșie a conducerii vede și depozitul (doar numărători mai noi de 7 zile)
do $p$ declare d text := pg_get_functiondef('horeca.stoc_critic(uuid)'::regprocedure); n text; begin
  n := replace(d, 'union all select sum(t.cantitate), t.data, 2', 'union all select d.cantitate, d.numarat_la::date, 0 from horeca.dep_stoc(p_org) d join horeca.locatii k on k.organization_id = p_org and k.id = i.locatie_id and k.portal_space_id = horeca.dep_loc() where d.articol_id = i.cod and d.um = i.um and d.cantitate is not null and d.numarat_la > now() - interval ''7 days''
      union all select sum(t.cantitate), t.data, 2');
  if n = d then raise exception 'stoc_critic s-a schimbat: verifică legătura cu depozitul'; end if; execute n; end $p$;

-- 7. NECESARELE (RL și SP) -------------------------------------------------------------------------------------------------
create or replace function public.necesar_trimite(p_space text, p_sectie text, p_fel text, p_linii jsonb) returns bigint language plpgsql security definer set search_path to '' as $f$
declare o uuid := horeca.necesar_voie(p_space, p_sectie); t bigint; r jsonb; a text; c numeric; u text; nm text; azi date := (now() at time zone 'Europe/Bucharest')::date; begin
  if jsonb_typeof(p_linii) is distinct from 'array' or jsonb_array_length(p_linii) = 0 then raise exception 'Scrie cel puțin un produs.'; end if;
  insert into public.necesar_trimiteri (organization_id, space_id, sectie, fel, luna, trimis_de) values (o, p_space, p_sectie, p_fel, case when p_fel = 'lunar' then date_trunc('month', azi)::date end, auth.uid())
    on conflict (organization_id, space_id, coalesce(sectie, ''), luna) where fel = 'lunar' do update set trimis_de = excluded.trimis_de, trimis_la = now() returning id into t;
  for r in select * from jsonb_array_elements(p_linii) loop
    c := (r->>'cantitate')::numeric; u := trim(r->>'unitate'); nm := trim(r->>'nume');
    if c is null or c <= 0 or coalesce(u, '') = '' then raise exception 'Scrie cât îți trebuie și în ce unitate.'; end if;
    if p_fel = 'punctual' and coalesce((r->>'pana_la')::date, azi - 1) < azi then raise exception 'Scrie până când îți trebuie.'; end if;
    select x.id, x.denumire into a, nm from (select coalesce(r->>'articol', '') k) q left join horeca.articole x on x.organization_id = o and x.activ and x.tip <> 'vandabil' and (x.id = q.k or horeca.nume_curat(x.denumire) = horeca.nume_curat(nm)) limit 1;
    -- retrimiterea aceluiași produs, cât timp nu e preluat, corectează cantitatea; nu o adună
    insert into public.necesar_linii (trimitere_id, organization_id, space_id, sectie, fel, articol_id, nume, cantitate, unitate, cantitate_baza, pana_la, urgent, motiv)
      values (t, o, p_space, p_sectie, p_fel, a, coalesce(nm, trim(r->>'nume')), c, u, horeca.in_baza(o, a, c, u), (r->>'pana_la')::date, coalesce((r->>'urgent')::boolean, false), r->>'motiv')
      on conflict (organization_id, space_id, coalesce(sectie, ''), fel, coalesce(articol_id, horeca.nume_curat(nume))) where linie_id is null and not predat and not anulat
      do update set trimitere_id = excluded.trimitere_id, cantitate = excluded.cantitate, unitate = excluded.unitate, cantitate_baza = excluded.cantitate_baza, pana_la = excluded.pana_la, urgent = excluded.urgent, motiv = excluded.motiv;
  end loop;
  perform horeca.dep_anunta(horeca.log_oameni('GD'), case when exists (select 1 from jsonb_array_elements(p_linii) x where (x->>'urgent')::boolean) then 'Necesar urgent · ' else 'Necesar nou · ' end || horeca.dep_unde(p_space, p_sectie),
    (select string_agg(trim(x->>'nume') || ' ' || replace(x->>'cantitate', '.', ',') || ' ' || (x->>'unitate'), ', ') from jsonb_array_elements(p_linii) x), '#/depozit', p_space);
  perform public.act(auth.uid(), p_space, 'necesar', 'a cerut la depozit: ' || jsonb_array_length(p_linii) || case when jsonb_array_length(p_linii) = 1 then ' produs' else ' produse' end || case p_fel when 'lunar' then ' (necesarul lunar)' else '' end, '#/depozit');
  return t; end $f$;

create or replace function public.necesar_anuleaza(p_id bigint) returns void language plpgsql security definer set search_path to '' as $f$ declare n public.necesar_linii; begin
  select * into n from public.necesar_linii where id = p_id for update; if n.id is null then raise exception 'Cererea nu mai este în listă.'; end if; perform horeca.necesar_voie(n.space_id, n.sectie);
  if n.linie_id is not null or n.predat then raise exception 'Depozitul l-a preluat deja. Scrie un mesaj gestiunii.'; end if;
  if n.anulat then return; end if;
  update public.necesar_linii set anulat = true where id = p_id;
  perform horeca.dep_anunta(horeca.log_oameni('GD'), 'Nu mai trebuie · ' || horeca.dep_unde(n.space_id, n.sectie), n.nume, '#/depozit', n.space_id); perform public.act(auth.uid(), n.space_id, 'necesar', 'nu mai are nevoie de ' || n.nume, '#/depozit'); end $f$;
-- de unde poate cere omul: magazinele lui (RL) și secțiile lui (SP); gol = fără pagina de necesare
create or replace function public.necesar_locurile_mele() returns jsonb language sql stable security definer set search_path to '' as $f$
  select coalesce(jsonb_agg(jsonb_build_object('space', x.s, 'sectie', x.c, 'nume', horeca.dep_unde(x.s, x.c)) order by x.o), '[]') from (
    select id s, null::text c, position o from public.spaces where type = 'magazin' and 'RL' in (select public.my_roles()) and public.can_see_space(id)
    union all select space_id, cod, 100 + position from public.cmd_sectii where space_id is not null and cod <> 'depozit' and 'SP' in (select public.my_roles()) and cod = any (public.cmd_sectiile_mele()) and public.can_see_space(space_id)) x
  where public.is_member() $f$;
-- lista de produse pentru formular: nume și unitate, atât
create or replace function public.necesar_produse(p_space text, p_sectie text default null) returns jsonb language plpgsql stable security definer set search_path to '' as $f$ declare o uuid := horeca.necesar_voie(p_space, p_sectie); begin
  return (select coalesce(jsonb_agg(jsonb_build_object('nume', denumire, 'unitate', um_baza) order by denumire), '[]') from horeca.articole where organization_id = o and activ and tip <> 'vandabil'); end $f$;

create or replace function public.necesar_ale_mele(p_space text, p_sectie text default null) returns jsonb language plpgsql stable security definer set search_path to '' as $f$ declare o uuid := horeca.necesar_voie(p_space, p_sectie); begin
  return (select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'nume', n.nume, 'cantitate', n.cantitate, 'unitate', n.unitate, 'fel', n.fel, 'urgent', n.urgent, 'pana_la', n.pana_la,
    'stadiu', case when n.predat then 'plecat' when l.id is null then 'trimis' when l.stare = 'cerut' then 'preluat' when l.stare = 'alocat' then 'la șofer' when l.stare = 'comandat' then 'la furnizor' else 'în depozit' end,
    'zi', c.zi, 'bon', f.bon_numar) order by n.predat, n.urgent desc, n.pana_la, n.id), '[]')
  from public.necesar_linii n left join public.aprov_linii l on l.id = n.linie_id left join public.aprov_comenzi c on c.id = l.comanda_id
  left join public.predare_linii p on p.necesar_id = n.id left join public.fabrica_predari f on f.id = p.predare_id
  where n.organization_id = o and n.space_id = p_space and n.sectie is not distinct from p_sectie and not n.anulat and (not n.predat or f.predat_la > now() - interval '7 days')); end $f$;

-- 8. DEPOZITUL -----------------------------------------------------------------------------------------------------------------
create or replace function public.dep_articol(p_denumire text, p_tip text, p_um text, p_minim numeric default null, p_id text default null) returns text language plpgsql security definer set search_path to '' as $f$
declare o uuid := horeca.dep_org(); a text := p_id; begin
  if p_tip not in ('materie_prima', 'ambalaj', 'consumabil') then raise exception 'Alege: materie primă, ambalaj sau consumabil.'; end if;
  if a is null then a := 'dep-' || nextval('horeca.articole_dep_nr');
    begin insert into horeca.articole (organization_id, id, denumire, tip, um_baza) values (o, a, trim(p_denumire), p_tip, p_um);
    exception when unique_violation then raise exception '% există deja în listă.', trim(p_denumire); end;
  elsif not exists (select 1 from horeca.articole where organization_id = o and id = a and um_baza = p_um and tip <> 'vandabil') then raise exception 'Unitatea de bază a unui produs nu se schimbă.'; end if;
  -- fabrica are propria listă de stoc în aceeași clădire: la nume identic, rândul depozitului se deosebește
  insert into public.stoc_produse (space_id, nume, grupa, unitate, minim, organization_id, articol_id) values (horeca.dep_loc(), trim(p_denumire) || case when exists (select 1 from public.stoc_produse where space_id = horeca.dep_loc() and nume = trim(p_denumire) and articol_id is distinct from a) then ' (depozit)' else '' end, 'Depozit', p_um, p_minim, o, a)
    on conflict (space_id, articol_id) where activ and articol_id is not null do update set minim = excluded.minim;
  return a; end $f$;

-- numărarea: [{"articol": "dep-1", "cantitate": 12}], în unitatea de bază; stocul pornește de la ultima numărătoare
create or replace function public.dep_numara(p_linii jsonb) returns int language plpgsql security definer set search_path to '' as $f$ declare o uuid := horeca.dep_org(); r jsonb; pid bigint; c numeric; k int := 0; begin
  for r in select * from jsonb_array_elements(coalesce(p_linii, '[]')) loop c := (r->>'cantitate')::numeric; if c is null then continue; end if;
    if c < 0 then raise exception 'Stocul nu poate fi negativ.'; end if;
    select s.id into pid from public.stoc_produse s join horeca.articole a on a.organization_id = o and a.id = s.articol_id and a.um_baza = s.unitate where s.organization_id = o and s.space_id = horeca.dep_loc() and s.articol_id = r->>'articol' and s.activ; if pid is null then raise exception 'Un produs nu este pe lista depozitului.'; end if;
    insert into public.stoc_zi (produs_id, zi, cantitate, scris_de) values (pid, (now() at time zone 'Europe/Bucharest')::date, c, auth.uid())
      on conflict (produs_id, zi) do update set cantitate = excluded.cantitate, scris_de = auth.uid(), scris_la = now(); k := k + 1; end loop;
  if k = 0 then raise exception 'Scrie cel puțin o cantitate.'; end if; return k; end $f$;

-- „Ce este produsul acesta?” și „Cât are un sac?”: se răspunde o singură dată
create or replace function public.dep_lamureste(p_necesar bigint, p_articol text, p_factor numeric default null, p_nou jsonb default null) returns void language plpgsql security definer set search_path to '' as $f$
declare o uuid := horeca.dep_org(); n public.necesar_linii; v public.necesar_linii; b numeric; begin
  select * into n from public.necesar_linii where id = p_necesar and organization_id = o and linie_id is null and not predat and not anulat for update;
  if n.id is null then raise exception 'Necesarul nu mai este deschis.'; end if;
  if p_articol is null and p_nou is not null then p_articol := public.dep_articol(p_nou->>'nume', p_nou->>'tip', p_nou->>'um', (p_nou->>'minim')::numeric); end if;
  if not exists (select 1 from horeca.articole where organization_id = o and id = p_articol and tip <> 'vandabil') then raise exception 'Alege un produs din listă.'; end if;
  if p_factor is not null then
    if horeca.in_baza(o, p_articol, 1, n.unitate) is not null then raise exception 'Conversia este deja știută.'; end if;
    insert into horeca.articole_unitati (organization_id, articol_id, unitate, factor) values (o, p_articol, n.unitate, p_factor); end if;
  b := horeca.in_baza(o, p_articol, n.cantitate, n.unitate); if b is null then raise exception 'Scrie cât are 1 %.', n.unitate; end if;
  select * into v from public.necesar_linii where organization_id = o and space_id = n.space_id and sectie is not distinct from n.sectie and fel = n.fel and articol_id = p_articol and id <> n.id and linie_id is null and not predat and not anulat for update;
  if v.id is not null and v.cantitate_baza is not null then  -- același loc l-a cerut deja sub alt nume: se adună, nu se dublează
    update public.necesar_linii set anulat = true, motiv = 'adunat la ' || v.nume where id = n.id;
    update public.necesar_linii set cantitate = v.cantitate_baza + b, unitate = (select um_baza from horeca.articole where organization_id = o and id = p_articol), cantitate_baza = v.cantitate_baza + b, urgent = v.urgent or n.urgent, pana_la = least(v.pana_la, n.pana_la) where id = v.id;
  else update public.necesar_linii set articol_id = p_articol, cantitate_baza = b where id = n.id; end if;
  update public.necesar_linii set cantitate_baza = horeca.in_baza(o, p_articol, cantitate, unitate) where organization_id = o and articol_id = p_articol and cantitate_baza is null; end $f$;

-- necesarele aceluiași produs, din toate locurile, devin o singură linie pe un singur flux
create or replace function public.dep_aduna(p_articol text, p_cale text, p_necesare bigint[] default null, p_exceptie text default null) returns bigint language plpgsql security definer set search_path to '' as $f$
declare o uuid := horeca.dep_org(); l public.aprov_linii; ids bigint[]; s numeric; x bigint; nm text; begin
  if p_exceptie is not null and length(trim(p_exceptie)) < 5 then raise exception 'Scrie pe scurt de ce mai cumperi o dată.'; end if;
  perform pg_advisory_xact_lock(hashtextextended('aprov:' || o || p_articol, 0));
  select array_agg(id), sum(cantitate_baza), min(nume) into ids, s, nm from (select * from public.necesar_linii where organization_id = o and articol_id = p_articol and linie_id is null and not predat and not anulat and (p_necesare is null or id = any (p_necesare)) for update) n;
  if ids is null then raise exception 'Nu e niciun necesar deschis pentru produsul acesta.'; end if;
  if exists (select 1 from public.necesar_linii where id = any (ids) and cantitate_baza is null) then raise exception 'Lămurește întâi unitatea pentru %.', nm; end if;
  if p_exceptie is null then
    select * into l from public.aprov_linii where organization_id = o and articol_id = p_articol and stare in ('cerut', 'alocat', 'comandat') order by exceptie_motiv is not null limit 1;
    if l.id is not null and (l.cale <> p_cale or l.stare = 'comandat') then raise exception '% este deja %. Așteaptă sau scrie de ce mai cumperi.', nm,
      case when l.stare = 'comandat' then 'comandat la furnizor, vine pe ' || (select to_char(zi, 'DD.MM') from public.aprov_comenzi where id = l.comanda_id) when l.cale = 'sofer' then 'pe lista șoferilor' else 'pe comanda către furnizor' end using errcode = '23505'; end if;
  end if;
  if l.id is not null then update public.aprov_linii set cantitate_baza = cantitate_baza + s where id = l.id returning id into x;
  else insert into public.aprov_linii (organization_id, cale, articol_id, cantitate_baza, exceptie_motiv, facuta_de) values (o, p_cale, p_articol, s, p_exceptie, auth.uid()) returning id into x; end if;
  update public.necesar_linii set linie_id = x where id = any (ids); return x; end $f$;

-- sub minim: cererea depozitului și drumul ei, dintr-o singură apăsare
create or replace function public.dep_completeaza(p_articol text, p_cantitate numeric, p_cale text, p_pana_la date) returns bigint language plpgsql security definer set search_path to '' as $f$ declare o uuid := horeca.dep_org(); a horeca.articole; begin
  select * into a from horeca.articole where organization_id = o and id = p_articol; if a.id is null then raise exception 'Alege un produs din listă.'; end if;
  perform public.necesar_trimite(horeca.dep_loc(), 'depozit', 'punctual', jsonb_build_array(jsonb_build_object('articol', a.id, 'nume', a.denumire, 'cantitate', p_cantitate, 'unitate', a.um_baza, 'pana_la', p_pana_la)));
  return public.dep_aduna(p_articol, p_cale); end $f$;

create or replace function public.dep_aloca_sofer(p_sofer uuid, p_zi date, p_linii bigint[], p_de_unde text default null) returns bigint language plpgsql security definer set search_path to '' as $f$
declare o uuid := horeca.dep_org(); c bigint; n int; begin
  if not exists (select 1 from public.profiles where user_id = p_sofer and active) or not 'LOG' in (select public.rolurile_omului(p_sofer)) then raise exception 'Alege un șofer.'; end if;
  if p_zi < (now() at time zone 'Europe/Bucharest')::date then raise exception 'Ziua a trecut.'; end if;
  insert into public.aprov_comenzi (organization_id, cale, sofer, zi, facuta_de) values (o, 'sofer', p_sofer, p_zi, auth.uid()) on conflict (organization_id, sofer, zi) where cale = 'sofer' and stare = 'deschisa' do update set zi = excluded.zi returning id into c;
  update public.aprov_linii set comanda_id = c, stare = 'alocat', de_unde = coalesce(nullif(trim(p_de_unde), ''), de_unde) where id = any (p_linii) and organization_id = o and cale = 'sofer' and stare in ('cerut', 'alocat'); get diagnostics n = row_count;
  if n <> cardinality(p_linii) or n = 0 then raise exception 'O linie nu mai poate fi alocată. Reîncarcă lista.'; end if;
  perform horeca.dep_anunta(array[p_sofer], 'De cumpărat ' || case when p_zi = (now() at time zone 'Europe/Bucharest')::date then 'azi' else 'pe ' || to_char(p_zi, 'DD.MM') end, (select string_agg(a.denumire || ' ' || horeca.dep_cat(l.cantitate_baza, a.um_baza), ', ' order by a.denumire) from public.aprov_linii l join horeca.articole a on a.organization_id = o and a.id = l.articol_id where l.id = any (p_linii)) || coalesce(' · ' || nullif(trim(p_de_unde), ''), ''), '#/acum');
  perform public.act(auth.uid(), horeca.dep_loc(), 'necesar', 'a dat ' || n || case when n = 1 then ' produs' else ' produse' end || ' de cumpărat lui ' || public.nume_om(p_sofer), '#/depozit'); return c; end $f$;

-- p_linii: [{"linie": 1, "cantitate": 50}]; cantitatea comandată poate fi mai mare (ambalaj întreg), nu mai mică decât necesarul
create or replace function public.dep_comanda(p_furnizor text, p_cui text, p_zi date, p_linii jsonb) returns bigint language plpgsql security definer set search_path to '' as $f$
declare o uuid := horeca.dep_org(); c bigint; r jsonb; begin
  if p_zi < (now() at time zone 'Europe/Bucharest')::date then raise exception 'Ziua livrării a trecut.'; end if;
  if coalesce(jsonb_array_length(p_linii), 0) = 0 then raise exception 'Comanda este goală.'; end if;
  insert into public.aprov_comenzi (organization_id, cale, furnizor, furnizor_cui, zi, facuta_de) values (o, 'furnizor', trim(p_furnizor), p_cui, p_zi, auth.uid()) returning id into c;
  for r in select * from jsonb_array_elements(p_linii) loop
    update public.aprov_linii set comanda_id = c, stare = 'comandat', cantitate_baza = coalesce((r->>'cantitate')::numeric, cantitate_baza) where id = (r->>'linie')::bigint and organization_id = o and cale = 'furnizor' and stare = 'cerut' and coalesce((r->>'cantitate')::numeric, cantitate_baza) >= cantitate_baza;
    if not found then raise exception 'O linie nu poate fi comandată: e deja comandată sau cantitatea e sub necesar.'; end if;
  end loop; perform public.act(auth.uid(), horeca.dep_loc(), 'necesar', 'a comandat la ' || trim(p_furnizor) || ', livrare ' || to_char(p_zi, 'DD.MM'), '#/depozit'); return c; end $f$;

create or replace function public.dep_scoate(p_linie bigint, p_motiv text) returns void language plpgsql security definer set search_path to '' as $f$ declare o uuid := horeca.dep_org(); c bigint; s uuid; nm text; begin
  if length(trim(coalesce(p_motiv, ''))) < 5 then raise exception 'Scrie de ce, în câteva cuvinte.'; end if;
  update public.aprov_linii set stare = 'anulat', motiv_anulare = trim(p_motiv) where id = p_linie and organization_id = o and stare in ('cerut', 'alocat', 'comandat') returning comanda_id into c;
  if not found then raise exception 'Linia este deja închisă.'; end if;
  update public.necesar_linii set linie_id = null where linie_id = p_linie;
  update public.aprov_comenzi set stare = 'incheiata', incheiata_de = auth.uid(), incheiata_la = now() where id = c and not exists (select 1 from public.aprov_linii where comanda_id = c and stare in ('alocat', 'comandat'));
  select a.denumire, (select sofer from public.aprov_comenzi where id = c) into nm, s from public.aprov_linii l join horeca.articole a on a.organization_id = o and a.id = l.articol_id where l.id = p_linie;
  if s is not null then perform horeca.dep_anunta(array[s], 'Nu mai cumpăra · ' || nm, trim(p_motiv), '#/acum'); end if; perform public.act(auth.uid(), horeca.dep_loc(), 'necesar', 'a scos din listă ' || nm || ': ' || trim(p_motiv), '#/depozit'); end $f$;

-- închiderea unei linii, comună ambelor fluxuri: ce lipsește se întoarce singur în necesare, urgențele se acoperă primele
create or replace function horeca.aprov_inchide(p_linie bigint, p_cant numeric, p_document uuid, p_la timestamptz default now()) returns void language plpgsql security definer set search_path to '' as $f$
declare l public.aprov_linii; n public.necesar_linii; r numeric := p_cant; ia numeric; um text; begin
  select * into strict l from public.aprov_linii where id = p_linie and stare in ('alocat', 'comandat') for update;
  if p_cant is null or p_cant < 0 then raise exception 'Scrie cantitatea. Dacă nu a venit nimic, scrie 0.'; end if;
  select um_baza into um from horeca.articole where organization_id = l.organization_id and id = l.articol_id;
  if p_cant = 0 then update public.aprov_linii set stare = 'anulat', motiv_anulare = case l.cale when 'sofer' then 'negăsit în magazin' else 'nelivrat' end where id = l.id;
    update public.necesar_linii set linie_id = null where linie_id = l.id;
  else
    update public.aprov_linii set stare = case l.cale when 'sofer' then 'cumparat' else 'primit' end, sosit_baza = p_cant, sosit_la = greatest(least(coalesce(p_la, now()), now()), l.facuta_la), document_id = p_document where id = l.id;
    for n in select * from public.necesar_linii where linie_id = l.id order by urgent desc, pana_la nulls last, id for update loop
      ia := least(r, n.cantitate_baza); r := r - ia;
      if ia = 0 then update public.necesar_linii set linie_id = null where id = n.id;
      elsif ia < n.cantitate_baza then
        update public.necesar_linii set cantitate = ia, unitate = um, cantitate_baza = ia, predat = (n.sectie is not distinct from 'depozit') where id = n.id;
        insert into public.necesar_linii (trimitere_id, organization_id, space_id, sectie, fel, articol_id, nume, cantitate, unitate, cantitate_baza, pana_la, urgent, motiv, rest_din)
          values (n.trimitere_id, n.organization_id, n.space_id, n.sectie, n.fel, n.articol_id, n.nume, n.cantitate_baza - ia, um, n.cantitate_baza - ia, n.pana_la, n.urgent, n.motiv, n.id)
          on conflict (organization_id, space_id, coalesce(sectie, ''), fel, coalesce(articol_id, horeca.nume_curat(nume))) where linie_id is null and not predat and not anulat
          do update set cantitate = public.necesar_linii.cantitate_baza + excluded.cantitate_baza, unitate = excluded.unitate, cantitate_baza = public.necesar_linii.cantitate_baza + excluded.cantitate_baza;
      elsif n.sectie = 'depozit' then update public.necesar_linii set predat = true where id = n.id; end if;
    end loop;
  end if;
  update public.aprov_comenzi set stare = 'incheiata', incheiata_de = auth.uid(), incheiata_la = now() where id = l.comanda_id and not exists (select 1 from public.aprov_linii where comanda_id = l.comanda_id and stare in ('alocat', 'comandat')); end $f$;

-- DONE la recepție: fiecare linie numărată și un document. p_linii: [{"linie": 1, "primit": 25}]
create or replace function public.dep_primeste(p_comanda bigint, p_linii jsonb, p_document uuid default null) returns jsonb language plpgsql security definer set search_path to '' as $f$
declare o uuid := horeca.dep_org(); r record; dif text; tot numeric; cerute bigint[]; begin
  perform 1 from public.aprov_comenzi where id = p_comanda and organization_id = o and cale = 'furnizor' and stare = 'deschisa' for update; if not found then raise exception 'Livrarea este deja închisă.'; end if;
  if (select array_agg(id order by id) from public.aprov_linii where comanda_id = p_comanda and stare = 'comandat') is distinct from (select array_agg((x->>'linie')::bigint order by (x->>'linie')::bigint) from jsonb_array_elements(p_linii) x) then raise exception 'Numără fiecare produs. Dacă nu a venit, scrie 0.'; end if;
  select sum((x->>'primit')::numeric) into tot from jsonb_array_elements(p_linii) x;
  if tot > 0 and not exists (select 1 from horeca.facturi_furnizori where id = p_document and organization_id = o and fel in ('factura', 'aviz')) then raise exception 'Scrie întâi numărul avizului sau al facturii.'; end if;
  select string_agg(a.denumire || ': comandat ' || trim_scale(l.cantitate_baza) || ', primit ' || trim_scale((x->>'primit')::numeric) || ' ' || a.um_baza, '; ' order by l.id) into dif
    from jsonb_array_elements(p_linii) x join public.aprov_linii l on l.id = (x->>'linie')::bigint join horeca.articole a on a.organization_id = o and a.id = l.articol_id where (x->>'primit')::numeric <> l.cantitate_baza;
  select array_agg(n.id) into cerute from public.necesar_linii n join jsonb_array_elements(p_linii) x on n.linie_id = (x->>'linie')::bigint;
  for r in select (x->>'linie')::bigint linie, (x->>'primit')::numeric primit from jsonb_array_elements(p_linii) x loop perform horeca.aprov_inchide(r.linie, r.primit, p_document); end loop;
  update horeca.facturi_furnizori set marfa_ok = (dif is null), diferente = dif where id = p_document;
  for r in select t.trimis_de, string_agg(distinct n.nume, ', ') ce from public.necesar_linii n join public.necesar_trimiteri t on t.id = n.trimitere_id where n.linie_id is null and not n.predat and not n.anulat and (n.id = any (cerute) or n.rest_din = any (cerute)) group by 1 loop
    perform horeca.dep_anunta(array[r.trimis_de], 'Nu a ajuns tot ce ai cerut', r.ce || '. Rămâne pe lista depozitului.', '#/necesar'); end loop;
  perform public.act(auth.uid(), horeca.dep_loc(), 'necesar', 'a recepționat marfa de la ' || (select furnizor from public.aprov_comenzi where id = p_comanda) || coalesce(' · ' || dif, ''), '#/depozit');
  return jsonb_build_object('complet', dif is null, 'diferente', dif); end $f$;

-- DONE la predare: fără număr de bon nu pleacă nimic. p_linii: [{"necesar": 5, "cantitate": 10}] sau [{"articol": "dep-1", "cantitate": 10}]
create or replace function public.dep_preda(p_catre_space text, p_catre_sectie text, p_bon text, p_linii jsonb) returns bigint language plpgsql security definer set search_path to '' as $f$
declare o uuid := horeca.dep_org(); d bigint; b text := trim(coalesce(p_bon, '')); r jsonb; n public.necesar_linii; a text; c numeric; st record; begin
  if b !~ '^[0-9]{3,20}$' then raise exception 'Niciun produs nu pleacă fără bon de transfer. Scrie numărul bonului.'; end if;
  if coalesce(jsonb_array_length(p_linii), 0) = 0 then raise exception 'Bonul nu are niciun produs.'; end if;
  insert into public.fabrica_predari (organization_id, zi, space_id, sectie, destinatie, catre_space_id, catre_sectie, bon_numar, predat_de, apasat_de)
    select o, (now() at time zone 'Europe/Bucharest')::date, horeca.dep_loc(), 'depozit', s.name || coalesce(' · ' || (select nume from public.cmd_sectii where cod = p_catre_sectie), ''), s.id, p_catre_sectie, b, auth.uid(), auth.uid() from public.spaces s where s.id = p_catre_space
    on conflict (organization_id, bon_numar) do nothing returning id into d;
  if d is null then raise exception 'Bonul % a fost deja folosit sau locul nu există.', b; end if;
  for r in select * from jsonb_array_elements(p_linii) loop c := (r->>'cantitate')::numeric; n := null; a := r->>'articol'; if c is null or c <= 0 then raise exception 'Scrie cât pleacă.'; end if;
    if r ? 'necesar' then
      select * into n from public.necesar_linii where id = (r->>'necesar')::bigint and organization_id = o and space_id = p_catre_space and sectie is not distinct from p_catre_sectie and not predat and not anulat for update;
      if n.id is null or n.cantitate_baza is null then raise exception 'Necesarul nu este al acestui loc sau e deja predat.'; end if;
      if exists (select 1 from public.aprov_linii where id = n.linie_id and stare in ('cerut', 'alocat', 'comandat')) then raise exception '% e încă pe drum. Dacă îl dai din stoc, scoate-l întâi din comandă.', n.nume; end if;
      a := n.articol_id; end if;
    select * into st from horeca.dep_stoc(o) x where x.articol_id = a;
    if st.cantitate is not null and st.stare <> 'gri' and st.cantitate < c then raise exception 'În depozit apar % % de %. Numără din nou înainte să predai.', trim_scale(st.cantitate), st.um, st.denumire; end if;
    insert into public.predare_linii (predare_id, organization_id, articol_id, cantitate_baza, necesar_id) values (d, o, a, c, n.id);
    if n.id is not null then update public.necesar_linii set predat = true where id = n.id;
      if c < n.cantitate_baza then insert into public.necesar_linii (trimitere_id, organization_id, space_id, sectie, fel, articol_id, nume, cantitate, unitate, cantitate_baza, pana_la, urgent, motiv, rest_din)
        select n.trimitere_id, o, n.space_id, n.sectie, n.fel, a, n.nume, n.cantitate_baza - c, um_baza, n.cantitate_baza - c, n.pana_la, n.urgent, n.motiv, n.id from horeca.articole where organization_id = o and id = a
        on conflict (organization_id, space_id, coalesce(sectie, ''), fel, coalesce(articol_id, horeca.nume_curat(nume))) where linie_id is null and not predat and not anulat
        do update set cantitate = public.necesar_linii.cantitate_baza + excluded.cantitate_baza, unitate = excluded.unitate, cantitate_baza = public.necesar_linii.cantitate_baza + excluded.cantitate_baza; end if; end if;
  end loop;
  -- magazinul și șoferul află din regulile bonului (0075); secția din aceeași clădire, de aici
  if p_catre_sectie is not null and p_catre_space = horeca.dep_loc() then perform horeca.dep_anunta(array(select p.user_id from public.profiles p where p.active and 'SP' in (select public.rolurile_omului(p.user_id)) and p_catre_sectie = any (public.cmd_sectiile_omului(p.user_id))), 'De la depozit · bon ' || b,
    (select string_agg(x.denumire || ' ' || horeca.dep_cat(q.cantitate_baza, x.um_baza), ', ' order by x.denumire) from public.predare_linii q join horeca.articole x on x.organization_id = o and x.id = q.articol_id where q.predare_id = d), '#/necesar?s=' || p_catre_space || '&sectie=' || p_catre_sectie, p_catre_space); end if;
  perform public.act(auth.uid(), horeca.dep_loc(), 'livrare', 'a predat din depozit la ' || horeca.dep_unde(p_catre_space, p_catre_sectie) || ' · bon ' || b, '#/depozit'); return d; end $f$;

-- 9. ȘOFERUL ---------------------------------------------------------------------------------------------------------------
create or replace function public.cumparaturi_mele(p_zi date default null) returns jsonb language plpgsql stable security definer set search_path to '' as $f$ begin
  if not public.is_member() or not 'LOG' in (select public.my_roles()) then raise exception 'Lista este a șoferilor.' using errcode = '42501'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('linie', l.id, 'nume', a.denumire, 'cantitate', trim_scale(l.cantitate_baza), 'unitate', a.um_baza, 'stare', l.stare, 'zi', c.zi, 'de_unde', l.de_unde, 'bon_lipsa', l.stare = 'cumparat' and l.document_id is null, 'urgent', coalesce(q.urgent, false), 'pentru', q.pentru) order by l.stare <> 'alocat', q.urgent desc, a.denumire), '[]')
  from public.aprov_comenzi c join public.aprov_linii l on l.comanda_id = c.id and l.stare in ('alocat', 'cumparat') join horeca.articole a on a.organization_id = l.organization_id and a.id = l.articol_id
  left join lateral (select bool_or(n.urgent) urgent, jsonb_agg(jsonb_build_object('loc', horeca.dep_unde(n.space_id, n.sectie), 'cantitate', trim_scale(n.cantitate_baza)) order by n.id) pentru from public.necesar_linii n join public.spaces s on s.id = n.space_id where n.linie_id = l.id) q on true
  where c.organization_id = public.cmag_org() and c.sofer = auth.uid() and (c.zi = coalesce(p_zi, (now() at time zone 'Europe/Bucharest')::date) or p_zi is null and l.stare = 'alocat' and c.zi < (now() at time zone 'Europe/Bucharest')::date)); end $f$;

-- DONE la șofer. 0 = nu s-a găsit; produsul se întoarce singur la Cerut
-- fără semnal, apăsarea poate ajunge târziu sau de două ori: contează ora apăsării, iar repetarea nu schimbă nimic
create or replace function public.cumparat(p_linie bigint, p_cantitate numeric, p_document uuid default null, p_la timestamptz default null, p_poza text default '') returns void language plpgsql security definer set search_path to '' as $f$ declare v record; begin
  if public.is_member() and exists (select 1 from public.aprov_linii l join public.aprov_comenzi c on c.id = l.comanda_id where l.id = p_linie and c.sofer = auth.uid() and (l.stare = 'cumparat' and l.sosit_baza = p_cantitate or l.stare = 'anulat' and p_cantitate = 0)) then return; end if;
  if not public.is_member() or not exists (select 1 from public.aprov_linii l join public.aprov_comenzi c on c.id = l.comanda_id where l.id = p_linie and l.stare = 'alocat' and c.sofer = auth.uid() and c.organization_id = public.cmag_org()) then raise exception 'Produsul nu este pe lista ta.' using errcode = '42501'; end if;
  -- bonul fiscal este opțional pe drum; cât lipsește, cumpărarea rămâne la depozit ca act de completat
  if p_document is not null and not exists (select 1 from horeca.facturi_furnizori where id = p_document and organization_id = public.cmag_org() and introdusa_de = auth.uid() and fel in ('bon_fiscal', 'factura')) then raise exception 'Bonul fiscal nu este al tău.'; end if;
  if coalesce(p_poza, '') <> '' and split_part(p_poza, '/', 1) <> auth.uid()::text then raise exception 'Poza nu este a ta.'; end if;
  select q.cantitate_baza c, a.denumire nm, a.um_baza um into v from public.aprov_linii q join horeca.articole a on a.organization_id = q.organization_id and a.id = q.articol_id where q.id = p_linie;
  perform horeca.aprov_inchide(p_linie, p_cantitate, p_document, p_la); update public.aprov_linii set bon_poza = coalesce(p_poza, '') where id = p_linie and p_cantitate > 0;
  if p_cantitate < v.c then perform horeca.dep_anunta(horeca.log_oameni('GD'), case when p_cantitate = 0 then 'Nu s-a găsit · ' else 'S-a găsit mai puțin · ' end || v.nm, 'Cerut ' || horeca.dep_cat(v.c, v.um) || case when p_cantitate > 0 then ', cumpărat ' || horeca.dep_cat(p_cantitate, v.um) else '' end || '. Restul s-a întors pe listă.', '#/depozit'); end if;
  perform public.act(auth.uid(), horeca.dep_loc(), 'necesar', case when p_cantitate = 0 then 'nu a găsit ' || v.nm else 'a cumpărat ' || v.nm || ' ' || horeca.dep_cat(p_cantitate, v.um) end, '#/depozit'); end $f$;

create or replace function public.dep_leaga_bon(p_linii bigint[], p_document uuid) returns void language plpgsql security definer set search_path to '' as $f$ declare o uuid := horeca.dep_org(); n int; begin
  if not exists (select 1 from horeca.facturi_furnizori where id = p_document and organization_id = o and fel in ('bon_fiscal', 'factura')) then raise exception 'Alege bonul fiscal sau factura.'; end if;
  update horeca.facturi_furnizori f set poza = q.bon_poza from (select bon_poza from public.aprov_linii where id = any (p_linii) and organization_id = o and bon_poza <> '' limit 1) q where f.id = p_document and f.poza = '';
  update public.aprov_linii set document_id = p_document where id = any (p_linii) and organization_id = o and stare = 'cumparat' and document_id is null; get diagnostics n = row_count;
  if n = 0 or n <> cardinality(p_linii) then raise exception 'Un produs are deja bon.'; end if; end $f$;

-- 10. DOCUMENTE ȘI SOFTPRO -------------------------------------------------------------------------------------------------
create or replace function public.document_pune(p jsonb) returns uuid language plpgsql security definer set search_path to '' as $f$
declare o uuid := public.cmag_org(); r text[] := array(select public.my_roles()); sp text := p->>'space'; x uuid; src text; begin
  src := case when 'GD' = any (r) then 'depozit' when 'RL' = any (r) then 'magazin' when 'LOG' = any (r) then 'sofer' end;
  if not public.is_member() or src is null or src = 'magazin' and not coalesce(public.can_see_space(sp), false) or src = 'sofer' and p->>'fel' is distinct from 'bon_fiscal' then raise exception 'Nu poți introduce acest document.' using errcode = '42501'; end if;
  if coalesce(p->>'poza', '') <> '' and split_part(p->>'poza', '/', 1) <> auth.uid()::text then raise exception 'Poza nu este a ta.'; end if;
  if (p->>'data')::date > (now() at time zone 'Europe/Bucharest')::date + 1 then raise exception 'Data documentului este în viitor.'; end if;
  begin insert into horeca.facturi_furnizori (organization_id, sursa, fel, furnizor, furnizor_cui, numar, data_factura, scadenta, total_cu_tva, locatie_id, poza)
    values (o, src, p->>'fel', trim(p->>'furnizor'), nullif(regexp_replace(upper(coalesce(p->>'cui', '')), '[^0-9]', '', 'g'), ''), trim(p->>'numar'), (p->>'data')::date, (p->>'scadenta')::date, (p->>'total')::numeric, (select id from horeca.locatii where organization_id = o and portal_space_id = coalesce(sp, horeca.dep_loc()) limit 1), coalesce(p->>'poza', '')) returning id into x;
  exception when unique_violation then raise exception 'Documentul % de la % este deja introdus.', p->>'numar', p->>'furnizor'; when not_null_violation or check_violation then raise exception 'Lipsește ceva: furnizor, CUI, număr, dată sau total.'; end;
  update horeca.facturi_furnizori set factura_id = x where p->>'fel' = 'factura' and organization_id = o and fel = 'aviz' and factura_id is null and id in (select v::uuid from jsonb_array_elements_text(coalesce(p->'avize', '[]')) v)
    and furnizor_cui = (select furnizor_cui from horeca.facturi_furnizori where id = x);
  perform public.act(auth.uid(), coalesce(sp, horeca.dep_loc()), 'document', 'a introdus ' || case p->>'fel' when 'aviz' then 'avizul ' when 'factura' then 'factura ' else 'bonul fiscal ' end || trim(p->>'numar') || ' de la ' || trim(p->>'furnizor'), '#/documente'); return x; end $f$;

-- greșeala de scriere se corectează până la validare; după corectură documentul se verifică din nou
create or replace function public.document_corecteaza(p_id uuid, p jsonb) returns void language plpgsql security definer set search_path to '' as $f$ begin
  update horeca.facturi_furnizori f set furnizor = coalesce(trim(p->>'furnizor'), furnizor), furnizor_cui = coalesce(nullif(regexp_replace(coalesce(p->>'cui', ''), '[^0-9]', '', 'g'), ''), furnizor_cui), numar = coalesce(trim(p->>'numar'), numar), data_factura = coalesce((p->>'data')::date, data_factura),
    scadenta = coalesce((p->>'scadenta')::date, scadenta), total_cu_tva = coalesce((p->>'total')::numeric, total_cu_tva), status_sursa = 'de_stabilit', validata_de = null, validata_la = null, verificare_nota = ''
  where f.id = p_id and f.organization_id = public.cmag_org() and f.status_sursa <> 'ok' and public.is_member() and ('GD' in (select public.my_roles()) and f.sursa in ('depozit', 'sofer') or f.introdusa_de = auth.uid());
  if not found then raise exception 'Documentul este validat sau nu este al tău.' using errcode = '42501'; end if; end $f$;

-- [azi: manual] numărul din SoftPro scris de om; [țintă: automatizat] același câmp, completat de import. Structura nu se schimbă.
create or replace function public.document_softpro(p_id uuid, p_nr text) returns void language plpgsql security definer set search_path to '' as $f$ begin
  update horeca.facturi_furnizori f set softpro_nr = trim(p_nr), softpro_de = auth.uid(), softpro_la = now() where f.id = p_id and f.organization_id = public.cmag_org() and f.softpro_nr is null and public.is_member()
    and (array(select public.my_roles()) && array['GD', 'ADM', 'EC'] or 'RL' in (select public.my_roles()) and f.introdusa_de = auth.uid());
  if not found then raise exception 'Documentul are deja număr din SoftPro sau nu este al tău.' using errcode = '42501'; end if;
  perform public.act(auth.uid(), null, 'document', 'a trecut un document în SoftPro, nr. ' || trim(p_nr), '#/documente'); end $f$;

-- contabilitatea vede numai ce nu e încă validat sau nu a ajuns în SoftPro
create or replace function public.documente_de_verificat() returns jsonb language plpgsql stable security definer set search_path to '' as $f$ begin
  if not public.is_member() or not array(select public.my_roles()) && array['ADM', 'EC'] then raise exception 'Lista este a contabilității.' using errcode = '42501'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'fel', fel, 'furnizor', furnizor, 'cui', furnizor_cui, 'numar', numar, 'data', data_factura, 'scadenta', scadenta, 'total', total_cu_tva, 'diferente', diferente, 'marfa_ok', marfa_ok, 'softpro_nr', softpro_nr, 'nota', verificare_nota, 'al_meu', introdusa_de = auth.uid(), 'poza', case when 'EC' in (select public.my_roles()) then poza else '' end, 'introdus_de', public.nume_om(introdusa_de), 'status', status_sursa,
    'fara_factura', fel = 'aviz' and factura_id is null) order by data_factura, id), '[]') from horeca.facturi_furnizori where organization_id = public.cmag_org() and (status_sursa <> 'ok' or softpro_nr is null)); end $f$;
-- hotărârea proprietarului, 30.12.2026: validează numai EC; ADM vede aceeași listă, fără să o poată închide
-- responsabilul magazinului: documentele introduse de el care mai cer ceva
create or replace function public.documente_ale_mele(p_space text) returns jsonb language plpgsql stable security definer set search_path to '' as $f$ begin
  if not public.is_member() or not 'RL' in (select public.my_roles()) or not coalesce(public.can_see_space(p_space), false) then raise exception 'Lista este a responsabilului.' using errcode = '42501'; end if;
  return (select jsonb_build_object('documente', coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'fel', f.fel, 'furnizor', f.furnizor, 'cui', f.furnizor_cui, 'numar', f.numar, 'data', f.data_factura, 'scadenta', f.scadenta, 'total', f.total_cu_tva, 'status', f.status_sursa, 'nota', f.verificare_nota, 'softpro_nr', f.softpro_nr) order by f.data_factura, f.introdusa_la)
      filter (where f.softpro_nr is null or f.status_sursa = 'neconcordanta'), '[]'), 'avize', coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'furnizor', f.furnizor, 'cui', f.furnizor_cui, 'numar', f.numar)) filter (where f.fel = 'aviz' and f.factura_id is null), '[]'))
    from horeca.facturi_furnizori f where f.organization_id = public.cmag_org() and f.sursa = 'magazin' and f.introdusa_de = auth.uid()); end $f$;
create or replace function public.document_verifica(p_id uuid, p_status text, p_scadenta date default null, p_nota text default '') returns void language plpgsql security definer set search_path to '' as $f$ declare f horeca.facturi_furnizori; begin
  if not public.is_member() or not 'EC' in (select public.my_roles()) then raise exception 'Validarea o face expertul contabil.' using errcode = '42501'; end if;
  if p_status not in ('ok', 'neconcordanta') then raise exception 'Alege: corect sau neconcordanță.'; end if;
  if p_status = 'neconcordanta' and length(trim(coalesce(p_nota, ''))) < 3 then raise exception 'Scrie ce nu se potrivește.'; end if;
  select * into f from horeca.facturi_furnizori where id = p_id and organization_id = public.cmag_org() for update; if f.id is null then raise exception 'Documentul nu mai este în listă.'; end if; if f.status_sursa = 'ok' then return; end if;
  if p_status = 'ok' and f.fel = 'factura' and coalesce(p_scadenta, f.scadenta) is null then raise exception 'Scrie scadența facturii.'; end if;
  if f.introdusa_de = auth.uid() then raise exception 'Documentul îl validează altcineva decât cel care l-a introdus.' using errcode = '42501'; end if;
  update horeca.facturi_furnizori set status_sursa = p_status, scadenta = coalesce(p_scadenta, scadenta), validata_de = auth.uid(), validata_la = now(), verificare_nota = case p_status when 'ok' then '' else left(trim(p_nota), 300) end where id = p_id;
  if p_status = 'neconcordanta' then perform horeca.dep_anunta(case when f.sursa = 'magazin' then array[f.introdusa_de] else horeca.log_oameni('GD') end, 'De corectat · ' || f.furnizor || ' ' || f.numar, trim(p_nota), case when f.sursa = 'magazin' then '#/documente' else '#/depozit' end); end if;
  perform public.act(auth.uid(), null, 'document', case p_status when 'ok' then 'a validat ' else 'a întors ' end || f.numar || ' de la ' || f.furnizor, '#/documente'); end $f$;

-- 11. ECRANUL „AZI” AL DEPOZITULUI: o singură citire, patru blocuri, niciun leu ------------------------------------------------
create or replace function public.dep_ecran(p_acum timestamptz default now()) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare o uuid := horeca.dep_org(); azi date := (p_acum at time zone 'Europe/Bucharest')::date; begin return jsonb_build_object('zi', azi,
 'receptii', (select coalesce(jsonb_agg(jsonb_build_object('comanda', c.id, 'furnizor', c.furnizor, 'cui', c.furnizor_cui, 'zi', c.zi, 'intarziata', c.zi < azi, 'linii', (select jsonb_agg(jsonb_build_object('linie', l.id, 'nume', a.denumire, 'cantitate', trim_scale(l.cantitate_baza), 'unitate', a.um_baza) order by a.denumire) from public.aprov_linii l join horeca.articole a on a.organization_id = o and a.id = l.articol_id where l.comanda_id = c.id and l.stare = 'comandat')) order by c.zi, c.id), '[]')
    from public.aprov_comenzi c where c.organization_id = o and c.cale = 'furnizor' and c.stare = 'deschisa' and c.zi <= azi),
 'livrari_urmatoare', (select coalesce(jsonb_agg(jsonb_build_object('comanda', id, 'furnizor', furnizor, 'zi', zi) order by zi, id), '[]') from public.aprov_comenzi where organization_id = o and cale = 'furnizor' and stare = 'deschisa' and zi > azi),
 'documente', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'fel', fel, 'furnizor', furnizor, 'numar', numar, 'data', data_factura, 'diferente', diferente, 'cui', furnizor_cui, 'scadenta', scadenta, 'total', total_cu_tva, 'nota', verificare_nota, 'softpro_nr', softpro_nr, 'status', status_sursa) order by data_factura, introdusa_la), '[]') from horeca.facturi_furnizori where organization_id = o and sursa in ('depozit', 'sofer') and (softpro_nr is null or status_sursa = 'neconcordanta')),
 'cumparaturi_fara_bon', (select coalesce(jsonb_agg(jsonb_build_object('linie', l.id, 'nume', a.denumire, 'sosit', trim_scale(l.sosit_baza), 'unitate', a.um_baza, 'sofer', public.nume_om(c.sofer), 'de_unde', l.de_unde, 'poza', l.bon_poza, 'zi', c.zi) order by l.sosit_la), '[]') from public.aprov_linii l join public.aprov_comenzi c on c.id = l.comanda_id join horeca.articole a on a.organization_id = o and a.id = l.articol_id where l.organization_id = o and l.stare = 'cumparat' and l.document_id is null),
 'avize', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'furnizor', furnizor, 'cui', furnizor_cui, 'numar', numar, 'data', data_factura) order by data_factura, numar), '[]') from horeca.facturi_furnizori where organization_id = o and sursa = 'depozit' and fel = 'aviz' and factura_id is null),
 'bonuri', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'furnizor', furnizor, 'numar', numar, 'data', data_factura) order by data_factura desc, numar), '[]') from horeca.facturi_furnizori where organization_id = o and fel = 'bon_fiscal' and sursa in ('depozit', 'sofer') and data_factura > azi - 7),
 'furnizori', (select coalesce(jsonb_agg(jsonb_build_object('nume', f, 'cui', c) order by f), '[]') from (select distinct on (horeca.nume_curat(f)) f, c from (select furnizor f, furnizor_cui c, introdusa_la la from horeca.facturi_furnizori where organization_id = o and fel <> 'bon_fiscal' union all select furnizor, furnizor_cui, facuta_la from public.aprov_comenzi where organization_id = o and cale = 'furnizor') x order by horeca.nume_curat(f), c is null, la desc) y),
 'soferi', (select coalesce(jsonb_agg(jsonb_build_object('id', p.user_id, 'nume', public.nume_om(p.user_id)) order by p.full_name), '[]') from public.profiles p where p.user_id = any (horeca.log_oameni('LOG'))),
 'articole', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'nume', a.denumire, 'unitate', a.um_baza, 'stoc', case when d.stare <> 'gri' then trim_scale(d.cantitate) end, 'minim', d.minim, 'numarat', case when d.stare <> 'gri' or d.numarat_la > p_acum - interval '7 days' then (d.numarat_la at time zone 'Europe/Bucharest')::date end, 'in_lista', d.articol_id is not null) order by a.denumire), '[]') from horeca.articole a left join horeca.dep_stoc(o, p_acum) d on d.articol_id = a.id where a.organization_id = o and a.activ and a.tip <> 'vandabil'),
 'locuri', (select coalesce(jsonb_agg(jsonb_build_object('space', x.s, 'sectie', x.c, 'nume', horeca.dep_unde(x.s, x.c)) order by x.o), '[]') from (select id s, null::text c, position o from public.spaces where type = 'magazin' union all select space_id, cod, 100 + position from public.cmd_sectii where space_id is not null and cod <> 'depozit') x),
 'stoc', (select jsonb_build_object('sub_minim', coalesce(jsonb_agg(jsonb_build_object('articol', articol_id, 'nume', denumire, 'cantitate', trim_scale(cantitate), 'minim', minim, 'unitate', um, 'stare', stare,
      'in_drum', exists (select 1 from public.aprov_linii l where l.organization_id = o and l.articol_id = d.articol_id and l.stare in ('cerut', 'alocat', 'comandat')) or exists (select 1 from public.necesar_linii n where n.organization_id = o and n.articol_id = d.articol_id and n.sectie = 'depozit' and not n.predat and not n.anulat)) order by stare desc, denumire) filter (where stare in ('rosu', 'galben')), '[]'), 'nenumarate', count(*) filter (where stare = 'gri'), 'in_lista', count(*)) from horeca.dep_stoc(o, p_acum) d),
 'necesar_lunar', (select jsonb_agg(jsonb_build_object('loc', s.name, 'trimis_la', t.trimis_la) order by s.position) from public.spaces s left join public.necesar_trimiteri t on t.organization_id = o and t.space_id = s.id and t.sectie is null and t.fel = 'lunar' and t.luna = date_trunc('month', case when extract(day from azi) >= 25 then azi else azi - interval '1 month' end)::date where s.type = 'magazin'),
 'de_lamurit', (select coalesce(jsonb_agg(jsonb_build_object('necesar', n.id, 'nume', n.nume, 'cantitate', n.cantitate, 'unitate', n.unitate, 'articol', n.articol_id, 'loc', horeca.dep_unde(n.space_id, n.sectie), 'urgent', n.urgent) order by n.urgent desc, n.id), '[]') from public.necesar_linii n join public.spaces s on s.id = n.space_id where n.organization_id = o and n.cantitate_baza is null and n.linie_id is null and not n.predat and not n.anulat),
 'de_hotarat', (select coalesce(jsonb_agg(x order by (x->>'urgent')::boolean desc, x->>'nume'), '[]') from (select jsonb_build_object('articol', a.id, 'nume', a.denumire, 'total', trim_scale(sum(n.cantitate_baza)), 'unitate', a.um_baza, 'urgent', bool_or(n.urgent), 'pana_la', min(n.pana_la), 'stoc', trim_scale(max(d.cantitate)), 'minim', max(d.minim), 'deja', max(e.stare), 'deja_zi', max(e.zi), 'deja_cale', max(e.cale),
      'locuri', jsonb_agg(jsonb_build_object('necesar', n.id, 'space', n.space_id, 'sectie', n.sectie, 'loc', horeca.dep_unde(n.space_id, n.sectie), 'cantitate', trim_scale(n.cantitate_baza), 'fel', n.fel, 'urgent', n.urgent, 'motiv', n.motiv) order by n.id)) x
    from public.necesar_linii n join horeca.articole a on a.organization_id = o and a.id = n.articol_id join public.spaces s on s.id = n.space_id left join horeca.dep_stoc(o, p_acum) d on d.articol_id = a.id and d.stare <> 'gri'
    left join lateral (select l.stare, l.cale, c.zi from public.aprov_linii l left join public.aprov_comenzi c on c.id = l.comanda_id where l.organization_id = o and l.articol_id = a.id and l.stare in ('cerut', 'alocat', 'comandat') order by l.exceptie_motiv is not null limit 1) e on true
    where n.organization_id = o and n.cantitate_baza is not null and n.linie_id is null and not n.predat and not n.anulat group by a.id, a.denumire, a.um_baza) q),
 'de_comandat', (select coalesce(jsonb_agg(jsonb_build_object('linie', l.id, 'nume', a.denumire, 'cantitate', trim_scale(l.cantitate_baza), 'unitate', a.um_baza) order by a.denumire), '[]') from public.aprov_linii l join horeca.articole a on a.organization_id = o and a.id = l.articol_id where l.organization_id = o and l.cale = 'furnizor' and l.stare = 'cerut'),
 'cumparaturi', (select coalesce(jsonb_agg(jsonb_build_object('linie', l.id, 'nume', a.denumire, 'cantitate', trim_scale(l.cantitate_baza), 'unitate', a.um_baza, 'stare', l.stare, 'sofer', public.nume_om(c.sofer), 'zi', c.zi, 'de_unde', l.de_unde, 'sosit', trim_scale(l.sosit_baza), 'exceptie', l.exceptie_motiv,
      'pentru', (select jsonb_agg(jsonb_build_object('loc', horeca.dep_unde(n.space_id, n.sectie), 'cantitate', trim_scale(n.cantitate_baza), 'urgent', n.urgent) order by n.id) from public.necesar_linii n join public.spaces s on s.id = n.space_id where n.linie_id = l.id)) order by array_position(array['cerut', 'alocat', 'cumparat'], l.stare), a.denumire), '[]')
    from public.aprov_linii l join horeca.articole a on a.organization_id = o and a.id = l.articol_id left join public.aprov_comenzi c on c.id = l.comanda_id where l.organization_id = o and l.cale = 'sofer' and (l.stare in ('cerut', 'alocat') or l.stare = 'cumparat' and (l.sosit_la at time zone 'Europe/Bucharest')::date = azi)),
 'de_predat', (select coalesce(jsonb_agg(jsonb_build_object('necesar', n.id, 'articol', n.articol_id, 'nume', n.nume, 'cantitate', trim_scale(n.cantitate_baza), 'unitate', a.um_baza, 'catre', n.space_id, 'loc', horeca.dep_unde(n.space_id, n.sectie), 'sectie', n.sectie, 'urgent', n.urgent) order by s.position, n.nume), '[]') from public.necesar_linii n join public.aprov_linii l on l.id = n.linie_id and l.stare in ('cumparat', 'primit') join horeca.articole a on a.organization_id = o and a.id = n.articol_id join public.spaces s on s.id = n.space_id where n.organization_id = o and not n.predat and not n.anulat),
 'predari_azi', (select coalesce(jsonb_agg(jsonb_build_object('bon', f.bon_numar, 'catre', f.destinatie, 'la', f.predat_la, 'produse', (select count(*) from public.predare_linii p where p.predare_id = f.id), 'preluat_la', f.preluat_la, 'primit_la', f.primit_la, 'cu_sofer', f.livrare_id is not null) order by f.predat_la desc), '[]') from public.fabrica_predari f where f.organization_id = o and f.sectie = 'depozit' and f.zi = azi)); end $f$;

-- 12. CONTROL ȘI ANTI-ZGOMOT -----------------------------------------------------------------------------------------------
-- trebuie să fie mereu 0 rânduri
create or replace function horeca.dep_dubluri(p_org uuid) returns table (articol_id text, problema text) language sql stable security definer set search_path to '' as $f$
  select articol_id, 'două linii deschise fără motiv' from public.aprov_linii where organization_id = p_org and stare in ('cerut', 'alocat', 'comandat') and exceptie_motiv is null group by articol_id having count(*) > 1
  union all select l.articol_id, 'linia nu acoperă necesarele ei' from public.aprov_linii l where l.organization_id = p_org and l.stare in ('cerut', 'alocat', 'comandat') and l.cantitate_baza < (select sum(n.cantitate_baza) from public.necesar_linii n where n.linie_id = l.id)
  union all select n.articol_id, 'necesar legat de o linie anulată' from public.necesar_linii n join public.aprov_linii l on l.id = n.linie_id where n.organization_id = p_org and l.stare = 'anulat' $f$;
-- numai avertismente, pentru rezumatul de la 18:00; nicio alertă roșie nouă
create or replace function horeca.dep_semnale(p_acum timestamptz default now()) returns int language plpgsql security definer set search_path to '' as $f$ declare o uuid := public.cmag_org(); azi date := (p_acum at time zone 'Europe/Bucharest')::date; r record; k int := 0; begin
  for r in select 'livrare' m, c.id::text c, 'Livrarea de la ' || c.furnizor || ' din ' || to_char(c.zi, 'DD.MM') || ' nu este recepționată.' t from public.aprov_comenzi c where c.organization_id = o and c.cale = 'furnizor' and c.stare = 'deschisa' and c.zi <= azi
    union all select 'necesar', n.id::text, 'Urgent nealocat: ' || n.nume || ' pentru ' || s.name || '.' from public.necesar_linii n join public.spaces s on s.id = n.space_id left join public.aprov_linii l on l.id = n.linie_id where n.organization_id = o and n.urgent and not n.predat and not n.anulat and (l.id is null or l.stare = 'cerut') loop
    perform horeca.semnal(o, 'warning', 'Depozit', r.m, r.c || ':' || azi, r.t, p_acum); k := k + 1; end loop; return k; end $f$;
-- la activare, după aprobare: select cron.schedule('semnale-depozit', '45 14,15 * * *', $$select horeca.dep_semnale() where extract(hour from now() at time zone 'Europe/Bucharest') = 17$$);

-- 13. DREPTURI PE FUNCȚII --------------------------------------------------------------------------------------------------
do $p$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'horeca' and p.proname in ('in_baza', 'dep_loc', 'dep_org', 'necesar_voie', 'dep_stoc', 'aprov_inchide', 'dep_dubluri', 'dep_semnale', 'dep_anunta', 'dep_unde', 'dep_cat', 'liv_continut_comenzi') loop execute format('revoke all on function %s from public, anon, authenticated', f); end loop;
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and (p.proname like 'dep\_%' or p.proname in ('necesar_trimite', 'necesar_locurile_mele', 'necesar_anuleaza', 'necesar_ale_mele', 'necesar_produse', 'documente_ale_mele', 'cumparaturi_mele', 'cumparat', 'document_pune', 'document_corecteaza', 'document_softpro', 'documente_de_verificat', 'document_verifica')) loop
    execute format('revoke all on function %s from public, anon', f); execute format('grant execute on function %s to authenticated', f); end loop; end $p$;

-- Pozele documentelor: bucket privat, câte un folder de om. Le văd cine a făcut poza, gestiunea și expertul contabil; ADM nu, până la confirmarea separării EC și ADM.
do $p$ begin
  if to_regclass('storage.buckets') is null then return; end if;
  insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values ('documente', 'documente', false, 5242880, array['image/jpeg']) on conflict (id) do nothing;
  execute $x$create policy "documente: încarcă cine le introduce" on storage.objects for insert to authenticated with check (bucket_id = 'documente' and split_part(name, '/', 1) = auth.uid()::text and public.is_member() and array(select public.my_roles()) && array['GD', 'RL', 'LOG'])$x$;
  execute $x$create policy "documente: autorul, gestiunea și expertul contabil" on storage.objects for select to authenticated using (bucket_id = 'documente' and public.is_member() and (split_part(name, '/', 1) = auth.uid()::text or array(select public.my_roles()) && array['GD', 'EC']))$x$; end $p$;

-- 14. PORNIRE: depozitul este la Peciu Nou -----------------------------------------------------------------------------------
update public.cmd_sectii set space_id = 'peciu-nou' where cod = 'depozit' and space_id is null;
do $p$ begin if horeca.dep_loc() is null then raise exception 'Secția depozit nu are locație.'; end if; end $p$;
commit;
