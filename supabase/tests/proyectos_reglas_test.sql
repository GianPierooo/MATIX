-- Tests SQL de las reglas de proyectos (0054). Corre contra la BD real SIN
-- dejar rastro: todo vive en un DO block que termina lanzando 'TESTS_OK', y la
-- excepción revierte cada fila creada.
--
--   uso:  bash tools/test-sql.sh supabase/tests/proyectos_reglas_test.sql
do $$
declare
  v_a uuid; v_b uuid; v_c uuid; v_d uuid; v_skill uuid; v_otro uuid;
  v_t uuid; v_t2 uuid;
  v_fallo text;
  v_hint text;
  v_p public.proyectos;
begin
  -- Todo corre como `anon`, igual que la app (sin login).
  set local role anon;

  -- Estado limpio: aparca los activos reales (se revierte al final).
  update public.proyectos set estado = 'aparcado' where estado = 'activo';

  insert into public.proyectos (nombre, estado, prioridad) values ('__t_a', 'activo', 1) returning id into v_a;
  insert into public.proyectos (nombre, estado, prioridad) values ('__t_b', 'activo', 2) returning id into v_b;
  insert into public.proyectos (nombre, estado) values ('__t_c', 'activo') returning id into v_c;

  -- 1. El cuarto activo de trabajo se bloquea.
  v_hint := null;
  begin
    insert into public.proyectos (nombre, estado) values ('__t_d', 'activo');
  exception when others then
    get stacked diagnostics v_hint = pg_exception_hint;
  end;
  assert v_hint = 'tope_proyectos', format('1: esperaba tope_proyectos, vino %s', v_hint);

  -- 2. Creado aparcado sí entra; reactivarlo choca con el tope.
  insert into public.proyectos (nombre, estado) values ('__t_d', 'aparcado') returning * into v_p;
  v_d := v_p.id;
  assert v_p.inactivo_desde is not null, '2: aparcado sin inactivo_desde';
  v_hint := null;
  begin
    update public.proyectos set estado = 'activo' where id = v_d;
  exception when others then
    get stacked diagnostics v_hint = pg_exception_hint;
  end;
  assert v_hint = 'tope_proyectos', format('2: reactivar debía chocar, vino %s', v_hint);

  -- 3. Una skill activa NO cuenta para el tope.
  insert into public.proyectos (nombre, estado, es_skill) values ('__t_skill', 'activo', true) returning id into v_skill;

  -- 4. Aparcar uno libera el cupo y limpia/fija inactivo_desde.
  update public.proyectos set estado = 'aparcado' where id = v_c returning * into v_p;
  assert v_p.inactivo_desde is not null, '4: aparcar no fijó inactivo_desde';
  update public.proyectos set estado = 'activo' where id = v_d returning * into v_p;
  assert v_p.inactivo_desde is null, '4: reactivar no limpió inactivo_desde';

  -- 5. Convertir una skill activa en proyecto de trabajo también cuenta.
  v_hint := null;
  begin
    update public.proyectos set es_skill = false where id = v_skill;
  exception when others then
    get stacked diagnostics v_hint = pg_exception_hint;
  end;
  assert v_hint = 'tope_proyectos', format('5: skill->trabajo debía chocar, vino %s', v_hint);

  -- 6. Prioridad única entre activos.
  v_hint := null;
  begin
    update public.proyectos set prioridad = 1 where id = v_b;
  exception when others then
    get stacked diagnostics v_hint = pg_exception_hint;
  end;
  assert v_hint = 'prioridad_ocupada', format('6: esperaba prioridad_ocupada, vino %s', v_hint);
  -- Un aparcado puede repetir número (no compite).
  update public.proyectos set prioridad = 1 where id = v_c;

  -- 7. Editar otro campo con 3 activos no dispara el tope.
  update public.proyectos set nombre = '__t_a2' where id = v_a;

  -- 8. Acción siguiente: tarea libre se vincula al proyecto.
  insert into public.tareas (titulo) values ('__t_tarea') returning id into v_t;
  update public.proyectos set tarea_siguiente_id = v_t where id = v_a;
  assert (select proyecto_id from public.tareas where id = v_t) = v_a, '8: no vinculó la tarea';

  -- 9. Tarea de OTRO proyecto se rechaza.
  v_hint := null;
  begin
    update public.proyectos set tarea_siguiente_id = v_t where id = v_b;
  exception when others then
    get stacked diagnostics v_hint = pg_exception_hint;
  end;
  assert v_hint = 'conflicto', format('9: esperaba conflicto, vino %s', v_hint);

  -- 10. Tarea inexistente se rechaza con mensaje legible.
  v_hint := null;
  begin
    update public.proyectos set tarea_siguiente_id = gen_random_uuid() where id = v_b;
  exception when others then
    get stacked diagnostics v_hint = pg_exception_hint;
  end;
  assert v_hint = 'tarea_no_existe', format('10: esperaba tarea_no_existe, vino %s', v_hint);

  -- 11. Quitar la acción siguiente (null) funciona.
  update public.proyectos set tarea_siguiente_id = null where id = v_a;

  raise exception 'TESTS_OK';
end $$;
