-- 0105: fișa de lucru a aluatului de croissant, ca reper în jurnal (#/jurnal): cantități pe mărime de batch, temperaturi, limite, „Cum se face”.
-- Conținutul fișei este rețetă internă: se încarcă separat, numai în bază, și nu stă în depozit.
-- O fișă nouă este un rând nou; cea veche se trece activa = false și rămâne citibilă pentru batch-urile scrise după ea.
-- Termenul la congelator nu se scrie aici: reperul cu „semi” îl ia din prod_semi.termen_zile (0104), singura lui sursă. Gol = de stabilit.
-- Înainte: 0018, 0104. Înapoi: supabase/revenire/0105_inapoi.sql. Nu schimbă nicio tabelă, funcție sau drept existent.
begin;
set local lock_timeout = '5s';
create table public.croissant_fise (
  id     text primary key check (id ~ '^[a-z0-9-]+$'),
  nume   text not null,
  activa boolean not null default false,
  data   jsonb not null check (jsonb_typeof(data -> 'marimi') = 'array'),
  pus_la timestamptz not null default now()
);
alter table public.croissant_fise enable row level security;
revoke all on public.croissant_fise from public, anon, authenticated;
grant all on public.croissant_fise to service_role;

create function public.batch_fise() returns jsonb language plpgsql stable security definer set search_path to '' as $f$
begin
  if not public.poate_jurnal() then raise exception 'Fișa este pentru patiserie.' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'nume', f.nume, 'activa', f.activa, 'data', f.data,
      'termene', coalesce((select jsonb_object_agg(r.key, s.termen_zile) from jsonb_each(coalesce(f.data -> 'repere', '{}')) r join public.prod_semi s on s.cod = r.value ->> 'semi'), '{}')) order by f.pus_la desc)
    from public.croissant_fise f), '[]');
end $f$;
revoke all on function public.batch_fise() from public, anon;
grant execute on function public.batch_fise() to authenticated;
commit;
