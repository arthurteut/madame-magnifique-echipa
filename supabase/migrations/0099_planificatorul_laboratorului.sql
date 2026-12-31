-- 0099 · Planificatorul laboratorului. DRAFT, NEVERIFICAT, neaplicat pe live.
-- Nu este un al doilea plan: cererea rămâne în cmd_comenzi / cmd_linii (cu ora-limită din 0098), cantitățile în horeca.fabrica_plan, bifele în „Fabrica”.
-- Aici stau numai ordinea propusă, ce nu se poate verifica și hotărârile șefului de secție. Nimic nu se mută și nu se taie singur.
-- Cere 0073, 0076, 0083 și 0098. Stocul și bonurile de corecție vin din 0095; fără ea sunt „de stabilit”, niciodată „ajunge”.
-- Întoarcere: supabase/revenire/0099_inapoi.sql.
begin;

-- ===== 1. Procedura de laborator: null = de stabilit. Se completează câmp cu câmp, de șeful secției =====
create table public.lab_proceduri (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), sectie text not null references public.cmd_sectii(cod), nume text not null check (length(trim(nume)) >= 3),
  declansator text, pasi text[] check (cardinality(pasi) between 1 and 10), criteriu text, minute int check (minute between 1 and 2880),
  statie text, echipament text, oameni int check (oameni between 1 and 20),
  dependente bigint[],                                          -- alte proceduri, făcute înainte; '{}' = niciuna
  exceptie jsonb check (exceptie = '{}' or ((exceptie->>'peste')::numeric > 0 and exceptie->>'unitate' in ('kg','l','buc') and length(exceptie->>'echipament') > 1)),   -- '{}' = niciuna; peste pragul scris, alt echipament
  produse bigint[] not null default '{}', semi text references public.prod_semi(cod),   -- ce iese din ea
  sarcina_id bigint unique references public.agenda_sarcini(id) on delete set null, activ boolean not null default true, unique (organization_id, sectie, nume));
-- Se pornește de la sarcinile pe care secția le bifează deja; tot ce nu scrie acolo rămâne de stabilit.
insert into public.lab_proceduri (organization_id, sectie, nume, declansator, sarcina_id)
  select distinct on (s.sectie, s.titlu) public.cmag_org(), s.sectie, s.titlu,
    (select coalesce(string_agg((array['luni','marți','miercuri','joi','vineri','sâmbătă','duminică'])[z], ', ' order by z), 'în fiecare zi') from unnest(s.zile) z) || coalesce(', de la ' || to_char(s.ora_de, 'HH24:MI'), ''), s.id
  from public.agenda_sarcini s where s.activ and s.sectie is not null and s.sectie <> 'depozit' and s.ritm = 'zilnic' and public.cmag_org() is not null order by s.sectie, s.titlu, s.id;

-- ===== 2. Hotărârile: numai se adaugă. Ultima apăsare pe un lucru este cea bună, cele vechi rămân =====
create table public.lab_jurnal (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), sectie text not null references public.cmd_sectii(cod), zi date,
  fel text not null check (fel in ('capacitate','procedura','verificat','ordine','mutare','mutare_inapoi','peste','accept')), cheie text not null default '', cantitate numeric, detalii jsonb not null default '{}', motiv text not null default '',
  de uuid default auth.uid() references public.profiles(user_id) on delete set null, la timestamptz not null default clock_timestamp());
create index on public.lab_jurnal (organization_id, sectie, zi, fel, cheie, id desc);
create function public.lab_jurnal_fix() returns trigger language plpgsql set search_path to '' as $f$ begin raise exception 'Istoricul planului nu se schimbă și nu se șterge.' using errcode = '42501'; end $f$;
create trigger lab_jurnal_fix before delete or update of organization_id, sectie, zi, fel, cheie, cantitate, detalii, motiv, la on public.lab_jurnal for each row execute function public.lab_jurnal_fix();
-- O parte dintr-o linie de comandă se face în altă zi. Comanda rămâne cum a fost scrisă.
create table public.lab_mutari (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), linie_id bigint not null references public.cmd_linii(id) on delete cascade, din date not null, in_zi date not null check (in_zi <> din),
  cantitate numeric not null check (cantitate > 0), motiv text not null, propusa boolean not null, de uuid default auth.uid() references public.profiles(user_id) on delete set null, la timestamptz not null default now(), anulat_la timestamptz);
create index on public.lab_mutari (linie_id) where anulat_la is null;
do $$ declare t text; begin foreach t in array array['lab_proceduri','lab_jurnal','lab_mutari'] loop
  execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from public, anon, authenticated', t); end loop; end $$;   -- fără politici: numai prin funcții
create function horeca.lab_scrie(p_sectie text, p_zi date, p_fel text, p_cheie text, p_cant numeric, p_detalii jsonb, p_motiv text) returns void language sql security definer set search_path to '' as $f$
  insert into public.lab_jurnal (organization_id, sectie, zi, fel, cheie, cantitate, detalii, motiv) values (public.cmag_org(), p_sectie, p_zi, p_fel, p_cheie, p_cant, coalesce(p_detalii, '{}'), trim(coalesce(p_motiv, ''))) $f$;
create function horeca.lab_ultima(p_sectie text, p_zi date, p_fel text, p_cheie text) returns public.lab_jurnal language sql stable security definer set search_path to '' as $f$
  select j.* from public.lab_jurnal j where j.organization_id = public.cmag_org() and j.sectie = p_sectie and j.zi is not distinct from p_zi and j.fel = p_fel and j.cheie = p_cheie order by j.id desc limit 1 $f$;

-- ===== 3. Cererea, pe ziua în care se face. Mutarea contează numai cât comanda a rămas în ziua ei și are încă atât =====
create view horeca.lab_mutari_bune as
  select * from (select m.*, sum(m.cantitate) over (partition by m.linie_id) tot, k.cantitate q from public.lab_mutari m join horeca.b2b_plan_linii k on k.id = m.linie_id and k.stare <> 'refuzata' join public.cmd_comenzi c on c.id = k.comanda_id and c.stare = 'trimisa' and c.zi = m.din where m.anulat_la is null) x where x.tot <= x.q;
revoke all on horeca.lab_mutari_bune from public, anon, authenticated;

-- clasa: 1 B2B cu livrarea în 24 de ore de la începutul zilei secției; 2 B2B mai târziu; 3 evenimente; 4 magazine; 5 magazine din care se poate muta fără să scadă sub minim_vitrina.
-- Comanda clientului din magazin e o promisiune cu dată, deci stă la 1 și 2. Regula 5 cere minimul și stocul scrise de responsabil; altfel linia rămâne la 4.
create function horeca.lab_linii(p_sectie text, p_de date, p_pana date) returns table (linie_id bigint, comanda_id bigint, produs_id bigint, produs text, unitate text, livrare date, zi date, cantitate numeric, clasa int, mutabil numeric, fel text, loc text, asteapta boolean, inceput boolean)
language sql stable security definer set search_path to '' as $f$
  with k as (select k.*, c.zi livrare, c.fel, c.space_id, c.client_nume, c.ora_predare, l.tarzie and l.stare = 'noua' and l.plan_cantitate is null asteapta, coalesce((select sum(m.cantitate) from horeca.lab_mutari_bune m where m.linie_id = k.id), 0) plecat,
      exists (select 1 from public.evenimente e where e.comanda_id = c.id and not e.anulat) ev,
      case when c.fel = 'magazin' then (select k.cantitate - (d.date_folosite->>'necesar_vitrina')::numeric from public.recom_comenzi r join public.recom_decizii d on d.space_id = r.space_id and d.de_la = r.de_la and d.produs_id = k.produs_id where r.comanda_id = c.id and d.minim_vitrina is not null) end liber
    from horeca.b2b_plan_linii k join public.cmd_linii l on l.id = k.id join public.cmd_comenzi c on c.id = k.comanda_id where k.sectie = p_sectie and k.stare <> 'refuzata' and c.stare = 'trimisa' and c.zi between p_de - 14 and p_pana + 14),
  z as (select k.*, k.livrare zi, k.cantitate - k.plecat q, case when k.liber is not null then greatest(0, k.liber - k.plecat) end mut from k where k.cantitate > k.plecat union all select k.*, m.in_zi, m.cantitate, null from k join horeca.lab_mutari_bune m on m.linie_id = k.id)
  select z.id, z.comanda_id, z.produs_id, z.produs_nume, z.unitate, z.livrare, z.zi, z.q,
    case when z.ev then 3 when z.fel in ('b2b','client') then case when z.livrare + coalesce(z.ora_predare, '00:00') <= z.zi::timestamp - make_interval(hours => s.decalaj_ore) + interval '24 hours' then 1 else 2 end when z.mut > 0 then 5 else 4 end,
    z.mut, z.fel, case when z.fel = 'magazin' then public.nume_loc(z.space_id) else nullif(z.client_nume, '') end, z.asteapta, z.gata_la is not null
  from z join public.cmd_sectii s on s.cod = p_sectie where z.zi between p_de and p_pana $f$;

-- Planul din „Fabrica” urmează mutările acceptate; ordinea din „Fabrica” este cea acceptată.
create function horeca.lab_ordine(p_sectie text, p_zi date, p_produs text, p_unitate text) returns int language sql stable security definer set search_path to '' as $f$
  select min(o.nr)::int from jsonb_array_elements_text((horeca.lab_ultima(p_sectie, p_zi, 'accept', '')).detalii->'ordine') with ordinality o(ce, nr) where o.ce = p_produs || '|' || p_unitate $f$;
do $$ declare d text; n text; x record; begin
  for x in select * from (values
    ('horeca.fabrica_plan(text,date)', 'and k.sectie = p_sectie),', 'and k.sectie = p_sectie
    union all select k.produs_nume, k.unitate, case when c.fel = ''magazin'' then v.q else 0 end, case when c.fel = ''magazin'' then 0 else v.q end, null from horeca.lab_mutari_bune m join horeca.b2b_plan_linii k on k.id = m.linie_id and k.sectie = p_sectie and k.gata_la is null join public.cmd_comenzi c on c.id = k.comanda_id cross join lateral (values (m.din, -m.cantitate), (m.in_zi, m.cantitate)) v(zi, q) where v.zi = p_zi),'),
    ('public.fabrica_ecran(text)', 'order by p.stare = ''gata'', p.produs)', 'order by p.stare = ''gata'', horeca.lab_ordine(s.cod, z, p.produs, p.unitate), p.produs)')) v(f, vechi, nou) loop
    d := pg_get_functiondef(x.f::regprocedure); n := replace(d, x.vechi, x.nou); if n = d then raise exception '% s-a schimbat; verifică de mână.', x.f; end if; execute n; end loop; end $$;

-- ===== 4. Capacitatea: contează cea declarată. Cea observată se arată, nu se aplică =====
alter table public.capacitate_sectie add column declarat_de uuid references public.profiles(user_id) on delete set null, add column declarat_la timestamptz;
-- Observat = intrările din producție din Gesto, ultimele 6 săptămâni, cel puțin 4 cu date. Altfel nu se spune nimic.
create function horeca.lab_observat(p_sectie text, p_unitate text, p_zi date default current_date) returns jsonb language sql stable security definer set search_path to '' as $f$
  with z as (select m.data, sum(m.cantitate) q from horeca.miscari_stoc m join horeca.importuri i on i.organization_id = m.organization_id and i.id = m.import_id and i.status like 'acceptat%' join horeca.locatii l on l.organization_id = m.organization_id and l.id = m.locatie_id join public.cmd_sectii s on s.cod = p_sectie and s.space_id = l.portal_space_id
    where m.organization_id = public.cmag_org() and m.tip_miscare = 'productie_intrare' and lower(m.um) = p_unitate and m.data between p_zi - 42 and p_zi - 1 and m.cod_sursa in (select g.cod_gesto from public.prod_produse g join public.cmd_produse p on p.id = g.produs_id where p.sectie = p_sectie) group by 1)
  select case when max(data) - min(data) >= 27 then jsonb_build_object('obisnuit', round(percentile_cont(0.5) within group (order by q)::numeric, 1), 'maxim', max(q), 'zile', count(*)) end from z $f$;
-- Încărcarea din calendarul B2B și din alerta conducerii citea comanda zilnică, oprită de 0083, și număra magazinele de două ori. Acum citește aceeași cerere ca planul.
-- „obisnuit” = comenzile magazinelor; gol = nescrise încă, deci ziua nu poate fi verde. Peste maxim numai cu ce e scris = roșu sigur.
create or replace function horeca.incarcare_sectii(p_de date, p_pana date) returns table (zi date, sectie text, nume text, unitate text, obisnuit numeric, zile_in_medie int, b2b numeric, maxim numeric, stare text) language sql stable security definer set search_path to '' as $f$
  with prag as (select (select x.valoare from horeca.parametri x where x.organization_id = public.cmag_org() and x.cod = 'capacitate_atentie_pct' order by x.valabil_de_la desc limit 1) pct),
  c as (select l.zi, s.cod, l.unitate, sum(l.cantitate) filter (where l.fel = 'magazin') mag, coalesce(sum(l.cantitate) filter (where l.fel <> 'magazin'), 0) cl from public.cmd_sectii s cross join lateral horeca.lab_linii(s.cod, p_de, p_pana) l group by 1, 2, 3),
  z as (select c.zi, c.cod, c.unitate from c union select d::date, k.sectie, k.unitate from generate_series(p_de, p_pana, interval '1 day') d cross join public.capacitate_sectie k where k.organization_id = public.cmag_org())
  select z.zi, z.cod, s.nume, z.unitate, c.mag, 0, coalesce(c.cl, 0), k.maxim_pe_zi,
    case when k.maxim_pe_zi is null then 'gri' when coalesce(c.mag, 0) + coalesce(c.cl, 0) > k.maxim_pe_zi then 'rosu' when c.mag is null then 'gri' when c.mag + c.cl >= k.maxim_pe_zi * prag.pct / 100 then 'galben' else 'verde' end
  from z join public.cmd_sectii s on s.cod = z.cod cross join prag left join c on (c.zi, c.cod, c.unitate) = (z.zi, z.cod, z.unitate) left join public.capacitate_sectie k on k.organization_id = public.cmag_org() and k.sectie = z.cod and k.unitate = z.unitate where coalesce(c.cl, 0) > 0 or k.maxim_pe_zi is not null $f$;

-- ===== 5. Stocul pentru fiecare șarjă, în ordinea planului: ce consumă prima nu mai ajunge la a doua =====
create function horeca.lab_um(p_cant numeric, p_um text) returns numeric language sql immutable set search_path to '' as $f$ select case lower(trim(p_um)) when 'kg' then p_cant when 'g' then p_cant / 1000 when 'l' then p_cant when 'ml' then p_cant / 1000 when 'buc' then p_cant end $f$;
create function horeca.lab_fel_um(p_um text) returns text language sql immutable set search_path to '' as $f$ select case lower(trim(p_um)) when 'kg' then 'kg' when 'g' then 'kg' when 'l' then 'l' when 'ml' then 'l' when 'buc' then 'buc' end $f$;
-- p_sarje: [{cheie, produs_id, unitate, cantitate}], în ordine. Întoarce pentru fiecare: ok, lipsa sau necunoscut, cu motivul.
create function horeca.lab_stoc(p_sectie text, p_zi date, p_sarje jsonb) returns table (cheie text, stare text, motiv text) language plpgsql stable security definer set search_path to '' as $f$
declare o uuid := public.cmag_org(); loc text := (select space_id from public.cmd_sectii where cod = p_sectie); st jsonb := '{}'; zile numeric; v_nevoi jsonb;
begin
  -- cât de vechi poate fi stocul din Gesto: horeca.parametri, „lab_stoc_zile”; fără valoare rămâne de stabilit
  zile := (select x.valoare from horeca.parametri x where x.organization_id = o and x.cod = 'lab_stoc_zile' and x.valabil_de_la <= current_date order by x.valabil_de_la desc limit 1);
  select coalesce(jsonb_agg(to_jsonb(nevoi)), '[]') into v_nevoi from (
    select s.nr, s.x->>'cheie' cheie, g.cod_gesto, r.ingredient_cod cod, r.ingredient_denumire nume, r.um, (s.x->>'cantitate')::numeric * r.cantitate_neta / (r.randament_procent / 100) / r.portii q
    from jsonb_array_elements(p_sarje) with ordinality s(x, nr) left join lateral (select nullif(trim(p.cod_gesto), '') cod_gesto from public.prod_produse p where p.produs_id = (s.x->>'produs_id')::bigint) g on true
      left join lateral (select t.* from horeca.retete t join horeca.importuri i on i.organization_id = o and i.id = t.import_id and i.status like 'acceptat%' where t.organization_id = o and t.produs_cod = g.cod_gesto
        and (t.import_id, t.valabil_de_la) = (select a.import_id, a.valabil_de_la from horeca.retete a join horeca.importuri i2 on i2.organization_id = o and i2.id = a.import_id and i2.status like 'acceptat%' where a.organization_id = o and a.produs_cod = g.cod_gesto and a.valabil_de_la <= p_zi order by a.valabil_de_la desc, a.import_id desc limit 1)) r on true) nevoi;
  if to_regprocedure('horeca.validare_stoc(uuid,text,text[])') is not null then
    execute 'select coalesce(jsonb_object_agg(v.cod, to_jsonb(v)), ''{}'') from horeca.validare_stoc($1, $2, $3) v' into st using o, loc, array(select distinct n->>'cod' from jsonb_array_elements(v_nevoi) n where n->>'cod' is not null); end if;
  return query
  with n as (select (x->>'nr')::int nr, x->>'cheie' cheie, x->>'cod_gesto' cg, x->>'cod' cod, x->>'nume' nume, x->>'um' um, (x->>'q')::numeric q, st->(x->>'cod') s from jsonb_array_elements(v_nevoi) x),
  c as (select n.*, sum(horeca.lab_um(n.q, n.um)) over (partition by n.cod order by n.nr rows unbounded preceding) cumul from n),
  v as (select c.*, case when c.cg is null then 'produsul nu este legat de Gesto' when c.cod is null then 'fără rețetă' when c.s is null then 'stocul nu ajunge din Gesto' when c.s->>'stare' <> 'bun' then c.s->>'motiv' when horeca.lab_fel_um(c.um) is null or horeca.lab_fel_um(c.um) is distinct from horeca.lab_fel_um(c.s->>'um') then 'stocul are altă unitate'
      when zile is null then 'cât de vechi poate fi stocul este de stabilit' when (c.s->>'data')::date < current_date - zile::int then 'stocul este din ' || to_char((c.s->>'data')::date, 'DD.MM') end nestiut from c)
  select v.cheie, case when bool_or(v.nestiut is null and v.cumul > horeca.lab_um((v.s->>'cantitate')::numeric, v.s->>'um')) then 'lipsa' when bool_or(v.nestiut is not null) then 'necunoscut' else 'ok' end,
    coalesce(string_agg(v.nume || ': trebuie ' || replace(trim_scale(round(v.cumul, 2))::text, '.', ',') || ' ' || horeca.lab_fel_um(v.um) || ', sunt ' || replace(trim_scale(round(horeca.lab_um((v.s->>'cantitate')::numeric, v.s->>'um'), 2))::text, '.', ','), '; ' order by v.nume) filter (where v.nestiut is null and v.cumul > horeca.lab_um((v.s->>'cantitate')::numeric, v.s->>'um')),
      (array_agg(v.nestiut order by v.nume) filter (where v.nestiut is not null))[1]) from v group by v.cheie;
end $f$;

-- ===== 6. Ordinea: prioritatea, apoi dependențele. O pregătire urcă înaintea primei șarje care are nevoie de ea =====
create function horeca.lab_depinde(p_sectie text) returns table (produs_id bigint, de bigint, adanc int) language sql stable security definer set search_path to '' as $f$
  with recursive p as (select * from public.lab_proceduri where organization_id = public.cmag_org() and activ),
  d as (select distinct a.id, x de from p a cross join unnest(a.dependente) x),
  t as (select d.id, d.de, 1 adanc from d union select t.id, d.de, t.adanc + 1 from t join d on d.id = t.de where t.adanc < 10)
  select u, w, max(t.adanc) from t join p a on a.id = t.id and a.sectie = p_sectie join p b on b.id = t.de cross join unnest(a.produse) u cross join unnest(b.produse) w where u <> w group by 1, 2 $f$;

create function horeca.lab_plan(p_sectie text, p_zi date) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare o uuid := public.cmag_org(); b jsonb; ok boolean; cm jsonb := '{}'; s jsonb; cap jsonb; acc public.lab_jurnal; amp text;
begin
  -- șarja = produs, unitate și clasă, în ziua în care se face
  select coalesce(jsonb_agg(to_jsonb(q) order by q.rang, q.adanc, q.clasa, q.cantitate desc, q.produs), '[]') into b from (
    with l as (select * from horeca.lab_linii(p_sectie, p_zi, p_zi)),
    a as (select l.produs || '|' || l.unitate || '|' || l.clasa cheie, min(l.produs_id) produs_id, l.produs, l.unitate, l.clasa, sum(l.cantitate) cantitate, coalesce(sum(l.mutabil), 0) mutabil, bool_or(l.asteapta) asteapta, array_agg(distinct l.comanda_id) comenzi,
        coalesce(array_agg(distinct l.loc) filter (where l.fel = 'magazin' and l.loc is not null), '{}') magazine, count(distinct l.comanda_id) filter (where l.fel <> 'magazin') clienti, bool_or(l.fel = 'b2b') b2b, min(l.livrare) livrare,
        jsonb_agg(jsonb_build_object('linie', l.linie_id, 'comanda', l.comanda_id, 'cine', l.loc, 'magazin', l.fel = 'magazin', 'cantitate', l.cantitate, 'mutabil', l.mutabil, 'livrare', l.livrare) order by l.cantitate desc, l.linie_id) linii,
        bool_or(l.inceput) or exists (select 1 from public.prod_realizat r where r.zi = p_zi and r.sectie = p_sectie and r.produs_nume = l.produs and r.unitate = l.unitate and r.anulat_la is null) inceput from l group by l.produs, l.unitate, l.clasa),
    w as (select a.*, (horeca.lab_ultima(p_sectie, p_zi, 'ordine', a.cheie)).detalii->>'loc' ales from a),
    r as (select w.*, case w.ales when 'prima' then 0 when 'ultima' then 9 else w.clasa end r0 from w),
    dep as (select * from horeca.lab_depinde(p_sectie))
    select r.*, least(r.r0, (select min(y.r0) from r y join dep on dep.produs_id = y.produs_id and dep.de = r.produs_id)) rang, coalesce((select max(dep.adanc) from dep where dep.produs_id = r.produs_id), 0) adanc,
      (select string_agg(distinct q.nume, ', ') from public.lab_proceduri p join public.lab_proceduri q on q.id = any (p.dependente) where p.organization_id = o and p.activ and r.produs_id = any (p.produse)) dupa,
      -- peste pragul din procedură, alt echipament; exact la prag nu se ghicește
      (select string_agg(distinct case when g.q > g.p then p.exceptie->>'echipament' when g.q = g.p then 'exact la prag: echipamentul este de stabilit' else p.echipament end, ', ') from public.lab_proceduri p cross join lateral (select horeca.lab_um(r.cantitate, r.unitate) q, horeca.lab_um((p.exceptie->>'peste')::numeric, p.exceptie->>'unitate') p) g
        where p.organization_id = o and p.activ and r.produs_id = any (p.produse) and p.exceptie->>'unitate' = horeca.lab_fel_um(r.unitate)) echipament
    from r) q;
  if to_regprocedure('horeca.validare_comenzi(uuid,bigint[])') is not null then
    execute 'select coalesce(jsonb_object_agg(v.comanda_id, to_jsonb(v)), ''{}'') from horeca.validare_comenzi($1, $2) v' into cm using o, array(select distinct c::bigint from jsonb_array_elements(b) x, jsonb_array_elements_text(x->'comenzi') c); end if;
  select coalesce(jsonb_object_agg(t.cheie, jsonb_build_object('stare', t.stare, 'motiv', t.motiv)), '{}') into s from horeca.lab_stoc(p_sectie, p_zi, b) t;
  -- conflictul: ce nu intră singur în plan. Răspunsul șefului e bun cât timp motivul e același și cantitatea nu a crescut
  select coalesce(jsonb_agg((x.v - 'r0' - 'comenzi' - 'rang' - 'adanc' - 'ales' - 'asteapta') || jsonb_build_object('conflict', c.fel, 'motiv', c.motiv, 'raspuns', case when c.fel is not null and c.fel <> 'tarzie' and j.detalii->>'conflict' = c.fel and (c.fel <> 'lipsa' or j.detalii->>'motiv' = c.motiv) and j.cantitate >= (x.v->>'cantitate')::numeric then j.detalii->>'da' end,
      'mutat_manual', x.v->>'ales' in ('prima','ultima')) order by x.nr), '[]') into b
  from jsonb_array_elements(b) with ordinality x(v, nr)
    left join lateral (select string_agg(distinct q->>'motiv', '; ') m from jsonb_array_elements_text(x.v->'comenzi') i cross join lateral (select cm->i q) q where q->>'stare' = 'bon_deschis') bon on true
    cross join lateral (select s->(x.v->>'cheie')->>'stare' st, s->(x.v->>'cheie')->>'motiv' mo) t
    cross join lateral (select case when (x.v->>'asteapta')::boolean then 'tarzie' when bon.m is not null then 'bon' when x.v->>'clasa' = '3' then 'eveniment' when t.st = 'lipsa' then 'lipsa' when t.st is distinct from 'ok' then 'necunoscut' end fel,
      case when (x.v->>'asteapta')::boolean then 'comandă târzie, fără răspunsul secției' when bon.m is not null then bon.m when x.v->>'clasa' = '3' then 'avansul evenimentului nu se poate verifica încă' when t.st is distinct from 'ok' then coalesce(t.mo, 'stocul este de stabilit') end motiv) c
    left join lateral horeca.lab_ultima(p_sectie, p_zi, 'verificat', x.v->>'cheie') j on true;
  -- capacitatea pe unitate: ce a lăsat șeful pe dinafară nu se mai numără
  select coalesce(jsonb_agg(jsonb_build_object('unitate', u.unitate, 'cerut', u.q, 'maxim', k.maxim_pe_zi, 'observat', horeca.lab_observat(p_sectie, u.unitate), 'peste', case when u.q > k.maxim_pe_zi then u.q - k.maxim_pe_zi end, 'lasat', u.q > k.maxim_pe_zi and coalesce(j.cantitate >= u.q, false),
      'propunere', case when u.q > k.maxim_pe_zi then horeca.lab_propune(p_sectie, p_zi, u.unitate, u.q - k.maxim_pe_zi) end) order by u.unitate), '[]') into cap
  from (select x->>'unitate' unitate, sum((x->>'cantitate')::numeric) q from jsonb_array_elements(b) x where x->>'raspuns' is distinct from 'false' group by 1) u
    left join public.capacitate_sectie k on k.organization_id = o and k.sectie = p_sectie and k.unitate = u.unitate left join lateral horeca.lab_ultima(p_sectie, p_zi, 'peste', u.unitate) j on true;
  amp := md5(coalesce((select string_agg((x.v->>'cheie') || ':' || (x.v->>'cantitate'), ',' order by x.nr) from jsonb_array_elements(b) with ordinality x(v, nr) where x.v->>'conflict' is null or x.v->>'raspuns' = 'true'), ''));
  acc := horeca.lab_ultima(p_sectie, p_zi, 'accept', '');
  return jsonb_build_object('sarje', b, 'capacitate', cap, 'amprenta', amp, 'accept', case when acc.id is not null then jsonb_build_object('de', public.nume_om(acc.de), 'la', acc.la, 'bun', acc.detalii->>'amprenta' = amp) end,
    'comenzi_neverificate', exists (select 1 from jsonb_array_elements(b) x where (x->>'b2b')::boolean),   -- plata clienților nu are încă sursă: comanda trece, marcată galben
    'mutari', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'produs', k.produs_nume, 'unitate', k.unitate, 'cantitate', m.cantitate, 'din', m.din, 'in_zi', m.in_zi, 'motiv', m.motiv) order by m.id), '[]') from horeca.lab_mutari_bune m join public.cmd_linii k on k.id = m.linie_id where k.sectie = p_sectie and p_zi in (m.din, m.in_zi)));
end $f$;

create function horeca.lab_livreaza(p_sectie text, p_zi date) returns boolean language sql stable security definer set search_path to '' as $f$ select coalesce((select extract(isodow from p_zi)::int = any (v.zile) from public.recom_livrari v where v.sectie = p_sectie), true) $f$;
-- Propunerea de mutare: numai din clasa 5, numai cât rămâne peste minim_vitrina, în prima zi de livrare cu loc. Fără o asemenea zi nu se propune nimic.
create function horeca.lab_propune(p_sectie text, p_zi date, p_unitate text, p_peste numeric) returns jsonb language sql stable security definer set search_path to '' as $f$
  with l as (select l.*, sum(l.mutabil) over (order by l.mutabil desc, l.linie_id rows unbounded preceding) - l.mutabil inainte from horeca.lab_linii(p_sectie, p_zi, p_zi) l where l.clasa = 5 and l.unitate = p_unitate and not l.inceput and not exists (select 1 from public.prod_realizat r where r.zi = p_zi and r.sectie = p_sectie and r.produs_nume = l.produs and r.anulat_la is null)),
  t as (select l.*, least(l.mutabil, p_peste - l.inainte) ia from l where l.inainte < p_peste),
  z as (select min(d)::date zi from generate_series(p_zi + 1, p_zi + 7, interval '1 day') d where horeca.lab_livreaza(p_sectie, d::date)
      and (select k.maxim_pe_zi from public.capacitate_sectie k where k.organization_id = public.cmag_org() and k.sectie = p_sectie and k.unitate = p_unitate) >= (select sum(ia) from t) + coalesce((select sum(q.cantitate) from horeca.lab_linii(p_sectie, d::date, d::date) q where q.unitate = p_unitate), 0)
      and not exists (select 1 from t join public.cmd_comenzi c on c.id = t.comanda_id cross join lateral public.cmag_program(c.space_id, d::date) g where not g.deschis))
  select case when z.zi is not null then jsonb_build_object('in_zi', z.zi, 'cantitate', sum(t.ia), 'ramane', p_peste - sum(t.ia), 'linii', jsonb_agg(jsonb_build_object('linie', t.linie_id, 'produs', t.produs, 'loc', t.loc, 'cantitate', t.ia) order by t.ia desc)) end from t cross join z group by z.zi $f$;

-- ===== 7. Cine: șeful secției hotărăște; conducerea vede. Restul secției lucrează din „Fabrica” =====
create function horeca.lab_drept(p_sectie text) returns text language sql stable security definer set search_path to '' as $f$
  select case when not public.is_member() then null when p_sectie <> 'depozit' and 'SP' in (select public.my_roles()) and p_sectie = any (public.cmd_sectiile_mele()) then 'sef' when public.my_role() = 'GM' and p_sectie <> 'depozit' then 'vede' end $f$;
create function horeca.lab_sef(p_sectie text) returns void language plpgsql stable security definer set search_path to '' as $f$ begin if horeca.lab_drept(p_sectie) is distinct from 'sef' then raise exception 'Planul îl hotărăște șeful secției.' using errcode = '42501'; end if; end $f$;
create function public.lab_sectii() returns jsonb language sql stable security definer set search_path to '' as $f$
  select coalesce(jsonb_agg(jsonb_build_object('id', s.cod, 'nume', s.nume, 'drept', horeca.lab_drept(s.cod)) order by s.position), '[]') from public.cmd_sectii s where horeca.lab_drept(s.cod) is not null $f$;

create function public.lab_ecran(p_sectie text, p_zi date default null) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare d text := horeca.lab_drept(p_sectie); azi date := public.fabrica_zi(p_sectie); z date; o uuid := public.cmag_org();
begin
  if d is null then raise exception 'Planul este pentru șeful secției.' using errcode = '42501'; end if;
  z := coalesce(p_zi, (select min(l.zi) from horeca.lab_linii(p_sectie, azi + 1, azi + 7) l), azi + 1);
  if z not between azi and azi + 14 then raise exception 'Planul se face pentru cel mult două săptămâni înainte.'; end if;
  return jsonb_build_object('sectie', p_sectie, 'nume', (select nume from public.cmd_sectii where cod = p_sectie), 'azi', azi, 'zi', z, 'drept', d,
    'zile', (select coalesce(jsonb_agg(distinct l.zi), '[]') from horeca.lab_linii(p_sectie, azi, azi + 7) l), 'plan', horeca.lab_plan(p_sectie, z),
    'livrari', (select v.zile from public.recom_livrari v where v.sectie = p_sectie), 'maxime', (select coalesce(jsonb_object_agg(k.unitate, k.maxim_pe_zi), '{}') from public.capacitate_sectie k where k.organization_id = o and k.sectie = p_sectie),
    'fara_minim', (select count(*) from horeca.lab_linii(p_sectie, z, z) l where l.fel = 'magazin' and l.mutabil is null and l.livrare = l.zi),
    'proceduri', (select coalesce(jsonb_agg(to_jsonb(p) - 'organization_id' - 'activ' - 'sarcina_id' - 'sectie' order by p.nume), '[]') from public.lab_proceduri p where p.organization_id = o and p.sectie = p_sectie and p.activ),
    'produse', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'nume', c.nume, 'unitate', c.unitate) order by c.position, c.nume), '[]') from public.cmd_produse c where c.sectie = p_sectie and c.activ));
end $f$;

-- ===== 8. Ce apasă șeful =====
create function horeca.lab_sarja(p_sectie text, p_zi date, p_cheie text) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare x jsonb := (select v from jsonb_array_elements(horeca.lab_plan(p_sectie, p_zi)->'sarje') v where v->>'cheie' = p_cheie);
begin if x is null then raise exception 'Șarja nu mai este în plan. Lista s-a schimbat.'; end if; return x; end $f$;
create function horeca.lab_motiv(p text) returns text language plpgsql immutable set search_path to '' as $f$ begin if length(trim(coalesce(p, ''))) < 3 then raise exception 'Scrie motivul.'; end if; return left(trim(p), 200); end $f$;

-- Răspunsul la conflicte: „am verificat, intră în plan” sau „nu se face”. Când stocul se știe insuficient sau bonul e deschis, motivul este obligatoriu.
create function public.lab_verificat(p_sectie text, p_zi date, p_ce jsonb, p_da boolean, p_motiv text default '') returns void language plpgsql security definer set search_path to '' as $f$
declare r jsonb; x jsonb; plan jsonb;
begin
  perform horeca.lab_sef(p_sectie); if p_da is null or coalesce(jsonb_array_length(p_ce), 0) = 0 then raise exception 'Alege șarjele.'; end if; plan := horeca.lab_plan(p_sectie, p_zi)->'sarje';
  for r in select * from jsonb_array_elements(p_ce) loop
    x := (select v from jsonb_array_elements(plan) v where v->>'cheie' = r->>'cheie');
    if x is null or (x->>'cantitate')::numeric is distinct from (r->>'cantitate')::numeric then raise exception 'Comenzile s-au schimbat între timp. Uită-te din nou.'; end if;
    if x->>'conflict' is null then continue; end if; if x->>'conflict' = 'tarzie' then raise exception '% e o comandă târzie: răspunde întâi în Comenzi.', x->>'produs'; end if;
    if x->>'conflict' <> 'necunoscut' or not p_da then perform horeca.lab_motiv(p_motiv); end if;
    if not p_da and (x->>'inceput')::boolean then raise exception '% este deja începută.', x->>'produs'; end if;
    perform horeca.lab_scrie(p_sectie, p_zi, 'verificat', x->>'cheie', (x->>'cantitate')::numeric, jsonb_build_object('da', p_da, 'conflict', x->>'conflict', 'motiv', x->>'motiv'), p_motiv); end loop;
  perform public.act(auth.uid(), (select space_id from public.cmd_sectii where cod = p_sectie), 'fabrica', case when p_da then 'a verificat materialul pentru ' else 'a scos din plan ' end || jsonb_array_length(p_ce) || case when jsonb_array_length(p_ce) = 1 then ' șarjă, ' else ' șarje, ' end || public.cmd_zi_text(p_zi), '#/planificator?s=' || p_sectie || '&zi=' || p_zi);
end $f$;

create function public.lab_ordoneaza(p_sectie text, p_zi date, p_cheie text, p_loc text, p_motiv text) returns void language plpgsql security definer set search_path to '' as $f$
declare x jsonb; m text := horeca.lab_motiv(p_motiv); n text;
begin
  perform horeca.lab_sef(p_sectie); if p_loc is null or p_loc not in ('prima','ultima','normal') then raise exception 'Alege locul.'; end if; x := horeca.lab_sarja(p_sectie, p_zi, p_cheie);
  if (x->>'inceput')::boolean then raise exception 'Șarja este deja începută.'; end if;
  if p_loc = 'ultima' then n := (select string_agg(distinct v->>'produs', ', ') from jsonb_array_elements(horeca.lab_plan(p_sectie, p_zi)->'sarje') v join horeca.lab_depinde(p_sectie) d on d.produs_id = (v->>'produs_id')::bigint and d.de = (x->>'produs_id')::bigint); if n is not null then raise exception 'Nu poate fi ultima: % are nevoie de ea.', n; end if; end if;
  perform horeca.lab_scrie(p_sectie, p_zi, 'ordine', p_cheie, (x->>'cantitate')::numeric, jsonb_build_object('loc', p_loc), m);
end $f$;

-- Mutarea, propusă sau aleasă. Mai devreme: orice comandă. Mai târziu: numai magazinele, numai cât rămâne peste minimul de vitrină. Comanda B2B nu trece niciodată de ziua ei.
create function public.lab_muta(p_sectie text, p_zi date, p_linii jsonb, p_in date, p_motiv text, p_propusa boolean default false) returns void language plpgsql security definer set search_path to '' as $f$
declare r jsonb; l record; m text := case when p_propusa then 'propunere acceptată: peste capacitate' else horeca.lab_motiv(p_motiv) end; n text; q numeric; t text; txt text;
begin
  perform horeca.lab_sef(p_sectie); perform pg_advisory_xact_lock(hashtext('lab_muta:' || p_sectie)); if p_in is null or p_in = p_zi or p_in < public.fabrica_zi(p_sectie) or p_in > p_zi + 14 then raise exception 'Alege altă zi.'; end if; if coalesce(jsonb_array_length(p_linii), 0) = 0 then raise exception 'Alege ce muți.'; end if;
  if p_propusa then   -- se acceptă exact ce s-a propus, dacă propunerea este încă aceeași
    if not exists (select 1 from jsonb_array_elements(horeca.lab_plan(p_sectie, p_zi)->'capacitate') c where (c->'propunere'->>'in_zi')::date = p_in and (select jsonb_agg(jsonb_build_object('linie', (y->>'linie')::bigint, 'cantitate', (y->>'cantitate')::numeric) order by (y->>'linie')::bigint) from jsonb_array_elements(c->'propunere'->'linii') y)
        = (select jsonb_agg(jsonb_build_object('linie', (y->>'linie')::bigint, 'cantitate', (y->>'cantitate')::numeric) order by (y->>'linie')::bigint) from jsonb_array_elements(p_linii) y)) then raise exception 'Propunerea s-a schimbat între timp. Uită-te din nou.'; end if; end if;
  for r in select * from jsonb_array_elements(p_linii) loop
    q := (r->>'cantitate')::numeric; select * into l from horeca.lab_linii(p_sectie, p_zi, p_zi) x where x.linie_id = (r->>'linie')::bigint and x.livrare = p_zi; if not found or q is null or q <= 0 or q > l.cantitate then raise exception 'Comanda s-a schimbat între timp. Uită-te din nou.'; end if;
    if l.inceput or exists (select 1 from public.prod_realizat p where p.zi = p_zi and p.sectie = p_sectie and p.produs_nume = l.produs and p.anulat_la is null) then raise exception '% este deja început. Nu se mai mută.', l.produs; end if;
    if p_in > p_zi then
      if l.fel <> 'magazin' then raise exception '% are client: se poate face numai mai devreme.', l.produs; end if;
      if l.mutabil is null then raise exception 'La % nu știm minimul de vitrină, deci nu se mută mai târziu.', l.produs; end if;
      if q > l.mutabil then raise exception 'La % se pot muta cel mult % %, altfel vitrina scade sub minim.', l.produs, replace(trim_scale(l.mutabil)::text, '.', ','), l.unitate; end if;
      if not horeca.lab_livreaza(p_sectie, p_in) then raise exception 'În ziua aleasă secția nu livrează.'; end if;
      n := (select string_agg(distinct x.produs, ', ') from horeca.lab_linii(p_sectie, p_zi, p_in - 1) x join horeca.lab_depinde(p_sectie) d on d.produs_id = x.produs_id and d.de = l.produs_id); if n is not null then raise exception '% are nevoie de % înainte de ziua aleasă.', n, l.produs; end if;
    else n := (select string_agg(distinct x.produs, ', ') from horeca.lab_linii(p_sectie, p_in + 1, p_zi) x join horeca.lab_depinde(p_sectie) d on d.produs_id = l.produs_id and d.de = x.produs_id); if n is not null then raise exception 'Întâi trebuie făcut: %.', n; end if; end if;
    insert into public.lab_mutari (organization_id, linie_id, din, in_zi, cantitate, motiv, propusa) values (public.cmag_org(), l.linie_id, p_zi, p_in, q, m, p_propusa);
    perform horeca.lab_scrie(p_sectie, p_zi, 'mutare', l.linie_id::text, q, jsonb_build_object('in_zi', p_in, 'propusa', p_propusa, 'produs', l.produs), m);
    -- magazinul află ce vine mai târziu decât a cerut
    if p_in > p_zi then t := 'Vine mai târziu: ' || l.produs; txt := replace(trim_scale(q)::text, '.', ',') || ' ' || l.unitate || ' din comanda pentru ' || public.cmd_zi_text(p_zi) || ' vin ' || public.cmd_zi_text(p_in) || '. Minimul de vitrină rămâne acoperit.';
      insert into public.notifications (user_id, kind, title, body, url) select u.user_id, 'important', t, txt, '#/comenzi?zi=' || p_zi || '&c=' || l.comanda_id from public.cmd_comenzi c join public.profile_spaces u on u.space_id = c.space_id join public.profiles f on f.user_id = u.user_id and f.active where c.id = l.comanda_id and 'RL' in (select public.rolurile_omului(u.user_id)); end if;
    perform public.act(auth.uid(), (select space_id from public.cmd_sectii where cod = p_sectie), 'fabrica', 'a mutat ' || replace(trim_scale(q)::text, '.', ',') || ' ' || l.unitate || ' ' || l.produs || ' de ' || public.cmd_zi_text(p_zi) || ' pe ' || public.cmd_zi_text(p_in), '#/planificator?s=' || p_sectie || '&zi=' || p_zi); end loop;
end $f$;
create function public.lab_muta_inapoi(p_id bigint) returns void language plpgsql security definer set search_path to '' as $f$
declare m public.lab_mutari; k public.cmd_linii;
begin
  select * into m from public.lab_mutari where id = p_id and anulat_la is null for update; if not found then return; end if; select * into k from public.cmd_linii where id = m.linie_id; perform horeca.lab_sef(k.sectie);
  if least(m.din, m.in_zi) < public.fabrica_zi(k.sectie) or exists (select 1 from public.prod_realizat p where p.zi in (m.din, m.in_zi) and p.sectie = k.sectie and p.produs_nume = k.produs_nume and p.anulat_la is null) then raise exception '% este deja început. Mutarea rămâne.', k.produs_nume; end if;
  update public.lab_mutari set anulat_la = now() where id = m.id; perform horeca.lab_scrie(k.sectie, m.din, 'mutare_inapoi', m.linie_id::text, m.cantitate, jsonb_build_object('in_zi', m.in_zi, 'produs', k.produs_nume), '');
  if m.in_zi > m.din then insert into public.notifications (user_id, kind, title, body, url) select u.user_id, 'important', 'Vine la timp: ' || k.produs_nume, 'Mutarea pe ' || public.cmd_zi_text(m.in_zi) || ' s-a anulat. Vine tot ' || public.cmd_zi_text(m.din) || '.', '#/comenzi?zi=' || m.din || '&c=' || k.comanda_id
    from public.cmd_comenzi c join public.profile_spaces u on u.space_id = c.space_id join public.profiles f on f.user_id = u.user_id and f.active where c.id = k.comanda_id and 'RL' in (select public.rolurile_omului(u.user_id)); end if;
  perform public.act(auth.uid(), (select space_id from public.cmd_sectii where cod = k.sectie), 'fabrica', 'a anulat mutarea: ' || k.produs_nume, '#/planificator?s=' || k.sectie || '&zi=' || m.din);
end $f$;
-- Peste capacitate și rămâne așa: numai cu motiv, pentru cât s-a văzut.
create function public.lab_peste(p_sectie text, p_zi date, p_unitate text, p_cerut numeric, p_motiv text) returns void language plpgsql security definer set search_path to '' as $f$
begin
  perform horeca.lab_sef(p_sectie); if not exists (select 1 from jsonb_array_elements(horeca.lab_plan(p_sectie, p_zi)->'capacitate') c where c->>'unitate' = p_unitate and (c->>'cerut')::numeric = p_cerut and c->>'peste' is not null) then raise exception 'Comenzile s-au schimbat între timp. Uită-te din nou.'; end if;
  perform horeca.lab_scrie(p_sectie, p_zi, 'peste', p_unitate, p_cerut, null, horeca.lab_motiv(p_motiv));
  perform public.act(auth.uid(), (select space_id from public.cmd_sectii where cod = p_sectie), 'fabrica', 'lasă planul peste capacitate, ' || public.cmd_zi_text(p_zi) || ': ' || left(trim(p_motiv), 120), '#/planificator?s=' || p_sectie || '&zi=' || p_zi);
end $f$;

create function public.lab_accepta(p_sectie text, p_zi date, p_amprenta text) returns void language plpgsql security definer set search_path to '' as $f$
declare p jsonb; o jsonb; n int;
begin
  perform horeca.lab_sef(p_sectie); perform pg_advisory_xact_lock(hashtext('lab_accepta:' || p_sectie || p_zi)); p := horeca.lab_plan(p_sectie, p_zi); if p->>'amprenta' is distinct from p_amprenta then raise exception 'Comenzile s-au schimbat între timp. Uită-te din nou.'; end if;
  if (p->'accept'->>'bun')::boolean then return; end if;   -- a doua apăsare
  if exists (select 1 from jsonb_array_elements(p->'sarje') x where x->>'conflict' not in ('tarzie') and x->>'raspuns' is null) then raise exception 'Mai sunt șarje fără răspuns.'; end if;
  if exists (select 1 from jsonb_array_elements(p->'capacitate') c where c->>'peste' is not null and not (c->>'lasat')::boolean) then raise exception 'Planul este peste capacitate. Mută ceva sau scrie de ce rămâne așa.'; end if;
  select jsonb_agg((x.v->>'produs') || '|' || (x.v->>'unitate') order by x.nr), count(*) into o, n from jsonb_array_elements(p->'sarje') with ordinality x(v, nr) where x.v->>'conflict' is null or x.v->>'raspuns' = 'true'; if n = 0 then raise exception 'Nu este nicio șarjă în plan.'; end if;
  perform horeca.lab_scrie(p_sectie, p_zi, 'accept', '', n, jsonb_build_object('amprenta', p_amprenta, 'ordine', o, 'sarje', p->'sarje', 'capacitate', p->'capacitate'), '');
  perform public.act(auth.uid(), (select space_id from public.cmd_sectii where cod = p_sectie), 'fabrica', 'a acceptat planul de ' || public.cmd_zi_text(p_zi), '#/planificator?s=' || p_sectie || '&zi=' || p_zi);
  perform public.cmd_anunta_sectii(array[p_sectie], 'Planul de ' || public.cmd_zi_text(p_zi) || ' este gata', 'Începe cu ' || split_part(o->>0, '|', 1) || '.', '#/fabrica?sectie=' || p_sectie || '&t=plan');
end $f$;

create function public.lab_capacitate(p_sectie text, p_unitate text, p_maxim numeric) returns void language plpgsql security definer set search_path to '' as $f$
begin
  perform horeca.lab_sef(p_sectie); if p_maxim is null or p_maxim <= 0 or p_maxim > 99999 then raise exception 'Scrie cât poate secția într-o zi.'; end if; if p_unitate is null or p_unitate not in ('buc','kg','g','tavă','l') then raise exception 'Alege unitatea.'; end if;
  insert into public.capacitate_sectie as c (organization_id, sectie, unitate, maxim_pe_zi, declarat_de, declarat_la) values (public.cmag_org(), p_sectie, p_unitate, p_maxim, auth.uid(), now()) on conflict (organization_id, sectie, unitate) do update set maxim_pe_zi = excluded.maxim_pe_zi, declarat_de = excluded.declarat_de, declarat_la = excluded.declarat_la;
  perform horeca.lab_scrie(p_sectie, null, 'capacitate', p_unitate, p_maxim, null, ''); perform public.act(auth.uid(), (select space_id from public.cmd_sectii where cod = p_sectie), 'fabrica', 'a declarat capacitatea: ' || replace(trim_scale(p_maxim)::text, '.', ',') || ' ' || p_unitate || ' pe zi', '#/planificator?s=' || p_sectie);
end $f$;

create function public.lab_procedura_noua(p_sectie text, p_nume text) returns bigint language plpgsql security definer set search_path to '' as $f$
declare n bigint; begin
  perform horeca.lab_sef(p_sectie); if length(trim(coalesce(p_nume, ''))) < 3 then raise exception 'Scrie numele procedurii.'; end if;
  insert into public.lab_proceduri (organization_id, sectie, nume) values (public.cmag_org(), p_sectie, left(trim(p_nume), 80)) on conflict (organization_id, sectie, nume) do update set activ = true returning id into n; perform horeca.lab_scrie(p_sectie, null, 'procedura', n::text, null, jsonb_build_object('nume', trim(p_nume)), ''); return n;
end $f$;
-- Un câmp odată. null = iar de stabilit.
create function public.lab_procedura_camp(p_id bigint, p_camp text, p_val jsonb) returns void language plpgsql security definer set search_path to '' as $f$
declare p public.lab_proceduri; v text := nullif(trim(p_val #>> '{}'), ''); a text[]; b bigint[]; gol boolean := p_val is null or p_val = 'null';
begin
  select * into p from public.lab_proceduri where id = p_id and organization_id = public.cmag_org() and activ for update; if not found then raise exception 'Procedura nu mai este în listă.'; end if; perform horeca.lab_sef(p.sectie);
  if p_camp in ('declansator','criteriu','statie','echipament') then if length(v) > 200 then raise exception 'Prea lung. Scrie pe scurt.'; end if; execute format('update public.lab_proceduri set %I = $1 where id = $2', p_camp) using v, p_id;
  elsif p_camp in ('minute','oameni') then if not gol and (v !~ '^\d{1,4}$' or v::int not between 1 and case p_camp when 'minute' then 2880 else 20 end) then raise exception 'Verifică numărul.'; end if; execute format('update public.lab_proceduri set %I = $1 where id = $2', p_camp) using v::int, p_id;
  elsif p_camp = 'pasi' then a := case when not gol then array(select left(trim(x), 200) from jsonb_array_elements_text(p_val) x where trim(x) <> '') end; if cardinality(a) > 10 then raise exception 'Cel mult 10 pași. Împarte procedura în două.'; end if; update public.lab_proceduri set pasi = nullif(a, '{}') where id = p_id;
  elsif p_camp = 'produse' then b := array(select distinct x::bigint from jsonb_array_elements_text(case when gol then '[]' else p_val end) x); if exists (select 1 from unnest(b) x where not exists (select 1 from public.cmd_produse c where c.id = x and c.sectie = p.sectie)) then raise exception 'Produsul nu este al secției.'; end if; update public.lab_proceduri set produse = b where id = p_id;
  elsif p_camp = 'dependente' then b := case when not gol then array(select distinct x::bigint from jsonb_array_elements_text(p_val) x) end;
    if exists (select 1 from unnest(b) x where not exists (select 1 from public.lab_proceduri q where q.id = x and q.organization_id = p.organization_id and q.activ)) then raise exception 'Procedura aleasă nu mai este în listă.'; end if;
    if p_id = any (b) or exists (with recursive t as (select unnest(b) id union select unnest(q.dependente) from t join public.lab_proceduri q on q.id = t.id) select 1 from t where id = p_id) then raise exception 'Cele două proceduri s-ar aștepta una pe alta.'; end if; update public.lab_proceduri set dependente = b where id = p_id;
  elsif p_camp = 'exceptie' then if not gol and p_val <> '{}' and (coalesce((p_val->>'peste')::numeric, 0) <= 0 or coalesce(p_val->>'unitate', '') not in ('kg','l','buc') or length(trim(coalesce(p_val->>'echipament', ''))) < 2) then raise exception 'Scrie cantitatea și echipamentul.'; end if; update public.lab_proceduri set exceptie = case when not gol then p_val end where id = p_id;
  else raise exception 'Câmp necunoscut.'; end if;
  perform horeca.lab_scrie(p.sectie, null, 'procedura', p_id::text, null, jsonb_build_object('camp', p_camp, 'vechi', to_jsonb(p)->p_camp, 'nou', p_val), '');
  if p_camp in ('dependente','produse','exceptie') or p_camp = 'criteriu' then perform public.act(auth.uid(), (select space_id from public.cmd_sectii where cod = p.sectie), 'fabrica', 'a completat procedura „' || p.nume || '”', '#/planificator?s=' || p.sectie || '&p=' || p_id, true); end if;
end $f$;

do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname in ('public','horeca') and (p.proname like 'lab\_%' or p.proname = 'incarcare_sectii') loop execute format('revoke all on function %s from public, anon, authenticated', f); end loop; end $$;
grant execute on function public.lab_sectii(), public.lab_ecran(text, date), public.lab_verificat(text, date, jsonb, boolean, text), public.lab_ordoneaza(text, date, text, text, text), public.lab_muta(text, date, jsonb, date, text, boolean), public.lab_muta_inapoi(bigint), public.lab_peste(text, date, text, numeric, text),
  public.lab_accepta(text, date, text), public.lab_capacitate(text, text, numeric), public.lab_procedura_noua(text, text), public.lab_procedura_camp(bigint, text, jsonb) to authenticated;
commit;
