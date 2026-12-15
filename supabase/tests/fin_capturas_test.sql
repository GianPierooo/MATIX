-- Test de la captura automática (0081). Ejemplos INVENTADOS con la forma de
-- los correos y notificaciones reales; ningún dato personal.
-- Corre con: bash tools/test-sql.sh supabase/tests/fin_capturas_test.sql
do $$
declare
  p     record;
  cat   uuid;
  cta   uuid;
  cta2  uuid;
  c1    uuid;
  c2    uuid;
  mov   uuid;
  e     text;
begin
  ---------------------------------------------------------------- fechas
  assert public.fin_fecha_banco('05 de enero de 2027 - 03:06 PM')
       = '2027-01-05 15:06:00-05'::timestamptz, 'fecha BCP PM';
  assert public.fin_fecha_banco('02 de diciembre de 2026 - 10:58:50')
       = '2026-12-02 10:58:00-05'::timestamptz, 'fecha BCP 24h';
  assert public.fin_fecha_banco('15 Dic. 2026 08:06 AM')
       = '2026-12-15 08:06:00-05'::timestamptz, 'fecha Interbank';
  assert public.fin_fecha_banco('12/12/2026 a las 11:22')
       = '2026-12-12 11:22:00-05'::timestamptz, 'fecha Sip';
  assert public.fin_fecha_banco('Fecha y Hora14/12/2026 - 11:47')
       = '2026-12-14 11:47:00-05'::timestamptz, 'fecha agora';
  assert public.fin_fecha_banco('12 de enero de 2027 - 12:10 AM')
       = '2027-01-12 00:10:00-05'::timestamptz, '12 AM es medianoche';
  assert public.fin_fecha_banco('sin fecha') is null, 'sin fecha';
  assert public.fin_monto('1,234.50') = 1234.50, 'monto con miles';

  ---------------------------------------------------------------- parser
  select * into p from public.fin_captura_parsear('correo',
    'BCP <notificaciones@notificacionesbcp.com.pe>',
    'Realizaste un consumo con tu Tarjeta de Débito BCP - Servicio de Notificaciones BCP',
    E'Hola Ana,\nRealizaste un consumo de *S/ 1,025.90* con tu *Tarjeta de Débito BCP* en *TIENDA EJEMPLO SAC.*\nFecha y hora | *05 de enero de 2027 - 03:06 PM*\nNúmero de operación | *123456*');
  assert p.estado = 'ok' and p.fuente = 'bcp_debito' and p.tipo = 'gasto', 'bcp consumo ' || p::text;
  assert p.monto = 1025.90 and p.comercio = 'TIENDA EJEMPLO SAC' and p.operacion = '123456',
    'bcp consumo campos ' || p::text;
  assert p.ocurrido_en = '2027-01-05 15:06:00-05'::timestamptz, 'bcp consumo fecha';

  select * into p from public.fin_captura_parsear('correo',
    'notificaciones@notificacionesbcp.com.pe',
    'Constancia de Yapeo a Celular - Servicio de Notificaciones BCP',
    E'Realizaste un yapeo a celular de *S/ 40.00*\nEnviado a | *Pedro Ejemplo*\nDestino | *Yape*\nFecha y hora | *05 de enero de 2027 - 03:35 PM*\nNúmero de operación | [*01234567*]');
  assert p.estado = 'ok' and p.fuente = 'bcp_yape' and p.monto = 40
     and p.destinatario = 'Pedro Ejemplo' and p.operacion = '01234567', 'bcp yapeo ' || p::text;

  select * into p from public.fin_captura_parsear('correo',
    'notificaciones@notificacionesbcp.com.pe', 'Realizaste un retiro de tu wardadito.',
    E'Realizaste un retiro de *S/ 15.00* en tu wardadito *Viaje*\nFecha y hora | *02 de diciembre de 2026 - 10:58:50*');
  assert p.estado = 'ok' and p.tipo = 'transferencia' and p.fuente = 'bcp_wardadito'
     and p.monto = 15, 'wardadito ' || p::text;

  select * into p from public.fin_captura_parsear('correo',
    'servicioalcliente@netinterbank.com.pe', 'Constancia de Pago Plin',
    E'Constancia de recarga Plin a tarjeta de transporte\n15 Dic. 2026 08:06 AM\nMoneda y monto: | S/ 5.00\nCódigo de operación: | 00123456');
  assert p.estado = 'ok' and p.fuente = 'interbank' and p.monto = 5
     and p.operacion = '00123456' and p.comercio ilike 'recarga Plin a tarjeta de transporte%',
     'interbank ' || p::text;

  select * into p from public.fin_captura_parsear('correo',
    'no-reply@servicioalcliente.sip.pe',
    'Sip, realizaste un consumo con tu Tarjeta de Crédito Sip',
    E'Establecimiento: | CAFE EJEMPLO\nMonto: | S/. 1.60\nFecha de operación: | 12/12/2026 a las 11:22');
  assert p.estado = 'ok' and p.fuente = 'sip_credito' and p.monto = 1.60
     and p.comercio = 'CAFE EJEMPLO', 'sip ' || p::text;

  select * into p from public.fin_captura_parsear('correo',
    'no-reply@operaciones.agora.pe', 'Realizaste una operación',
    E'Operación realizada: Enviar a celular\nMontoS/ 20.00\nEnviado aLuis Inventado\nDestinoYape\nFecha y Hora14/12/2026 - 11:47\nNro. de Operación123456789');
  assert p.estado = 'ok' and p.fuente = 'agora' and p.monto = 20
     and p.destinatario = 'Luis Inventado' and p.operacion = '123456789', 'agora ' || p::text;

  select * into p from public.fin_captura_parsear('correo',
    'notificaciones@notificacionesbcp.com.pe', 'Cuéntanos tu experiencia',
    'Responde esta encuesta de medallia');
  assert p.estado = 'ignorado', 'encuesta ignorada';

  select * into p from public.fin_captura_parsear('notificacion',
    'com.bcp.innovacxion.yapeapp', 'Confirmación de Pago',
    'Yape! Maria Inventada te envió un pago por S/ 12.50. El cód. de seguridad es: 123');
  assert p.estado = 'ok' and p.fuente = 'yape' and p.tipo = 'ingreso' and p.monto = 12.50
     and p.comercio = 'Maria Inventada', 'yape recibido ' || p::text;

  select * into p from public.fin_captura_parsear('notificacion',
    'com.ejemplo.banco', 'Consumo', 'Consumo de S/ 30.00 en FARMACIA DEMO');
  assert p.estado = 'ok' and p.tipo = 'gasto' and p.monto = 30
     and p.comercio = 'FARMACIA DEMO', 'notif consumo ' || p::text;

  select * into p from public.fin_captura_parsear('notificacion',
    'com.ejemplo.banco', 'Hola', 'Tu clave dinámica es 1234');
  assert p.estado = 'no_entendido', 'notif sin monto';

  ------------------------------------------------- trigger, dedupe y guardar
  select id into cat from public.fin_categorias
   where nombre = 'Suscripciones' and tipo = 'gasto' and padre_id is null;
  insert into public.fin_cuentas (nombre, tipo) values ('ZZ test débito', 'banco')
    returning id into cta;
  insert into public.fin_cuentas (nombre, tipo) values ('ZZ test ahorro', 'banco')
    returning id into cta2;
  insert into public.fin_captura_fuentes (fuente, cuenta_id) values ('bcp_debito', cta)
    on conflict (fuente) do update set cuenta_id = excluded.cuenta_id;
  update public.fin_captura_config set modo = 'revisar', alias_dueno = array['Ana Prueba'];

  insert into public.fin_capturas (via, origen_id, remitente, asunto, texto)
  values ('correo', 'zz-1', 'notificaciones@notificacionesbcp.com.pe',
          'Realizaste un consumo con tu Tarjeta de Débito BCP',
          E'Realizaste un consumo de *S/ 29.90* con tu *Tarjeta de Débito BCP* en *SPOTIFY P1234.*\nFecha y hora | *05 de enero de 2027 - 03:06 PM*\nNúmero de operación | *999001*')
  returning id into c1;
  select estado into e from public.fin_capturas where id = c1;
  assert e = 'por_revisar', 'modo revisar deja por revisar: ' || e;
  assert (select categoria_id from public.fin_capturas where id = c1) = cat,
    'regla spotify → suscripciones';
  assert (select cuenta_id from public.fin_capturas where id = c1) = cta, 'cuenta por fuente';

  -- La misma compra por notificación 2 min después: duplicado.
  insert into public.fin_capturas (via, origen_id, remitente, asunto, texto, recibido_en)
  values ('notificacion', 'zz-n1', 'com.bcp.bank.bcp', 'Consumo',
          'Consumo de S/ 29.90 en SPOTIFY', '2027-01-05 15:08:00-05')
  returning id into c2;
  select estado into e from public.fin_capturas where id = c2;
  assert e = 'duplicado', 'misma compra por otra vía: ' || e;

  -- El mismo correo otra vez no entra.
  begin
    insert into public.fin_capturas (via, origen_id, remitente, texto)
    values ('correo', 'zz-1', 'x', 'y');
    assert false, 'origen repetido debió fallar';
  exception when unique_violation then null;
  end;

  -- Guardar crea el movimiento con la fecha de Lima.
  mov := public.fin_captura_guardar(c1);
  assert (select estado from public.fin_capturas where id = c1) = 'guardado', 'guardado';
  assert (select fecha from public.movimientos where id = mov) = '2027-01-05', 'fecha Lima';
  assert (select categoria from public.movimientos where id = mov) = 'Suscripciones', 'texto cat';
  assert public.fin_captura_guardar(c1) = mov, 'guardar dos veces devuelve el mismo';

  -- Yapeo a uno mismo = transferencia.
  insert into public.fin_capturas (via, origen_id, remitente, asunto, texto)
  values ('correo', 'zz-2', 'notificaciones@notificacionesbcp.com.pe',
          'Constancia de Yapeo a Celular',
          E'Realizaste un yapeo a celular de *S/ 50.00*\nEnviado a | *Ana Prueba G.*\nFecha y hora | *06 de enero de 2027 - 09:00 AM*\nNúmero de operación | [*777*]')
  returning id into c1;
  assert (select tipo from public.fin_capturas where id = c1) = 'transferencia',
    'yapeo a mí mismo es transferencia';

  -- Aprende del último uso: un comercio sin regla toma la categoría que le
  -- diste la vez pasada.
  insert into public.fin_capturas (via, origen_id, remitente, asunto, texto)
  values ('correo', 'zz-3', 'no-reply@servicioalcliente.sip.pe', 'Sip, realizaste un consumo',
          E'Establecimiento: | ZZ BODEGUITA\nMonto: | S/. 8.00\nFecha de operación: | 10/01/2027 a las 10:00')
  returning id into c1;
  assert (select categoria_id from public.fin_capturas where id = c1) is null, 'sin regla';
  perform public.fin_captura_guardar(c1, p_categoria_id => cat);
  insert into public.fin_capturas (via, origen_id, remitente, asunto, texto)
  values ('correo', 'zz-4', 'no-reply@servicioalcliente.sip.pe', 'Sip, realizaste un consumo',
          E'Establecimiento: | ZZ BODEGUITA\nMonto: | S/. 9.00\nFecha de operación: | 11/01/2027 a las 10:00')
  returning id into c1;
  assert (select categoria_id from public.fin_capturas where id = c1) = cat, 'aprende del último uso';

  -- Modo instante: se guarda solo.
  update public.fin_captura_config set modo = 'instante';
  insert into public.fin_capturas (via, origen_id, remitente, asunto, texto)
  values ('notificacion', 'zz-n2', 'com.bcp.innovacxion.yapeapp', 'Confirmación de Pago',
          'Yape! Carlos Demo te envió un pago por S/ 7.00. El cód. de seguridad es: 456')
  returning id into c1;
  assert (select estado from public.fin_capturas where id = c1) = 'guardado', 'instante guarda';
  assert (select m.tipo from public.movimientos m join public.fin_capturas c
            on c.movimiento_id = m.id where c.id = c1) = 'ingreso', 'yape es ingreso';
  assert (select texto from public.fin_capturas where id = c1) = '', 'lo entendido no guarda texto';

  -- Lo no entendido guarda el texto, sin códigos.
  insert into public.fin_capturas (via, origen_id, remitente, asunto, texto)
  values ('notificacion', 'zz-n3', 'com.bcp.innovacxion.yapeapp', 'Aviso',
          'Formato nuevo S/ raro. Tu código de seguridad es 4821')
  returning id into c1;
  select estado into e from public.fin_capturas where id = c1;
  assert e = 'no_entendido', 'formato raro: ' || e;
  assert (select texto from public.fin_capturas where id = c1) not like '%4821%', 'sin código';

  raise exception 'TESTS_OK';
end $$;
