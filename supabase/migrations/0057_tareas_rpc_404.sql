-- 0057 · Tareas: "no existe" como HTTP 404 (Plan_Sin_Servidor, Fase 1.2)
--
-- En 0053 las RPC lanzaban SQLSTATE P0002, que PostgREST devuelve como 500.
-- Con 'PT404' PostgREST responde 404 con el mismo mensaje en español, y la
-- app puede distinguir "ya no existe" de un fallo real. Solo redefine las
-- funciones (create or replace): aditiva.

create or replace function public.completar_tarea(p_id uuid)
returns jsonb
language plpgsql
set search_path = public
as $$
declare
  t public.tareas;
begin
  select * into t from public.tareas where id = p_id for update;
  if not found then
    raise exception 'Esa tarea ya no está en el hub.' using errcode = 'PT404';
  end if;
  if t.completada then
    return jsonb_build_object('tarea', to_jsonb(t),
      'ya_estaba_completada', true, 'repetida', false);
  end if;
  update public.tareas
     set completada = true, completada_en = now()
   where id = p_id
  returning * into t;
  return jsonb_build_object('tarea', to_jsonb(t),
    'ya_estaba_completada', false,
    'repetida', t.repeticion is not null and t.vence_en is not null);
end;
$$;

create or replace function public.reabrir_tarea(p_id uuid)
returns jsonb
language plpgsql
set search_path = public
as $$
declare
  t public.tareas;
begin
  select * into t from public.tareas where id = p_id for update;
  if not found then
    raise exception 'Esa tarea ya no está en el hub.' using errcode = 'PT404';
  end if;
  if not t.completada then
    return jsonb_build_object('tarea', to_jsonb(t), 'ya_estaba_pendiente', true);
  end if;
  update public.tareas
     set completada = false, completada_en = null
   where id = p_id
  returning * into t;
  return jsonb_build_object('tarea', to_jsonb(t), 'ya_estaba_pendiente', false);
end;
$$;

-- Borrado SUAVE → papelera. Conserva la fecha original si ya estaba en ella.
create or replace function public.eliminar_tarea(p_id uuid)
returns jsonb
language plpgsql
set search_path = public
as $$
declare
  t public.tareas;
begin
  update public.tareas
     set eliminado_en = coalesce(eliminado_en, now())
   where id = p_id
  returning * into t;
  if not found then
    raise exception 'Esa tarea ya no está en el hub.' using errcode = 'PT404';
  end if;
  return jsonb_build_object('tarea', to_jsonb(t));
end;
$$;

create or replace function public.restaurar_tarea(p_id uuid)
returns jsonb
language plpgsql
set search_path = public
as $$
declare
  t public.tareas;
begin
  update public.tareas set eliminado_en = null where id = p_id
  returning * into t;
  if not found then
    raise exception 'Esa tarea ya no está en el hub.' using errcode = 'PT404';
  end if;
  return jsonb_build_object('tarea', to_jsonb(t));
end;
$$;

