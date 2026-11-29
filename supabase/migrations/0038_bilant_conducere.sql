-- 0038 · Conducerea: bilanț dimineața și seara, pe loc doar ce cere o decizie
--
-- GM și asistentul executiv (cine e admin sau vede tot) nu mai primesc câte o notificare la fiecare
-- clock-in, clock-out, fișă terminată, pas nefăcut, bifă, comandă obișnuită sau mutare în orar.
-- Primesc:
--   · la 10:00 „Deschiderea de azi”: pe fiecare locație, cine a venit, cine lipsește, fișa de deschidere;
--   · la 21:30 „Bilanțul zilei”: prezența, sarcinile, cifrele și problemele fiecărei locații;
--   · pe loc: semnalările, comenzile cu probleme (refuzate, târzii, anulate), livrările cu probleme,
--     produsele sub standard, omul care lipsește la 10 minute după începutul turei și fișa de
--     deschidere sau de închidere neterminată la termen.
-- Pagina Bilanț arată aceleași lucruri, pe zile. Responsabilii primesc totul ca până acum.
-- Se poate rula de mai multe ori. Cere 0037.

create or replace function public.e_conducere(u uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles p join public.roles r on r.code = p.role_code where p.user_id = u and p.active and (r.is_admin or r.sees_all))
$$;
revoke all on function public.e_conducere(uuid) from public, anon, authenticated;

-- Rutina nu mai ajunge la conducere una câte una (o găsește în bilanț și în panou).
create or replace function public.notificari_conducere()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not public.e_conducere(new.user_id) then return new; end if;
  if new.kind in ('clock_in', 'clock_out', 'fisa_gata', 'pas_nefacut', 'agenda', 'rezumat', 'comanda')
     or (new.kind = 'orar' and new.url is distinct from '#/tura')
     or (new.kind = 'livrare' and new.title not like 'Problemă%')
     or (new.kind = 'standard' and new.title not like 'Produs sub standard%') then
    return null;
  end if;
  return new;
end $$;
revoke all on function public.notificari_conducere() from public, anon, authenticated;
drop trigger if exists b_conducere_fara_rutina on public.notifications;
create trigger b_conducere_fara_rutina before insert on public.notifications for each row execute function public.notificari_conducere();

-- Un mesaj important, pe loc, către toată conducerea (fără cel care a făcut acțiunea).
create or replace function public.anunta_conducerea(p_fara uuid, p_title text, p_body text, p_url text, p_space text)
returns void language sql security definer set search_path = public as $$
  insert into public.notifications (user_id, kind, title, body, url, space_id)
  select p.user_id, 'important', p_title, left(p_body, 400), p_url, p_space
  from public.profiles p join public.roles r on r.code = p.role_code
  where p.active and (r.is_admin or r.sees_all) and p.user_id is distinct from p_fara
$$;
revoke all on function public.anunta_conducerea(uuid, text, text, text, text) from public, anon, authenticated;

-- Comenzile cu probleme: refuzată de o secție, trimisă după ora-limită, anulată.
create or replace function public.cmd_probleme_la_conducere()
returns trigger language plpgsql security definer set search_path = public as $$
declare c public.cmd_comenzi; cine text := coalesce(public.nume_om(auth.uid()), ''); ce text;
begin
  if tg_table_name = 'cmd_comenzi' then
    if new.stare = 'anulata' and old.stare is distinct from 'anulata' then
      perform public.anunta_conducerea(auth.uid(), 'Comandă anulată · ' || to_char(new.zi, 'DD.MM'),
        coalesce(nullif(new.client_nume, ''), public.nume_loc(new.space_id), 'Comandă') || coalesce(' · ' || nullif(new.motiv, ''), '') || ' · de ' || cine, '#/comenzi?zi=' || new.zi, new.space_id);
    end if;
    return new;
  end if;
  select * into c from public.cmd_comenzi where id = new.comanda_id;
  ce := coalesce(nullif(c.client_nume, ''), public.nume_loc(c.space_id), 'Comandă');
  if tg_op = 'UPDATE' and new.stare = 'refuzata' and old.stare is distinct from 'refuzata' then
    perform public.anunta_conducerea(auth.uid(), 'Comandă refuzată · ' || to_char(c.zi, 'DD.MM'),
      ce || ': ' || new.produs_nume || ' (' || (select nume from public.cmd_sectii where cod = new.sectie) || ')' || coalesce(' · ' || nullif(new.raspuns, ''), '') || ' · de ' || cine,
      '#/comenzi?zi=' || c.zi, c.space_id);
  elsif tg_op = 'INSERT' and new.tarzie and public.o_data('cmd-tarzie:' || new.comanda_id) then
    perform public.anunta_conducerea(auth.uid(), 'Comandă după ora-limită · ' || to_char(c.zi, 'DD.MM'), ce || ' · trimisă de ' || cine, '#/comenzi?zi=' || c.zi, c.space_id);
  end if;
  return new;
exception when others then
  raise warning 'cmd_probleme_la_conducere: %', sqlerrm;
  return new;
end $$;
revoke all on function public.cmd_probleme_la_conducere() from public, anon, authenticated;
do $$ begin
  if to_regclass('public.cmd_linii') is not null then
    drop trigger if exists probleme_la_conducere on public.cmd_linii;
    create trigger probleme_la_conducere after insert or update on public.cmd_linii for each row execute function public.cmd_probleme_la_conducere();
    drop trigger if exists probleme_la_conducere on public.cmd_comenzi;
    create trigger probleme_la_conducere after update on public.cmd_comenzi for each row execute function public.cmd_probleme_la_conducere();
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- Bilanțul unei zile, pe locații
-- ---------------------------------------------------------------------------
create or replace function public.bilant_date(p_zi date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; ora time := (now() at time zone 'Europe/Bucharest')::time;
begin
  return jsonb_build_object('zi', p_zi, 'azi', azi, 'acum', to_char(ora, 'HH24:MI'), 'locatii', coalesce((select jsonb_agg(x.l order by x.tip, x.pos) from (
    select s.type as tip, s.position as pos, jsonb_build_object('id', s.id, 'nume', public.nume_loc(s.id), 'tip', s.type,
      -- prezența: fiecare tură din orar, cu pontajul omului la locația asta
      'prezenta', coalesce((select jsonb_agg(jsonb_build_object('nume', p.full_name, 'rol', p.role_code, 'program', to_char(t.starts, 'HH24:MI') || '–' || to_char(t.ends, 'HH24:MI'), 'deschide', t.opens,
            'venit', to_char(c.clock_in at time zone 'Europe/Bucharest', 'HH24:MI'), 'plecat', to_char(c.clock_out at time zone 'Europe/Bucharest', 'HH24:MI'),
            'intarziere', case when c.clock_in is not null then greatest(0, round(extract(epoch from ((c.clock_in at time zone 'Europe/Bucharest')::time - t.starts)) / 60))::int end,
            'stare', case when c.clock_in is null then case when p_zi < azi or t.starts <= ora then 'lipsa' else 'urmeaza' end
                          when c.clock_out is null then case when p_zi < azi then 'fara_clockout' else 'in_tura' end else 'plecat' end) order by t.starts, p.full_name)
          from public.shifts t join public.profiles p on p.user_id = t.user_id
          left join lateral (select k.clock_in, k.clock_out from public.clockings k where k.user_id = t.user_id and k.space_id = s.id
                             and (k.clock_in at time zone 'Europe/Bucharest')::date = p_zi order by k.clock_in limit 1) c on true
          where t.space_id = s.id and t.day = p_zi), '[]'),
      'neprogramati', coalesce((select jsonb_agg(distinct p.full_name) from public.clockings k join public.profiles p on p.user_id = k.user_id
          where k.space_id = s.id and (k.clock_in at time zone 'Europe/Bucharest')::date = p_zi
            and not exists (select 1 from public.shifts t where t.user_id = k.user_id and t.day = p_zi and t.space_id = s.id)), '[]'),
      'deschis_la', (select to_char(min(k.clock_in) at time zone 'Europe/Bucharest', 'HH24:MI') from public.clockings k where k.space_id = s.id and (k.clock_in at time zone 'Europe/Bucharest')::date = p_zi),
      -- sarcinile: fișele zilei, agenda responsabilului, verificarea de standard
      'fise', coalesce((select jsonb_agg(jsonb_build_object('titlu', r.title, 'gata', r.finished_at is not null, 'la', to_char(r.finished_at at time zone 'Europe/Bucharest', 'HH24:MI'),
            'pasi', jsonb_array_length(r.steps), 'facuti', (select count(*) from public.checklist_marks m where m.run_id = r.id and m.status = 'facut'),
            'nefacuti', (select count(*) from public.checklist_marks m where m.run_id = r.id and m.status = 'nefacut')) order by r.started_at)
          from public.checklist_runs r where r.space_id = s.id and r.day = p_zi), '[]'),
      'agenda', case when s.type = 'magazin' and to_regclass('public.agenda_sarcini') is not null then (select jsonb_build_object(
            'gata', count(*) filter (where q.st ->> 'stare' = 'gata' and q.ritm = 'zilnic'), 'toate', count(*) filter (where q.ritm = 'zilnic'),
            'nefacute', coalesce(jsonb_agg(q.titlu order by q.position) filter (where q.st ->> 'stare' in ('azi', 'intarziata')), '[]'))
          from (select a.titlu, a.ritm, a.position, public.agenda_stare(a, s.id, p_zi) as st from public.agenda_sarcini a where a.activ) q) end,
      'standarde', case when to_regclass('public.std_verificari') is not null then (select jsonb_build_object('verificate', count(*), 'in_standard', count(*) filter (where v.ok),
            'sub', coalesce(jsonb_agg(pr.nume order by pr.nume) filter (where not v.ok), '[]'))
          from public.std_verificari v join public.std_produse pr on pr.id = v.produs_id where v.space_id = s.id and v.zi = p_zi) end,
      -- cifrele
      'incasari', case when s.type = 'magazin' then public.incasari_j(s.id, p_zi) end,
      'incasari_sapt', case when s.type = 'magazin' then public.incasari_j(s.id, p_zi - 7) end,
      -- problemele
      'semnalari', (select jsonb_build_object('noi', count(*) filter (where (g.created_at at time zone 'Europe/Bucharest')::date = p_zi),
            'deschise', count(*) filter (where g.status in ('deschisa', 'in_lucru')), 'urgente', count(*) filter (where g.urgent and g.status in ('deschisa', 'in_lucru')),
            'lista', coalesce(jsonb_agg(left(g.text, 120) order by g.urgent desc, g.created_at desc) filter (where (g.created_at at time zone 'Europe/Bucharest')::date = p_zi), '[]'))
          from public.semnalari g where g.space_id = s.id and not g.privata),
      'refuzate', coalesce((select jsonb_agg(l.produs_nume || coalesce(' · ' || nullif(l.raspuns, ''), '') order by l.raspuns_la)
          from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id
          where c.space_id = s.id and l.stare = 'refuzata' and (l.raspuns_la at time zone 'Europe/Bucharest')::date = p_zi), '[]'),
      'livrari_probleme', coalesce((select jsonb_agg(v.titlu || coalesce(' · ' || nullif(v.problema, ''), '') order by v.facut_la)
          from public.livrari v where v.space_id = s.id and v.zi = p_zi and v.stare = 'problema'), '[]')) as l
    from public.spaces s where s.type in ('magazin', 'productie')) x), '[]'));
end $$;
revoke all on function public.bilant_date(date) from public, anon, authenticated;

create or replace function public.bilant_zi(p_zi date default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.sees_all() then raise exception 'Bilanțul e pentru conducere.'; end if;
  return public.bilant_date(coalesce(p_zi, (now() at time zone 'Europe/Bucharest')::date));
end $$;
revoke all on function public.bilant_zi(date) from public, anon;
grant execute on function public.bilant_zi(date) to authenticated;

-- Textul scurt al bilanțului, pentru notificare: un rând pe locație.
create or replace function public.bilant_text(p_fel text, d jsonb)
returns text language sql stable as $$
  select string_agg(l ->> 'nume' || ': ' || nullif(concat_ws(' · ',
    case when p_fel = 'dimineata' then
      case when l ->> 'deschis_la' is not null then 'deschis ' || (l ->> 'deschis_la') else 'NEDESCHIS' end end,
    case when p_fel = 'seara' and l -> 'incasari' ->> 'incasari' is not null then
      replace(to_char((l -> 'incasari' ->> 'incasari')::numeric, 'FM999G999G990'), ',', '.') || ' lei, ' || (l -> 'incasari' ->> 'bonuri') || ' bonuri'
      || coalesce(' (' || case when (l -> 'incasari' ->> 'incasari')::numeric >= (l -> 'incasari_sapt' ->> 'incasari')::numeric then '+' else '' end
         || round(((l -> 'incasari' ->> 'incasari')::numeric / nullif((l -> 'incasari_sapt' ->> 'incasari')::numeric, 0) - 1) * 100) || '%)', '')
      when p_fel = 'seara' and l ->> 'tip' = 'magazin' then 'încasări nescrise' end,
    (select 'prezență ' || count(*) filter (where p ->> 'venit' is not null) || '/' || count(*)
       || coalesce(' · lipsesc: ' || string_agg(p ->> 'nume', ', ') filter (where p ->> 'stare' = 'lipsa'), '')
       || coalesce(' · întârziați: ' || string_agg(p ->> 'nume' || ' ' || (p ->> 'intarziere') || ' min', ', ') filter (where (p ->> 'intarziere')::int > 5), '')
       || case when p_fel = 'seara' then coalesce(' · fără clock-out: ' || string_agg(p ->> 'nume', ', ') filter (where p ->> 'stare' in ('in_tura', 'fara_clockout')), '') else '' end
     from jsonb_array_elements(l -> 'prezenta') p where p ->> 'stare' <> 'urmeaza' having count(*) > 0),
    (select case when count(*) filter (where (f ->> 'gata')::boolean) = count(*) then 'fișe ' || count(*) || '/' || count(*)
                 else 'fișe ' || count(*) filter (where (f ->> 'gata')::boolean) || '/' || count(*) end
       || coalesce(' · ' || nullif(sum((f ->> 'nefacuti')::int), 0) || ' pași nefăcuți', '')
     from jsonb_array_elements(l -> 'fise') f having count(*) > 0),
    case when p_fel = 'seara' and l -> 'agenda' is not null and (l -> 'agenda' ->> 'toate')::int > 0 then 'agenda ' || (l -> 'agenda' ->> 'gata') || '/' || (l -> 'agenda' ->> 'toate') end,
    case when p_fel = 'seara' and (l -> 'standarde' ->> 'verificate')::int > 0 then 'standarde ' || (l -> 'standarde' ->> 'in_standard') || '/' || (l -> 'standarde' ->> 'verificate') end,
    case when (l -> 'semnalari' ->> 'deschise')::int > 0 then (l -> 'semnalari' ->> 'deschise') || ' semnalări deschise' end,
    case when p_fel = 'seara' and jsonb_array_length(l -> 'refuzate') > 0 then jsonb_array_length(l -> 'refuzate') || ' rânduri de comandă refuzate' end,
    case when p_fel = 'seara' and jsonb_array_length(l -> 'livrari_probleme') > 0 then jsonb_array_length(l -> 'livrari_probleme') || ' livrări cu probleme' end
  ), ''), E'\n' order by ord)
  from jsonb_array_elements(d -> 'locatii') with ordinality as t(l, ord)
  where p_fel = 'seara' or jsonb_array_length(l -> 'prezenta') > 0 or l ->> 'deschis_la' is not null
$$;

create or replace function public.bilant_trimite(p_fel text)
returns int language plpgsql security definer set search_path = public as $$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; d jsonb := public.bilant_date(azi); t text := public.bilant_text(p_fel, d); n int;
begin
  if coalesce(t, '') = '' then return 0; end if;
  insert into public.notifications (user_id, kind, title, body, url)
  select p.user_id, 'bilant', case p_fel when 'dimineata' then 'Deschiderea de azi' else 'Bilanțul zilei' end || ' · ' || to_char(azi, 'DD.MM'), left(t, 1500), '#/bilant?zi=' || azi
  from public.profiles p join public.roles r on r.code = p.role_code where p.active and (r.is_admin or r.sees_all);
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.bilant_trimite(text) from public, anon, authenticated;

-- Rulează la 5 minute; trimite la 10:00 și la 21:30 (ora României), o singură dată fiecare.
create or replace function public.bilant_la_ora()
returns void language plpgsql security definer set search_path = public as $$
declare acum timestamp := now() at time zone 'Europe/Bucharest';
begin
  if acum::time >= '10:00' and acum::time < '10:30' and public.o_data('bilant:dimineata:' || acum::date) then perform public.bilant_trimite('dimineata'); end if;
  if acum::time >= '21:30' and acum::time < '22:00' and public.o_data('bilant:seara:' || acum::date) then perform public.bilant_trimite('seara'); end if;
end $$;
revoke all on function public.bilant_la_ora() from public, anon, authenticated;

do $$ begin
  perform cron.unschedule('bilant-conducere') where exists (select 1 from cron.job where jobname = 'bilant-conducere');
  perform cron.schedule('bilant-conducere', '*/5 * * * *', 'select public.bilant_la_ora()');
exception when undefined_table or undefined_function or invalid_schema_name then
  raise notice 'pg_cron nu e disponibil: bilanțul nu pleacă singur';
end $$;

notify pgrst, 'reload schema';
