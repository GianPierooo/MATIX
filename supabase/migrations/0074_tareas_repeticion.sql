-- 0074 · Tareas repetidas sin desfase ni duplicados (auditoría 13-dic-2026)
--
-- Corrige tres huecos del trigger de 0053 (`tareas_efectos_completada`):
--
--   1. Mensual y anual sumaban 30 y 365 días: una tarea del 31 de enero
--      volvía el 2 de marzo, y una del día 15 se iba corriendo mes a mes.
--      Ahora se suma n meses / n años al MISMO ancla (vence_en original),
--      así el día del mes se mantiene (31 → 28/29 feb → 31 mar).
--   2. La siguiente se calculaba desde el vence_en viejo: una diaria
--      atrasada 10 días nacía 9 días atrasada. Ahora avanza hasta la primera
--      fecha que quede en el futuro (tope de 2000 pasos).
--   3. Completar y luego deshacer (reabrir) dejaba la copia creada: cada
--      ciclo sumaba una tarea repetida más. Ahora la copia guarda de qué
--      tarea salió (`generada_por`) y al reabrir se quita, solo si sigue
--      intacta (sin completar, sin borrar, sin subtareas hechas).
--
-- Además la copia hereda `nudges_silenciada` y las subtareas (sin marcar).
--
-- Aditiva: una columna nueva nullable, un índice y funciones reemplazadas.
-- El borrado del paso 3 solo toca la copia que este mismo trigger creó.

alter table public.tareas
  add column if not exists generada_por uuid
    references public.tareas(id) on delete set null;

create index if not exists idx_tareas_generada_por
  on public.tareas (generada_por) where generada_por is not null;

-- ── Avance n pasos desde un ancla (sin desfase) ────────────────────────────
create or replace function public.tarea_avanzar_n(
  p_ancla timestamptz, p_repeticion text, p_n int
) returns timestamptz
language sql
immutable
set search_path = public
as $$
  select case p_repeticion
    when 'diaria'  then p_ancla + make_interval(days => p_n)
    when 'semanal' then p_ancla + make_interval(days => 7 * p_n)
    -- En hora de Lima, para que el día del mes no salte al cruzar la
    -- medianoche UTC (una tarea a las 23:59 de Lima es el día siguiente UTC).
    when 'mensual' then ((p_ancla at time zone 'America/Lima')
                         + make_interval(months => p_n)) at time zone 'America/Lima'
    when 'anual'   then ((p_ancla at time zone 'America/Lima')
                         + make_interval(years => p_n)) at time zone 'America/Lima'
    else p_ancla
  end;
$$;

-- Compatibilidad: el avance de un paso sigue existiendo, ahora sin desfase.
create or replace function public.tarea_avanzar_fecha(p_fecha timestamptz, p_repeticion text)
returns timestamptz
language sql
immutable
set search_path = public
as $$
  select public.tarea_avanzar_n(p_fecha, p_repeticion, 1);
$$;

-- ── Efectos del toggle de `completada` ─────────────────────────────────────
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
begin
  if new.completada is not distinct from old.completada then
    return null;
  end if;

  if new.completada then
    if new.repeticion in ('diaria', 'semanal', 'mensual', 'anual')
       and old.vence_en is not null then
      v_siguiente := public.tarea_avanzar_n(old.vence_en, new.repeticion, v_n);
      while v_siguiente <= now() and v_n < 2000 loop
        v_n := v_n + 1;
        v_siguiente := public.tarea_avanzar_n(old.vence_en, new.repeticion, v_n);
      end loop;

      insert into public.tareas (
        titulo, prioridad, repeticion, vence_en, recordar_en,
        nota, categoria_id, curso_id, proyecto_id, nudges_silenciada,
        generada_por
      ) values (
        new.titulo, new.prioridad, new.repeticion,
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
