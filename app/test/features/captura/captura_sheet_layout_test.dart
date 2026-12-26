import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/features/captura/presentation/captura_sheet.dart';
import 'package:matix/theme/matix_colors.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// La hoja abierta como la abre el botón Matix, en un teléfono de
/// [tam] con [abajo] de inset del sistema y [teclado] de teclado.
Future<void> _abrir(
  WidgetTester t, {
  required Size tam,
  double abajo = 0,
  double teclado = 0,
}) async {
  SharedPreferences.setMockInitialValues({});
  await initializeDateFormatting('es');
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  t.view.viewPadding = FakeViewPadding(bottom: abajo, top: 47);
  t.view.padding = FakeViewPadding(bottom: abajo, top: 47);
  t.view.viewInsets = FakeViewPadding(bottom: teclado);
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Builder(
          builder: (c) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => abrirCaptura(c),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('abrir'));
  await t.pumpAndSettle();
}

void main() {
  for (final b in Brightness.values) {
    testWidgets('390x844 (${b.name}): abre sin foco y lo principal entra '
        'sin desplazar', (t) async {
      MatixColors.usar(b);
      addTearDown(() => MatixColors.usar(Brightness.light));
      await _abrir(t, tam: const Size(390, 844), abajo: 34);
      expect(t.takeException(), isNull);
      // Sin foco: el teclado no se abre solo.
      final campo = t.widget<TextField>(find.byType(TextField));
      expect(campo.autofocus, isFalse);
      expect(campo.focusNode?.hasFocus ?? false, isFalse);
      expect(
        FocusManager.instance.primaryFocus?.context?.widget,
        isNot(isA<EditableText>()),
      );
      // Campo, micrófono, tipos, Pregúntale y Guardar dentro de la pantalla.
      for (final f in [
        find.byType(TextField),
        find.byTooltip('Dictar'),
        find.text('Tarea'),
        find.text('Entreno'),
        find.text('Pregúntale a Matix'),
        find.widgetWithText(FilledButton, 'Guardar'),
      ]) {
        expect(f, findsOneWidget);
        expect(t.getRect(f).bottom, lessThanOrEqualTo(844 - 34), reason: '$f');
      }
      // Pregúntale entero a la vista, no escondido detrás de Guardar.
      expect(
        t.getRect(find.text('Pregúntale a Matix')).bottom,
        lessThanOrEqualTo(
          t.getRect(find.widgetWithText(FilledButton, 'Guardar')).top,
        ),
      );
    });
  }

  for (final abajo in [0.0, 24.0]) {
    testWidgets('360x800 con $abajo abajo y teclado: Guardar queda encima '
        'del teclado y se baja hasta Pregúntale', (t) async {
      await _abrir(t, tam: const Size(360, 800), abajo: abajo, teclado: 300);
      expect(t.takeException(), isNull);
      final guardar = find.widgetWithText(FilledButton, 'Guardar');
      expect(t.getRect(guardar).bottom, lessThanOrEqualTo(800 - 300));
      await t.scrollUntilVisible(
        find.text('Pregúntale a Matix'),
        80,
        scrollable: find.byType(Scrollable).last,
      );
      expect(
        t.getRect(find.text('Pregúntale a Matix')).bottom,
        lessThanOrEqualTo(t.getRect(guardar).top),
      );
    });
  }
}
