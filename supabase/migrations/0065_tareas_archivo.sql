-- 0065_tareas_archivo.sql
-- Archivo de tareas (Fase 1, revisión de vencidas viejas).
--
-- Archivar NO borra: solo marca `archivada_en`. La app deja de listar las
-- archivadas (Inicio, Tareas, chat) y se pueden sacar del archivo cuando
-- quieras. Pensado para limpiar de un golpe las vencidas de hace meses sin
-- perderlas, con deshacer.
--
-- Aditiva: columna nueva + índice + dos RPC. Además pone el `grant execute`
-- explícito que pide la guía (docs/Guia_Repos_Supabase.md) también a las
-- RPC de tareas de 0053/0057, que hasta ahora dependían del grant por defecto.

alter table public.tareas
  add column if not exists archivada_en timestamptz;

create index if not exists tareas_archivada_en_idx
  on public.tareas (archivada_en)
  where archivada_en is not null;

-- Archiva las tareas pendientes indicadas (ignora completadas, en papelera
-- o ya archivadas). Devuelve cuántas archivó.
create or replace function public.archivar_tareas(p_ids uuid[])
returns integer
language plpgsql
security invoker
set search_path = public
as $$
declare
  n integer;
begin
  update tareas
     set archivada_en = now()
   where id = any(coalesce(p_ids, '{}'))
     and archivada_en is null
     and eliminado_en is null
     and completada = false;
  get diagnostics n = row_count;
  return n;
end;
$$;

-- Saca del archivo las tareas indicadas (el "deshacer"). Devuelve cuántas.
create or replace function public.desarchivar_tareas(p_ids uuid[])
returns integer
language plpgsql
security invoker
set search_path = public
as $$
declare
  n integer;
begin
  update tareas
     set archivada_en = null
   where id = any(coalesce(p_ids, '{}'))
     and archivada_en is not null;
  get diagnostics n = row_count;
  return n;
end;
$$;

grant execute on function public.archivar_tareas(uuid[]) to anon, authenticated;
grant execute on function public.desarchivar_tareas(uuid[]) to anon, authenticated;

-- Grants explícitos de las RPC de tareas anteriores (0053 / 0057).
grant execute on function public.completar_tarea(uuid) to anon, authenticated;
grant execute on function public.reabrir_tarea(uuid) to anon, authenticated;
grant execute on function public.eliminar_tarea(uuid) to anon, authenticated;
grant execute on function public.restaurar_tarea(uuid) to anon, authenticated;
grant execute on function public.borrar_tarea_permanente(uuid) to anon, authenticated;
grant execute on function public.vaciar_papelera_tareas() to anon, authenticated;
