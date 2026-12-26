import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/eventos/providers/eventos_providers.dart';
import 'package:matix/features/hoy/presentation/hoy_screen.dart';
import 'package:matix/features/hoy/providers/avisos_hoy_providers.dart';
import 'package:matix/features/tareas/domain/tarea.dart';
import 'package:matix/features/tareas/providers/tareas_providers.dart';
import 'package:matix/screens/agenda_screen.dart';
import 'package:matix/screens/home_shell.dart';
import 'package:matix/theme/matix_colors.dart';
import 'package:matix/theme/matix_spacing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Teléfonos de la prueba del iPhone (25-dic): tamaño e inset de abajo.
const _telefonos = [
  (Size(390, 844), 34.0), // iPhone con indicador de inicio
  (Size(360, 800), 0.0), // Android con botones
  (Size(360, 800), 24.0), // Android con gestos
];

/// Monta [pestana] como en el HomeShell: Scaffold con extendBody y la
/// barra real abajo, en un teléfono de [tam] con [abajo] de inset.
Future<void> _montar(
  WidgetTester t,
  Widget pestana, {
  required Size tam,
  required double abajo,
}) async {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  t.view.viewPadding = FakeViewPadding(top: 47, bottom: abajo);
  t.view.padding = FakeViewPadding(top: 47, bottom: abajo);
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        tareasProvider.overrideWith((ref) async => const <Tarea>[]),
        eventosProvider.overrideWith((ref) async => const <Evento>[]),
        avisosHoyProvider.overrideWith((ref) async => const []),
      ],
      child: MaterialApp(
        home: Scaffold(
          extendBody: true,
          body: pestana,
          bottomNavigationBar: barraNavegacionParaPrueba(),
        ),
      ),
    ),
  );
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Dónde empieza la barra de abajo (y lo que sobresale el círculo).
double _techoBarra(WidgetTester t) {
  final barra = t.widget<Scaffold>(find.byType(Scaffold).first);
  return t.getRect(find.byWidget(barra.bottomNavigationBar!)).top -
      MatixLayout.salienteMatix;
}

/// El espacio final de la lista principal cubre la barra entera.
void _listaLibre(WidgetTester t, double alto) {
  final lista = t.widget<ListView>(find.byType(ListView).first);
  final abajo = lista.padding!.resolve(TextDirection.ltr).bottom;
  expect(
    abajo,
    greaterThanOrEqualTo(alto - _techoBarra(t)),
    reason: 'el final de la lista queda debajo de la barra',
  );
}

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  for (final b in Brightness.values) {
    for (final (tam, abajo) in _telefonos) {
      final nombre =
          '${tam.width.round()}x${tam.height.round()} '
          'con $abajo abajo (${b.name})';

      testWidgets(
        'Hoy $nombre: "Anota algo" y el final quedan sobre la barra',
        (t) async {
          MatixColors.usar(b);
          addTearDown(() => MatixColors.usar(Brightness.light));
          await _montar(t, const HoyScreen(), tam: tam, abajo: abajo);
          expect(t.takeException(), isNull);
          final anota = t.getRect(find.text('Anota algo…').first);
          expect(anota.bottom, lessThanOrEqualTo(_techoBarra(t)));
          _listaLibre(t, tam.height);
        },
      );

      testWidgets('Agenda $nombre: el final sube por encima de la barra', (
        t,
      ) async {
        MatixColors.usar(b);
        addTearDown(() => MatixColors.usar(Brightness.light));
        await _montar(t, const AgendaScreen(), tam: tam, abajo: abajo);
        expect(t.takeException(), isNull);
        _listaLibre(t, tam.height);
      });
    }
  }
}
