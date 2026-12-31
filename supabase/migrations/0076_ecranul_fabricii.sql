-- 0076: ecranul fabricii: brutărie și patiserie, cu loc pentru cofetărie.
-- Vine după 0057-0075; depozitul (0077) vine după ea. Se aplică înainte de publicarea paginii: fără ea, pagina rămâne cum era și ecranul nu apare.
-- Sarcina aparține secției, nu omului; cine o face apasă Done, iar istoricul numai se adaugă.
-- Sarcinile, programul-tip, minimele și pragurile de ore sunt date, nu cod: se pun separat, în bază. Ce lipsește se vede ca lipsă.
begin;

-- ============ 1. Secția: ziua de producție și locul ei ============
-- decalaj_ore spune când începe ziua secției. Brutărie +2: tot ce se apasă de la 22:00 ține de ziua următoare (tura de la 00:00, pontată la 23:50).
-- Patiserie și cofetărie -3: o tură lungă, terminată la 02:00, rămâne pe ziua în care a început.
alter table public.cmd_sectii add column decalaj_ore int not null default 0 check (decalaj_ore between -6 and 6), add column if not exists space_id text references public.spaces(id);
update public.cmd_sectii set decalaj_ore = case cod when 'brutarie' then 2 when 'patiserie' then -3 when 'cofetarie' then -3 else 0 end,
  space_id = case when cod = 'cofetarie' then 'laborator-fructus' else 'peciu-nou' end;
-- Brutarul vede laboratorul în care lucrează, la fel ca restul secției (hotărât de proprietar la 30.12.2026). Rolul nu primește alt loc.
insert into public.role_space_access (role_code, space_id) values ('BRT', 'peciu-nou') on conflict do nothing;

create function public.fabrica_zi(p_sectie text, p_acum timestamptz default now()) returns date language sql stable security definer set search_path to '' as $f$
  select ((p_acum at time zone 'Europe/Bucharest') + make_interval(hours => s.decalaj_ore))::date from public.cmd_sectii s where s.cod = p_sectie $f$;

-- ============ 2. Sarcina aparține secției. Nu se face alt tabel: este agenda existentă ============
alter table public.agenda_sarcini add column if not exists sectie text references public.cmd_sectii(cod);
alter table public.agenda_sarcini add column zile int[] check (zile <@ array[1,2,3,4,5,6,7] and cardinality(zile) > 0),  -- 1 = luni; gol = în fiecare zi. Laminare = {2,5}
  add column ora_de time, add column ora_pana time;                                                                       -- tura în care se face, numai pentru așezare pe ecran
alter table public.agenda_bife add column apasat_de uuid references public.profiles(user_id);                              -- contul de pe care s-a apăsat; user_id rămâne omul care a făcut treaba

-- Istoricul: numai se adaugă. Bifa se poate anula, urma ei nu.
create table public.fabrica_istoric (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), zi date not null, sectie text not null references public.cmd_sectii(cod),
  fel text not null check (fel in ('sarcina','stoc','productie','rebut','predare','preluare')), ce text not null, actiune text not null check (actiune in ('gata','anulat')), cantitate numeric, unitate text,
  om uuid not null references public.profiles(user_id), apasat_de uuid not null references public.profiles(user_id), la timestamptz not null default now());
create index on public.fabrica_istoric (organization_id, zi, sectie);
create function public.fabrica_istoric_fix() returns trigger language plpgsql set search_path to '' as $f$ begin raise exception 'Istoricul nu se schimbă și nu se șterge.' using errcode = '42501'; end $f$;
create trigger fabrica_istoric_fix before update or delete on public.fabrica_istoric for each row execute function public.fabrica_istoric_fix();

-- ============ 3. Semifabricate, rebut, producție: completări la tabelele existente ============
alter table public.prod_semi add column sectie text references public.cmd_sectii(cod), add column fel text check (fel in ('aluat','foi','baza','crema')), add column unitate_stoc text check (unitate_stoc in ('buc','g','kg','ml','l'));
-- Realizatul și minimele nu aveau încă tabele.
create table if not exists public.prod_realizat (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), zi date not null, sectie text not null references public.cmd_sectii(cod),
  produs_nume text not null, cantitate numeric not null check (cantitate >= 0), unitate text not null default 'buc', facut_de uuid not null default auth.uid(), facut_la timestamptz not null default now());
create index if not exists prod_realizat_zi on public.prod_realizat (organization_id, zi, sectie);
create table if not exists public.prod_semi_prag (
  organization_id uuid not null references horeca.organizations(id), semi text not null references public.prod_semi(cod), sectie text not null references public.cmd_sectii(cod),
  minim numeric not null check (minim > 0), unitate text not null, confirmat_de uuid, primary key (organization_id, semi, sectie));
alter table public.prod_realizat enable row level security; revoke all on public.prod_realizat from public, anon, authenticated;
alter table public.prod_semi_prag enable row level security; revoke all on public.prod_semi_prag from public, anon, authenticated;
alter table public.prod_realizat add column apasat_de uuid references public.profiles(user_id), add column anulat_la timestamptz, add column cheie uuid unique;   -- cheia: aceeași apăsare, retrimisă pe semnal slab, nu se adună de două ori
alter table public.rebut_linii add column sectie text references public.cmd_sectii(cod), add column apasat_de uuid references public.profiles(user_id), add column cheie uuid unique;

-- ============ 4. Predarea către logistică: fără număr de bon nu există predare ============
create table if not exists public.fabrica_predari (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), zi date not null, space_id text not null references public.spaces(id),
  destinatie text not null check (length(trim(destinatie)) > 1), bon_numar text not null check (bon_numar ~ '^[0-9]{3,20}$'), bon_confirmat boolean,   -- gol = bonul nu a fost încă citit din Gesto
  predat_de uuid not null references public.profiles(user_id), apasat_de uuid not null references public.profiles(user_id), predat_la timestamptz not null default now(),
  preluat_de uuid references public.profiles(user_id), preluat_la timestamptz, unique (organization_id, bon_numar));
alter table public.fabrica_predari add column if not exists sectie text;                                                  -- secția care a predat; „depozit” la ecranul depozitului

-- ============ 5. Programul-tip al secției: cine, în ce zile, ce oră, și ce se schimbă când lipsește cineva ============
create table public.fabrica_tipar (
  organization_id uuid not null references horeca.organizations(id), user_id uuid not null references public.profiles(user_id) on delete cascade, sectie text not null references public.cmd_sectii(cod),
  zile int[] not null check (zile <@ array[1,2,3,4,5,6,7] and cardinality(zile) > 0), starts time not null, ends time, fara_final boolean not null default false,
  daca_lipseste uuid references public.profiles(user_id), starts_atunci time, ends_atunci time, confirmat_de uuid,
  primary key (organization_id, user_id, sectie), check (fara_final = (ends is null)), check (num_nonnulls(daca_lipseste, starts_atunci, ends_atunci) in (0, 3)), check (daca_lipseste is distinct from user_id));
alter table public.shifts add column fara_final boolean not null default false;   -- ends rămâne obligatoriu ca oră orientativă; ecranele scriu „pleacă când termină”

-- ============ 6. Cine e în tură și cine are voie ============
-- Om în tură = pontaj deschis la laboratorul secției și secția trecută la el. Tura uitată deschisă peste 20 de ore nu mai numără.
create function horeca.fabrica_in_tura(p_sectie text, p_acum timestamptz default now()) returns table (user_id uuid, nume text, intrat timestamptz) language sql stable security definer set search_path to '' as $f$
  select c.user_id, public.nume_om(c.user_id), min(c.clock_in) from public.cmd_sectii s join public.clockings c on c.space_id = s.space_id and c.clock_in <= p_acum and (c.clock_out is null or c.clock_out > p_acum) and c.clock_in > p_acum - interval '20 hours'
  where s.cod = p_sectie and s.cod = any (public.cmd_sectiile_omului(c.user_id)) group by c.user_id $f$;

-- Poarta tuturor butoanelor. Întoarce omul care a făcut treaba. Pe telefonul propriu p_om lipsește; pe tableta comună omul se alege din cei aflați în tură.
create function horeca.fabrica_om(p_sectie text, p_om uuid) returns uuid language plpgsql stable security definer set search_path to '' as $f$
declare v uuid := coalesce(p_om, auth.uid());
begin
  if not public.is_member() or not coalesce(p_sectie = any (public.cmd_sectiile_mele()), false) then raise exception 'Secția aceasta nu este a ta.' using errcode = '42501'; end if;
  if not exists (select 1 from horeca.fabrica_in_tura(p_sectie) t where t.user_id = v) then raise exception 'Întâi pontajul: % nu este în tură pe secție.', coalesce(public.nume_om(v), 'omul') using errcode = '42501'; end if;
  return v;
end $f$;

create function horeca.fabrica_scrie(p_sectie text, p_fel text, p_ce text, p_actiune text, p_om uuid, p_cant numeric default null, p_um text default null) returns void language sql security definer set search_path to '' as $f$
  insert into public.fabrica_istoric (organization_id, zi, sectie, fel, ce, actiune, cantitate, unitate, om, apasat_de) values (public.cmag_org(), public.fabrica_zi(p_sectie), p_sectie, p_fel, p_ce, p_actiune, p_cant, p_um, p_om, auth.uid());
  -- Jurnalul șefilor. Bifa sarcinii o scrie deja declanșatorul de pe agenda_bife; a doua oară nu se scrie.
  select public.act(p_om, s.space_id, 'fabrica', case when p_actiune = 'anulat' then 'a dat înapoi: ' else case p_fel when 'stoc' then 'a numărat: ' when 'productie' then 'a scos: ' when 'rebut' then 'rebut: ' when 'predare' then 'a predat: ' else '' end end
    || p_ce || coalesce(' · ' || replace(trim_scale(p_cant)::text, '.', ',') || ' ' || p_um, ''), '#/fabrica?sectie=' || p_sectie) from public.cmd_sectii s where s.cod = p_sectie and not (p_fel = 'sarcina' and p_actiune = 'gata') $f$;

-- ============ 7. Butoanele ============
-- Done pe sarcină. A doua apăsare nu schimbă nimic și spune cine a făcut-o deja.
create function public.fabrica_gata(p_sarcina bigint, p_om uuid default null) returns jsonb language plpgsql security definer set search_path to '' as $f$
declare s public.agenda_sarcini; b public.agenda_bife; v uuid; z date; loc text;
begin
  select * into s from public.agenda_sarcini where id = p_sarcina and activ and sectie is not null and ritm = 'zilnic'; if not found then raise exception 'Sarcina nu mai este în listă.'; end if;
  v := horeca.fabrica_om(s.sectie, p_om); z := public.fabrica_zi(s.sectie); select space_id into loc from public.cmd_sectii where cod = s.sectie;
  if s.zile is not null and not extract(isodow from z)::int = any (s.zile) then raise exception 'Sarcina nu este pentru azi.'; end if;
  insert into public.agenda_bife (sarcina_id, space_id, zi, user_id, apasat_de) values (s.id, loc, z, v, auth.uid()) on conflict (sarcina_id, space_id, zi) do nothing returning * into b;
  if b.id is not null then perform horeca.fabrica_scrie(s.sectie, 'sarcina', s.titlu, 'gata', v);
  else select * into b from public.agenda_bife where sarcina_id = s.id and space_id = loc and zi = z; end if;
  return jsonb_build_object('de', public.nume_om(b.user_id), 'la', b.la, 'zi', b.zi);
end $f$;

-- Anulare: omul care a făcut-o, contul care a apăsat sau șeful de producție, numai în ziua ei.
create function public.fabrica_anuleaza(p_sarcina bigint) returns void language plpgsql security definer set search_path to '' as $f$
declare s public.agenda_sarcini; b public.agenda_bife;
begin
  select * into s from public.agenda_sarcini where id = p_sarcina and sectie is not null and ritm = 'zilnic'; if not found then raise exception 'Sarcina nu mai este în listă.'; end if;
  if not public.is_member() or not coalesce(s.sectie = any (public.cmd_sectiile_mele()), false) then raise exception 'Secția aceasta nu este a ta.' using errcode = '42501'; end if;
  select * into b from public.agenda_bife where sarcina_id = s.id and zi = public.fabrica_zi(s.sectie) for update; if not found then return; end if;
  if not (auth.uid() in (b.user_id, b.apasat_de) or 'SP' in (select public.my_roles())) then raise exception 'O anulează cine a făcut-o sau șeful de producție.' using errcode = '42501'; end if;
  delete from public.agenda_bife where id = b.id; perform horeca.fabrica_scrie(s.sectie, 'sarcina', s.titlu, 'anulat', b.user_id);
end $f$;

-- Agenda veche nu mai atinge sarcinile secțiilor (altfel s-ar ocoli tura și istoricul): nu apar în lista locației, nu se bifează și nu se reprogramează de acolo, nu intră în „ziua omului”.
-- Se adaugă o singură condiție în corpul existent, deci rămân și schimbările făcute de 0073 și 0074; dacă acesta diferă de cel cunoscut, fișierul se oprește și nu schimbă nimic.
do $do$
declare r record; d text;
begin
  for r in select * from (values
      ('public.agenda_zi(text)', 'from public.agenda_sarcini s where ', 'from public.agenda_sarcini s where s.sectie is null and '),
      ('public.agenda_bifeaza', 'where id = p_sarcina and activ and ', 'where id = p_sarcina and activ and sectie is null and '),
      ('public.agenda_programeaza', 'where id = p_sarcina and activ and ', 'where id = p_sarcina and activ and sectie is null and '),
      ('public.agenda_programeaza_data', 'where id = p_sarcina and activ and ', 'where id = p_sarcina and activ and sectie is null and '),
      ('public.ziua_omului', 'from public.agenda_sarcini a where a.activ and', 'from public.agenda_sarcini a where a.sectie is null and a.activ and')) v(f, vechi, nou)
  loop
    d := pg_get_functiondef(case when r.f like '%(%' then r.f::regprocedure::oid else r.f::regproc::oid end);
    if position(r.vechi in d) = 0 then raise exception 'Corpul funcției % diferă de cel cunoscut.', r.f; end if;
    execute replace(d, r.vechi, r.nou);
  end loop;
end $do$;

-- Stocul unui semifabricat: ultima numărătoare este cea bună, cele vechi rămân.
create function public.fabrica_stoc(p_semi text, p_cantitate numeric, p_om uuid default null) returns void language plpgsql security definer set search_path to '' as $f$
declare s public.prod_semi; v uuid;
begin
  select * into s from public.prod_semi where cod = p_semi and sectie is not null and unitate_stoc is not null; if not found then raise exception 'Semifabricatul nu are încă secție și unitate.'; end if;
  if p_cantitate is null or p_cantitate < 0 then raise exception 'Scrie cât este acum.'; end if;
  v := horeca.fabrica_om(s.sectie, p_om);
  insert into public.prod_stoc (semi, cantitate, unitate, zi, numarat_de) values (s.cod, p_cantitate, s.unitate_stoc, public.fabrica_zi(s.sectie), v);
  perform horeca.fabrica_scrie(s.sectie, 'stoc', s.nume, 'gata', v, p_cantitate, s.unitate_stoc);
end $f$;

-- Lista de semifabricate o face șeful de producție, cu numele folosite în secție.
create function public.fabrica_semi_nou(p_nume text, p_sectie text, p_fel text, p_unitate text) returns text language plpgsql security definer set search_path to '' as $f$
declare c text;
begin
  if not public.is_member() or not 'SP' in (select public.my_roles()) or not coalesce(p_sectie = any (public.cmd_sectiile_mele()), false) then raise exception 'Lista o face șeful de producție al secției.' using errcode = '42501'; end if;
  c := p_sectie || '-' || trim(both '-' from regexp_replace(lower(translate(trim(p_nume), 'ăâîșțĂÂÎȘȚ', 'aaistAAIST')), '[^a-z0-9]+', '-', 'g'));
  insert into public.prod_semi (cod, nume, sectie, fel, unitate_stoc) values (c, trim(p_nume), p_sectie, p_fel, p_unitate); return c;
end $f$;

-- Producție realizată: cantitatea apăsată acum se adună la ziua secției.
create function public.fabrica_productie(p_sectie text, p_produs text, p_unitate text, p_cantitate numeric, p_om uuid default null, p_cheie uuid default null) returns numeric language plpgsql security definer set search_path to '' as $f$
declare v uuid := horeca.fabrica_om(p_sectie, p_om); z date := public.fabrica_zi(p_sectie);
begin
  if p_cantitate is null or p_cantitate <= 0 then raise exception 'Scrie cât a ieșit.'; end if;
  if not exists (select 1 from public.cmd_produse where nume = p_produs and sectie = p_sectie and unitate = p_unitate) then raise exception 'Produsul nu este al secției.'; end if;
  insert into public.prod_realizat (organization_id, zi, sectie, produs_nume, cantitate, unitate, facut_de, apasat_de, cheie) values (public.cmag_org(), z, p_sectie, p_produs, p_cantitate, p_unitate, v, auth.uid(), p_cheie) on conflict (cheie) do nothing;
  if found then perform horeca.fabrica_scrie(p_sectie, 'productie', p_produs, 'gata', v, p_cantitate, p_unitate); end if;
  return (select sum(cantitate) from public.prod_realizat where zi = z and sectie = p_sectie and produs_nume = p_produs and unitate = p_unitate and anulat_la is null);
end $f$;
-- Ultima cantitate greșită se scoate; rândul rămâne, marcat.
create function public.fabrica_productie_inapoi(p_sectie text, p_produs text) returns void language plpgsql security definer set search_path to '' as $f$
declare r public.prod_realizat;
begin
  if not public.is_member() or not coalesce(p_sectie = any (public.cmd_sectiile_mele()), false) then raise exception 'Secția aceasta nu este a ta.' using errcode = '42501'; end if;
  select * into r from public.prod_realizat where zi = public.fabrica_zi(p_sectie) and sectie = p_sectie and produs_nume = p_produs and anulat_la is null order by id desc limit 1 for update; if not found then return; end if;
  if not (auth.uid() in (r.facut_de, r.apasat_de) or 'SP' in (select public.my_roles())) then raise exception 'O anulează cine a scris-o sau șeful de producție.' using errcode = '42501'; end if;
  update public.prod_realizat set anulat_la = now() where id = r.id; perform horeca.fabrica_scrie(p_sectie, 'productie', p_produs, 'anulat', r.facut_de, r.cantitate, r.unitate);
end $f$;

-- Rebut pe loc: produs sau semifabricat. Intră în tabela de rebut folosită deja de magazine, pe ziua de producție a secției.
create function public.fabrica_rebut(p_sectie text, p_nume text, p_unitate text, p_cantitate numeric, p_motiv text, p_om uuid default null, p_cheie uuid default null) returns void language plpgsql security definer set search_path to '' as $f$
declare v uuid := horeca.fabrica_om(p_sectie, p_om); c text;
begin
  if p_motiv is null or p_motiv not in ('ars','necopt','căzut','rupt','stricat','expirat','mucegai') then raise exception 'Alege motivul.'; end if;
  select 'semi:' || cod into c from public.prod_semi where nume = p_nume and sectie = p_sectie;
  if c is null and not exists (select 1 from public.cmd_produse where nume = p_nume and sectie = p_sectie) then raise exception 'Produsul nu este al secției.'; end if;
  insert into public.rebut_linii (space_id, zi, cod, nume, unitate, cantitate, motiv, user_id, sectie, apasat_de, cheie) select s.space_id, public.fabrica_zi(p_sectie), c, p_nume, p_unitate, p_cantitate, p_motiv, v, p_sectie, auth.uid(), p_cheie from public.cmd_sectii s where s.cod = p_sectie on conflict (cheie) do nothing;
  if found then perform horeca.fabrica_scrie(p_sectie, 'rebut', p_nume || ' · ' || p_motiv, 'gata', v, p_cantitate, p_unitate); end if;
end $f$;
-- Rebutul scris din greșeală se scoate cât timp nu este pe un bon de consum.
create function public.fabrica_rebut_inapoi(p_cheie uuid) returns void language plpgsql security definer set search_path to '' as $f$
declare r public.rebut_linii;
begin
  select * into r from public.rebut_linii where cheie = p_cheie and sectie is not null for update; if not found then return; end if;
  if not public.is_member() or not coalesce(r.sectie = any (public.cmd_sectiile_mele()), false) or not (auth.uid() in (r.user_id, r.apasat_de) or 'SP' in (select public.my_roles())) then raise exception 'O anulează cine a scris-o sau șeful de producție.' using errcode = '42501'; end if;
  if r.bon_id is not null then raise exception 'Rebutul este deja pe un bon de consum.'; end if;
  delete from public.rebut_linii where id = r.id; perform horeca.fabrica_scrie(r.sectie, 'rebut', r.nume || ' · ' || r.motiv, 'anulat', r.user_id, r.cantitate, r.unitate);
end $f$;

-- Predarea: numărul bonului din Gesto + unde pleacă. Șoferul confirmă preluarea de pe contul lui.
create function public.fabrica_preda(p_sectie text, p_destinatie text, p_bon text, p_om uuid default null) returns bigint language plpgsql security definer set search_path to '' as $f$
declare v uuid := horeca.fabrica_om(p_sectie, p_om); n bigint; x public.fabrica_predari; b text := trim(coalesce(p_bon, ''));
begin
  if b !~ '^[0-9]{3,20}$' then raise exception 'Niciun produs nu pleacă fără bon de transfer. Scrie numărul bonului.'; end if;
  insert into public.fabrica_predari (organization_id, zi, space_id, destinatie, bon_numar, predat_de, apasat_de, sectie) select public.cmag_org(), public.fabrica_zi(p_sectie), s.space_id, trim(p_destinatie), b, v, auth.uid(), p_sectie from public.cmd_sectii s where s.cod = p_sectie
    on conflict (organization_id, bon_numar) do nothing returning id into n;
  if n is null then                                                                             -- aceeași apăsare, retrimisă pe semnal slab: bonul rămâne unul
    select * into x from public.fabrica_predari where organization_id = public.cmag_org() and bon_numar = b;
    if x.apasat_de = auth.uid() and x.sectie = p_sectie and lower(x.destinatie) = lower(trim(p_destinatie)) then return x.id; end if;
    raise exception 'Bonul % a fost deja predat la %.', b, x.destinatie; end if;
  perform horeca.fabrica_scrie(p_sectie, 'predare', trim(p_destinatie) || ' · bon ' || b, 'gata', v); return n;
end $f$;
-- Bon scris greșit: se retrage cât timp nu l-a preluat șoferul; oprirea făcută numai pentru el se anulează, iar șoferii află.
create function public.fabrica_predare_inapoi(p_id bigint) returns void language plpgsql security definer set search_path to '' as $f$
declare x public.fabrica_predari;
begin
  select * into x from public.fabrica_predari where id = p_id and organization_id = public.cmag_org() for update; if not found then return; end if;
  if not public.is_member() or x.sectie is null or not coalesce(x.sectie = any (public.cmd_sectiile_mele()), false) or not (auth.uid() in (x.predat_de, x.apasat_de) or 'SP' in (select public.my_roles())) then raise exception 'O anulează cine a predat sau șeful de producție.' using errcode = '42501'; end if;
  if x.preluat_la is not null then raise exception 'Marfa este deja la șofer. Scrie-i dacă bonul nu e bun.'; end if;
  delete from public.fabrica_predari where id = x.id;
  update public.livrari l set stare = 'anulata' where l.id = x.livrare_id and l.fel = 'transfer' and l.stare = 'de_facut' and not exists (select 1 from public.fabrica_predari p where p.livrare_id = l.id);
  perform horeca.log_anunta(horeca.log_oameni('LOG'), 'Bon retras: ' || x.bon_numar, 'Nu mai este de ridicat pentru ' || x.destinatie, x.space_id);
  perform horeca.fabrica_scrie(x.sectie, 'predare', x.destinatie || ' · bon ' || x.bon_numar, 'anulat', x.predat_de);
end $f$;
create function public.fabrica_preia(p_id bigint) returns void language plpgsql security definer set search_path to '' as $f$
begin
  if not public.is_member() or not 'LOG' in (select public.my_roles()) then raise exception 'Preluarea o confirmă logistica.' using errcode = '42501'; end if;
  update public.fabrica_predari set preluat_de = auth.uid(), preluat_la = now() where id = p_id and preluat_la is null and organization_id = public.cmag_org();
end $f$;

-- ============ 8. Planul zilei: magazine + clienți, fără dublare ============
-- Planul magazinelor vine din cmag_linii. Când comanda magazinelor pornește, ea se copiază și în cmd_comenzi (fel = 'magazin'); acelea nu se mai adună a doua oară.
-- Realizat = ce a scris secția (prod_realizat) + liniile de client bifate gata prin cmd_linii_gata (0073). O linie de client nu se scrie de două ori.
create function horeca.fabrica_plan(p_sectie text, p_zi date) returns table (produs text, unitate text, magazine numeric, clienti numeric, plan numeric, realizat numeric, stare text) language sql stable security definer set search_path to '' as $f$
  with x as (
    select m.produs_nume, m.unitate, coalesce(m.schimbat, m.aprobat, m.fix) mag, 0::numeric cl, null::numeric gata from public.cmag_linii m where m.zi = p_zi and m.sectie = p_sectie
    union all select k.produs_nume, k.unitate, 0, k.cantitate, case when to_jsonb(k)->>'gata_la' is not null then k.cantitate end from public.cmd_comenzi c join public.cmd_linii k on k.comanda_id = c.id and k.stare <> 'refuzata' where c.zi = p_zi and c.stare = 'trimisa' and k.sectie = p_sectie
      and (c.fel <> 'magazin' or not exists (select 1 from public.cmag_linii m where m.zi = p_zi and m.space_id = c.space_id))),
  p as (select produs_nume, unitate, sum(mag) mag, sum(cl) cl, sum(gata) gata from x group by 1, 2),
  r as (select produs_nume, unitate, sum(cantitate) q from public.prod_realizat where zi = p_zi and sectie = p_sectie and anulat_la is null group by 1, 2)
  select coalesce(p.produs_nume, r.produs_nume), coalesce(p.unitate, r.unitate), p.mag, p.cl, p.mag + p.cl, q.q,
    case when p.produs_nume is null then 'in_plus' when q.q is null then 'nescris' when q.q < p.mag + p.cl then 'sub_plan' else 'gata' end
  from p full join r on r.produs_nume = p.produs_nume and r.unitate = p.unitate cross join lateral (select case when num_nonnulls(r.q, p.gata) > 0 then coalesce(r.q, 0) + coalesce(p.gata, 0) end q) q where coalesce(p.mag + p.cl, q.q) > 0 $f$;

-- ============ 9. Orele: pragul este setare; fără el semnalul rămâne gri ============
create function horeca.fabrica_ore(p_acum timestamptz default now()) returns table (sectie text, user_id uuid, nume text, zi date, ore numeric, inca_in_tura boolean, odihna_ore numeric, stare text) language sql stable security definer set search_path to '' as $f$
  with prag as (select (select valoare from horeca.parametri where organization_id = o.id and cod = 'ore_tura_atentie' and valabil_de_la <= p_acum::date order by valabil_de_la desc limit 1) galben,
      (select valoare from horeca.parametri where organization_id = o.id and cod = 'ore_tura_maxim' and valabil_de_la <= p_acum::date order by valabil_de_la desc limit 1) rosu from horeca.organizations o where o.slug = 'madame-magnifique'),
  c as (select k.user_id, k.clock_in, least(coalesce(k.clock_out, p_acum), p_acum) pana, k.clock_out is null or k.clock_out > p_acum deschis, s.cod, public.fabrica_zi(s.cod, k.clock_in) zi
    from public.clockings k join lateral (select s.cod from public.cmd_sectii s where s.space_id = k.space_id and s.cod = any (public.cmd_sectiile_omului(k.user_id)) order by s.position limit 1) s on true where k.clock_in between p_acum - interval '4 days' and p_acum),
  z as (select cod, c.user_id, zi, round((sum(extract(epoch from pana - clock_in)) / 3600)::numeric, 1) ore, bool_or(deschis) deschis, min(clock_in) prima from c group by 1, 2, 3)
  select z.cod, z.user_id, public.nume_om(z.user_id), z.zi, z.ore, z.deschis,
    (select round((extract(epoch from z.prima - max(e.clock_out)) / 3600)::numeric, 1) from public.clockings e where e.user_id = z.user_id and e.clock_out <= z.prima),
    case when prag.galben is null or prag.rosu is null then 'gri' when z.ore >= prag.rosu then 'rosu' when z.ore >= prag.galben then 'galben' else 'verde' end from z cross join prag $f$;

-- ============ 10. Programul-tip față de orar. Numai propune; tura o aprobă cine face orarul ============
create function horeca.fabrica_program(p_sectie text, p_de date, p_pana date) returns table (zi date, user_id uuid, nume text, starts time, ends time, fara_final boolean, motiv text, in_orar text, stare text) language sql stable security definer set search_path to '' as $f$
  with d as (select g::date zi from generate_series(p_de, p_pana, interval '1 day') g),
  loc as (select space_id from public.cmd_sectii where cod = p_sectie),
  -- orarul zilei este făcut dacă are cel puțin o tură a secției
  facut as (select d.zi, exists (select 1 from public.shifts t, loc where t.day = d.zi and t.space_id = loc.space_id and not t.fara_pontaj and p_sectie = any (public.cmd_sectiile_omului(t.user_id))) da from d),
  b as (select d.zi, t.*, f.da from d join facut f using (zi) join public.fabrica_tipar t on t.sectie = p_sectie and extract(isodow from d.zi)::int = any (t.zile)),
  -- lipsește: după orar, dacă e făcut; altfel după zilele din programul-tip al colegului
  l as (select b.*, b.daca_lipseste is not null and not case when b.da then exists (select 1 from public.shifts t, loc where t.user_id = b.daca_lipseste and t.day = b.zi and t.space_id = loc.space_id and not t.fara_pontaj)
      else exists (select 1 from public.fabrica_tipar q where q.user_id = b.daca_lipseste and q.sectie = p_sectie and extract(isodow from b.zi)::int = any (q.zile)) end lipsa from b),
  p as (select l.zi, l.user_id, l.da, l.fara_final and not l.lipsa ff, case when l.lipsa then l.starts_atunci else l.starts end s, case when l.lipsa then l.ends_atunci else l.ends end e, case when l.lipsa then 'fără ' || public.nume_om(l.daca_lipseste) else '' end m from l)
  select p.zi, p.user_id, public.nume_om(p.user_id), p.s, p.e, p.ff, p.m, to_char(t.starts, 'HH24:MI') || '–' || case when t.fara_final then 'când termină' else to_char(t.ends, 'HH24:MI') end,
    case when not p.da then 'orar_nefacut' when t.id is null then 'lipseste_din_orar' when t.starts <> p.s or not p.ff and t.ends <> p.e then 'alta_ora' else 'ok' end
  from p left join lateral (select t.* from public.shifts t, loc where t.user_id = p.user_id and t.day = p.zi and t.space_id = loc.space_id and not t.fara_pontaj order by t.starts limit 1) t on true $f$;

-- ============ 11. Ecranul: o singură citire. Fără bani, fără nume de clienți, fără avans ============
create function public.fabrica_ecran(p_sectie text default null) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare ale text[] := public.cmd_sectiile_mele(); sef boolean := coalesce(public.my_role() = 'GM', false); s public.cmd_sectii; z date;
begin
  if not public.is_member() or not (sef or ale && array(select cod from public.cmd_sectii where cod <> 'depozit')) then raise exception 'Ecranul este pentru producție.' using errcode = '42501'; end if;
  select * into s from public.cmd_sectii where cod = coalesce(p_sectie, (select cod from public.cmd_sectii where cod <> 'depozit' and (sef or cod = any (ale)) order by position limit 1));
  if s.cod is null or not (sef or s.cod = any (ale)) then raise exception 'Secția aceasta nu este a ta.' using errcode = '42501'; end if;
  z := public.fabrica_zi(s.cod);
  return jsonb_build_object('sectie', s.cod, 'nume', s.nume, 'zi', z, 'citit_la', now(), 'pot_apasa', s.cod = any (ale), 'pot_lista', s.cod = any (ale) and 'SP' in (select public.my_roles()), 'space_id', s.space_id, 'loc', public.nume_loc(s.space_id),
    'sectii', (select jsonb_agg(jsonb_build_object('cod', q.cod, 'nume', q.nume) order by q.position) from public.cmd_sectii q where q.cod <> 'depozit' and (sef or q.cod = any (ale))),
    'in_tura', (select coalesce(jsonb_agg(jsonb_build_object('id', t.user_id, 'nume', t.nume, 'intrat', t.intrat, 'eu', t.user_id = auth.uid()) order by t.intrat), '[]') from horeca.fabrica_in_tura(s.cod) t),
    'sarcini', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'titlu', a.titlu, 'detaliu', a.detaliu, 'de_la', a.ora_de, 'pana_la', a.ora_pana, 'numai_in', a.zile, 'gata_de', public.nume_om(b.user_id), 'gata_la', b.la, 'pot_anula', coalesce(auth.uid() in (b.user_id, b.apasat_de) or 'SP' in (select public.my_roles()), false)) order by a.ora_de nulls last, a.position, a.id), '[]')
        from public.agenda_sarcini a left join public.agenda_bife b on b.sarcina_id = a.id and b.zi = z where a.activ and a.sectie = s.cod and a.ritm = 'zilnic' and (a.zile is null or extract(isodow from z)::int = any (a.zile))),
    'date_o_data', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'titlu', a.titlu, 'detaliu', a.detaliu, 'termen', to_jsonb(a)->>'termen') order by to_jsonb(a)->>'termen', a.id), '[]') from public.agenda_sarcini a   -- date de conducere; Done = sarcina_gata (0073)
        where a.activ and a.sectie = s.cod and a.ritm = 'o_data' and not exists (select 1 from public.agenda_bife b where b.sarcina_id = a.id)),
    'semifabricate', (select coalesce(jsonb_agg(jsonb_build_object('cod', e.cod, 'nume', e.nume, 'fel', e.fel, 'unitate', e.unitate_stoc, 'cantitate', q.cantitate, 'numarat_la', q.numarat_la, 'numarat_de', public.nume_om(q.numarat_de), 'minim', g.minim,
          'stare', case when q.id is null or q.zi < z - (select stoc_valabil_zile from public.prod_setari limit 1) or g.minim is null then 'gri' when q.cantitate < g.minim then 'rosu' else 'verde' end) order by e.fel, e.nume), '[]')
        from public.prod_semi e left join lateral (select * from public.prod_stoc k where k.semi = e.cod order by k.numarat_la desc, k.id desc limit 1) q on true left join public.prod_semi_prag g on g.semi = e.cod and g.sectie = s.cod where e.sectie = s.cod),
    'productie', (select coalesce(jsonb_agg(to_jsonb(p) order by p.stare = 'gata', p.produs), '[]') from horeca.fabrica_plan(s.cod, z) p),
    'plan_in_proba', (select mod <> 'pornit' from public.cmag_setari where id = 1),
    'rebut', (select coalesce(jsonb_agg(jsonb_build_object('nume', r.nume, 'cantitate', r.cantitate, 'unitate', r.unitate, 'motiv', r.motiv, 'cheie', r.cheie, 'pot_anula', r.bon_id is null and r.cheie is not null and (auth.uid() in (r.user_id, r.apasat_de) or 'SP' in (select public.my_roles())), 'de', public.nume_om(r.user_id), 'la', r.la) order by r.la desc), '[]') from public.rebut_linii r where r.sectie = s.cod and r.zi = z),
    'predari', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'destinatie', p.destinatie, 'bon', p.bon_numar, 'de', public.nume_om(p.predat_de), 'la', p.predat_la, 'preluat_de', public.nume_om(p.preluat_de), 'preluat_la', p.preluat_la, 'primit_la', p.primit_la, 'pot_anula', p.preluat_la is null and p.sectie = s.cod and (auth.uid() in (p.predat_de, p.apasat_de) or 'SP' in (select public.my_roles()))) order by p.predat_la desc), '[]') from public.fabrica_predari p where p.space_id = s.space_id and p.zi = z and p.sectie is distinct from 'depozit'),
    'produse', (select coalesce(jsonb_agg(jsonb_build_object('nume', c.nume, 'unitate', c.unitate) order by c.position, c.nume), '[]') from public.cmd_produse c where c.sectie = s.cod and c.activ),
    'destinatii', (select coalesce(jsonb_agg(m.name order by m.position), '[]') from public.spaces m where m.type = 'magazin'),
    'program', (select coalesce(jsonb_agg(to_jsonb(p) - 'user_id' order by p.zi, p.starts), '[]') from horeca.fabrica_program(s.cod, z, z + 6) p));
end $f$;

-- ============ 12. Legătura cu ecranul GM ============
-- Un rând pe secție: sarcini, oameni, ore. Se adaugă în gm_azi() la „oameni”.
create function horeca.gm_fabrica(p_acum timestamptz default now()) returns jsonb language sql stable security definer set search_path to '' as $f$
  select jsonb_agg(jsonb_build_object('sectie', s.nume, 'zi', z.zi, 'sarcini_azi', a.n, 'sarcini_gata', a.gata, 'in_tura', (select count(*) from horeca.fabrica_in_tura(s.cod, p_acum)), 'program', g.probleme,
      'ore', (select coalesce(jsonb_agg(jsonb_build_object('nume', o.nume, 'zi', o.zi, 'ore', o.ore, 'inca_in_tura', o.inca_in_tura, 'odihna_ore', o.odihna_ore, 'stare', o.stare) order by o.ore desc), '[]') from horeca.fabrica_ore(p_acum) o where o.sectie = s.cod and o.zi >= z.zi - 1 and o.stare <> 'verde'),
      'stare_ore', coalesce((select case when bool_or(o.stare = 'gri') then 'gri' when bool_or(o.stare = 'rosu') then 'rosu' when bool_or(o.stare = 'galben') then 'galben' else 'verde' end from horeca.fabrica_ore(p_acum) o where o.sectie = s.cod and o.zi >= z.zi - 1), 'gri')) order by s.position)
  from public.cmd_sectii s cross join lateral (select public.fabrica_zi(s.cod, p_acum) zi) z
    cross join lateral (select count(*) n, count(b.id) gata from public.agenda_sarcini q left join public.agenda_bife b on b.sarcina_id = q.id and b.zi = z.zi where q.activ and q.sectie = s.cod and q.ritm = 'zilnic' and (q.zile is null or extract(isodow from z.zi)::int = any (q.zile))) a
    cross join lateral (select coalesce(jsonb_agg(jsonb_build_object('nume', p.nume, 'stare', p.stare)), '[]') probleme from horeca.fabrica_program(s.cod, z.zi, z.zi) p where p.stare <> 'ok') g
  where s.cod <> 'depozit' $f$;

-- Corectura la „Planul de azi pe secție” din 0071: cmag_linii.trimis este cantitatea comandată, nu cea făcută. Realizatul vine din fabrica_plan. Aceleași câmpuri pentru pagină.
create or replace function horeca.gm_productie(p_org uuid, p_acum timestamptz default now()) returns jsonb language sql stable security definer set search_path to '' as $f$
  select coalesce(jsonb_agg(jsonb_build_object('nume', t.nume, 'unitate', t.unitate, 'plan', t.plan, 'realizat', t.realizat, 'stare', t.stare) order by t.ord, t.unitate), '[]') from (
    select s.position ord, s.nume, p.unitate, sum(p.plan) plan, sum(p.realizat) realizat,
      case when count(p.plan) = 0 or count(p.realizat) = 0 then 'gri' when bool_or(p.stare in ('sub_plan','nescris')) then 'galben' else 'verde' end stare
    from public.cmd_sectii s left join lateral horeca.fabrica_plan(s.cod, public.fabrica_zi(s.cod, p_acum)) p on true where s.cod <> 'depozit' and p_org = public.cmag_org() group by s.position, s.nume, p.unitate
    union all select 1000, 'Artizani, coacere', m.unitate, sum(coalesce(m.schimbat, m.aprobat, m.fix)), null, 'gri' from public.cmag_linii m   -- coacerea din magazine nu are încă Done, deci rămâne gri
      where m.zi = (p_acum at time zone 'Europe/Bucharest')::date and m.sectie = 'patiserie' and m.space_id in ('porumbescu','fructus') and p_org = public.cmag_org() group by m.unitate) t $f$;

-- Depășirea pragului intră în digestul de la 18:00, câte un rând pe om și zi; nu trimite alertă critică.
create function horeca.fabrica_semnale(p_acum timestamptz default now()) returns int language plpgsql security definer set search_path to '' as $f$
declare r record; n int := 0;
begin
  for r in select o.*, s.nume sectie_nume from horeca.fabrica_ore(p_acum) o join public.cmd_sectii s on s.cod = o.sectie where o.stare in ('galben','rosu') and o.zi >= public.fabrica_zi(o.sectie, p_acum) - 1 loop
    perform horeca.semnal(public.cmag_org(), 'warning', r.sectie_nume, 'ore_tura', 'ore_tura:' || r.user_id || ':' || r.zi, r.nume || ': ' || replace(r.ore::text, '.', ',') || ' ore în tura din ' || to_char(r.zi, 'DD.MM')); n := n + 1;
  end loop; return n;
end $f$;
-- Cu câteva minute înainte de rezumatul de la 18:00, ora României (vara și iarna).
do $do$ begin
  if to_regnamespace('cron') is not null then perform cron.schedule('fabrica-ore', '50 14,15 * * *', $c$select horeca.fabrica_semnale() where extract(hour from now() at time zone 'Europe/Bucharest') = 17$c$); end if;
end $do$;

-- ============ 13. Drepturi: totul închis, apoi numai funcțiile ecranului ============
do $$ declare t text; f regprocedure; begin
  foreach t in array array['fabrica_istoric','fabrica_predari','fabrica_tipar'] loop execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from public, anon, authenticated', t); end loop;
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname in ('public','horeca') and (p.proname like 'fabrica\_%' or p.proname in ('gm_fabrica','gm_productie')) loop execute format('revoke all on function %s from public, anon, authenticated', f); end loop; end $$;
grant execute on function public.fabrica_ecran(text), public.fabrica_gata(bigint, uuid), public.fabrica_anuleaza(bigint), public.fabrica_stoc(text, numeric, uuid), public.fabrica_semi_nou(text, text, text, text), public.fabrica_productie(text, text, text, numeric, uuid, uuid),
  public.fabrica_productie_inapoi(text, text), public.fabrica_rebut(text, text, text, numeric, text, uuid, uuid), public.fabrica_preda(text, text, text, uuid), public.fabrica_preia(bigint), public.fabrica_rebut_inapoi(uuid), public.fabrica_predare_inapoi(bigint) to authenticated;
commit;
