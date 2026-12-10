-- 0066 · Árbol de fases editable sin IA (Plan_Sin_Servidor, Fase 4)
--
-- Antes el árbol (`arbol_nodos`) solo lo armaba la IA. Ahora Gian lo arma a
-- mano o desde una plantilla por tipo de proyecto, y lo edita desde la app.
-- Lo que debe ser atómico vive aquí:
--
--   1. `arbol_aplicar_plantilla(proyecto, fases)`: inserta fases y pasos de una
--      vez, DESPUÉS de lo que ya hubiera (no pisa nada).
--      fases = [{"titulo": "...", "pasos": ["...", ...]}, ...]
--   2. `arbol_agregar_nodo(proyecto, parent, titulo)`: agrega una fase
--      (parent null) o un paso al final de sus hermanos.
--   3. `arbol_mover_nodo(nodo, delta)`: sube (-1) o baja (+1) un nodo entre sus
--      hermanos; normaliza `orden` a 0..n-1.
--   4. Trigger: cualquier cambio en el árbol cuenta como actividad del proyecto
--      (`ultima_actividad_en`, que alimenta "en riesgo").
--
-- Renombrar, cambiar estado y borrar son UPDATE/DELETE planos (RLS de 0051).
-- Aditiva: solo crea funciones y un trigger.

create or replace function public.arbol_aplicar_plantilla(p_proyecto uuid, p_fases jsonb)
returns int
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_base int;
  v_fase jsonb;
  v_paso jsonb;
  v_fase_id uuid;
  v_i int := 0;
  v_j int;
  v_n int := 0;
begin
  if not exists (select 1 from public.proyectos where id = p_proyecto) then
    raise exception 'Ese proyecto ya no está en el hub.'
      using errcode = 'P0001', hint = 'no_existe';
  end if;
  if jsonb_typeof(p_fases) is distinct from 'array' then
    raise exception 'La plantilla no trae fases.' using errcode = 'P0001', hint = 'validacion';
  end if;

  select coalesce(max(orden) + 1, 0) into v_base
    from public.arbol_nodos where proyecto_id = p_proyecto and parent_id is null;

  for v_fase in select * from jsonb_array_elements(p_fases) loop
    if coalesce(btrim(v_fase->>'titulo'), '') = '' then
      continue;
    end if;
    insert into public.arbol_nodos (proyecto_id, parent_id, titulo, orden, granularidad)
    values (p_proyecto, null, btrim(v_fase->>'titulo'), v_base + v_i,
            case when jsonb_array_length(coalesce(v_fase->'pasos', '[]'::jsonb)) > 0
                 then 'fino' else 'grueso' end)
    returning id into v_fase_id;
    v_i := v_i + 1;
    v_n := v_n + 1;
    v_j := 0;
    for v_paso in select * from jsonb_array_elements(coalesce(v_fase->'pasos', '[]'::jsonb)) loop
      if coalesce(btrim(v_paso #>> '{}'), '') = '' then
        continue;
      end if;
      insert into public.arbol_nodos (proyecto_id, parent_id, titulo, orden, granularidad)
      values (p_proyecto, v_fase_id, btrim(v_paso #>> '{}'), v_j, 'fino');
      v_j := v_j + 1;
      v_n := v_n + 1;
    end loop;
  end loop;
  return v_n;
end;
$$;

create or replace function public.arbol_agregar_nodo(p_proyecto uuid, p_parent uuid, p_titulo text)
returns public.arbol_nodos
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_orden int;
  v_fila public.arbol_nodos;
begin
  if coalesce(btrim(p_titulo), '') = '' then
    raise exception 'Ponle un nombre.' using errcode = 'P0001', hint = 'validacion';
  end if;
  if p_parent is not null and not exists (
       select 1 from public.arbol_nodos where id = p_parent and proyecto_id = p_proyecto) then
    raise exception 'Esa fase ya no está en el plan.' using errcode = 'P0001', hint = 'no_existe';
  end if;
  select coalesce(max(orden) + 1, 0) into v_orden
    from public.arbol_nodos
   where proyecto_id = p_proyecto and parent_id is not distinct from p_parent;
  insert into public.arbol_nodos (proyecto_id, parent_id, titulo, orden, granularidad)
  values (p_proyecto, p_parent, btrim(p_titulo), v_orden, 'fino')
  returning * into v_fila;
  -- Una fase que recibe su primer paso deja de estar "por desglosar".
  if p_parent is not null then
    update public.arbol_nodos set granularidad = 'fino'
     where id = p_parent and granularidad <> 'fino';
  end if;
  return v_fila;
end;
$$;

create or replace function public.arbol_mover_nodo(p_nodo uuid, p_delta int)
returns void
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_nodo public.arbol_nodos;
  v_ids uuid[];
  v_pos int;
  v_dest int;
  v_tmp uuid;
begin
  select * into v_nodo from public.arbol_nodos where id = p_nodo;
  if not found then
    raise exception 'Ese paso ya no está en el plan.' using errcode = 'P0001', hint = 'no_existe';
  end if;
  select array_agg(id order by orden, creado_en) into v_ids
    from public.arbol_nodos
   where proyecto_id = v_nodo.proyecto_id
     and parent_id is not distinct from v_nodo.parent_id;
  v_pos := array_position(v_ids, p_nodo);
  v_dest := greatest(1, least(array_length(v_ids, 1), v_pos + sign(p_delta)::int));
  if v_dest <> v_pos then
    v_tmp := v_ids[v_dest];
    v_ids[v_dest] := p_nodo;
    v_ids[v_pos] := v_tmp;
  end if;
  update public.arbol_nodos n
     set orden = x.i - 1
    from unnest(v_ids) with ordinality as x(id, i)
   where n.id = x.id and n.orden is distinct from x.i - 1;
end;
$$;

grant execute on function public.arbol_aplicar_plantilla(uuid, jsonb) to anon, authenticated;
grant execute on function public.arbol_agregar_nodo(uuid, uuid, text) to anon, authenticated;
grant execute on function public.arbol_mover_nodo(uuid, int) to anon, authenticated;

-- Cualquier cambio en el árbol cuenta como actividad del proyecto. Por
-- sentencia (no por fila) para que aplicar una plantilla toque el proyecto una
-- sola vez. El trigger de reglas (0054) pone `ultima_actividad_en = now()`.
create or replace function public.arbol_tocar_proyecto()
returns trigger
language plpgsql
security invoker
set search_path = public
as $$
begin
  update public.proyectos p
     set ultima_actividad_en = now()
   where p.id in (select distinct proyecto_id from cambiados);
  return null;
end;
$$;

drop trigger if exists trg_arbol_tocar_proyecto_ins on public.arbol_nodos;
create trigger trg_arbol_tocar_proyecto_ins
  after insert on public.arbol_nodos
  referencing new table as cambiados
  for each statement execute function public.arbol_tocar_proyecto();

drop trigger if exists trg_arbol_tocar_proyecto_upd on public.arbol_nodos;
create trigger trg_arbol_tocar_proyecto_upd
  after update on public.arbol_nodos
  referencing new table as cambiados
  for each statement execute function public.arbol_tocar_proyecto();

drop trigger if exists trg_arbol_tocar_proyecto_del on public.arbol_nodos;
create trigger trg_arbol_tocar_proyecto_del
  after delete on public.arbol_nodos
  referencing old table as cambiados
  for each statement execute function public.arbol_tocar_proyecto();
