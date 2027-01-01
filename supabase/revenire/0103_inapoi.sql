-- Scoate 0103. Turele deja puse rămân în orar; ecranul dispare singur din pagină.
drop function if exists public.orar_echipa(), public.orar_echipa_pune(uuid, date[], time, time, text), public.orar_echipa_sterge(bigint), public.orar_echipa_rol();
drop table if exists public.orar_echipe;
