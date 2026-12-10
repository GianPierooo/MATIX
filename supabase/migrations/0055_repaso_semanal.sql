-- 0055 · Repaso semanal sin cerebro (Plan_Sin_Servidor, Fase 4)
--
-- Port determinista de `cerebro/app/briefing/repaso_semanal.py`: los DATOS de
-- la semana (últimos 7 días incluyendo hoy, en America/Lima). El resumen y los
-- focos ya no los redacta un LLM: los arma la app con plantillas a partir de
-- estos datos (mismo texto que el `_fallback` del Python).
--
-- Devuelve jsonb:
--   semana_desde, semana_hasta  (fechas Lima, 'YYYY-MM-DD')
--   completadas                 tareas cerradas en la ventana
--   vencidas                    [{id, titulo, contexto, vence_en}] (máx. 15,
--                               las más antiguas primero; contexto = proyecto
--                               o curso)
--   eventos                     eventos que empezaron en la ventana
--   apuntes_nuevos              apuntes creados en la ventana
--   proyectos_en_riesgo         nombres de proyectos activos con 3+ días sin
--                               actividad
--
-- Aditiva: solo crea la función.

create or replace function public.repaso_semanal()
returns jsonb
language sql
stable
security invoker
set search_path = public
as $$
  with lim as (
    select (now() at time zone 'America/Lima')::date as hoy,
           (now() at time zone 'America/Lima')::date - 6 as desde
  ),
  venc as (
    select t.id, t.titulo, t.vence_en,
           coalesce(p.nombre, c.nombre) as contexto
      from public.tareas t
      left join public.proyectos p on p.id = t.proyecto_id
      left join public.cursos c on c.id = t.curso_id
      cross join lim
     where t.eliminado_en is null
       and not t.completada
       and t.vence_en is not null
       and (t.vence_en at time zone 'America/Lima')::date < lim.hoy
     order by t.vence_en
     limit 15
  )
  select jsonb_build_object(
    'semana_desde', (select desde from lim)::text,
    'semana_hasta', (select hoy from lim)::text,
    'completadas', (
      select count(*) from public.tareas t, lim
       where t.eliminado_en is null and t.completada
         and (t.completada_en at time zone 'America/Lima')::date between lim.desde and lim.hoy),
    'vencidas', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', v.id, 'titulo', v.titulo, 'contexto', v.contexto,
               'vence_en', v.vence_en) order by v.vence_en)
        from venc v), '[]'::jsonb),
    'eventos', (
      select count(*) from public.eventos e, lim
       where e.eliminado_en is null
         and (e.inicia_en at time zone 'America/Lima')::date between lim.desde and lim.hoy),
    'apuntes_nuevos', (
      select count(*) from public.apuntes a, lim
       where a.eliminado_en is null
         and (a.creado_en at time zone 'America/Lima')::date between lim.desde and lim.hoy),
    'proyectos_en_riesgo', coalesce((
      select jsonb_agg(p.nombre order by p.ultima_actividad_en)
        from public.proyectos p
       where p.estado = 'activo'
         and p.ultima_actividad_en <= now() - interval '3 days'), '[]'::jsonb)
  );
$$;

grant execute on function public.repaso_semanal() to anon, authenticated;
