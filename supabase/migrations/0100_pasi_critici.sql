-- 0100 · Reminderele la pașii din fișe pleacă numai pentru pașii marcați critici. DRAFT, NEVERIFICAT, neaplicată pe live.
-- Cere 0091. Atinge două remindere: cel dinainte de termen (alerte_memento, deja pe live) și cel de după termen (memento_in_urma, 0091).
-- Un pas fără rând aici este „de stabilit”: nu sună. Se urmărește mai departe la fel (sărit, întârziat, abateri, progres), numai mesajul tace.
-- Lista hotărâtă de conducere se scrie în bază, nu în depozit. Dacă textul pasului se schimbă în procedură, pasul redevine „de stabilit”.
-- Nu este tabela horeca.pasi_critici: aceea caută tipare de text pentru starea fișelor (checklist_stare_org) și nu trimite remindere.
begin;

create table horeca.pasi_reminder (
  organization_id uuid not null references horeca.organizations(id),
  cheie text not null check (cheie ~ '^(doc:\d+|taskuri(-seara)?:.+)$'),   -- fișa: „doc:21” ține de un loc, „taskuri:V” de rol, în toate locurile
  pas text not null check (btrim(pas) <> ''),                              -- textul întreg al pasului, cum stă în fișă
  critic boolean not null, hotarat_la timestamptz not null default now(),
  primary key (organization_id, cheie, pas));
alter table horeca.pasi_reminder enable row level security;   -- fără politici: se citește numai prin funcții
revoke all on horeca.pasi_reminder from public, anon, authenticated;

create function horeca.pas_critic(p_org uuid, p_cheie text, p_pas text) returns boolean language sql stable security definer set search_path to '' as $f$
  select coalesce((select c.critic from horeca.pasi_reminder c where c.organization_id = p_org and c.cheie = p_cheie and c.pas = p_pas), false) $f$;

-- Funcțiile se schimbă numai la rândul lor. Dacă rândul nu mai e cel știut, migrarea se oprește.
create or replace function pg_temp.schimba(p_f regprocedure, p_vechi text, p_nou text) returns void language plpgsql as $f$
declare d text := pg_get_functiondef(p_f);
begin
  if (length(d) - length(replace(d, p_vechi, ''))) <> length(p_vechi) then raise exception '% nu mai are rândul știut', p_f; end if;
  execute replace(d, p_vechi, p_nou);
end $f$;
do $p$ begin
  perform pg_temp.schimba('horeca.memento_in_urma(uuid,timestamptz)', 'where x.intarziat and x.termen', 'where x.intarziat and horeca.pas_critic(p_org, x.cheie, x.pas) and x.termen');
  perform pg_temp.schimba('horeca.alerte_memento(uuid,timestamptz)', 'q.termen = p.termen and q.status is null)', 'q.termen = p.termen and q.status is null and horeca.pas_critic(p_org, q.cheie, q.t))');
  perform pg_temp.schimba('horeca.alerte_memento(uuid,timestamptz)', 'where p.status is null and p.termen > p_acum', 'where p.status is null and horeca.pas_critic(p_org, p.cheie, p.t) and p.termen > p_acum');
end $p$;

revoke all on function horeca.pas_critic(uuid, text, text) from public, anon, authenticated;
commit;
