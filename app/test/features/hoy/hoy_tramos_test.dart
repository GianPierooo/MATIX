import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/core/reloj.dart';
import 'package:matix/theme/matix_colors.dart';
import 'package:matix/features/eventos/providers/eventos_providers.dart';
import 'package:matix/features/hoy/presentation/hoy_screen.dart';
import 'package:matix/features/hoy/providers/avisos_hoy_providers.dart';
import 'package:matix/features/tareas/providers/tareas_providers.dart';
import 'package:matix/features/tareas/domain/tarea.dart';
import 'package:matix/features/eventos/domain/evento.dart';

class _RelojFijo extends RelojMinuto {
  _RelojFijo(this.t);
  final DateTime t;
  @override
  DateTime build() => t;
  void mover(DateTime n) => state = n;
}

_RelojFijo? _reloj;

// Lima = UTC-5.
DateTime lima(int h, [int m = 0]) => DateTime.utc(2026, 12, 11, h + 5, m);

final _tarea = Tarea(
  id: 'a',
  titulo: 'Llamar al banco',
  venceEn: lima(23),
  creadaEn: DateTime.utc(2026),
  actualizadaEn: DateTime.utc(2026),
);

Future<void> pintar(WidgetTester t, DateTime hora) async {
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        relojMinutoProvider.overrideWith(() => _reloj = _RelojFijo(hora)),
        tareasProvider.overrideWith((ref) async => [_tarea]),
        eventosProvider.overrideWith((ref) async => const <Evento>[]),
        avisosHoyProvider.overrideWith((ref) async => const []),
      ],
      child: const MaterialApp(home: HoyScreen()),
    ),
  );
  await t.pump(const Duration(seconds: 2));
}

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  testWidgets('de noche el cierre del día va arriba de lo que toca', (t) async {
    await pintar(t, lima(21));
    expect(find.text('Cierre del día'), findsOneWidget);
    expect(find.text('Llamar al banco'), findsOneWidget);
    expect(
      t.getTopLeft(find.text('Cierre del día')).dy,
      lessThan(t.getTopLeft(find.text('Llamar al banco')).dy),
    );
  });

  testWidgets('el tramo nuevo espera a que suelte la pantalla', (t) async {
    await pintar(t, lima(18, 59));
    expect(find.text('Cierre del día'), findsNothing);
    final dedo = await t.startGesture(
      t.getCenter(find.text('Llamar al banco')),
    );
    _reloj!.mover(lima(19));
    await t.pump();
    expect(find.text('Cierre del día'), findsNothing);
    await dedo.cancel();
    await t.pump(const Duration(seconds: 5));
    expect(find.text('Cierre del día'), findsNothing);
    await t.pump(const Duration(seconds: 30));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Cierre del día'), findsOneWidget);
  });

  testWidgets('de mañana no hay cierre del día', (t) async {
    await pintar(t, lima(8));
    expect(find.text('Cierre del día'), findsNothing);
  });

  for (final b in Brightness.values) {
    for (final h in [2, 8, 12, 18, 21]) {
      testWidgets('a 320 px en ${b.name} a las $h:00 no se desborda', (
        t,
      ) async {
        MatixColors.usar(b);
        addTearDown(() => MatixColors.usar(Brightness.light));
        t.view.physicalSize = const Size(320, 640);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await pintar(t, lima(h));
        expect(t.takeException(), isNull);
        expect(find.text('Llamar al banco'), findsOneWidget);
      });
    }
  }
}
