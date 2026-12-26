import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/push/data/push_repository.dart';

/// Lo puro del repo de push (FCM) contra Supabase.
void main() {
  group('PushRepositorySupabase (puras)', () {
    test('filaToken arma la fila de device_tokens en UTC', () {
      final f = PushRepositorySupabase.filaToken(
        'tok-9',
        'ios',
        DateTime.utc(2026, 12, 10, 15, 30),
      );
      expect(f['token'], 'tok-9');
      expect(f['plataforma'], 'ios');
      expect(f['actualizado_en'], '2026-12-10T15:30:00.000Z');
    });

    test('resumenPrueba normaliza la respuesta de la Edge Function', () {
      expect(
        PushRepositorySupabase.resumenPrueba({
          'enviados': 2,
          'fallidos': 1,
          'detalle': ['ok'],
        }),
        {
          'enviados': 2,
          'fallidos': 1,
          'detalle': ['ok'],
        },
      );
      expect(PushRepositorySupabase.resumenPrueba(null), {
        'enviados': 0,
        'fallidos': 0,
        'detalle': const [],
      });
    });
  });
}
