-- 0075: ecranul șoferilor, etapa 1: livrările, transferurile, confirmarea magazinului, diferențele și mașina.
-- Vine după 0057-0070. Merge și fără 0071-0074: ce ține de ele (statusul B2B, bonurile din Gesto) se leagă numai dacă există.
-- Nu se face o structură paralelă: oprirea este rândul din public.livrari (0025), bonul este rândul din public.fabrica_predari, același tabel pentru secții, depozit, magazine și șoferi.
-- Lista de cumpărături vine cu ecranul depozitului; până atunci log_ecran întoarce o listă goală.
-- Se aplică înainte de publicarea paginii. Fără ea, pagina rămâne la livrările de până acum.
begin;

-- ============ 1. Oprirea: o sursă, o destinație ============
alter table public.livrari add column organization_id uuid references horeca.organizations(id) default public.cmag_org(),
  add column de_space_id text references public.spaces(id);                                   -- de unde pleacă; space_id rămâne destinația din portal
update public.livrari set organization_id = public.cmag_org() where organization_id is null;
alter table public.livrari alter column organization_id set not null;
alter table public.livrari drop constraint livrari_fel_check, add constraint livrari_fel_check check (fel in ('comanda','magazin','transfer','sarcina'));
create index on public.livrari (organization_id, zi, stare);

-- Comanda de client: omul care primește și ce trebuie să știe șoferul. „nota” rămâne a biroului (poate conține bani) și nu ajunge la șofer.
alter table public.cmd_comenzi add column if not exists contact text not null default '', add column if not exists pentru_sofer text not null default '';

-- Unde lucrează secția: de acolo pleacă marfa ei. Aceeași coloană pentru ecranul fabricii și al depozitului.
alter table public.cmd_sectii add column if not exists space_id text references public.spaces(id);
update public.cmd_sectii c set space_id = s.id from public.spaces s where c.space_id is null and s.id = case when c.cod = 'cofetarie' then 'laborator-fructus' when c.cod in ('brutarie','patiserie','depozit') then 'peciu-nou' end;

-- ============ 2. Bonul: legat de oprire, scris o singură dată, oricine l-ar scrie ============
-- sursa: astăzi omul (secție, depozit, magazin sau șoferul, de pe bonul de hârtie); mai târziu Gesto. Tabelul și ecranul nu se schimbă.
create table if not exists public.fabrica_predari (                                             -- îl pune cine ajunge primul: această migrare sau cea a fabricii
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), zi date not null, space_id text not null references public.spaces(id),
  destinatie text not null check (length(trim(destinatie)) > 1), bon_numar text not null check (bon_numar ~ '^[0-9]{3,20}$'), bon_confirmat boolean,   -- gol = bonul nu a fost încă citit din Gesto
  predat_de uuid references public.profiles(user_id), apasat_de uuid references public.profiles(user_id), predat_la timestamptz not null default now(),
  preluat_de uuid references public.profiles(user_id), preluat_la timestamptz, unique (organization_id, bon_numar));
alter table public.fabrica_predari enable row level security; revoke all on public.fabrica_predari from public, anon, authenticated; grant all on public.fabrica_predari to service_role;
alter table public.fabrica_predari add column if not exists catre_space_id text references public.spaces(id), add column if not exists primit_de uuid references public.profiles(user_id), add column if not exists primit_la timestamptz;
alter table public.fabrica_predari add column livrare_id bigint references public.livrari(id), add column sursa text not null default 'sectie' check (sursa in ('sectie','depozit','magazin','sofer','gesto')),
  alter column predat_de drop not null, alter column apasat_de drop not null, add check (predat_de is not null or sursa in ('sofer','gesto')), add check (apasat_de is not null or sursa = 'gesto');
create index on public.fabrica_predari (livrare_id);

-- ============ 3. Tabele noi: diferențe, mașină, setări, apăsări ============
create table public.log_diferente (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), livrare_id bigint not null references public.livrari(id),
  fel text not null check (fel in ('lipsa','in_plus','rebut')), produs text not null, unitate text not null check (unitate in ('buc','kg')), cantitate numeric not null check (cantitate > 0 and cantitate < 10000),
  motiv text not null default '' check (fel <> 'rebut' or motiv in ('căzut','rupt','stricat')), poza text not null default '', rebut_id bigint references public.rebut_linii(id),
  spus_de uuid not null references public.profiles(user_id), la timestamptz not null, lamurit_de uuid references public.profiles(user_id), lamurit_la timestamptz, lamurit_cum text not null default '',
  unique (livrare_id, fel, produs));                                                            -- șoferul și magazinul spun același lucru: rămâne un singur rând
create table public.log_masini (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), nume text not null check (length(trim(nume)) > 1), itp_pana date, revizie_la date, activa boolean not null default true);
create table public.log_masina_semne (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), masina_id bigint references public.log_masini(id), fel text not null check (fel in ('problema','itp','revizie')),
  nu_pot_pleca boolean not null default false, text text not null default '', poza text not null default '', de uuid not null references public.profiles(user_id), la timestamptz not null, rezolvat_de uuid references public.profiles(user_id), rezolvat_la timestamptz);
-- Gol = de_stabilit: regula respectivă nu pornește până nu are valoare.
create table public.log_setari (organization_id uuid primary key references horeca.organizations(id), confirmare_minute int check (confirmare_minute between 5 and 600), itp_zile_inainte int check (itp_zile_inainte between 1 and 120), bonuri_din_gesto boolean not null default false);
insert into public.log_setari (organization_id) select public.cmag_org() where public.cmag_org() is not null;
-- Fiecare Done pleacă de pe telefon cu o cheie. Fără semnal, telefonul retrimite aceeași cheie și nimic nu se face de două ori.
create table public.log_apasari (cheie uuid primary key, organization_id uuid not null references horeca.organizations(id), user_id uuid not null references public.profiles(user_id), ce text not null, apasat_la timestamptz not null, ajuns_la timestamptz not null default now());

-- ============ 4. Ajutoare ============
create or replace function public.liv_sofer() returns boolean language sql stable security definer set search_path to 'public' as $f$ select public.is_member() and 'LOG' in (select public.my_roles()) $f$;
create function horeca.log_sofer() returns uuid language plpgsql stable security definer set search_path to '' as $f$
begin if not public.liv_sofer() then raise exception 'Butonul acesta este al șoferilor.' using errcode = '42501'; end if; return auth.uid(); end $f$;
-- Cine răspunde la un loc: responsabilul magazinului, omul pontat acolo, depozitul la Peciu Nou, secția la laboratorul ei.
create function horeca.log_la_loc(p_space text) returns boolean language sql stable security definer set search_path to '' as $f$
  select public.is_member() and p_space is not null and (auth.uid() in (select public.cmag_responsabili(p_space)) or public.in_tura(p_space) and not public.liv_sofer()
    or p_space = 'peciu-nou' and 'GD' in (select public.my_roles()) or exists (select 1 from public.cmd_sectii s where s.space_id = p_space and s.cod = any (public.cmd_sectiile_mele()))) $f$;
-- Ora apăsării de pe telefon, nu ora la care a prins semnal; niciodată în viitor și nu mai veche de o zi.
create function horeca.log_ora(p_la timestamptz) returns timestamptz language sql stable set search_path to '' as $f$ select least(now(), greatest(coalesce(p_la, now()), now() - interval '24 hours')) $f$;
create function horeca.log_prima_data(p_cheie uuid, p_ce text, p_la timestamptz) returns boolean language plpgsql security definer set search_path to '' as $f$
begin
  if p_cheie is null then raise exception 'Apăsarea nu are cheie. Reîncarcă pagina și apasă din nou.'; end if;
  insert into public.log_apasari (cheie, organization_id, user_id, ce, apasat_la) values (p_cheie, public.cmag_org(), auth.uid(), p_ce, horeca.log_ora(p_la)) on conflict (cheie) do nothing;
  if found then return true; end if;
  if not exists (select 1 from public.log_apasari where cheie = p_cheie and user_id = auth.uid() and ce = p_ce) then raise exception 'Cheia aceasta a fost folosită la altceva.'; end if;
  return false;
end $f$;
create function horeca.log_catre(l public.livrari) returns text language sql stable security definer set search_path to '' as $f$ select coalesce((select name from public.spaces where id = l.space_id), nullif(l.titlu, ''), l.unde) $f$;
create function horeca.log_anunta(p_cui uuid[], p_titlu text, p_text text, p_space text default null) returns void language sql security definer set search_path to '' as $f$
  insert into public.notifications (user_id, kind, title, body, url, space_id) select distinct u, 'livrare', left(p_titlu, 200), left(p_text, 400), '#/acum', p_space from unnest(p_cui) u join public.profiles p on p.user_id = u and p.active where u is distinct from auth.uid() $f$;
-- Filtrul existent (notificari_conducere) lasă la conducere numai notificările de livrare care încep cu „Problemă”. La conducere, „În livrare” și „Livrat” se văd ca status, fără sunet.
create function horeca.log_oameni(p_rol text) returns uuid[] language sql stable security definer set search_path to '' as $f$ select coalesce(array_agg(user_id), '{}') from public.profiles p where p.active and p_rol in (select public.rolurile_omului(p.user_id)) $f$;
-- Șefii locului de unde a plecat marfa: responsabilul magazinului sau șefii de producție ai secțiilor de acolo.
create function horeca.log_sefii(p_space text) returns uuid[] language sql stable security definer set search_path to '' as $f$
  select coalesce(array_agg(distinct u), '{}') from (select public.cmag_responsabili(p_space) u union select p.user_id from public.profiles p join public.cmd_sectii s on s.space_id = p_space and s.cod = any (public.cmd_sectiile_omului(p.user_id)) where p.active and 'SP' in (select public.rolurile_omului(p.user_id))) x $f$;

-- ============ 5. Bonul își găsește oprirea singur ============
create function public.log_bon_pune() returns trigger language plpgsql security definer set search_path to '' as $f$
declare v bigint; n int; lab boolean := (select type = 'productie' from public.spaces where id = new.space_id);
begin
  if to_jsonb(new)->>'sectie' = 'depozit' then new.sursa := 'depozit'; end if;                          -- coloana „sectie” vine din migrarea depozitului
  if new.catre_space_id is null then
    select min(s.id), count(*) into new.catre_space_id, n from public.spaces s where s.type = 'magazin' and lower(trim(s.name)) = lower(trim(new.destinatie)); if n <> 1 then new.catre_space_id := null; end if;
  end if;
  if new.catre_space_id = new.space_id then raise exception 'Marfa nu poate pleca spre locul din care iese.'; end if;
  if new.livrare_id is not null then update public.livrari set de_space_id = coalesce(de_space_id, new.space_id) where id = new.livrare_id; return new; end if;
  if new.catre_space_id is null then                                                            -- client: numai dacă numele se potrivește cu o singură livrare a zilei
    select min(l.id), count(*) into v, n from public.livrari l where l.fel = 'comanda' and l.organization_id = new.organization_id and l.zi = new.zi and l.stare = 'de_facut' and lower(trim(l.titlu)) = lower(trim(new.destinatie)); if n <> 1 then v := null; end if;
  else                                                                                          -- magazin: oprirea făcută de comandă sau cea deschisă deja din același loc
    select l.id into v from public.livrari l where l.organization_id = new.organization_id and l.zi = new.zi and l.space_id = new.catre_space_id and l.stare = 'de_facut'
      and (l.de_space_id = new.space_id or l.de_space_id is null and l.fel = 'magazin' and lab) order by l.de_space_id nulls last, l.tura, l.id limit 1 for update;
  end if;
  if v is null then
    insert into public.livrari (organization_id, zi, fel, space_id, de_space_id, titlu, created_by) values (new.organization_id, new.zi, 'transfer', new.catre_space_id, new.space_id, trim(new.destinatie), new.apasat_de) returning id into v;
  else update public.livrari set de_space_id = coalesce(de_space_id, new.space_id) where id = v; end if;
  new.livrare_id := v; return new;
end $f$;
create trigger log_bon_pune before insert on public.fabrica_predari for each row execute function public.log_bon_pune();

-- Statusul opririi urmează bonurile: preluat = în livrare, primit = livrat. Merge și cu fabrica_preia, neschimbată.
create function public.log_bon_urmeaza() returns trigger language plpgsql security definer set search_path to '' as $f$
begin
  if new.preluat_la is not null and old.preluat_la is null then update public.livrari set stare = 'pe_drum', sofer = coalesce(sofer, new.preluat_de) where id = new.livrare_id and stare = 'de_facut'; end if;
  if new.primit_la is not null and old.primit_la is null then update public.livrari set stare = 'livrat', facut_la = new.primit_la, facut_de = new.primit_de where id = new.livrare_id and stare in ('de_facut','pe_drum'); end if;
  return null;
end $f$;
create trigger log_bon_urmeaza after update of preluat_la, primit_la on public.fabrica_predari for each row execute function public.log_bon_urmeaza();
create function public.log_bon_anunta() returns trigger language plpgsql security definer set search_path to '' as $f$
begin
  if new.sursa <> 'sofer' then perform horeca.log_anunta(horeca.log_oameni('LOG'), 'De ridicat de la ' || public.nume_loc(new.space_id), 'Pentru ' || new.destinatie || ' · bon ' || new.bon_numar, new.space_id); end if;
  return null;
end $f$;
create trigger log_bon_anunta after insert on public.fabrica_predari for each row execute function public.log_bon_anunta();
-- Regula „niciun produs nu pleacă fără bon de transfer” ține pe orice drum, și pe butoanele vechi ale șoferului. Biroul poate îndrepta.
create function public.log_fara_bon() returns trigger language plpgsql security definer set search_path to '' as $f$
begin
  if new.stare in ('pe_drum','livrat') and new.stare is distinct from old.stare and new.fel <> 'sarcina' and public.liv_sofer() and not public.cmd_birou() and not exists (select 1 from public.fabrica_predari where livrare_id = new.id) then
    raise exception 'Fără bon de transfer nu pleacă nimic. Scrie numărul de pe bon sau cere bonul.'; end if;
  return new;
end $f$;
create trigger log_fara_bon before update of stare on public.livrari for each row execute function public.log_fara_bon();

-- ============ 6. Done-urile șoferului ============
-- Jurnalul („a plecat cu livrarea”, „a predat livrarea”) îl scrie deja declanșatorul act_jurnal de pe livrari; nu se scrie a doua oară.
-- Ridicarea: un singur Done pentru tot ce ia dintr-un loc. p_bonuri = [{"livrare": 12, "numar": "123456"}], numai pentru bonul de hârtie care nu este încă în portal.
create function public.log_ridic(p_de text, p_livrari bigint[], p_cheie uuid, p_la timestamptz default now(), p_bonuri jsonb default '[]') returns jsonb language plpgsql security definer set search_path to '' as $f$
declare eu uuid := horeca.log_sofer(); b record; l public.livrari; x public.fabrica_predari; f text; t timestamptz := horeca.log_ora(p_la);
begin
  if not horeca.log_prima_data(p_cheie, 'ridic', p_la) then return jsonb_build_object('stare', 'deja'); end if;
  if coalesce(cardinality(p_livrari), 0) = 0 then raise exception 'Alege ce iei.'; end if;
  if exists (select 1 from public.livrari q where q.id = any (p_livrari) and q.sofer is not null and q.sofer <> eu) then raise exception 'O oprire este deja a celuilalt șofer. Reîncarcă lista.'; end if;
  for b in select * from jsonb_to_recordset(p_bonuri) q(livrare bigint, numar text) loop
    select * into l from public.livrari where id = b.livrare and id = any (p_livrari) and organization_id = public.cmag_org(); if l.id is null then raise exception 'Bonul % nu are oprire.', b.numar; end if;
    if coalesce(trim(b.numar), '') !~ '^[0-9]{3,20}$' then raise exception 'Scrie numărul de pe bon, numai cifre.'; end if;
    select * into x from public.fabrica_predari where organization_id = l.organization_id and bon_numar = trim(b.numar) for update;
    if x.id is null then
      insert into public.fabrica_predari (organization_id, zi, space_id, destinatie, catre_space_id, bon_numar, apasat_de, sursa, livrare_id) values (l.organization_id, l.zi, p_de, horeca.log_catre(l), l.space_id, trim(b.numar), eu, 'sofer', l.id);
    elsif x.livrare_id is distinct from l.id then
      if x.preluat_la is not null or x.catre_space_id is not null then raise exception 'Bonul % este deja la altă oprire.', b.numar; end if;
      update public.fabrica_predari set livrare_id = l.id where id = x.id;                       -- bonul scris cu alt nume de client își găsește comanda
      update public.livrari q set stare = 'anulata' where q.id = x.livrare_id and q.fel = 'transfer' and not exists (select 1 from public.fabrica_predari p where p.livrare_id = q.id);
    end if;
  end loop;
  select string_agg(horeca.log_catre(q), ', ') into f from public.livrari q where q.id = any (p_livrari) and not exists (select 1 from public.fabrica_predari p where p.livrare_id = q.id and p.space_id = p_de);
  if f is not null then raise exception 'Fără bon de transfer nu pleacă nimic: %. Scrie numărul de pe bon sau cere bonul.', f; end if;
  update public.fabrica_predari p set preluat_de = eu, preluat_la = t where p.livrare_id = any (p_livrari) and p.space_id = p_de and p.preluat_la is null and p.organization_id = public.cmag_org();
  update public.livrari set sofer = coalesce(sofer, eu), stare = case when stare = 'de_facut' then 'pe_drum' else stare end where id = any (p_livrari);   -- și oprirea reluată după o problemă, cu bonul deja preluat
  perform horeca.log_anunta(array(select r from public.livrari q cross join lateral public.cmag_responsabili(q.space_id) r where q.id = any (p_livrari)), 'Marfa este pe drum', 'A plecat de la ' || public.nume_loc(p_de) || ' la ' || to_char(t at time zone 'Europe/Bucharest', 'HH24:MI'));
  if exists (select 1 from public.livrari q where q.id = any (p_livrari) and q.fel = 'comanda') then perform horeca.log_anunta(horeca.log_oameni('CB2B') || horeca.log_oameni('AE'), 'În livrare', (select string_agg(q.titlu, ', ') from public.livrari q where q.id = any (p_livrari) and q.fel = 'comanda')); end if;
  return jsonb_build_object('stare', 'gata', 'la', t);
end $f$;

-- Predarea. La magazin, Done-ul șoferului încheie numai partea lui; primirea o confirmă magazinul. La client: cine a primit și poza (sau motivul).
create function public.log_predau(p_livrare bigint, p_cheie uuid, p_la timestamptz default now(), p jsonb default '{}') returns jsonb language plpgsql security definer set search_path to '' as $f$
declare eu uuid := horeca.log_sofer(); l public.livrari; t timestamptz := horeca.log_ora(p_la); cine text := trim(coalesce(p->>'primit_de', '')); foto text := trim(coalesce(p->>'poza', '')); fara text := trim(coalesce(p->>'fara_poza', ''));
begin
  select * into l from public.livrari where id = p_livrare and organization_id = public.cmag_org() for update; if l.id is null then raise exception 'Oprirea nu mai este în listă.'; end if;
  if l.sofer is distinct from eu and not (l.fel = 'sarcina' and l.sofer is null) then raise exception 'Oprirea este a celuilalt șofer.' using errcode = '42501'; end if;
  if not horeca.log_prima_data(p_cheie, 'predau:' || p_livrare, p_la) or l.stare = 'livrat' then return jsonb_build_object('stare', 'deja'); end if;
  if l.fel <> 'sarcina' and (l.stare <> 'pe_drum' or not exists (select 1 from public.fabrica_predari where livrare_id = l.id and preluat_la is not null)) then raise exception 'Marfa nu este încă ridicată. Apasă întâi Done la ridicare.'; end if;
  if l.fel = 'comanda' and length(cine) < 2 then raise exception 'Scrie cine a primit marfa.'; end if;
  if l.fel = 'comanda' and foto = '' and length(fara) < 3 then raise exception 'Fă o poză sau scrie de ce nu se poate.'; end if;
  update public.livrari set stare = 'livrat', sofer = eu, facut_la = t, facut_de = eu, primit_de = cine, poza = foto, fara_poza = case when foto = '' then fara else '' end, problema = '' where id = l.id;
  if l.space_id is not null then perform horeca.log_anunta(array(select public.cmag_responsabili(l.space_id)), 'Marfa a ajuns. Confirmă ce ai primit', 'De la ' || coalesce(public.nume_loc(l.de_space_id), 'șofer') || ' · bon ' || coalesce((select string_agg(bon_numar, ', ') from public.fabrica_predari where livrare_id = l.id), '-'), l.space_id);
  elsif l.fel = 'comanda' then perform horeca.log_anunta(horeca.log_oameni('CB2B') || horeca.log_oameni('AE'), 'Livrat · ' || l.titlu, 'A primit ' || cine);
  else perform horeca.log_anunta(array[l.created_by], 'Gata · ' || l.titlu, 'Făcut de ' || public.nume_om(eu)); end if;
  return jsonb_build_object('stare', 'gata', 'la', t);
end $f$;

-- ============ 7. Done-ul magazinului ============
-- Cine primește nu poate fi cine a adus. Dacă telefonul șoferului nu a avut semnal, confirmarea magazinului trece și oprirea pe Livrat.
create function public.log_primesc(p_livrare bigint, p_cheie uuid, p_la timestamptz default now()) returns jsonb language plpgsql security definer set search_path to '' as $f$
declare eu uuid := auth.uid(); l public.livrari; t timestamptz := horeca.log_ora(p_la); n int;
begin
  select * into l from public.livrari where id = p_livrare and organization_id = public.cmag_org() for update; if l.id is null or l.stare = 'anulata' then raise exception 'Livrarea nu mai este în listă.'; end if;
  if not horeca.log_la_loc(l.space_id) or l.sofer = eu then raise exception 'Primirea o confirmă omul din magazin.' using errcode = '42501'; end if;
  if not horeca.log_prima_data(p_cheie, 'primesc:' || p_livrare, p_la) then return jsonb_build_object('stare', 'deja'); end if;
  if not exists (select 1 from public.fabrica_predari where livrare_id = l.id) then raise exception 'Livrarea nu are bon. Cere-l șoferului.'; end if;
  update public.fabrica_predari set primit_de = eu, primit_la = t where livrare_id = l.id and primit_la is null; get diagnostics n = row_count;
  if n = 0 then return jsonb_build_object('stare', 'deja'); end if;
  perform horeca.log_anunta(array[l.sofer], 'Primit la ' || public.nume_loc(l.space_id), 'A confirmat ' || public.nume_om(eu), l.space_id);
  perform public.act(eu, l.space_id, 'livrare', 'a primit marfa de la ' || coalesce(public.nume_loc(l.de_space_id), 'șofer'), '#/livrari');
  return jsonb_build_object('stare', 'gata', 'la', t);
end $f$;
-- „Ce ai primit” din vitrină este aceeași confirmare: responsabilul nu apasă de două ori.
create function public.log_din_vitrina() returns trigger language plpgsql security definer set search_path to '' as $f$
begin
  if new.primit_la is not null and old.primit_la is null then
    update public.fabrica_predari p set primit_de = new.primit_de, primit_la = new.primit_la from public.livrari l where l.id = p.livrare_id and l.fel = 'magazin' and l.zi = new.zi and l.space_id = new.space_id and l.stare = 'livrat' and p.primit_la is null; end if;
  return null;
end $f$;
create trigger log_din_vitrina after update of primit_la on public.cmag_comenzi for each row execute function public.log_din_vitrina();
-- Transfer între magazine: bonul vine întâi, apoi oprirea apare la șoferi.
create function public.log_transfer(p_de text, p_catre text, p_bon text, p_cheie uuid, p_la timestamptz default now()) returns bigint language plpgsql security definer set search_path to '' as $f$
declare v bigint; b text := trim(coalesce(p_bon, ''));
begin
  if not horeca.log_la_loc(p_de) then raise exception 'Transferul îl pornește omul din locul de unde pleacă marfa.' using errcode = '42501'; end if;
  if b !~ '^[0-9]{3,20}$' then raise exception 'Niciun produs nu pleacă fără bon de transfer. Scrie numărul bonului.'; end if;
  if not horeca.log_prima_data(p_cheie, 'transfer:' || b, p_la) then return (select livrare_id from public.fabrica_predari where organization_id = public.cmag_org() and bon_numar = b); end if;
  if not exists (select 1 from public.spaces where id = p_catre and type in ('magazin','productie')) then raise exception 'Alege unde merge marfa.'; end if;
  insert into public.fabrica_predari (organization_id, zi, space_id, destinatie, catre_space_id, bon_numar, predat_de, apasat_de, sursa) values (public.cmag_org(), public.cmag_azi(), p_de, public.nume_loc(p_catre), p_catre, b, auth.uid(), auth.uid(), 'magazin')
    on conflict (organization_id, bon_numar) do nothing returning livrare_id into v;
  if v is null then raise exception 'Bonul % a fost deja trimis.', b; end if;
  perform public.act(auth.uid(), p_de, 'livrare', 'trimite marfă la ' || public.nume_loc(p_catre) || ' · bon ' || b, '#/livrari'); return v;
end $f$;

-- ============ 8. Diferență sau rebut, pe loc ============
-- p = {"fel": "lipsa|in_plus|rebut", "produs", "unitate", "cantitate", "motiv", "poza"}. Rebutul intră în tabela de rebut existentă, la locul în care se află marfa.
create function public.log_diferenta(p_livrare bigint, p_cheie uuid, p jsonb, p_la timestamptz default now()) returns jsonb language plpgsql security definer set search_path to '' as $f$
declare eu uuid := auth.uid(); l public.livrari; d public.log_diferente; t timestamptz := horeca.log_ora(p_la); cat numeric := (p->>'cantitate')::numeric; loc text; r bigint; txt text;
begin
  select * into l from public.livrari where id = p_livrare and organization_id = public.cmag_org() for update; if l.id is null then raise exception 'Livrarea nu mai este în listă.'; end if;
  if not (public.liv_sofer() and l.sofer = eu or horeca.log_la_loc(l.space_id)) then raise exception 'Diferența o spune șoferul opririi sau omul care primește.' using errcode = '42501'; end if;
  if not horeca.log_prima_data(p_cheie, 'diferenta:' || p_livrare, p_la) then return jsonb_build_object('stare', 'deja'); end if;
  if cat is null or cat <= 0 then raise exception 'Scrie cât.'; end if;
  if p->>'fel' = 'rebut' and coalesce(p->>'motiv', '') not in ('căzut','rupt','stricat') then raise exception 'Alege motivul rebutului.'; end if;
  if not exists (select 1 from public.cmd_produse where nume = p->>'produs') and not exists (select 1 from jsonb_array_elements(public.liv_continut(l)) x where x->>'produs' = p->>'produs') then raise exception 'Alege produsul din listă.'; end if;
  select * into d from public.log_diferente where livrare_id = l.id and fel = p->>'fel' and produs = p->>'produs';
  if d.id is not null then return jsonb_build_object('stare', 'scrisa_deja', 'de', public.nume_om(d.spus_de), 'cantitate', d.cantitate, 'unitate', d.unitate); end if;
  loc := case when l.stare = 'livrat' and l.space_id is not null then l.space_id else coalesce(l.de_space_id, l.space_id) end;
  if p->>'fel' = 'rebut' then insert into public.rebut_linii (space_id, zi, nume, unitate, cantitate, motiv, text, user_id) values (loc, (t at time zone 'Europe/Bucharest')::date, p->>'produs', p->>'unitate', cat, p->>'motiv', 'la transport · ' || horeca.log_catre(l), eu) returning id into r; end if;
  insert into public.log_diferente (organization_id, livrare_id, fel, produs, unitate, cantitate, motiv, poza, rebut_id, spus_de, la) values (l.organization_id, l.id, p->>'fel', p->>'produs', p->>'unitate', cat, case when p->>'fel' = 'rebut' then coalesce(p->>'motiv', '') else '' end, coalesce(p->>'poza', ''), r, eu, t) returning * into d;
  txt := case d.fel when 'lipsa' then 'Lipsă' when 'in_plus' then 'În plus' else 'Rebut' end || ': ' || public.cmag_nr(d.cantitate) || ' ' || d.unitate || ' ' || d.produs || case when d.motiv <> '' then ' (' || d.motiv || ')' else '' end;
  -- pe loc: cine primește și cine a trimis (la client, biroul B2B). GM îl vede în ecran imediat și în rezumatul de la 18:00, nu ca alertă roșie.
  perform horeca.log_anunta(coalesce(array(select public.cmag_responsabili(l.space_id)), '{}') || horeca.log_sefii(l.de_space_id) || l.sofer || case when l.fel = 'comanda' then horeca.log_oameni('CB2B') || horeca.log_oameni('AE') else '{}' end, 'Problemă la marfă · ' || horeca.log_catre(l), txt, l.space_id);
  perform horeca.semnal(l.organization_id, 'warning', horeca.log_catre(l), 'marfa_diferenta', 'marfa_diferenta:' || d.id, txt);
  perform public.act(eu, l.space_id, 'livrare', 'diferență la ' || horeca.log_catre(l) || ' · ' || txt, '#/livrari');
  return jsonb_build_object('stare', 'gata', 'id', d.id);
end $f$;
create function horeca.log_poate_lamuri(l public.livrari) returns boolean language sql stable security definer set search_path to '' as $f$
  select coalesce(auth.uid() = any (horeca.log_sefii(l.de_space_id)) or l.fel = 'comanda' and public.cmd_birou() or l.de_space_id = 'peciu-nou' and 'GD' in (select public.my_roles()), false) $f$;
-- O închide cine a trimis marfa, după ce a îndreptat bonul în Gesto; la client, biroul.
create function public.log_lamurit(p_id bigint, p_cum text) returns void language plpgsql security definer set search_path to '' as $f$
declare d public.log_diferente; l public.livrari;
begin
  select * into d from public.log_diferente where id = p_id and organization_id = public.cmag_org() for update; if d.id is null then raise exception 'Diferența nu mai este în listă.'; end if; select * into l from public.livrari where id = d.livrare_id;
  if not horeca.log_poate_lamuri(l) then raise exception 'O lămurește cine a trimis marfa.' using errcode = '42501'; end if;
  if length(trim(coalesce(p_cum, ''))) < 3 then raise exception 'Scrie cum s-a rezolvat.'; end if; if d.lamurit_la is not null then return; end if;
  update public.log_diferente set lamurit_de = auth.uid(), lamurit_la = now(), lamurit_cum = left(trim(p_cum), 300) where id = d.id;
  perform horeca.log_anunta(array[d.spus_de], 'Lămurit · ' || d.produs, left(trim(p_cum), 300), l.space_id); perform public.act(auth.uid(), l.space_id, 'livrare', 'a lămurit diferența la ' || d.produs, '#/livrari');
end $f$;

-- ============ 9. Mașina: un semn, nu un formular ============
create function public.log_masina(p_fel text, p_cheie uuid, p jsonb default '{}', p_la timestamptz default now()) returns void language plpgsql security definer set search_path to '' as $f$
declare eu uuid := horeca.log_sofer(); stop boolean := coalesce((p->>'nu_pot_pleca')::boolean, false); n text := case p_fel when 'problema' then 'Problemă la mașină' when 'itp' then 'ITP de făcut' when 'revizie' then 'Revizie de făcut' end; i bigint; m bigint := (p->>'masina')::bigint;
begin
  if n is null then raise exception 'Alege ce are mașina.'; end if; if not horeca.log_prima_data(p_cheie, 'masina', p_la) then return; end if;
  if m is not null and not exists (select 1 from public.log_masini where id = m and organization_id = public.cmag_org()) then raise exception 'Alege mașina din listă.'; end if;
  insert into public.log_masina_semne (organization_id, masina_id, fel, nu_pot_pleca, text, poza, de, la) values (public.cmag_org(), m, p_fel, stop, left(trim(coalesce(p->>'text', '')), 300), coalesce(p->>'poza', ''), eu, horeca.log_ora(p_la)) returning id into i;
  if stop then perform horeca.log_anunta(horeca.log_oameni('GM') || horeca.log_oameni('GD') || horeca.log_oameni('LOG') || horeca.log_oameni('AE'), 'Problemă la mașină: nu poate pleca', public.nume_om(eu) || coalesce(': ' || nullif(p->>'text', ''), '')); end if;
  perform horeca.semnal(public.cmag_org(), 'warning', 'Logistică', 'masina', 'masina:' || i, n || ' · ' || public.nume_om(eu) || coalesce(' · ' || nullif(p->>'text', ''), ''));
  perform public.act(eu, null, 'livrare', lower(n), '#/livrari');
end $f$;
create function public.log_masina_gata(p_id bigint) returns void language plpgsql security definer set search_path to '' as $f$
declare s public.log_masina_semne;
begin
  if not public.cmd_birou() then raise exception 'O închide biroul.' using errcode = '42501'; end if;
  update public.log_masina_semne set rezolvat_de = auth.uid(), rezolvat_la = now() where id = p_id and rezolvat_la is null and organization_id = public.cmag_org() returning * into s; if s.id is null then return; end if;
  perform horeca.log_anunta(array[s.de], 'Mașina: rezolvat', public.nume_om(auth.uid())); perform public.act(auth.uid(), null, 'livrare', 'a rezolvat semnul de la mașină', '#/livrari');
end $f$;

-- ============ 10. Ecranul șoferului: o singură citire. Fără bani, fără nota biroului ============
-- Contactul și adresa clientului apar numai la oprirea luată de acest șofer, din ajun până la predare.
create function horeca.log_livrare(l public.livrari, p_eu uuid, p_azi date) returns jsonb language sql stable security definer set search_path to '' as $f$
  select jsonb_build_object('id', l.id, 'fel', l.fel, 'zi', l.zi, 'catre', horeca.log_catre(l), 'de_id', l.de_space_id, 'de', public.nume_loc(l.de_space_id), 'stare', l.stare, 'al_meu', l.sofer = p_eu, 'ora', l.ora, 'facut_la', l.facut_la, 'tura', l.tura, 'problema', l.problema,
    'gata_la', left(to_jsonb(c)->>'ora_predare', 5), 'detalii', case when l.fel = 'comanda' then c.pentru_sofer else l.detalii end,
    'bonuri', coalesce((select jsonb_agg(b.bon_numar order by b.id) from public.fabrica_predari b where b.livrare_id = l.id), '[]'), 'primit', (select bool_and(b.primit_la is not null) from public.fabrica_predari b where b.livrare_id = l.id),
    'produse', case when l.sofer = p_eu or l.fel <> 'comanda' then coalesce((select jsonb_agg(jsonb_build_object('produs', x->>'produs', 'cantitate', x->'cantitate', 'unitate', x->>'unitate')) from jsonb_array_elements(public.liv_continut(l)) x
        where l.fel = 'comanda' or l.de_space_id is null or not exists (select 1 from public.cmd_produse q join public.cmd_sectii s on s.cod = q.sectie where q.nume = x->>'produs' and s.space_id is distinct from l.de_space_id)), '[]') else '[]' end)
    || case when l.fel = 'comanda' and l.sofer = p_eu and l.zi <= p_azi + 1 and l.stare in ('de_facut','pe_drum') then jsonb_build_object('adresa', l.unde, 'contact', c.contact, 'telefon', c.telefon) else '{}' end
  from (select 1) z left join public.cmd_comenzi c on c.id = l.comanda_id $f$;

create function public.log_ecran(p_zi date default null) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare eu uuid := horeca.log_sofer(); azi date := public.cmag_azi(); z date := coalesce(p_zi, public.cmag_azi()); r jsonb; c jsonb := '[]';
begin
  if z not between azi - 1 and azi + 7 then raise exception 'Se văd ziua de ieri și săptămâna care vine.'; end if;
  if to_regprocedure('public.cumparaturi_mele(date)') is not null then execute 'select public.cumparaturi_mele($1)' into c using case when z <> azi then z end; end if;   -- lista unică a depozitului (ecranul depozitului); pentru azi vin și cele rămase de ieri
  with l as (select v, coalesce(substring(v.ora from '^\s*([0-2]?[0-9][:.][0-5][0-9])'), '99:99') h, coalesce(s.position, 999) p from public.livrari v left join public.spaces s on s.id = v.space_id
      where v.organization_id = public.cmag_org() and (v.zi = z or z = azi and v.zi = azi - 1 and v.stare = 'pe_drum') and v.stare <> 'anulata' and (v.sofer = eu or v.sofer is null)
        and (v.fel <> 'magazin' or v.de_space_id is not null or jsonb_array_length(public.liv_continut(v)) > 0))
  select jsonb_build_object('zi', z, 'citit_la', now(),
    'pe_drum', coalesce((select jsonb_agg(horeca.log_livrare(l.v, eu, azi) order by lpad(replace(h, '.', ':'), 5, '0'), p, (l.v).id) from l where (l.v).stare = 'pe_drum' or (l.v).stare = 'de_facut' and (l.v).fel = 'sarcina'), '[]'),
    'de_ridicat', coalesce((select jsonb_agg(g.j order by g.h, g.loc nulls last) from (select coalesce((l.v).de_space_id, c2.pregatit_la) loc, min(lpad(replace(h, '.', ':'), 5, '0')) h, jsonb_build_object('de_id', coalesce((l.v).de_space_id, c2.pregatit_la), 'de', public.nume_loc(coalesce((l.v).de_space_id, c2.pregatit_la)),
        'livrari', jsonb_agg(horeca.log_livrare(l.v, eu, azi) order by h, p, (l.v).id)) j from l left join public.cmd_comenzi c2 on c2.id = (l.v).comanda_id where (l.v).stare = 'de_facut' and (l.v).fel <> 'sarcina' group by 1) g), '[]'),
    'gata', coalesce((select jsonb_agg(horeca.log_livrare(l.v, eu, azi) order by (l.v).facut_la desc) from l where (l.v).stare in ('livrat','problema') and (l.v).sofer = eu), '[]')) into r;
  return r || jsonb_build_object('cumparaturi', coalesce(c, '[]'), 'masini', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'nume', m.nume, 'itp_pana', m.itp_pana, 'revizie_la', m.revizie_la) order by m.nume) from public.log_masini m where m.activa and m.organization_id = public.cmag_org()), '[]'),
    'masina_semne', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'fel', s.fel, 'nu_pot_pleca', s.nu_pot_pleca, 'text', s.text, 'la', s.la)) from public.log_masina_semne s where s.rezolvat_la is null and s.organization_id = public.cmag_org()), '[]'));
end $f$;

-- Ce are de confirmat magazinul (se afișează în ecranul RL) și diferențele nelămurite (RL, SP, GD, birou, fiecare pe ale lui).
create function public.log_de_primit(p_space text) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
begin
  if not horeca.log_la_loc(p_space) then raise exception 'Lista este a locului tău.' using errcode = '42501'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'fel', l.fel, 'de', public.nume_loc(l.de_space_id), 'sofer', public.nume_om(l.sofer), 'stare', l.stare, 'ajuns_la', l.facut_la, 'bonuri', (select jsonb_agg(b.bon_numar order by b.id) from public.fabrica_predari b where b.livrare_id = l.id), 'produse', horeca.log_livrare(l, null, public.cmag_azi())->'produse') order by l.stare <> 'livrat', l.facut_la), '[]')
    from public.livrari l where l.organization_id = public.cmag_org() and l.space_id = p_space and l.zi >= public.cmag_azi() - 7 and l.stare in ('pe_drum','livrat') and exists (select 1 from public.fabrica_predari b where b.livrare_id = l.id and b.primit_la is null));
end $f$;
create function public.log_diferente_deschise() returns jsonb language plpgsql stable security definer set search_path to '' as $f$
begin
  if not public.is_member() then raise exception 'Nu ai acces.' using errcode = '42501'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', d.id, 'catre', horeca.log_catre(l), 'de', public.nume_loc(l.de_space_id), 'fel', d.fel, 'produs', d.produs, 'cantitate', d.cantitate, 'unitate', d.unitate, 'motiv', d.motiv, 'spus_de', public.nume_om(d.spus_de), 'la', d.la, 'pot_lamuri', horeca.log_poate_lamuri(l)) order by d.la desc), '[]')
    from public.log_diferente d join public.livrari l on l.id = d.livrare_id where d.organization_id = public.cmag_org() and d.lamurit_la is null
      and (public.my_role() = 'GM' or l.fel = 'comanda' and public.cmd_birou() or public.liv_sofer() and l.sofer = auth.uid() or horeca.log_la_loc(l.space_id) or auth.uid() = any (horeca.log_sefii(l.de_space_id)) or l.de_space_id = 'peciu-nou' and 'GD' in (select public.my_roles())));
end $f$;

-- Semnele de la mașină, pentru cine le închide. Alt rol primește o listă goală.
create function public.log_masina_deschise() returns jsonb language sql stable security definer set search_path to '' as $f$
  select case when public.cmd_birou() then coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'fel', s.fel, 'nu_pot_pleca', s.nu_pot_pleca, 'text', s.text, 'de', public.nume_om(s.de), 'la', s.la) order by s.nu_pot_pleca desc, s.la desc), '[]') else '[]' end
  from public.log_masina_semne s where s.rezolvat_la is null and s.organization_id = public.cmag_org() $f$;

-- ============ 11. Statusul B2B: o singură listă, cu „în livrare” ============
-- Se adaugă un singur rând în funcția biroului B2B, oricare ar fi varianta ei; dacă funcția încă nu există, nu e nimic de schimbat.
do $$ declare f regprocedure := to_regprocedure('horeca.cb2b_stare(bigint, timestamptz)'); d text; v text := 'when v.stare = ''problema'' then ''problema'''; begin
  if f is null then return; end if; d := pg_get_functiondef(f); if position('in_livrare' in d) > 0 then return; end if;
  if position(v in d) = 0 then raise exception 'horeca.cb2b_stare s-a schimbat: adaugă de mână „in_livrare”.'; end if;
  execute replace(d, v, v || ' when v.stare = ''pe_drum'' then ''in_livrare'''); end $$;
-- Cine primește și ce trebuie să știe șoferul: le scrie biroul, pe comanda clientului.
create function public.log_livrare_date(p_livrare bigint) returns table (contact text, pentru_sofer text, telefon text, bonuri text[], primit_la timestamptz) language sql stable security definer set search_path to '' as $f$
  select c.contact, c.pentru_sofer, c.telefon, (select array_agg(b.bon_numar order by b.id) from public.fabrica_predari b where b.livrare_id = l.id), (select max(b.primit_la) from public.fabrica_predari b where b.livrare_id = l.id)
  from public.livrari l left join public.cmd_comenzi c on c.id = l.comanda_id where l.id = p_livrare and l.organization_id = public.cmag_org() and public.cmd_birou() $f$;
create function public.log_pentru_sofer(p_livrare bigint, p_contact text, p_text text) returns void language plpgsql security definer set search_path to '' as $f$
declare l public.livrari;
begin
  if not public.cmd_birou() then raise exception 'Le scrie biroul.' using errcode = '42501'; end if;
  select * into l from public.livrari where id = p_livrare and organization_id = public.cmag_org(); if l.comanda_id is null then raise exception 'Livrarea nu este a unui client.'; end if;
  update public.cmd_comenzi set contact = left(trim(coalesce(p_contact, '')), 120), pentru_sofer = left(trim(coalesce(p_text, '')), 300) where id = l.comanda_id;
  if l.sofer is not null and l.stare in ('de_facut','pe_drum') then perform horeca.log_anunta(array[l.sofer], 'S-a completat livrarea · ' || l.titlu, concat_ws(' · ', nullif(trim(p_contact), ''), nullif(trim(p_text), ''))); end if;
  perform public.act(auth.uid(), null, 'livrare', 'a completat livrarea pentru ' || l.titlu, '#/livrari');
end $f$;

-- ============ 12. Ținta: bonurile vin din Gesto (numai citire) ============
-- Pornește doar cu log_setari.bonuri_din_gesto = true. Bonul scris de om se confirmă; cel nescris se pune. Restul fluxului nu se schimbă.
create function horeca.log_din_gesto(p_acum timestamptz default now()) returns jsonb language plpgsql security definer set search_path to '' as $f$
declare o uuid := public.cmag_org(); a int; b int;
begin
  if not coalesce((select bonuri_din_gesto from public.log_setari where organization_id = o), false) then return '{"pornit": false}'; end if;
  update public.fabrica_predari p set bon_confirmat = true from horeca.gesto_documente g where g.organization_id = o and p.organization_id = o and g.tip = 'aviz' and g.numar = p.bon_numar and p.bon_confirmat is distinct from true; get diagnostics a = row_count;
  insert into public.fabrica_predari (organization_id, zi, space_id, destinatie, catre_space_id, bon_numar, bon_confirmat, sursa, predat_la)
    select o, public.cmag_azi(), s.portal_space_id, d.nume, d.portal_space_id, g.numar, true, 'gesto', g.facut_la from horeca.gesto_documente g join horeca.locatii s on s.organization_id = o and s.id = g.locatie_id and s.portal_space_id is not null
      join horeca.alias_locatii x on x.organization_id = o and x.sursa = 'gesto' and x.nume_sursa = g.partener join horeca.locatii d on d.organization_id = o and d.id = x.locatie_id and d.portal_space_id is not null and d.portal_space_id <> s.portal_space_id
    where g.organization_id = o and g.tip = 'aviz' and g.fel = 'transfer' and g.numar ~ '^[0-9]{3,20}$' and g.facut_la > p_acum - interval '18 hours' on conflict (organization_id, bon_numar) do nothing; get diagnostics b = row_count;
  return jsonb_build_object('pornit', true, 'confirmate', a, 'puse', b);
end $f$;

-- ============ 13. Semnale: puține. Reamintirea merge la om, avertismentul în rezumatul de la 18:00. Nimic critic ============
create function horeca.log_semnale(p_acum timestamptz default now()) returns int language plpgsql security definer set search_path to '' as $f$
declare o uuid := public.cmag_org(); azi date := (p_acum at time zone 'Europe/Bucharest')::date; ora time := (p_acum at time zone 'Europe/Bucharest')::time; st public.log_setari; r record; n int := 0; lip text;
begin
  select * into st from public.log_setari where organization_id = o;
  for r in select l.*, public.nume_loc(l.space_id) loc from public.livrari l where l.organization_id = o and l.stare = 'livrat' and l.space_id is not null and l.facut_la between p_acum - interval '3 days' and p_acum and exists (select 1 from public.fabrica_predari b where b.livrare_id = l.id and b.primit_la is null) loop
    if st.confirmare_minute is not null and p_acum >= r.facut_la + make_interval(mins => st.confirmare_minute) and public.o_data('log-confirma:' || r.id) then perform horeca.log_anunta(array(select public.cmag_responsabili(r.space_id)), 'Confirmă ce ai primit', 'Marfa a ajuns la ' || to_char(r.facut_la at time zone 'Europe/Bucharest', 'HH24:MI'), r.space_id); n := n + 1; end if;
    if ora >= '17:30' or (r.facut_la at time zone 'Europe/Bucharest')::date < azi then perform horeca.semnal(o, 'warning', r.loc, 'primire_neconfirmata', 'primire_neconfirmata:' || r.id, 'Marfa predată la ' || to_char(r.facut_la at time zone 'Europe/Bucharest', 'DD.MM HH24:MI') || ' nu este confirmată', p_acum); n := n + 1; end if;
  end loop;
  -- Clientul: ora a trecut și marfa nu este predată → biroul, o dată. Datele lipsă pentru mâine → biroul, o dată, după ora-limită a comenzilor.
  for r in select l.*, c.contact, c.telefon from public.livrari l join public.cmd_comenzi c on c.id = l.comanda_id where l.organization_id = o and l.stare in ('de_facut','pe_drum') and l.zi in (azi, azi + 1) loop
    if r.zi = azi and substring(r.ora from '^\s*([0-2]?[0-9][:.][0-5][0-9])') is not null and ora > replace(trim(substring(r.ora from '^\s*([0-2]?[0-9][:.][0-5][0-9])')), '.', ':')::time and public.o_data('log-tarziu:' || r.id) then perform horeca.log_anunta(horeca.log_oameni('CB2B') || horeca.log_oameni('AE'), 'Problemă la livrare: ora a trecut · ' || r.titlu, 'Trebuia predat la ' || trim(r.ora) || case r.stare when 'pe_drum' then '. Este pe drum.' else '. Nu a plecat încă.' end); n := n + 1; end if;
    lip := concat_ws(', ', case when trim(r.unde) = '' then 'adresa' end, case when trim(r.ora) = '' then 'ora' end, case when trim(r.contact) = '' then 'cine primește' end, case when trim(r.telefon) = '' then 'telefonul' end);
    if r.zi = azi + 1 and lip <> '' and ora >= (select ora_limita from public.cmd_setari where id = 1) and public.o_data('log-lipsa:' || r.id || ':' || r.zi) then perform horeca.log_anunta(horeca.log_oameni('CB2B') || horeca.log_oameni('AE'), 'Problemă: livrarea de mâine nu e completă · ' || r.titlu, 'Lipsește: ' || lip); n := n + 1; end if;
  end loop;
  if ora >= '17:30' and exists (select 1 from public.livrari where organization_id = o and zi = azi + 1 and stare = 'de_facut') and not exists (select 1 from public.shifts t join public.profiles p on p.user_id = t.user_id where t.day = azi + 1 and not t.fara_pontaj and 'LOG' in (select public.rolurile_omului(p.user_id))) then
    perform horeca.semnal(o, 'warning', 'Logistică', 'fara_sofer', 'fara_sofer:' || (azi + 1), 'Mâine sunt livrări și niciun șofer nu are tură', p_acum); n := n + 1; end if;
  for r in select m.nume, k.fel, k.zi from public.log_masini m cross join lateral (values ('ITP', m.itp_pana), ('Revizie', m.revizie_la)) k(fel, zi) where m.organization_id = o and m.activa and k.zi - azi <= st.itp_zile_inainte loop
    perform horeca.semnal(o, 'warning', 'Logistică', 'masina_termen', 'masina_termen:' || r.nume || ':' || r.fel || ':' || r.zi, r.nume || ': ' || r.fel || ' până la ' || to_char(r.zi, 'DD.MM.YYYY'), p_acum); n := n + 1; end loop;
  return n;
end $f$;

-- ============ 14. Drepturi ============
-- a) Ce vede azi șoferul în plus și se închide: fișele clienților, livrările altora și nota biroului, pozele tuturor.
alter policy "clienții: echipa" on public.cmd_clienti using (public.is_member() and not public.liv_sofer());
create or replace function public.liv_vede(l public.livrari) returns boolean language sql stable security definer set search_path to 'public' as $f$
  select public.is_member() and (public.cmd_birou() or public.liv_sofer() and (l.sofer = auth.uid() or l.sofer is null) and l.zi between public.cmag_azi() - 1 and public.cmag_azi() + 7 or cardinality(public.cmd_sectiile_mele()) > 0
    or l.created_by = auth.uid() or not public.liv_sofer() and (l.space_id is not null and public.can_see_space(l.space_id)) or exists (select 1 from public.cmd_comenzi c where c.id = l.comanda_id and c.created_by = auth.uid())) $f$;
do $$ declare d text := pg_get_functiondef('public.liv_zi(date)'::regprocedure); v text := '(select c.nota from public.cmd_comenzi c where c.id = l.comanda_id)'; begin
  if position(v in d) = 0 then raise exception 'liv_zi s-a schimbat: verifică de mână câmpul nota.'; end if;
  execute replace(d, v, 'case when not sunt_sofer then ' || v || ' end'); end $$;
drop policy if exists "pozele livrărilor: le vede echipa" on storage.objects;
create policy "pozele livrărilor: cine a făcut-o și biroul" on storage.objects for select to authenticated using (bucket_id = 'livrari' and (public.cmd_birou() or owner = auth.uid()));
-- b) Tabelele noi: închise. Se intră numai prin funcții. Numele funcțiilor din horeca nu se pot chema din aplicație.
do $$ declare t text; f regprocedure; begin
  foreach t in array array['log_diferente','log_masini','log_masina_semne','log_setari','log_apasari'] loop execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from public, anon, authenticated', t); execute format('grant all on public.%I to service_role', t); end loop;
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname in ('public','horeca') and p.proname like 'log\_%' loop execute format('revoke all on function %s from public, anon, authenticated', f); end loop; end $$;
grant execute on function public.log_ecran(date), public.log_ridic(text, bigint[], uuid, timestamptz, jsonb), public.log_predau(bigint, uuid, timestamptz, jsonb), public.log_primesc(bigint, uuid, timestamptz), public.log_transfer(text, text, text, uuid, timestamptz),
  public.log_diferenta(bigint, uuid, jsonb, timestamptz), public.log_lamurit(bigint, text), public.log_masina(text, uuid, jsonb, timestamptz), public.log_masina_gata(bigint), public.log_de_primit(text), public.log_diferente_deschise(), public.log_pentru_sofer(bigint, text, text), public.log_livrare_date(bigint), public.log_masina_deschise() to authenticated;
commit;
