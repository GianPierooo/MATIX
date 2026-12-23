-- 0123 · Tareas mensuales con su día del mes (23-dic-2026)
--
-- El trigger de 0074 avanza desde el último vencimiento: una tarea del 31 que
-- pasaba por febrero se quedaba en el 28 para siempre. Ahora la tarea puede
-- guardar qué día del mes le toca (`repeticion_dia`; 31 = el último día) y,
-- en un mes corto, cae el último día sin perder el suyo:
--   31 ene → 28/29 feb → 31 mar;  30 ene → 28/29 feb → 30 mar.
--
-- Sin ese dato (tareas de antes, o creadas por una app que no conoce la
-- columna) todo sigue igual que en 0074.
--
-- Aditiva: una columna nueva nullable, una función nueva y el trigger de
-- completar reemplazado. No cambia ni borra filas.

alter table public.tareas
  add column if not exists repeticion_dia smallint
    check (repeticion_dia between 1 and 31);

comment on column public.tareas.repeticion_dia is
  'Día del mes de una tarea mensual (31 = último día). NULL = el de vence_en.';

-- El día p_dia del mes de p_ancla más p_n meses, a la misma hora de Lima. Si
-- ese mes no llega a p_dia, su último día.
create or replace function public.tarea_dia_del_mes(
  p_ancla timestamptz, p_dia int, p_n int
) returns timestamptz
language sql
immutable
set search_path = public
as $$
  select (m.mes
          + make_interval(days => least(
              p_dia,
              extract(day from m.mes + interval '1 month' - interval '1 day')::int
            ) - 1)
          + m.hora) at time zone 'America/Lima'
    from (
      select date_trunc('month', l.f) + make_interval(months => p_n) as mes,
             l.f - date_trunc('day', l.f) as hora
        from (select p_ancla at time zone 'America/Lima' as f) l
    ) m;
$$;

-- ── Efectos del toggle de `completada` (igual que 0074 salvo el mensual) ───
create or replace function public.tareas_efectos_completada()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_n int := 1;
  v_siguiente timestamptz;
  v_nueva uuid;
  v_dia int;
begin
  if new.completada is not distinct from old.completada then
    return null;
  end if;

  if new.completada then
    if new.repeticion in ('diaria', 'semanal', 'mensual', 'anual')
       and old.vence_en is not null then
      v_dia := case when new.repeticion = 'mensual' then new.repeticion_dia end;
      if v_dia is not null then
        -- La semana de margen: si la movió unos días antes o después, no se
        -- repite la misma vez ni se salta la que sigue.
        v_n := 0;
        v_siguiente := public.tarea_dia_del_mes(old.vence_en, v_dia, v_n);
        while (v_siguiente <= now()
               or v_siguiente <= old.vence_en + interval '7 days')
              and v_n < 2000 loop
          v_n := v_n + 1;
          v_siguiente := public.tarea_dia_del_mes(old.vence_en, v_dia, v_n);
        end loop;
      else
        v_siguiente := public.tarea_avanzar_n(old.vence_en, new.repeticion, v_n);
        while v_siguiente <= now() and v_n < 2000 loop
          v_n := v_n + 1;
          v_siguiente := public.tarea_avanzar_n(old.vence_en, new.repeticion, v_n);
        end loop;
      end if;

      insert into public.tareas (
        titulo, prioridad, repeticion, repeticion_dia, vence_en, recordar_en,
        nota, categoria_id, curso_id, proyecto_id, nudges_silenciada,
        generada_por
      ) values (
        new.titulo, new.prioridad, new.repeticion, v_dia,
        v_siguiente,
        -- Misma antelación del recordatorio respecto al vencimiento.
        case when new.recordar_en is not null
             then v_siguiente - (old.vence_en - new.recordar_en) end,
        new.nota, new.categoria_id, new.curso_id, new.proyecto_id,
        coalesce(new.nudges_silenciada, false),
        new.id
      ) returning id into v_nueva;

      insert into public.subtareas (tarea_id, titulo, completada, orden)
        select v_nueva, s.titulo, false, s.orden
          from public.subtareas s
         where s.tarea_id = new.id;
    end if;
    update public.arbol_nodos set estado = 'hecho' where tarea_id = new.id;
    update public.set_diario_items set estado = 'hecho' where tarea_id = new.id;
  else
    -- Deshacer un "completar": quita la copia que se creó, si sigue intacta.
    delete from public.tareas t
     where t.generada_por = new.id
       and t.completada = false
       and t.eliminado_en is null
       and not exists (
         select 1 from public.subtareas s
          where s.tarea_id = t.id and s.completada
       );
    update public.arbol_nodos set estado = 'pendiente' where tarea_id = new.id;
    update public.set_diario_items set estado = 'aceptado'
      where tarea_id = new.id and estado = 'hecho';
  end if;
  return null;
end;
$$;
