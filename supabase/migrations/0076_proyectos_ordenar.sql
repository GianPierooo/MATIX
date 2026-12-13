-- 0076 · Reordenar la prioridad de los proyectos activos (13-dic-2026)
--
-- La regla de 0054 exige prioridad única entre los activos, y la revisa fila
-- por fila: intercambiar el #1 y el #2 con dos UPDATE sueltos choca en el
-- primero. Esta RPC recibe el orden completo y lo aplica en una sola
-- transacción: primero suelta los números y luego los reparte 1, 2, 3...
--
-- `p_ids` = los proyectos en el orden deseado. Solo toca los que están
-- activos; si queda fuera algún activo que conserve un número que choque,
-- la regla de 0054 lo rechaza con su mensaje legible (nada se aplica).
--
-- Aditiva: solo crea la función y su permiso.

create or replace function public.proyectos_ordenar(p_ids uuid[])
returns void
language plpgsql
security invoker
set search_path = public
as $$
declare
  i int;
begin
  if p_ids is null or array_length(p_ids, 1) is null then
    return;
  end if;

  update public.proyectos
     set prioridad = null
   where id = any(p_ids)
     and estado = 'activo'
     and prioridad is not null;

  for i in 1 .. array_length(p_ids, 1) loop
    update public.proyectos
       set prioridad = i
     where id = p_ids[i]
       and estado = 'activo';
  end loop;
end;
$$;

grant execute on function public.proyectos_ordenar(uuid[]) to anon, authenticated;
