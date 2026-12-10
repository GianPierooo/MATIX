-- 0063 · Calendario sin cerebro (Plan_Sin_Servidor, Fase 2)
--
-- Porta a Postgres la lógica de `cerebro/app/comandos/eventos.py` y de
-- `push/asistencia/accion`, para que la app hable directo con Supabase:
--
--   validar_regla_evento (trigger)  valida la regla de recurrencia en TODA
--                                   escritura (también los insert directos).
--   editar_evento(id, cambios, alcance, fecha)
--   eliminar_evento(id, alcance, fecha)          (borrado suave → papelera)
--   restaurar_evento(id)
--   marcar_asistencia_evento(id, accion)
--
-- Alcances para series recurrentes (estilo Google Calendar):
--   toda_serie     edita/borra la regla entera (y los eventos sueltos).
--   solo_esta      agrega la fecha a recurrencia_excepciones; al editar crea
--                  un evento ÚNICO con los cambios para ese día.
--   esta_y_futuras corta la serie el día anterior (recurrencia_hasta) y, al
--                  editar, nace una serie nueva desde esa fecha.
--
-- Listar, crear y borrar definitivo van directo a la tabla (ya abierta a anon
-- en 0051). Errores: 'PT400' (validación) y 'PT404' (no existe) → PostgREST
-- responde 400/404 con el mensaje en español.
--
-- Aditiva: solo crea funciones y un trigger (create or replace / if exists).

-- ── Validación de la regla (trigger) ─────────────────────────────────────────

create or replace function public.validar_regla_evento()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  d smallint;
begin
  if new.recurrencia_freq is null then
    return new;
  end if;
  if new.recurrencia_freq not in ('diaria', 'semanal', 'mensual') then
    raise exception 'La repetición «%» no existe (usa diaria, semanal o mensual).',
      new.recurrencia_freq using errcode = 'PT400';
  end if;
  if new.recurrencia_fin_tipo is not null
     and new.recurrencia_fin_tipo not in ('nunca', 'hasta', 'conteo') then
    raise exception 'El fin de la repetición «%» no existe.',
      new.recurrencia_fin_tipo using errcode = 'PT400';
  end if;
  if new.recurrencia_fin_tipo = 'hasta' and new.recurrencia_hasta is null then
    raise exception 'Dime hasta qué fecha se repite.' using errcode = 'PT400';
  end if;
  if new.recurrencia_fin_tipo = 'conteo'
     and coalesce(new.recurrencia_conteo, 0) < 1 then
    raise exception 'Dime cuántas veces se repite.' using errcode = 'PT400';
  end if;
  if new.recurrencia_dias_semana is not null then
    foreach d in array new.recurrencia_dias_semana loop
      if d < 1 or d > 7 then
        raise exception 'Los días de la semana van de 1 (lunes) a 7 (domingo).'
          using errcode = 'PT400';
      end if;
    end loop;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_eventos_validar_regla on public.eventos;
create trigger trg_eventos_validar_regla
  before insert or update on public.eventos
  for each row execute function public.validar_regla_evento();

-- ── Helpers ──────────────────────────────────────────────────────────────────

-- Solo las claves que la app puede cambiar al editar (nada de id, origen,
-- metadatos de Google, papelera ni excepciones).
create or replace function public._evento_cambios_permitidos(p jsonb)
returns jsonb
language sql
immutable
set search_path = public
as $$
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb)
    from jsonb_each(coalesce(p, '{}'::jsonb))
   where key in (
     'titulo', 'descripcion', 'inicia_en', 'termina_en', 'todo_el_dia',
     'ubicacion', 'curso_id', 'proyecto_id', 'color', 'recordar_en',
     'recordatorio_offset_min', 'transicion_min',
     'recurrencia_freq', 'recurrencia_dias_semana', 'recurrencia_fin_tipo',
     'recurrencia_hasta', 'recurrencia_conteo'
   );
$$;

-- Fecha (en Lima) de la primera ocurrencia de la serie.
create or replace function public._evento_ancla(e public.eventos)
returns date
language sql
immutable
set search_path = public
as $$
  select (e.inicia_en at time zone 'America/Lima')::date;
$$;

-- Escribe en la fila `p_id` todos los campos editables de `n`.
create or replace function public._evento_guardar(p_id uuid, n public.eventos)
returns public.eventos
language plpgsql
set search_path = public
as $$
declare
  r public.eventos;
begin
  update public.eventos set
    titulo = n.titulo,
    descripcion = n.descripcion,
    inicia_en = n.inicia_en,
    termina_en = n.termina_en,
    todo_el_dia = n.todo_el_dia,
    ubicacion = n.ubicacion,
    curso_id = n.curso_id,
    proyecto_id = n.proyecto_id,
    color = n.color,
    recordar_en = n.recordar_en,
    recordatorio_offset_min = n.recordatorio_offset_min,
    transicion_min = n.transicion_min,
    recurrencia_freq = n.recurrencia_freq,
    recurrencia_dias_semana = n.recurrencia_dias_semana,
    recurrencia_fin_tipo = n.recurrencia_fin_tipo,
    recurrencia_hasta = n.recurrencia_hasta,
    recurrencia_conteo = n.recurrencia_conteo
  where id = p_id
  returning * into r;
  return r;
end;
$$;

-- Inserta una fila nueva clonando los campos de `n` (con id nuevo).
create or replace function public._evento_insertar(n public.eventos)
returns public.eventos
language plpgsql
set search_path = public
as $$
declare
  r public.eventos;
begin
  insert into public.eventos (
    titulo, descripcion, inicia_en, termina_en, todo_el_dia, ubicacion,
    curso_id, proyecto_id, color, recordar_en, recordatorio_offset_min,
    transicion_min, recurrencia_freq, recurrencia_dias_semana,
    recurrencia_fin_tipo, recurrencia_hasta, recurrencia_conteo
  ) values (
    n.titulo, n.descripcion, n.inicia_en, n.termina_en, n.todo_el_dia,
    n.ubicacion, n.curso_id, n.proyecto_id, n.color, n.recordar_en,
    n.recordatorio_offset_min, n.transicion_min, n.recurrencia_freq,
    n.recurrencia_dias_semana, n.recurrencia_fin_tipo, n.recurrencia_hasta,
    n.recurrencia_conteo
  )
  returning * into r;
  return r;
end;
$$;

create or replace function public._evento_validar_alcance(
  p_alcance text, p_fecha date, e public.eventos
) returns void
language plpgsql
set search_path = public
as $$
begin
  if p_alcance not in ('toda_serie', 'solo_esta', 'esta_y_futuras') then
    raise exception 'El alcance «%» no existe (usa toda_serie, solo_esta o esta_y_futuras).',
      p_alcance using errcode = 'PT400';
  end if;
  if p_alcance = 'toda_serie' or e.recurrencia_freq is null then
    return;
  end if;
  if p_fecha is null then
    raise exception 'Para tocar una sola fecha de la serie dime cuál es.'
      using errcode = 'PT400';
  end if;
  if e.origen = 'google' then
    raise exception 'Por ahora solo puedo cambiar TODA la serie de un evento de Google.'
      using errcode = 'PT400';
  end if;
end;
$$;

-- ── editar_evento ────────────────────────────────────────────────────────────

create or replace function public.editar_evento(
  p_id uuid,
  p_cambios jsonb,
  p_alcance text default 'toda_serie',
  p_fecha date default null
) returns jsonb
language plpgsql
set search_path = public
as $$
declare
  actual public.eventos;
  n public.eventos;
  r public.eventos;
  cambios jsonb := public._evento_cambios_permitidos(p_cambios);
  cambios_sin_regla jsonb;
  dias int;
  desplaz interval;
  alcance text := coalesce(p_alcance, 'toda_serie');
begin
  select * into actual from public.eventos where id = p_id for update;
  if not found then
    raise exception 'Ese evento ya no está en el hub.' using errcode = 'PT404';
  end if;
  if cambios = '{}'::jsonb then
    raise exception 'No me pasaste qué cambiar del evento.' using errcode = 'PT400';
  end if;
  perform public._evento_validar_alcance(alcance, p_fecha, actual);

  -- Serie entera o evento suelto: se aplica tal cual.
  if alcance = 'toda_serie' or actual.recurrencia_freq is null then
    n := jsonb_populate_record(actual, cambios);
    r := public._evento_guardar(p_id, n);
    return jsonb_build_object('evento', to_jsonb(r), 'alcance', 'toda_serie');
  end if;

  dias := p_fecha - public._evento_ancla(actual);
  desplaz := make_interval(days => dias);

  if alcance = 'solo_esta' then
    -- Saca la fecha de la serie…
    update public.eventos
       set recurrencia_excepciones = (
             select array_agg(distinct x order by x)
               from unnest(coalesce(recurrencia_excepciones, '{}'::date[])
                           || p_fecha) as x)
     where id = p_id;
    -- …y crea un evento ÚNICO para ese día con los cambios.
    n := actual;
    n.inicia_en := actual.inicia_en + desplaz;
    n.termina_en := actual.termina_en + desplaz;
    n.recordar_en := actual.recordar_en + desplaz;
    n.recurrencia_freq := null;
    n.recurrencia_dias_semana := null;
    n.recurrencia_fin_tipo := null;
    n.recurrencia_hasta := null;
    n.recurrencia_conteo := null;
    cambios_sin_regla := (
      select coalesce(jsonb_object_agg(key, value), '{}'::jsonb)
        from jsonb_each(cambios) where key not like 'recurrencia%');
    n := jsonb_populate_record(n, cambios_sin_regla);
    r := public._evento_insertar(n);
    return jsonb_build_object('evento', to_jsonb(r), 'alcance', 'solo_esta');
  end if;

  -- esta_y_futuras
  if p_fecha <= public._evento_ancla(actual) then
    -- Desde el inicio = toda la serie; no hace falta partirla.
    n := jsonb_populate_record(actual, cambios);
    r := public._evento_guardar(p_id, n);
    return jsonb_build_object('evento', to_jsonb(r), 'alcance', 'toda_serie');
  end if;
  update public.eventos
     set recurrencia_fin_tipo = 'hasta',
         recurrencia_hasta = p_fecha - 1,
         recurrencia_conteo = null
   where id = p_id;
  n := actual;
  n.inicia_en := actual.inicia_en + desplaz;
  n.termina_en := actual.termina_en + desplaz;
  n.recordar_en := actual.recordar_en + desplaz;
  n := jsonb_populate_record(n, cambios);
  r := public._evento_insertar(n);
  return jsonb_build_object('evento', to_jsonb(r), 'alcance', 'esta_y_futuras');
end;
$$;

-- ── eliminar_evento (borrado suave) ─────────────────────────────────────────

create or replace function public.eliminar_evento(
  p_id uuid,
  p_alcance text default 'toda_serie',
  p_fecha date default null
) returns jsonb
language plpgsql
set search_path = public
as $$
declare
  actual public.eventos;
  r public.eventos;
  alcance text := coalesce(p_alcance, 'toda_serie');
begin
  select * into actual from public.eventos where id = p_id for update;
  if not found then
    raise exception 'Ese evento ya no está en el hub.' using errcode = 'PT404';
  end if;
  perform public._evento_validar_alcance(alcance, p_fecha, actual);

  if alcance = 'toda_serie' or actual.recurrencia_freq is null
     or (alcance = 'esta_y_futuras' and p_fecha <= public._evento_ancla(actual)) then
    update public.eventos
       set eliminado_en = coalesce(eliminado_en, now())
     where id = p_id
    returning * into r;
    return jsonb_build_object('evento', to_jsonb(r), 'alcance', 'toda_serie');
  end if;

  if alcance = 'solo_esta' then
    update public.eventos
       set recurrencia_excepciones = (
             select array_agg(distinct x order by x)
               from unnest(coalesce(recurrencia_excepciones, '{}'::date[])
                           || p_fecha) as x)
     where id = p_id
    returning * into r;
    return jsonb_build_object('evento', to_jsonb(r), 'alcance', 'solo_esta');
  end if;

  update public.eventos
     set recurrencia_fin_tipo = 'hasta',
         recurrencia_hasta = p_fecha - 1,
         recurrencia_conteo = null
   where id = p_id
  returning * into r;
  return jsonb_build_object('evento', to_jsonb(r), 'alcance', 'esta_y_futuras');
end;
$$;

-- ── restaurar_evento ─────────────────────────────────────────────────────────

-- Limpia también los metadatos de Google (allá ya se borró cuando fue a la
-- papelera); el próximo sync lo vuelve a subir.
create or replace function public.restaurar_evento(p_id uuid)
returns jsonb
language plpgsql
set search_path = public
as $$
declare
  r public.eventos;
begin
  update public.eventos
     set eliminado_en = null,
         external_id = null,
         external_account = null,
         google_updated_at = null
   where id = p_id
  returning * into r;
  if not found then
    raise exception 'Ese evento ya no está en el hub.' using errcode = 'PT404';
  end if;
  return to_jsonb(r);
end;
$$;

-- ── marcar_asistencia_evento ─────────────────────────────────────────────────

-- Respuesta a "¿Fuiste a X?". Idempotente. 'reprogramar' = no fue y lo
-- reacomoda él (no movemos a ciegas un evento con ubicación).
create or replace function public.marcar_asistencia_evento(
  p_id uuid, p_accion text
) returns jsonb
language plpgsql
set search_path = public
as $$
declare
  valor text;
  accion text := lower(trim(coalesce(p_accion, '')));
begin
  valor := case accion
    when 'si_fui' then 'asistio'
    when 'no_fui' then 'no_asistio'
    when 'reprogramar' then 'no_asistio'
  end;
  if valor is null then
    raise exception 'Acción desconocida: %', p_accion using errcode = 'PT400';
  end if;
  update public.eventos
     set asistencia = valor,
         asistencia_preguntada_en = now()
   where id = p_id;
  if not found then
    raise exception 'Ese evento ya no está en el hub.' using errcode = 'PT404';
  end if;
  return jsonb_build_object('ok', true, 'accion', accion, 'asistencia', valor,
                            'reprogramar', accion = 'reprogramar');
end;
$$;

-- ── Permisos (receta de docs/Guia_Repos_Supabase.md) ─────────────────────────

-- Los helpers `_evento_*` quedan ejecutables: las RPC son security invoker
-- (corren como anon) y solo hacen lo que anon ya puede hacer en la tabla.
grant execute on function public.editar_evento(uuid, jsonb, text, date) to anon, authenticated;
grant execute on function public.eliminar_evento(uuid, text, date) to anon, authenticated;
grant execute on function public.restaurar_evento(uuid) to anon, authenticated;
grant execute on function public.marcar_asistencia_evento(uuid, text) to anon, authenticated;
