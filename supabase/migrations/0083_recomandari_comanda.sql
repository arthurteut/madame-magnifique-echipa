-- DRAFT, NEVERIFICAT. Prognoza și recomandarea de comandă pentru magazine. Nu se aplică pe live fără acordul patronului.
-- RL decide (aprobă, modifică, respinge); GM vede. Ce nu are sursă rămâne null și se scrie „de_stabilit”, niciodată 0.
-- 2–3 comenzi pe săptămână, fiecare pentru zilele până la livrarea următoare; nu zilnic la 19:00.
-- Nu atinge comanda fixă și nu trimite nimic la producție: legătura cu cmag se face după ce se confirmă graficul de livrare.

create table public.recom_setari (
  id int primary key default 1 check (id = 1), pornit boolean not null default false,          -- oprit: vede numai GM
  p_zi numeric not null default 50, p_trend numeric not null default 20, p_wow numeric not null default 15, p_yoy numeric not null default 10, p_meteo numeric not null default 5,
  yoy_de date not null default '2027-06-18',           -- Gesto are vânzări pe produs din 18.06.2026: abia de atunci există un an întreg de comparat
  buffer_sugerat numeric not null default 0.15 check (buffer_sugerat between 0 and 1),        -- numai sugestie pe ecran, nu intră singur în calcul
  tinta numeric not null default 0.85 check (tinta between 0 and 1));
insert into public.recom_setari default values;
-- Zilele în care se livrează fiecărui magazin (1 = luni). Fără rând: de_stabilit, iar RL alege pe ecran livrarea următoare.
create table public.recom_livrari (space_id text primary key references public.spaces(id) on delete cascade, zile int[] not null check (zile <@ array[1,2,3,4,5,6,7] and cardinality(zile) > 0));
-- Prognoza Gesto, numai pentru confruntare. Cine o citește o pune aici; nu intră în calcul.
create table public.recom_gesto (space_id text not null references public.spaces(id) on delete cascade, produs_id bigint not null references public.cmd_produse(id) on delete cascade, zi date not null, cantitate numeric not null, citit_la timestamptz not null default now(), primary key (space_id, produs_id, zi));
-- Ce completează RL când sursa lipsește. Aici 0 este un 0 scris de om; un câmp gol rămâne de_stabilit.
create table public.recom_completari (space_id text not null references public.spaces(id) on delete cascade, de_la date not null, produs_id bigint not null references public.cmd_produse(id) on delete cascade,
  stoc numeric check (stoc >= 0), tranzit numeric check (tranzit >= 0), scris_de uuid references public.profiles(user_id) on delete set null, scris_la timestamptz not null default now(), primary key (space_id, de_la, produs_id));
-- Bufferul: numai când îl adaugă RL, cu procent sau cantitate și cu motiv. Fără rând = NU, adică 0.
create table public.recom_buffer (space_id text not null references public.spaces(id) on delete cascade, de_la date not null, produs_id bigint not null references public.cmd_produse(id) on delete cascade,
  fel text not null check (fel in ('procent','cantitate')), valoare numeric not null check (valoare > 0 and valoare <= 9999), motiv_buffer text not null check (length(btrim(motiv_buffer)) >= 3),
  aplicat_de uuid references public.profiles(user_id) on delete set null, aplicat_la timestamptz not null default now(), primary key (space_id, de_la, produs_id));
-- Ajustarea de personal: RL o lasă activă pe o comandă. Fără rând = NU.
create table public.recom_personal_activ (space_id text not null references public.spaces(id) on delete cascade, de_la date not null, scris_de uuid references public.profiles(user_id) on delete set null, scris_la timestamptz not null default now(), primary key (space_id, de_la));
-- Minimul de vitrină, dacă este setat. Cine îl scrie: de_stabilit. Este altceva decât limitele comenzii fixe (cmag_limite).
create table public.recom_vitrina (space_id text not null references public.spaces(id) on delete cascade, produs_id bigint not null references public.cmd_produse(id) on delete cascade, minim numeric not null check (minim >= 0), primary key (space_id, produs_id));
create table public.recom_decizii (
  space_id text not null references public.spaces(id) on delete cascade, de_la date not null, pana_la date not null, produs_id bigint not null references public.cmd_produse(id) on delete cascade,
  prognoza numeric, ajustare_personal_aplicata numeric not null default 0, cantitate_baza numeric, buffer_aplicat numeric not null default 0, motiv_buffer text, aplicat_de uuid references public.profiles(user_id) on delete set null, aplicat_la timestamptz,
  minim_vitrina numeric, recomandat numeric, date_folosite jsonb not null, decizie text not null check (decizie in ('aprobat','modificat','respins')), cantitate numeric check (cantitate >= 0), motiv text not null default '',
  decis_de uuid references public.profiles(user_id) on delete set null, decis_la timestamptz not null default now(),
  primary key (space_id, de_la, produs_id), check (pana_la > de_la), check (decizie = 'aprobat' or length(btrim(motiv)) >= 3), check ((decizie = 'respins') = (cantitate is null)));
do $$ declare t text; begin foreach t in array array['recom_setari','recom_livrari','recom_gesto','recom_completari','recom_buffer','recom_personal_activ','recom_vitrina','recom_decizii'] loop
  execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from public, anon, authenticated', t); end loop; end $$;

-- Vânzarea pe zile bune: ziua se leagă la totalul Gesto și magazinul a avut programul lui obișnuit. O zi bună fără vânzare la produs este 0 adevărat; orice altă zi lipsește.
create function public.recom_vanzari(p_space text, p_de date, p_pana date) returns table (produs_id bigint, zi date, n numeric) language sql stable security definer set search_path to '' as $$
  with l as (select id, organization_id org from horeca.locatii where portal_space_id = p_space and tip = 'magazin' limit 1),
  z as (select a.zi from l join horeca.vanzari_auto_zile a on a.organization_id = l.org and a.locatie_id = l.id and a.stare = 'incarcata' and a.zi between p_de and p_pana
      left join public.space_hours h on h.space_id = p_space and h.weekday = extract(isodow from a.zi)
      where not exists (select 1 from horeca.zile_program g where g.organization_id = l.org and g.zi = a.zi and (g.locatie_id is null or g.locatie_id = l.id) and g.inchide < h.closes)),
  v as (select s.produs_id, v.data_business zi, sum(v.cantitate / coalesce(s.kg_pe_bucata, 1)) n from l join horeca.vanzari v on v.organization_id = l.org and v.locatie_id = l.id and v.sursa = 'gesto' and v.tip_linie in ('vanzare','retur') and v.data_business between p_de and p_pana
      join horeca.produse_sursa s on s.organization_id = l.org and s.sursa = 'gesto' and s.cod = v.cod_sursa and s.produs_id is not null group by 1, 2),
  p as (select v.produs_id, min(v.zi) prima from v where v.n > 0 group by 1)
  select p.produs_id, z.zi, greatest(0, coalesce(v.n, 0)) from p join z on z.zi >= p.prima left join v on v.produs_id = p.produs_id and v.zi = z.zi $$;

-- Pe produs și zi. p_azi = ziua în care se face comanda; se știe numai până ieri.
--   zi:    media aceleiași zile din ultimele 8 săptămâni, cu minimum 4 zile bune
--   trend: media ultimelor 4 săptămâni, corectată cu ritmul zilei pe secție (minimum 10 zile bune)
--   wow / yoy: aceeași zi acum 7 / 364 de zile; meteo: fără sursă
-- Ponderile factorilor lipsă se împart proporțional la ceilalți.
create function public.recom_prognoza(p_space text, p_de date, p_pana date, p_azi date) returns table (produs_id bigint, zi date, f_zi numeric, zile_bune int, f_trend numeric, f_wow numeric, f_yoy numeric, f_meteo numeric, prognoza numeric) language sql stable security definer set search_path to '' as $$
  with v as materialized (select v.*, p.sectie, extract(isodow from v.zi)::int d from public.recom_vanzari(p_space, p_de - 364, p_azi - 1) v join public.cmd_produse p on p.id = v.produs_id),
  zl as (select g::date zi, extract(isodow from g)::int d from generate_series(p_de, p_pana - 1, interval '1 day') g, lateral public.cmag_program(p_space, g::date) o where o.deschis),
  t as (select sectie, zi, d, sum(n) n from v where zi >= p_azi - 56 group by 1, 2, 3),
  r as (select t.sectie, t.d, avg(t.n) / nullif(m.n, 0) r from t join (select sectie, avg(n) n from t group by 1) m using (sectie) group by 1, 2, m.n having count(*) >= 2),
  k as (select distinct produs_id, sectie from v),
  f as (select k.produs_id, zl.zi, a.n f_zi, a.c, case when b.c >= 10 then b.n end f_trend, w.n f_wow, y.n f_yoy, null::numeric f_meteo from k cross join zl
      left join lateral (select case when count(*) >= 4 then avg(v.n) end n, count(*)::int c from v where v.produs_id = k.produs_id and v.d = zl.d and v.zi >= p_azi - 56) a on true
      left join lateral (select avg(v.n / nullif(r.r, 0)) * (select r.r from r where r.sectie = k.sectie and r.d = zl.d) n, count(*) c from v join r on r.sectie = v.sectie and r.d = v.d where v.produs_id = k.produs_id and v.zi >= p_azi - 28) b on true
      left join v w on w.produs_id = k.produs_id and w.zi = zl.zi - 7 left join v y on y.produs_id = k.produs_id and y.zi = zl.zi - 364 and zl.zi >= (select yoy_de from public.recom_setari where id = 1))
  select f.produs_id, f.zi, round(f.f_zi, 2), f.c, round(f.f_trend, 2), round(f.f_wow, 2), round(f.f_yoy, 2), f.f_meteo,
    round((coalesce(f_zi * s.p_zi, 0) + coalesce(f_trend * s.p_trend, 0) + coalesce(f_wow * s.p_wow, 0) + coalesce(f_yoy * s.p_yoy, 0) + coalesce(f_meteo * s.p_meteo, 0))
      / nullif(case when f_zi is null then 0 else s.p_zi end + case when f_trend is null then 0 else s.p_trend end + case when f_wow is null then 0 else s.p_wow end + case when f_yoy is null then 0 else s.p_yoy end + case when f_meteo is null then 0 else s.p_meteo end, 0), 3)
  from f cross join public.recom_setari s $$;

-- 0.05 * (ore_top / ore_totale), numai cu program complet. Definiția vânzătoarei top este de_stabilit, deci funcția întoarce null și ajustarea nu se poate activa.
create function public.recom_personal(p_space text, p_de date, p_pana date) returns numeric language sql stable set search_path to '' as $$ select null::numeric $$;

-- Formula patronului:
--   raw = max(0, cantitate_baza + buffer_aplicat - stoc_actual - in_tranzit)
--   necesar_vitrina = max(0, minim_vitrina - stoc_actual - in_tranzit); recomandare = max(necesar_vitrina, raw)
-- Minimul se compară cu ce este deja în magazin și pe drum: cu destul stoc nu se comandă.
-- Lipsește baza, stocul sau marfa pe drum: null (de_stabilit), chiar dacă există minim. Bucățile se rotunjesc în sus. Rotunjirea la bax/tavă și maximele secțiilor: de_stabilit.
create function public.recom_cantitate(p_baza numeric, p_buffer numeric, p_stoc numeric, p_tranzit numeric, p_minim numeric, p_unitate text) returns numeric language sql immutable set search_path to '' as $$   -- greatest() sare peste null, deci lipsa se verifică întâi: altfel ar ieși 0
  select case when x is null then null when p_unitate = 'buc' then ceil(greatest(0, x, v)) else round(greatest(0, x, v), 1) end from (select p_baza + p_buffer - p_stoc - p_tranzit x, p_minim - p_stoc - p_tranzit v) q $$;

create function public.recom_calcul(p_space text, p_de date, p_pana date, p_azi date) returns table (produs_id bigint, prognoza numeric, stoc numeric, tranzit numeric, recomandat numeric, gesto numeric, folosite jsonb, personal numeric, baza numeric, buffer numeric, motiv_buffer text, buffer_de uuid, buffer_la timestamptz, minim numeric) language sql stable security definer set search_path to '' as $$
  with g as (select * from public.recom_prognoza(p_space, p_de, p_pana, p_azi)),
  a as (select g.produs_id, case when count(g.prognoza) = count(*) then sum(g.prognoza) end n, count(*)::int zile,
      jsonb_agg(jsonb_build_object('zi', g.zi, 'aceeasi_zi', g.f_zi, 'zile_bune', g.zile_bune, 'trend', g.f_trend, 'wow', g.f_wow, 'yoy', g.f_yoy, 'meteo', g.f_meteo, 'prognoza', g.prognoza,
        -- ce a intrat în calcul, cu ponderea după împărțire, și ce lipsește
        'ponderi', (select jsonb_object_agg(q.k, round(100 * q.p / q.t, 1)) from (select w.k, w.p, sum(w.p) over () t from (values ('aceeasi_zi', g.f_zi, s.p_zi), ('trend', g.f_trend, s.p_trend), ('wow', g.f_wow, s.p_wow), ('yoy', g.f_yoy, s.p_yoy), ('meteo', g.f_meteo, s.p_meteo)) w(k, f, p) where w.f is not null) q where q.t > 0),
        'de_stabilit', to_jsonb(array_remove(array[case when g.f_zi is null then 'aceeasi_zi' end, case when g.f_trend is null then 'trend' end, case when g.f_wow is null then 'wow' end, case when g.f_yoy is null then 'yoy' end, case when g.f_meteo is null then 'meteo' end, 'evenimente'], null))) order by g.zi) z from g cross join public.recom_setari s group by 1),
  -- Stocul: numai cel numărat de om la închiderea ultimei zile deschise. Stocul scriptic din Gesto nu se folosește (are valori negative).
  u as (select max(d::date) zi from generate_series(p_azi - 7, p_azi - 1, interval '1 day') d, lateral public.cmag_program(p_space, d::date) o where o.deschis),
  -- Pe drum: ce a plecat prin portal și nu s-a primit. Cu modulul comenzii oprit nu se știe.
  m as (select mod = 'pornit' as pornit from public.cmag_setari where id = 1)
  select a.produs_id, round(a.n, 2), coalesce(s.ramas, o.stoc), coalesce(q.n, o.tranzit), public.recom_cantitate(j.baza, j.buffer, coalesce(s.ramas, o.stoc), coalesce(q.n, o.tranzit), i.minim, p.unitate), e.n, jsonb_build_object('zile', a.z, 'orizont', a.zile,
      'stoc_din', case when s.ramas is not null then 'numarat' when o.stoc is not null then 'RL' else 'de_stabilit' end, 'tranzit_din', case when q.n is not null then 'portal' when o.tranzit is not null then 'RL' else 'de_stabilit' end, 'buffer_fel', f.fel, 'buffer_valoare', f.valoare, 'necesar_vitrina', case when i.minim - coalesce(s.ramas, o.stoc) - coalesce(q.n, o.tranzit) is not null then greatest(0, i.minim - coalesce(s.ramas, o.stoc) - coalesce(q.n, o.tranzit)) end),
    h.aj, round(j.baza, 2), round(j.buffer, 2), f.motiv_buffer, f.aplicat_de, f.aplicat_la, i.minim
  from a join public.cmd_produse p on p.id = a.produs_id cross join m cross join u
  left join public.recom_buffer f on f.space_id = p_space and f.de_la = p_de and f.produs_id = a.produs_id left join public.recom_vitrina i on i.space_id = p_space and i.produs_id = a.produs_id
  cross join lateral (select case when exists (select 1 from public.recom_personal_activ x where x.space_id = p_space and x.de_la = p_de) then public.recom_personal(p_space, p_de, p_pana) else 0 end aj) h
  cross join lateral (select a.n * (1 + h.aj) baza, case f.fel when 'cantitate' then f.valoare when 'procent' then a.n * (1 + h.aj) * f.valoare / 100 else 0 end buffer) j
  left join public.recom_completari o on o.space_id = p_space and o.de_la = p_de and o.produs_id = a.produs_id
  left join lateral (select k.ramas from public.cmag_linii k join public.cmag_comenzi c on c.zi = k.zi and c.space_id = k.space_id and c.ramas_la is not null where k.space_id = p_space and k.zi = u.zi and k.produs_id = a.produs_id limit 1) s on true
  left join lateral (select case when m.pornit then coalesce(sum(k.trimis), 0) end n from public.cmag_linii k where k.space_id = p_space and k.produs_id = a.produs_id and k.zi >= p_azi and k.zi < p_de and k.trimis is not null and k.primit is null) q on true
  left join lateral (select case when count(*) = a.zile then sum(x.cantitate) end n from public.recom_gesto x where x.space_id = p_space and x.produs_id = a.produs_id and exists (select 1 from g where g.produs_id = a.produs_id and g.zi = x.zi)) e on true $$;

-- 'rl' = decide la magazinul acesta; 'gm' = numai vede; '' = nimic.
create function public.recom_rol(p_space text) returns text language sql stable security definer set search_path to '' as $$
  select case when not public.is_member() then '' when (select pornit from public.recom_setari where id = 1) and exists (select 1 from public.cmag_responsabili(p_space) r where r = auth.uid()) then 'rl'
    when exists (select 1 from public.cmag_oameni o where o.user_id = auth.uid() and o.rol in ('agent','aproba')) then 'gm' else '' end $$;
create function public.recomandari_locuri() returns jsonb language sql stable security definer set search_path to '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'nume', public.nume_loc(s.id), 'rol', r.r) order by s.position), '[]') from public.spaces s cross join lateral (select public.recom_rol(s.id) r) r where s.type = 'magazin' and r.r <> '' $$;

create function public.recomandari(p_space text, p_de date default null, p_pana date default null) returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare rol text := public.recom_rol(p_space); azi date := public.cmag_azi(); a date := p_de; b date := p_pana; zl int[]; begin
  if rol = '' then raise exception 'Nu ai acces.' using errcode = '42501'; end if;
  select zile into zl from public.recom_livrari where space_id = p_space;
  a := coalesce(a, (select min(d)::date from generate_series(azi + 1, azi + 14, interval '1 day') d, lateral public.cmag_program(p_space, d::date) o where o.deschis and (zl is null or extract(isodow from d)::int = any (zl))));
  b := coalesce(b, (select x.pana_la from public.recom_decizii x where x.space_id = p_space and x.de_la = a limit 1), case when zl is not null then (select min(d)::date from generate_series(a + 1, a + 14, interval '1 day') d, lateral public.cmag_program(p_space, d::date) o where o.deschis and extract(isodow from d)::int = any (zl)) end);
  if a <= azi - 60 or b <= a or b > a + 14 then raise exception 'Alege o livrare următoare, la cel mult 14 zile.'; end if;
  return jsonb_build_object('space_id', p_space, 'rol', rol, 'pornit', (select pornit from public.recom_setari where id = 1), 'azi', azi, 'de_la', a, 'pana_la', b, 'grafic', zl is not null, 'deschis', a > azi,
    'orizont', (select count(*) from generate_series(a, b - 1, interval '1 day') d, lateral public.cmag_program(p_space, d::date) o where o.deschis),
    'ponderi', (select jsonb_build_object('aceeasi_zi', p_zi, 'trend', p_trend, 'wow', p_wow, 'yoy', p_yoy, 'meteo', p_meteo) from public.recom_setari where id = 1),
    'personal', jsonb_build_object('activ', exists (select 1 from public.recom_personal_activ x where x.space_id = p_space and x.de_la = a), 'ajustare', coalesce(to_jsonb(public.recom_personal(p_space, a, b)), '"de_stabilit"')),
    'buffer_sugerat', (select buffer_sugerat * 100 from public.recom_setari where id = 1),
    'linii', case when b is null then '[]' else coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'produs', p.nume, 'sectie', p.sectie, 'unitate', p.unitate, 'prognoza', c.prognoza, 'cantitate_baza', c.baza, 'ajustare_personal', c.personal, 'buffer', c.buffer, 'buffer_fel', c.folosite->'buffer_fel', 'buffer_valoare', c.folosite->'buffer_valoare', 'motiv_buffer', c.motiv_buffer, 'minim_vitrina', c.minim, 'necesar_vitrina', c.folosite->'necesar_vitrina',
        'stoc', c.stoc, 'tranzit', c.tranzit, 'recomandat', coalesce(x.recomandat, c.recomandat), 'gesto', coalesce(to_jsonb(c.gesto), '"de_stabilit"'), 'stoc_din', coalesce(c.folosite->>'stoc_din', 'de_stabilit'), 'tranzit_din', coalesce(c.folosite->>'tranzit_din', 'de_stabilit'), 'zile', c.folosite->'zile',
        'decizie', case when x.produs_id is not null then jsonb_build_object('ce', x.decizie, 'cantitate', x.cantitate, 'motiv', x.motiv, 'la', x.decis_la, 'de', (select full_name from public.profiles where user_id = x.decis_de)) end) order by p.sectie desc, p.position, p.id)
      from (select distinct f.produs_id from public.cmag_fixa f where f.space_id = p_space and f.produs_id is not null) q join public.cmd_produse p on p.id = q.produs_id
      left join public.recom_calcul(p_space, a, b, least(azi, a - 1)) c on c.produs_id = p.id left join public.recom_decizii x on x.space_id = p_space and x.de_la = a and x.pana_la = b and x.produs_id = p.id), '[]') end); end $$;

-- RL completează stocul și marfa pe drum: [{id, stoc, tranzit}]. Câmp gol = rămâne de_stabilit.
create function public.recomandari_completeaza(p_space text, p_de date, p_pana date, p_linii jsonb) returns jsonb language plpgsql security definer set search_path to '' as $$
begin
  if public.recom_rol(p_space) <> 'rl' then raise exception 'Numai responsabilul magazinului completează.' using errcode = '42501'; end if;
  if p_de <= public.cmag_azi() then raise exception 'Livrarea aceasta nu se mai poate schimba.'; end if;
  insert into public.recom_completari as c (space_id, de_la, produs_id, stoc, tranzit, scris_de) select p_space, p_de, x.id, x.stoc, x.tranzit, auth.uid() from jsonb_to_recordset(p_linii) x(id bigint, stoc numeric, tranzit numeric)
    where exists (select 1 from public.cmag_fixa f where f.space_id = p_space and f.produs_id = x.id)
    on conflict (space_id, de_la, produs_id) do update set stoc = excluded.stoc, tranzit = excluded.tranzit, scris_de = excluded.scris_de, scris_la = now();
  return public.recomandari(p_space, p_de, p_pana); end $$;

-- Adaugă buffer DA / NU: [{id, activ, fel: procent|cantitate, valoare, motiv}]. Schimbarea lui cere o hotărâre nouă la produsul acela.
create function public.recomandari_buffer(p_space text, p_de date, p_pana date, p_linii jsonb) returns jsonb language plpgsql security definer set search_path to '' as $$
declare l record; begin
  if public.recom_rol(p_space) <> 'rl' then raise exception 'Numai responsabilul magazinului adaugă buffer.' using errcode = '42501'; end if;
  if p_de <= public.cmag_azi() then raise exception 'Livrarea aceasta nu se mai poate schimba.'; end if;
  perform pg_advisory_xact_lock(hashtext('recom' || p_space || p_de));
  for l in select x.*, p.nume, p.unitate from jsonb_to_recordset(p_linii) x(id bigint, activ boolean, fel text, valoare numeric, motiv text) join public.cmd_produse p on p.id = x.id where exists (select 1 from public.cmag_fixa f where f.space_id = p_space and f.produs_id = x.id) loop
    if l.activ then
      if l.fel is null or l.fel not in ('procent','cantitate') or l.valoare is null or l.valoare <= 0 or l.valoare > 9999 then raise exception 'Scrie bufferul la %: procent sau cantitate.', l.nume; end if;
      if l.fel = 'cantitate' and l.unitate = 'buc' and l.valoare <> trunc(l.valoare) then raise exception 'La % scrie bucăți întregi.', l.nume; end if;
      if length(btrim(coalesce(l.motiv, ''))) < 3 then raise exception 'Scrie motivul bufferului la %.', l.nume; end if;
      insert into public.recom_buffer (space_id, de_la, produs_id, fel, valoare, motiv_buffer, aplicat_de) values (p_space, p_de, l.id, l.fel, l.valoare, left(btrim(l.motiv), 200), auth.uid())
        on conflict (space_id, de_la, produs_id) do update set fel = excluded.fel, valoare = excluded.valoare, motiv_buffer = excluded.motiv_buffer, aplicat_de = excluded.aplicat_de, aplicat_la = now();
    else delete from public.recom_buffer where space_id = p_space and de_la = p_de and produs_id = l.id; end if;
    delete from public.recom_decizii where space_id = p_space and de_la = p_de and produs_id = l.id; end loop;
  return public.recomandari(p_space, p_de, p_pana); end $$;

create function public.recomandari_personal(p_space text, p_de date, p_pana date, p_activ boolean) returns jsonb language plpgsql security definer set search_path to '' as $$
begin
  if public.recom_rol(p_space) <> 'rl' then raise exception 'Numai responsabilul magazinului schimbă ajustarea.' using errcode = '42501'; end if;
  if p_de <= public.cmag_azi() then raise exception 'Livrarea aceasta nu se mai poate schimba.'; end if;
  perform pg_advisory_xact_lock(hashtext('recom' || p_space || p_de));
  if p_activ then
    if public.recom_personal(p_space, p_de, p_pana) is null then raise exception 'Ajustarea de personal nu se poate activa: programul sau definiția vânzătoarei top este de stabilit.'; end if;
    insert into public.recom_personal_activ (space_id, de_la, scris_de) values (p_space, p_de, auth.uid()) on conflict do nothing;
  else delete from public.recom_personal_activ where space_id = p_space and de_la = p_de; end if;
  delete from public.recom_decizii where space_id = p_space and de_la = p_de;
  return public.recomandari(p_space, p_de, p_pana); end $$;

-- p_linii: [{id, ce: aprobat|modificat|respins, cantitate, motiv, recomandat}]. „recomandat” = cifra văzută pe ecran; dacă între timp s-a schimbat, omul o vede din nou înainte să hotărască.
create function public.recomandari_decide(p_space text, p_de date, p_pana date, p_linii jsonb) returns jsonb language plpgsql security definer set search_path to '' as $$
declare l jsonb; c record; n int := 0; ce text; cat numeric; begin
  if public.recom_rol(p_space) <> 'rl' then raise exception 'Numai responsabilul magazinului hotărăște comanda.' using errcode = '42501'; end if;
  if p_de <= public.cmag_azi() or p_pana <= p_de or p_pana > p_de + 14 then raise exception 'Livrarea aceasta nu se mai poate schimba.'; end if;
  if jsonb_typeof(p_linii) is distinct from 'array' or jsonb_array_length(p_linii) not between 1 and 200 then raise exception 'Nu e nimic de salvat.'; end if;
  perform pg_advisory_xact_lock(hashtext('recom' || p_space || p_de));
  delete from public.recom_decizii where space_id = p_space and de_la = p_de and pana_la <> p_pana;       -- altă livrare următoare: se hotărăște din nou
  for l in select * from jsonb_array_elements(p_linii) loop
    ce := l->>'ce'; cat := (l->>'cantitate')::numeric;
    select p.id, p.nume, p.unitate, k.* into c from public.cmd_produse p left join public.recom_calcul(p_space, p_de, p_pana, public.cmag_azi()) k on k.produs_id = p.id where p.id = (l->>'id')::bigint and exists (select 1 from public.cmag_fixa f where f.space_id = p_space and f.produs_id = p.id);
    if c.id is null then raise exception 'Produsul nu este în comanda magazinului.'; end if;
    if c.recomandat is distinct from (l->>'recomandat')::numeric then raise exception 'Recomandarea la % s-a schimbat. Vezi cifra nouă și hotărăște din nou.', c.nume using errcode = 'PN001'; end if;
    if ce in ('aprobat', 'modificat') and (c.stoc is null or c.tranzit is null) then raise exception 'La % completează întâi stocul și marfa pe drum.', c.nume; end if;
    if ce = 'aprobat' then if c.recomandat is null then raise exception 'La % nu există prognoză. Scrie tu cantitatea.', c.nume; end if; cat := c.recomandat;
    elsif ce = 'modificat' then if cat is null or cat < 0 or cat > 9999 or (c.unitate = 'buc' and cat <> trunc(cat)) then raise exception 'Scrie cantitatea la %.', c.nume; end if;
    elsif ce = 'respins' then cat := null; else raise exception 'Hotărâre necunoscută.'; end if;
    if ce <> 'aprobat' and length(btrim(coalesce(l->>'motiv', ''))) < 3 then raise exception 'Scrie motivul la %.', c.nume; end if;
    insert into public.recom_decizii as d (space_id, de_la, pana_la, produs_id, prognoza, ajustare_personal_aplicata, cantitate_baza, buffer_aplicat, motiv_buffer, aplicat_de, aplicat_la, minim_vitrina, recomandat, date_folosite, decizie, cantitate, motiv, decis_de)
      values (p_space, p_de, p_pana, c.id, c.prognoza, coalesce(c.personal, 0), c.baza, coalesce(c.buffer, 0), c.motiv_buffer, c.buffer_de, c.buffer_la, c.minim, c.recomandat, coalesce(c.folosite, '{}') || jsonb_build_object('stoc', c.stoc, 'tranzit', c.tranzit, 'gesto', c.gesto), ce, cat, left(btrim(coalesce(l->>'motiv', '')), 200), auth.uid())
      on conflict (space_id, de_la, produs_id) do update set pana_la = excluded.pana_la, prognoza = excluded.prognoza, ajustare_personal_aplicata = excluded.ajustare_personal_aplicata, cantitate_baza = excluded.cantitate_baza, buffer_aplicat = excluded.buffer_aplicat, motiv_buffer = excluded.motiv_buffer, aplicat_de = excluded.aplicat_de, aplicat_la = excluded.aplicat_la, minim_vitrina = excluded.minim_vitrina, recomandat = excluded.recomandat, date_folosite = excluded.date_folosite, decizie = excluded.decizie, cantitate = excluded.cantitate, motiv = excluded.motiv, decis_de = excluded.decis_de, decis_la = now();
    n := n + 1; end loop;
  perform public.act(auth.uid(), p_space, 'comanda', 'a hotărât recomandarea de comandă: ' || n || case when n = 1 then ' produs' else ' produse' end || ', livrare ' || to_char(p_de, 'DD.MM'), '#/recomandari?s=' || p_space);
  return public.recomandari(p_space, p_de, p_pana); end $$;

do $$ declare f text; begin
  foreach f in array array['recom_vanzari(text,date,date)','recom_prognoza(text,date,date,date)','recom_personal(text,date,date)','recom_cantitate(numeric,numeric,numeric,numeric,numeric,text)','recom_calcul(text,date,date,date)','recom_rol(text)','recomandari_locuri()','recomandari(text,date,date)','recomandari_completeaza(text,date,date,jsonb)','recomandari_buffer(text,date,date,jsonb)','recomandari_personal(text,date,date,boolean)','recomandari_decide(text,date,date,jsonb)'] loop
    execute 'revoke all on function public.' || f || ' from public, anon, authenticated';
    if f like 'recomandari%' then execute 'grant execute on function public.' || f || ' to authenticated'; end if; end loop; end $$;
