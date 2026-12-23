import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/sueno/data/alarma_nativa.dart';
import 'package:matix/features/sueno/domain/avisos_sueno.dart';
import 'package:matix/features/sueno/domain/horario_sueno.dart';
import 'package:matix/features/sueno/domain/registro_sueno.dart';
import 'package:matix/features/sueno/presentation/sueno_screen.dart';
import 'package:matix/features/sueno/providers/sueno_providers.dart';

void main() {
  testWidgets('Sueño muestra horario, semana y alarma', (t) async {
    t.view.physicalSize = const Size(1080, 9000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          horarioSuenoProvider.overrideWith((_) async => HorarioSueno({})),
          nochesSuenoProvider.overrideWith((_) async => <NocheSueno>[]),
          estadoAlarmaProvider.overrideWith(
            (_) async => const EstadoAlarma(
              tipo: TipoAlarma.android,
              autorizada: false,
              pantallaCompleta: true,
              notificaciones: true,
            ),
          ),
        ],
        child: const MaterialApp(home: SuenoScreen()),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Anoche'), findsOneWidget);
    expect(find.text('TU SEMANA'), findsOneWidget);
    expect(find.text('Alarma de despertar'), findsOneWidget);
    expect(find.text('Dar permiso'), findsOneWidget);
    expect(find.textContaining('Me duermo 10 pm'), findsNWidgets(7));
  });
  testWidgets('Sin hora de dormir: Anoche dice qué falta y deja completar; '
      'las noches viejas, una por una', (t) async {
    t.view.physicalSize = const Size(1080, 9000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final anoche = nocheDeDespertar(DateTime.now());
    NocheSueno solo(DateTime noche) => NocheSueno(
      noche: noche,
      // 6:05 am de Lima del día siguiente.
      despertado: noche.add(const Duration(days: 1, hours: 11, minutes: 5)),
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          horarioSuenoProvider.overrideWith((_) async => HorarioSueno({})),
          nochesSuenoProvider.overrideWith(
            (_) async => [
              solo(anoche),
              solo(anoche.subtract(const Duration(days: 2))),
              solo(anoche.subtract(const Duration(days: 3))),
            ],
          ),
          estadoAlarmaProvider.overrideWith(
            (_) async => const EstadoAlarma(
              tipo: TipoAlarma.android,
              autorizada: true,
              pantallaCompleta: true,
              notificaciones: true,
            ),
          ),
        ],
        child: const MaterialApp(home: SuenoScreen()),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Sin dato'), findsOneWidget);
    expect(
      find.text('Te levantaste a las 6:05 am; falta a qué hora te dormiste'),
      findsOneWidget,
    );
    expect(find.text('TE FALTAN 2 NOCHES POR COMPLETAR'), findsOneWidget);
    expect(find.text('10 pm · tu horario'), findsOneWidget);

    // Completar abre la pregunta de anoche.
    await t.tap(find.text('Completar'));
    await t.pumpAndSettle();
    expect(find.text('Falta tu hora de dormir'), findsOneWidget);
    expect(find.text('10 pm · tu horario'), findsNWidgets(2));
  });
}
