-- Întoarcerea la dinainte de 0099. Întâi pagina (git revert pe main), apoi acest fișier. Comenzile, planul din „Fabrica” și capacitatea declarată rămân; se pierd mutările, ordinea acceptată, procedurile de laborator și istoricul lor.
begin;
-- Funcțiile dinainte: aceleași înlocuiri ca în 0099, în sens invers.
do $$ declare d text; n text; x record; begin
  for x in select * from (values
    ('horeca.fabrica_plan(text,date)', 'and k.sectie = p_sectie),', 'and k.sectie = p_sectie
    union all select k.produs_nume, k.unitate, case when c.fel = ''magazin'' then v.q else 0 end, case when c.fel = ''magazin'' then 0 else v.q end, null from horeca.lab_mutari_bune m join horeca.b2b_plan_linii k on k.id = m.linie_id and k.sectie = p_sectie and k.gata_la is null join public.cmd_comenzi c on c.id = k.comanda_id cross join lateral (values (m.din, -m.cantitate), (m.in_zi, m.cantitate)) v(zi, q) where v.zi = p_zi),'),
    ('public.fabrica_ecran(text)', 'order by p.stare = ''gata'', p.produs)', 'order by p.stare = ''gata'', horeca.lab_ordine(s.cod, z, p.produs, p.unitate), p.produs)')) v(f, vechi, nou) loop
    d := pg_get_functiondef(x.f::regprocedure); n := replace(d, x.nou, x.vechi); if n = d then raise exception '% s-a schimbat; verifică de mână.', x.f; end if; execute n; end loop; end $$;
-- Încărcarea secțiilor, exact ca în 0073.
create or replace function horeca.incarcare_sectii(p_de date, p_pana date) returns table (zi date, sectie text, nume text, unitate text, obisnuit numeric, zile_in_medie int, b2b numeric, maxim numeric, stare text) language sql stable security definer set search_path to '' as $f$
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
do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname in ('horeca','public') and p.proname like 'lab\_%' and p.proname not in ('lab_jurnal_fix','lab_ultima') loop execute format('drop function %s', f); end loop; end $$;
drop function horeca.lab_ultima(text, date, text, text);
drop view horeca.lab_mutari_bune;
drop table public.lab_mutari; drop table public.lab_jurnal; drop function public.lab_jurnal_fix(); drop table public.lab_proceduri;
alter table public.capacitate_sectie drop column declarat_de, drop column declarat_la;
commit;
