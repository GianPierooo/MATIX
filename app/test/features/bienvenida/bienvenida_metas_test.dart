import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/bienvenida/bienvenida.dart';
import 'package:matix/features/bienvenida/presentation/bienvenida_screen.dart';
import 'package:matix/theme/matix_colors.dart';
import 'package:matix/theme/matix_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Llega al paso 3 ("Elige qué quieres lograr") en un teléfono de [ancho].
Future<void> _alPaso3(
  WidgetTester t, {
  double ancho = 390,
  double alto = 844,
  double texto = 1,
  Brightness b = Brightness.light,
}) async {
  SharedPreferences.setMockInitialValues({});
  MatixColors.usar(b);
  addTearDown(() => MatixColors.usar(Brightness.light));
  t.view.physicalSize = Size(ancho, alto);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = texto;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: buildMatixTheme(b),
        home: const BienvenidaScreen(),
      ),
    ),
  );
  await t.pump(const Duration(milliseconds: 600));
  for (final b in ['Empezar', 'Siguiente']) {
    await t.tap(find.text(b).last);
    await t.pump();
    await t.pump(const Duration(milliseconds: 900));
  }
  expect(find.textContaining('Elige qué quieres lograr'), findsOneWidget);
}

void main() {
  for (final b in Brightness.values) {
    testWidgets('390 pt (${b.name}): las opciones son chips, no barras', (
      t,
    ) async {
      await _alPaso3(t, b: b);
      final pantalla = t.view.physicalSize.width;
      for (final m in kMetasBienvenida) {
        final r = t.getRect(
          find
              .ancestor(
                of: find.text(m),
                matching: find.byType(AnimatedContainer),
              )
              .first,
        );
        expect(r.width, lessThan(pantalla * 0.8), reason: '$m a todo el ancho');
        expect(
          r.left,
          greaterThanOrEqualTo(0),
          reason: '$m sale por la izquierda',
        );
        expect(
          r.right,
          lessThanOrEqualTo(pantalla),
          reason: '$m sale por la derecha',
        );
      }
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('elegir y desmarcar: se nota cuál está elegida', (t) async {
    await _alPaso3(t);
    bool elegida(String m) => t
        .widget<Semantics>(
          find
              .ancestor(
                of: find.text(m),
                matching: find.byWidgetPredicate(
                  (w) => w is Semantics && w.properties.selected != null,
                ),
              )
              .first,
        )
        .properties
        .selected!;
    expect(elegida('Ahorrar'), isFalse);
    await t.tap(find.text('Ahorrar'));
    await t.pump(const Duration(milliseconds: 300));
    expect(elegida('Ahorrar'), isTrue);
    await t.tap(find.text('Ahorrar'));
    await t.pump(const Duration(milliseconds: 300));
    expect(elegida('Ahorrar'), isFalse);
  });

  testWidgets('pantalla chica y letra grande: nada se desborda ni se sale', (
    t,
  ) async {
    await _alPaso3(t, ancho: 320, alto: 568, texto: 1.5);
    expect(t.takeException(), isNull);
    for (final m in kMetasBienvenida) {
      final r = t.getRect(find.text(m));
      expect(r.left, greaterThanOrEqualTo(0), reason: m);
      expect(r.right, lessThanOrEqualTo(320), reason: m);
    }
    expect(find.text('Siguiente'), findsWidgets);
  });

  testWidgets('tocar rápido Siguiente no se salta pasos ni se rompe', (
    t,
  ) async {
    await _alPaso3(t);
    await t.pump(const Duration(milliseconds: 600));
    await t.tap(find.text('Siguiente').last);
    await t.tap(find.text('Siguiente').last, warnIfMissed: false);
    await t.pump();
    await t.pump(const Duration(milliseconds: 900));
    expect(t.takeException(), isNull);
    expect(find.text('Te aviso a tiempo'), findsOneWidget);
  });

  testWidgets('atrás y volver: lo elegido se queda', (t) async {
    await _alPaso3(t);
    await t.tap(find.text('Leer más'));
    await t.pump(const Duration(milliseconds: 300));
    await t.binding.handlePopRoute();
    await t.pump();
    await t.pump(const Duration(milliseconds: 900));
    expect(find.text('Anota en segundos'), findsOneWidget);
    await t.tap(find.text('Siguiente').last);
    await t.pump();
    await t.pump(const Duration(milliseconds: 900));
    final sem = t.widget<Semantics>(
      find
          .ancestor(
            of: find.text('Leer más'),
            matching: find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.selected != null,
            ),
          )
          .first,
    );
    expect(sem.properties.selected, isTrue);
  });
}
