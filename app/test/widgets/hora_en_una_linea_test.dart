import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/formatos.dart';
import 'package:matix/widgets/hora_en_una_linea.dart';

void main() {
  test('una sola forma corta de hora: am / pm', () {
    expect(horaMatix(DateTime(2026, 12, 23, 13, 23)), '1:23 pm');
    expect(horaMatix(DateTime(2026, 12, 23, 0, 5)), '12:05 am');
  });

  testWidgets('la hora más larga cabe en una línea en la columna de Agenda',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: anchoColumnaHora,
                child: HoraEnUnaLinea(
                  horaMatix(DateTime(2026, 12, 23, 23, 45)),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final t = find.text('11:45 pm');
    expect(t, findsOneWidget);
    // Una línea de 13 px (antes "1:23 p. m." saltaba a dos).
    expect(tester.getSize(t).height, lessThan(24));
    expect(tester.getRect(t).right, lessThanOrEqualTo(anchoColumnaHora + 0.5));
    expect(tester.takeException(), isNull);
  });
}
