import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/idioma_app.dart';

Widget _app(Widget home) => MaterialApp(
  locale: localeMatix,
  supportedLocales: localesMatix,
  localizationsDelegates: delegadosIdioma,
  home: home,
);

void main() {
  testWidgets('textos del sistema en español y semana desde el lunes', (
    tester,
  ) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (c) {
            ctx = c;
            return const Scaffold();
          },
        ),
      ),
    );
    final l = MaterialLocalizations.of(ctx);
    expect(l.backButtonTooltip, isNot('Back'));
    expect(l.popupMenuLabel, isNot('Popup menu'));
    expect(l.cancelButtonLabel.toLowerCase(), 'cancelar');
    // 1 = lunes.
    expect(l.firstDayOfWeekIndex, 1);

    showDatePicker(
      context: ctx,
      initialDate: DateTime(2026, 12, 23),
      firstDate: DateTime(2026),
      lastDate: DateTime(2027),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('diciembre'), findsWidgets);
    expect(find.text('December 2026'), findsNothing);
  });

  test('la app usa el idioma de Perú', () {
    final main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('locale: localeMatix'));
    expect(main, contains('localizationsDelegates: delegadosIdioma'));
    expect(main, contains('supportedLocales: localesMatix'));
  });
}
