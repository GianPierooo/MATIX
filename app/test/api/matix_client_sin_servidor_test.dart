import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:matix/api/matix_client.dart';

void main() {
  group('MatixClient sin servidor', () {
    test('falla al instante sin hacer ninguna petición', () async {
      var llamadas = 0;
      final inner = MockClient((_) async {
        llamadas++;
        return http.Response('{}', 200);
      });
      final c = MatixClient(inner: inner, habilitado: false);
      for (final op in <Future<Object?> Function()>[
        () => c.getOne('/api/v1/horario'),
        () => c.getList('/api/v1/memoria'),
        () => c.post('/api/v1/rollover/decidir', const {}),
        () => c.patch('/api/v1/nudges', const {}),
        () => c.delete('/api/v1/spotify/disconnect'),
      ]) {
        await expectLater(
          op(),
          throwsA(
            isA<MatixApiException>().having((e) => e.statusCode, 'status', 0),
          ),
        );
      }
      expect(llamadas, 0);
      final pc = await c.estadoPc();
      expect(pc.conectada, isFalse);
      expect(pc.error, isNotNull);
      expect(llamadas, 0);
    });

    test('con un cliente inyectado sigue llamando', () async {
      var llamadas = 0;
      final inner = MockClient((_) async {
        llamadas++;
        return http.Response('{"ok": true}', 200);
      });
      final r = await MatixClient(inner: inner).getOne('/api/v1/x');
      expect(r['ok'], isTrue);
      expect(llamadas, 1);
    });
  });
}
