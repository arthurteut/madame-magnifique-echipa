-- 0095 · Validarea automată a datelor („contabilul ultra-atent”): stratul dintre surse și contabilitate sau P&L. DRAFT, NEVERIFICAT, neaplicată pe live.
-- Cere 0074 (documentele Gesto), 0077 (depozit), 0079 (zilele Gesto), 0082 (contabilitate) și „rebut_cu_cost”. Închiderea de zi (0090) e citită numai dacă există.
-- Nu corectează și nu inventează: citește sursele, spune „trece”, „corectie”, „carantina” sau „de_stabilit” și de ce. Ce lipsește nu devine zero.
-- Bonul de corecție rămâne în tabela existentă, horeca.bonuri_corectie, deci termenul și mementourile (0091, 0094) îl văd singure. Aici nu se trimite nicio notificare.
-- Oprită la aplicare. Pornire: horeca.parametri, cod „validare_pornita”, valoarea 1. Oprire: valoarea 0.
begin;

-- ===== 1. Fluxurile, rezultatele, jurnalul, bonul =====
create table horeca.verif_fluxuri (
  cod text primary key check (cod ~ '^[a-z_]{4,20}$'), nume text not null, sursa text not null check (sursa in ('gesto', 'softpro', 'spv', 'banca', 'casa')),
  obligatoriu boolean not null,       -- fără nicio înregistrare în lună, luna rămâne „de stabilit”; la celelalte, lipsa poate însemna că nu a fost nimic
  fara_date text not null,            -- ce spune ecranul cât timp sursa nu trimite nimic
  pozitie int not null);
insert into horeca.verif_fluxuri values
  ('vanzare', 'Vânzări', 'gesto', true, 'Vânzările nu ajung din Gesto.', 1),
  ('transfer', 'Transferuri', 'gesto', false, 'Transferurile din Gesto nu ajung încă automat.', 2),
  ('receptie', 'Recepții', 'gesto', true, 'Nicio recepție scrisă încă de depozit.', 3),
  ('rebut', 'Rebut', 'gesto', false, 'Niciun rebut scris încă.', 4),
  ('productie', 'Producție și semifabricate', 'gesto', false, 'Nicio producție scrisă încă.', 5),
  ('inventar', 'Inventar', 'gesto', true, 'Inventarele nu ajung încă automat.', 6),
  ('cost', 'Costuri', 'softpro', true, 'Balanța și cheltuielile din SoftPro nu ajung încă automat.', 7),
  ('salarii', 'Salarii', 'softpro', true, 'Statul de plată din SoftPro nu ajunge încă automat.', 8),
  ('factura', 'Facturi și scadențe', 'spv', true, 'Legătura cu SPV este de stabilit, până se confirmă formatul.', 9),
  ('banca', 'Extrase bancare', 'banca', true, 'Citirea extraselor este de stabilit, până se confirmă formatul.', 10),
  ('plata_casa', 'Plăți din casă', 'casa', false, 'Nicio plată din casă scrisă la închiderea zilei.', 11);

create table horeca.verif_inregistrari (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations (id),
  flux text not null references horeca.verif_fluxuri (cod), sursa text not null, cheie text not null, locatie_id text, zi date not null, titlu text not null,
  rezultat text not null check (rezultat in ('trece', 'corectie', 'carantina', 'de_stabilit', 'acceptat', 'retras')),   -- retras = nu mai există în sursă
  motive text[] not null default '{}', amprenta text not null, cu_bon boolean not null default true,
  acceptat_amprenta text, prima_la timestamptz not null default now(), schimbat_la timestamptz not null default now(),
  unique (organization_id, flux, cheie), foreign key (organization_id, locatie_id) references horeca.locatii (organization_id, id));
create index verif_inregistrari_deschise on horeca.verif_inregistrari (organization_id, flux, zi) where rezultat in ('corectie', 'carantina', 'de_stabilit');

create table horeca.verif_jurnal (
  id bigint generated always as identity primary key, organization_id uuid not null, inregistrare_id bigint, bon_id bigint, la timestamptz not null default clock_timestamp(), cine uuid,   -- cine gol = verificarea automată
  fapta text not null, inainte text, dupa text, motive text[] not null default '{}', motiv text not null default '');
create index verif_jurnal_inregistrare on horeca.verif_jurnal (inregistrare_id, id);
create function horeca.verif_jurnal_fix() returns trigger language plpgsql set search_path to '' as $f$ begin raise exception 'Jurnalul validării nu se modifică și nu se șterge.' using errcode = '42501'; end $f$;
create trigger verif_jurnal_fix before update or delete on horeca.verif_jurnal for each row execute function horeca.verif_jurnal_fix();
create trigger verif_jurnal_gol before truncate on horeca.verif_jurnal for each statement execute function horeca.verif_jurnal_fix();
create function horeca.verif_urma() returns trigger language plpgsql security definer set search_path to '' as $f$ begin
  if tg_op = 'INSERT' then
    if new.rezultat <> 'trece' then insert into horeca.verif_jurnal (organization_id, inregistrare_id, cine, fapta, dupa, motive) values (new.organization_id, new.id, auth.uid(), 'verificat', new.rezultat, new.motive); end if;
  elsif (new.rezultat, new.motive) is distinct from (old.rezultat, old.motive) then
    insert into horeca.verif_jurnal (organization_id, inregistrare_id, cine, fapta, inainte, dupa, motive) values (new.organization_id, new.id, auth.uid(), 'verificat', old.rezultat, new.rezultat, new.motive); end if;
  return null; end $f$;
create trigger verif_urma after insert or update on horeca.verif_inregistrari for each row execute function horeca.verif_urma();

create table horeca.verif_rulari (organization_id uuid not null references horeca.organizations (id), flux text not null references horeca.verif_fluxuri (cod), la timestamptz not null, eroare text, primary key (organization_id, flux));

alter table horeca.bonuri_corectie add column inregistrari bigint[],      -- rândurile de pe bon, în ordinea lor; gol la bonurile din fișierele importate
  add column semnalat_de uuid, add column semnalat_la timestamptz, add column semnalat_nota text not null default '';

-- ===== 2. Banca și plata facturii: nu existau. Fișierul extrasului rămâne în 0082; aici sunt numai liniile lui. =====
create table horeca.banca_linii (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations (id), cont_id bigint not null references horeca.conta_conturi_banca (id), document_id uuid references horeca.conta_documente (id),
  zi date not null, suma numeric(14,2) not null check (suma <> 0), partener text not null default '', detalii text not null default '', referinta text not null check (length(trim(referinta)) > 0),   -- suma: plus = încasare, minus = plată
  incarcat_la timestamptz not null default now(), unique (cont_id, zi, referinta, suma));
create index banca_linii_zi on horeca.banca_linii (organization_id, zi);
create table horeca.facturi_plati (   -- „e plătită”, spus de contabilitate, cât timp extrasul nu o arată
  factura_id uuid primary key references horeca.facturi_furnizori (id), organization_id uuid not null references horeca.organizations (id), platita_la date not null, spus_de uuid not null, spus_la timestamptz not null default now());

-- Extrasul intră întreg sau deloc: soldul inițial plus liniile trebuie să dea soldul final. Numai pentru serviciu; formatul băncii este „de stabilit”.
create function horeca.banca_pune(p_org uuid, p_cont bigint, p_document uuid, p_sold_initial numeric, p_sold_final numeric, p_linii jsonb) returns int language plpgsql security definer set search_path to '' as $f$
declare s numeric; n int; k int; begin
  if not exists (select 1 from horeca.conta_conturi_banca where id = p_cont and organization_id = p_org) then raise exception 'Contul nu există la firma aceasta.'; end if;
  if p_document is not null and not exists (select 1 from horeca.conta_documente where id = p_document and organization_id = p_org and cod = 'extras') then raise exception 'Documentul nu este un extras al firmei.'; end if;
  select sum((x->>'suma')::numeric), count(*) into s, n from jsonb_array_elements(p_linii) x;
  if n = 0 or p_sold_initial is null or p_sold_final is null then raise exception 'Extrasul nu are linii sau solduri.'; end if;
  if p_sold_initial + s is distinct from p_sold_final then raise exception 'Extrasul nu se închide: soldul inițial plus linii nu dă soldul final.'; end if;
  if (select count(distinct (x->>'zi', x->>'referinta', (x->>'suma')::numeric)) from jsonb_array_elements(p_linii) x) <> n then raise exception 'Extrasul are două linii cu aceeași zi, referință și sumă.'; end if;
  insert into horeca.banca_linii (organization_id, cont_id, document_id, zi, suma, partener, detalii, referinta)
    select p_org, p_cont, p_document, (x->>'zi')::date, (x->>'suma')::numeric, coalesce(x->>'partener', ''), coalesce(x->>'detalii', ''), x->>'referinta' from jsonb_array_elements(p_linii) x on conflict do nothing;
  get diagnostics k = row_count; return k; end $f$;

-- Linia din extras și factura ei: aceeași sumă, după data facturii, cu numărul facturii în detalii sau numele furnizorului. Două variante posibile = nicio potrivire.
create function horeca.verif_potriviri(p_org uuid) returns table (linie_id bigint, factura_id uuid) language sql stable security definer set search_path to '' as $f$
  with f as (select id, total_cu_tva, data_factura, lower(trim(numar)) nr, horeca.nume_curat(furnizor) furn from horeca.facturi_furnizori where organization_id = p_org and fel = 'factura'),
  c as (select b.id l, f.id f, case when length(f.nr) >= 3 and lower(b.detalii || ' ' || b.referinta) ~ ('(^|[^[:alnum:]])' || regexp_replace(f.nr, '([^[:alnum:]])', '\\\1', 'g') || '([^[:alnum:]]|$)') then 1
      when length(f.furn) >= 4 and position(f.furn in horeca.nume_curat(b.partener)) > 0 then 2 end r
    from horeca.banca_linii b join f on b.suma = -f.total_cu_tva and b.zi >= f.data_factura where b.organization_id = p_org),
  m as (select l, f, count(*) over (partition by l) nl, count(*) over (partition by f) nf from (select l, f, r, min(r) over (partition by l) rl, min(r) over (partition by f) rf from c where r is not null) x where r = rl and r = rf)
  select l, f from m where nl = 1 and nf = 1 $f$;

-- ===== 3. Regulile, câte o funcție pe flux. „rau” = nu trece; „lipsa” = de stabilit; amândouă goale = trece. =====
create type horeca.verif_rand as (sursa text, cheie text, locatie_id text, zi date, titlu text, rau text[], lipsa text[], amprenta text, cu_bon boolean);
create function horeca.verif_loc(p_org uuid, p_space text) returns text language sql stable security definer set search_path to '' as $f$ select id from horeca.locatii where organization_id = p_org and portal_space_id = p_space order by activa desc, id limit 1 $f$;
create function horeca.verif_cant(n numeric) returns text language sql immutable set search_path to '' as $f$ select replace(trim_scale(n)::text, '.', ',') $f$;

-- Vânzarea vine din Gesto adunată pe zi și produs: bonurile se văd numai ca număr pe zi. O zi oprită o repară citirea Gesto, nu contabila, deci fără bon de corecție.
create function horeca.verif_vanzare(p_org uuid, p_de date) returns setof horeca.verif_rand language sql stable security definer set search_path to '' as $f$
  select 'gesto', z.locatie_id || ':' || z.zi, z.locatie_id, z.zi, 'Vânzările din ' || to_char(z.zi, 'DD.MM'),
    array_remove(array[case when z.stare = 'carantina' then 'totalul pe produse nu este egal cu totalul din Gesto' end], null),
    array_remove(array[case when z.stare not in ('buna', 'carantina') then 'ziua nu a fost citită din Gesto' end, case when z.stare = 'buna' and coalesce((i.raport_validare #>> '{statistici,bonuri_gesto}')::int, 0) = 0 then 'lipsește numărul de bonuri' end,
      case when z.stare = 'buna' and z.total_gesto_cu_tva is null then 'lipsește suma' end], null), concat_ws('|', z.stare, i.id), false
  from horeca.v_zile_gesto z left join horeca.vanzari_auto_zile j on j.organization_id = p_org and j.locatie_id = z.locatie_id and j.zi = z.zi left join horeca.importuri i on i.organization_id = p_org and i.id = j.import_id
  where z.organization_id = p_org and z.zi >= p_de and z.stare <> 'inchisa' $f$;

-- Transferul: ce iese este ce intră, pe același bon. Trei urme posibile ale aceluiași bon (mișcările și avizele din Gesto, predarea din portal), adunate într-un singur rând.
create function horeca.verif_transfer(p_org uuid, p_de date) returns setof horeca.verif_rand language sql stable security definer set search_path to '' as $f$
  with azi as (select (now() at time zone 'Europe/Bucharest')::date a),
  brut as (select m.*, m.tip_miscare = 'transfer_iesire' iese, case when m.tip_miscare = 'transfer_iesire' then m.locatie_id else m.locatie_pereche_id end din, case when m.tip_miscare = 'transfer_iesire' then m.locatie_pereche_id else m.locatie_id end spre, nullif(trim(m.document_nr), '') nr
    from horeca.miscari_stoc m join horeca.importuri i on i.organization_id = p_org and i.id = m.import_id and i.status like 'acceptat%' where m.organization_id = p_org and m.tip_miscare in ('transfer_iesire', 'transfer_intrare')),
  linii as (select din, nr, cod_sursa, min(spre) spre, min(denumire_sursa) ce, min(data) zi, coalesce(sum(cantitate) filter (where iese), 0) a_iesit, coalesce(sum(cantitate) filter (where not iese), 0) a_intrat, count(distinct lower(um)) unitati, count(distinct spre) + count(*) filter (where spre is null) destinatii,
      sum(cantitate * cost_unitar_fara_tva) filter (where iese) v_out, sum(cantitate * cost_unitar_fara_tva) filter (where not iese) v_in
    from brut where nr is not null and din is not null group by din, nr, cod_sursa),
  mis as (select l.din loc, l.nr, min(l.zi) zi,
      case when sum(l.a_intrat) = 0 then case when min(l.zi) < (select a from azi) then array['a plecat, dar intrarea lipsește'] else '{}'::text[] end when sum(l.a_iesit) = 0 then array['a intrat, dar ieșirea lipsește']
        else coalesce(array_agg(l.ce || ': ieșit ' || horeca.verif_cant(l.a_iesit) || ', intrat ' || horeca.verif_cant(l.a_intrat) order by l.ce) filter (where l.a_iesit <> l.a_intrat), '{}'::text[]) || coalesce(array_agg(l.ce || ': unități diferite la ieșire și la intrare' order by l.ce) filter (where l.unitati > 1), '{}'::text[])
          || case when abs(sum(l.v_out) - sum(l.v_in)) > 1 then array['valoarea de ieșire nu este egală cu cea de intrare'] else '{}'::text[] end end   -- toleranță: 1 leu pe bon
        || case when max(l.destinatii) > 1 or min(l.spre) <> max(l.spre) then array['același bon are mai multe destinații'] else '{}'::text[] end rau,
      case when sum(l.a_intrat) = 0 and min(l.zi) >= (select a from azi) then array['marfa este pe drum'] else '{}'::text[] end lipsa, string_agg(concat_ws('/', l.cod_sursa, l.a_iesit, l.a_intrat, l.v_out, l.v_in), ',' order by l.cod_sursa) h
    from linii l group by l.din, l.nr),
  ges as (select g.locatie_id loc, nullif(trim(g.numar), '') nr, g.data_document zi, g.id_gesto,
      array_remove(array[case when p.id_gesto is null and g.data_document < (select a from azi) then 'avizul nu are recepția pereche în Gesto' end, case when p.linii <> g.linii then 'avizul și recepția nu au același număr de rânduri' end], null) rau,
      case when p.id_gesto is null and g.data_document >= (select a from azi) then array['marfa este pe drum'] else '{}'::text[] end lipsa, concat_ws('/', g.id_gesto, p.id_gesto, g.linii, p.linii) h
    from horeca.gesto_documente g left join lateral (select q.id_gesto, q.linii from horeca.gesto_documente q where q.organization_id = p_org and q.tip = 'receptie' and (q.id_gesto = g.pereche_id or q.pereche_id = g.id_gesto) order by q.id_gesto limit 1) p on true
    where g.organization_id = p_org and g.tip = 'aviz' and g.fel in ('transfer', 'laborator')),
  por as (select horeca.verif_loc(p_org, f.space_id) loc, f.bon_numar nr, f.zi, f.bon_confirmat,
      array_remove(array[case when f.primit_la is null and f.zi < (select a from azi) then 'primirea nu a fost confirmată' end, case when d.n > 0 then 'are diferențe la primire nelămurite' end], null) rau,
      case when f.primit_la is null and f.zi >= (select a from azi) then array['marfa este pe drum'] else '{}'::text[] end lipsa, concat_ws('/', f.id, f.primit_la, d.n) h
    from public.fabrica_predari f left join lateral (select count(*) n from public.log_diferente x where x.livrare_id = f.livrare_id and x.lamurit_la is null) d on true where f.organization_id = p_org and f.catre_space_id is distinct from f.space_id),
  tot as (select loc, nr, zi, rau, lipsa, h, 'gesto' s, true g from mis union all select loc, nr, zi, rau, lipsa, h, 'gesto', true from ges where nr is not null union all select loc, nr, zi, rau, lipsa, h, 'portal', bon_confirmat is true from por),
  un as (select loc, nr, min(zi) zi, bool_or(g) g, min(s) s, string_agg(h, ';' order by s, h) h from tot group by loc, nr)
  select u.s, coalesce(u.loc, '?') || ':' || u.nr, u.loc, u.zi, 'Bonul ' || u.nr, coalesce((select array_agg(distinct r) from tot t, unnest(t.rau) r where t.loc is not distinct from u.loc and t.nr = u.nr), '{}'::text[]),
    coalesce((select array_agg(distinct r) from tot t, unnest(t.lipsa) r where t.loc is not distinct from u.loc and t.nr = u.nr), '{}'::text[]) || case when u.g then '{}'::text[] else array['bonul nu a fost găsit încă în Gesto'] end, u.h, true from un u where u.zi >= p_de
  union all   -- fără document-mamă nu există mișcare
  select 'gesto', 'fara:' || b.locatie_id || ':' || b.data || ':' || b.cod_sursa || ':' || b.tip_miscare, b.locatie_id, b.data, b.denumire_sursa || case when b.iese then ', ieșire' else ', intrare' end,
    array_remove(array[case when b.nr is null then 'transferul nu are număr de bon' end, case when b.din is null then 'nu se știe de unde a plecat' end], null), '{}'::text[], horeca.verif_cant(sum(b.cantitate)), true
    from brut b where (b.nr is null or b.din is null) and b.data >= p_de group by b.locatie_id, b.data, b.cod_sursa, b.tip_miscare, b.denumire_sursa, b.iese, b.nr is null, b.din is null, b.nr, b.din
  union all select 'gesto', 'aviz:' || id_gesto, loc, zi, 'Avizul din ' || to_char(zi, 'DD.MM'), array['transferul nu are număr de bon'], '{}'::text[], h, true from ges where nr is null and zi >= p_de $f$;

-- Recepția: comandă, numărătoare, document. Documentul scris de administrativ sau venit din SPV poate fi un serviciu (chirie, curent): fără rânduri de marfă rămâne „de stabilit”, nu intră în carantină.
create function horeca.verif_receptie(p_org uuid, p_de date) returns setof horeca.verif_rand language sql stable security definer set search_path to '' as $f$
  with d as (select f.*, coalesce(f.locatie_id, null) loc from horeca.facturi_furnizori f where f.organization_id = p_org and f.data_factura >= p_de),
  l as (select d.id doc, a.denumire ce, a.um_baza um, sum(x.cantitate_baza) cerut, sum(x.sosit_baza) sosit, bool_and(x.stare in ('primit', 'cumparat')) gata, bool_or(x.comanda_id is null) fara_comanda
    from d join horeca.facturi_furnizori v on v.id = d.id or v.factura_id = d.id join public.aprov_linii x on x.document_id = v.id and x.stare <> 'anulat' join horeca.articole a on a.organization_id = p_org and a.id = x.articol_id group by d.id, a.denumire, a.um_baza),
  s as (select doc, count(*) n, array_agg(ce || ': comandat ' || horeca.verif_cant(cerut) || ', numărat ' || horeca.verif_cant(sosit) || ' ' || um order by ce) filter (where gata and sosit <> cerut) dif, bool_or(not gata or sosit is null) nenumarat, bool_or(fara_comanda) fara, string_agg(concat_ws('/', ce, cerut, sosit), ',' order by ce) h from l group by doc),
  r as (select d.id doc, count(q.id) n, array_agg(q.produs || ': pe factură ' || horeca.verif_cant(q.cantitate * q.pe) || ', numărat ' || horeca.verif_cant(q.numarat) order by q.produs) filter (where q.numarat <> q.cantitate * q.pe) dif, bool_or(q.numarat is null) nenumarat, string_agg(concat_ws('/', q.linie, q.cantitate, q.numarat), ',' order by q.linie) h
    from d join public.rec_linii q on q.factura_id = d.rec_factura_id and not q.scoasa group by d.id)
  select d.sursa, d.id::text, d.loc, d.data_factura, case d.fel when 'aviz' then 'Avizul ' when 'bon_fiscal' then 'Bonul fiscal ' else 'Factura ' end || d.numar || ', ' || d.furnizor,
    coalesce(s.dif, '{}'::text[]) || coalesce(r.dif, '{}'::text[]) || array_remove(array[case when s.n is null and d.sursa in ('depozit', 'magazin', 'sofer') or s.fara then 'marfa nu are comandă' end,
      case when d.marfa_ok is false then 'numărătoarea nu este egală cu documentul' || coalesce(': ' || nullif(trim(d.diferente), ''), '') end, case when d.status_sursa = 'neconcordanta' then 'contabilitatea a găsit o neconcordanță' || coalesce(': ' || nullif(trim(d.verificare_nota), ''), '') end], null),
    array_remove(array[case when s.n is null and r.n is null and d.sursa in ('spv', 'adm') then 'nu se știe dacă este marfă sau serviciu' end, case when s.n is null and r.n > 0 and d.sursa in ('spv', 'adm') then 'comanda nu a fost găsită' end,
      case when s.nenumarat or r.nenumarat then 'marfa nu este numărată' end, case when s.n > 0 and d.marfa_ok is null and r.n is null then 'numărătoarea nu a fost comparată cu documentul' end, case when d.fel = 'aviz' and d.factura_id is null then 'factura nu a sosit' end], null),
    concat_ws('|', d.fel, d.status_sursa, d.marfa_ok, d.factura_id, s.h, r.h), true
  from d left join s on s.doc = d.id left join r on r.doc = d.id
  union all   -- factura citită din SPV sau din poză, încă nelegată de un document al depozitului
  select 'spv', 'rec:' || f.id, horeca.verif_loc(p_org, f.space_id), coalesce(f.data_facturii, (f.creat_la at time zone 'Europe/Bucharest')::date), 'Factura ' || f.numar || ', ' || f.furnizor, coalesce(q.dif, '{}'::text[]),
    array_remove(array['comanda nu a fost găsită', case when f.numarat_la is null then 'marfa nu este numărată' end, case when f.stare in ('BLOCATA', 'CERE_OM') then 'factura așteaptă o lămurire la recepție' end], null), concat_ws('|', f.stare, f.numarat_la, q.h), true
  from public.rec_facturi f left join lateral (select array_agg(x.produs || ': pe factură ' || horeca.verif_cant(x.cantitate * x.pe) || ', numărat ' || horeca.verif_cant(x.numarat) order by x.produs) filter (where x.numarat <> x.cantitate * x.pe) dif, string_agg(concat_ws('/', x.linie, x.cantitate, x.numarat), ',' order by x.linie) h
    from public.rec_linii x where x.factura_id = f.id and not x.scoasa) q on true
  where horeca.are_portal(p_org) and f.inchis_ca is null and coalesce(f.data_facturii, (f.creat_la at time zone 'Europe/Bucharest')::date) >= p_de and not exists (select 1 from horeca.facturi_furnizori d where d.organization_id = p_org and d.rec_factura_id = f.id) $f$;

-- Rebutul: produs, cantitate, motiv. Costul numai din rețetă cu versiune, valabilă în ziua rebutului; o estimare nu ajunge. De aici nu iese nicio valoare.
create function horeca.verif_rebut(p_org uuid, p_de date) returns setof horeca.verif_rand language sql stable security definer set search_path to '' as $f$
  select 'gesto', r.id::text, l.id, r.zi, 'Rebut: ' || r.nume || ', ' || horeca.verif_cant(r.cantitate) || ' ' || r.unitate, array_remove(array[case when trim(r.motiv) = '' then 'lipsește motivul' end], null),
    array_remove(array[case when coalesce(trim(r.cod), '') = '' then 'produsul nu are cod în nomenclator' when v.de is null then 'produsul nu are rețetă cu versiune' when k.cod is null then 'produsul nu are cost din rețetă' when not k.complet then 'costul din rețetă este incomplet'
      when k.unitate <> r.unitate and s.kg_pe_bucata is null then 'costul este în altă unitate' end], null), concat_ws('|', r.cod, r.cantitate, r.motiv, v.de, k.complet, k.unitate, s.kg_pe_bucata), true
  from public.rebut_linii r join horeca.locatii l on l.organization_id = p_org and l.portal_space_id = r.space_id
    left join horeca.costuri_estimate k on k.organization_id = p_org and k.cod = r.cod left join horeca.produse_sursa s on s.organization_id = p_org and s.sursa = 'gesto' and s.cod = r.cod
    left join lateral (select max(t.valabil_de_la) de from horeca.retete t join horeca.importuri i on i.organization_id = p_org and i.id = t.import_id and i.status like 'acceptat%' where t.organization_id = p_org and t.produs_cod = r.cod and t.valabil_de_la <= r.zi) v on true where r.zi >= p_de $f$;

-- Producția și semifabricatele: cod unic în nomenclator și rețetă cu dată de început. Cât timp nu e încărcată nicio rețetă, lipsa ei e „de stabilit”, nu vina producției.
create function horeca.verif_productie(p_org uuid, p_de date) returns setof horeca.verif_rand language sql stable security definer set search_path to '' as $f$
  with cod as (select horeca.nume_curat(c.nume) n, nullif(trim(p.cod_gesto), '') cod, false semi from public.cmd_produse c join public.prod_produse p on p.produs_id = c.id where c.activ union select horeca.nume_curat(p.nume), nullif(trim(p.cod_gesto), ''), false from public.prod_produse p
    union select horeca.nume_curat(s.nume), s.cod, true from public.prod_semi s),
  ret as (select r.produs_cod c, min(r.valabil_de_la) de from horeca.retete r join horeca.importuri i on i.organization_id = p_org and i.id = r.import_id and i.status like 'acceptat%' where r.organization_id = p_org group by 1),
  f as (select 'portal' s, horeca.verif_loc(p_org, k.space_id) loc, r.zi, r.produs_nume nume, null::text cod, sum(r.cantitate) q, r.unitate um from public.prod_realizat r left join public.cmd_sectii k on k.cod = r.sectie where r.organization_id = p_org and r.anulat_la is null and r.zi >= p_de group by 1, 2, 3, 4, 7
    union all select 'gesto', m.locatie_id, m.data, min(m.denumire_sursa), m.cod_sursa, sum(m.cantitate), m.um from horeca.miscari_stoc m join horeca.importuri i on i.organization_id = p_org and i.id = m.import_id and i.status like 'acceptat%' where m.organization_id = p_org and m.tip_miscare = 'productie_intrare' and m.data >= p_de group by 1, 2, 3, 5, 7),
  g as (select f.*, coalesce(array_length(c.coduri, 1), 0) nc, coalesce(nullif(trim(f.cod), ''), c.coduri[1]) codul, coalesce(c.semi, false) semi from f left join lateral (select array_agg(distinct cod.cod) filter (where cod.cod is not null) coduri, bool_and(cod.semi) semi from cod where f.cod is null and cod.n = horeca.nume_curat(f.nume)) c on true)
  select g.s, concat_ws(':', g.s, g.loc, g.zi, coalesce(g.cod, horeca.nume_curat(g.nume)), g.um), g.loc, g.zi, g.nume || ', ' || horeca.verif_cant(g.q) || ' ' || g.um,
    array_remove(array[case when g.codul is null then 'produsul nu are cod în nomenclator' end, case when g.nc > 1 then 'produsul are mai multe coduri în nomenclator' end,
      case when g.codul is not null and not g.semi and exists (select 1 from ret) and not exists (select 1 from ret where ret.c = g.codul and ret.de <= g.zi) then 'produsul nu are rețetă valabilă la data producției' end], null),
    array_remove(array[case when g.codul is not null and (g.semi or not exists (select 1 from ret)) and not exists (select 1 from ret where ret.c = g.codul and ret.de <= g.zi) then 'rețeta nu are încă versiune cu dată' end], null), concat_ws('|', g.codul, g.nc, g.q, (select de from ret where ret.c = g.codul)), true from g $f$;

-- Inventarul: orice diferență față de stocul teoretic. Nu există prag aici; toleranța o hotărăște conducerea.
create function horeca.verif_inventar(p_org uuid, p_de date) returns setof horeca.verif_rand language sql stable security definer set search_path to '' as $f$
  with s as (select x.locatie_id, x.gestiune, x.data, x.cod_sursa, min(x.denumire_sursa) ce, sum(x.cantitate) filter (where x.tip_stoc = 'faptic') f, sum(x.cantitate) filter (where x.tip_stoc = 'scriptic') t, count(distinct lower(x.um)) u, min(x.um) um
    from horeca.stocuri x join horeca.importuri i on i.organization_id = p_org and i.id = x.import_id and i.status like 'acceptat%' where x.organization_id = p_org and x.data >= p_de group by 1, 2, 3, 4)
  select 'gesto', concat_ws(':', locatie_id, gestiune, data, cod_sursa), locatie_id, data, ce,
    array_remove(array[case when u > 1 then 'unități diferite la numărat și la stocul teoretic' when f <> t then 'numărat ' || horeca.verif_cant(f) || ', stoc teoretic ' || horeca.verif_cant(t) || ' ' || um end], null),
    array_remove(array[case when t is null then 'lipsește stocul teoretic' end, case when f is null then 'nu a fost numărat' end], null), concat_ws('|', f, t, u), true
  from s where exists (select 1 from s y where y.locatie_id = s.locatie_id and y.gestiune = s.gestiune and y.data = s.data and y.f is not null) $f$;

-- Costul: contul trebuie să aibă un centru de cost în harta conturilor.
create function horeca.verif_cost(p_org uuid, p_de date) returns setof horeca.verif_rand language sql stable security definer set search_path to '' as $f$
  with c as (select 'b:' || b.luna || ':' || b.locatie_id || ':' || b.cont cheie, b.locatie_id loc, b.luna zi, b.cont, b.denumire ce, sum(b.suma) v from horeca.balanta b join horeca.importuri i on i.organization_id = p_org and i.id = b.import_id and i.status like 'acceptat%' where b.organization_id = p_org and b.cont like '6%' group by 1, 2, 3, 4, 5
    union all select 'c:' || x.import_id || ':' || x.linie_nr, x.locatie_id, x.data_document, nullif(trim(x.cont_contabil), ''), x.linie || coalesce(', ' || x.furnizor_nume, ''), x.valoare_fara_tva from horeca.cheltuieli x join horeca.importuri i on i.organization_id = p_org and i.id = x.import_id and i.status like 'acceptat%' where x.organization_id = p_org)
  select 'softpro', c.cheie, c.loc, c.zi, coalesce('Contul ' || c.cont || ', ', '') || c.ce, '{}'::text[], array_remove(array[case when c.cont is null then 'cheltuiala nu are cont contabil' when h.linie is null then 'contul nu are centru de cost' end], null), concat_ws('|', c.v, h.linie), true
  from c left join lateral (select k.linie from horeca.harta_conturi k where k.organization_id = p_org and c.cont like k.prefix_cont || '%' order by length(k.prefix_cont) desc limit 1) h on true where c.zi >= date_trunc('month', p_de) $f$;

-- Salariile: titlul nu spune suma sau oamenii. Un stat fără perioadă este oprit deja la import, cu bonul lui.
create function horeca.verif_salarii(p_org uuid, p_de date) returns setof horeca.verif_rand language sql stable security definer set search_path to '' as $f$
  select 'softpro', concat_ws(':', c.luna, c.locatie_id, c.cod_locm), c.locatie_id, c.luna, 'Salarii ' || to_char(c.luna, 'MM.YYYY') || ', locul de muncă ' || c.cod_locm, array_remove(array[case when sum(c.brut) = 0 then 'lipsește suma' end], null),
    array_remove(array[case when not exists (select 1 from horeca.harta_locuri_munca h where h.organization_id = p_org and h.cod_locm = c.cod_locm) then 'locul de muncă nu are centru de cost' end], null), md5(sum(c.brut)::text), true
  from horeca.cost_personal c join horeca.importuri i on i.organization_id = p_org and i.id = c.import_id and i.status like 'acceptat%' where c.organization_id = p_org and c.luna >= date_trunc('month', p_de) group by c.luna, c.locatie_id, c.cod_locm $f$;

-- Factura: recepție, scadență, plată. Întârzierea se spune numai dacă extrasul acoperă scadența; altfel nu știm dacă e plătită.
create function horeca.verif_factura(p_org uuid, p_de date) returns setof horeca.verif_rand language sql stable security definer set search_path to '' as $f$
  with azi as (select (now() at time zone 'Europe/Bucharest')::date a), b as (select max(zi) pana from horeca.banca_linii where organization_id = p_org), p as materialized (select * from horeca.verif_potriviri(p_org))
  select f.sursa, f.id::text, f.locatie_id, f.data_factura, 'Factura ' || f.numar || ', ' || f.furnizor,
    array_remove(array[case when pl.da is not true and f.scadenta < (select a from azi) and b.pana > f.scadenta then 'scadența a trecut și plata nu apare în extras' end], null),
    array_remove(array[case when f.scadenta is null then 'lipsește scadența' end, case when not exists (select 1 from public.aprov_linii x join horeca.facturi_furnizori v on v.id = x.document_id where v.id = f.id or v.factura_id = f.id) and f.rec_factura_id is null then 'nu este legată de o recepție' end,
      case when pl.da is not true and f.scadenta < (select a from azi) and b.pana is null or b.pana <= f.scadenta and pl.da is not true and f.scadenta < (select a from azi) then 'nu se știe dacă a fost plătită: extrasul nu ajunge până la scadență' end], null), concat_ws('|', f.scadenta, f.total_cu_tva, pl.da), true
  from horeca.facturi_furnizori f cross join b left join lateral (select exists (select 1 from horeca.facturi_plati y where y.factura_id = f.id) or exists (select 1 from p where p.factura_id = f.id) da) pl on true
  where f.organization_id = p_org and f.fel = 'factura' and (f.data_factura >= p_de or not pl.da) $f$;

-- Totalul pe card al zilelor închise, dacă închiderea de zi (0090) există.
create function horeca.verif_card(p_org uuid) returns table (zi date, suma numeric) language plpgsql stable security definer set search_path to '' as $f$ begin
  if to_regclass('horeca.casa_inchideri') is null then return; end if;
  return query execute 'select zi, card_pos::numeric from horeca.casa_inchideri where organization_id = $1 and card_pos > 0' using p_org; end $f$;
-- Extrasul: plata cu factura ei, încasarea cu totalul de card al unei zile. Restul (comisioane, taxe, salarii, viramente) rămâne „de stabilit”, nu e greșeală. Titlul nu spune partenerul sau suma.
create function horeca.verif_banca(p_org uuid, p_de date) returns setof horeca.verif_rand language sql stable security definer set search_path to '' as $f$
  with p as materialized (select * from horeca.verif_potriviri(p_org))
  select 'banca', b.id::text, null, b.zi, case when b.suma < 0 then 'Plata ' else 'Încasarea ' end || b.referinta, '{}'::text[], array_remove(array[case when b.suma < 0 and p.factura_id is null then 'plata nu are factura pereche' when b.suma > 0 and c.n is null then 'încasarea nu are pereche' when c.n > 1 then 'încasarea se potrivește cu mai multe zile' end], null), concat_ws('|', p.factura_id, c.n), true
  from horeca.banca_linii b left join p on p.linie_id = b.id left join horeca.conta_documente d on d.id = b.document_id left join lateral (select nullif(count(*), 0) n from horeca.verif_card(p_org) k where b.suma > 0 and k.suma = b.suma and k.zi between b.zi - 5 and b.zi) c on true
  where b.organization_id = p_org and b.zi >= p_de and d.stare is distinct from 'inlocuit' $f$;

-- Plata din casă: fără poza bonului nu trece. Baza refuză oricum salvarea (0090); aici se prinde orice altă cale.
create function horeca.verif_plata_casa(p_org uuid, p_de date) returns setof horeca.verif_rand language plpgsql stable security definer set search_path to '' as $f$ begin
  if to_regclass('horeca.casa_pv_motive') is null then return; end if;
  return query execute $q$ select 'casa'::text, m.pv_id || ':' || m.cod, i.locatie_id, i.zi, 'Plata din casă din ' || to_char(i.zi, 'DD.MM'), array_remove(array[case when coalesce(trim(m.poza), '') = '' then 'lipsește poza bonului' end], null),
      array_remove(array[case when m.suma is null then 'lipsește suma' end], null), concat_ws('|', m.suma, m.poza), true
    from horeca.casa_pv_motive m join horeca.casa_pv v on v.id = m.pv_id and v.stare <> 'retras' join horeca.casa_inchideri i on i.id = v.inchidere_id where m.organization_id = $1 and m.cod = 'plata_casa' and i.zi >= $2 $q$ using p_org, p_de; end $f$;

-- ===== 4. Rularea și bonurile =====
create function horeca.verif_de_scris(p_org uuid) returns table (loc text, flux text, zi date, r jsonb, ids bigint[], inca int) language sql stable security definer set search_path to '' as $f$
  with firma as (select id from horeca.locatii where organization_id = p_org order by (tip = 'firma') desc, id limit 1)   -- ce nu ține de un loc merge la firmă
  select x.loc, x.flux, x.zi, jsonb_agg(left(x.titlu || ': ' || array_to_string(x.motive, '; '), 300) order by x.k) filter (where x.k <= 3), array_agg(x.id order by x.k) filter (where x.k <= 3), greatest(count(*) - 3, 0)::int
  from (select v.id, v.flux, v.zi, v.titlu, v.motive, coalesce(v.locatie_id, firma.id) loc, row_number() over (partition by coalesce(v.locatie_id, firma.id), v.flux, v.zi order by v.titlu, v.id) k from horeca.verif_inregistrari v cross join firma where v.organization_id = p_org and v.rezultat in ('corectie', 'carantina') and v.cu_bon) x group by 1, 2, 3 $f$;
create function horeca.verif_bonuri(p_org uuid) returns void language plpgsql security definer set search_path to '' as $f$ begin   -- un bon pe loc, flux și zi, cel mult 3 rânduri
  update horeca.bonuri_corectie b set rezolvat_la = now() where b.organization_id = p_org and b.rezolvat_la is null and b.inregistrari is not null and not exists (select 1 from horeca.verif_de_scris(p_org) t where (t.loc, t.flux, t.zi) = (b.locatie_id, b.raport, b.de_la));
  insert into horeca.bonuri_corectie as b (organization_id, locatie_id, raport, sablon, nume_fisier, de_la, pana_la, randuri, inca, inregistrari) select p_org, t.loc, t.flux, f.nume, f.nume || ', ' || to_char(t.zi, 'DD.MM.YYYY'), t.zi, t.zi, t.r, t.inca, t.ids from horeca.verif_de_scris(p_org) t join horeca.verif_fluxuri f on f.cod = t.flux
    on conflict (organization_id, locatie_id, raport, de_la, pana_la) where rezolvat_la is null
    -- alte rânduri pe bon: ce a semnalat contabilitatea nu mai e despre ele
    do update set semnalat_de = case when b.randuri = excluded.randuri then b.semnalat_de end, semnalat_la = case when b.randuri = excluded.randuri then b.semnalat_la end, semnalat_nota = case when b.randuri = excluded.randuri then b.semnalat_nota else '' end,
      randuri = excluded.randuri, inca = excluded.inca, inregistrari = excluded.inregistrari where (b.randuri, b.inca, b.inregistrari) is distinct from (excluded.randuri, excluded.inca, excluded.inregistrari);
end $f$;

create function horeca.verif_ruleaza(p_org uuid, p_de date default null, p_fluxuri text[] default null) returns void language plpgsql security definer set search_path to '' as $f$
declare f record; rr horeca.verif_rand[]; de date; begin
  perform pg_advisory_xact_lock(hashtextextended('verif:' || p_org, 0));
  for f in select cod from horeca.verif_fluxuri where p_fluxuri is null or cod = any (p_fluxuri) order by pozitie loop
    begin
      -- ce a rămas deschis se verifică din nou, oricât de vechi ar fi
      de := least(coalesce(p_de, (now() at time zone 'Europe/Bucharest')::date - 45), (select min(zi) from horeca.verif_inregistrari where organization_id = p_org and flux = f.cod and rezultat in ('corectie', 'carantina', 'de_stabilit')));
      execute format('select coalesce(array_agg(x), ''{}'') from horeca.%I($1, $2) x', 'verif_' || f.cod) into rr using p_org, de;
      insert into horeca.verif_inregistrari as v (organization_id, flux, sursa, cheie, locatie_id, zi, titlu, rezultat, motive, amprenta, cu_bon)
        select p_org, f.cod, x.sursa, x.cheie, x.locatie_id, x.zi, left(x.titlu, 200), case when cardinality(x.rau) > 0 then case when f.cod in ('receptie', 'vanzare') then 'carantina' else 'corectie' end when cardinality(x.lipsa) > 0 then 'de_stabilit' else 'trece' end, x.rau || x.lipsa, md5(concat_ws('#', x.rau::text, x.amprenta)), x.cu_bon from unnest(rr) x
        -- diferența acceptată de contabilitate ține numai cât timp sursa arată la fel
        on conflict (organization_id, flux, cheie) do update set sursa = excluded.sursa, locatie_id = excluded.locatie_id, zi = excluded.zi, titlu = excluded.titlu, motive = excluded.motive, amprenta = excluded.amprenta, cu_bon = excluded.cu_bon,
          rezultat = case when v.acceptat_amprenta = excluded.amprenta and excluded.rezultat in ('corectie', 'carantina') then 'acceptat' else excluded.rezultat end, acceptat_amprenta = case when v.acceptat_amprenta = excluded.amprenta then v.acceptat_amprenta end, schimbat_la = now()
          where (v.locatie_id, v.zi, v.titlu, v.motive, v.amprenta, v.cu_bon) is distinct from (excluded.locatie_id, excluded.zi, excluded.titlu, excluded.motive, excluded.amprenta, excluded.cu_bon) or v.rezultat = 'retras';
      update horeca.verif_inregistrari v set rezultat = 'retras', motive = '{}', schimbat_la = now() where v.organization_id = p_org and v.flux = f.cod and v.zi >= de and v.rezultat <> 'retras' and not exists (select 1 from unnest(rr) x where x.cheie = v.cheie);
      insert into horeca.verif_rulari values (p_org, f.cod, now(), null) on conflict (organization_id, flux) do update set la = excluded.la, eroare = null;
    exception when others then   -- o regulă căzută nu oprește restul și nu trece drept „bine”: poarta rămâne închisă
      insert into horeca.verif_rulari values (p_org, f.cod, now(), sqlerrm) on conflict (organization_id, flux) do update set la = excluded.la, eroare = excluded.eroare; raise warning 'verif_% : %', f.cod, sqlerrm;
    end;
  end loop;
  perform horeca.verif_bonuri(p_org);
end $f$;
create function horeca.validare_pornita(p_org uuid) returns boolean language sql stable security definer set search_path to '' as $f$ select horeca.parametru(p_org, 'validare_pornita', (now() at time zone 'Europe/Bucharest')::date, 0) = 1 $f$;
create function public.verif_la_ora() returns void language plpgsql security definer set search_path to '' as $f$ declare o uuid; begin
  for o in select id from horeca.organizations where activa and horeca.are_portal(id) and horeca.validare_pornita(id) loop
    begin perform horeca.verif_ruleaza(o); exception when others then raise warning 'verif_la_ora %: %', o, sqlerrm; end;
  end loop; end $f$;
do $c$ begin if exists (select 1 from pg_extension where extname = 'pg_cron') then perform cron.schedule('validarea-datelor', '25 * * * *', 'select public.verif_la_ora()'); end if; end $c$;

-- ===== 5. Poarta spre P&L: trece numai o perioadă cu toate fluxurile curate =====
create function horeca.verif_poarta(p_org uuid, p_de date, p_pana date) returns jsonb language sql stable security definer set search_path to '' as $f$
  with x as (select f.cod, f.nume, f.pozitie, f.obligatoriu, r.la, r.eroare, count(v.id) filter (where v.rezultat in ('trece', 'acceptat')) trec, count(v.id) filter (where v.rezultat = 'acceptat') acceptate, count(v.id) filter (where v.rezultat in ('corectie', 'carantina')) opresc, count(v.id) filter (where v.rezultat = 'de_stabilit') lipsesc
      from horeca.verif_fluxuri f left join horeca.verif_rulari r on r.organization_id = p_org and r.flux = f.cod left join horeca.verif_inregistrari v on v.organization_id = p_org and v.flux = f.cod and v.zi between p_de and p_pana and v.rezultat <> 'retras' group by f.cod, r.la, r.eroare),
  y as (select *, case when la is null or eroare is not null then 'de_stabilit' when opresc > 0 then 'oprit' when lipsesc > 0 or (obligatoriu and trec = 0) then 'de_stabilit' else 'trece' end stare from x),
  b as (select count(*) n from horeca.bonuri_corectie where organization_id = p_org and rezolvat_la is null and de_la <= p_pana and pana_la >= p_de)
  select jsonb_build_object('stare', case when b.n > 0 or bool_or(y.stare = 'oprit') then 'oprit' when bool_or(y.stare = 'de_stabilit') then 'de_stabilit' else 'trece' end, 'bonuri', b.n,
    'fluxuri', jsonb_agg(jsonb_build_object('cod', cod, 'nume', nume, 'stare', stare, 'trec', trec, 'acceptate', acceptate, 'opresc', opresc, 'de_stabilit', lipsesc) order by pozitie)) from y cross join b group by b.n $f$;
-- Un P&L nu poate fi „verificat” peste o perioadă care nu a trecut. Schița (draft_neverificat) rămâne posibilă și rămâne numită schiță.
create function horeca.verif_pazeste_pl() returns trigger language plpgsql security definer set search_path to '' as $f$ begin
  if new.status = 'verificat' and horeca.verif_poarta(new.organization_id, new.perioada_start, new.perioada_end) ->> 'stare' <> 'trece' then
    raise exception 'P&L-ul nu poate fi verificat: datele perioadei nu au trecut toate de validare.' using errcode = 'P0001'; end if;
  return new; end $f$;
create trigger verif_pazeste_pl before insert or update on horeca.pnl_snapshots for each row execute function horeca.verif_pazeste_pl();

-- ===== 6. Ce citește urmărirea (0094): numai scadențele. Bonurile le citește direct din tabela lor. =====
create function horeca.validare_deschise(p_org uuid) returns table (fel text, id text, space_id text, rol text, titlu text, deschis_la timestamptz, termen timestamptz, url text) language sql stable security definer set search_path to '' as $f$
  with p as materialized (select * from horeca.verif_potriviri(p_org))
  select 'factura', f.id::text, l.portal_space_id, 'EC', 'Factura ' || f.numar || ', ' || f.furnizor || ', scadentă pe ' || to_char(f.scadenta, 'DD.MM'), (f.scadenta - 3)::timestamp at time zone 'Europe/Bucharest', (f.scadenta + 1)::timestamp at time zone 'Europe/Bucharest', '#/validare'
  from horeca.facturi_furnizori f left join horeca.locatii l on l.organization_id = p_org and l.id = f.locatie_id
  where horeca.validare_pornita(p_org) and f.organization_id = p_org and f.fel = 'factura' and f.total_cu_tva > 0 and f.scadenta - 3 <= (now() at time zone 'Europe/Bucharest')::date
    and not exists (select 1 from horeca.facturi_plati y where y.factura_id = f.id) and not exists (select 1 from p where p.factura_id = f.id) $f$;

-- ===== 6b. Ce citește planificatorul laboratorului. Numai starea, fără sume; nu blochează și nu mută nimic. =====
-- Stocul: un rând pentru fiecare cod cerut. „bun” numai dacă ultimul inventar al produsului în acel loc a trecut și nu are niciun bon deschis. Orice nu se știe este „de_stabilit”, niciodată 0.
-- Locul: codul din portal sau cel din horeca.locatii. Cantitatea este cea din ultima zi cu stoc în Gesto (numărată, altfel cea teoretică) și vine numai la „bun”.
create function horeca.validare_stoc(p_org uuid, p_loc text, p_coduri text[]) returns table (cod text, stare text, motiv text, cantitate numeric, um text, data date) language sql stable security definer set search_path to '' as $f$
  with loc as (select id from horeca.locatii where organization_id = p_org and (id = p_loc or portal_space_id = p_loc) order by (id = p_loc) desc, activa desc, id limit 1),
  c as (select distinct trim(x) cod from unnest(p_coduri) x where trim(x) <> ''),
  z as (select x.cod_sursa, x.data, x.gestiune, x.um, x.tip_stoc, x.cantitate, max(x.data) over (partition by x.cod_sursa) ultima from horeca.stocuri x join loc on loc.id = x.locatie_id join c on c.cod = x.cod_sursa join horeca.importuri i on i.organization_id = p_org and i.id = x.import_id and i.status like 'acceptat%' where x.organization_id = p_org),
  g as (select cod_sursa, gestiune, max(data) zi, min(um) um, count(distinct lower(um)) unitati, coalesce(sum(cantitate) filter (where tip_stoc = 'faptic'), sum(cantitate) filter (where tip_stoc = 'scriptic')) q from z where data = ultima group by 1, 2),
  s as (select cod_sursa, max(zi) zi, min(um) um, max(unitati) + count(distinct lower(um)) - 1 unitati, sum(q) q, bool_or(q is null) gol from g group by 1),
  inv as (select distinct on (c.cod, v.gest) c.cod, v.rezultat from c join (select w.rezultat, w.zi, split_part(w.cheie, ':', 2) gest, substr(w.cheie, length(concat_ws(':', w.locatie_id, split_part(w.cheie, ':', 2), w.zi)) + 2) cod from horeca.verif_inregistrari w join loc on loc.id = w.locatie_id where w.organization_id = p_org and w.flux = 'inventar' and w.rezultat <> 'retras') v on v.cod = c.cod order by c.cod, v.gest, v.zi desc),
  d as (select v.flux, v.cheie, v.locatie_id from horeca.verif_inregistrari v where v.organization_id = p_org and v.rezultat in ('corectie', 'carantina') and v.flux in ('inventar', 'transfer', 'receptie', 'rebut', 'productie')),
  -- bonurile deschise care ating produsul în acel loc; la transfer, la oricare capăt
  b as (select c.cod, d.flux from d join loc on loc.id = d.locatie_id join c on d.flux = 'inventar' and d.cheie like '%:' || replace(replace(replace(c.cod, '\', '\\'), '%', '\%'), '_', '\_')
    union select m.cod_sursa, 'transfer' from d join horeca.miscari_stoc m on m.organization_id = p_org and m.tip_miscare in ('transfer_iesire', 'transfer_intrare') and d.cheie = any (array[coalesce(case when m.tip_miscare = 'transfer_iesire' then m.locatie_id else m.locatie_pereche_id end, '?') || ':' || trim(m.document_nr), 'fara:' || m.locatie_id || ':' || m.data || ':' || m.cod_sursa || ':' || m.tip_miscare])
      join loc on loc.id in (m.locatie_id, m.locatie_pereche_id) join c on c.cod = m.cod_sursa where d.flux = 'transfer'
    union select k.cod_sursa, 'receptie' from d join loc on loc.id = d.locatie_id or d.locatie_id is null join horeca.facturi_furnizori f on f.id::text = d.cheie join horeca.facturi_furnizori w on w.id = f.id or w.factura_id = f.id join public.aprov_linii x on x.document_id = w.id and x.stare <> 'anulat' join horeca.coduri_sursa k on k.organization_id = p_org and k.articol_id = x.articol_id join c on c.cod = k.cod_sursa where d.flux = 'receptie'
    union select r.cod, 'rebut' from d join loc on loc.id = d.locatie_id join public.rebut_linii r on r.id::text = d.cheie join c on c.cod = r.cod where d.flux = 'rebut'
    union select c.cod, 'productie' from d join loc on loc.id = d.locatie_id join c on d.cheie = any (select concat_ws(':', 'gesto', loc.id, m.data, m.cod_sursa, m.um) from horeca.miscari_stoc m where m.organization_id = p_org and m.locatie_id = loc.id and m.tip_miscare = 'productie_intrare' and m.cod_sursa = c.cod) where d.flux = 'productie'),
  r as (select c.cod, s.q, s.um, s.zi, case when not horeca.validare_pornita(p_org) then 'validarea nu este pornită' when not exists (select 1 from loc) then 'locul nu este cunoscut' end oprit,
      (select string_agg(f.nume, ', ' order by f.pozitie) from horeca.verif_fluxuri f where f.cod in (select b.flux from b where b.cod = c.cod)) bonuri,
      case when exists (select 1 from (values ('inventar'), ('transfer'), ('receptie'), ('rebut'), ('productie')) n(x) left join horeca.verif_rulari u on u.organization_id = p_org and u.flux = n.x where u.la is null or u.eroare is not null) then 'verificarea stocului nu a mers' when s.cod_sursa is null or s.gol then 'stocul nu a ajuns din Gesto'
        when s.unitati > 1 then 'stocul are unități diferite' when s.q < 0 then 'stocul din Gesto este negativ' when not exists (select 1 from inv where inv.cod = c.cod) then 'produsul nu a fost numărat' when exists (select 1 from inv where inv.cod = c.cod and inv.rezultat not in ('trece', 'acceptat')) then 'ultimul inventar nu este complet' end lipsa
    from c left join s on s.cod_sursa = c.cod)
  select r.cod, x.stare, coalesce(r.oprit, 'bon de corecție deschis: ' || r.bonuri, r.lipsa), case when x.stare = 'bun' then r.q end, case when x.stare = 'bun' then r.um end, r.zi
  from r cross join lateral (select case when r.oprit is not null then 'de_stabilit' when r.bonuri is not null then 'bon_deschis' when r.lipsa is not null then 'de_stabilit' else 'bun' end stare) x order by r.cod $f$;
-- Comanda: legată de bon prin livrarea ei și bonul de transfer al predării. „liber” = niciun bon deschis cunoscut; fără validare pornită nu se știe.
create function horeca.validare_comenzi(p_org uuid, p_comenzi bigint[]) returns table (comanda_id bigint, stare text, motiv text) language sql stable security definer set search_path to '' as $f$
  select k.id, case when not horeca.validare_pornita(p_org) or u.eroare is not null or u.la is null then 'de_stabilit' when b.nr is not null then 'bon_deschis' else 'liber' end,
    case when not horeca.validare_pornita(p_org) then 'validarea nu este pornită' when u.eroare is not null or u.la is null then 'verificarea transferurilor nu a mers' when b.nr is not null then 'bon de corecție deschis: transferul ' || b.nr end
  from (select distinct x id from unnest(p_comenzi) x where x is not null) k left join horeca.verif_rulari u on u.organization_id = p_org and u.flux = 'transfer'
    left join lateral (select string_agg(distinct f.bon_numar, ', ') nr from public.livrari l join public.fabrica_predari f on f.livrare_id = l.id and f.organization_id = p_org
      join horeca.verif_inregistrari v on v.organization_id = p_org and v.flux = 'transfer' and v.rezultat in ('corectie', 'carantina') and v.cheie = coalesce(horeca.verif_loc(p_org, f.space_id), '?') || ':' || f.bon_numar where l.comanda_id = k.id) b on true order by k.id $f$;

-- ===== 7. Ecranul: numai contabilitatea (EC) și conducerea. ADM nu; nicio valoare de P&L, nicio marjă. =====
create function horeca.verif_org(p_ec boolean default false) returns uuid language plpgsql stable security definer set search_path to '' as $f$ declare o uuid := horeca.cifre_org(); d text := horeca.pnl_drept(o); begin
  if not coalesce(public.is_member() and d in ('complet', 'control'), false) then raise exception 'Validarea o văd numai contabilitatea și conducerea.' using errcode = '42501'; end if;
  if p_ec and d <> 'control' then raise exception 'Bonurile le închide contabilitatea.' using errcode = '42501'; end if; return o; end $f$;
create function public.verif_am() returns text language sql stable security definer set search_path to '' as $f$
  select case horeca.pnl_drept(horeca.cifre_org()) when 'complet' then 'GM' when 'control' then 'EC' end where public.is_member() and horeca.validare_pornita(horeca.cifre_org()) $f$;
create function public.verif_ecran() returns jsonb language plpgsql stable security definer set search_path to '' as $f$ declare o uuid := horeca.verif_org(); begin
  return jsonb_build_object('drept', case horeca.pnl_drept(o) when 'control' then 'EC' else 'GM' end, 'azi', (now() at time zone 'Europe/Bucharest')::date, 'citit_la', (select min(la) from horeca.verif_rulari where organization_id = o),
    'bonuri', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'fel', b.raport, 'ce', case when b.inregistrari is null then 'Fișier: ' || b.nume_fisier else b.sablon end, 'unitate', case when l.tip <> 'firma' then l.nume end, 'de_la', b.de_la, 'pana_la', b.pana_la, 'randuri', b.randuri, 'inca', b.inca, 'din_validare', b.inregistrari is not null, 'deschis_la', b.creat_la,
        'termen', horeca.termen_ore(o, 'bon_corectie', b.creat_la), 'semnalat_la', b.semnalat_la, 'nota', b.semnalat_nota) order by b.semnalat_la is not null, b.creat_la, b.id), '[]') from horeca.bonuri_corectie b left join horeca.locatii l on l.organization_id = o and l.id = b.locatie_id where b.organization_id = o and b.rezolvat_la is null),
    'scadente', (select coalesce(jsonb_agg(jsonb_build_object('id', d.id, 'titlu', d.titlu, 'termen', d.termen, 'depasit', d.termen <= now()) order by d.termen), '[]') from horeca.validare_deschise(o) d),
    'de_stabilit', (select coalesce(jsonb_agg(jsonb_build_object('ce', f.nume, 'motiv', q.m, 'n', q.n, 'exemplu', q.t) order by f.pozitie, q.n desc, q.m), '[]') from (select v.flux, m, count(*) n, min(v.titlu) t from horeca.verif_inregistrari v, unnest(v.motive) m where v.organization_id = o and v.rezultat = 'de_stabilit' group by 1, 2) q join horeca.verif_fluxuri f on f.cod = q.flux),
    'surse', (select jsonb_agg(jsonb_build_object('ce', f.nume, 'stare', case when r.eroare is not null then 'eroare' when v.n > 0 then 'merge' else 'lipseste' end, 'pana_la', v.z, 'text', case when r.eroare is not null then 'Verificarea nu a mers. Nu se știe dacă datele sunt bune.' when v.n > 0 then null else f.fara_date end) order by f.pozitie)
      from horeca.verif_fluxuri f left join horeca.verif_rulari r on r.organization_id = o and r.flux = f.cod left join lateral (select count(*) n, max(zi) z from horeca.verif_inregistrari where organization_id = o and flux = f.cod and rezultat <> 'retras') v on true)); end $f$;

-- „Am corectat la sursă”: se verifică pe loc. Bonul se închide numai dacă sursa arată bine; altfel rămâne deschis, cu urma celui care a semnalat.
create function public.verif_bon_gata(p_id bigint, p_nota text default '') returns jsonb language plpgsql security definer set search_path to '' as $f$ declare o uuid := horeca.verif_org(true); b horeca.bonuri_corectie; begin
  select * into b from horeca.bonuri_corectie where id = p_id and organization_id = o for update; if b.id is null then raise exception 'Bonul nu există.'; end if; if b.rezolvat_la is not null then return jsonb_build_object('inchis', true); end if;
  update horeca.bonuri_corectie set semnalat_de = auth.uid(), semnalat_la = now(), semnalat_nota = left(trim(coalesce(p_nota, '')), 300) where id = p_id;
  insert into horeca.verif_jurnal (organization_id, bon_id, cine, fapta, motiv) values (o, p_id, auth.uid(), 'corectat_la_sursa', left(trim(coalesce(p_nota, '')), 300));
  if b.inregistrari is not null then perform horeca.verif_ruleaza(o, b.de_la, array[b.raport]); end if;
  return jsonb_build_object('inchis', (select rezolvat_la is not null from horeca.bonuri_corectie where id = p_id)); end $f$;
-- „Diferența rămâne”: o pierdere reală nu se poate corecta, se explică. Numai rândurile văzute pe bon; dacă sursa se schimbă, se verifică din nou.
create function public.verif_bon_accepta(p_id bigint, p_motiv text, p_randuri jsonb) returns jsonb language plpgsql security definer set search_path to '' as $f$ declare o uuid := horeca.verif_org(true); b horeca.bonuri_corectie; m text := left(trim(coalesce(p_motiv, '')), 300); begin
  if length(m) < 5 then raise exception 'Scrie de ce rămâne diferența.'; end if;
  perform pg_advisory_xact_lock(hashtextextended('verif:' || o, 0));
  select * into b from horeca.bonuri_corectie where id = p_id and organization_id = o for update; if b.id is null then raise exception 'Bonul nu există.'; end if; if b.rezolvat_la is not null then return jsonb_build_object('inchis', true); end if;
  if b.inregistrari is null then raise exception 'Bonul acesta vine dintr-un fișier: se închide când fișierul corectat este încărcat din nou.'; end if;
  if b.randuri is distinct from p_randuri then raise exception 'Bonul s-a schimbat între timp. Uită-te din nou.'; end if;
  if b.raport = 'plata_casa' then raise exception 'Plata din casă nu trece fără poza bonului.'; end if;
  update horeca.verif_inregistrari set acceptat_amprenta = amprenta, rezultat = 'acceptat', schimbat_la = now() where id = any (b.inregistrari) and organization_id = o and rezultat in ('corectie', 'carantina');
  insert into horeca.verif_jurnal (organization_id, inregistrare_id, bon_id, cine, fapta, dupa, motiv) select o, x, p_id, auth.uid(), 'diferenta_acceptata', 'acceptat', m from unnest(b.inregistrari) x;
  perform horeca.verif_bonuri(o); return jsonb_build_object('inchis', (select rezolvat_la is not null from horeca.bonuri_corectie where id = p_id)); end $f$;
create function public.verif_factura_platita(p_id uuid, p_data date) returns void language plpgsql security definer set search_path to '' as $f$ declare o uuid := horeca.verif_org(true); f horeca.facturi_furnizori; begin
  select * into f from horeca.facturi_furnizori where id = p_id and organization_id = o and fel = 'factura'; if f.id is null then raise exception 'Factura nu există.'; end if;
  if p_data is null or p_data < f.data_factura or p_data > (now() at time zone 'Europe/Bucharest')::date then raise exception 'Data plății trebuie să fie între data facturii și azi.'; end if;
  insert into horeca.facturi_plati (factura_id, organization_id, platita_la, spus_de) values (p_id, o, p_data, auth.uid()) on conflict do nothing; if not found then return; end if;
  insert into horeca.verif_jurnal (organization_id, cine, fapta, motiv) values (o, auth.uid(), 'factura_platita', p_id || ', ' || p_data); perform horeca.verif_ruleaza(o, f.data_factura, array['factura']); end $f$;

-- ===== 8. Drepturi: tabelele și funcțiile interne sunt închise; se intră numai prin cele cinci funcții publice =====
do $g$ declare t text; r regprocedure; begin
  foreach t in array array['verif_fluxuri', 'verif_inregistrari', 'verif_jurnal', 'verif_rulari', 'banca_linii', 'facturi_plati'] loop execute format('alter table horeca.%I enable row level security', t); execute format('revoke all on horeca.%I from public, anon, authenticated', t); execute format('grant select on horeca.%I to service_role', t); end loop;
  for r in select oid::regprocedure from pg_proc where pronamespace in ('horeca'::regnamespace, 'public'::regnamespace) and (proname like 'verif\_%' or proname in ('banca_pune', 'validare_deschise', 'validare_pornita', 'validare_stoc', 'validare_comenzi')) and prokind = 'f' loop
    execute format('revoke all on function %s from public, anon, authenticated', r); execute format('grant execute on function %s to service_role', r); end loop;
  grant execute on function public.verif_am(), public.verif_ecran(), public.verif_bon_gata(bigint, text), public.verif_bon_accepta(bigint, text, jsonb), public.verif_factura_platita(uuid, date) to authenticated;
end $g$;
commit;
