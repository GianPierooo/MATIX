import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:matix/features/push/application/rendicion_cuentas_background.dart';

/// El handler de background de los botones de acción NO debe lanzar nunca:
/// rompería el isolate del SO de notificaciones y el siguiente push no se
/// entregaría. Tests verifican el contrato puro:
///   - Tarea vacía / acción desconocida → no toca la red.
///   - Acciones válidas → Supabase (RPC o la tarea) con el body correcto.
///   - Endpoint que falla → tragar el error sin crashear.
void main() {
  test('handler ignora tareaId vacío', () async {
    var llamado = false;
    final fake = MockClient((_) async {
      llamado = true;
      return http.Response('{}', 200);
    });
    await manejarTapRendicionCuentas(
      tareaId: '',
      accion: 'hecho',
      cliente: fake,
    );
    expect(llamado, isFalse);
  });

  test('handler ignora acción desconocida', () async {
    var llamado = false;
    final fake = MockClient((_) async {
      llamado = true;
      return http.Response('{}', 200);
    });
    await manejarTapRendicionCuentas(
      tareaId: 't1',
      accion: 'borrar',
      cliente: fake,
    );
    expect(llamado, isFalse);
  });

  test('hecho llama a la RPC de Supabase y mañana busca la tarea', () async {
    final pedidos = <String>[];
    final fake = MockClient((req) async {
      pedidos.add('${req.method} ${req.url.path}');
      if (req.method == 'GET') return http.Response('[]', 200);
      expect(json.decode(req.body), {'p_id': 't1'});
      return http.Response('{"ok":true}', 200);
    });
    for (final a in ['hecho', 'manana']) {
      await manejarTapRendicionCuentas(
        tareaId: 't1',
        accion: a,
        cliente: fake,
        supabaseUrl: 'https://falso.supabase.co',
      );
    }
    expect(pedidos, [
      'POST /rest/v1/rpc/completar_tarea',
      'GET /rest/v1/tareas',
    ]);
  });

  test(
    'handler traga errores HTTP sin crashear (clave en background)',
    () async {
      final fake = MockClient((_) async => http.Response('boom', 500));
      // No lanza, aunque el server devuelva 500.
      await manejarTapRendicionCuentas(
        tareaId: 't1',
        accion: 'hecho',
        cliente: fake,
      );
    },
  );

  test('handler traga timeouts sin crashear', () async {
    final fake = MockClient(
      (_) async => Future.delayed(
        const Duration(seconds: 5),
        () => http.Response('{}', 200),
      ),
    );
    // Timeout 100ms < delay 5s → debería tragar el TimeoutException.
    await manejarTapRendicionCuentas(
      tareaId: 't1',
      accion: 'hecho',
      cliente: fake,
      timeout: const Duration(milliseconds: 100),
    );
  });
}
