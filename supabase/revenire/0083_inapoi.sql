-- Calea de revenire pentru 0083: planul secțiilor citește iar comanda zilnică, iar aceasta repornește. Nu șterge nimic: tabelele recom_* rămân, fără magazine pornite.
-- Întâi se pune la loc pagina dinainte. După prima comandă dată din ecranul nou, verifică întâi comenzile active, ca să nu se dubleze.
delete from public.recom_pornire;
create or replace function horeca.fabrica_plan(p_sectie text, p_zi date) returns table (produs text, unitate text, magazine numeric, clienti numeric, plan numeric, realizat numeric, stare text) language sql stable security definer set search_path to '' as $f$
  with x as (
    select m.produs_nume, m.unitate, coalesce(m.schimbat, m.aprobat, m.fix) mag, 0::numeric cl, null::numeric gata from public.cmag_linii m where m.zi = p_zi and m.sectie = p_sectie
    union all select k.produs_nume, k.unitate, 0, k.cantitate, case when to_jsonb(k)->>'gata_la' is not null then k.cantitate end from public.cmd_comenzi c join public.cmd_linii k on k.comanda_id = c.id and k.stare <> 'refuzata' where c.zi = p_zi and c.stare = 'trimisa' and k.sectie = p_sectie
      and (c.fel <> 'magazin' or not exists (select 1 from public.cmag_linii m where m.zi = p_zi and m.space_id = c.space_id))),
  p as (select produs_nume, unitate, sum(mag) mag, sum(cl) cl, sum(gata) gata from x group by 1, 2),
  r as (select produs_nume, unitate, sum(cantitate) q from public.prod_realizat where zi = p_zi and sectie = p_sectie and anulat_la is null group by 1, 2)
  select coalesce(p.produs_nume, r.produs_nume), coalesce(p.unitate, r.unitate), p.mag, p.cl, p.mag + p.cl, q.q,
    case when p.produs_nume is null then 'in_plus' when q.q is null then 'nescris' when q.q < p.mag + p.cl then 'sub_plan' else 'gata' end
  from p full join r on r.produs_nume = p.produs_nume and r.unitate = p.unitate cross join lateral (select case when num_nonnulls(r.q, p.gata) > 0 then coalesce(r.q, 0) + coalesce(p.gata, 0) end q) q where coalesce(p.mag + p.cl, q.q) > 0 $f$;
create or replace function horeca.gm_productie(p_org uuid, p_acum timestamptz default now()) returns jsonb language sql stable security definer set search_path to '' as $f$
  select coalesce(jsonb_agg(jsonb_build_object('nume', t.nume, 'unitate', t.unitate, 'plan', t.plan, 'realizat', t.realizat, 'stare', t.stare) order by t.ord, t.unitate), '[]') from (
    select s.position ord, s.nume, p.unitate, sum(p.plan) plan, sum(p.realizat) realizat,
      case when count(p.plan) = 0 or count(p.realizat) = 0 then 'gri' when bool_or(p.stare in ('sub_plan','nescris')) then 'galben' else 'verde' end stare
    from public.cmd_sectii s left join lateral horeca.fabrica_plan(s.cod, public.fabrica_zi(s.cod, p_acum)) p on true where s.cod <> 'depozit' and p_org = public.cmag_org() group by s.position, s.nume, p.unitate
    union all select 1000, 'Artizani, coacere', m.unitate, sum(coalesce(m.schimbat, m.aprobat, m.fix)), null, 'gri' from public.cmag_linii m   -- coacerea din magazine nu are încă Done, deci rămâne gri
      where m.zi = (p_acum at time zone 'Europe/Bucharest')::date and m.sectie = 'patiserie' and m.space_id in ('porumbescu','fructus') and p_org = public.cmag_org() group by m.unitate) t $f$;
do $$ declare d text := pg_get_functiondef('public.fabrica_ecran(text)'::regprocedure); begin
  if position('(not exists (select 1 from public.recom_pornire o where o.sectie = s.cod))' in d) = 0 then raise exception 'fabrica_ecran s-a schimbat.'; end if;
  execute replace(d, '(not exists (select 1 from public.recom_pornire o where o.sectie = s.cod))', '(select mod <> ''pornit'' from public.cmag_setari where id = 1)'); end $$;
update public.cmag_setari set mod = 'pornit', schimbat_la = now() where id = 1;
