-- Test de "¿esto es tu luz?" (0120). Datos INVENTADOS; todo se revierte.
-- Corre con: bash tools/test-sql.sh supabase/tests/fin_enlazar_programado_test.sql
do $$
declare
  cat  uuid;
  prog uuid;
  mov  uuid;
  mov2 uuid;
  r    record;
  ok   boolean;
begin
  insert into public.fin_categorias (nombre, tipo) values ('Servicios prueba 0120', 'gasto')
    returning id into cat;
  insert into public.fin_programados (nombre, tipo, monto, categoria_id, frecuencia,
                                      proxima_fecha, dia_ancla)
    values ('Luz de prueba', 'gasto', 80, cat, 'mensual', '2031-03-10', 10)
    returning id into prog;
  insert into public.movimientos (tipo, monto, categoria, fecha)
    values ('gasto', 83.40, 'Otros', '2031-03-09') returning id into mov;

  -- Fecha equivocada: no hace nada.
  ok := public.fin_enlazar_programado(mov, prog, '2031-04-10', 'Servicios');
  assert ok = false, 'fecha vieja no enlaza';

  ok := public.fin_enlazar_programado(mov, prog, '2031-03-10', 'Servicios');
  assert ok, 'enlaza';
  select * into r from public.movimientos where id = mov;
  assert r.programado_id = prog and r.categoria_id = cat and r.categoria = 'Servicios'
     and r.nota = 'Luz de prueba' and r.monto = 83.40, 'mov enlazado ' || r::text;
  select * into r from public.fin_programados where id = prog;
  assert r.proxima_fecha = '2031-04-10', 'avanza ' || r::text;
  assert (select count(*) from public.movimientos where programado_id = prog) = 1,
    'no crea otro movimiento';

  -- El mismo gasto no se enlaza dos veces.
  ok := public.fin_enlazar_programado(mov, prog, '2031-04-10', 'Servicios');
  assert ok = false, 'ya enlazado';

  -- Si el gasto ya tenía categoría, se respeta.
  insert into public.movimientos (tipo, monto, categoria, fecha, categoria_id, nota)
    values ('gasto', 80, 'Casa', '2031-04-09', null, 'recibo') returning id into mov2;
  update public.movimientos set categoria_id = cat, categoria = 'Mia' where id = mov2;
  ok := public.fin_enlazar_programado(mov2, prog, '2031-04-10', 'Servicios');
  select * into r from public.movimientos where id = mov2;
  assert ok and r.categoria = 'Mia' and r.nota = 'recibo', 'respeta lo suyo ' || r::text;

  raise exception 'TESTS_OK';
end;
$$;
