-- 0086 · Nota zilei, scrisă de responsabil, stă pe „Acum” la conducere până o citește. Cere 0071 (horeca.pnl_drept).
-- Citirea se ține separat pentru fiecare om din conducere. O notă schimbată după citire este din nou necitită. Fără notificare pe telefon.
begin;
create table public.note_citite (
  user_id uuid not null references public.profiles (user_id) on delete cascade, space_id text not null, zi date not null, citita_la timestamptz not null default now(),
  primary key (user_id, space_id, zi), foreign key (space_id, zi) references public.nota_zilei (space_id, zi) on update cascade on delete cascade);
alter table public.note_citite enable row level security;
revoke all on public.note_citite from public, anon, authenticated;

create function horeca.doar_conducerea() returns void language plpgsql stable security definer set search_path to '' as $f$
begin if horeca.cifre_org() is null or horeca.pnl_drept(horeca.cifre_org()) is distinct from 'complet' then raise exception 'Pagina este numai pentru conducere.' using errcode = '42501'; end if; end $f$;

-- p_toate = lista întreagă (ultimele 200); altfel numai notele necitite din ultimele 30 de zile, cele noi întâi.
create function public.note_conducere(p_toate boolean default false) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
begin
  perform horeca.doar_conducerea();
  return coalesce((select jsonb_agg(jsonb_build_object('space_id', x.space_id, 'loc', public.nume_loc(x.space_id), 'zi', x.zi, 'text', x.text, 'de', public.nume_om(x.scris_de), 'la', x.scris_la, 'citita', x.citita) order by x.zi desc, x.scris_la desc)
    from (select n.*, coalesce(c.citita_la >= n.scris_la, false) or n.scris_de is not distinct from auth.uid() citita from public.nota_zilei n left join public.note_citite c on c.user_id = auth.uid() and c.space_id = n.space_id and c.zi = n.zi
          order by n.zi desc, n.scris_la desc limit 200) x
    where p_toate or not x.citita and x.zi >= (now() at time zone 'Europe/Bucharest')::date - 30), '[]');
end $f$;
-- p_la = scrierea pe care omul a văzut-o; dacă nota s-a schimbat între timp, rămâne necitită.
create function public.nota_citita(p_space text, p_zi date, p_la timestamptz) returns boolean language plpgsql security definer set search_path to '' as $f$
begin
  perform horeca.doar_conducerea();
  insert into public.note_citite (user_id, space_id, zi) select auth.uid(), n.space_id, n.zi from public.nota_zilei n where n.space_id = p_space and n.zi = p_zi and n.scris_la = p_la
  on conflict (user_id, space_id, zi) do update set citita_la = now();
  return found;
end $f$;
revoke all on function horeca.doar_conducerea(), public.note_conducere(boolean), public.nota_citita(text, date, timestamptz) from public, anon, authenticated;
grant execute on function public.note_conducere(boolean), public.nota_citita(text, date, timestamptz) to authenticated;
commit;
