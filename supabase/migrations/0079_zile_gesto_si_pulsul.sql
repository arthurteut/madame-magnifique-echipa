-- 0079 · Zilele Gesto oprite: stare, diferență, alertă din prima zi și reamintire. Pulsul citit din afara bazei.
--
-- 1. Ziua care nu se leagă la total era deja ținută în carantină (0066), dar se anunța abia după a doua dimineață și o singură dată.
--    Acum se anunță la 18:00 în prima zi, iar dacă rămâne deschisă se reamintește la 7 zile.
-- 2. Se anunță și ce rămânea tăcut: ziua necitită până la 8:00, eroarea care se repetă, mișcările abandonate după șase încercări.
-- 3. horeca.v_zile_gesto spune pentru fiecare zi dacă este bună de folosit (folosibila); gesto_carantina() dă raportul de diferență.
-- 4. rapoarte_puls() răspunde martorului din afară (.github/workflows/puls-rapoarte.yml): merge paznicul și s-au putut auzi alertele lui?
--    Paznicul însuși (paznic_livrare, paznic_alerte, livrari_push) este deja pe live; vine din alt depozit și nu se schimbă aici.
--
-- Totul merge în rezumatul de la 18:00, nu ca urgență. Cere 0057-0070. Se poate rula de mai multe ori.
begin;

create or replace view horeca.v_zile_gesto as
select l.organization_id, l.id as locatie_id, l.nume, d.zi,
  case when j.zi is null then 'necitita' when j.stare = 'incarcata' then 'buna' when j.stare = 'fara_vanzare' then 'inchisa' else j.stare end as stare,
  coalesce(j.stare = 'incarcata', false) as folosibila,                            -- singurul semn după care o medie sau o propunere are voie să ia ziua
  nullif(j.cauza, '') as cauza, j.motiv, j.citiri, j.incercari, j.verificat_la,
  case when j.stare in ('incarcata', 'carantina') then coalesce((i.raport_validare #>> '{diferenta,total_gesto_cu_tva}')::numeric, i.total_control) end as total_gesto_cu_tva,
  case when j.stare in ('incarcata', 'carantina') then (i.raport_validare #>> '{statistici,total_calculat}')::numeric end as total_produse_cu_tva,
  case when j.stare = 'carantina' then (i.raport_validare #>> '{diferenta,cu_tva}')::numeric end as diferenta_cu_tva,
  case when j.stare = 'carantina' then (i.raport_validare #>> '{diferenta,fara_tva}')::numeric end as diferenta_fara_tva,
  coalesce(j.stare = 'carantina', false) and exists (select 1 from horeca.vanzari v where v.organization_id = l.organization_id and v.locatie_id = l.id and v.data_business = d.zi) as ramane_versiunea_veche
from horeca.locatii l
join horeca.surse_autoritare s on s.organization_id = l.organization_id and s.locatie_id = l.id and s.raport = 'vanzari_zi' and s.sursa = 'gesto'
join horeca.gesto_legatura g on g.organization_id = l.organization_id
cross join lateral (select horeca.gv_zi_incheiata(l.organization_id, l.id) z) z
cross join lateral (select z.z - n as zi from generate_series(0, g.zile_istoric - 1) n) d
left join horeca.vanzari_auto_zile j on j.organization_id = l.organization_id and j.locatie_id = l.id and j.zi = d.zi
left join horeca.importuri i on i.organization_id = j.organization_id and i.id = j.import_id
where l.activa and z.z is not null;
revoke all on horeca.v_zile_gesto from public, anon, authenticated;
grant select on horeca.v_zile_gesto to service_role;

-- Raportul zilelor oprite. GM vede diferența; EC vede unde și de ce, fără valori (aceeași regulă ca la Rezultate). Ceilalți, nimic.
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
revoke all on function public.gesto_carantina() from public, anon, authenticated;
grant execute on function public.gesto_carantina() to authenticated;

-- Anunțul din prima dimineață: se schimbă o singură condiție. Dacă textul funcției nu mai este cel știut, migrarea se oprește.
do $p$ declare d text := pg_get_functiondef('horeca.gv_probleme(uuid,timestamptz)'::regprocedure);
  v text := 'j.stare in (''carantina'', ''de_lamurit'') and j.citiri >= 2 group by'; n text := 'j.stare in (''carantina'', ''de_lamurit'') and j.citiri >= 1 group by';
begin
  if position(n in d) > 0 then return; end if;
  if position(v in d) = 0 then raise exception 'gv_probleme s-a schimbat: verifică pragul de citiri'; end if;
  execute replace(d, v, n);
end $p$;

-- Ce rămânea tăcut. Un semnal pe lucru și pe săptămână; ce se rezolvă înainte de 18:00 nu mai pleacă.
create or replace function horeca.gesto_veghe(p_org uuid, p_acum timestamptz default now()) returns int language plpgsql security definer set search_path to '' as $f$
declare g horeca.gesto_legatura; acum timestamp; x record; chei text[] := '{}'; n int := 0;
begin
  select * into g from horeca.gesto_legatura where organization_id = p_org;
  if not found or not g.pornita or g.stare <> 'legat' then return 0; end if;       -- legătura căzută are deja anunțul ei
  select p_acum at time zone fus_orar into acum from horeca.organizations where id = p_org;
  for x in
    with m as (select l.id, l.nume, horeca.gv_zi_incheiata(p_org, l.id, p_acum) z from horeca.locatii l join horeca.surse_autoritare s on s.organization_id = l.organization_id and s.locatie_id = l.id and s.raport = 'vanzari_zi' and s.sursa = 'gesto' where l.organization_id = p_org and l.activa)
    select 'necitita|' || m.id || '|' || m.z c, format('%s, %s: vânzările nu s-au citit până la 8:00. Se reia singur; dacă rămâne, verifică legătura cu Gesto.', m.nume, to_char(m.z, 'DD.MM')) t
      from m where acum::time >= '08:00' and not exists (select 1 from horeca.vanzari_auto_zile v where v.organization_id = p_org and v.locatie_id = m.id and v.zi = m.z and v.stare <> 'eroare')
    union all select format('eroare|%s|%s|%s', m.id, v.zi, (acum::date - v.zi) / 7), format('%s, %s: ziua nu se poate citi din Gesto după %s încercări.', m.nume, to_char(v.zi, 'DD.MM'), v.incercari)
      from m join horeca.vanzari_auto_zile v on v.organization_id = p_org and v.locatie_id = m.id and v.zi < m.z and v.zi > m.z - g.zile_istoric where v.stare = 'eroare' and v.incercari >= 5
    union all select format('miscari|%s|%s', z.zi, (acum::date - z.zi) / 7), format('Mișcările de marfă din %s nu s-au citit după %s încercări.', to_char(z.zi, 'DD.MM'), z.incercari)
      from horeca.miscari_zile z where z.organization_id = p_org and z.gata_la is null and z.incercari >= 6 and z.zi >= acum::date - 36
    union all select format('amintire|%s|%s', q.id, floor(extract(epoch from p_acum - q.anuntata_la) / 604800)), 'Încă nelămurit. ' || q.text
      from horeca.vanzari_auto_probleme q where q.organization_id = p_org and q.inchisa_la is null and q.anuntata_la <= p_acum - interval '7 days'
  loop
    chei := chei || x.c;
    if not exists (select 1 from horeca.semnale s where s.organization_id = p_org and s.unitate = 'Gesto' and s.motiv = 'gesto_veghe' and s.cheie = x.c) then
      perform horeca.semnal(p_org, 'warning', 'Gesto', 'gesto_veghe', x.c, left(x.t, 400), p_acum); n := n + 1; end if;
  end loop;
  delete from horeca.semnale s where s.organization_id = p_org and s.unitate = 'Gesto' and s.motiv = 'gesto_veghe' and s.trimis_la is null and s.cheie <> all (chei);
  return n;
end $f$;
revoke all on function horeca.gesto_veghe(uuid, timestamptz) from public, anon, authenticated;

-- Pulsul. Se citește fără cont, deci nu spune nimic despre firmă sau oameni: merge paznicul și câte alerte de-ale lui nu au ajuns.
-- O alertă ajunsă pe telefon nu se mai repetă pe e-mail.
create or replace function public.rapoarte_puls(p_ore int default 13) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare merge boolean; n int; ore int := least(greatest(coalesce(p_ore, 13), 1), 48);
begin
  select exists (select 1 from (select d.jobid, d.status, d.start_time from cron.job_run_details d order by d.runid desc limit 500) r join cron.job j on j.jobid = r.jobid
    where j.jobname = 'paznic-livrare' and j.active and r.status = 'succeeded' and r.start_time > now() - interval '15 minutes') into merge;
  select count(*) into n from public.paznic_alerte a left join public.livrari_push l on l.notificare = a.notificare
    where a.la > now() - make_interval(hours => ore) and a.la < now() - interval '10 minutes' and coalesce(l.stare, '') <> 'ajunsa';
  return jsonb_build_object('bine', merge and n = 0, 'paznicul_merge', merge, 'alerte_neajunse', n);
end $f$;
revoke all on function public.rapoarte_puls(int) from public, anon, authenticated;
grant execute on function public.rapoarte_puls(int) to anon, authenticated;

do $p$ begin
  if to_regnamespace('cron') is null then raise notice 'pg_cron lipsește: veghea nu a fost programată.'; return; end if;
  perform cron.schedule('gesto-veghe', '10 * * * *', $c$select horeca.gesto_veghe(organization_id) from horeca.gesto_legatura$c$);
end $p$;
notify pgrst, 'reload schema';
commit;
