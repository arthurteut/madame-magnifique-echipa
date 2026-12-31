-- Întoarcerea lui 0092. Pentru o oprire simplă ajunge valoarea 0 la parametrul poza_obligatorie; pagina poate rămâne cum e.
-- Coloanele cu pozele făcute rămân: nu se șterge nicio dovadă.
begin;
update horeca.parametri set valoare = 0 where cod = 'poza_obligatorie';
drop trigger if exists bifa_cere_poza on public.checklist_marks;
drop trigger if exists agenda_cere_poza on public.agenda_bife;
drop function if exists public.agenda_gata_cu_poza(bigint, text, text), public.pasi_cu_poza(text[]), horeca.bifa_cere_poza(), horeca.agenda_cere_poza(), horeca.poza_buna(text, text), horeca.cere_poza(text);
notify pgrst, 'reload schema';
commit;
