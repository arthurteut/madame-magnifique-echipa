-- 0102 · Fișele magazinului: curățenia, recepția pâinii și bonul de predare de patiserie, plus „degustare” lângă rebut.
-- Cere 0074 (agenda_zi_inchisa), 0075 (log_la_loc, log_anunta, semnal), 0064 (mesaj_trimite), 0071 (gm_rebut).
-- Lista de curățenie și produsele se scriu în bază, nu în depozit. Fără ele, pagina spune „de stabilit”.
-- Regulile țin de loc și de rol, niciodată de un nume. Nimic nu se șterge: ce s-a scris greșit se anulează și rămâne în istoric.
begin;

create table horeca.fm_puncte (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id),
  zona text not null check (zona in ('baie_clienti','baie_personal','sala','depozitare','terasa')), titlu text not null check (length(btrim(titlu)) between 3 and 120),
  ritm text not null check (ritm in ('zilnic','saptamanal','lunar')), ordine int not null default 0,
  acoperit_in text[] not null default '{}',                           -- magazinele în care pasul se face deja din fișa de deschidere sau de închidere: acolo nu se cere a doua oară
  activ boolean not null default true, unique (organization_id, zona, titlu));
create table horeca.fm_zone (                                         -- ce zone are magazinul; fără rând = de stabilit
  organization_id uuid not null references horeca.organizations(id), space_id text not null references public.spaces(id), zona text not null, are boolean not null,
  hotarat_de uuid not null, hotarat_la timestamptz not null default now(), primary key (organization_id, space_id, zona));
create table horeca.fm_bife (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), punct_id bigint not null references horeca.fm_puncte(id),
  space_id text not null references public.spaces(id), zi date not null, facut_de uuid not null, la timestamptz not null default now(), anulat_de uuid, anulat_la timestamptz);
create unique index fm_bife_una on horeca.fm_bife (punct_id, space_id, zi) where anulat_la is null;
create table horeca.fm_produse (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), fisa text not null check (fisa in ('paine','patiserie')),
  nume text not null check (length(btrim(nume)) between 2 and 120), unitate text not null check (unitate in ('buc','kg')), ordine int not null default 0, activ boolean not null default true, unique (organization_id, fisa, nume));
create table horeca.fm_numaratori (
  id bigint generated always as identity primary key, organization_id uuid not null references horeca.organizations(id), fisa text not null check (fisa in ('paine','patiserie')),
  space_id text not null references public.spaces(id), zi date not null, cheie uuid not null unique, scris_de uuid not null, la timestamptz not null default now(), anulat_de uuid, anulat_la timestamptz);
create index fm_numaratori_zi on horeca.fm_numaratori (space_id, zi);
create table horeca.fm_linii (
  numaratoare_id bigint not null references horeca.fm_numaratori(id), produs_id bigint not null references horeca.fm_produse(id), nume text not null, unitate text not null,
  gasit numeric(10,3) not null check (gasit >= 0 and gasit < 10000),  -- numărat sau cântărit de om (la patiserie: cât s-a făcut)
  hartie numeric(10,3) not null check (hartie >= 0 and hartie < 10000), -- cât scrie pe aviz (la patiserie: pe bonul de predare)
  bucati int check (bucati >= 0 and bucati < 10000),                  -- pâinea la kilogram se și numără
  diferenta numeric(10,3) generated always as (gasit - hartie) stored, primary key (numaratoare_id, produs_id));
do $$ declare t text; begin
  foreach t in array array['fm_puncte','fm_zone','fm_bife','fm_produse','fm_numaratori','fm_linii'] loop
    execute format('alter table horeca.%I enable row level security', t); execute format('revoke all on horeca.%I from public, anon, authenticated', t); end loop; end $$;   -- fără politici: numai prin funcții

-- Cine: omul în tură sau responsabilul scrie; conducerea numai vede. Numai magazine.
create function horeca.fm_drept(p_space text) returns text language sql stable security definer set search_path to '' as $f$
  select case when not public.is_member() or not exists (select 1 from public.spaces where id = p_space and type = 'magazin') then null
    when auth.uid() in (select public.cmag_responsabili(p_space)) then 'sef'
    when public.in_tura(p_space) and not public.liv_sofer() then 'scrie' when public.my_role() = 'GM' then 'vede' end $f$;
create function horeca.fm_cere(p_space text, p_sef boolean default false) returns void language plpgsql stable security definer set search_path to '' as $f$
declare d text := horeca.fm_drept(p_space);
begin
  if p_sef and d is distinct from 'sef' then raise exception 'Răspunde responsabilul magazinului.' using errcode = '42501'; end if;
  if d is null or d = 'vede' then raise exception 'Fișa o scrie cine este în tură în magazin.' using errcode = '42501'; end if;
end $f$;

-- Curățenia de azi. Zilnicele, toate. Săptămânalele și lunarele se împart singure pe zilele deschise rămase, ca să nu cadă toate în ultima zi.
create function horeca.fm_curatenie(p_org uuid, p_space text, p_zi date) returns table (id bigint, zona text, titlu text, ritm text, gata boolean, gata_de text, gata_la timestamptz, al_meu boolean) language sql stable security definer set search_path to '' as $f$
  with p as (select q.*, case q.ritm when 'zilnic' then p_zi when 'saptamanal' then date_trunc('week', p_zi)::date else date_trunc('month', p_zi)::date end de_la,
      case q.ritm when 'zilnic' then p_zi when 'saptamanal' then date_trunc('week', p_zi)::date + 6 else (date_trunc('month', p_zi) + interval '1 month - 1 day')::date end pana
    from horeca.fm_puncte q join horeca.fm_zone z on z.organization_id = p_org and z.space_id = p_space and z.zona = q.zona and z.are where q.organization_id = p_org and q.activ and p_space <> all (q.acoperit_in)),
  b as (select p.*, x.zi facut_zi, x.facut_de, x.la from p left join lateral (select f.* from horeca.fm_bife f where f.punct_id = p.id and f.space_id = p_space and f.anulat_la is null and f.zi between p.de_la and p_zi order by f.zi desc limit 1) x on true),
  r as (select v.ritm, greatest(1, (select count(*) from generate_series(p_zi, v.pana, interval '1 day') d where not public.agenda_zi_inchisa(p_space, d::date))) zile from (select distinct ritm, pana from p) v),
  c as (select b.ritm, ceil(count(*) filter (where facut_zi is null or facut_zi = p_zi)::numeric / max(r.zile)) - count(*) filter (where facut_zi = p_zi) mai from b join r using (ritm) group by b.ritm),
  n as (select b.*, row_number() over (partition by b.ritm, b.facut_zi is null order by b.ordine, b.id) nr from b)
  select n.id, n.zona, n.titlu, n.ritm, n.facut_zi is not null, public.nume_om(n.facut_de), n.la, coalesce(n.facut_de = auth.uid(), false) from n join c using (ritm)
  where n.facut_zi = p_zi or n.facut_zi is null and (n.ritm = 'zilnic' or n.nr <= c.mai) order by n.ordine, n.id $f$;

create function public.fm_locuri() returns jsonb language sql stable security definer set search_path to '' as $f$
  select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'nume', s.name) order by s.position), '[]') from public.spaces s where horeca.fm_drept(s.id) is not null $f$;

create function public.fm_ecran(p_space text) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare o uuid := public.cmag_org(); z date := public.cmag_azi(); d text := horeca.fm_drept(p_space);
begin
  if d is null then raise exception 'Fișele sunt ale magazinului.' using errcode = '42501'; end if;
  return jsonb_build_object('space_id', p_space, 'loc', public.nume_loc(p_space), 'zi', z, 'drept', d, 'inchis', public.agenda_zi_inchisa(p_space, z),
    'zone', (select coalesce(jsonb_agg(jsonb_build_object('zona', q.zona, 'are', k.are) order by q.nr), '[]') from (select zona, min(ordine) nr from horeca.fm_puncte where organization_id = o and activ and p_space <> all (acoperit_in) group by zona) q left join horeca.fm_zone k on k.organization_id = o and k.space_id = p_space and k.zona = q.zona),
    'curatenie', (select coalesce(jsonb_agg(to_jsonb(c)), '[]') from horeca.fm_curatenie(o, p_space, z) c),
    'produse', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'fisa', p.fisa, 'nume', p.nume, 'unitate', p.unitate) order by p.ordine, p.id), '[]') from horeca.fm_produse p where p.organization_id = o and p.activ),
    'azi', (select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'cheie', case when n.scris_de = auth.uid() then n.cheie end, 'fisa', n.fisa, 'la', n.la, 'de', public.nume_om(n.scris_de), 'pot_anula', d = 'sef' or d = 'scrie' and n.scris_de = auth.uid(),
        'linii', (select jsonb_agg(jsonb_build_object('nume', l.nume, 'unitate', l.unitate, 'gasit', l.gasit, 'hartie', l.hartie, 'bucati', l.bucati, 'diferenta', l.diferenta) order by p.ordine, p.id) from horeca.fm_linii l join horeca.fm_produse p on p.id = l.produs_id where l.numaratoare_id = n.id)) order by n.la desc), '[]')
      from horeca.fm_numaratori n where n.organization_id = o and n.space_id = p_space and n.zi = z and n.anulat_la is null));
end $f$;

create function public.fm_zona(p_space text, p_zona text, p_are boolean) returns void language plpgsql security definer set search_path to '' as $f$
begin
  perform horeca.fm_cere(p_space, true);
  if p_are is null or not exists (select 1 from horeca.fm_puncte where organization_id = public.cmag_org() and zona = p_zona) then raise exception 'Alege da sau nu.'; end if;
  insert into horeca.fm_zone as z values (public.cmag_org(), p_space, p_zona, p_are, auth.uid()) on conflict (organization_id, space_id, zona) do update set are = excluded.are, hotarat_de = excluded.hotarat_de, hotarat_la = now();
end $f$;

create function public.fm_curat(p_space text, p_punct bigint, p_facut boolean) returns void language plpgsql security definer set search_path to '' as $f$
declare o uuid := public.cmag_org(); z date := public.cmag_azi();
begin
  perform horeca.fm_cere(p_space);
  if p_facut then
    if not exists (select 1 from horeca.fm_puncte q join horeca.fm_zone k on k.organization_id = o and k.space_id = p_space and k.zona = q.zona and k.are where q.id = p_punct and q.organization_id = o and q.activ and p_space <> all (q.acoperit_in)) then raise exception 'Pasul nu mai este în listă.'; end if;
    insert into horeca.fm_bife (organization_id, punct_id, space_id, zi, facut_de) values (o, p_punct, p_space, z, auth.uid()) on conflict (punct_id, space_id, zi) where anulat_la is null do nothing;
  else
    update horeca.fm_bife set anulat_de = auth.uid(), anulat_la = now() where organization_id = o and punct_id = p_punct and space_id = p_space and zi = z and anulat_la is null and (facut_de = auth.uid() or horeca.fm_drept(p_space) = 'sef');
    if not found then raise exception 'Bifa o scoate cine a pus-o sau responsabilul.'; end if;
  end if;
end $f$;

create function public.fm_trimite(p_space text, p_fisa text, p_cheie uuid, p_linii jsonb) returns bigint language plpgsql security definer set search_path to '' as $f$
declare o uuid := public.cmag_org(); v bigint; al uuid; n int; txt text; cui uuid[]; nume text := case p_fisa when 'paine' then 'Recepția pâinii' else 'Bonul de patiserie' end;
begin
  perform horeca.fm_cere(p_space);
  if p_cheie is null then raise exception 'Lipsește cheia fișei.'; end if; if p_fisa is null or p_fisa not in ('paine','patiserie') then raise exception 'Alege fișa.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(p_cheie::text, 11));
  select id, scris_de into v, al from horeca.fm_numaratori where cheie = p_cheie; if al = auth.uid() then return v; elsif v is not null then raise exception 'Fișa nu s-a trimis. Încearcă din nou.'; end if;
  if jsonb_typeof(p_linii) is distinct from 'array' or jsonb_array_length(p_linii) not between 1 and 60 then raise exception 'Alege cel puțin un produs.'; end if;
  if exists (select 1 from jsonb_array_elements(p_linii) l where coalesce(l->>'gasit', '') !~ '^\d{1,4}(\.\d{1,3})?$' or coalesce(l->>'hartie', '') !~ '^\d{1,4}(\.\d{1,3})?$' or coalesce(l->>'bucati', '0') !~ '^\d{1,4}$' or coalesce(l->>'id', '') !~ '^\d{1,15}$') then raise exception 'Lipsește o cantitate. Scrie 0 numai dacă nu a venit nimic.'; end if;
  select count(*) into n from horeca.fm_produse p join (select distinct (l->>'id')::bigint id from jsonb_array_elements(p_linii) l) q using (id) where p.organization_id = o and p.fisa = p_fisa and p.activ;
  if n <> jsonb_array_length(p_linii) then raise exception 'Lista de produse s-a schimbat. Deschide fișa din nou.'; end if;
  if exists (select 1 from jsonb_array_elements(p_linii) l join horeca.fm_produse p on p.id = (l->>'id')::bigint where p.unitate = 'buc' and ((l->>'gasit')::numeric % 1 <> 0 or (l->>'hartie')::numeric % 1 <> 0)) then raise exception 'Bucățile se scriu întregi.'; end if;
  if p_fisa = 'paine' and exists (select 1 from jsonb_array_elements(p_linii) l join horeca.fm_produse p on p.id = (l->>'id')::bigint where p.unitate = 'kg' and l->>'bucati' is null) then raise exception 'Pâinea la kilogram se și numără.'; end if;
  insert into horeca.fm_numaratori (organization_id, fisa, space_id, zi, cheie, scris_de) values (o, p_fisa, p_space, public.cmag_azi(), p_cheie, auth.uid()) returning id into v;
  insert into horeca.fm_linii (numaratoare_id, produs_id, nume, unitate, gasit, hartie, bucati) select v, p.id, p.nume, p.unitate, (l->>'gasit')::numeric, (l->>'hartie')::numeric, (l->>'bucati')::int from jsonb_array_elements(p_linii) l join horeca.fm_produse p on p.id = (l->>'id')::bigint;
  select string_agg(l.nume || ' ' || case when l.diferenta > 0 then '+' else '−' end || public.cmag_nr(abs(l.diferenta)) || ' ' || l.unitate, ', ' order by l.produs_id) into txt from horeca.fm_linii l where l.numaratoare_id = v and l.diferenta <> 0;
  if txt is not null then                                            -- diferența ajunge la responsabil; la pâine, și la șeful brutăriei. Conducerea o vede în rezumat, nu ca alertă roșie.
    cui := array(select public.cmag_responsabili(p_space));
    if p_fisa = 'paine' then cui := cui || array(select p.user_id from public.profiles p where p.active and 'SP' in (select public.rolurile_omului(p.user_id)) and 'brutarie' = any (public.cmd_sectiile_omului(p.user_id))); end if;
    perform horeca.log_anunta(cui, nume || ' · ' || public.nume_loc(p_space), 'Diferență: ' || txt, p_space);
    perform horeca.semnal(o, 'warning', public.nume_loc(p_space), 'fisa_diferenta', 'fisa_diferenta:' || v, nume || ': ' || txt);
  end if;
  perform public.act(auth.uid(), p_space, 'fisa', 'a scris fișa „' || nume || '”' || coalesce(' · diferență: ' || left(txt, 160), ' · fără diferențe'), '#/fise-magazin?s=' || p_space);
  return v;
end $f$;

create function public.fm_anuleaza(p_id bigint) returns void language plpgsql security definer set search_path to '' as $f$
declare n horeca.fm_numaratori;
begin
  select * into n from horeca.fm_numaratori where id = p_id and organization_id = public.cmag_org() for update; if n.id is null then raise exception 'Fișa nu mai este aici.'; end if;
  perform horeca.fm_cere(n.space_id); if n.anulat_la is not null then return; end if;
  if n.zi <> public.cmag_azi() then raise exception 'Fișa din altă zi nu se mai schimbă.'; end if;
  if n.scris_de <> auth.uid() and horeca.fm_drept(n.space_id) <> 'sef' then raise exception 'O anulează cine a scris-o sau responsabilul.' using errcode = '42501'; end if;
  update horeca.fm_numaratori set anulat_de = auth.uid(), anulat_la = now() where id = p_id;
  delete from horeca.semnale where organization_id = n.organization_id and motiv = 'fisa_diferenta' and cheie = 'fisa_diferenta:' || p_id and trimis_la is null;   -- semnalul neplecat al unei fișe anulate; fișa rămâne în istoric
  perform public.act(auth.uid(), n.space_id, 'fisa', 'a anulat o fișă scrisă greșit', '#/fise-magazin?s=' || n.space_id);
end $f$;

-- Degustarea se scrie în același loc cu rebutul și iese pe același bon de consum, dar nu este pierdere: nu intră în rebutul conducerii și nici în valoarea lui.
create or replace function pg_temp.schimba(p_f regprocedure, p_vechi text, p_nou text) returns void language plpgsql as $f$
declare d text := pg_get_functiondef(p_f);
begin
  if (length(d) - length(replace(d, p_vechi, ''))) <> length(p_vechi) then raise exception '% nu mai are rândul știut', p_f; end if;
  execute replace(d, p_vechi, p_nou);
end $f$;
do $p$ begin
  perform pg_temp.schimba('public.mesaj_trimite(jsonb)', $q$'căzut', 'rupt') then$q$, $q$'căzut', 'rupt', 'degustare') then$q$);
  perform pg_temp.schimba('horeca.gm_rebut(uuid,timestamptz)', $q$where b.zi = $q$, $q$where b.motiv <> 'degustare' and b.zi = $q$);
  if to_regprocedure('horeca.rebut_estimat(uuid,date,date)') is not null then      -- există pe live, din costul rețetelor; lipsește din depozit
    perform pg_temp.schimba('horeca.rebut_estimat(uuid,date,date)', $q$where r.zi between p_de and p_la$q$, $q$where r.motiv <> 'degustare' and r.zi between p_de and p_la$q$); end if;
end $p$;

do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname in ('horeca','public') and p.proname like 'fm\_%' loop execute format('revoke all on function %s from public, anon, authenticated', f); end loop;
  grant execute on function public.fm_locuri(), public.fm_ecran(text), public.fm_zona(text, text, boolean), public.fm_curat(text, bigint, boolean), public.fm_trimite(text, text, uuid, jsonb), public.fm_anuleaza(bigint) to authenticated;
end $$;
commit;
