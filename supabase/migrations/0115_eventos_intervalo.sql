-- 0115 · Series con intervalo: "cada 2 semanas", "cada 3 meses" (CALENDARIO)
--
-- Hasta ahora una serie solo podía repetirse cada día, cada semana o cada
-- mes. Esta migración agrega `recurrencia_intervalo` (cada cuántos días,
-- semanas o meses; 1 = el comportamiento de siempre) y lo enseña a todo lo
-- que toca series en la base:
--   - validar_regla_evento: el intervalo va de 1 a 99;
--   - _evento_cambios_permitidos / _evento_guardar / _evento_insertar:
--     editar y partir una serie conservan el intervalo;
--   - _evento_cae: el motor de recurrencia de los recordatorios respeta el
--     intervalo (diaria: cada N días; semanal: cada N semanas contadas desde
--     el lunes de la semana del ancla; mensual: cada N meses).
-- Google Calendar lo recibe como INTERVAL en la RRULE (función
-- google-calendar).
--
-- Aditiva: columna nueva con default 1 (las series de hoy no cambian) y
-- funciones `create or replace` con la misma firma.

alter table public.eventos
  add column if not exists recurrencia_intervalo smallint not null default 1;

comment on column public.eventos.recurrencia_intervalo is
  'Cada cuántas unidades de recurrencia_freq se repite la serie (1 = cada día/semana/mes).';

-- ── Validación ───────────────────────────────────────────────────────────────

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
  if new.recurrencia_intervalo is null
     or new.recurrencia_intervalo < 1 or new.recurrencia_intervalo > 99 then
    raise exception 'La repetición va de cada 1 a cada 99.' using errcode = 'PT400';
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

-- ── Editar / partir series conservan el intervalo ───────────────────────────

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
     'recurrencia_hasta', 'recurrencia_conteo', 'recurrencia_intervalo'
   );
$$;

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
    recurrencia_conteo = n.recurrencia_conteo,
    recurrencia_intervalo = coalesce(n.recurrencia_intervalo, 1)
  where id = p_id
  returning * into r;
  return r;
end;
$$;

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
    recurrencia_fin_tipo, recurrencia_hasta, recurrencia_conteo,
    recurrencia_intervalo
  ) values (
    n.titulo, n.descripcion, n.inicia_en, n.termina_en, n.todo_el_dia,
    n.ubicacion, n.curso_id, n.proyecto_id, n.color, n.recordar_en,
    n.recordatorio_offset_min, n.transicion_min, n.recurrencia_freq,
    n.recurrencia_dias_semana, n.recurrencia_fin_tipo, n.recurrencia_hasta,
    n.recurrencia_conteo,
    case when n.recurrencia_freq is null then 1
         else coalesce(n.recurrencia_intervalo, 1) end
  )
  returning * into r;
  return r;
end;
$$;

-- ── Motor de recurrencia con intervalo ──────────────────────────────────────

-- ¿La regla (sin fin ni excepciones) cae en `f`? `ini` = día del ancla (Lima).
create or replace function public._evento_cae(e public.eventos, ini date, f date)
returns boolean
language sql
immutable
set search_path = public
as $$
  select case e.recurrencia_freq
    when 'diaria' then
      (f - ini) % greatest(coalesce(e.recurrencia_intervalo, 1), 1) = 0
    when 'semanal' then
      extract(isodow from f)::smallint = any(
        coalesce(nullif(e.recurrencia_dias_semana, '{}'::smallint[]),
                 array[extract(isodow from ini)::smallint]))
      and (((f - extract(isodow from f)::int)
            - (ini - extract(isodow from ini)::int)) / 7)
          % greatest(coalesce(e.recurrencia_intervalo, 1), 1) = 0
    when 'mensual' then
      extract(day from f) = extract(day from ini)
      and ((extract(year from f) - extract(year from ini)) * 12
           + extract(month from f) - extract(month from ini))::int
          % greatest(coalesce(e.recurrencia_intervalo, 1), 1) = 0
    else false
  end;
$$;
