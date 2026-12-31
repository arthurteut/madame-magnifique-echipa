-- 0085 · Vânzările din Gesto: ziua de azi, orele și pagina „Cifre” a conducerii; încasările nu se mai scriu de mână.
-- Cere 0066 (legătura Gesto) și 0071 (programul locațiilor). Gesto rămâne numai citit. Se aplică înainte de pagină și de noua formă a funcției Edge `gesto-vanzari`.
-- Datele scrise de mână până acum rămân în public.incasari_zi.
begin;

-- ===== 1. Ce s-a citit: orele zilei de azi și orele ultimelor 28 de zile încheiate =====
create table horeca.gesto_ore (
  organization_id uuid not null, locatie_id text not null, fel text not null check (fel in ('azi', 'perioada')),
  de_la date not null, pana_la date not null, ore jsonb not null default '[]', lei numeric(14,2), bonuri int,
  citit_la timestamptz, incercat_la timestamptz not null default now(),      -- citit_la gol = s-a încercat, nu s-a citit încă
  primary key (organization_id, locatie_id, fel), foreign key (organization_id, locatie_id) references horeca.locatii (organization_id, id) on delete cascade, check (pana_la >= de_la));
alter table horeca.gesto_ore enable row level security;
revoke all on horeca.gesto_ore from public, anon, authenticated;

-- Ce e de citit acum. „azi”: de la deschidere, cel mult o dată la 15 minute, până la o citire făcută la 30 de minute după închidere. „perioada”: o dată pe zi.
create function horeca.gv_ore_lipsa(p_org uuid, p_acum timestamptz default now()) returns table (locatie_id text, fel text, de_la date, pana_la date) language sql stable security definer set search_path to '' as $f$
  with l as (select l.id, z.z, z.z + 1 azi, g.stare, g.deschide, g.inchide, (p_acum at time zone o.fus_orar) acum, o.fus_orar
    from horeca.locatii l join horeca.organizations o on o.id = l.organization_id join horeca.surse_autoritare s on s.organization_id = l.organization_id and s.locatie_id = l.id and s.raport = 'vanzari_zi' and s.sursa = 'gesto'
    cross join lateral (select horeca.gv_zi_incheiata(p_org, l.id, p_acum) z) z left join lateral horeca.gm_program(p_org, l.id, z.z + 1) g on true
    where l.organization_id = p_org and l.activa and l.tip = 'magazin' and z.z is not null)
  select l.id, 'azi', l.azi, l.azi from l left join horeca.gesto_ore r on r.organization_id = p_org and r.locatie_id = l.id and r.fel = 'azi' and r.de_la = l.azi
  where l.stare is distinct from 'inchis' and l.acum >= l.azi + coalesce(l.deschide, '06:00') and (r.incercat_la is null or r.incercat_la <= p_acum - interval '14 minutes')
    and (r.citit_la is null or l.inchide is null or r.citit_la at time zone l.fus_orar < l.azi + l.inchide + interval '30 minutes')
  union all
  select l.id, 'perioada', l.z - 27, l.z from l left join horeca.gesto_ore r on r.organization_id = p_org and r.locatie_id = l.id and r.fel = 'perioada'
  where r.incercat_la is null or (r.pana_la < l.z or r.citit_la is null) and r.incercat_la <= p_acum - interval '14 minutes' $f$;

create function public.gv_ore_pune(p jsonb) returns boolean language plpgsql security definer set search_path to '' as $f$
declare o uuid := (p ->> 'organization_id')::uuid; x jsonb := p -> 'ore';
begin
  if not exists (select 1 from horeca.vanzari_auto_rulari where organization_id = o and id = (p ->> 'rulare')::bigint and sfarsit is null) then return false; end if;
  if jsonb_typeof(x) is distinct from 'array' or exists (select 1 from jsonb_array_elements(x) e where (e ->> 'h')::int not between 0 and 23 or (e ->> 'bonuri')::int < 0 or e ->> 'lei' is null)
     or (select count(*) <> count(distinct e ->> 'h') from jsonb_array_elements(x) e) then raise exception 'orele citite nu sunt întregi'; end if;
  update horeca.gesto_ore set ore = x, lei = (select coalesce(sum((e ->> 'lei')::numeric), 0) from jsonb_array_elements(x) e), bonuri = (select coalesce(sum((e ->> 'bonuri')::int), 0) from jsonb_array_elements(x) e), citit_la = clock_timestamp()
  where organization_id = o and locatie_id = p ->> 'locatie_id' and fel = p ->> 'fel' and de_la = (p ->> 'de_la')::date and pana_la = (p ->> 'pana_la')::date;
  return found;
end $f$;

-- ===== 2. Aceeași legătură, același program la 5 minute: pornește și când sunt ore de citit =====
create function pg_temp.schimba(f regproc, vechi text, nou text, cate int default 1) returns void language plpgsql as $f$
declare d text := pg_get_functiondef(f); n int := (length(d) - length(replace(d, vechi, ''))) / length(vechi);
begin
  if n <> cate then raise exception '%: locul de schimbat apare de % ori, trebuia de %: %', f, n, cate, left(vechi, 80); end if;
  execute replace(d, vechi, nou);
end $f$;
select pg_temp.schimba('public.gv_incepe', 'not exists (select 1 from horeca.gv_miscari_lipsa(p_org)) then', 'not exists (select 1 from horeca.gv_miscari_lipsa(p_org)) and not exists (select 1 from horeca.gv_ore_lipsa(p_org)) then');
select pg_temp.schimba('public.gv_incepe', 'declare g horeca.gesto_legatura; r bigint; z jsonb;', 'declare g horeca.gesto_legatura; r bigint; z jsonb; ore jsonb;');
-- încercarea se scrie la pornire: dacă Gesto nu răspunde, se reia peste un sfert de oră, nu la fiecare 5 minute
select pg_temp.schimba('public.gv_incepe', '  return jsonb_build_object(''stare'', ''lucreaza'',', $t$  with x as (select * from horeca.gv_ore_lipsa(p_org)), s as (insert into horeca.gesto_ore as t (organization_id, locatie_id, fel, de_la, pana_la) select p_org, x.locatie_id, x.fel, x.de_la, x.pana_la from x
    on conflict (organization_id, locatie_id, fel) do update set incercat_la = now(), de_la = excluded.de_la, pana_la = excluded.pana_la, ore = case when t.pana_la = excluded.pana_la then t.ore else '[]' end,
      lei = case when t.pana_la = excluded.pana_la then t.lei end, bonuri = case when t.pana_la = excluded.pana_la then t.bonuri end, citit_la = case when t.pana_la = excluded.pana_la then t.citit_la end returning 1)
  select jsonb_agg(to_jsonb(x)) into ore from x;
  return jsonb_build_object('stare', 'lucreaza', 'ore', coalesce(ore, '[]'),$t$);
select pg_temp.schimba('public.gv_la_ora', 'or exists (select 1 from horeca.gv_miscari_lipsa(g.organization_id)))', 'or exists (select 1 from horeca.gv_miscari_lipsa(g.organization_id)) or exists (select 1 from horeca.gv_ore_lipsa(g.organization_id)))');

-- ===== 3. O singură sursă pentru încasări: Gesto, iar unde Gesto nu are ziua, ce s-a scris atunci de mână =====
-- final = ziua este întreagă. Azi este finală abia după o citire făcută după închidere. O zi închisă sau necitită nu are rând, deci nu devine zero.
create view horeca.v_incasari as
  with g as (select l.portal_space_id space_id, j.zi, j.stare, coalesce((i.raport_validare #>> '{diferenta,total_gesto_cu_tva}')::numeric, i.total_control) lei, (i.raport_validare #>> '{statistici,bonuri_gesto}')::int bonuri, j.verificat_la
    from horeca.vanzari_auto_zile j join horeca.locatii l on l.organization_id = j.organization_id and l.id = j.locatie_id and l.tip = 'magazin' and l.portal_space_id is not null
    left join horeca.importuri i on i.organization_id = j.organization_id and i.id = j.import_id where j.stare in ('incarcata', 'fara_vanzare')),
  a as (select l.portal_space_id space_id, r.de_la zi, r.lei, r.bonuri, r.citit_la, coalesce((r.citit_la at time zone o.fus_orar) >= r.de_la + p.inchide, false) final
    from horeca.gesto_ore r join horeca.locatii l on l.organization_id = r.organization_id and l.id = r.locatie_id and l.portal_space_id is not null join horeca.organizations o on o.id = r.organization_id
    left join lateral horeca.gm_program(r.organization_id, r.locatie_id, r.de_la) p on true
    where r.fel = 'azi' and r.citit_la is not null and not exists (select 1 from g where g.space_id = l.portal_space_id and g.zi = r.de_la))
  select space_id, zi, lei incasari, bonuri, 'gesto' sursa, verificat_la la, true final from g where stare = 'incarcata'
  union all select space_id, zi, lei, bonuri, 'gesto', citit_la, final from a
  union all select m.space_id, m.zi, m.incasari, m.bonuri, 'mana', m.scris_la, true from public.incasari_zi m
    where not exists (select 1 from g where g.space_id = m.space_id and g.zi = m.zi) and not exists (select 1 from a where a.space_id = m.space_id and a.zi = m.zi);
create view horeca.v_incasari_incheiate as select * from horeca.v_incasari where final;
revoke all on horeca.v_incasari, horeca.v_incasari_incheiate from public, anon, authenticated;

create or replace function public.incasari_j(p_space text, p_zi date) returns jsonb language sql stable security definer set search_path = public as $f$
  select jsonb_build_object('zi', i.zi, 'incasari', i.incasari, 'bonuri', i.bonuri, 'medie', case when i.bonuri > 0 then round(i.incasari / i.bonuri, 2) end, 'nota', '',
    'de', case i.sursa when 'gesto' then 'Gesto' else (select public.nume_om(m.scris_de) from public.incasari_zi m where m.space_id = p_space and m.zi = p_zi) end, 'la', i.la, 'sursa', i.sursa, 'final', i.final)
  from horeca.v_incasari i where i.space_id = p_space and i.zi = p_zi $f$;
-- Magazinul era închis după program? (pentru bilanț: „închis azi”, nu „nu știm”)
create function public.loc_inchis(p_space text, p_zi date) returns boolean language sql stable security definer set search_path to '' as $f$
  select coalesce(bool_or(p.stare = 'inchis'), false) from horeca.locatii l join horeca.organizations o on o.id = l.organization_id and o.activa cross join lateral horeca.gm_program(l.organization_id, l.id, p_zi) p where l.portal_space_id = p_space and l.activa $f$;

-- Bilanțul de la 21:30: cifra vine cu ora citirii cât timp ziua nu e întreagă; fără citire spune „nu știm”.
select pg_temp.schimba('public.bilant_text', '(l -> ''incasari'' ->> ''bonuri'') || '' bonuri''', '(l -> ''incasari'' ->> ''bonuri'') || '' bonuri'' || case when l -> ''incasari'' ->> ''final'' = ''false'' then '' la '' || to_char((l -> ''incasari'' ->> ''la'')::timestamptz at time zone ''Europe/Bucharest'', ''HH24:MI'') else '''' end');
select pg_temp.schimba('public.bilant_text', '''încasări nescrise''', 'case when public.loc_inchis(l ->> ''id'', (d ->> ''zi'')::date) then ''închis'' else ''încasări: nu știm, Gesto nu a fost citit'' end');
-- rezumatul de la 21:00 nu mai cere încasări: nimeni nu are ce scrie
do $$ begin if to_regproc('public.rezumat_linii') is not null then perform pg_temp.schimba('public.rezumat_linii', ''' · încasări nescrise''', ''''''); end if; end $$;   -- funcția vine din agenti-horeca
select pg_temp.schimba('public.tablou_bord', 'public.incasari_zi i', 'horeca.v_incasari i', 3);
select pg_temp.schimba('public.tablou_luni', 'public.incasari_zi i', 'horeca.v_incasari_incheiate i', 3);

-- ===== 4. Punctele: nimeni nu mai pierde ceva pentru încasări nescrise =====
-- Vânzările din cupă se compară numai pe zile întregi. „Execuția” nu mai numără zilele cu încasări scrise.
select pg_temp.schimba('public.cupa_scor', 'case when inc_t > 0 then 100.0 * inc_f / inc_t end', 'null::numeric');
select pg_temp.schimba('public.cupa_scor', '''incasari_zile'', inc_f, ''incasari_toate'', inc_t', '''incasari_zile'', null, ''incasari_toate'', null');
select pg_temp.schimba('public.cupa_scor', 'from public.incasari_zi i
    join lateral', 'from horeca.v_incasari_incheiate i
    join lateral');
select pg_temp.schimba('public.cupa_scor', 'from public.incasari_zi x', 'from horeca.v_incasari_incheiate x');
-- „Ziua mea”: pasul iese de la ziua aplicării înainte; zilele trecute rămân cum au fost socotite.
do $$ begin perform pg_temp.schimba('public.ziua_omului', 'if (t.closes or rl) and exists', format('if p_zi < %L::date and (t.closes or rl) and exists', (now() at time zone 'Europe/Bucharest')::date)); end $$;
update public.agenda_sarcini set activ = false where auto = 'incasari';

-- Scrierea de mână se închide pentru toți; citirea și datele vechi rămân.
create or replace function public.incasari_pune(p_space text, p_zi date, p_incasari numeric, p_bonuri int, p_nota text default '') returns void language plpgsql security definer set search_path = public as $f$
begin raise exception 'Încasările vin acum singure din Gesto. Nu mai trebuie scrise.'; end $f$;
select pg_temp.schimba('public.zi_locatie', '''pot_incasari'', p_zi <= azi and (p_zi >= azi - 1 or public.vede_echipa())', '''pot_incasari'', false');

-- ===== 5. „Cifre”, numai pentru conducere =====
-- Fiecare magazin și totalul: azi, ieri, ultimele 7 zile, orele și produsele. Totalul spune din câte magazine este făcut. Ce lipsește rămâne gol, cu starea lui.
create function horeca.cifre_gesto_la(p_org uuid, p_acum timestamptz) returns jsonb language sql stable security definer set search_path to '' as $f$
with p as (select (p_acum at time zone o.fus_orar)::date ieri_azi, o.fus_orar from horeca.organizations o where o.id = p_org),
m as (select l.id, l.nume, l.portal_space_id space_id, horeca.gv_zi_incheiata(p_org, l.id, p_acum) + 1 azi from horeca.locatii l
  where l.organization_id = p_org and l.activa and l.tip = 'magazin' and exists (select 1 from horeca.surse_autoritare s where s.organization_id = p_org and s.locatie_id = l.id and s.raport = 'vanzari_zi' and s.sursa = 'gesto')),
z as (select m.id, m.azi - n zi, n, v.incasari lei, v.bonuri, v.la, case when v.final then 'intreaga' when v.zi is not null then 'pana_acum' when coalesce(g.stare = 'inchis', false) or j.stare = 'fara_vanzare' then 'inchis' else 'lipsa' end stare
  from m cross join generate_series(0, 7) n left join horeca.v_incasari v on v.space_id = m.space_id and v.zi = m.azi - n and v.sursa = 'gesto'
  left join horeca.vanzari_auto_zile j on j.organization_id = p_org and j.locatie_id = m.id and j.zi = m.azi - n left join lateral horeca.gm_program(p_org, m.id, m.azi - n) g on true),
-- grupele: fiecare magazin și „toate”
gr as (select m.id grup, m.id, m.nume, false tot from m union all select 'toate', m.id, 'Toate magazinele', true from m),
zg as (select gr.grup, z.zi, z.n, sum(z.lei) lei, sum(z.bonuri) bonuri, case when sum(z.bonuri) > 0 and count(z.lei) = count(z.bonuri) then round(sum(z.lei) / sum(z.bonuri), 2) end medie, min(z.la) la, count(z.lei) cu, count(*) filter (where z.stare <> 'inchis') deschise,
    case when bool_and(z.stare = 'inchis') then 'inchis' when count(z.lei) = 0 then 'lipsa' when bool_or(z.stare = 'pana_acum') then 'pana_acum' else 'intreaga' end stare from gr join z on z.id = gr.id group by 1, 2, 3),
og as (select gr.grup, r.fel, (e ->> 'h')::int h, sum((e ->> 'lei')::numeric) lei, sum((e ->> 'bonuri')::int) bonuri from gr join m on m.id = gr.id
    join horeca.gesto_ore r on r.organization_id = p_org and r.locatie_id = gr.id and r.citit_la is not null and (r.fel = 'azi' and r.de_la = m.azi or r.fel = 'perioada' and r.pana_la >= m.azi - 2) cross join jsonb_array_elements(r.ore) e group by 1, 2, 3),
oi as (select gr.grup, r.fel, min(r.de_la) de_la, max(r.pana_la) pana_la, count(*) magazine from gr join m on m.id = gr.id join horeca.gesto_ore r on r.organization_id = p_org and r.locatie_id = gr.id and r.citit_la is not null and (r.fel = 'azi' and r.de_la = m.azi or r.fel = 'perioada' and r.pana_la >= m.azi - 2) group by 1, 2),
t as (select gr.grup, v.cod_sursa, (array_agg(v.denumire_sursa order by v.data_business desc))[1] nume, sum(v.cantitate) cant, sum(v.valoare_cu_tva) lei from gr join m on m.id = gr.id
    join horeca.vanzari v on v.organization_id = p_org and v.locatie_id = gr.id and v.data_business between m.azi - 7 and m.azi - 1 and v.tip_linie in ('vanzare', 'retur') and coalesce(v.categorie_sursa, '') <> 'Avans' group by 1, 2),
tr as (select t.*, row_number() over (partition by grup order by lei desc, nume) nr from t where lei > 0),
-- ce scriseseră magazinele de mână, unde nu se potrivește cu Gesto
df as (select gr.grup, m.nume, h.zi, h.incasari scris, v.incasari gesto, h.bonuri bonuri_scrise, v.bonuri bonuri_gesto from gr join m on m.id = gr.id join public.incasari_zi h on h.space_id = m.space_id and h.zi between m.azi - 30 and m.azi - 1
    join horeca.v_incasari v on v.space_id = m.space_id and v.zi = h.zi and v.sursa = 'gesto' and v.final where abs(h.incasari - v.incasari) >= 1 or h.bonuri <> v.bonuri)
select jsonb_build_object('acum', p_acum, 'azi', (select max(azi) from m), 'magazine', (select count(*) from m), 'grupe', coalesce((select jsonb_agg(jsonb_build_object('id', q.grup, 'nume', q.nume,
    'zile', (select jsonb_agg(jsonb_build_object('zi', zi, 'lei', lei, 'bonuri', bonuri, 'medie', medie, 'la', la, 'cu', cu, 'deschise', deschise, 'stare', stare) order by n) from zg where zg.grup = q.grup),
    'sapte', (select jsonb_build_object('lei', sum(lei), 'bonuri', sum(bonuri), 'zile', count(*) filter (where stare in ('intreaga', 'pana_acum')), 'lipsa', count(*) filter (where stare = 'lipsa' or cu < deschise)) from zg where zg.grup = q.grup and n > 0),
    'ore', (select jsonb_object_agg(oi.fel, jsonb_build_object('de_la', oi.de_la, 'pana_la', oi.pana_la, 'magazine', oi.magazine, 'ore', (select coalesce(jsonb_agg(jsonb_build_object('h', h, 'lei', lei, 'bonuri', bonuri) order by h), '[]') from og where og.grup = q.grup and og.fel = oi.fel))) from oi where oi.grup = q.grup),
    'produse', (select coalesce(jsonb_agg(jsonb_build_object('nume', nume, 'cant', cant, 'lei', lei) order by nr), '[]') from tr where tr.grup = q.grup and nr <= 10),
    'diferente', (select coalesce(jsonb_agg(jsonb_build_object('nume', nume, 'zi', zi, 'scris', scris, 'gesto', gesto, 'bonuri_scrise', bonuri_scrise, 'bonuri_gesto', bonuri_gesto) order by zi desc, nume), '[]') from df where df.grup = q.grup)) order by q.tot desc, q.nume)
  from (select distinct grup, nume, tot from gr) q), '[]')) $f$;
create function public.cifre_gesto() returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare o uuid := horeca.cifre_org();
begin
  if o is null or horeca.pnl_drept(o) is distinct from 'complet' then raise exception 'Pagina este numai pentru conducere.' using errcode = '42501'; end if;
  return horeca.cifre_gesto_la(o, now());
end $f$;

revoke all on function horeca.gv_ore_lipsa(uuid, timestamptz), public.gv_ore_pune(jsonb), public.loc_inchis(text, date), horeca.cifre_gesto_la(uuid, timestamptz), public.cifre_gesto(), public.incasari_j(text, date) from public, anon, authenticated;
grant execute on function public.gv_ore_pune(jsonb) to service_role;
grant execute on function public.cifre_gesto() to authenticated;
commit;
