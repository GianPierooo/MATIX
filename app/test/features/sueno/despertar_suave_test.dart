import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/sueno/data/alarma_nativa.dart';
import 'package:matix/features/sueno/domain/horario_sueno.dart';
import 'package:matix/features/sueno/domain/registro_sueno.dart';
import 'package:matix/features/sueno/presentation/sueno_screen.dart';
import 'package:matix/features/sueno/providers/sueno_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _canal = MethodChannel('dev.matix.matix/alarma');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final llamadas = <MethodCall>[];

  setUp(() {
    llamadas.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_canal, (c) async {
          llamadas.add(c);
          return switch (c.method) {
            'programar' => 1,
            'muestraSuave' => true,
            _ => true,
          };
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_canal, null);
  });

  test('apagado de fábrica y se guarda', () async {
    SharedPreferences.setMockInitialValues({});
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final p = await c.read(prefsSuenoProvider.future);
    expect(p.suave, isFalse);
    expect(p.muestraSuave, isFalse);
    await c
        .read(prefsSuenoProvider.notifier)
        .guardar(p.copyWith(suave: true, muestraSuave: true));
    final c2 = ProviderContainer();
    addTearDown(c2.dispose);
    final p2 = await c2.read(prefsSuenoProvider.future);
    expect(p2.suave, isTrue);
    expect(p2.muestraSuave, isTrue);
  });

  test('la alarma nativa recibe el despertar suave', () async {
    await const AlarmaNativa().programar(
      [DateTime(2026, 12, 27, 6)],
      titulo: 'Ya',
      posponerMax: 2,
      posponerMin: 5,
      suave: true,
    );
    expect(llamadas.single.arguments['suave'], isTrue);
    llamadas.clear();
    await const AlarmaNativa().programar(
      [DateTime(2026, 12, 27, 6)],
      titulo: 'Ya',
      posponerMax: 2,
      posponerMin: 5,
    );
    expect(llamadas.single.arguments['suave'], isFalse);
    expect(await const AlarmaNativa().muestraSuave(), isTrue);
  });

  testWidgets('no se prende sin escuchar antes la muestra', (t) async {
    SharedPreferences.setMockInitialValues({});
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
    final sw = find.byKey(const ValueKey('despertar-suave'));
    expect(sw, findsOneWidget);
    expect(t.widget<SwitchListTile>(sw).value, isFalse);
    expect(t.widget<SwitchListTile>(sw).onChanged, isNull);

    await t.tap(find.text('Escuchar muestra'));
    await t.pumpAndSettle();
    expect(llamadas.any((c) => c.method == 'muestraSuave'), isTrue);
    expect(t.widget<SwitchListTile>(sw).onChanged, isNotNull);

    await t.tap(sw);
    await t.pumpAndSettle();
    expect(t.widget<SwitchListTile>(sw).value, isTrue);
  });
}
