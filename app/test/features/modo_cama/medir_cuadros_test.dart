import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/modo_cama/application/conversacion_cama.dart';
import 'package:matix/features/modo_cama/application/puertos_cama.dart';
import 'package:matix/features/modo_cama/presentation/modo_cama_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes_cama.dart';

/// Cuántos cuadros pide la pantalla en un minuto.
Future<int> cuadrosEnUnMinuto(WidgetTester tester) async {
  var n = 0;
  for (var i = 0; i < 3750; i++) {
    if (tester.binding.hasScheduledFrame) n++;
    await tester.pump(const Duration(milliseconds: 16));
  }
  return n;
}

void main() {
  testWidgets('cuadros por minuto: recién abierto, atenuado y dormido', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final voz = FakeVoz();
    final p = PuertosCama(
      oido: FakeOido(voz, []),
      voz: voz,
      preguntar: (_) async => const RespuestaCama(''),
      meVoyADormir: () async {},
      guardarCierre: (_, _) async {},
      anotar: (_) async {},
    );
    final c = ConversacionCama(p);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          puertosCamaProvider.overrideWithValue(p),
          primeroMananaCamaProvider.overrideWith((_) async => null),
          conversacionCamaProvider.overrideWith((_) => c),
        ],
        child: const MaterialApp(home: ModoCamaScreen()),
      ),
    );
    final abierto = await cuadrosEnUnMinuto(tester);
    final atenuado = await cuadrosEnUnMinuto(tester); // pasó de 45 s
    c.estado.value = c.estado.value.copyWith(oscuro: true);
    await tester.pump(const Duration(seconds: 2));
    final dormido = await cuadrosEnUnMinuto(tester);
    final dormido2 = await cuadrosEnUnMinuto(tester);
    // ignore: avoid_print
    print(
      'CUADROS abierto=$abierto atenuado=$atenuado dormido=$dormido dormido2=$dormido2',
    );
    // Antes de la ronda 3: 3750 en los tres (Matix respiraba sin parar).
    expect(atenuado, lessThanOrEqualTo(2));
    expect(dormido2, lessThanOrEqualTo(2));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
