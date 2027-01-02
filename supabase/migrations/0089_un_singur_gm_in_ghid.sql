-- 0089 · Un singur GM în ghid. Merge peste 0078; schimbă numai ghidul, nu accesul nimănui.
-- Cine e în ghid_din_umbra își păstrează rolul și drepturile, dar ghidul nu trimite oamenii la el și nu îi dă nicio răspundere (A).
-- Cine e omul se scrie direct în bază, la aplicare: depozitul e public.
begin;
create table public.ghid_din_umbra (user_id uuid primary key, de_la timestamptz not null default now());   -- fără cheie străină spre profiles (vezi 0040)
alter table public.ghid_din_umbra enable row level security;
revoke all on public.ghid_din_umbra from public, anon, authenticated;
grant all on public.ghid_din_umbra to service_role;

create or replace function public.ghid_cine(u uuid, p_rol text, p_unde text) returns uuid[] language sql stable security definer set search_path to '' as $f$
  with eu as (select public.ghid_locul(u) loc, public.cmd_sectiile_omului(u) sectii), oameni as (
    select p.user_id from public.profiles p where p.active and p.user_id <> u and not exists (select 1 from public.ghid_din_umbra d where d.user_id = p.user_id) and p_rol in (select public.rolurile_omului(p.user_id)))
  select coalesce(array_agg(o.user_id), '{}') from oameni o, eu where case
    when p_unde = 'loc' and eu.loc is not null and p_rol = 'RL' then exists (select 1 from public.raspunde_de r where r.user_id = o.user_id and r.space_id = eu.loc)
    when p_unde = 'loc' and eu.loc is not null then public.ghid_locul(o.user_id) = eu.loc
      and (exists (select 1 from public.clockings c where c.user_id = o.user_id and c.clock_out is null and c.clock_in > now() - interval '18 hours')
        or exists (select 1 from public.shifts s where s.user_id = o.user_id and s.day = (now() at time zone 'Europe/Bucharest')::date))
    when p_unde = 'sectie' and cardinality(eu.sectii) > 0 then public.cmd_sectiile_omului(o.user_id) && eu.sectii
    else true end $f$;

create or replace function public.ghid_destinatari(u uuid, g public.ghid_randuri) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare r text; o uuid; vazut uuid[] := '{}'; j jsonb := '[]'; din_rezerva boolean := false;
begin
  foreach r in array g.catre loop
    foreach o in array public.ghid_cine(u, r, g.unde) loop if o <> all (vazut) then vazut := vazut || o; j := j || public.ghid_om(o, r); end if; end loop; end loop;
  if j = '[]' then din_rezerva := true;                      -- nu e nimeni: rezerva, apoi conducerea. Niciodată gol.
    foreach r in array g.rezerva || array['GM'] loop exit when j <> '[]';
      foreach o in array case when r = 'RL' and g.unde = 'loc' then public.ghid_cine(u, r, 'loc') else public.ghid_cine(u, r, 'oriunde') end loop   -- la magazin, rezerva e tot de la magazinul meu
        j := j || public.ghid_om(o, r); end loop; end loop;
    if j = '[]' then                                         -- titularul e chiar cel care citește: rămâne omul din umbră
      for o in select p.user_id from public.profiles p join public.ghid_din_umbra d using (user_id) where p.active and p.user_id <> u and 'GM' in (select public.rolurile_omului(p.user_id)) loop
        j := j || public.ghid_om(o, 'GM'); end loop; end if; end if;
  return jsonb_build_object('oameni', j, 'rezerva', din_rezerva);
end $f$;

create or replace function public.ghid_al_omului(u uuid) returns jsonb language sql stable security definer set search_path to '' as $f$
  with mine as (select r.code, r.name, (r.code = p.role_code) as principal, r.position from public.profiles p, public.roles r where p.user_id = u and p.active and r.code in (select public.rolurile_omului(u))),
  toate as (select g, m.principal, m.position, m.name, m.code,
      (g.fel = 'anunt' and g.catre <@ array(select code from mine)) as la_mine from public.ghid_randuri g join mine m on m.code = g.rol where g.activ),
  unice as (select distinct on ((g).fel, lower((g).cheie)) * from toate                -- aceeași situație în două roluri: rămâne rândul care nu mă trimite la mine
    order by (g).fel, lower((g).cheie), la_mine, principal desc, position),
  bune as (select * from unice x where not ((g).fel = 'fac' and exists (select 1 from unice y where (y.g).fel = 'raspund' and lower((y.g).cheie) = lower((x.g).cheie))))
  select jsonb_build_object(
    'nume', (select full_name from public.profiles where user_id = u),
    'roluri', coalesce((select jsonb_agg(name order by principal desc, position) from mine), '[]'),
    'coduri', coalesce((select jsonb_agg(code order by principal desc, position) from mine), '[]'),
    'regula', (select (g).text from toate where (g).fel = 'regula' order by principal desc, position limit 1),
    'fac', coalesce((select jsonb_agg(jsonb_build_object('text', (g).text, 'cand', (g).cand, 'cat', (g).cat, 'verificare', (g).verificare, 'rol', name, 'cod', code, 'principal', principal) order by principal desc, position, (g).pozitie, (g).id) from bune where (g).fel = 'fac'), '[]'),
    'raspund', coalesce((select jsonb_agg(jsonb_build_object('text', (g).text, 'cand', (g).cand, 'cat', (g).cat, 'verificare', (g).verificare, 'rol', name, 'cod', code, 'principal', principal) order by principal desc, position, (g).pozitie, (g).id) from bune where (g).fel = 'raspund' and not exists (select 1 from public.ghid_din_umbra d where d.user_id = u)), '[]'),
    'anunt', coalesce((select jsonb_agg(jsonb_build_object('daca', (g).text, 'urgent', (g).urgent, 'mesaj', (g).mesaj, 'rol', name, 'cod', code, 'principal', principal) || public.ghid_destinatari(u, g) order by (g).urgent desc, principal desc, position, (g).pozitie, (g).id) from bune where (g).fel = 'anunt'), '[]')) $f$;

create or replace function public.ghid_editor(p_rol text default null) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
begin
  if not public.ghid_pot_edita() then raise exception 'Ghidul îl schimbă conducerea.' using errcode = '42501'; end if;
  return jsonb_build_object(
    'roluri', (select jsonb_agg(jsonb_build_object('cod', r.code, 'nume', r.name, 'randuri', (select count(*) from public.ghid_randuri g where g.rol = r.code and g.activ),
      'oameni', (select count(*) from public.profiles p where p.active and r.code in (select public.rolurile_omului(p.user_id)))) order by r.position, r.code) from public.roles r),
    'randuri', coalesce((select jsonb_agg(to_jsonb(g) order by array_position(array['regula','fac','raspund','anunt'], g.fel), g.pozitie, g.id) from public.ghid_randuri g where g.rol = p_rol and g.activ), '[]'),
    'atentie', coalesce((select jsonb_agg(t) from (
      select 'Rolul ' || r.name || ' are oameni, dar nu are ghid.' t from public.roles r where not exists (select 1 from public.ghid_randuri g where g.rol = r.code and g.activ) and exists (select 1 from public.profiles p where p.active and r.code in (select public.rolurile_omului(p.user_id)))
      union all select 'La „' || g.text || '” răspund ' || n || ' oameni (' || (select name from public.roles where code = g.rol) || '), nu unul singur.' from public.ghid_randuri g, lateral (select count(*) n from public.profiles p where p.active and g.rol in (select public.rolurile_omului(p.user_id))) c where g.activ and g.fel = 'raspund' and g.unde = 'oriunde' and g.rol <> 'GM' and n > 1
      union all select 'Conducerea are ' || count(*) || ' oameni: hotărâți cine semnează fiecare aprobare.' from public.profiles p where p.active and 'GM' in (select public.rolurile_omului(p.user_id)) and not exists (select 1 from public.ghid_din_umbra d where d.user_id = p.user_id) having count(*) > 1
      union all select 'La „' || g.text || '” nu răspunde nimeni: rolul ' || (select name from public.roles where code = g.rol) || ' nu are niciun om.' from public.ghid_randuri g where g.activ and g.fel = 'raspund' and not exists (select 1 from public.profiles p where p.active and g.rol in (select public.rolurile_omului(p.user_id)))
      union all select 'Situația „' || g.text || '” (' || (select name from public.roles where code = g.rol) || ') trimite la ' || (select name from public.roles where code = x) || ', unde nu e niciun om.' from public.ghid_randuri g, unnest(g.catre) x where g.activ and not exists (select 1 from public.profiles p where p.active and x in (select public.rolurile_omului(p.user_id)))) a), '[]'));
end $f$;
commit;
