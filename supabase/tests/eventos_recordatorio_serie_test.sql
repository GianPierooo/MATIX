-- Tests de 0067 (recordatorios de series). Sin dejar rastro: termina con el
-- centinela 'TESTS_OK', que revierte todo.
--
--   uso:  bash tools/test-sql.sh supabase/tests/eventos_recordatorio_serie_test.sql
do $$
declare
  e public.eventos;
  v_id uuid;
  v_prev timestamptz;
  v_sig timestamptz;
begin
  -- 1. Motor: serie L-X-V 10:00 Lima desde el lunes 7-dic-2026, 4 veces,
  --    con el miércoles 9 excluido (cuenta para el conteo).
  e := jsonb_populate_record(null::public.eventos, jsonb_build_object(
    'inicia_en', '2026-12-07 15:00+00',
    'recurrencia_freq', 'semanal',
    'recurrencia_dias_semana', '{1,3,5}',
    'recurrencia_fin_tipo', 'conteo',
    'recurrencia_conteo', 4,
    'recurrencia_excepciones', '{2026-12-09}'));
  assert public.evento_ocurre_en(e, '2026-12-07'), 'lunes 7 debía ocurrir';
  assert not public.evento_ocurre_en(e, '2026-12-08'), 'martes no';
  assert not public.evento_ocurre_en(e, '2026-12-09'), 'excepción no';
  assert public.evento_ocurre_en(e, '2026-12-14'), 'lunes 14 es la 4.ª';
  assert not public.evento_ocurre_en(e, '2026-12-16'), 'la 5.ª ya no';
  assert public.evento_proximo_inicio(e, '2026-12-07 15:00:01+00')
       = '2026-12-11 15:00+00', 'después del lunes 7 viene el viernes 11';
  assert public.evento_proximo_inicio(e, '2026-12-14 15:00:01+00') is null,
    'tras la última no hay más';

  -- Mensual el 31: salta los meses sin 31.
  e := jsonb_populate_record(null::public.eventos, jsonb_build_object(
    'inicia_en', '2027-01-31 14:00+00', 'recurrencia_freq', 'mensual'));
  assert public.evento_proximo_inicio(e, '2027-02-01 00:00+00')
       = '2027-03-31 14:00+00', 'mensual 31: febrero no existe';

  -- 2. Trigger: una serie diaria que empezó hace una semana avisa la PRÓXIMA
  --    vez, no la primera.
  insert into public.eventos (titulo, inicia_en, recordatorio_offset_min,
    recordar_en, recurrencia_freq, recurrencia_fin_tipo)
  values ('__test_diaria', now() - interval '7 days' + interval '3 hours', 10,
          now() - interval '7 days', 'diaria', 'nunca')
  returning * into e;
  v_id := e.id;
  assert e.recordar_en > now(), 'recordar_en debía quedar en el futuro';
  assert e.recordar_en <= now() + interval '1 day',
    'recordar_en debía ser la próxima vez (≤ 1 día)';
  v_prev := e.recordar_en;

  -- 3. Al mandarse el aviso salta a la siguiente ocurrencia (+1 día).
  insert into public.recordatorios_enviados (tipo, entidad_id, recordar_en)
  values ('evento', v_id, v_prev);
  select recordar_en into v_sig from public.eventos where id = v_id;
  assert v_sig = v_prev + interval '1 day',
    format('tras el envío esperaba %s, hay %s', v_prev + interval '1 day', v_sig);

  -- 4. Sin recordatorio no toca nada; un evento suelto tampoco.
  insert into public.eventos (titulo, inicia_en, recordar_en)
  values ('__test_suelto', now() + interval '2 days', now() + interval '1 day')
  returning * into e;
  assert e.recordar_en = now() + interval '1 day', 'suelto: no debía cambiar';

  -- 5. Serie terminada: sin próxima vez, sin aviso.
  insert into public.eventos (titulo, inicia_en, recordatorio_offset_min,
    recurrencia_freq, recurrencia_fin_tipo, recurrencia_hasta)
  values ('__test_fin', '2026-05-01 15:00+00', 10, 'diaria', 'hasta', '2026-05-10')
  returning * into e;
  assert e.recordar_en is null, 'serie terminada: recordar_en debía ser null';

  raise exception 'TESTS_OK';
end;
$$;
