// "Ya pagué" nunca anota plata solo: abre Matix y pregunta.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/notificaciones/plan_avisos.dart';
import 'package:matix/features/avisos/presentation/confirmar_pago_aviso.dart';

final _luz = PagoAviso(
  id: 'p1',
  nombre: 'Luz',
  monto: 120,
  fecha: DateTime.utc(2027, 1, 6),
);

void main() {
  test('Ya pagué abre la app (no se atiende en el fondo)', () {
    expect(AccionNotif.abrenApp, contains(AccionNotif.pague));
  });

  test('textos de la confirmación', () {
    final t = textoConfirmarPago(_luz, '2027-01-06');
    expect(t.titulo, '¿Ya pagaste Luz?');
    expect(
      t.cuerpo,
      'S/ 120.00, del 6 de enero. Lo anoto en Plata como pagado.',
    );
    expect(t.si, 'Sí, ya pagué');
    final c = textoConfirmarPago(
      PagoAviso(
        id: 'p2',
        nombre: 'Sueldo',
        monto: 2500,
        fecha: DateTime.utc(2027, 1, 8),
        esIngreso: true,
      ),
      '2027-01-08',
    );
    expect(c.titulo, '¿Ya recibiste Sueldo?');
    expect(textoConfirmarPago(null, null).titulo, '¿Ya hiciste este pago?');
  });

  Future<bool?> abrir(
    WidgetTester tester,
    String boton,
    List<int> llamadas,
  ) async {
    bool? r;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => TextButton(
            onPressed: () async {
              r = await confirmarPagoDeAviso(
                ctx,
                payload: _luz.payload,
                pagos: () async => [_luz],
                registrar: () async => llamadas.add(1),
              );
            },
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('¿Ya pagaste Luz?'), findsOneWidget);
    await tester.tap(find.text(boton));
    await tester.pumpAndSettle();
    return r;
  }

  testWidgets('Todavía no: no anota nada', (tester) async {
    final llamadas = <int>[];
    expect(await abrir(tester, 'Todavía no', llamadas), isFalse);
    expect(llamadas, isEmpty);
  });

  testWidgets('Sí, ya pagué: recién ahí se anota', (tester) async {
    final llamadas = <int>[];
    expect(await abrir(tester, 'Sí, ya pagué', llamadas), isTrue);
    expect(llamadas, [1]);
  });
}
