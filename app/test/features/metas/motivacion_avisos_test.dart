// Datos inventados: nada de lo que Gian escribe en sus porqués va a tests.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart' show limaAInstante;
import 'package:matix/core/notificaciones/plan_avisos.dart';
import 'package:matix/core/notificaciones/preferencias_notif.dart';

DateTime lima(int a, int m, int d, int h) =>
    limaAInstante(DateTime.utc(a, m, d, h));

void main() {
  final ahora = lima(2026, 12, 14, 15);
  final motiv = {
    DateTime.utc(2026, 12, 15): 'Texto de prueba uno',
    DateTime.utc(2026, 12, 16): 'Texto de prueba dos!',
  };

  test('lineaMotivacion por día de Lima, con punto final', () {
    expect(
      lineaMotivacion(lima(2026, 12, 15, 7), motiv),
      'Para hoy: Texto de prueba uno.',
    );
    expect(
      lineaMotivacion(lima(2026, 12, 16, 7), motiv),
      'Para hoy: Texto de prueba dos!',
    );
    expect(lineaMotivacion(lima(2026, 12, 17, 7), motiv), isNull);
  });

  List<SolicitudAviso> resumenes(Map<DateTime, String> m) => planSincronizado(
    tareas: const [],
    eventos: const [],
    prefs: const PreferenciasNotif(),
    ahora: ahora,
    motivaciones: m,
  ).where((s) => s.payload == 'manana').toList();

  test('el resumen de la mañana la suma al final, sin otro aviso', () {
    final con = resumenes(motiv);
    final sin = resumenes(const {});
    expect(con.length, sin.length);
    expect(con.first.id, idResumenManana(0));
    expect(con.first.cuerpo, endsWith('Para hoy: Texto de prueba uno.'));
    expect(sin.first.cuerpo, isNot(contains('Para hoy')));
  });

  test('con Lo importante de hoy también va', () {
    final r = planSincronizado(
      tareas: const [],
      eventos: const [],
      prefs: const PreferenciasNotif(),
      ahora: ahora,
      motivaciones: motiv,
      loImportante: LoImportante(
        dia: DateTime.utc(2026, 12, 15),
        titulos: const ['A', 'B'],
      ),
    ).firstWhere((s) => s.id == idResumenManana(0));
    expect(r.cuerpo, contains('Lo importante hoy'));
    expect(r.cuerpo, endsWith('Para hoy: Texto de prueba uno.'));
    expect(r.lineas, contains('Para hoy: Texto de prueba uno.'));
  });
}
