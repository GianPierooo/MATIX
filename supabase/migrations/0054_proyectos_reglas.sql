-- 0054 · Proyectos sin cerebro (Plan_Sin_Servidor, Fase 4)
--
-- Lleva a la base las reglas de proyectos que vivían en Python
-- (cerebro/app/comandos/proyectos.py), para que valgan igual con un INSERT o
-- UPDATE plano de la app, del agente PC o de cualquier cliente futuro:
--
--   1. Tope de 3 proyectos de TRABAJO activos (es_skill = false). Crear uno
--      activo o reactivar uno cuando ya hay 3 falla con un mensaje legible.
--      Las skills no cuentan (su tope de 2 es BLANDO: solo aviso, en la app).
--   2. Prioridad única entre los activos (1, 2, 3...).
--   3. `inactivo_desde`: se fija al salir de 'activo', se limpia al volver.
--   4. `ultima_actividad_en = now()` en cada cambio (alimenta "en riesgo").
--   5. Acción siguiente coherente: la tarea debe existir y no pertenecer a
--      OTRO proyecto; si está libre, se vincula al proyecto (AFTER).
--
-- Errores: `raise exception` con el mensaje para el usuario y un `hint` con
-- el código estable (tope_proyectos, prioridad_ocupada, tarea_no_existe,
-- conflicto) para que la app distinga casos sin parsear texto.
--
-- Aditiva: solo crea funciones y triggers. No toca filas existentes (hoy hay
-- 3 activos de trabajo: justo el tope, así que no hay nada fuera de regla).

create or replace function public.proyectos_reglas()
returns trigger
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_activos int;
  v_dueno uuid;
  v_paso_a_activo boolean;
begin
  v_paso_a_activo := new.estado = 'activo'
    and (tg_op = 'INSERT' or old.estado is distinct from 'activo'
         or old.es_skill is distinct from new.es_skill);

  -- Serializa los cambios de estado/prioridad: dos inserciones simultáneas no
  -- pueden colarse las dos por debajo del tope.
  if new.estado = 'activo' then
    perform pg_advisory_xact_lock(hashtext('matix.proyectos.activos'));
  end if;

  -- 1. Tope duro de 3 activos de trabajo.
  if v_paso_a_activo and not coalesce(new.es_skill, false) then
    select count(*) into v_activos
      from public.proyectos
     where estado = 'activo'
       and not coalesce(es_skill, false)
       and id <> new.id;
    if v_activos >= 3 then
      raise exception 'Ya tienes 3 proyectos activos: aparca o termina uno primero.'
        using errcode = 'P0001', hint = 'tope_proyectos';
    end if;
  end if;

  -- 2. Prioridad única entre activos (solo si cambia algo que la afecte).
  if new.estado = 'activo' and new.prioridad is not null
     and (tg_op = 'INSERT' or v_paso_a_activo
          or old.prioridad is distinct from new.prioridad) then
    if exists (select 1 from public.proyectos
                where estado = 'activo' and prioridad = new.prioridad
                  and id <> new.id) then
      raise exception 'Ya tienes un proyecto activo con el número %. Elige otro o libera ese primero.',
        new.prioridad
        using errcode = 'P0001', hint = 'prioridad_ocupada';
    end if;
  end if;

  -- 3. inactivo_desde según el estado.
  if tg_op = 'INSERT' then
    new.inactivo_desde := case when new.estado = 'activo' then null
                               else coalesce(new.inactivo_desde, now()) end;
  elsif new.estado is distinct from old.estado then
    new.inactivo_desde := case when new.estado = 'activo' then null else now() end;
  end if;

  -- 4. Cualquier cambio cuenta como actividad.
  new.ultima_actividad_en := now();

  -- 5. Acción siguiente: debe existir y no ser de otro proyecto.
  if new.tarea_siguiente_id is not null
     and (tg_op = 'INSERT' or old.tarea_siguiente_id is distinct from new.tarea_siguiente_id) then
    select proyecto_id into v_dueno from public.tareas where id = new.tarea_siguiente_id;
    if not found then
      raise exception 'Esa tarea ya no está en el hub.'
        using errcode = 'P0001', hint = 'tarea_no_existe';
    end if;
    if v_dueno is not null and v_dueno <> new.id then
      raise exception 'Esa tarea ya pertenece a otro proyecto: muévela primero o elige otra.'
        using errcode = 'P0001', hint = 'conflicto';
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_proyectos_reglas on public.proyectos;
create trigger trg_proyectos_reglas
  before insert or update on public.proyectos
  for each row execute function public.proyectos_reglas();

-- Vincula la tarea libre que se eligió como acción siguiente al proyecto.
create or replace function public.proyectos_vincular_accion()
returns trigger
language plpgsql
security invoker
set search_path = public
as $$
begin
  if new.tarea_siguiente_id is not null
     and (tg_op = 'INSERT' or old.tarea_siguiente_id is distinct from new.tarea_siguiente_id) then
    update public.tareas
       set proyecto_id = new.id
     where id = new.tarea_siguiente_id
       and proyecto_id is null;
  end if;
  return null;
end;
$$;

drop trigger if exists trg_proyectos_vincular_accion on public.proyectos;
create trigger trg_proyectos_vincular_accion
  after insert or update of tarea_siguiente_id on public.proyectos
  for each row execute function public.proyectos_vincular_accion();
