import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/core/errores_legibles.dart';
import 'package:matix/features/tareas/domain/mover_tareas.dart';
import 'package:matix/features/tareas/domain/tarea.dart';
import 'package:matix/features/tareas/presentation/widgets/tarea_tile.dart';

/// Mediodía de Lima (UTC-5) del día dado, como instante.
DateTime _lima(int y, int m, int d, [int h = 12, int min = 0]) =>
    DateTime.utc(y, m, d, h + 5, min);

Tarea _t({DateTime? vence, DateTime? bloqueIni, DateTime? bloqueFin}) => Tarea(
  id: 't1',
  titulo: 'Informe',
  venceEn: vence,
  bloqueInicio: bloqueIni,
  bloqueFin: bloqueFin,
  creadaEn: DateTime.utc(2026, 12, 1),
  actualizadaEn: DateTime.utc(2026, 12, 1),
);

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  group('posponer no adelanta la entrega', () {
    // Domingo 13 dic 2026, 10:00 en Lima.
    final ahora = _lima(2026, 12, 13, 10);

    test('con bloque hoy y entrega el viernes: solo suelta el bloque', () {
      final t = _t(
        vence: _lima(2026, 12, 18, 23, 59),
        bloqueIni: _lima(2026, 12, 13, 15),
        bloqueFin: _lima(2026, 12, 13, 16),
      );
      final c = cambiosPosponer(t, ahora);
      expect(c.containsKey('vence_en'), isFalse);
      expect(c['bloque_inicio'], isNull);
      expect(c['bloque_fin'], isNull);
      expect(c['veces_reprogramada'], 1);
    });

    test('sin bloque: pasa al día siguiente como siempre', () {
      final t = _t(vence: _lima(2026, 12, 13, 17));
      final c = cambiosPosponer(t, ahora);
      final v = DateTime.parse(c['vence_en'] as String);
      expect(v, _lima(2026, 12, 14, 17));
    });

    test('con bloque y entrega hoy: la entrega sí se mueve a mañana', () {
      final t = _t(
        vence: _lima(2026, 12, 13, 18),
        bloqueIni: _lima(2026, 12, 13, 15),
        bloqueFin: _lima(2026, 12, 13, 16),
      );
      final c = cambiosPosponer(t, ahora);
      expect(c.containsKey('vence_en'), isTrue);
    });
  });

  group('check de la fila', () {
    Widget app(TareaTile tile) =>
        MaterialApp(home: Scaffold(body: tile));

    testWidgets('un doble toque no completa y reabre', (t) async {
      final valores = <bool>[];
      await t.pumpWidget(
        app(
          TareaTile(
            tarea: _t(),
            onTap: () {},
            onToggleCompletada: (v) async {
              valores.add(v);
              await Future<void>.delayed(const Duration(milliseconds: 50));
            },
          ),
        ),
      );
      final check = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.checked != null,
      );
      expect(check, findsWidgets);
      await t.tap(check.first);
      await t.pump();
      await t.tap(check.first);
      await t.pump(const Duration(milliseconds: 100));
      expect(valores, [true]);
    });

    testWidgets('si guardar falla, la fila vuelve a pendiente y avisa',
        (t) async {
      await t.pumpWidget(
        app(
          TareaTile(
            tarea: _t(),
            onTap: () {},
            onToggleCompletada: (v) async =>
                throw const SocketException('sin red'),
          ),
        ),
      );
      final check = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.checked != null,
      );
      await t.tap(check.first);
      await t.pump();
      await t.pump();
      expect(find.textContaining(kSinConexion), findsOneWidget);
      final s = t.widget<Semantics>(check.first);
      expect(s.properties.checked, isFalse);
    });
  });
}
