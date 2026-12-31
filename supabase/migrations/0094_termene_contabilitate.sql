-- 0094 · Termenele contabilității: proces-verbal de casă și bon de corecție în 48 de ore, apoi Roșu la conducere. Factura se amintește cu 3 zile înainte de scadență.
-- DRAFT, NEVERIFICAT. Nu s-a rulat pe live. Vine după 0091. Merge și fără 0090 și 0095: ce nu există încă nu se citește.
-- Roșu este o stare pe „Firma azi”, nu o alertă pe loc: motivele care sună rămân cele trei din horeca.motiv_rosu, cel mult 3 pe zi. Pornește odată cu urmarire_pornita.
begin;

insert into horeca.parametri (organization_id, cod, valoare, valabil_de_la, descriere)
  select o.id, v.cod, v.val, '2026-12-31', v.d from horeca.organizations o, (values ('termen_ore.casa_pv', 48, 'Ore până se închide un proces-verbal de casă. Hotărât de conducere la 31.12.2026.'), ('termen_ore.bon_corectie', 48, 'Ore până se rezolvă un bon de corecție. Hotărât de conducere la 31.12.2026.'),
    ('termen_zile_lucratoare', 1, 'Termenele contabilității se numără numai în zile lucrătoare. Hotărât de conducere la 31.12.2026.')) v(cod, val, d)
  where o.activa and horeca.are_portal(o.id);

-- Cu termen_zile_lucratoare = 1, la contabilitate ceasul stă sâmbăta, duminica, de sărbători legale și când toate magazinele sunt închise. Așa a hotărât conducerea; valoarea 0 îl lasă să curgă mereu.
-- Zi lucrătoare: nu e weekend, nu e sărbătoare legală (rândul pe toată firma, „propus” sau „inchis”) și nu sunt închise toate magazinele.
create function horeca.e_zi_lucratoare(p_org uuid, p_zi date) returns boolean language sql stable security definer set search_path to '' as $f$
  select extract(isodow from p_zi) < 6
    and not exists (select 1 from horeca.zile_program z where z.organization_id = p_org and z.zi = p_zi and z.locatie_id is null and z.stare in ('inchis', 'propus'))
    and not coalesce((select bool_and(exists (select 1 from horeca.zile_program z where z.organization_id = p_org and z.zi = p_zi and z.locatie_id = l.id and z.stare = 'inchis')) from horeca.locatii l where l.organization_id = p_org and l.tip = 'magazin' and l.activa), false) $f$;
create or replace function horeca.termen_ore(p_org uuid, p_fel text, p_de timestamptz) returns timestamptz language plpgsql stable security definer set search_path to '' as $f$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; r interval := make_interval(mins => (60 * horeca.parametru(p_org, 'termen_ore.' || p_fel, azi, null))::int); t timestamp := p_de at time zone 'Europe/Bucharest'; pana interval;
begin
  if r is null or p_de is null then return null; end if;   -- fără valoare confirmată, lucrul nu se declară depășit
  if p_fel not in ('casa_pv', 'bon_corectie') or horeca.parametru(p_org, 'termen_zile_lucratoare', azi, 0) <> 1 then return p_de + r; end if;
  for i in 1..60 loop
    pana := date_trunc('day', t) + interval '1 day' - t;
    if horeca.e_zi_lucratoare(p_org, t::date) then
      if r <= pana then return (t + r) at time zone 'Europe/Bucharest'; end if;
      r := r - pana;
    end if;
    t := date_trunc('day', t) + interval '1 day';
  end loop;
  return t at time zone 'Europe/Bucharest';
end $f$;

create function horeca.urmarire_stare(p_fel text, p_depasit boolean, p_blocat text) returns text language sql immutable set search_path to '' as $f$
  select case when p_depasit and p_fel in ('casa_pv', 'bon_corectie') then 'rosu' when p_depasit or p_blocat is not null then 'galben' else 'deschis' end $f$;

-- Funcțiile din 0091 se schimbă numai la rândul lor. Dacă rândul nu mai e cel știut, migrarea se oprește.
create or replace function pg_temp.schimba(p_f regprocedure, p_vechi text, p_nou text) returns void language plpgsql as $f$
declare d text := pg_get_functiondef(p_f);
begin
  if length(d) - length(replace(d, p_vechi, '')) <> length(p_vechi) then raise exception '% s-a schimbat între timp. Se verifică înainte de rulare.', p_f; end if;
  execute replace(d, p_vechi, p_nou);
end $f$;
do $$ declare f regprocedure := 'horeca.urmarire_deschise(uuid, timestamptz)'; begin
  -- procesul-verbal are un singur ceas, de la deschidere, oricine ar avea mingea
  perform pg_temp.schimba(f, 'c.termen::timestamptz, coalesce(c.depasit, false),', 'coalesce(t.la, c.termen::timestamptz), case when t.la is not null then $2 >= t.la else coalesce(c.depasit, false) end,');
  perform pg_temp.schimba(f, 'from horeca.casa_deschise($1) c $q$ using p_org;', 'from horeca.casa_deschise($1) c cross join lateral (select case c.fel when ''pv'' then horeca.termen_ore($1, ''casa_pv'', c.deschis_la::timestamptz) end la) t $q$ using p_org, p_acum;');
  -- validarea datelor (0095), dacă există: bonuri de corecție și facturi cu scadența aproape
  perform pg_temp.schimba(f, '  -- închiderea de zi (0090), dacă există', $n$  if to_regprocedure('horeca.validare_deschise(uuid)') is not null then
    return query execute $q$ select v.fel, v.id::text, v.space_id, null::text, v.rol, null::uuid, left(v.titlu, 120), v.deschis_la::timestamptz, t.la, coalesce($2 >= t.la, false),
        (select case when x.fapta = 'blocat' then x.motiv end from horeca.urmarire_jurnal x where x.organization_id = $1 and x.fel = v.fel and x.sursa_id = v.id::text and x.fapta in ('blocat', 'deblocat') order by x.id desc limit 1), v.url
      from horeca.validare_deschise($1) v cross join lateral (select coalesce(v.termen::timestamptz, horeca.termen_ore($1, v.fel, v.deschis_la::timestamptz)) la) t $q$ using p_org, p_acum;
  end if;
  -- închiderea de zi (0090), dacă există$n$);
  perform pg_temp.schimba('public.urmarirea_mea()', '''depasit'', d.depasit,', '''depasit'', d.depasit, ''stare'', horeca.urmarire_stare(d.fel, d.depasit, d.blocat),');
  perform pg_temp.schimba('public.gm_azi()', '''repeta'', horeca.gm_se_repeta(o)', '''repeta'', horeca.gm_se_repeta(o), ''termene'', horeca.gm_termene(o)');
end $$;

-- La conducere: ce, unde și la cine e. Fără sume și fără motive.
create function horeca.gm_termene(p_org uuid, p_acum timestamptz default now()) returns jsonb language sql stable security definer set search_path to '' as $f$
  select coalesce(jsonb_agg(jsonb_build_object('fel', d.fel, 'unde', coalesce(public.nume_loc(d.space_id), ''), 'rol', d.rol, 'titlu', d.titlu, 'termen', d.termen) order by d.termen), '[]')
  from horeca.urmarire_deschise(p_org, p_acum) d where horeca.urmarire_pornita(p_org) and horeca.urmarire_stare(d.fel, d.depasit, d.blocat) = 'rosu' $f$;

-- Un singur mesaj de om pe zi. Pe lângă ce a trecut de termen: ce ar trece înainte de următoarea lui zi de lucru și factura, o dată, în prima lui zi de lucru din cele 3 dinaintea scadenței.
-- Factura se amintește o dată fiecărui om, și când a fost introdusă târziu.
create table horeca.facturi_amintite (organization_id uuid not null references horeca.organizations(id), factura_id text not null, user_id uuid not null, la timestamptz not null default now(), primary key (organization_id, factura_id, user_id));
alter table horeca.facturi_amintite enable row level security;   -- fără politici: numai prin funcții
revoke all on horeca.facturi_amintite from public, anon, authenticated;
create or replace function horeca.memento_termene(p_org uuid, p_acum timestamptz default now()) returns int language plpgsql security definer set search_path to '' as $f$
declare azi date := (p_acum at time zone 'Europe/Bucharest')::date; r record; n int := 0;
begin
  for r in with l as materialized (select u.id, d.fel, d.sursa_id, d.titlu, d.url, d.termen, d.depasit from horeca.urmarire_deschise(p_org, p_acum) d cross join lateral horeca.urmarire_cui(d.rol, d.space_id, d.sectie, d.om) u(id)
        where d.blocat is null and (d.depasit or (d.termen is not null and d.fel in ('casa_pv', 'bon_corectie', 'factura')))),
      om as (select o.id, coalesce((select min(g)::date from generate_series(azi + 1, azi + 14, interval '1 day') g where not horeca.e_liber(o.id, g::date)), azi + 1) urm from (select distinct id from l) o where not horeca.e_liber(o.id, azi)),
      x as (select l.* from l join om on om.id = l.id where l.depasit or (l.fel <> 'factura' and l.termen < (om.urm + time '10:00') at time zone 'Europe/Bucharest')
        or (l.fel = 'factura' and not exists (select 1 from horeca.facturi_amintite j where j.organization_id = p_org and j.factura_id = l.sursa_id and j.user_id = l.id)))
      select x.id, count(*)::int cate, count(*) filter (where x.depasit)::int trecute, (array_agg(x.titlu order by x.termen nulls last))[1] prima, (array_agg(x.url order by x.termen nulls last))[1] url, min(x.termen) termen, array_agg(x.sursa_id) filter (where x.fel = 'factura') facturi from x group by x.id loop
    if not public.o_data('termene:' || r.id || ':' || azi) then continue; end if;
    insert into public.notifications (user_id, kind, title, body, url) values (r.id, 'memento',
      case when r.trecute = 1 and r.cate = 1 then 'Un lucru a trecut de termen' when r.trecute = r.cate then r.cate || ' lucruri au trecut de termen' when r.cate = 1 then 'Un lucru are termenul aproape' when r.trecute = 0 then r.cate || ' lucruri au termenul aproape' else r.cate || ' lucruri au termenul trecut sau aproape' end,
      '„' || left(r.prima, 140) || '”' || case when r.trecute = 0 then ', până la ' || to_char((r.termen - interval '1 minute') at time zone 'Europe/Bucharest', 'DD.MM, HH24:MI') else '' end || '. Închide-l sau scrie ce te blochează.', r.url);
    insert into horeca.facturi_amintite (organization_id, factura_id, user_id, la) select p_org, f, r.id, p_acum from unnest(r.facturi) f on conflict do nothing;
    n := n + 1;
  end loop;
  return n;
end $f$;

revoke all on function horeca.e_zi_lucratoare(uuid, date), horeca.termen_ore(uuid, text, timestamptz), horeca.urmarire_stare(text, boolean, text), horeca.gm_termene(uuid, timestamptz), horeca.memento_termene(uuid, timestamptz) from public, anon, authenticated;
commit;
