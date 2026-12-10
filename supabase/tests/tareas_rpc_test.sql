-- Tests SQL de las RPCs de tareas (0053). Corre contra la BD real SIN dejar
-- rastro: todo vive en un DO block que termina lanzando el centinela
-- 'TESTS_OK', y la excepción revierte cada fila creada.
--
--   uso:  bash tools/test-sql.sh supabase/tests/tareas_rpc_test.sql
--
-- Si un assert falla, el error dice cuál (y no aparece 'TESTS_OK').
do $$
declare
  v_proy uuid;
  v_t uuid;
  v_r jsonb;
  v_n int;
  v_sig public.tareas;
  v_nodo uuid;
  v_item uuid;
  v_estado text;
begin
  insert into public.proyectos (nombre, estado) values ('__test_tareas_rpc', 'aparcado')
  returning id into v_proy;

  -- Todo lo que sigue corre como `anon`, igual que la app (sin login).
  set local role anon;

  -- 1. Completar una tarea semanal con recordatorio: crea la siguiente
  --    instancia (+7 días, misma antelación) y sincroniza árbol y set.
  insert into public.tareas (titulo, prioridad, repeticion, vence_en, recordar_en, nota, proyecto_id)
  values ('__test_repetida', 'alta', 'semanal',
          '2026-01-05 15:00+00', '2026-01-05 14:00+00', 'nota x', v_proy)
  returning id into v_t;
  insert into public.arbol_nodos (proyecto_id, titulo, tarea_id)
  values (v_proy, '__test_nodo', v_t) returning id into v_nodo;
  insert into public.set_diario_items (fecha, titulo, estado, tarea_id)
  values ('2026-01-05', '__test_item', 'aceptado', v_t) returning id into v_item;

  v_r := public.completar_tarea(v_t);
  assert (v_r->'tarea'->>'completada')::boolean, 'completar: no quedó completada';
  assert v_r->'tarea'->>'completada_en' is not null, 'completar: sin completada_en';
  assert (v_r->>'repetida')::boolean, 'completar: repetida debía ser true';
  assert not (v_r->>'ya_estaba_completada')::boolean, 'completar: ya_estaba_completada';

  select count(*) into v_n from public.tareas where titulo = '__test_repetida' and not completada;
  assert v_n = 1, format('repetición: esperaba 1 instancia nueva, hay %s', v_n);
  select * into v_sig from public.tareas where titulo = '__test_repetida' and not completada;
  assert v_sig.vence_en = '2026-01-12 15:00+00', 'repetición: vence_en mal avanzado';
  assert v_sig.recordar_en = '2026-01-12 14:00+00', 'repetición: recordar_en mal avanzado';
  assert v_sig.prioridad = 'alta' and v_sig.nota = 'nota x' and v_sig.proyecto_id = v_proy
     and v_sig.repeticion = 'semanal', 'repetición: no copió los campos';

  select estado into v_estado from public.arbol_nodos where id = v_nodo;
  assert v_estado = 'hecho', 'sync árbol al completar';
  select estado into v_estado from public.set_diario_items where id = v_item;
  assert v_estado = 'hecho', 'sync set al completar';

  -- 2. Completar dos veces es idempotente (no crea otra instancia).
  v_r := public.completar_tarea(v_t);
  assert (v_r->>'ya_estaba_completada')::boolean, 'idempotencia: ya_estaba_completada';
  select count(*) into v_n from public.tareas where titulo = '__test_repetida';
  assert v_n = 2, format('idempotencia: esperaba 2 filas, hay %s', v_n);

  -- 3. Reabrir: vuelve a pendiente y revierte árbol/set; no borra la instancia.
  v_r := public.reabrir_tarea(v_t);
  assert not (v_r->'tarea'->>'completada')::boolean, 'reabrir: sigue completada';
  assert v_r->'tarea'->>'completada_en' is null, 'reabrir: completada_en no se limpió';
  assert not (v_r->>'ya_estaba_pendiente')::boolean, 'reabrir: ya_estaba_pendiente';
  select estado into v_estado from public.arbol_nodos where id = v_nodo;
  assert v_estado = 'pendiente', 'sync árbol al reabrir';
  select estado into v_estado from public.set_diario_items where id = v_item;
  assert v_estado = 'aceptado', 'sync set al reabrir';
  v_r := public.reabrir_tarea(v_t);
  assert (v_r->>'ya_estaba_pendiente')::boolean, 'reabrir dos veces';

  -- 4. Un UPDATE plano (como hace la edición genérica) también dispara efectos.
  update public.tareas set completada = true where id = v_t;
  select count(*) into v_n from public.tareas where titulo = '__test_repetida';
  assert v_n = 3, format('update plano: esperaba 3 filas, hay %s', v_n);

  -- 5. Sin repetición o sin vence_en: no se crea nada.
  insert into public.tareas (titulo, repeticion) values ('__test_sin_vence', 'diaria')
  returning id into v_t;
  perform public.completar_tarea(v_t);
  select count(*) into v_n from public.tareas where titulo = '__test_sin_vence';
  assert v_n = 1, 'sin vence_en no debe repetir';
  -- mensual = +30 días, anual = +365 (paridad con Python)
  assert public.tarea_avanzar_fecha('2026-01-31 00:00+00', 'mensual') = '2026-03-02 00:00+00', 'mensual +30';
  assert public.tarea_avanzar_fecha('2026-01-01 00:00+00', 'anual') = '2027-01-01 00:00+00', 'anual +365';
  assert public.tarea_avanzar_fecha('2026-01-01 00:00+00', 'diaria') = '2026-01-02 00:00+00', 'diaria +1';

  -- 6. Papelera: eliminar (suave) → restaurar → eliminar → borrar permanente.
  insert into public.tareas (titulo) values ('__test_papelera') returning id into v_t;
  reset role;  -- `recuerdos` está cerrada a anon: el fixture lo pone postgres
  insert into public.recuerdos (fuente_tipo, fuente_id, contenido, contenido_hash)
  values ('tarea', v_t::text, '__test', '__test');
  set local role anon;
  v_r := public.eliminar_tarea(v_t);
  assert v_r->'tarea'->>'eliminado_en' is not null, 'eliminar: sin eliminado_en';
  assert not public.borrar_tarea_permanente(gen_random_uuid()), 'permanente de id inexistente';
  v_r := public.restaurar_tarea(v_t);
  assert v_r->'tarea'->>'eliminado_en' is null, 'restaurar: sigue en papelera';
  assert not public.borrar_tarea_permanente(v_t), 'permanente NO debe borrar una tarea viva';
  perform public.eliminar_tarea(v_t);
  assert public.borrar_tarea_permanente(v_t), 'permanente debía borrar';
  select count(*) into v_n from public.tareas where id = v_t;
  assert v_n = 0, 'permanente: la fila sigue';
  reset role;
  select count(*) into v_n from public.recuerdos where fuente_tipo = 'tarea' and fuente_id = v_t::text;
  assert v_n = 0, 'olvidar: quedó el recuerdo';
  set local role anon;

  -- 7. vaciar_papelera_tareas: solo borra lo que está en papelera.
  insert into public.tareas (titulo, eliminado_en) values ('__test_vaciar', now());
  insert into public.tareas (titulo) values ('__test_viva') returning id into v_t;
  v_n := public.vaciar_papelera_tareas();
  assert v_n >= 1, 'vaciar: no borró nada';
  select count(*) into v_n from public.tareas where eliminado_en is not null;
  assert v_n = 0, 'vaciar: quedan tareas en papelera';
  select count(*) into v_n from public.tareas where id = v_t;
  assert v_n = 1, 'vaciar: borró una tarea viva';

  -- 8. Id inexistente → error PT404 (HTTP 404 en PostgREST, 0057).
  begin
    perform public.completar_tarea(gen_random_uuid());
    assert false, 'completar inexistente debía fallar';
  exception when sqlstate 'PT404' then null;
  end;
  begin
    perform public.eliminar_tarea(gen_random_uuid());
    assert false, 'eliminar inexistente debía fallar';
  exception when sqlstate 'PT404' then null;
  end;

  raise exception 'TESTS_OK';
end;
$$;
