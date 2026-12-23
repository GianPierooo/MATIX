-- Tareas mensuales con su día (0123). DO block que termina en TESTS_OK: esa
-- excepción revierte todo, no deja filas.
do $$
declare
  v_t uuid; v_id uuid; v_v timestamptz; v_n int; v_caso record; v_paso text;
begin
  for v_caso in
    select * from (values
      -- título, día guardado, primera fecha, las que siguen
      ('__test_31',      31,         '2027-01-31', array['2027-02-28','2027-03-31','2027-04-30','2027-05-31']),
      ('__test_30',      30,         '2027-01-30', array['2027-02-28','2027-03-30','2027-04-30']),
      ('__test_bis',     31,         '2028-01-31', array['2028-02-29','2028-03-31']),
      ('__test_15',      15,         '2027-01-15', array['2027-02-15','2027-03-15']),
      ('__test_abril',   31,         '2027-04-30', array['2027-05-31','2027-06-30']),
      ('__test_dic',     31,         '2027-12-31', array['2028-01-31','2028-02-29']),
      ('__test_sin_dia', null::int,  '2027-01-31', array['2027-02-28','2027-03-28']),
      -- Movida a mano: vuelve a su día, sin repetir la misma vez.
      ('__test_tarde',   31,         '2027-02-02', array['2027-02-28','2027-03-31']),
      ('__test_antes',   31,         '2027-01-29', array['2027-02-28'])
    ) as c(titulo, dia, primera, siguen)
  loop
    insert into public.tareas (titulo, repeticion, repeticion_dia, vence_en, recordar_en)
    values (v_caso.titulo, 'mensual', v_caso.dia,
            (v_caso.primera || ' 23:59')::timestamp at time zone 'America/Lima',
            (v_caso.primera || ' 22:59')::timestamp at time zone 'America/Lima')
    returning id into v_t;
    foreach v_paso in array v_caso.siguen loop
      update public.tareas set completada = true where id = v_t;
      select id, vence_en into strict v_id, v_v
        from public.tareas where generada_por = v_t;
      assert v_v = (v_paso || ' 23:59')::timestamp at time zone 'America/Lima',
        format('%s: esperaba %s, salió %s', v_caso.titulo, v_paso, v_v at time zone 'America/Lima');
      perform 1 from public.tareas where id = v_id
        and recordar_en = vence_en - interval '1 hour'
        and repeticion_dia is not distinct from v_caso.dia;
      assert found, v_caso.titulo || ': recordatorio o día mal copiados';
      v_t := v_id;
    end loop;
  end loop;

  -- Deshacer quita la copia y volver a completar da la misma fecha.
  insert into public.tareas (titulo, repeticion, repeticion_dia, vence_en)
  values ('__test_deshacer', 'mensual', 31, '2027-01-31 23:59-05') returning id into v_t;
  for i in 1..2 loop
    update public.tareas set completada = true where id = v_t;
    select count(*), max(vence_en) into v_n, v_v from public.tareas where generada_por = v_t;
    assert v_n = 1 and v_v = '2027-02-28 23:59-05', 'deshacer: copia mal';
    update public.tareas set completada = false where id = v_t;
    select count(*) into v_n from public.tareas where generada_por = v_t;
    assert v_n = 0, 'deshacer: la copia sigue';
  end loop;

  -- El día no cuenta si la tarea no es mensual.
  insert into public.tareas (titulo, repeticion, repeticion_dia, vence_en)
  values ('__test_semanal', 'semanal', 31, '2027-01-05 12:00-05') returning id into v_t;
  update public.tareas set completada = true where id = v_t;
  select vence_en into strict v_v from public.tareas where generada_por = v_t;
  assert v_v = '2027-01-12 12:00-05', 'semanal: cambió';

  raise exception 'TESTS_OK';
end $$;
