-- Fiecare vede cât îi trebuie rolului lui (0107). Date inventate. Rulează după 0107; se întoarce singură.
begin;
create temp table rez (test text, ok boolean); grant all on rez to authenticated;
insert into auth.users (id, email) select ('00000000-0000-0000-0000-0000000005' || k)::uuid, 'vede.' || k || '@x' from unnest(array['01','02','03','04','05','06','07','08']) k on conflict do nothing;
insert into public.profiles (user_id, username, full_name, role_code) select ('00000000-0000-0000-0000-0000000005' || k)::uuid, 'vede.' || k, n, r from (values ('01','Vânzare Demo','V'), ('02','Responsabil Demo','RL'), ('03','Artizan Demo','PP + B'), ('04','Șofer Demo','LOG'), ('05','Conducere Demo','GM'), ('06','Birou Demo','AE'), ('07','Secție Demo','SP'), ('08','Contabil Demo','EC')) v (k, n, r) on conflict do nothing;
insert into public.profile_spaces (user_id, space_id) values ('00000000-0000-0000-0000-000000000502', 'porumbescu') on conflict do nothing;
insert into public.space_roles (space_id, role_code) select 'porumbescu', r from unnest(array['V','RL','PP + B']) r on conflict do nothing;
insert into public.role_space_access (role_code, space_id) select r, 'porumbescu' from unnest(array['V','RL','PP + B','LOG']) r on conflict do nothing;
insert into public.bonus_setari (space_id, activ, trepte, procent_vanzare, procent_coacere, management_suma, plafon_procent) values ('porumbescu', true, '[{"prag": 10, "fond": 1000}]', 80, 20, 800, 9) on conflict (space_id) do update set activ = true, trepte = excluded.trepte, plafon_procent = 9;
insert into public.bonus_vanzari (space_id, an, luna, vanzari, medie_zilnica, bonuri_zi, bon_mediu) values ('porumbescu', 2025, 3, 26000, 1000, 50, 20), ('porumbescu', 2026, 3, 30000, 1150, 52, 22) on conflict (space_id, an, luna) do update set vanzari = excluded.vanzari, medie_zilnica = excluded.medie_zilnica, bonuri_zi = excluded.bonuri_zi, bon_mediu = excluded.bon_mediu;
insert into public.bonus_luni (space_id, luna) values ('porumbescu', '2026-03-01') on conflict do nothing;
insert into public.incasari_zi (space_id, zi, incasari, bonuri) values ('porumbescu', '2026-03-10', 3200, 80) on conflict do nothing;
insert into public.cmd_clienti (nume) values ('Client de probă 0107') on conflict do nothing;
create function pg_temp.ca(k text) returns void language sql as $$ select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000005' || k, 'role', 'authenticated')::text, true), set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000005' || k, true) $$;
set local role authenticated;

do $$ declare k text; d jsonb; begin
  foreach k in array array['01','02','03','04'] loop perform pg_temp.ca(k); d := public.zi_locatie('porumbescu', '2026-03-10');
    insert into rez values ('ziua locației vine fără încasări, cu nota și stocul, contul ' || k, d -> 'incasari' = 'null' and d -> 'incasari_ieri' = 'null' and d -> 'incasari_sapt' = 'null' and d ? 'nota' and jsonb_typeof(d -> 'stoc') = 'array'); end loop;
  foreach k in array array['01','03'] loop perform pg_temp.ca(k); d := public.bonus_calcul('porumbescu', '2026-03-01');
    insert into rez values ('bonusul fără lei din vânzări, contul ' || k, not d::text ~ 'medie_zilnica|bonuri_zi|bon_mediu|medie_necesara' and not d ? 'plafon' and not d ? 'management' and not (d -> 'vanzari' -> 'acum') ? 'vanzari');
    insert into rez values ('creșterea, treapta și fondul rămân, contul ' || k, (d #>> '{vanzari,crestere}')::numeric = 15 and (d #>> '{vanzari,fond}')::numeric = 1000 and (d #>> '{vanzari,repere,0,fond}')::numeric = 1000 and (d #>> '{vanzari,an_trecut,an}')::int = 2025);
    insert into rez values ('vânzările lunare nu se citesc din tabel, pragul notei da, contul ' || k, (select count(*) from public.bonus_vanzari) = 0 and exists (select 1 from public.bonus_setari where space_id = 'porumbescu' and calitate_prag is not null)); end loop;
  foreach k in array array['02','05'] loop perform pg_temp.ca(k); d := public.bonus_calcul('porumbescu', '2026-03-01');
    insert into rez values ('responsabilul magazinului și conducerea văd cifrele, contul ' || k, (d #>> '{vanzari,acum,medie_zilnica}')::numeric = 1150 and (d #>> '{vanzari,repere,0,medie_necesara}')::numeric = 1100); end loop;
  perform pg_temp.ca('05'); insert into rez values ('conducerea citește tabelele bonusului', (select count(*) from public.bonus_vanzari) > 1 and (select count(*) from public.bonus_setari) > 0);
  foreach k in array array['05','06'] loop perform pg_temp.ca(k); insert into rez values ('biroul vede clienții B2B, contul ' || k, exists (select 1 from public.cmd_clienti where nume = 'Client de probă 0107')); end loop;
  foreach k in array array['01','02','03','04','07','08'] loop perform pg_temp.ca(k); insert into rez values ('clienții B2B și adresele închise, contul ' || k, not exists (select 1 from public.cmd_clienti) and not exists (select 1 from public.cmd_adrese)); end loop;
end $$;
reset role;
insert into rez select 'niciun bilanț cu cifre la cine nu e în conducere', not exists (select 1 from public.notifications n join public.profiles p on p.user_id = n.user_id join public.roles r on r.code = p.role_code where n.kind = 'bilant' and not r.is_admin and not r.sees_all and n.body <> 'Bilanțul zilei îl vede acum numai conducerea.');
select case when ok then 'PASS' else 'FAIL' end, test from rez;
rollback;
