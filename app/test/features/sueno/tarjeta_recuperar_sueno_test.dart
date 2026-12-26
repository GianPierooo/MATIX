import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/sueno/application/recuperar_sueno.dart';
import 'package:matix/features/sueno/domain/recuperar_sueno.dart';
import 'package:matix/features/sueno/presentation/tarjeta_recuperar_sueno.dart';

Widget _con(SugerenciaSueno? s) => ProviderScope(
  overrides: [recuperarSuenoProvider.overrideWith((_) async => s)],
  child: const MaterialApp(home: Scaffold(body: TarjetaRecuperarSueno())),
);

void main() {
  testWidgets('siesta: Agendar siesta, Otra hora y Hoy no', (t) async {
    final ini = DateTime.utc(2026, 12, 22, 18, 10);
    await t.pumpWidget(
      _con(
        SugerenciaSueno(
          tipo: TipoSugerencia.siesta,
          titulo: 'Recupera un poco con una siesta',
          detalle: 'Anoche dormiste 4 h 31 min.',
          siesta: (inicio: ini, fin: ini.add(const Duration(minutes: 30))),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Recupera un poco con una siesta'), findsOneWidget);
    expect(find.text('Agendar siesta'), findsOneWidget);
    expect(find.text('Otra hora'), findsOneWidget);
    expect(find.text('Hoy no'), findsOneWidget);
  });

  testWidgets('salida temprano: Ir a Sueño y sin Hoy no', (t) async {
    await t.pumpWidget(
      _con(
        const SugerenciaSueno(
          tipo: TipoSugerencia.salidaTemprano,
          titulo: 'Mañana sales temprano',
          detalle: 'No alcanza.',
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Ir a Sueño'), findsOneWidget);
    expect(find.text('Hoy no'), findsNothing);
  });

  testWidgets('sin sugerencia no ocupa lugar', (t) async {
    await t.pumpWidget(_con(null));
    await t.pumpAndSettle();
    expect(find.byType(Material), findsWidgets);
    expect(find.text('Hoy no'), findsNothing);
    expect(t.getSize(find.byType(TarjetaRecuperarSueno)), Size.zero);
  });
}
