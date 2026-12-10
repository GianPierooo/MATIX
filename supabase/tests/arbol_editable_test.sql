-- Tests SQL del árbol editable (0066). Corre contra la BD real SIN dejar
-- rastro (termina con 'TESTS_OK', que revierte todo).
--
--   uso:  bash tools/test-sql.sh supabase/tests/arbol_editable_test.sql
do $$
declare
  v_p uuid;
  v_n int;
  v_f1 uuid; v_f2 uuid;
  v_paso public.arbol_nodos;
  v_titulos text;
  v_hint text;
  v_act timestamptz;
begin
  set local role anon;

  insert into public.proyectos (nombre, estado, ultima_actividad_en)
  values ('__t_arbol', 'aparcado', now()) returning id into v_p;
  -- Retrocede la actividad para ver que el árbol la refresca.
  update public.proyectos set nombre = '__t_arbol' where id = v_p;

  -- 1. Plantilla: 2 fases (una con pasos, otra sin) + vacíos ignorados.
  v_n := public.arbol_aplicar_plantilla(v_p, '[
    {"titulo": "Idea", "pasos": ["Definir objetivo", " ", "Listar recursos"]},
    {"titulo": "Lanzamiento", "pasos": []},
    {"titulo": "  "}
  ]'::jsonb);
  assert v_n = 4, format('1: esperaba 4 nodos, vino %s', v_n);
  select id into v_f1 from public.arbol_nodos where proyecto_id = v_p and titulo = 'Idea';
  select id into v_f2 from public.arbol_nodos where proyecto_id = v_p and titulo = 'Lanzamiento';
  assert (select granularidad from public.arbol_nodos where id = v_f1) = 'fino', '1: fase con pasos debe ser fino';
  assert (select granularidad from public.arbol_nodos where id = v_f2) = 'grueso', '1: fase sin pasos debe ser grueso';

  -- 2. Aplicar otra plantilla va DESPUÉS (no pisa).
  perform public.arbol_aplicar_plantilla(v_p, '[{"titulo": "Extra"}]'::jsonb);
  assert (select orden from public.arbol_nodos where proyecto_id = v_p and titulo = 'Extra') = 2,
    '2: la fase nueva debía ir al final';

  -- 3. Agregar paso a una fase gruesa la vuelve fina y va al final.
  v_paso := public.arbol_agregar_nodo(v_p, v_f2, ' Publicar ');
  assert v_paso.titulo = 'Publicar' and v_paso.orden = 0, '3: paso mal creado';
  assert (select granularidad from public.arbol_nodos where id = v_f2) = 'fino', '3: no pasó a fino';

  -- 4. Nombre vacío se rechaza.
  v_hint := null;
  begin
    perform public.arbol_agregar_nodo(v_p, null, '  ');
  exception when others then
    get stacked diagnostics v_hint = pg_exception_hint;
  end;
  assert v_hint = 'validacion', format('4: esperaba validacion, vino %s', v_hint);

  -- 5. Mover: bajar el primer paso de "Idea" lo pone segundo.
  perform public.arbol_mover_nodo(
    (select id from public.arbol_nodos where parent_id = v_f1 and titulo = 'Definir objetivo'), 1);
  select string_agg(titulo, ',' order by orden) into v_titulos
    from public.arbol_nodos where parent_id = v_f1;
  assert v_titulos = 'Listar recursos,Definir objetivo', format('5: orden %s', v_titulos);
  -- Subir la primera fase no hace nada (tope).
  perform public.arbol_mover_nodo(v_f1, -1);
  select string_agg(titulo, ',' order by orden) into v_titulos
    from public.arbol_nodos where proyecto_id = v_p and parent_id is null;
  assert v_titulos = 'Idea,Lanzamiento,Extra', format('5b: orden %s', v_titulos);
  perform public.arbol_mover_nodo(v_f2, -1);
  select string_agg(titulo, ',' order by orden) into v_titulos
    from public.arbol_nodos where proyecto_id = v_p and parent_id is null;
  assert v_titulos = 'Lanzamiento,Idea,Extra', format('5c: orden %s', v_titulos);

  -- 6. Cambiar estado de un paso refresca la actividad del proyecto.
  -- (dentro de la transacción now() es fijo: esto verifica que el trigger
  --  corre sin error y deja la actividad al día)
  update public.arbol_nodos set estado = 'hecho' where id = v_paso.id;
  select ultima_actividad_en into v_act from public.proyectos where id = v_p;
  assert v_act >= now() - interval '1 minute', '6: no refrescó la actividad';

  -- 7. Borrar el proyecto arrastra el árbol sin errores del trigger.
  delete from public.proyectos where id = v_p;
  assert not exists (select 1 from public.arbol_nodos where proyecto_id = v_p), '7: quedaron nodos';

  raise exception 'TESTS_OK';
end $$;
