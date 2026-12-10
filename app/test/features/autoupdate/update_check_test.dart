import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as test_http;
import 'package:matix/features/autoupdate/data/update_service.dart';

/// Tests del UpdateService SIN cerebro: lee `app_versions` por PostgREST y
/// firma la URL del APK en el bucket privado `apks` (migración 0050).

const _url = 'https://demo.supabase.co';
const _anon = 'anon-de-prueba';

UpdateService _svc(
  List<Map<String, dynamic>> filas, {
  int buildLocal = 0,
  int statusVersiones = 200,
  int statusFirma = 200,
  List<http.Request>? log,
}) {
  final mock = test_http.MockClient((req) async {
    log?.add(req);
    if (req.url.path == '/rest/v1/app_versions') {
      return http.Response(
        statusVersiones == 200 ? json.encode(filas) : '{"message":"x"}',
        statusVersiones,
      );
    }
    if (req.url.path.startsWith('/storage/v1/object/sign/apks/')) {
      return http.Response(
        json.encode({
          'signedURL': '/object/sign/apks/matix-10-abc.apk?token=t0k',
        }),
        statusFirma,
      );
    }
    return http.Response('not found', 404);
  });
  return UpdateService(
    client: mock,
    supabaseUrl: _url,
    anonKey: _anon,
    buildLocal: buildLocal,
  );
}

Map<String, dynamic> _fila(int build) => {
      'version': '1.0.0',
      'build_number': build,
      'apk_objeto': 'matix-$build-abc.apk',
      'notas': 'release notes',
      'sha': 'abc123',
    };

void main() {
  test('build remoto mayor → HayActualizacion con URL firmada', () async {
    final log = <http.Request>[];
    final r = await _svc([_fila(10)], buildLocal: 9, log: log).chequear();
    expect(r, isA<HayActualizacion>());
    final h = r as HayActualizacion;
    expect(h.info.buildNumber, 10);
    expect(h.buildLocal, 9);
    expect(
      h.info.apkUrl,
      '$_url/storage/v1/object/sign/apks/matix-10-abc.apk?token=t0k',
    );
    // Nunca una URL pública.
    expect(h.info.apkUrl, isNot(contains('/object/public/')));
    // Usa la anon key en ambas llamadas.
    expect(log, hasLength(2));
    for (final req in log) {
      expect(req.headers['apikey'], _anon);
      expect(req.headers['Authorization'], 'Bearer $_anon');
    }
    expect(log[1].method, 'POST');
    expect(json.decode(log[1].body)['expiresIn'], UpdateService.vidaUrlSegundos);
  });

  test('comparación numérica: 10 supera a 9 (no lexicográfica)', () async {
    final r = await _svc([_fila(10)], buildLocal: 9).chequear();
    expect(r, isA<HayActualizacion>());
  });

  test('build remoto == local → Actualizado y no firma nada', () async {
    final log = <http.Request>[];
    final r = await _svc([_fila(7)], buildLocal: 7, log: log).chequear();
    expect(r, isA<Actualizado>());
    expect((r as Actualizado).buildRemoto, 7);
    expect(log, hasLength(1));
  });

  test('tabla vacía → Actualizado sin remoto', () async {
    final r = await _svc([]).chequear();
    expect(r, isA<Actualizado>());
    expect((r as Actualizado).buildRemoto, isNull);
  });

  test('401 → ChequeoFallido authInvalida', () async {
    final r = await _svc([], statusVersiones: 401).chequear();
    expect((r as ChequeoFallido).razon, RazonFallo.authInvalida);
    expect(r.detalle, contains('401'));
  });

  test('500 → ChequeoFallido errorServidor', () async {
    final r = await _svc([], statusVersiones: 500).chequear();
    expect((r as ChequeoFallido).razon, RazonFallo.errorServidor);
  });

  test('fila sin apk_objeto → ChequeoFallido parseo', () async {
    final r = await _svc([
      {'version': '1.0.0', 'build_number': 3},
    ]).chequear();
    expect((r as ChequeoFallido).razon, RazonFallo.parseo);
  });

  test('falla la firma → ChequeoFallido (no URL rota)', () async {
    final r = await _svc([_fila(10)], statusFirma: 400).chequear();
    expect((r as ChequeoFallido).razon, RazonFallo.errorServidor);
  });

  test('sin config de Supabase → sinConfig, sin red', () async {
    final svc = UpdateService(
      client: test_http.MockClient((_) async => fail('no debe llamar')),
      supabaseUrl: '',
      anonKey: '',
    );
    final r = await svc.chequear();
    expect((r as ChequeoFallido).razon, RazonFallo.sinConfig);
  });
}
