-- Întoarce 0107: funcțiile revin cuvânt cu cuvânt, iar politicile și textele notificărilor la ce erau. Nu conține drop sau delete.
-- Atenție: redeschide echipei vânzările în lei. Tabela horeca.notificari_ascunse_0107 rămâne, pentru o nouă aplicare.
begin;
set local lock_timeout = '5s';
create or replace function public.zi_locatie(p_space text, p_zi date)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare azi date := (now() at time zone 'Europe/Bucharest')::date;
begin
  if not public.is_member() or not public.can_see_space(p_space) then raise exception 'Nu vezi locația asta.'; end if;
  return jsonb_build_object('space_id', p_space, 'zi', p_zi, 'azi', azi, 'sef', public.vede_echipa(), 'tine_lista', public.stoc_tine_lista(),
    'pot_incasari', false,
    'incasari', public.incasari_j(p_space, p_zi), 'incasari_ieri', public.incasari_j(p_space, p_zi - 1), 'incasari_sapt', public.incasari_j(p_space, p_zi - 7),
    'nota', (select jsonb_build_object('text', n.text, 'de', public.nume_om(n.scris_de), 'la', n.scris_la) from public.nota_zilei n where n.space_id = p_space and n.zi = p_zi),
    'stoc', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'nume', p.nume, 'grupa', p.grupa, 'unitate', p.unitate, 'minim', p.minim,
        'azi', (select z.cantitate from public.stoc_zi z where z.produs_id = p.id and z.zi = azi),
        'ultim', (select jsonb_build_object('cantitate', z.cantitate, 'zi', z.zi) from public.stoc_zi z where z.produs_id = p.id and z.zi < azi order by z.zi desc limit 1))
      order by p.grupa, p.position, p.nume) from public.stoc_produse p where p.space_id = p_space and p.activ), '[]'));
end $function$;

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
          from jsonb_array_elements(r -> 'oameni') o)) - 'plafon';
    if coalesce((eu ->> 'manager')::boolean, false) is not true then r := r - 'management'; end if;
  end if;
  return r || jsonb_build_object('eu', eu, 'pot_administra', adm,
    'pot_evalua', bl.inchis_la is null and (adm or coalesce((eu ->> 'manager')::boolean, false)),
    'inchisa', case when bl.inchis_la is null then null else jsonb_build_object('la', bl.inchis_la, 'de', public.nume_om(bl.inchis_de)) end,
    'luna_terminata', now() >= ((l + interval '1 month')::timestamp at time zone 'Europe/Bucharest'),
    'luni', (select jsonb_agg(jsonb_build_object('luna', m::date,
               'inchisa', exists (select 1 from public.bonus_luni b where b.space_id = p_space and b.luna = m::date and b.inchis_la is not null)) order by m desc)
             from (select date_trunc('month', azi)::date - (k || ' months')::interval as m from generate_series(0, 5) k) y));
end $function$;

alter policy "vânzările de referință: echipa locației" on public.bonus_vanzari using (public.vede_bonus(space_id));
alter policy "regulile bonusului: echipa locației" on public.bonus_setari using (public.vede_bonus(space_id));
alter policy "clienții: echipa" on public.cmd_clienti using (public.is_member() and not public.liv_sofer());
alter policy "adresele: echipa" on public.cmd_adrese using (public.is_member());
update public.notifications n set body = a.body from horeca.notificari_ascunse_0107 a where a.id = n.id;
commit;
