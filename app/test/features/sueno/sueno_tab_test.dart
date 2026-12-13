import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/sueno/data/alarma_nativa.dart';
import 'package:matix/features/sueno/domain/horario_sueno.dart';
import 'package:matix/features/sueno/domain/registro_sueno.dart';
import 'package:matix/features/sueno/presentation/sueno_screen.dart';
import 'package:matix/features/sueno/providers/sueno_providers.dart';

void main() {
  testWidgets('Sueño muestra horario, semana y alarma', (t) async {
    t.view.physicalSize = const Size(1080, 4000);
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
}
