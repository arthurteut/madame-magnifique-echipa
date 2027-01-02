-- 0107 · Fiecare vede cât îi trebuie rolului lui. Cerută de Arthur la 02.01.2027. NEAPLICATĂ pe live până la acordul lui.
-- Închide numai citiri care nu folosesc nimănui: niciun rol nu primește acces în plus, nimic nu se șterge.
-- Pagina nouă se publică înainte sau după: și cea veche merge, cu „—” în locul cifrelor ascunse.
-- Întoarcere: supabase/revenire/0107_inapoi.sql. Probe: supabase/tests/50_fiecare_vede_cat_ii_trebuie.sql.
begin;
set local lock_timeout = '5s';

-- 1. „Ziua locației” (#/zi): încasările nu se afișează acolo de la 0085, deci nu mai pleacă spre telefon. Cheile rămân, goale.
create or replace function public.zi_locatie(p_space text, p_zi date)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare azi date := (now() at time zone 'Europe/Bucharest')::date;
begin
  if not public.is_member() or not public.can_see_space(p_space) then raise exception 'Nu vezi locația asta.'; end if;
  return jsonb_build_object('space_id', p_space, 'zi', p_zi, 'azi', azi, 'sef', public.vede_echipa(), 'tine_lista', public.stoc_tine_lista(),
    'pot_incasari', false,
    'incasari', null, 'incasari_ieri', null, 'incasari_sapt', null,
    'nota', (select jsonb_build_object('text', n.text, 'de', public.nume_om(n.scris_de), 'la', n.scris_la) from public.nota_zilei n where n.space_id = p_space and n.zi = p_zi),
    'stoc', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'nume', p.nume, 'grupa', p.grupa, 'unitate', p.unitate, 'minim', p.minim,
        'azi', (select z.cantitate from public.stoc_zi z where z.produs_id = p.id and z.zi = azi),
        'ultim', (select jsonb_build_object('cantitate', z.cantitate, 'zi', z.zi) from public.stoc_zi z where z.produs_id = p.id and z.zi < azi order by z.zi desc limit 1))
      order by p.grupa, p.position, p.nume) from public.stoc_produse p where p.space_id = p_space and p.activ), '[]'));
end $function$;

-- 2. Bonusul: echipa vede creșterea în procente, treptele, fondul și suma ei. Vânzările în lei rămân la conducere și la responsabilul acelui magazin.
create or replace function public.bonus_calcul(p_space text, p_luna date default null::date)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare azi date := (now() at time zone 'Europe/Bucharest')::date; l date; bl public.bonus_luni; r jsonb; eu jsonb; adm boolean;
begin
  if not public.vede_bonus(p_space) then raise exception 'Nu vezi bonusul acestei locații.'; end if;
  l := date_trunc('month', coalesce(p_luna, azi))::date;
  if l = date_trunc('month', azi)::date then perform public.bonus_asigura(p_space, l); end if;
  select * into bl from public.bonus_luni where space_id = p_space and luna = l;
  r := case when bl.inchis_la is not null then bl.rezultat else public.bonus_calcul_intern(p_space, l) end;
  if r is null then return jsonb_build_object('space_id', p_space, 'luna', l, 'activ', false); end if;
  adm := public.sees_all();
  select o into eu from jsonb_array_elements(r -> 'oameni') o where o ->> 'user_id' = auth.uid()::text;
  if not adm then
    -- ceilalți oameni: doar cine sunt și ce fac; fără sume, aport sau prima lor
    r := jsonb_set(r, '{oameni}', (select coalesce(jsonb_agg(case when o ->> 'user_id' = auth.uid()::text then o
            else jsonb_build_object('user_id', o -> 'user_id', 'nume', o -> 'nume', 'rol', o -> 'rol', 'fel', o -> 'fel', 'manager', o -> 'manager') end), '[]')
          from jsonb_array_elements(r -> 'oameni') o)) - 'plafon' #- '{setari,plafon_procent}';
    if coalesce((eu ->> 'manager')::boolean, false) is not true then r := (r - 'management') #- '{setari,management_suma}' #- '{setari,management_criterii}'; end if;
    if not (public.my_role() = 'RL' and public.conduce_locul(p_space)) then
      -- anul rămâne, ca pagina să poată spune cu ce se compară; cifrele în lei, bonurile și media necesară nu pleacă
      r := jsonb_set(r, '{vanzari}', (r -> 'vanzari') || jsonb_build_object(
        'an_trecut', case when jsonb_typeof(r #> '{vanzari,an_trecut}') = 'object' then jsonb_build_object('an', r #> '{vanzari,an_trecut,an}') end,
        'acum', case when jsonb_typeof(r #> '{vanzari,acum}') = 'object' then jsonb_build_object('an', r #> '{vanzari,acum,an}') end,
        'repere', (select coalesce(jsonb_agg(x - 'medie_necesara' order by n), '[]') from jsonb_array_elements(r #> '{vanzari,repere}') with ordinality as y (x, n))));
    end if;
  end if;
  return r || jsonb_build_object('eu', eu, 'pot_administra', adm,
    'pot_evalua', bl.inchis_la is null and (adm or coalesce((eu ->> 'manager')::boolean, false)),
    'inchisa', case when bl.inchis_la is null then null else jsonb_build_object('la', bl.inchis_la, 'de', public.nume_om(bl.inchis_de)) end,
    'luna_terminata', now() >= ((l + interval '1 month')::timestamp at time zone 'Europe/Bucharest'),
    'luni', (select jsonb_agg(jsonb_build_object('luna', m::date,
               'inchisa', exists (select 1 from public.bonus_luni b where b.space_id = p_space and b.luna = m::date and b.inchis_la is not null)) order by m desc)
             from (select date_trunc('month', azi)::date - (k || ' months')::interval as m from generate_series(0, 5) k) y));
end $function$;

-- Tabelele din spatele bonusului se citesc direct numai de conducere; ceilalți trec prin bonus_calcul.
alter policy "vânzările de referință: echipa locației" on public.bonus_vanzari using (public.sees_all());
alter policy "regulile bonusului: echipa locației" on public.bonus_setari using (public.sees_all());

-- 3. Lista clienților B2B și adresele lor: biroul. Secțiile, magazinele și șoferii primesc clientul din comandă și din livrare, ca până acum.
alter policy "clienții: echipa" on public.cmd_clienti using (public.cmd_birou());
alter policy "adresele: echipa" on public.cmd_adrese using (public.cmd_birou());

-- 4. Bilanțurile vechi, cu încasări, rămase în notificările cuiva care nu e în conducere. Textul se păstrează în schema internă, pentru întoarcere.
create table if not exists horeca.notificari_ascunse_0107 (id bigint primary key, body text not null, la timestamptz not null default now());
alter table horeca.notificari_ascunse_0107 enable row level security;
revoke all on horeca.notificari_ascunse_0107 from public, anon, authenticated;
insert into horeca.notificari_ascunse_0107 (id, body)
  select n.id, n.body from public.notifications n where n.kind = 'bilant' and not exists (select 1 from public.profiles p join public.roles r on r.code = p.role_code where p.user_id = n.user_id and (r.is_admin or r.sees_all)) on conflict (id) do nothing;
update public.notifications n set body = 'Bilanțul zilei îl vede acum numai conducerea.' from horeca.notificari_ascunse_0107 a where a.id = n.id;
commit;
