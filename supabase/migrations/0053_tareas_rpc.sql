-- 0053 · Tareas sin cerebro (Plan_Sin_Servidor, Fase 1.1)
--
-- Lleva a la base las invariantes de tareas que vivían en Python
-- (cerebro/app/comandos/tareas.py), para que valgan igual para la app, el
-- agente PC o cualquier cliente futuro:
--
--   1. Trigger `trg_tareas_efectos_completada` (AFTER UPDATE OF completada):
--      al pasar a completada una tarea con `repeticion` y `vence_en`, crea la
--      siguiente instancia (misma antelación de `recordar_en`), y sincroniza el
--      árbol del proyecto (`arbol_nodos`) y el set del día (`set_diario_items`).
--      Al reabrir, devuelve el nodo a 'pendiente' y el ítem del set de 'hecho' a
--      'aceptado'. Al ser trigger, un UPDATE plano de la app también lo dispara:
--      no hay forma de "completar sin efectos".
--   2. Trigger `trg_tareas_olvidar` (AFTER DELETE): borra el recuerdo (RAG) de
--      la tarea destruida, para no dejar embeddings fantasma.
--   3. RPCs atómicas: completar_tarea, reabrir_tarea, eliminar_tarea,
--      restaurar_tarea, borrar_tarea_permanente, vaciar_papelera_tareas.
--
-- Paridad con Python: diaria +1 día, semanal +7, mensual +30, anual +365
-- (igual que `_avanzar_fecha`). Aditiva: solo crea funciones y triggers.

-- ── Avance de fecha según la repetición ─────────────────────────────────────
create or replace function public.tarea_avanzar_fecha(p_fecha timestamptz, p_repeticion text)
returns timestamptz
language sql
immutable
set search_path = public
as $$
  select case p_repeticion
    when 'diaria'  then p_fecha + interval '1 day'
    when 'semanal' then p_fecha + interval '7 days'
    when 'mensual' then p_fecha + interval '30 days'
    when 'anual'   then p_fecha + interval '365 days'
    else p_fecha
  end;
$$;

-- ── Efectos del toggle de `completada` ──────────────────────────────────────
-- SECURITY DEFINER: toca tablas de otras secciones (árbol, set del día) solo en
-- las filas enlazadas a ESTA tarea, sin depender de las políticas del rol que
-- hizo el UPDATE.
create or replace function public.tareas_efectos_completada()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.completada is not distinct from old.completada then
    return null;
  end if;

  if new.completada then
    if new.repeticion is not null and old.vence_en is not null then
      insert into public.tareas (
        titulo, prioridad, repeticion, vence_en, recordar_en,
        nota, categoria_id, curso_id, proyecto_id
      ) values (
        new.titulo, new.prioridad, new.repeticion,
        public.tarea_avanzar_fecha(old.vence_en, new.repeticion),
        case when new.recordar_en is not null
             then public.tarea_avanzar_fecha(new.recordar_en, new.repeticion) end,
        new.nota, new.categoria_id, new.curso_id, new.proyecto_id
      );
    end if;
    update public.arbol_nodos set estado = 'hecho' where tarea_id = new.id;
    update public.set_diario_items set estado = 'hecho' where tarea_id = new.id;
  else
    update public.arbol_nodos set estado = 'pendiente' where tarea_id = new.id;
    update public.set_diario_items set estado = 'aceptado'
      where tarea_id = new.id and estado = 'hecho';
  end if;
  return null;
end;
$$;

drop trigger if exists trg_tareas_efectos_completada on public.tareas;
create trigger trg_tareas_efectos_completada
  after update of completada on public.tareas
  for each row execute function public.tareas_efectos_completada();

-- ── Olvidar el recuerdo de una tarea destruida ─────────────────────────────
create or replace function public.tareas_olvidar_recuerdo()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  delete from public.recuerdos
   where fuente_tipo = 'tarea' and fuente_id = old.id::text;
  return null;
end;
$$;

drop trigger if exists trg_tareas_olvidar on public.tareas;
create trigger trg_tareas_olvidar
  after delete on public.tareas
  for each row execute function public.tareas_olvidar_recuerdo();

-- ── RPCs ────────────────────────────────────────────────────────────────────
-- Todas devuelven jsonb: { "tarea": <fila>, ...banderas }. Si la tarea no
-- existe lanzan error con código P0002 (no_data_found) y mensaje en español.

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
    raise exception 'Esa tarea ya no está en el hub.' using errcode = 'P0002';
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
    raise exception 'Esa tarea ya no está en el hub.' using errcode = 'P0002';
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
    raise exception 'Esa tarea ya no está en el hub.' using errcode = 'P0002';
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
    raise exception 'Esa tarea ya no está en el hub.' using errcode = 'P0002';
  end if;
  return jsonb_build_object('tarea', to_jsonb(t));
end;
$$;

-- Borrado DURO de UNA tarea, solo si está en la papelera (nunca una viva).
create or replace function public.borrar_tarea_permanente(p_id uuid)
returns boolean
language plpgsql
set search_path = public
as $$
begin
  delete from public.tareas where id = p_id and eliminado_en is not null;
  return found;
end;
$$;

-- Vacía la papelera de TAREAS (eventos y apuntes tienen la suya en su sección).
create or replace function public.vaciar_papelera_tareas()
returns integer
language plpgsql
set search_path = public
as $$
declare
  n integer;
begin
  delete from public.tareas where eliminado_en is not null;
  get diagnostics n = row_count;
  return n;
end;
$$;

-- Las funciones de trigger no se llaman por RPC.
revoke execute on function public.tareas_efectos_completada() from public, anon, authenticated;
revoke execute on function public.tareas_olvidar_recuerdo() from public, anon, authenticated;
