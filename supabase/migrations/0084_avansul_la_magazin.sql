-- 0084: comanda unui client, luată în magazin, cere avans. Nu depinde de 0073: se poate aplica înaintea sau după ea.
-- Portalul nu are prețurile produselor, deci totalul îl scrie omul care ia comanda. Avansul minim se socotește din el; fără total sau fără avans comanda nu pleacă la secții.
-- Pagina care trimite totalul se publică odată cu migrarea: pagina veche nu îl are, iar comenzile „Client” scrise din ea ar fi refuzate.
begin;
alter table public.cmd_setari add column avans_client_pct numeric(5,2) not null default 20 check (avans_client_pct between 20 and 100);
alter table public.cmd_comenzi add column total_client numeric(12,2) check (total_client > 0);
-- Urma: fiecare total și avans scris, cu cine și când. Rândurile nu se schimbă și nu se șterg din portal.
create table public.cmd_avans_urme (id bigint generated always as identity primary key, comanda_id bigint not null references public.cmd_comenzi(id) on delete cascade, total numeric(12,2) not null, avans numeric not null, de uuid default auth.uid(), la timestamptz not null default now());
create index on public.cmd_avans_urme (comanda_id, id desc);
alter table public.cmd_avans_urme enable row level security; revoke all on public.cmd_avans_urme from public, anon, authenticated;   -- fără politici: se citește numai prin cmd_zi

create function public.cmd_avans_verifica() returns trigger language plpgsql security definer set search_path to '' as $f$
declare pct numeric := (select avans_client_pct from public.cmd_setari where id = 1); minim numeric;
begin
  if new.fel <> 'client' or new.stare <> 'trimisa' then return new; end if;
  if new.total_client is null then raise exception 'Scrie totalul spus clientului, în lei.'; end if;
  new.avans := round(new.avans, 2); minim := round(ceil(new.total_client * pct) / 100, 2);
  if coalesce(new.avans, 0) < minim then raise exception 'Avansul minim este % lei. Mai trebuie % lei.', replace(minim::text, '.', ','), replace((minim - coalesce(new.avans, 0))::numeric(12,2)::text, '.', ','); end if;
  if new.avans > new.total_client then raise exception 'Avansul e mai mare decât totalul comenzii. Verifică sumele.'; end if;
  return new;
end $f$;
create trigger cmd_avans_verifica before insert or update on public.cmd_comenzi for each row execute function public.cmd_avans_verifica();

create function public.cmd_avans_urma() returns trigger language plpgsql security definer set search_path to '' as $f$
begin
  if new.fel <> 'client' or new.total_client is null or tg_op = 'UPDATE' and (new.total_client, new.avans) is not distinct from (old.total_client, old.avans) then return null; end if;
  insert into public.cmd_avans_urme (comanda_id, total, avans) values (new.id, new.total_client, new.avans);
  if tg_op = 'UPDATE' then perform public.act(auth.uid(), new.space_id, 'comanda', 'a schimbat totalul sau avansul la comanda ' || new.client_nume || ' pentru ' || to_char(new.zi, 'DD.MM'), '#/comenzi?zi=' || new.zi || '&c=' || new.id); end if;
  return null;
end $f$;
create trigger cmd_avans_urma after insert or update on public.cmd_comenzi for each row execute function public.cmd_avans_urma();
revoke all on function public.cmd_avans_verifica(), public.cmd_avans_urma() from public, anon, authenticated;

-- Salvarea primește totalul, iar citirea zilei îl arată cui vede și telefonul clientului: magazinul, cine a pus comanda, biroul. Orice nepotrivire oprește migrarea.
do $$ declare x record; d text; n text; begin
  for x in select * from (values
    ('public.cmd_salveaza(jsonb)', 'telefon, avans, space_id', 'telefon, avans, total_client, space_id'),
    ('public.cmd_salveaza(jsonb)', 'nullif(p ->> ''avans'', '''')::numeric, v_space', 'nullif(p ->> ''avans'', '''')::numeric, case when v_fel = ''client'' then nullif(p ->> ''total'', '''')::numeric end, v_space'),
    ('public.cmd_salveaza(jsonb)', 'avans = nullif(p ->> ''avans'', '''')::numeric,', 'avans = nullif(p ->> ''avans'', '''')::numeric, total_client = case when v_fel = ''client'' then nullif(p ->> ''total'', '''')::numeric end,'),
    ('public.cmd_zi(date)', '''motiv'', c.motiv, ''avans'', c.avans,', '''motiv'', c.motiv, ''avans'', c.avans, ''total'', case when birou or c.created_by = auth.uid() or (c.space_id is not null and public.can_see_space(c.space_id) and cardinality(ale_mele) = 0) then c.total_client end,
        ''avans_scris'', (select jsonb_build_object(''de'', public.nume_om(u.de), ''la'', u.la) from public.cmd_avans_urme u where u.comanda_id = c.id order by u.id desc limit 1),'),
    ('public.cmd_zi(date)', '''ora_limita'', (select to_char(ora_limita, ''HH24:MI'') from public.cmd_setari where id = 1),', '''ora_limita'', (select to_char(ora_limita, ''HH24:MI'') from public.cmd_setari where id = 1), ''avans_pct'', (select avans_client_pct from public.cmd_setari where id = 1),')) v(f, vechi, nou) loop
    d := pg_get_functiondef(x.f::regprocedure); n := replace(d, x.vechi, x.nou);
    if n = d then raise exception '% s-a schimbat; verifică de mână.', x.f; end if; execute n; end loop; end $$;
commit;
