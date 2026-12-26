import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/sonido/ambientes.dart';
import 'package:matix/core/sonido/sonido_matix.dart';
import 'package:matix/features/modo_cama/application/ambientes_cama.dart';

class _Ambiente extends Notifier<EstadoAmbiente> implements AmbienteNotifier {
  _Ambiente(this.inicial);
  final EstadoAmbiente inicial;
  final pedidos = <bool>[];

  @override
  EstadoAmbiente build() => inicial;

  @override
  Future<void> cambiarParaDormir(bool v) async {
    pedidos.add(v);
    state = state.copyWith(paraDormir: v);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

final _ref = Provider<Ref>((ref) => ref);

Future<_Ambiente> _buenasNoches(EstadoAmbiente e) async {
  final f = _Ambiente(e);
  final c = ProviderContainer(
    overrides: [ambienteProvider.overrideWith(() => f)],
  );
  addTearDown(c.dispose);
  c.read(ambienteProvider);
  await bajarAmbienteCama(c.read(_ref));
  return f;
}

void main() {
  test('buenas noches: si suena, pasa a la versión para dormir', () async {
    final f = await _buenasNoches(
      const EstadoAmbiente(ambiente: AmbienteMatix.lluvia),
    );
    expect(f.pedidos, [true]);
  });

  test('buenas noches: si no suena, no lo prende', () async {
    final f = await _buenasNoches(const EstadoAmbiente());
    expect(f.pedidos, isEmpty);
  });

  test('buenas noches: si ya está para dormir, no lo baja dos veces', () async {
    final f = await _buenasNoches(
      const EstadoAmbiente(ambiente: AmbienteMatix.lluvia, paraDormir: true),
    );
    expect(f.pedidos, isEmpty);
  });

  test('el sonido del despertar suave existe en la app', () {
    final kt = File(
      'android/app/src/main/kotlin/dev/matix/matix/AlarmaSueno.kt',
    ).readAsStringSync();
    final ruta = RegExp(
      r'SUAVE_ASSET = "flutter_assets/([^"]+)"',
    ).firstMatch(kt)![1]!;
    expect(File(ruta).existsSync(), isTrue, reason: ruta);
  });
}
