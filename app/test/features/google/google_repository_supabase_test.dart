// Google Calendar por la Edge Function `google-calendar`: lectura del estado
// y errores legibles (las llamadas reales se prueban contra la función).

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/google/data/google_repository.dart';

void main() {
  test('estado de la Edge Function → GoogleStatus', () {
    final s = GoogleStatus.fromJson({
      'configurado': true,
      'conectado': true,
      'email': 'cuenta@ejemplo.com',
      'scopes': ['https://www.googleapis.com/auth/calendar.events'],
      'tiene_escritura': true,
      'conectado_en': '2026-12-10T20:00:00Z',
      'ultimo_sync_en': null,
    });
    expect(s.conectado, isTrue);
    expect(s.tieneEscritura, isTrue);
    expect(s.ultimoSyncEn, isNull);
  });

  test('resumen del sync', () {
    final r = GoogleSyncResumen.fromJson({
      'email': 'cuenta@ejemplo.com',
      'creados': 3,
      'actualizados': 1,
      'mandados_a_papelera': 0,
      'total_remoto': 12,
      'empujados_a_google': 5,
    });
    expect(r.creados, 3);
    expect(r.empujadosAGoogle, 5);
  });

  test('errores de la función llegan con su mensaje', () {
    final e = GoogleRepositorySupabase.errorDeFuncion(
      409,
      {'error': 'La conexión con Google venció. Vuelve a conectar Google.'},
    );
    expect(e.statusCode, 409);
    expect(e.message, contains('Vuelve a conectar'));
    expect(
      GoogleRepositorySupabase.errorDeFuncion(502, 'html raro').message,
      'No pude hablar con Google. Inténtalo en un rato.',
    );
  });
}
