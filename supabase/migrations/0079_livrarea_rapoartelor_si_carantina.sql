-- 0079 · Rapoartele au dovadă de livrare; zilele Gesto oprite au stare, diferență și alertă
--
-- 1. Fiecare raport programat are un rând pe zi în raport_livrari: a plecat, nu avea ce spune, este oprit de o regulă sau a eșuat.
--    Eșecul intră în rezumatul de la 18:00. Pulsul (rapoarte_puls) este citit și din afara bazei, de .github/workflows/puls-rapoarte.yml:
--    dacă baza, programările sau chiar verificarea se opresc, alerta vine de acolo, pe e-mail.
-- 2. Ziua Gesto care nu se leagă la total era deja ținută în carantină (0066). Aici primește stare explicită și diferență
--    (horeca.v_zile_gesto), se anunță din prima dimineață, nu din a doua, iar cea rămasă deschisă se reamintește săptămânal.
-- 3. indicatori_stare() spune, din datele reale, care indicator este bun, provizoriu sau lipsă.
--
-- Nu schimbă orele, textele sau destinatarii rapoartelor existente. Cere 0057-0070. Se poate rula de mai multe ori.
begin;

-- ===== 1. Ce rapoarte se așteaptă =====
create table if not exists public.raport_program (
  cod text primary key check (cod ~ '^[a-z0-9-]{3,40}$'),
  nume text not null,
  ora time not null,
  verifica_dupa int not null default 35 check (verifica_dupa between 5 and 240),   -- minute; fereastra de trimitere este de 30
  cheie text,                                                                      -- începutul cheii din notificari_trimise
  kind text, titlu text,                                                           -- cum se recunoaște notificarea scrisă
  activ boolean not null default true,
  din timestamptz not null default now());                                         -- nu se judecă rapoartele dinainte de instalare
create table if not exists public.raport_livrari (
  cod text not null references public.raport_program(cod), zi date not null,
  verificat_la timestamptz not null default now(),
  stare text not null check (stare in ('livrat', 'partial', 'gol', 'oprit_de_regula', 'nerulat', 'neanuntat', 'fara_telefon')),
  asteptati int, scrise int not null default 0, ajunse int, motiv text not null default '',
  primary key (cod, zi));
create table if not exists public.push_urma (notificare_id bigint primary key, cerere_id bigint not null, la timestamptz not null default now());
create table if not exists public.raport_puls (id int primary key default 1 check (id = 1), la timestamptz not null);
do $p$ declare t text; begin
  foreach t in array array['raport_program', 'raport_livrari', 'push_urma', 'raport_puls'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant all on public.%I to service_role', t);
  end loop; end $p$;

insert into public.raport_program (cod, nume, ora, verifica_dupa, cheie, kind, titlu) values
  ('bilant-dimineata', 'Deschiderea de azi', '10:00', 35, 'bilant:dimineata:', 'bilant', 'Deschiderea de azi%'),
  ('rezumat-11', 'Rezumatul de la 11:00', '11:00', 35, 'rezumat:11:00:00:', 'rezumat', 'Rezumat:%'),
  ('rezumat-15', 'Rezumatul de la 15:00', '15:00', 35, 'rezumat:15:00:00:', 'rezumat', 'Rezumat:%'),
  ('digest-18', 'Rezumatul zilei', '18:00', 35, 'semnale:', 'important', 'Rezumatul zilei:%'),
  ('rezumat-21', 'Rezumatul de la 21:00', '21:00', 35, 'rezumat:21:00:00:', 'rezumat', 'Rezumat:%'),
  ('bilant-seara', 'Bilanțul zilei', '21:30', 35, 'bilant:seara:', 'bilant', 'Bilanțul zilei%'),
  ('gesto-noapte', 'Vânzările de ieri din Gesto', '05:30', 150, null, null, null)
on conflict (cod) do nothing;

-- Push-ul: aceeași trimitere ca înainte; în plus se ține minte numărul cererii, ca să se poată citi răspunsul.
-- Nota are blocul ei: dacă nu se poate scrie, push-ul pleacă oricum.
create or replace function public.trimite_push()
returns trigger language plpgsql security definer set search_path to 'public' as $f$
declare c public.push_config; r bigint;
begin
  select * into c from public.push_config where id = 1;
  if c.function_url = '' or c.vapid_private = '' then return new; end if;
  begin
    r := net.http_post(
      url := c.function_url,
      headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || c.anon_key, 'x-push-secret', c.secret),
      body := jsonb_build_object('id', new.id));
    begin
      if new.kind in ('bilant', 'rezumat', 'important') then insert into public.push_urma (notificare_id, cerere_id) values (new.id, r) on conflict do nothing; end if;
    exception when others then raise warning 'urma push: %', sqlerrm; end;
  exception when others then
    raise warning 'push: %', sqlerrm;                -- notificarea rămâne în aplicație chiar dacă push-ul nu pleacă
  end;
  return new;
end $f$;

-- Câte telefoane a atins o notificare. null = nu știm (fără răspuns de la serviciul de push).
create or replace function public.push_telefoane(p_id bigint) returns int language plpgsql stable security definer set search_path to '' as $f$
declare s int; t text;
begin
  select h.status_code, h.content into s, t from public.push_urma u join net._http_response h on h.id = u.cerere_id where u.notificare_id = p_id;
  if s = 200 then return (t::jsonb ->> 'trimise')::int; end if;
  return null;
exception when others then return null; end $f$;

-- Judecă un raport al unei zile. Nu trimite nimic.
create or replace function public.raport_judeca(p public.raport_program, p_zi date, p_org uuid) returns public.raport_livrari
language plpgsql stable security definer set search_path to '' as $f$
declare l public.raport_livrari; start timestamptz := (p_zi + p.ora) at time zone 'Europe/Bucharest'; rulat timestamptz; ids bigint[]; oameni int; atinsi int; nestiuti int; inainte timestamptz; n int; k int; c int; lipsa text;
begin
  l.cod := p.cod; l.zi := p_zi; l.verificat_la := now(); l.scrise := 0; l.motiv := '';
  if p.cod = 'gesto-noapte' then
    select string_agg(o.nume || ' ' || to_char(o.z, 'DD.MM'), ', ' order by o.nume) into lipsa
      from (select m.id, m.nume, horeca.gv_zi_incheiata(p_org, m.id, start + make_interval(mins => p.verifica_dupa)) z from horeca.locatii m
            join horeca.surse_autoritare s on s.organization_id = m.organization_id and s.locatie_id = m.id and s.raport = 'vanzari_zi' and s.sursa = 'gesto' where m.organization_id = p_org and m.activa) o
      where not exists (select 1 from horeca.vanzari_auto_zile v where v.organization_id = p_org and v.locatie_id = o.id and v.zi = o.z and v.stare <> 'eroare');
    l.stare := case when lipsa is null then 'livrat' else 'nerulat' end;
    if lipsa is not null then l.motiv := 'Necitite până la ' || to_char(p.ora + make_interval(mins => p.verifica_dupa), 'HH24:MI') || ': ' || lipsa; end if;
    return l;
  end if;

  select t.at into rulat from public.notificari_trimise t where t.cheie = p.cheie || p_zi;
  if rulat is null then l.stare := 'nerulat'; l.motiv := 'Programarea nu a rulat în fereastra ei.'; return l; end if;
  select array_agg(x.id), count(distinct x.user_id) into ids, oameni from public.notifications x
    where x.kind = p.kind and x.title like p.titlu and x.created_at >= rulat - interval '1 second' and x.created_at < rulat + interval '30 minutes';
  l.scrise := coalesce(oameni, 0);

  if p.kind = 'bilant' then
    select count(*) into l.asteptati from public.profiles u join public.roles r on r.code = u.role_code where u.active and (r.is_admin or r.sees_all);
    if l.scrise = 0 and p.cod = 'bilant-dimineata' and coalesce(public.bilant_text('dimineata', public.bilant_date(p_zi)), '') = '' then
      l.stare := 'gol'; l.motiv := 'Nimeni programat și nimic deschis.'; return l; end if;
  elsif p.kind = 'important' then
    select count(*) into l.asteptati from horeca.semnale_cui(p_org, p_zi);
    if l.scrise = 0 and not exists (select 1 from horeca.semnale s where s.organization_id = p_org and s.trimis_la is null and s.creat_la < rulat
        and not (s.motiv = 'vanzari_gesto' and exists (select 1 from horeca.vanzari_auto_probleme q where q.organization_id = p_org and q.id::text = split_part(s.cheie, '|', 1) and q.inchisa_la is not null))) then
      l.stare := 'gol'; l.motiv := 'Niciun semnal de trimis.'; return l; end if;
  else
    -- rezumatul pentru șefi: ce s-a scris în jurnal de la rezumatul dinainte și cine avea voie să afle
    select max(t.at) into inainte from public.notificari_trimise t where t.cheie like 'rezumat:%' and t.at < rulat;
    select count(distinct a.id) into n from public.activitate a where a.la <= rulat and a.la > coalesce(inainte, rulat - interval '14 hours');
    select count(distinct u.user_id) filter (where not public.e_conducere(u.user_id)), count(distinct u.user_id) filter (where public.e_conducere(u.user_id)) into k, c
      from public.activitate a join public.profiles u on u.active and public.act_il_vede(u.user_id, a.user_id, a.space_id) where a.la <= rulat and a.la > coalesce(inainte, rulat - interval '14 hours');
    l.asteptati := k;
    if l.scrise = 0 and k = 0 then
      l.stare := case when c > 0 then 'oprit_de_regula' else 'gol' end;
      l.motiv := case when c > 0 then format('%s acțiuni noi, văzute numai de conducere, care nu primește acest rezumat (regula din 0038).', n) else 'Nicio acțiune nouă de văzut.' end; return l; end if;
  end if;

  if l.scrise < l.asteptati then l.stare := 'neanuntat'; l.motiv := format('Scris pentru %s din %s oameni.', l.scrise, l.asteptati); return l; end if;
  select count(*) filter (where t.x > 0), count(*) filter (where t.x is null) into atinsi, nestiuti
    from (select max(public.push_telefoane(x.id)) x from public.notifications x where x.id = any (ids) group by x.user_id) t;
  l.ajunse := atinsi;
  l.stare := case when atinsi = l.scrise then 'livrat' when atinsi > 0 then 'partial' else 'fara_telefon' end;
  if atinsi < l.scrise then l.motiv := format('Pe telefon a ajuns la %s din %s oameni%s. Restul îl găsesc în aplicație.', atinsi, l.scrise, case when nestiuti > 0 then format(', la %s fără răspuns de la push', nestiuti) else '' end); end if;
  return l;
end $f$;

-- ===== 2. Zilele Gesto: stare explicită și diferență =====
create or replace view horeca.v_zile_gesto as
select l.organization_id, l.id as locatie_id, l.nume, d.zi,
  case when j.zi is null then 'necitita' when j.stare = 'incarcata' then 'buna' when j.stare = 'fara_vanzare' then 'inchisa' else j.stare end as stare,
  coalesce(j.stare = 'incarcata', false) as folosibila,                            -- singurul semn după care o medie sau o propunere are voie să ia ziua
  nullif(j.cauza, '') as cauza, j.motiv, j.citiri, j.incercari, j.verificat_la,
  case when j.stare = 'incarcata' or j.stare = 'carantina' then coalesce((i.raport_validare #>> '{diferenta,total_gesto_cu_tva}')::numeric, i.total_control) end as total_gesto_cu_tva,
  case when j.stare = 'incarcata' or j.stare = 'carantina' then (i.raport_validare #>> '{statistici,total_calculat}')::numeric end as total_produse_cu_tva,
  case when j.stare = 'carantina' then (i.raport_validare #>> '{diferenta,cu_tva}')::numeric end as diferenta_cu_tva,
  case when j.stare = 'carantina' then (i.raport_validare #>> '{diferenta,fara_tva}')::numeric end as diferenta_fara_tva,
  j.stare = 'carantina' and exists (select 1 from horeca.vanzari v where v.organization_id = l.organization_id and v.locatie_id = l.id and v.data_business = d.zi) as ramane_versiunea_veche
from horeca.locatii l
join horeca.surse_autoritare s on s.organization_id = l.organization_id and s.locatie_id = l.id and s.raport = 'vanzari_zi' and s.sursa = 'gesto'
join horeca.gesto_legatura g on g.organization_id = l.organization_id
cross join lateral (select horeca.gv_zi_incheiata(l.organization_id, l.id) z) z
cross join lateral (select z.z - n as zi from generate_series(0, g.zile_istoric - 1) n) d
left join horeca.vanzari_auto_zile j on j.organization_id = l.organization_id and j.locatie_id = l.id and j.zi = d.zi
left join horeca.importuri i on i.organization_id = j.organization_id and i.id = j.import_id
where l.activa and z.z is not null;
revoke all on horeca.v_zile_gesto from public, anon, authenticated; grant select on horeca.v_zile_gesto to service_role;

-- Ce zile sunt oprite. GM vede diferența; EC vede unde și de ce, fără valori (aceeași regulă ca la Rezultate). Ceilalți nimic.
create or replace function public.gesto_carantina() returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare d text := public.cifre_drept(); o uuid := horeca.cifre_org();
begin
  if d is null or d not in ('complet', 'control') then raise exception 'Zilele oprite le văd conducerea și contabilitatea.' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('loc', v.nume, 'zi', v.zi, 'stare', v.stare, 'cauza', v.cauza, 'citiri', v.citiri, 'verificat_la', v.verificat_la, 'versiunea_veche_in_uz', v.ramane_versiunea_veche,
      'pas', case when v.stare in ('eroare', 'necitita') then 'Se reia singură. Dacă rămâne, verifică legătura cu Gesto.' when v.cauza = 'gol' then 'Spune dacă magazinul a fost închis în ziua aceea.'
        when v.cauza in ('diferenta', 'cota', 'semn') then 'Verifică ziua în Gesto; dacă cifra este bună, cere acceptarea ei.' else 'Verifică ziua în Gesto: așa cum este nu se poate accepta.' end)
      || case when d = 'complet' then jsonb_build_object('motiv', v.motiv, 'total_gesto', v.total_gesto_cu_tva, 'total_produse', v.total_produse_cu_tva, 'diferenta_cu_tva', v.diferenta_cu_tva, 'diferenta_fara_tva', v.diferenta_fara_tva) else '{}' end order by v.zi desc, v.nume)
    from horeca.v_zile_gesto v where v.organization_id = o and v.stare not in ('buna', 'inchisa')), '[]');
end $f$;

-- Anunțul pleacă din prima dimineață. Se schimbă o singură condiție din gv_probleme; dacă textul ei nu mai este cel știut, migrarea se oprește.
do $p$ declare d text := pg_get_functiondef('horeca.gv_probleme(uuid,timestamptz)'::regprocedure); v text := 'j.stare in (''carantina'', ''de_lamurit'') and j.citiri >= 2 group by'; n text := 'j.stare in (''carantina'', ''de_lamurit'') and j.citiri >= 1 group by';
begin
  if position(n in d) > 0 then return; end if;
  if position(v in d) = 0 then raise exception 'gv_probleme s-a schimbat: verifică pragul de citiri'; end if;
  execute replace(d, v, n);
end $p$;

-- Ce rămânea tăcut: ziua cu eroare repetată, mișcările abandonate după șase încercări, ziua anunțată o dată și uitată.
create or replace function horeca.gesto_veghe(p_org uuid, p_acum timestamptz default now()) returns void language plpgsql security definer set search_path to '' as $f$
declare x record; chei text[] := '{}';
begin
  for x in select 'eroare|' || v.locatie_id || '|' || v.zi c, format('%s, %s: ziua nu se poate citi din Gesto după %s încercări.', l.nume, to_char(v.zi, 'DD.MM'), v.incercari) m
      from horeca.vanzari_auto_zile v join horeca.locatii l on l.organization_id = v.organization_id and l.id = v.locatie_id and l.activa where v.organization_id = p_org and v.stare = 'eroare' and v.incercari >= 5
    union all select 'miscari|' || z.zi, format('Mișcările din %s nu s-au citit după %s încercări: propunerea de comandă nu are ziua aceasta.', to_char(z.zi, 'DD.MM'), z.incercari) from horeca.miscari_zile z where z.organization_id = p_org and z.gata_la is null and z.incercari >= 6
    union all select format('amintire|%s|%s', q.id, floor(extract(epoch from p_acum - q.anuntata_la) / 604800)), left('Încă nelămurit: ' || q.text, 400) from horeca.vanzari_auto_probleme q
      where q.organization_id = p_org and q.inchisa_la is null and q.anuntata_la <= p_acum - interval '7 days' loop
    chei := chei || x.c;
    if not exists (select 1 from horeca.semnale s where s.organization_id = p_org and s.unitate = 'Gesto' and s.motiv = 'gesto_veghe' and s.cheie = x.c) then perform horeca.semnal(p_org, 'warning', 'Gesto', 'gesto_veghe', x.c, x.m, p_acum); end if;
  end loop;
  delete from horeca.semnale s where s.organization_id = p_org and s.motiv = 'gesto_veghe' and s.trimis_la is null and s.cheie <> all (chei);      -- s-a rezolvat înainte de 18:00
end $f$;

-- ===== 3. Verificarea, din 5 în 5 minute =====
create or replace function public.rapoarte_verifica(p_acum timestamptz default now()) returns int language plpgsql security definer set search_path to '' as $f$
declare p public.raport_program; l public.raport_livrari; o uuid; z date; limita timestamptz; n int := 0; x record;
begin
  select id into o from horeca.organizations where activa and horeca.are_portal(id) order by creat_la limit 1;
  if o is null then return 0; end if;
  for p in select * from public.raport_program where activ order by ora loop
    -- și ziua de ieri: dacă programările s-au oprit seara, se află la repornire
    for z in select (p_acum at time zone 'Europe/Bucharest')::date - i from generate_series(1, 0, -1) i loop
      limita := ((z + p.ora) at time zone 'Europe/Bucharest') + make_interval(mins => p.verifica_dupa);
      continue when p_acum < limita or (z + p.ora) at time zone 'Europe/Bucharest' < p.din or exists (select 1 from public.raport_livrari r where r.cod = p.cod and r.zi = z);
      begin
        l := public.raport_judeca(p, z, o); l.verificat_la := p_acum; insert into public.raport_livrari select l.*; n := n + 1;
        if l.stare in ('nerulat', 'neanuntat', 'fara_telefon') then perform horeca.semnal(o, 'warning', 'Rapoarte', 'raport_nelivrat', p.cod || '|' || z, left(format('%s din %s nu a ajuns. %s', p.nume, to_char(z, 'DD.MM'), l.motiv), 400), p_acum); end if;
      exception when others then raise warning 'raport %: %', p.cod, sqlerrm; end;
    end loop;
  end loop;
  begin perform horeca.gesto_veghe(o, p_acum); exception when others then raise warning 'gesto_veghe: %', sqlerrm; end;
  -- programările: oprite sau cu ultima rulare căzută
  if to_regclass('cron.job_run_details') is not null then
    begin
      for x in execute $q$ select j.jobname, j.active, u.status from cron.job j left join lateral (select d.status from cron.job_run_details d where d.runid > (select max(runid) - 300 from cron.job_run_details) and d.jobid = j.jobid and d.status in ('succeeded', 'failed') order by d.runid desc limit 1) u on true
          where not j.active or u.status = 'failed' or (u.status is null and j.schedule = '*/5 * * * *' and (select count(*) from cron.job_run_details) > 300) $q$ loop
        perform horeca.semnal(o, 'warning', 'Rapoarte', 'programare_cazuta', x.jobname || '|' || (p_acum at time zone 'Europe/Bucharest')::date, format('Programarea „%s” %s.', x.jobname, case when not x.active then 'este oprită' when x.status = 'failed' then 'a dat eroare la ultima rulare' else 'nu mai rulează' end), p_acum);
      end loop;
    exception when others then raise warning 'programări: %', sqlerrm; end;
  end if;
  delete from public.push_urma where la < p_acum - interval '7 days';
  delete from public.raport_livrari where zi < (p_acum at time zone 'Europe/Bucharest')::date - 400;
  insert into public.raport_puls (id, la) values (1, p_acum) on conflict (id) do update set la = excluded.la;
  return n;
end $f$;

-- Pulsul pentru martorul din afară. Se poate citi fără cont, deci nu spune nimic despre firmă: numai codul raportului și starea.
create or replace function public.rapoarte_puls(p_ore int default 13) returns jsonb language sql stable security definer set search_path to '' as $f$
  with v as (select la from public.raport_puls where id = 1), c as (select coalesce(jsonb_agg(jsonb_build_object('cod', r.cod, 'zi', r.zi, 'stare', r.stare) order by r.zi, r.cod), '[]') x from public.raport_livrari r
    where r.stare in ('nerulat', 'neanuntat', 'fara_telefon') and r.verificat_la > now() - make_interval(hours => least(greatest(coalesce(p_ore, 13), 1), 48)))
  select jsonb_build_object('bine', coalesce((select la > now() - interval '20 minutes' from v), false) and jsonb_array_length(c.x) = 0, 'verificarea_merge', coalesce((select la > now() - interval '20 minutes' from v), false), 'esecuri', c.x) from c $f$;

-- Istoricul livrărilor, pentru conducere.
create or replace function public.rapoarte_livrate(p_zile int default 7) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
begin
  if public.cifre_drept() is distinct from 'complet' then raise exception 'Livrarea rapoartelor o vede conducerea.' using errcode = '42501'; end if;
  return jsonb_build_object('verificat_la', (select la from public.raport_puls), 'rapoarte', coalesce((select jsonb_agg(jsonb_build_object('zi', r.zi, 'raport', p.nume, 'stare', r.stare, 'asteptati', r.asteptati, 'scrise', r.scrise, 'ajunse', r.ajunse, 'motiv', r.motiv) order by r.zi desc, p.ora desc)
    from public.raport_livrari r join public.raport_program p using (cod) where r.zi > (now() at time zone 'Europe/Bucharest')::date - least(greatest(coalesce(p_zile, 7), 1), 90)), '[]'));
end $f$;

-- ===== 4. Ce indicator este bun, provizoriu sau lipsă =====
create or replace function public.indicatori_stare() returns table (indicator text, stare text, de_ce text) language plpgsql stable security definer set search_path to '' as $f$
declare d text := public.cifre_drept(); o uuid := horeca.cifre_org(); azi date := (now() at time zone 'Europe/Bucharest')::date; n int; m int; k int; costuri boolean := false; marfa boolean; oameni boolean; chelt boolean; pl int;
begin
  if d is null or d not in ('complet', 'control') then raise exception 'Starea indicatorilor o văd conducerea și contabilitatea.' using errcode = '42501'; end if;
  select count(*) into n from horeca.v_zile_gesto v where v.organization_id = o and v.zi >= azi - 35 and v.stare not in ('buna', 'inchisa');
  return query select 'Vânzări pe zile încheiate', case when n = 0 then 'bun' else 'provizoriu' end, case when n = 0 then 'Fiecare zi din ultimele 5 săptămâni se leagă la totalul Gesto.' else format('%s zile oprite sau necitite în ultimele 5 săptămâni.', n) end;
  select count(*), count(*) filter (where abs(i.incasari - coalesce(v.total_gesto_cu_tva, 0)) > 1) into m, k from public.incasari_zi i join horeca.locatii l on l.organization_id = o and l.portal_space_id = i.space_id
    join horeca.v_zile_gesto v on v.organization_id = o and v.locatie_id = l.id and v.zi = i.zi and v.stare in ('buna', 'inchisa') where i.zi >= azi - 35;
  return query select 'Încasări scrise de mână (bilanțul de seară)', 'provizoriu', format('%s din %s rânduri diferă de Gesto cu peste 1 leu în ultimele 5 săptămâni.', k, m);
  marfa := exists (select 1 from horeca.achizitii where organization_id = o) and exists (select 1 from horeca.stocuri where organization_id = o);
  oameni := exists (select 1 from horeca.cost_personal where organization_id = o); chelt := exists (select 1 from horeca.cheltuieli where organization_id = o);
  return query select 'Costul mărfii și marja', case when marfa then 'provizoriu' else 'lipsa' end, case when marfa then 'Verifică liniile cu status_sursa diferit de ok.' else 'Lipsesc facturile furnizorilor sau inventarele.' end;
  return query select 'Costul cu personalul', case when oameni then 'provizoriu' else 'lipsa' end, case when oameni then 'Se confirmă cu statul de plată al lunii.' else 'Lipsește statul de plată din SoftPro.' end;
  return query select 'Cheltuielile fixe', case when chelt then 'provizoriu' else 'lipsa' end, case when chelt then 'Se confirmă cu balanța lunii.' else 'Lipsesc chiria, utilitățile și serviciile, pe locații.' end;
  select count(*) into pl from horeca.pnl_snapshots where organization_id = o;
  select count(*) into n from horeca.pnl_probleme(o);
  return query select 'P&L 4+1 și consolidat', case when pl = 0 then 'lipsa' when n > 0 then 'provizoriu' else 'bun' end, case when pl = 0 then 'Nerulat: lipsesc costurile.' when n > 0 then format('%s linii nu au sursa în regulă.', n) else 'Toate liniile au sursa în regulă.' end;
  return query select 'Break-even', case when pl = 0 or not chelt then 'lipsa' else 'provizoriu' end, 'Zilele deschise sunt bune; are nevoie de costurile de mai sus.';
  return query select 'ROI și amortizare', case when exists (select 1 from horeca.location_investments where organization_id = o) then 'provizoriu' else 'lipsa' end, 'Are nevoie de lista investițiilor, cu document.';
  select count(*) into n from public.rebut_linii where zi >= azi - 30;
  return query select 'Rebut în cantități', case when n = 0 then 'lipsa' else 'provizoriu' end, case when n = 0 then 'Nicio înregistrare în 30 de zile; nu înseamnă rebut zero.' else format('%s rânduri în 30 de zile.', n) end;
  if to_regclass('horeca.costuri_produse') is not null then execute 'select exists (select 1 from horeca.costuri_produse where organization_id = $1 and status_sursa = ''ok'')' into costuri using o; end if;
  return query select 'Rebut în lei', case when costuri and n > 0 then 'provizoriu' else 'lipsa' end, 'Are nevoie de cost pe produs, confirmat (horeca.costuri_produse).';
  return query select 'Stocul din depozit', case when exists (select 1 from horeca.stocuri where organization_id = o) then 'provizoriu' else 'lipsa' end, 'Are nevoie de prima numărătoare.';
  return query select 'Rămas și primit în magazine (din Gesto)', 'provizoriu', 'Depinde de notele de transfer introduse în Gesto; magazinul nu confirmă încă primirea.';
end $f$;

revoke all on function public.trimite_push(), public.push_telefoane(bigint), public.raport_judeca(public.raport_program, date, uuid), public.rapoarte_verifica(timestamptz), public.rapoarte_puls(int), public.rapoarte_livrate(int), public.gesto_carantina(), public.indicatori_stare(), horeca.gesto_veghe(uuid, timestamptz) from public, anon, authenticated;
grant execute on function public.rapoarte_livrate(int), public.gesto_carantina(), public.indicatori_stare() to authenticated;
grant execute on function public.rapoarte_puls(int) to anon, authenticated;

do $p$ begin
  if to_regnamespace('cron') is null then raise notice 'pg_cron lipsește: verificarea nu a fost programată.'; return; end if;
  perform cron.schedule('rapoarte-verifica', '*/5 * * * *', $c$select public.rapoarte_verifica()$c$);
end $p$;
notify pgrst, 'reload schema';
commit;
