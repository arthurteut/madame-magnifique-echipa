-- Înapoi din 0105: pagina merge și fără fișă, batch-urile rămân. Fișa se pierde din bază, deci se păstrează întâi o copie.
begin;
drop function public.batch_fise();
drop table public.croissant_fise;
commit;
