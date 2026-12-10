-- Tests SQL del archivo de tareas (0065). Corre contra la BD real SIN dejar
-- rastro: el DO block termina lanzando 'TESTS_OK' y todo se revierte.
--
--   uso:  bash tools/test-sql.sh supabase/tests/tareas_archivo_test.sql
do $$
declare
  v_a uuid;
  v_b uuid;
  v_hecha uuid;
  v_papelera uuid;
  v_n int;
begin
  -- Como `anon`, igual que la app.
  set local role anon;

  insert into public.tareas (titulo, vence_en) values ('__test_arch_a', '2026-06-01 15:00+00')
  returning id into v_a;
  insert into public.tareas (titulo, vence_en) values ('__test_arch_b', '2026-06-02 15:00+00')
  returning id into v_b;
  insert into public.tareas (titulo, completada) values ('__test_arch_hecha', true)
  returning id into v_hecha;
  insert into public.tareas (titulo, eliminado_en) values ('__test_arch_pap', now())
  returning id into v_papelera;

  -- 1. Archiva solo las pendientes vivas (ignora completada y papelera).
  v_n := public.archivar_tareas(array[v_a, v_b, v_hecha, v_papelera]);
  assert v_n = 2, 'archivar: debía archivar 2, archivó ' || v_n;
  assert (select archivada_en is not null from public.tareas where id = v_a), 'archivar: a sin marca';
  assert (select archivada_en is null from public.tareas where id = v_hecha), 'archivar: tocó una completada';
  assert (select archivada_en is null from public.tareas where id = v_papelera), 'archivar: tocó la papelera';

  -- 2. Idempotente: archivar de nuevo no cuenta nada.
  v_n := public.archivar_tareas(array[v_a]);
  assert v_n = 0, 'archivar 2da vez: debía ser 0';

  -- 3. No borra: la fila sigue existiendo con sus datos.
  assert (select titulo = '__test_arch_a' from public.tareas where id = v_a), 'archivar: perdió datos';

  -- 4. Deshacer.
  v_n := public.desarchivar_tareas(array[v_a, v_b]);
  assert v_n = 2, 'desarchivar: debía ser 2';
  assert (select archivada_en is null from public.tareas where id = v_b), 'desarchivar: b sigue archivada';

  -- 5. Entradas vacías / nulas no fallan.
  assert public.archivar_tareas(null) = 0, 'archivar(null)';
  assert public.desarchivar_tareas('{}') = 0, 'desarchivar({})';

  raise exception 'TESTS_OK';
end;
$$;
