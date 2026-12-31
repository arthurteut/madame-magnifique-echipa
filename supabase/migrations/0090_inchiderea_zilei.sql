-- 0090: închiderea de zi cu monetar și proces-verbal asistat (responsabil → contabilitate). APLICATĂ pe live la 31.12.2026, cu acordul conducerii; fiecare magazin este oprit până îl pornește GM. Nu se rulează din nou.
-- Vine după 0057-0074. Nu depinde de 0083 și 0085-0089. Nu scrie în incasari_zi, nu schimbă nota zilei și nu calculează P&L.
-- Baza socotește tot: totalul pe cupiuri, fondul scăzut, diferențele, inversiunea card/numerar, starea zilei. Ecranul numai întreabă și arată.
-- Semnul diferenței este mereu „găsit minus casă”: card = POS − Vectron, numerar = (numărat − fond) − numerarul din raportul casei. De aceea o plată bătută invers dă două diferențe egale și de semn opus.
-- O sumă nescrisă rămâne null („de stabilit”), niciodată zero, și ține ziua galbenă.
begin;

-- ===== 1. Ce hotărăște conducerea =====
create table horeca.casa_setari (
  organization_id uuid not null, locatie_id text not null, fond numeric(10,2) not null default 300 check (fond >= 0),
  toleranta numeric(10,2) not null default 0 check (toleranta >= 0),               -- diferența acceptată fără proces-verbal
  prag_inversiune numeric(10,2) not null default 0 check (prag_inversiune >= 0),   -- cât pot să difere între ele cele două diferențe ca să fie socotite inversiune; 0 = egale la ban
  inchide_vanzator boolean not null default true,                                  -- închide și vânzătorul de pe tură, numai ziua de azi (hotărât de conducere la 31.12.2026); se poate opri pe magazin
  termen_pv_zile int check (termen_pv_zile between 0 and 60),                      -- în câte zile închide contabilitatea un proces-verbal; gol = de_stabilit, deci nimic nu e „depășit”
  activ_de date,                                                                   -- gol = nepornit la locația asta
  primary key (organization_id, locatie_id), foreign key (organization_id, locatie_id) references horeca.locatii (organization_id, id));
create table horeca.casa_cupiuri (organization_id uuid not null references horeca.organizations (id), valoare numeric(6,2) not null check (valoare > 0), activ boolean not null default true, primary key (organization_id, valoare));
-- lista hotărâtă de conducere la 31.12.2026; fiecare diferență își arată numai motivele ei, plus „Alt motiv”. Se schimbă din rânduri, nu din cod.
create table horeca.casa_motive (
  organization_id uuid not null references horeca.organizations (id), cod text not null check (cod ~ '^[a-z_]{2,30}$'), nume text not null, tipuri text[] not null check (cardinality(tipuri) > 0 and tipuri <@ array['card', 'numerar', 'inversiune']),
  sens text not null check (sens in ('plus', 'minus', 'ales', 'inversiune')),   -- cum mișcă diferența: mereu în plus, mereu în minus, alege omul, sau explică și cardul, și numerarul, cu semn opus
  cere_poza boolean not null default false, cere_text boolean not null default false, activ boolean not null default true, pozitie int not null default 0, primary key (organization_id, cod));

-- ===== 2. Ziua, procesele-verbale, jurnalul =====
create table horeca.casa_inchideri (
  id bigint generated always as identity primary key, organization_id uuid not null, locatie_id text not null, zi date not null,
  card_vectron numeric(12,2) check (card_vectron >= 0), card_pos numeric(12,2) check (card_pos >= 0), numerar_z numeric(12,2) check (numerar_z >= 0),
  cupiuri jsonb not null default '{}', numerar_gasit numeric(12,2) check (numerar_gasit >= 0),            -- totalul numărat, cu tot cu fond; null cât timp lipsește o cupiură
  fond numeric(10,2) not null, toleranta numeric(10,2) not null, prag_inversiune numeric(10,2) not null,  -- regulile din ziua aceea; o schimbare de mai târziu nu rescrie trecutul
  dif_card numeric(12,2) generated always as (card_pos - card_vectron) stored, dif_numerar numeric(12,2) generated always as (numerar_gasit - fond - numerar_z) stored,
  z_scos_la timestamptz, z_scos_de uuid, poza_z text, predat_la timestamptz, predat_de uuid,
  trimisa_la timestamptz, trimisa_de uuid, creata_de uuid not null, creata_la timestamptz not null default now(),
  unique (organization_id, locatie_id, zi), foreign key (organization_id, locatie_id) references horeca.locatii (organization_id, id));
create table horeca.casa_pv (
  id bigint generated always as identity primary key, inchidere_id bigint not null references horeca.casa_inchideri (id), tip text not null check (tip in ('card', 'numerar', 'inversiune')),
  card_vectron numeric(12,2), card_pos numeric(12,2), numerar_z numeric(12,2), numerar_net numeric(12,2), dif_card numeric(12,2), dif_numerar numeric(12,2),
  poza text, completat_de uuid, completat_la timestamptz,
  stare text not null default 'deschis' check (stare in ('deschis', 'rezolvat', 'acceptat', 'retras')),   -- retras = sumele au fost corectate și diferența nu mai există sau e în alt proces-verbal
  inchis_de uuid, inchis_la timestamptz, nota text not null default '', creat_la timestamptz not null default now(),
  check (stare not in ('rezolvat', 'acceptat') or (inchis_de is not null and inchis_la is not null and length(trim(nota)) > 2)));
create unique index casa_pv_unul on horeca.casa_pv (inchidere_id, tip) where stare = 'deschis';
-- motivele bifate, fiecare cu suma lui, dacă omul o știe. Suma lipsă rămâne lipsă: nu explică nimic și se spune.
create table horeca.casa_pv_motive (
  pv_id bigint not null references horeca.casa_pv (id), organization_id uuid not null, cod text not null, suma numeric(12,2) check (suma > 0), semn int check (semn in (-1, 1)), text text not null default '', poza text,
  primary key (pv_id, cod), foreign key (organization_id, cod) references horeca.casa_motive (organization_id, cod));
create index casa_pv_zi on horeca.casa_pv (inchidere_id);
create table horeca.casa_jurnal (
  id bigint generated always as identity primary key, organization_id uuid not null, locatie_id text, inchidere_id bigint references horeca.casa_inchideri (id), pv_id bigint references horeca.casa_pv (id),
  la timestamptz not null default clock_timestamp(), cine uuid, fapta text not null, detaliu jsonb not null default '{}', motiv text not null default '');
create index casa_jurnal_zi on horeca.casa_jurnal (inchidere_id, id);
create function horeca.casa_jurnal_fix() returns trigger language plpgsql set search_path to '' as $f$ begin raise exception 'Jurnalul închiderilor nu se modifică și nu se șterge.' using errcode = '42501'; end $f$;
create trigger casa_jurnal_fix before update or delete on horeca.casa_jurnal for each row execute function horeca.casa_jurnal_fix();
create trigger casa_jurnal_gol before truncate on horeca.casa_jurnal for each statement execute function horeca.casa_jurnal_fix();
-- fără politici: se intră numai prin funcțiile de mai jos
do $$ declare t text; begin foreach t in array array['casa_setari', 'casa_cupiuri', 'casa_motive', 'casa_inchideri', 'casa_pv', 'casa_pv_motive', 'casa_jurnal'] loop
  execute format('alter table horeca.%I enable row level security', t); execute format('revoke all on horeca.%I from public, anon, authenticated', t); execute format('grant select on horeca.%I to service_role', t); end loop; end $$;

insert into horeca.casa_setari (organization_id, locatie_id) select organization_id, id from horeca.locatii where tip = 'magazin' and portal_space_id is not null;
insert into horeca.casa_cupiuri (organization_id, valoare) select distinct l.organization_id, v from horeca.locatii l, unnest(array[500, 200, 100, 50, 20, 10, 5, 1, 0.50, 0.10, 0.05, 0.01]) v where l.tip = 'magazin' and l.portal_space_id is not null;
insert into horeca.casa_motive (organization_id, cod, nume, tipuri, sens, cere_poza, cere_text, pozitie) select o.organization_id, v.* from (select distinct organization_id from horeca.locatii where tip = 'magazin' and portal_space_id is not null) o, (values
  ('cash_nu_card', 'Bătut greșit Cash în loc de Card', array['inversiune'], 'inversiune', false, false, 1),
  ('card_nu_cash', 'Bătut greșit Card în loc de Cash', array['inversiune'], 'inversiune', false, false, 2),
  ('plata_casa', 'Plată din casă (cumpărătură urgentă / avans / protocol)', array['numerar'], 'minus', true, false, 3),
  ('rest', 'Rest greșit la client (dat prea mult / prea puțin)', array['numerar'], 'ales', false, false, 4),
  ('fond_preluare', 'Diferență de fond de casă la preluarea turei', array['numerar'], 'ales', false, false, 5),
  ('numarat_gresit', 'Bancnotă / monedă numărată greșit sau rătăcită', array['numerar'], 'ales', false, false, 6),
  ('bon_dublu', 'Bon bătut de două ori / neanulat corect pe casa de marcat', array['card'], 'minus', false, false, 7),
  ('alt_terminal', 'Plată pe alt terminal / lipsă legătură POS ↔ Vectron', array['card'], 'ales', false, false, 8),
  ('livrator', 'Comandă livrator / voucher / bon de masă trecut greșit la altă metodă de plată', array['card'], 'ales', false, false, 9),
  ('alt', 'Alt motiv', array['card', 'numerar', 'inversiune'], 'ales', false, true, 10)) v;

-- ===== 3. Cine are voie. Nu contează is_admin sau sees_all: numai rolul. =====
create function horeca.casa_org() returns uuid language sql stable security definer set search_path to '' as $f$ select x.id from horeca.organizations x where x.activa and horeca.are_portal(x.id) order by x.slug limit 1 $f$;
-- 'RL' = responsabilul, numai la magazinul lui; 'V' = vânzătorul de pe tura de azi, cât timp conducerea nu l-a oprit; altfel nimic
create function horeca.casa_drept(p_space text) returns text language sql stable security definer set search_path to '' as $f$
  select case when not public.is_member() then null
    when 'RL' in (select public.rolurile_omului(auth.uid())) and exists (select 1 from public.profile_spaces s where s.user_id = auth.uid() and s.space_id = p_space) then 'RL'
    when exists (select 1 from horeca.casa_setari c join horeca.locatii l on l.organization_id = c.organization_id and l.id = c.locatie_id where l.portal_space_id = p_space and c.inchide_vanzator)
      and exists (select 1 from public.rolurile_omului(auth.uid()) r where r in ('V', 'VT', 'BAR')) and exists (select 1 from public.shifts t where t.user_id = auth.uid() and t.space_id = p_space and not t.fara_pontaj and t.day = (now() at time zone 'Europe/Bucharest')::date) then 'V' end $f$;
create function horeca.casa_e_ec() returns boolean language sql stable security definer set search_path to '' as $f$ select public.is_member() and coalesce(horeca.pnl_drept(horeca.casa_org()) = 'control', false) $f$;    -- numai EC; ADM nu
create function horeca.casa_e_gm() returns boolean language sql stable security definer set search_path to '' as $f$ select public.is_member() and coalesce(horeca.pnl_drept(horeca.casa_org()) = 'complet', false) $f$;
create function public.inchidere_am() returns text language sql stable security definer set search_path to '' as $f$
  select case when horeca.casa_e_ec() then 'EC' when horeca.casa_e_gm() then 'GM' else (select min(horeca.casa_drept(l.portal_space_id)) from horeca.locatii l join horeca.casa_setari c on c.organization_id = l.organization_id and c.locatie_id = l.id where c.activ_de is not null) end $f$;   -- cât timp magazinul nu e pornit, responsabilul nu vede nimic nou

-- ===== 4. Socoteala =====
create function horeca.casa_scrie(i horeca.casa_inchideri, p_fapta text, p_detaliu jsonb default '{}', p_motiv text default '', p_pv bigint default null) returns void language sql security definer set search_path to '' as $f$
  insert into horeca.casa_jurnal (organization_id, locatie_id, inchidere_id, pv_id, cine, fapta, detaliu, motiv) values (i.organization_id, i.locatie_id, i.id, p_pv, auth.uid(), p_fapta, jsonb_strip_nulls(p_detaliu), coalesce(trim(p_motiv), '')) $f$;
create function horeca.casa_nume(p_org uuid, p_loc text) returns text language sql stable security definer set search_path to '' as $f$ select nume from horeca.locatii where organization_id = p_org and id = p_loc $f$;
create function horeca.casa_anunta_ec(i horeca.casa_inchideri, p_titlu text) returns void language sql security definer set search_path to '' as $f$   -- fără sume în notificare
  insert into public.notifications (user_id, kind, title, body, url) select m.user_id, 'important', p_titlu, horeca.casa_nume(i.organization_id, i.locatie_id) || ', ' || to_char(i.zi, 'DD.MM') || ': închiderea are ceva de lămurit.', '#/inchidere'
  from horeca.organization_members m where m.organization_id = i.organization_id and m.activ and m.rol = 'finance' and m.user_id is distinct from auth.uid() and 'EC' in (select public.rolurile_omului(m.user_id)) $f$;
create function horeca.casa_anunta_rl(p_space text, p_zi date, p_titlu text, p_text text) returns void language sql security definer set search_path to '' as $f$
  insert into public.notifications (user_id, kind, title, body, url, space_id) select distinct p.user_id, 'important', p_titlu, 'Închiderea din ' || to_char(p_zi, 'DD.MM') || p_text, '#/inchidere?zi=' || p_zi, p_space
  from public.profile_spaces p join public.profiles o on o.user_id = p.user_id and o.active where p.space_id = p_space and p.user_id is distinct from auth.uid() and 'RL' in (select public.rolurile_omului(p.user_id)) $f$;
-- ce diferențe are ziua acum: card, numerar sau una singură, inversiune
create function horeca.casa_tipuri(i horeca.casa_inchideri) returns text[] language sql immutable set search_path to '' as $f$
  select case when abs(i.dif_card) > i.toleranta and abs(i.dif_numerar) > i.toleranta and sign(i.dif_card) = -sign(i.dif_numerar) and abs(i.dif_card + i.dif_numerar) <= i.prag_inversiune then array['inversiune']
    else array_remove(array[case when abs(i.dif_card) > i.toleranta then 'card' end, case when abs(i.dif_numerar) > i.toleranta then 'numerar' end], null) end $f$;
-- direcția inversiunii o spune semnul: pe POS mai mult decât în casă = clientul a plătit cu cardul, dar s-a bătut cash
-- și suma o știe baza: partea comună a celor două diferențe. Omul o poate schimba.
create function horeca.casa_pune_inversiunea(i horeca.casa_inchideri, p_pv bigint) returns void language sql security definer set search_path to '' as $f$
  delete from horeca.casa_pv_motive where pv_id = p_pv;
  insert into horeca.casa_pv_motive (pv_id, organization_id, cod, suma) select p_pv, m.organization_id, m.cod, least(abs(i.dif_card), abs(i.dif_numerar)) from horeca.casa_motive m where m.organization_id = i.organization_id and m.activ and m.cod = case when i.dif_card > 0 then 'cash_nu_card' else 'card_nu_cash' end $f$;
-- Cât rămâne neexplicat dintr-o diferență. Inversiunea explică și cardul, și numerarul, cu aceeași sumă; dacă e bifată la card, scade și din numerar.
create function horeca.casa_rest(v horeca.casa_pv, p_parte text) returns numeric language sql stable security definer set search_path to '' as $f$
  select case p_parte when 'card' then v.dif_card else v.dif_numerar end - coalesce((select sum(m.suma * case when c.sens <> 'inversiune' then m.semn when (m.cod = 'cash_nu_card') = (p_parte = 'card') then 1 else -1 end)
    from horeca.casa_pv_motive m join horeca.casa_motive c on c.organization_id = m.organization_id and c.cod = m.cod join horeca.casa_pv w on w.id = m.pv_id
    where m.suma is not null and (w.id = v.id or (w.inchidere_id = v.inchidere_id and w.stare <> 'retras' and w.tip = 'card' and v.tip = 'numerar' and c.sens = 'inversiune'))), 0) $f$;
-- contabilitatea a închis procesul-verbal pe exact aceeași diferență
create function horeca.casa_lamurit(i horeca.casa_inchideri, p_tip text) returns boolean language sql stable security definer set search_path to '' as $f$
  select exists (select 1 from horeca.casa_pv v where v.inchidere_id = i.id and v.tip = p_tip and v.stare in ('rezolvat', 'acceptat') and (p_tip = 'numerar' or v.dif_card = i.dif_card) and (p_tip = 'card' or v.dif_numerar = i.dif_numerar)) $f$;
-- Starea zilei. Verde: ambele comparații bat și nu lipsește nimic. Rezolvată: au fost diferențe, contabilitatea le-a închis. Restul trimis = galben.
create function horeca.casa_stare(i horeca.casa_inchideri) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare l text[]; t text[]; d boolean; begin
  if i.id is null then return jsonb_build_object('stare', 'neinchisa', 'lipsa', '[]'::jsonb); end if;
  t := horeca.casa_tipuri(i); d := exists (select 1 from unnest(t) x where not horeca.casa_lamurit(i, x));
  l := array_remove(array[case when i.card_vectron is null then 'card_vectron' end, case when i.card_pos is null then 'card_pos' end, case when i.numerar_z is null then 'numerar_z' end, case when i.numerar_gasit is null then 'monetar' end,
    case when i.z_scos_la is null then 'z_nescos' end, case when i.poza_z is null then 'poza_z' end, case when i.predat_la is null then 'predare' end,
    case when exists (select 1 from horeca.casa_pv v where v.inchidere_id = i.id and v.stare = 'deschis' and not exists (select 1 from horeca.casa_pv_motive m where m.pv_id = v.id)) then 'motiv_pv' end], null);
  return jsonb_build_object('lipsa', to_jsonb(l), 'stare', case when i.trimisa_la is null then 'in_lucru' when cardinality(l) > 0 or d then 'galben' when cardinality(t) = 0 then 'verde' else 'rezolvata' end); end $f$;
-- Procesele-verbale se deschid, se leagă și se retrag singure, după fiecare sumă schimbată.
create function horeca.casa_reface(p_id bigint) returns horeca.casa_inchideri language plpgsql security definer set search_path to '' as $f$
declare i horeca.casa_inchideri; t text[]; x text; v horeca.casa_pv; nou bigint; net numeric; c boolean; n boolean; ceva boolean := false; begin
  select * into i from horeca.casa_inchideri where id = p_id for update; t := horeca.casa_tipuri(i); net := i.numerar_gasit - i.fond;
  for v in select * from horeca.casa_pv where inchidere_id = i.id and stare = 'deschis' and tip <> all (t) loop
    update horeca.casa_pv set stare = 'retras' where id = v.id; perform horeca.casa_scrie(i, 'pv_retras', jsonb_build_object('tip', v.tip, 'dif_card', v.dif_card, 'dif_numerar', v.dif_numerar), case when 'inversiune' = any (t) then 'legat în inversiune' else 'sumele s-au schimbat' end, v.id); end loop;
  foreach x in array t loop
    continue when horeca.casa_lamurit(i, x); c := x <> 'numerar'; n := x <> 'card';
    select * into v from horeca.casa_pv where inchidere_id = i.id and tip = x and stare = 'deschis';
    if v.id is null then
      insert into horeca.casa_pv (inchidere_id, tip, card_vectron, card_pos, dif_card, numerar_z, numerar_net, dif_numerar)
        values (i.id, x, case when c then i.card_vectron end, case when c then i.card_pos end, case when c then i.dif_card end, case when n then i.numerar_z end, case when n then net end, case when n then i.dif_numerar end) returning id into nou;
      if x = 'inversiune' then perform horeca.casa_pune_inversiunea(i, nou); end if;
      perform horeca.casa_scrie(i, 'pv_deschis', jsonb_build_object('tip', x, 'dif_card', case when c then i.dif_card end, 'dif_numerar', case when n then i.dif_numerar end), '', nou); ceva := true;
    elsif (c and (v.card_vectron, v.card_pos) is distinct from (i.card_vectron, i.card_pos)) or (n and (v.numerar_z, v.numerar_net) is distinct from (i.numerar_z, net)) then
      update horeca.casa_pv set card_vectron = case when c then i.card_vectron end, card_pos = case when c then i.card_pos end, dif_card = case when c then i.dif_card end, numerar_z = case when n then i.numerar_z end, numerar_net = case when n then net end, dif_numerar = case when n then i.dif_numerar end where id = v.id;
      if x = 'inversiune' and v.completat_la is null then perform horeca.casa_pune_inversiunea(i, v.id); end if;
      perform horeca.casa_scrie(i, 'pv_sume', jsonb_build_object('tip', x, 'inainte_card', v.dif_card, 'inainte_numerar', v.dif_numerar, 'dif_card', case when c then i.dif_card end, 'dif_numerar', case when n then i.dif_numerar end), '', v.id); end if; end loop;
  if ceva and i.trimisa_la is not null then perform horeca.casa_anunta_ec(i, 'Închidere corectată, cu o diferență'); end if;
  return i; end $f$;

-- ===== 5. Pașii de pe telefon =====
-- Ia ziua pentru scris: dreptul, ziua, pornirea și, după trimitere, motivul corecturii.
create function horeca.casa_ia(p_space text, p_zi date, p_motiv text default null, p_corectura boolean default true) returns horeca.casa_inchideri language plpgsql security definer set search_path to '' as $f$
declare d text := horeca.casa_drept(p_space); azi date := (now() at time zone 'Europe/Bucharest')::date; s horeca.casa_setari; i horeca.casa_inchideri; begin
  if d is null then raise exception 'Închiderea o face responsabilul magazinului.' using errcode = '42501'; end if;
  select c.* into s from horeca.casa_setari c join horeca.locatii l on l.organization_id = c.organization_id and l.id = c.locatie_id where l.portal_space_id = p_space;
  if s.activ_de is null then raise exception 'Închiderea zilei nu este pornită încă la magazinul acesta.'; end if;
  if p_zi is null or p_zi > azi or p_zi < s.activ_de or (d = 'V' and p_zi <> azi) then raise exception 'Ziua aceasta nu se poate închide de aici.'; end if;
  if public.agenda_zi_inchisa(p_space, p_zi) then raise exception 'Magazinul a fost închis în ziua aceea.'; end if;
  insert into horeca.casa_inchideri (organization_id, locatie_id, zi, fond, toleranta, prag_inversiune, creata_de) values (s.organization_id, s.locatie_id, p_zi, s.fond, s.toleranta, s.prag_inversiune, auth.uid()) on conflict do nothing;
  select * into i from horeca.casa_inchideri where organization_id = s.organization_id and locatie_id = s.locatie_id and zi = p_zi for update;
  if i.trimisa_la is null and (i.fond, i.toleranta, i.prag_inversiune) is distinct from (s.fond, s.toleranta, s.prag_inversiune) then
    update horeca.casa_inchideri set fond = s.fond, toleranta = s.toleranta, prag_inversiune = s.prag_inversiune where id = i.id returning * into i; end if;
  if i.trimisa_la is not null and p_corectura and length(trim(coalesce(p_motiv, ''))) < 3 then raise exception 'Ziua a fost trimisă. Scrie pe scurt de ce corectezi.' using errcode = 'P0002'; end if;
  return i; end $f$;

create function public.inchidere_card(p_space text, p_zi date, p_vectron numeric, p_pos numeric, p_motiv text default null) returns jsonb language plpgsql security definer set search_path to '' as $f$
declare i horeca.casa_inchideri := horeca.casa_ia(p_space, p_zi, p_motiv); begin
  if p_vectron < 0 or p_pos < 0 then raise exception 'Suma nu poate fi sub zero.'; end if;
  update horeca.casa_inchideri set card_vectron = p_vectron, card_pos = p_pos where id = i.id;
  perform horeca.casa_scrie(i, 'card', jsonb_build_object('vectron', p_vectron, 'pos', p_pos, 'inainte_vectron', i.card_vectron, 'inainte_pos', i.card_pos), p_motiv); perform horeca.casa_reface(i.id);
  return public.inchidere_ecran(p_space, p_zi); end $f$;
-- Z-ul se scoate în fiecare seară, și când cardul nu bate (hotărât de conducere la 31.12.2026): diferența merge în procesul-verbal, iar ziua rămâne galbenă până o închide contabilitatea.
create function public.inchidere_z(p_space text, p_zi date, p_numerar numeric, p_scos boolean, p_motiv text default null) returns jsonb language plpgsql security definer set search_path to '' as $f$
declare i horeca.casa_inchideri := horeca.casa_ia(p_space, p_zi, p_motiv); begin
  if p_numerar < 0 then raise exception 'Suma nu poate fi sub zero.'; end if;
  if p_scos and i.poza_z is null then raise exception 'Fă întâi poza Raportului Z.' using errcode = 'P0001'; end if;   -- fără poza obligatorie nu există Done, nici din afara ecranului
  update horeca.casa_inchideri set numerar_z = p_numerar, z_scos_la = case when p_scos then coalesce(z_scos_la, now()) else z_scos_la end, z_scos_de = case when p_scos then coalesce(z_scos_de, auth.uid()) else z_scos_de end where id = i.id;
  perform horeca.casa_scrie(i, case when p_scos and i.z_scos_la is null then 'z_scos' else 'numerar_casa' end, jsonb_build_object('numerar', p_numerar, 'inainte', i.numerar_z, 'sursa', case when p_scos or i.z_scos_la is not null then 'Z' else 'X' end), p_motiv); perform horeca.casa_reface(i.id);
  return public.inchidere_ecran(p_space, p_zi); end $f$;
-- Numărătoarea se poate salva și pe jumătate; pasul e gata numai cu toate cupiurile (casa_stare), altfel ziua nu e verde.
-- p_cupiuri: {"200": 3, "0.5": 12}. O cupiură lipsă sau null = nenumărată, deci totalul rămâne de stabilit.
create function public.inchidere_monetar(p_space text, p_zi date, p_cupiuri jsonb, p_motiv text default null) returns jsonb language plpgsql security definer set search_path to '' as $f$
declare i horeca.casa_inchideri := horeca.casa_ia(p_space, p_zi, p_motiv); t numeric; lipsesc int; begin
  if jsonb_typeof(p_cupiuri) is distinct from 'object' or exists (select 1 from jsonb_each(p_cupiuri) e where jsonb_typeof(e.value) not in ('number', 'null') or (jsonb_typeof(e.value) = 'number' and e.value::text !~ '^\d{1,5}$')
    or not exists (select 1 from horeca.casa_cupiuri c where c.organization_id = i.organization_id and c.activ and trim_scale(c.valoare)::text = e.key)) then raise exception 'Scrie câte bucăți sunt din fiecare, cu numere întregi.'; end if;
  select sum(c.valoare * (p_cupiuri ->> trim_scale(c.valoare)::text)::int), count(*) filter (where p_cupiuri ->> trim_scale(c.valoare)::text is null) into t, lipsesc from horeca.casa_cupiuri c where c.organization_id = i.organization_id and c.activ;
  update horeca.casa_inchideri set cupiuri = p_cupiuri, numerar_gasit = case when lipsesc = 0 then t end where id = i.id;
  perform horeca.casa_scrie(i, 'monetar', jsonb_build_object('cupiuri', p_cupiuri, 'total', case when lipsesc = 0 then t end, 'inainte', i.numerar_gasit), p_motiv); perform horeca.casa_reface(i.id);
  return public.inchidere_ecran(p_space, p_zi); end $f$;
create function horeca.casa_poza_buna(p_space text, p_cale text) returns void language plpgsql stable security definer set search_path to '' as $f$ begin
  if p_cale is null or split_part(p_cale, '/', 1) <> p_space or not exists (select 1 from storage.objects o where o.bucket_id = 'casa' and o.name = p_cale and o.owner_id = auth.uid()::text) then raise exception 'Poza nu a ajuns. Încearcă din nou.'; end if; end $f$;
create function public.inchidere_poza(p_space text, p_zi date, p_fel text, p_cale text) returns jsonb language plpgsql security definer set search_path to '' as $f$
declare i horeca.casa_inchideri := horeca.casa_ia(p_space, p_zi, null, false); begin
  if p_fel is null or p_fel <> 'z' then raise exception 'Alege ce ai fotografiat.'; end if; perform horeca.casa_poza_buna(p_space, p_cale);
  update horeca.casa_inchideri set poza_z = p_cale where id = i.id;
  perform horeca.casa_scrie(i, 'poza_' || p_fel, jsonb_build_object('cale', p_cale, 'inainte', i.poza_z));   -- poza veche rămâne în spațiu și în jurnal
  return public.inchidere_ecran(p_space, p_zi); end $f$;
-- p_motive: [{cod, suma, sens: 'plus' | 'minus', text, poza}]. Lista înlocuiește ce era bifat; ce era rămâne în jurnal.
create function public.inchidere_pv(p_id bigint, p_motive jsonb, p_poza text default null) returns jsonb language plpgsql security definer set search_path to '' as $f$
declare v horeca.casa_pv; i horeca.casa_inchideri; s text; m horeca.casa_motive; e jsonb; vechi jsonb; pz text; su numeric; begin
  select * into v from horeca.casa_pv where id = p_id; select * into i from horeca.casa_inchideri where id = v.inchidere_id; select portal_space_id into s from horeca.locatii where organization_id = i.organization_id and id = i.locatie_id;
  if v.id is null or horeca.casa_drept(s) is null then raise exception 'Procesul-verbal nu este al magazinului tău.' using errcode = '42501'; end if;
  i := horeca.casa_ia(s, i.zi, null, false); select * into v from horeca.casa_pv where id = p_id for update; if v.stare <> 'deschis' then raise exception 'Procesul-verbal nu mai este deschis.'; end if;
  if jsonb_typeof(p_motive) is distinct from 'array' or jsonb_array_length(p_motive) = 0 then raise exception 'Bifează cel puțin un motiv.'; end if;
  select coalesce(jsonb_agg(to_jsonb(x) - 'organization_id' - 'pv_id'), '[]') into vechi from horeca.casa_pv_motive x where x.pv_id = p_id;
  delete from horeca.casa_pv_motive where pv_id = p_id;
  for e in select value from jsonb_array_elements(p_motive) loop
    -- la două diferențe de semn opus, dar nu egale, inversiunea se poate bifa la card și explică și numerarul
    select * into m from horeca.casa_motive where organization_id = i.organization_id and cod = e->>'cod' and activ and (v.tip = any (tipuri) or (sens = 'inversiune' and v.tip = 'card' and abs(i.dif_numerar) > i.toleranta and sign(i.dif_card) = -sign(i.dif_numerar)));
    if m.cod is null then raise exception 'Alege motivul din listă.'; end if; su := (e->>'suma')::numeric;
    if su <= 0 then raise exception 'Suma de la „%” trebuie să fie mai mare ca zero.', m.nume; end if;
    if m.cere_text and length(trim(coalesce(e->>'text', ''))) < 3 then raise exception 'Scrie motivul într-o propoziție.'; end if;
    if su is not null and m.sens = 'ales' and coalesce(e->>'sens', '') not in ('plus', 'minus') then raise exception 'Alege: în plus sau în minus.'; end if;
    pz := coalesce(e->>'poza', (select x->>'poza' from jsonb_array_elements(vechi) x where x->>'cod' = m.cod));
    if e->>'poza' is not null and not exists (select 1 from jsonb_array_elements(vechi) x where x->>'poza' = e->>'poza') then perform horeca.casa_poza_buna(s, e->>'poza'); end if;
    if m.cere_poza and pz is null then raise exception 'La plata din casă poza bonului este obligatorie.'; end if;
    insert into horeca.casa_pv_motive (pv_id, organization_id, cod, suma, semn, text, poza) values (p_id, i.organization_id, m.cod, su, case when m.sens = 'plus' or (m.sens = 'ales' and e->>'sens' = 'plus') then 1 when m.sens = 'minus' or (m.sens = 'ales' and e->>'sens' = 'minus') then -1 end, left(trim(coalesce(e->>'text', '')), 300), pz); end loop;
  if p_poza is not null and p_poza is distinct from v.poza then perform horeca.casa_poza_buna(s, p_poza); end if;
  update horeca.casa_pv set poza = coalesce(p_poza, poza), completat_de = auth.uid(), completat_la = now() where id = p_id;
  perform horeca.casa_scrie(i, 'pv_completat', jsonb_build_object('motive', p_motive, 'inainte', vechi, 'poza', p_poza), '', p_id);
  return public.inchidere_ecran(s, i.zi); end $f$;
-- Omul poate pleca oricând: trimiterea nu cere ca ziua să fie verde.
create function public.inchidere_trimite(p_space text, p_zi date, p_predat boolean) returns jsonb language plpgsql security definer set search_path to '' as $f$
declare i horeca.casa_inchideri := horeca.casa_ia(p_space, p_zi, null, false); prima boolean := i.trimisa_la is null; begin
  update horeca.casa_inchideri set trimisa_la = coalesce(trimisa_la, now()), trimisa_de = coalesce(trimisa_de, auth.uid()), predat_la = case when p_predat then coalesce(predat_la, now()) else predat_la end, predat_de = case when p_predat then coalesce(predat_de, auth.uid()) else predat_de end where id = i.id returning * into i;
  perform horeca.casa_scrie(i, case when prima then 'trimisa' else 'completata' end, horeca.casa_stare(i) || jsonb_build_object('predat', p_predat));
  if prima then perform public.act(auth.uid(), p_space, 'inchidere', 'a trimis închiderea zilei', '#/inchidere');   -- fără sume și fără stare: jurnalul șefilor e citit și de alții
    if exists (select 1 from horeca.casa_pv v where v.inchidere_id = i.id and v.stare = 'deschis') then perform horeca.casa_anunta_ec(i, 'Închidere de lămurit'); end if;
    if horeca.casa_drept(p_space) = 'V' and horeca.casa_stare(i) -> 'lipsa' <> '[]'::jsonb then perform horeca.casa_anunta_rl(p_space, p_zi, 'Închidere de completat', ': a rămas ceva de completat.'); end if; end if;
  return public.inchidere_ecran(p_space, p_zi); end $f$;

-- ===== 6. Ce se vede =====
create function horeca.casa_pv_j(i horeca.casa_inchideri, p_retrase boolean default false) returns jsonb language sql stable security definer set search_path to '' as $f$
  select coalesce(jsonb_agg(jsonb_build_object('id', v.id, 'tip', v.tip, 'card_vectron', v.card_vectron, 'card_pos', v.card_pos, 'numerar_z', v.numerar_z, 'numerar_net', v.numerar_net, 'dif_card', v.dif_card, 'dif_numerar', v.dif_numerar,
    'motive', (select coalesce(jsonb_agg(jsonb_build_object('cod', m.cod, 'nume', c.nume, 'suma', m.suma, 'sens', case m.semn when 1 then 'plus' when -1 then 'minus' end, 'text', m.text, 'poza', m.poza) order by c.pozitie), '[]') from horeca.casa_pv_motive m join horeca.casa_motive c on c.organization_id = m.organization_id and c.cod = m.cod where m.pv_id = v.id),
    'rest_card', horeca.casa_rest(v, 'card'), 'rest_numerar', horeca.casa_rest(v, 'numerar'), 'poza', v.poza, 'completat_de', public.nume_om(v.completat_de), 'stare', v.stare, 'nota', v.nota, 'inchis_de', public.nume_om(v.inchis_de), 'inchis_la', v.inchis_la) order by v.id), '[]')
  from horeca.casa_pv v where v.inchidere_id = i.id and (p_retrase or v.stare <> 'retras') $f$;
create function horeca.casa_zi_j(i horeca.casa_inchideri) returns jsonb language sql stable security definer set search_path to '' as $f$
  select horeca.casa_stare(i) || case when i.id is null then '{}' else jsonb_build_object('card_vectron', i.card_vectron, 'card_pos', i.card_pos, 'dif_card', i.dif_card, 'numerar_z', i.numerar_z, 'cupiuri', i.cupiuri, 'numerar_gasit', i.numerar_gasit, 'fond', i.fond,
    'numerar_net', i.numerar_gasit - i.fond, 'dif_numerar', i.dif_numerar, 'z_scos', i.z_scos_la is not null, 'poza_z', i.poza_z, 'predat', i.predat_la is not null, 'trimisa_la', i.trimisa_la, 'trimisa_de', public.nume_om(i.trimisa_de), 'pv', horeca.casa_pv_j(i)) end $f$;
create function public.inchidere_ecran(p_space text, p_zi date default null) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare d text; azi date := (now() at time zone 'Europe/Bucharest')::date; z date := coalesce(p_zi, azi); s horeca.casa_setari; i horeca.casa_inchideri; begin
  if p_space is null then select l.portal_space_id into p_space from horeca.locatii l join horeca.casa_setari c on c.organization_id = l.organization_id and c.locatie_id = l.id where c.activ_de is not null and horeca.casa_drept(l.portal_space_id) = 'V' order by 1 limit 1; end if;   -- vânzătorul: magazinul turei de azi
  d := horeca.casa_drept(p_space);
  if d is null then raise exception 'Închiderea o vede responsabilul magazinului.' using errcode = '42501'; end if; if d = 'V' and z <> azi then raise exception 'Vezi numai ziua de azi.' using errcode = '42501'; end if;
  select c.* into s from horeca.casa_setari c join horeca.locatii l on l.organization_id = c.organization_id and l.id = c.locatie_id where l.portal_space_id = p_space;
  select * into i from horeca.casa_inchideri where organization_id = s.organization_id and locatie_id = s.locatie_id and zi = z;
  return jsonb_build_object('space_id', p_space, 'nume', public.nume_loc(p_space), 'azi', azi, 'zi', z, 'pornit', s.activ_de is not null, 'inchis', public.agenda_zi_inchisa(p_space, z), 'fond', coalesce(i.fond, s.fond),
    'cupiuri', (select jsonb_agg(trim_scale(c.valoare) order by c.valoare desc) from horeca.casa_cupiuri c where c.organization_id = s.organization_id and c.activ),
    'motive', (select jsonb_agg(jsonb_build_object('cod', m.cod, 'nume', m.nume, 'tipuri', m.tipuri, 'sens', m.sens, 'cere_poza', m.cere_poza, 'cere_text', m.cere_text) order by m.pozitie) from horeca.casa_motive m where m.organization_id = s.organization_id and m.activ),
    'ziua', horeca.casa_zi_j(i),
    -- zilele de completat, oricât de vechi, și ultimele șapte; vânzătorul nu le vede
    'zile', case when d = 'RL' and s.activ_de is not null then (select coalesce(jsonb_agg(jsonb_build_object('zi', x.zi, 'stare', x.st ->> 'stare', 'lipsa', x.st -> 'lipsa') order by x.zi desc), '[]') from (select g::date zi, horeca.casa_stare(k) st from generate_series(s.activ_de, azi - 1, interval '1 day') g
      left join horeca.casa_inchideri k on k.organization_id = s.organization_id and k.locatie_id = s.locatie_id and k.zi = g::date where not public.agenda_zi_inchisa(p_space, g::date)) x where x.zi >= azi - 7 or x.st ->> 'stare' not in ('verde', 'rezolvata')) else '[]'::jsonb end); end $f$;

-- Reperul Gesto: numai pentru contabilitate, numai dacă ziua e citită până la capăt din Gesto. Nu schimbă starea zilei și nu oprește nimic.
create function horeca.casa_gesto(p_space text, p_zi date, p_total numeric) returns jsonb language plpgsql stable security definer set search_path to '' as $f$ declare g numeric; begin
  if p_total is null or to_regclass('horeca.v_incasari') is null then return jsonb_build_object('stare', 'de_stabilit'); end if;
  execute 'select incasari from horeca.v_incasari where space_id = $1 and zi = $2 and sursa = ''gesto'' and final' into g using p_space, p_zi;
  return case when g is null then jsonb_build_object('stare', 'de_stabilit') else jsonb_build_object('stare', case when g = p_total then 'egal' else 'difera' end, 'dif', p_total - g) end; end $f$;
create function public.inchideri_ec() returns jsonb language plpgsql stable security definer set search_path to '' as $f$ declare o uuid := horeca.casa_org(); azi date := (now() at time zone 'Europe/Bucharest')::date; begin
  if not horeca.casa_e_ec() then raise exception 'Închiderile le vede contabilitatea.' using errcode = '42501'; end if;
  return jsonb_build_object('azi', azi, 'pornite', (select count(*) from horeca.casa_setari where organization_id = o and activ_de is not null), 'zile', (select coalesce(jsonb_agg(horeca.casa_zi_j(x.k) || jsonb_build_object('space_id', x.sp, 'nume', x.nume, 'zi', x.zi, 'gesto', horeca.casa_gesto(x.sp, x.zi, (x.k).card_vectron + (x.k).numerar_z)) order by x.zi desc, x.nume), '[]')
    from (select l.portal_space_id sp, l.nume, g::date zi, k from horeca.casa_setari s join horeca.locatii l on l.organization_id = s.organization_id and l.id = s.locatie_id cross join lateral generate_series(s.activ_de, azi, interval '1 day') g
      left join horeca.casa_inchideri k on k.organization_id = s.organization_id and k.locatie_id = s.locatie_id and k.zi = g::date where s.organization_id = o and s.activ_de is not null and not public.agenda_zi_inchisa(l.portal_space_id, g::date)) x
    where x.zi > azi - 14 or horeca.casa_stare(x.k) ->> 'stare' not in ('verde', 'rezolvata'))); end $f$;
create function public.inchidere_pv_inchide(p_id bigint, p_stare text, p_nota text) returns jsonb language plpgsql security definer set search_path to '' as $f$ declare v horeca.casa_pv; i horeca.casa_inchideri; s text; begin
  if not horeca.casa_e_ec() then raise exception 'Procesul-verbal îl închide contabilitatea.' using errcode = '42501'; end if;
  select k.* into i from horeca.casa_inchideri k join horeca.casa_pv p on p.inchidere_id = k.id where p.id = p_id and k.organization_id = horeca.casa_org() for update of k; select * into v from horeca.casa_pv where id = p_id for update;
  if i.id is null or v.stare <> 'deschis' then raise exception 'Procesul-verbal nu mai este deschis.'; end if; if p_stare is null or p_stare not in ('rezolvat', 'acceptat') then raise exception 'Alege: rezolvat sau acceptat.'; end if;
  if not exists (select 1 from horeca.casa_pv_motive m where m.pv_id = p_id) then raise exception 'Lipsește motivul. Îl completează responsabilul.'; end if; if length(trim(coalesce(p_nota, ''))) < 3 then raise exception 'Scrie pe scurt cum s-a lămurit.'; end if;
  update horeca.casa_pv set stare = p_stare, nota = left(trim(p_nota), 300), inchis_de = auth.uid(), inchis_la = now() where id = p_id;
  perform horeca.casa_scrie(i, 'pv_' || p_stare, jsonb_build_object('tip', v.tip), p_nota, p_id); select portal_space_id into s from horeca.locatii where organization_id = i.organization_id and id = i.locatie_id;
  perform horeca.casa_anunta_rl(s, i.zi, 'Proces-verbal ' || p_stare, case when i.z_scos_la is null then ': mai trebuie marcat Z-ul.' else '.' end);
  return public.inchideri_ec(); end $f$;

-- Ce a rămas deschis, pentru urmărirea până la capăt (motorul comun de urmărire citește de aici; nu există al doilea mecanism). Un rând = un lucru, cu rolul care are mingea. Fără sume.
-- fel: 'pv' (îl închide EC, sau RL dacă lipsește motivul), 'zi_neinchisa' și 'zi_incompleta' (RL). termen null = de_stabilit.
create function horeca.casa_deschise(p_org uuid) returns table (fel text, id bigint, space_id text, zi date, rol text, deschis_la timestamptz, termen timestamptz, depasit boolean, lipsa jsonb) language sql stable security definer set search_path to '' as $f$
  with s as (select c.*, l.portal_space_id sp, (c.termen_pv_zile + 1) t from horeca.casa_setari c join horeca.locatii l on l.organization_id = c.organization_id and l.id = c.locatie_id where c.organization_id = p_org and c.activ_de is not null), a as (select (now() at time zone 'Europe/Bucharest')::date azi),   -- termenul = sfârșitul zilei a n-a
  z as (select s.sp, (g::date + s.t)::timestamp at time zone 'Europe/Bucharest' t, g::date zi, k, horeca.casa_stare(k) st from s cross join a cross join lateral generate_series(s.activ_de, a.azi - 1, interval '1 day') g left join horeca.casa_inchideri k on k.organization_id = s.organization_id and k.locatie_id = s.locatie_id and k.zi = g::date where not public.agenda_zi_inchisa(s.sp, g::date))
  select 'pv', v.id, l.portal_space_id, i.zi, case when not exists (select 1 from horeca.casa_pv_motive m where m.pv_id = v.id) then 'RL' else 'EC' end, v.creat_la, (i.zi + c.termen_pv_zile + 1)::timestamp at time zone 'Europe/Bucharest', coalesce(a.azi > i.zi + c.termen_pv_zile, false), '[]'::jsonb
    from horeca.casa_pv v join horeca.casa_inchideri i on i.id = v.inchidere_id join horeca.casa_setari c on c.organization_id = i.organization_id and c.locatie_id = i.locatie_id join horeca.locatii l on l.organization_id = i.organization_id and l.id = i.locatie_id cross join a where i.organization_id = p_org and v.stare = 'deschis'
  union all select case when (z.k).trimisa_la is null then 'zi_neinchisa' else 'zi_incompleta' end, (z.k).id, z.sp, z.zi, 'RL', coalesce((z.k).trimisa_la, (z.k).creata_la), z.t, coalesce(now() >= z.t, false), z.st -> 'lipsa'
    from z cross join a where (z.k).trimisa_la is null or z.st -> 'lipsa' <> '[]'::jsonb $f$;

-- ===== 7. Setările conducerii =====
create function public.inchidere_setari() returns jsonb language plpgsql stable security definer set search_path to '' as $f$ declare o uuid := horeca.casa_org(); begin
  if not horeca.casa_e_gm() then raise exception 'Setările le schimbă conducerea.' using errcode = '42501'; end if;
  return jsonb_build_object('locatii', (select jsonb_agg(jsonb_build_object('space_id', l.portal_space_id, 'nume', l.nume, 'fond', s.fond, 'toleranta', s.toleranta, 'prag_inversiune', s.prag_inversiune, 'inchide_vanzator', s.inchide_vanzator, 'termen_pv_zile', s.termen_pv_zile, 'activ_de', s.activ_de) order by l.nume) from horeca.casa_setari s join horeca.locatii l on l.organization_id = s.organization_id and l.id = s.locatie_id where s.organization_id = o),
    'cupiuri', (select jsonb_agg(jsonb_build_object('valoare', trim_scale(valoare), 'activ', activ) order by valoare desc) from horeca.casa_cupiuri where organization_id = o)); end $f$;
create function public.inchidere_setari_pune(p_space text, p jsonb) returns jsonb language plpgsql security definer set search_path to '' as $f$ declare v horeca.casa_setari; n horeca.casa_setari; begin
  if not horeca.casa_e_gm() then raise exception 'Setările le schimbă conducerea.' using errcode = '42501'; end if;
  select s.* into v from horeca.casa_setari s join horeca.locatii l on l.organization_id = s.organization_id and l.id = s.locatie_id where l.portal_space_id = p_space and s.organization_id = horeca.casa_org() for update of s; if v.locatie_id is null then raise exception 'Magazinul nu este în listă.'; end if;
  if (p->>'fond')::numeric < 0 or (p->>'toleranta')::numeric < 0 or (p->>'prag_inversiune')::numeric < 0 then raise exception 'Suma nu poate fi sub zero.'; end if;
  update horeca.casa_setari set fond = coalesce((p->>'fond')::numeric, fond), toleranta = coalesce((p->>'toleranta')::numeric, toleranta), prag_inversiune = coalesce((p->>'prag_inversiune')::numeric, prag_inversiune), inchide_vanzator = coalesce((p->>'inchide_vanzator')::boolean, inchide_vanzator), termen_pv_zile = case when p ? 'termen_pv_zile' then (p->>'termen_pv_zile')::int else termen_pv_zile end,
    activ_de = case (p->>'pornit')::boolean when true then coalesce(activ_de, (now() at time zone 'Europe/Bucharest')::date) when false then null else activ_de end where organization_id = v.organization_id and locatie_id = v.locatie_id returning * into n;
  if n is not distinct from v then return public.inchidere_setari(); end if;
  insert into horeca.casa_jurnal (organization_id, locatie_id, cine, fapta, detaliu) values (v.organization_id, v.locatie_id, auth.uid(), 'setari', jsonb_build_object('inainte', to_jsonb(v) - 'organization_id', 'acum', to_jsonb(n) - 'organization_id'));
  update public.agenda_sarcini set activ = n.activ_de is not null where auto = 'inchidere' and space_id = p_space;
  if v.fond <> n.fond or v.toleranta <> n.toleranta or v.inchide_vanzator <> n.inchide_vanzator or (v.activ_de is null) <> (n.activ_de is null) then
    insert into public.notifications (user_id, kind, title, body, url, space_id) select q.user_id, 'important', 'Închiderea zilei', case when n.activ_de is null then 'Închiderea zilei în portal este oprită.' when v.activ_de is null then 'De azi, închiderea zilei se face în portal.' when v.fond <> n.fond then 'Fondul de casă este acum ' || trim_scale(n.fond) || ' lei.' else 'S-au schimbat regulile la închiderea zilei.' end, '#/inchidere', p_space
      from public.profile_spaces q join public.profiles o on o.user_id = q.user_id and o.active where q.space_id = p_space and 'RL' in (select public.rolurile_omului(q.user_id)); end if;
  return public.inchidere_setari(); end $f$;
create function public.inchidere_cupiura(p_valoare numeric, p_activ boolean) returns jsonb language plpgsql security definer set search_path to '' as $f$ begin
  if not horeca.casa_e_gm() then raise exception 'Setările le schimbă conducerea.' using errcode = '42501'; end if;
  update horeca.casa_cupiuri set activ = p_activ where organization_id = horeca.casa_org() and valoare = p_valoare; if not found then raise exception 'Cupiura nu este în listă.'; end if;
  insert into horeca.casa_jurnal (organization_id, cine, fapta, detaliu) values (horeca.casa_org(), auth.uid(), 'cupiura', jsonb_build_object('valoare', p_valoare, 'activ', p_activ)); return public.inchidere_setari(); end $f$;

-- ===== 8. Pozele: spațiu privat; le văd responsabilul magazinului și EC =====
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values ('casa', 'casa', false, 5242880, array['image/jpeg']);
create function horeca.casa_poza_vede(p_cale text, p_owner text) returns boolean language sql stable security definer set search_path to '' as $f$
  select horeca.casa_e_ec() or horeca.casa_drept(split_part(p_cale, '/', 1)) = 'RL' or (horeca.casa_drept(split_part(p_cale, '/', 1)) = 'V' and p_owner = auth.uid()::text) $f$;
create function horeca.casa_poza_pune(p_cale text) returns boolean language sql stable security definer set search_path to '' as $f$ select horeca.casa_drept(split_part(p_cale, '/', 1)) is not null $f$;
create policy "casa: încarcă cine închide ziua" on storage.objects for insert to authenticated with check (bucket_id = 'casa' and horeca.casa_poza_pune(name));
create policy "casa: vede responsabilul locului și contabilitatea" on storage.objects for select to authenticated using (bucket_id = 'casa' and horeca.casa_poza_vede(name, owner_id));
-- zidul ține și dacă cineva adaugă mai târziu o politică prea largă; nimeni nu modifică și nu șterge
create policy "casa: zid la citire" on storage.objects as restrictive for select to anon, authenticated using (bucket_id is distinct from 'casa' or horeca.casa_poza_vede(name, owner_id));
create policy "casa: zid la scriere" on storage.objects as restrictive for insert to anon, authenticated with check (bucket_id is distinct from 'casa' or horeca.casa_poza_pune(name));
create policy "casa: zid la modificare" on storage.objects as restrictive for update to anon, authenticated using (bucket_id is distinct from 'casa') with check (bucket_id is distinct from 'casa');
create policy "casa: zid la ștergere" on storage.objects as restrictive for delete to anon, authenticated using (bucket_id is distinct from 'casa');

-- ===== 9. În ziua responsabilului: un rând care se bifează singur când ziua e trimisă. Pornește odată cu magazinul. =====
do $$ declare c text; f text; n text; begin
  select conname into strict c from pg_constraint where conrelid = 'public.agenda_sarcini'::regclass and contype = 'c' and pg_get_constraintdef(oid) like 'CHECK ((auto = ANY%';
  execute format('alter table public.agenda_sarcini drop constraint %I, add constraint %I check (auto in (''incasari'', ''nota'', ''inchidere''))', c, c);
  f := pg_get_functiondef('public.agenda_stare(public.agenda_sarcini,text,date)'::regprocedure);
  n := replace(f, $q$  elsif s.auto = 'nota' then$q$, $q$  elsif s.auto = 'inchidere' then
    select count(*), coalesce(bool_or(i.zi = p_azi), false) into facute, bifat from horeca.casa_inchideri i join horeca.locatii l on l.organization_id = i.organization_id and l.id = i.locatie_id where l.portal_space_id = p_space and i.trimisa_la is not null and i.zi between de_la and pana;
  elsif s.auto = 'nota' then$q$);
  if n = f then raise exception 'agenda_stare s-a schimbat între timp. Se verifică înainte de rulare.'; end if; execute n;
  insert into public.agenda_sarcini (rol, titlu, detaliu, ritm, ora, inainte_inchidere, unde, auto, position, space_id, activ) select 'RL', 'Închiderea zilei', '', 'zilnic', '20:00', 0, '#/inchidere', 'inchidere', 55, l.portal_space_id, false from horeca.casa_setari s join horeca.locatii l on l.organization_id = s.organization_id and l.id = s.locatie_id;
end $$;

-- ===== 10. Drepturi =====
do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where (n.nspname = 'horeca' and p.proname like 'casa\_%') or (n.nspname = 'public' and (p.proname like 'inchidere\_%' or p.proname = 'inchideri_ec')) loop
    execute format('revoke all on function %s from public, anon, authenticated', f); if f::text !~ '^horeca\.' or f::text ~ 'casa_poza_(vede|pune)' then execute format('grant execute on function %s to authenticated', f); end if; end loop; end $$;
grant usage on schema horeca to authenticated;
commit;
