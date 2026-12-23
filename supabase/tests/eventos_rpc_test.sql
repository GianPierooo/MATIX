-- Tests SQL de las RPCs de eventos (0063). Corre contra la BD real SIN dejar
-- rastro: todo vive en un DO block que termina lanzando el centinela
-- 'TESTS_OK', y la excepción revierte cada fila creada.
--
--   uso:  bash tools/test-sql.sh supabase/tests/eventos_rpc_test.sql
do $$
declare
  v_id uuid;
  v_r jsonb;
  v_e public.eventos;
  v_n int;
  v_ok boolean;
begin
  -- Todo corre como `anon`, igual que la app (sin login).
  set local role anon;

  -- Serie semanal L-X-V a las 10:00 Lima desde el lunes 7-dic-2026.
  insert into public.eventos (titulo, inicia_en, termina_en, recordar_en,
    recurrencia_freq, recurrencia_dias_semana, recurrencia_fin_tipo)
  values ('__test_serie', '2026-12-07 15:00+00', '2026-12-07 16:00+00',
          '2026-12-07 14:45+00', 'semanal', '{1,3,5}', 'nunca')
  returning id into v_id;

  -- 1. La regla se valida también en el insert directo.
  v_ok := false;
  begin
    insert into public.eventos (titulo, inicia_en, recurrencia_freq)
    values ('__test_mala', '2026-12-07 15:00+00', 'anual');
  exception when others then v_ok := sqlstate = 'PT400';
  end;
  assert v_ok, 'regla inválida: debía fallar con PT400';

  -- 2. Editar SOLO el miércoles 9: excepción en la madre + evento único.
  v_r := public.editar_evento(v_id, '{"titulo":"__test_movida","origen":"google"}',
                              'solo_esta', '2026-12-09');
  assert v_r->>'alcance' = 'solo_esta', 'solo_esta: alcance';
  v_e := jsonb_populate_record(null::public.eventos, v_r->'evento');
  assert v_e.id <> v_id, 'solo_esta: debía crear fila nueva';
  assert v_e.recurrencia_freq is null, 'solo_esta: la instancia no se repite';
  assert v_e.origen = 'manual', 'solo_esta: no debía aceptar origen';
  assert v_e.inicia_en = '2026-12-09 15:00+00'
     and v_e.termina_en = '2026-12-09 16:00+00'
     and v_e.recordar_en = '2026-12-09 14:45+00', 'solo_esta: fechas mal desplazadas';
  select * into v_e from public.eventos where id = v_id;
  assert v_e.recurrencia_excepciones = '{2026-12-09}'::date[], 'solo_esta: sin excepción';
  assert v_e.titulo = '__test_serie', 'solo_esta: tocó la serie';

  -- 3. Borrar solo el viernes 11 (y repetirlo no duplica la fecha).
  perform public.eliminar_evento(v_id, 'solo_esta', '2026-12-11');
  perform public.eliminar_evento(v_id, 'solo_esta', '2026-12-11');
  select * into v_e from public.eventos where id = v_id;
  assert v_e.recurrencia_excepciones = '{2026-12-09,2026-12-11}'::date[],
    'borrar solo_esta: excepciones mal';
  assert v_e.eliminado_en is null, 'borrar solo_esta: mandó la serie a papelera';

  -- 4. Editar desde el lunes 14 en adelante: corta la madre y nace otra serie.
  v_r := public.editar_evento(v_id, '{"ubicacion":"Aula 3"}', 'esta_y_futuras', '2026-12-14');
  v_e := jsonb_populate_record(null::public.eventos, v_r->'evento');
  assert v_e.inicia_en = '2026-12-14 15:00+00' and v_e.ubicacion = 'Aula 3'
     and v_e.recurrencia_freq = 'semanal', 'esta_y_futuras: serie nueva mal';
  select * into v_e from public.eventos where id = v_id;
  assert v_e.recurrencia_fin_tipo = 'hasta' and v_e.recurrencia_hasta = '2026-12-13',
    'esta_y_futuras: madre sin cortar';
  assert v_e.ubicacion is null, 'esta_y_futuras: tocó la madre';

  -- 5. Toda la serie: cambia la madre.
  perform public.editar_evento(v_id, '{"titulo":"__test_serie2"}');
  select * into v_e from public.eventos where id = v_id;
  assert v_e.titulo = '__test_serie2', 'toda_serie: no cambió';

  -- 6. Papelera y restaurar.
  perform public.eliminar_evento(v_id);
  select * into v_e from public.eventos where id = v_id;
  assert v_e.eliminado_en is not null, 'eliminar: no fue a papelera';
  perform public.restaurar_evento(v_id);
  select * into v_e from public.eventos where id = v_id;
  assert v_e.eliminado_en is null, 'restaurar: sigue en papelera';

  -- 7. Asistencia.
  v_r := public.marcar_asistencia_evento(v_id, 'reprogramar');
  assert (v_r->>'reprogramar')::boolean, 'asistencia: reprogramar';
  select * into v_e from public.eventos where id = v_id;
  assert v_e.asistencia = 'no_asistio' and v_e.asistencia_preguntada_en is not null,
    'asistencia: no se guardó';

  -- 8. Errores legibles.
  v_ok := false;
  begin
    perform public.eliminar_evento(v_id, 'solo_esta', null);
  exception when others then v_ok := sqlstate = 'PT400';
  end;
  assert v_ok, 'sin fecha: debía fallar con PT400';
  v_ok := false;
  begin
    perform public.restaurar_evento(gen_random_uuid());
  exception when others then v_ok := sqlstate = 'PT404';
  end;
  assert v_ok, 'no existe: debía fallar con PT404';

  select count(*) into v_n from public.eventos where titulo like '\_\_test%';
  assert v_n = 3, format('esperaba 3 filas de prueba, hay %s', v_n);

  -- 9. Serie cada 2 semanas (0115): los tres alcances respetan el intervalo.
  insert into public.eventos (titulo, inicia_en, termina_en,
    recurrencia_freq, recurrencia_intervalo, recurrencia_dias_semana)
  values ('__test_quincenal', '2026-12-05 14:00+00', '2026-12-05 15:00+00',
          'semanal', 2, '{6}')
  returning id into v_id;
  v_r := public.editar_evento(v_id, '{"titulo":"__test_q_uno"}', 'solo_esta', '2026-12-19');
  v_e := jsonb_populate_record(null::public.eventos, v_r->'evento');
  assert v_e.recurrencia_freq is null and v_e.recurrencia_intervalo = 1,
    'intervalo solo_esta: la instancia no se repite';
  v_r := public.editar_evento(v_id, '{"ubicacion":"Gym"}', 'esta_y_futuras', '2027-01-02');
  v_e := jsonb_populate_record(null::public.eventos, v_r->'evento');
  assert v_e.recurrencia_intervalo = 2 and v_e.recurrencia_dias_semana = '{6}',
    'intervalo esta_y_futuras: la serie nueva perdió el intervalo';
  perform public.eliminar_evento(v_e.id, 'esta_y_futuras', '2027-01-30');
  select * into v_e from public.eventos where id = v_e.id;
  assert v_e.recurrencia_hasta = '2027-01-29' and v_e.recurrencia_intervalo = 2
     and v_e.eliminado_en is null, 'intervalo: borrar esta_y_futuras no cortó';
  perform public.editar_evento(v_id, '{"recurrencia_intervalo":3}');
  select * into v_e from public.eventos where id = v_id;
  assert v_e.recurrencia_intervalo = 3, 'intervalo toda_serie: no cambió';
  assert public.evento_ocurre_en(v_e, '2026-12-05') and
         not public.evento_ocurre_en(v_e, '2026-12-12'), 'intervalo: motor SQL';
  perform public.eliminar_evento(v_id);
  select * into v_e from public.eventos where id = v_id;
  assert v_e.eliminado_en is not null, 'intervalo toda_serie: no fue a papelera';

  raise exception 'TESTS_OK';
end;
$$;
