-- 0098: ora-limită B2B, pe secție. În planul secției intră numai comenzile confirmate; după ora-limită, orice cerere trece întâi pe la secție.
-- Regula pornește pe secție, când conducerea aprobă ora ei. Fără o oră aprobată („de stabilit”), totul rămâne ca înainte. Ora magazinelor (cmd_setari.ora_limita) nu se schimbă.
-- Cere 0073, 0076 și 0083. Întoarcere: supabase/revenire/0098_inapoi.sql.
begin;

-- ===== 1. Ora fiecărei secții: o propune secția sau B2B, o aprobă numai GM =====
create table public.cmd_limite_b2b (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), sectie text not null references public.cmd_sectii(cod),
  zile_inainte int not null check (zile_inainte between 0 and 14), ora time not null,
  status text not null default 'propus' check (status in ('propus','aprobat','respins','inlocuit','oprit')),
  propus_de uuid default auth.uid() references public.profiles(user_id) on delete set null, propus_la timestamptz not null default now(),
  decis_de uuid references public.profiles(user_id) on delete set null, decis_la timestamptz);
create unique index cmd_limite_b2b_una on public.cmd_limite_b2b (organization_id, sectie) where status = 'aprobat';
create unique index cmd_limite_b2b_asteapta on public.cmd_limite_b2b (organization_id, sectie) where status = 'propus';

-- Ce s-a schimbat în planul închis: cantitatea veche și cea nouă, cine și când.
create table public.cmd_plan_istoric (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), comanda_id bigint not null, linie_id bigint not null, zi date not null, sectie text not null, produs text not null, unitate text not null,
  vechi numeric, nou numeric, motiv text not null default '', de uuid default auth.uid() references public.profiles(user_id) on delete set null, la timestamptz not null default now());
do $$ declare t text; begin foreach t in array array['public.cmd_limite_b2b','public.cmd_plan_istoric'] loop
  execute format('alter table %s enable row level security', t); execute format('revoke all on %s from public, anon, authenticated', t); end loop; end $$;   -- fără politici: se intră numai prin funcții

-- Cantitatea din plan stă separat de cea cerută: o schimbare târzie nu mișcă planul până nu răspunde secția.
alter table public.cmd_linii add column plan_cantitate numeric, add column plan_detalii text, add column plan_la timestamptz, add column cerere_refuzata numeric;

-- null = de stabilit
create function horeca.b2b_limita_la(p_sectie text, p_zi date) returns timestamptz language sql stable security definer set search_path to '' as $f$
  select (p_zi - x.zile_inainte + x.ora) at time zone 'Europe/Bucharest' from public.cmd_limite_b2b x where x.organization_id = public.cmag_org() and x.sectie = p_sectie and x.status = 'aprobat' $f$;
create function horeca.b2b_inchis(p_sectie text, p_zi date, p_acum timestamptz default now()) returns boolean language sql stable security definer set search_path to '' as $f$
  select coalesce(p_acum >= horeca.b2b_limita_la(p_sectie, p_zi), false) $f$;
-- Când se închide prima secție din comandă; unde ora secției e de stabilit, rămâne ora comună.
create function horeca.b2b_inchide_comanda(p_id bigint) returns timestamptz language sql stable security definer set search_path to '' as $f$
  select min(coalesce(horeca.b2b_limita_la(l.sectie, c.zi), (c.zi - 1 + s.ora_limita) at time zone 'Europe/Bucharest')) from public.cmd_comenzi c join public.cmd_linii l on l.comanda_id = c.id join public.cmd_setari s on s.id = 1 where c.id = p_id $f$;
-- Linii care nu au intrat în plan până la oră și la care secția a răspuns înainte de închidere: răspunsul ei nu mai e valabil.
create function horeca.b2b_scapate(p_id bigint, p_acum timestamptz default now()) returns setof bigint language sql stable security definer set search_path to '' as $f$
  select l.id from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id where c.id = p_id and c.fel = 'b2b' and c.stare = 'trimisa' and l.stare = 'confirmata' and l.plan_cantitate is null
    and horeca.b2b_inchis(l.sectie, c.zi, p_acum) and l.raspuns_la < horeca.b2b_limita_la(l.sectie, c.zi) $f$;
create function horeca.b2b_tarzie(p jsonb) returns boolean language sql stable security definer set search_path to '' as $f$
  select coalesce(bool_or(coalesce(now() >= horeca.b2b_limita_la(x.s, (p->>'zi')::date), public.cmd_tarzie((p->>'zi')::date))), false)
  from (select coalesce((select q.sectie from public.cmd_produse q where q.id = nullif(l->>'produs_id', '')::bigint), l->>'sectie') s from jsonb_array_elements(p->'linii') l) x $f$;

-- ===== 2. Regula stă pe linie, nu pe ecran: orice drum care scrie o comandă trece pe aici =====
create function public.cmd_linie_b2b() returns trigger language plpgsql security definer set search_path to '' as $f$
declare c public.cmd_comenzi; lim timestamptz; inchis boolean; continut boolean;
begin
  select * into c from public.cmd_comenzi where id = new.comanda_id; if c.fel is distinct from 'b2b' then return new; end if;
  lim := horeca.b2b_limita_la(new.sectie, c.zi); inchis := coalesce(now() >= lim, false);
  if tg_op = 'INSERT' then if lim is not null then new.tarzie := inchis; end if; return new; end if;
  continut := (new.produs_nume, new.cantitate, new.unitate, new.detalii, new.sectie) is distinct from (old.produs_nume, old.cantitate, old.unitate, old.detalii, old.sectie);
  if continut then
    if old.plan_cantitate is not null and horeca.b2b_inchis(old.sectie, c.zi) then
      if (new.produs_nume, new.unitate, new.sectie) is distinct from (old.produs_nume, old.unitate, old.sectie) then raise exception 'Planul s-a închis. La % se mai poate cere numai altă cantitate. Pentru alt produs, scoate rândul și adaugă unul nou.', old.produs_nume; end if;
    else new.plan_cantitate := null; new.plan_detalii := null; new.plan_la := null; end if;
    new.cerere_refuzata := null; if lim is not null then new.tarzie := inchis; end if;
  elsif new.stare = 'noua' and old.stare <> 'noua' and lim is not null then new.tarzie := inchis; end if;
  if new.stare = 'refuzata' and old.stare = 'confirmata' and old.cerere_refuzata is not null and not continut and new.raspuns = old.raspuns then new.stare := 'confirmata'; end if;   -- același refuz, trimis de două ori
  if new.stare is distinct from old.stare and not continut and new.plan_cantitate is not null then
    if new.stare = 'confirmata' then new.plan_cantitate := new.cantitate; new.plan_detalii := new.detalii; new.plan_la := now();                       -- secția poate: planul se schimbă acum
    elsif new.stare = 'refuzata' and old.stare = 'noua' and inchis and (new.cantitate, new.detalii) is distinct from (new.plan_cantitate, new.plan_detalii) then   -- nu poate: rămâne ce era în plan
      new.cerere_refuzata := new.cantitate; new.cantitate := new.plan_cantitate; new.detalii := new.plan_detalii; new.stare := 'confirmata';
    elsif new.stare = 'refuzata' then new.plan_cantitate := null; new.plan_detalii := null; new.plan_la := null; end if;
  end if;
  return new;
end $f$;
create trigger cmd_linie_b2b before insert or update on public.cmd_linii for each row execute function public.cmd_linie_b2b();

-- Pune în plan ce e confirmat și de secție, și de client. Se cheamă și când comanda revine exact la ce confirmase clientul.
create function horeca.b2b_pune_in_plan(p_id bigint) returns void language plpgsql security definer set search_path to '' as $f$
begin
  if not exists (select 1 from public.cmd_linii where comanda_id = p_id and stare = 'confirmata' and plan_cantitate is null) then return; end if;
  if not exists (select 1 from public.cmd_comenzi c where c.id = p_id and c.fel = 'b2b' and c.stare = 'trimisa' and c.confirmat_amprenta = horeca.cb2b_amprenta(c.id) and (horeca.cb2b_avans(c.id)->>'ok')::boolean)
    or exists (select 1 from public.cmd_linii where comanda_id = p_id and stare <> 'confirmata') then return; end if;
  update public.cmd_linii set plan_cantitate = cantitate, plan_detalii = detalii, plan_la = now() where comanda_id = p_id and plan_cantitate is null and id not in (select horeca.b2b_scapate(p_id));
end $f$;
create function public.cmd_linie_plan_urma() returns trigger language plpgsql security definer set search_path to '' as $f$
declare c public.cmd_comenzi;
begin
  if tg_op = 'UPDATE' and new.stare = 'confirmata' and old.stare <> 'confirmata' then perform horeca.b2b_pune_in_plan(new.comanda_id); end if;
  if tg_op = 'UPDATE' and new.plan_cantitate is not distinct from old.plan_cantitate then return null; end if;
  select * into c from public.cmd_comenzi where id = old.comanda_id;
  if c.fel = 'b2b' and horeca.b2b_inchis(old.sectie, c.zi) and (tg_op = 'UPDATE' or old.plan_cantitate is not null) then
    insert into public.cmd_plan_istoric (organization_id, comanda_id, linie_id, zi, sectie, produs, unitate, vechi, nou, motiv)
    values (public.cmag_org(), old.comanda_id, old.id, c.zi, old.sectie, old.produs_nume, old.unitate, old.plan_cantitate, case when tg_op = 'UPDATE' then new.plan_cantitate end, case when tg_op = 'DELETE' then 'rând scos din comandă' else new.raspuns end); end if;
  return null;
end $f$;
create trigger cmd_linie_plan_urma after update or delete on public.cmd_linii for each row execute function public.cmd_linie_plan_urma();

-- Comanda: confirmarea clientului o pune în plan; ziua schimbată o scoate din ziua veche.
create function public.cmd_comanda_b2b_ora() returns trigger language plpgsql security definer set search_path to '' as $f$
begin
  if new.confirmat_la is not null and exists (select 1 from horeca.b2b_scapate(new.id)) then raise exception 'Planul s-a închis înainte de confirmare. Întreabă întâi producția dacă mai poate.'; end if; return new;
end $f$;
create trigger cmd_comanda_b2b_ora before update of confirmat_la on public.cmd_comenzi for each row when (new.fel = 'b2b') execute function public.cmd_comanda_b2b_ora();
create function public.cmd_comanda_b2b_plan() returns trigger language plpgsql security definer set search_path to '' as $f$
begin
  if new.zi is distinct from old.zi then
    insert into public.cmd_plan_istoric (organization_id, comanda_id, linie_id, zi, sectie, produs, unitate, vechi, motiv) select public.cmag_org(), new.id, l.id, old.zi, l.sectie, l.produs_nume, l.unitate, l.plan_cantitate, 'comanda s-a mutat în altă zi'
      from public.cmd_linii l where l.comanda_id = new.id and l.plan_cantitate is not null and horeca.b2b_inchis(l.sectie, old.zi);
    update public.cmd_linii set plan_cantitate = null, plan_detalii = null, plan_la = null, cerere_refuzata = null where comanda_id = new.id and plan_cantitate is not null; perform horeca.b2b_pune_in_plan(new.id);
  elsif new.stare = 'anulata' and old.stare <> 'anulata' then
    insert into public.cmd_plan_istoric (organization_id, comanda_id, linie_id, zi, sectie, produs, unitate, vechi, motiv) select public.cmag_org(), new.id, l.id, new.zi, l.sectie, l.produs_nume, l.unitate, l.plan_cantitate, 'comandă anulată: ' || new.motiv
      from public.cmd_linii l where l.comanda_id = new.id and l.plan_cantitate is not null and horeca.b2b_inchis(l.sectie, new.zi);
  elsif (new.confirmat_la, new.confirmat_amprenta) is distinct from (old.confirmat_la, old.confirmat_amprenta) and new.confirmat_la is not null then
    update public.cmd_linii set plan_cantitate = cantitate, plan_detalii = detalii, plan_la = now() where comanda_id = new.id and stare = 'confirmata' and plan_cantitate is distinct from cantitate;
  end if; return null;
end $f$;
create trigger cmd_comanda_b2b_plan after update on public.cmd_comenzi for each row when (new.fel = 'b2b') execute function public.cmd_comanda_b2b_plan();
-- Avansul scos: cât planul e deschis, comanda iese din el până e confirmată din nou. După închidere rămâne, iar conducerea este deja anunțată.
create function public.cmd_avans_b2b_plan() returns trigger language plpgsql security definer set search_path to '' as $f$
begin
  if new.anulat_la is not null and old.anulat_la is null and not (horeca.cb2b_avans(new.comanda_id)->>'ok')::boolean then
    update public.cmd_linii l set plan_cantitate = null, plan_detalii = null, plan_la = null from public.cmd_comenzi c where c.id = l.comanda_id and c.id = new.comanda_id and l.plan_cantitate is not null and not horeca.b2b_inchis(l.sectie, c.zi);
    update public.cmd_comenzi set confirmat_la = null, confirmat_amprenta = null where id = new.comanda_id; end if; return null;
end $f$;
create trigger cmd_avans_b2b_plan after update of anulat_la on public.cmd_avansuri for each row execute function public.cmd_avans_b2b_plan();
-- Comenzile deja confirmate sunt în plan și după aprobarea primei ore.
update public.cmd_linii l set plan_cantitate = l.cantitate, plan_detalii = l.detalii, plan_la = c.confirmat_la from public.cmd_comenzi c where c.id = l.comanda_id and c.fel = 'b2b' and c.stare = 'trimisa' and c.confirmat_la is not null and l.stare = 'confirmata' and c.confirmat_amprenta = horeca.cb2b_amprenta(c.id);

-- ===== 3. Planul secției citește numai ce e în plan =====
create view horeca.b2b_plan_linii as
  select l.id, l.comanda_id, l.produs_id, l.produs_nume, l.sectie, case when r.da then l.plan_cantitate else l.cantitate end cantitate, l.unitate, l.stare, l.gata_la
  from public.cmd_linii l join public.cmd_comenzi c on c.id = l.comanda_id cross join lateral (select c.fel = 'b2b' and horeca.b2b_limita_la(l.sectie, c.zi) is not null da) r where not r.da or l.plan_cantitate is not null;
revoke all on horeca.b2b_plan_linii from public, anon, authenticated;

do $$ declare d text; n text; x record; begin
  for x in select * from (values
    ('horeca.fabrica_plan(text,date)', 'join public.cmd_linii k on', 'join horeca.b2b_plan_linii k on'),
    ('horeca.cb2b_stare(bigint,timestamptz)', 'p_acum at time zone ''Europe/Bucharest'' >= c.zi - 1 + s.ora_limita', 'p_acum >= horeca.b2b_inchide_comanda(c.id)'),
    ('horeca.cb2b_comenzi(timestamptz)', 'when etapa = ''asteapta_productia'' and zi <= azi + 1 then', 'when etapa = ''asteapta_productia'' and (zi <= azi + 1 or exists (select 1 from public.cmd_linii q where q.comanda_id = b.id and q.stare = ''noua'' and q.tarzie)) then'),
    ('horeca.cb2b_comenzi(timestamptz)', 'when etapa = ''de_confirmat_client'' and cardinality(lipsa) > 0', 'when etapa = ''de_confirmat_client'' and exists (select 1 from horeca.b2b_scapate(b.id, p_acum)) then ''cere_tarziu'' when etapa = ''de_confirmat_client'' and cardinality(lipsa) > 0'),
    ('horeca.cb2b_stare(bigint,timestamptz)', 'or not (horeca.cb2b_avans(c.id)->>''ok'')::boolean then', 'or not (horeca.cb2b_avans(c.id)->>''ok'')::boolean or exists (select 1 from horeca.b2b_scapate(c.id, p_acum)) then'),
    ('horeca.cb2b_comenzi(timestamptz)', '''reconfirmare'', confirmat_amprenta <> horeca.cb2b_amprenta(id) and etapa = ''de_confirmat_client''', '''reconfirmare'', coalesce(confirmat_amprenta <> horeca.cb2b_amprenta(id), false) and etapa = ''de_confirmat_client'''),
    ('horeca.cb2b_comenzi(timestamptz)', '''etapa'', etapa,', '''etapa'', etapa, ''inchide_la'', horeca.b2b_inchide_comanda(s.id),'),
    ('horeca.cb2b_comenzi(timestamptz)', '''detalii'', l.detalii, ''raspuns'', l.raspuns)', '''detalii'', l.detalii, ''raspuns'', l.raspuns, ''ceruta'', l.cerere_refuzata)'),
    ('public.cb2b_ecran(timestamptz)', '''preturi'', (select', '''limite'', horeca.b2b_limite(), ''preturi'', (select'),
    ('public.cmd_salveaza(jsonb)', 'v_tarzie := public.cmd_tarzie(v_zi);', 'v_tarzie := case when v_fel = ''b2b'' then horeca.b2b_tarzie(p) else public.cmd_tarzie(v_zi) end;'),
    ('public.cmd_zi(date)', '''sectiile_mele'', to_jsonb(ale_mele)', '''limite_b2b'', case when birou then horeca.b2b_limite() else ''[]'' end, ''sectiile_mele'', to_jsonb(ale_mele)'),
    ('public.cmd_zi(date)', '''gata_la'', l.gata_la)', '''gata_la'', l.gata_la, ''in_plan'', case when l.stare = ''noua'' and l.tarzie then l.plan_cantitate end)'),
    ('public.cb2b_afla()', 'case when new.stare = ''refuzata'' then', 'case when new.stare = ''refuzata'' or new.cerere_refuzata is not null then')) v(f, vechi, nou) loop
    d := pg_get_functiondef(x.f::regprocedure); n := replace(d, x.vechi, x.nou); if n = d then raise exception '% s-a schimbat; verifică de mână.', x.f; end if; execute n; end loop; end $$;

-- ===== 4. Ce apasă omul =====
create function horeca.b2b_limite() returns jsonb language sql stable security definer set search_path to '' as $f$
  select coalesce(jsonb_agg(jsonb_build_object('sectie', s.cod, 'nume', s.nume, 'zile', a.zile_inainte, 'ora', to_char(a.ora, 'HH24:MI'), 'propunere', case when p.id is not null then jsonb_build_object('id', p.id, 'zile', p.zile_inainte, 'ora', to_char(p.ora, 'HH24:MI'), 'de', public.nume_om(p.propus_de)) end) order by s.position), '[]')
  from public.cmd_sectii s left join public.cmd_limite_b2b a on a.sectie = s.cod and a.organization_id = public.cmag_org() and a.status = 'aprobat' left join public.cmd_limite_b2b p on p.sectie = s.cod and p.organization_id = public.cmag_org() and p.status = 'propus' where s.cod <> 'depozit' $f$;
-- Secțiile pentru care omul poate propune: șeful de secție pe a lui, B2B și GM pe toate.
create function public.cmd_limite_mele() returns jsonb language sql stable security definer set search_path to '' as $f$
  select coalesce(jsonb_agg(x), '[]') from jsonb_array_elements(horeca.b2b_limite()) x where public.cb2b_drept() is not null or 'SP' in (select public.my_roles()) and x->>'sectie' = any (public.cmd_sectiile_mele()) $f$;
create function public.cmd_limita_propune(p_sectie text, p_zile int, p_ora time) returns void language plpgsql security definer set search_path to '' as $f$
declare n text;
begin
  if not exists (select 1 from jsonb_array_elements(public.cmd_limite_mele()) x where x->>'sectie' = p_sectie) then raise exception 'Ora o propune șeful secției sau biroul B2B.' using errcode = '42501'; end if;
  if p_zile is null or p_zile not between 0 and 14 then raise exception 'Alege cu câte zile înainte.'; end if; if p_ora is null then raise exception 'Scrie ora.'; end if;
  insert into public.cmd_limite_b2b (organization_id, sectie, zile_inainte, ora) values (public.cmag_org(), p_sectie, p_zile, p_ora)
    on conflict (organization_id, sectie) where status = 'propus' do update set zile_inainte = excluded.zile_inainte, ora = excluded.ora, propus_de = auth.uid(), propus_la = now();
  n := (select nume from public.cmd_sectii where cod = p_sectie);
  perform public.act(auth.uid(), null, 'comanda', 'a propus ora-limită B2B pentru ' || n, '#/b2b'); perform public.cb2b_anunta('GM', 'important', 'Oră-limită B2B de aprobat · ' || n, case p_zile when 0 then 'în ziua livrării' when 1 then 'cu o zi înainte' else 'cu ' || p_zile || ' zile înainte' end || ', la ' || to_char(p_ora, 'HH24:MI'), '#/b2b');
end $f$;
create function public.cmd_limita_decide(p_id bigint, p_da boolean) returns void language plpgsql security definer set search_path to '' as $f$
declare r public.cmd_limite_b2b; n text; t text;
begin
  if public.cb2b_drept() is distinct from 'gm' then raise exception 'Ora-limită o aprobă numai conducerea.' using errcode = '42501'; end if;
  select * into r from public.cmd_limite_b2b where id = p_id and status = 'propus' for update; if not found then raise exception 'Propunerea are deja un răspuns.'; end if;
  if p_da then update public.cmd_limite_b2b set status = 'inlocuit' where organization_id = r.organization_id and sectie = r.sectie and status = 'aprobat'; end if;
  update public.cmd_limite_b2b set status = case when p_da then 'aprobat' else 'respins' end, decis_de = auth.uid(), decis_la = now() where id = p_id;
  n := (select nume from public.cmd_sectii where cod = r.sectie); t := 'Ora-limită B2B ' || case when p_da then 'aprobată · ' else 'respinsă · ' end || n;
  perform public.act(auth.uid(), null, 'comanda', case when p_da then 'a aprobat' else 'a respins' end || ' ora-limită B2B pentru ' || n, '#/b2b'); perform public.cb2b_anunta('CB2B', 'comanda', t, '', '#/b2b'); perform public.cmd_anunta_sectii(array[r.sectie], t, '', '#/fabrica');
end $f$;
-- Oprirea: secția revine la „de stabilit” și planul se citește ca înainte.
create function public.cmd_limita_opreste(p_sectie text) returns void language plpgsql security definer set search_path to '' as $f$
begin
  if public.cb2b_drept() is distinct from 'gm' then raise exception 'Ora-limită o oprește numai conducerea.' using errcode = '42501'; end if;
  update public.cmd_limite_b2b set status = 'oprit', decis_de = auth.uid(), decis_la = now() where organization_id = public.cmag_org() and sectie = p_sectie and status = 'aprobat'; if not found then return; end if;
  perform public.act(auth.uid(), null, 'comanda', 'a oprit ora-limită B2B pentru ' || (select nume from public.cmd_sectii where cod = p_sectie), '#/b2b'); perform public.cb2b_anunta('CB2B', 'comanda', 'Ora-limită B2B oprită · ' || (select nume from public.cmd_sectii where cod = p_sectie), '', '#/b2b');
  perform public.cmd_anunta_sectii(array[p_sectie], 'Ora-limită B2B oprită', '', '#/fabrica');
end $f$;
-- Comanda confirmată de client prea târziu: producția e întrebată din nou, ca cerere târzie.
create function public.cmd_cere_tarziu(p_id bigint) returns void language plpgsql security definer set search_path to '' as $f$
declare c public.cmd_comenzi; s text[];
begin
  if public.cb2b_drept() is null then raise exception 'Cererea târzie o trimite B2B.' using errcode = '42501'; end if;
  select * into c from public.cmd_comenzi where id = p_id and fel = 'b2b' and stare = 'trimisa' for update; if not found then raise exception 'Comanda nu mai este activă.'; end if;
  with x as (update public.cmd_linii set stare = 'noua', raspuns = '', raspuns_de = null, raspuns_la = null where id in (select horeca.b2b_scapate(p_id)) returning sectie) select array_agg(distinct sectie) into s from x; if s is null then return; end if;
  perform public.act(auth.uid(), null, 'comanda', 'a cerut după ora-limită comanda ' || c.client_nume || ' pentru ' || to_char(c.zi, 'DD.MM'), '#/comenzi?zi=' || c.zi || '&c=' || p_id);
  perform public.cmd_anunta_sectii(s, 'Cerere târzie · ' || public.cmd_zi_text(c.zi), c.client_nume || ': planul e închis. Mai poți?', '#/comenzi?zi=' || c.zi || '&v=foaie');
end $f$;

-- ===== 5. La minutul închiderii: secția află ce are în plan, B2B ce a rămas pe dinafară. Un singur mesaj pe secție și zi. =====
-- Cu cât înainte este prevenit B2B: horeca.parametri, „b2b_avert_min”; fără valoare rămâne de stabilit și nu se trimite.
create function horeca.b2b_semnale(p_acum timestamptz default now()) returns int language plpgsql security definer set search_path to '' as $f$
declare r record; n int := 0; av numeric := (select x.valoare from horeca.parametri x where x.organization_id = public.cmag_org() and x.cod = 'b2b_avert_min' and x.valabil_de_la <= (p_acum at time zone 'Europe/Bucharest')::date order by x.valabil_de_la desc limit 1);
begin
  for r in select s.cod, s.nume, z.zi, z.lim, count(distinct c.id) filter (where l.plan_cantitate is not null) bune, string_agg(distinct c.client_nume, ', ') filter (where l.plan_cantitate is null and l.stare <> 'refuzata') afara
    from public.cmd_sectii s cross join lateral (select d::date zi, horeca.b2b_limita_la(s.cod, d::date) lim from generate_series((p_acum at time zone 'Europe/Bucharest')::date, (p_acum at time zone 'Europe/Bucharest')::date + 14, interval '1 day') d) z
    join public.cmd_comenzi c on c.zi = z.zi and c.fel = 'b2b' and c.stare = 'trimisa' join public.cmd_linii l on l.comanda_id = c.id and l.sectie = s.cod
    where z.lim > p_acum - interval '1 hour' and z.lim <= p_acum + make_interval(mins => coalesce(av, 0)::int) group by 1, 2, 3, 4 loop
    if p_acum >= r.lim then
      if public.o_data('b2b:inchis:' || r.cod || ':' || r.zi || ':' || r.lim) then n := n + 1;
        if r.bune > 0 then perform public.cmd_anunta_sectii(array[r.cod], 'Planul B2B e închis · ' || public.cmd_zi_text(r.zi), case r.bune when 1 then 'o comandă confirmată' else r.bune || ' comenzi confirmate' end, '#/fabrica'); end if;
        if r.afara is not null then perform public.cb2b_anunta('CB2B', 'important', 'Nu au intrat în plan · ' || r.nume || ', ' || public.cmd_zi_text(r.zi), r.afara, '#/b2b'); end if; end if;
    elsif r.afara is not null and public.o_data('b2b:curand:' || r.cod || ':' || r.zi || ':' || r.lim) then n := n + 1;
      perform public.cb2b_anunta('CB2B', 'memento', 'Planul se închide la ' || to_char(r.lim at time zone 'Europe/Bucharest', 'HH24:MI') || ' · ' || r.nume || ', ' || public.cmd_zi_text(r.zi), 'Încă neconfirmate: ' || r.afara, '#/b2b'); end if; end loop; return n;
end $f$;
do $$ begin if exists (select 1 from pg_extension where extname = 'pg_cron') then perform cron.schedule('b2b-ora-limita', '* * * * *', 'select horeca.b2b_semnale()'); end if; end $$;

do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname in ('horeca','public') and (p.proname ~ '^b2b_' or p.proname in ('cmd_linie_b2b','cmd_linie_plan_urma','cmd_comanda_b2b_ora','cmd_comanda_b2b_plan','cmd_avans_b2b_plan','cmd_limite_mele','cmd_limita_propune','cmd_limita_decide','cmd_limita_opreste','cmd_cere_tarziu')) loop
    execute format('revoke all on function %s from public, anon, authenticated', f); end loop; end $$;
grant execute on function public.cmd_limite_mele(), public.cmd_limita_propune(text, int, time), public.cmd_limita_decide(bigint, boolean), public.cmd_limita_opreste(text), public.cmd_cere_tarziu(bigint) to authenticated;
commit;
