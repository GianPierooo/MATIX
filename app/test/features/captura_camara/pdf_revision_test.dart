import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/captura_camara/presentation/revision_movimientos_screen.dart';
import 'package:matix/features/finanzas/providers/movimientos_providers.dart';
import 'package:matix/features/captura_camara/application/movimientos_leidos_controller.dart';
import 'package:matix/features/captura_camara/domain/lectura_local.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';

/// Revisión antes de guardar: tabla de movimientos, apunte con título y
/// avisos de foto. Textos INVENTADOS.
void main() {
  final hoy = DateTime(2026, 12, 26);

  test('la tabla deja sin marcar lo que ya está registrado', () {
    const texto = '''
ESTADO DE CUENTA   BANCO EJEMPLO
02/12   PAGO SERVICIO LUZ   120.50
05/12   COMPRA SUPERMERCADO EJEMPLO   245.90
08/12   RETIRO CAJERO   200.00
''';
    final existentes = [
      Movimiento(
        id: '1',
        tipo: TipoMovimiento.gasto,
        monto: 245.90,
        categoria: 'Otros',
        fecha: DateTime(2026, 12, 6),
        nota: '',
        creadoEn: DateTime(2026, 12, 6),
        actualizadoEn: DateTime(2026, 12, 6),
      ),
    ];
    final filas = filasDeTexto(texto, hoy, existentes);
    expect(filas, hasLength(3));
    expect(filas.map((f) => f.marcada).toList(), [true, false, true]);
    expect(filas[1].leido.yaRegistrado, isTrue);
  });

  test('apunte: título del nombre del PDF o del primer renglón', () {
    expect(
      tituloYCuerpo('Resumen\nTexto largo del apunte', sugerido: 'Clase_3.PDF'),
      ('Clase 3', 'Resumen\nTexto largo del apunte'),
    );
    expect(
      tituloYCuerpo('123\nResumen de fisica\nmas texto'),
      ('Resumen de fisica', '123\nResumen de fisica\nmas texto'),
    );
    // Un renglón corto queda como antes: solo título.
    expect(tituloYCuerpo('comprar pan'), ('comprar pan', ''));
    final largo = 'a' * 120;
    expect(tituloYCuerpo('$largo\nsigue').$1.length, lessThanOrEqualTo(80));
  });

  test('lista con viñetas: el encabezado no es tarea', () {
    final t = tareasDeTexto(
      'Pendientes de la semana\n- Comprar pan\n- Llamar al tecnico',
      hoy,
    );
    expect(t.map((x) => x.titulo), hasLength(2));
  });

  test('foto: avisa si leyó muy poco o si hay dos boletas', () {
    expect(avisoFoto('ab 12'), contains('borrosa'));
    expect(avisoFoto('Una nota normal con bastante texto para leer'), isNull);
    const dos = '''
COMERCIAL UNO RUC 20100070970
TOTAL 43.00
COMERCIAL DOS RUC 20100070971
TOTAL 12.50
''';
    expect(avisoFoto(dos), contains('más de una boleta'));
  });

  testWidgets('pantalla: quitar una fila y cambiar gasto por ingreso '
      '(320 px de ancho)', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const texto = '''
ESTADO DE CUENTA   BANCO EJEMPLO
02/12   PAGO SERVICIO LUZ CON UNA DESCRIPCION MUY LARGA   1,120.50
05/12   COMPRA SUPERMERCADO EJEMPLO   245.90
08/12   RETIRO CAJERO   200.00
''';
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          movimientosListProvider.overrideWith((ref) async => const []),
        ],
        child: const MaterialApp(
          home: RevisionMovimientosScreen(texto: texto),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Leí 3 movimientos'), findsOneWidget);
    expect(find.text('Guardar 3 movimientos'), findsOneWidget);
    await tester.tap(find.byTooltip('Quitar').first);
    await tester.pumpAndSettle();
    expect(find.text('Guardar 2 movimientos'), findsOneWidget);
    await tester.tap(find.text('- S/ 245.90'));
    await tester.pumpAndSettle();
    expect(find.text('+ S/ 245.90'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
