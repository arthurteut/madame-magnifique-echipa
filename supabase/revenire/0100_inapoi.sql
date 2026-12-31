-- Întoarcerea lui 0100: reminderele pleacă din nou pentru toți pașii. Lista rămâne în tabelă, nefolosită.
begin;
do $p$ declare f regprocedure; begin
  foreach f in array array['horeca.memento_in_urma(uuid,timestamptz)', 'horeca.alerte_memento(uuid,timestamptz)']::regprocedure[] loop
    execute replace(replace(replace(pg_get_functiondef(f), ' and horeca.pas_critic(p_org, x.cheie, x.pas)', ''), ' and horeca.pas_critic(p_org, q.cheie, q.t)', ''), ' and horeca.pas_critic(p_org, p.cheie, p.t)', '');
  end loop;
end $p$;
commit;
