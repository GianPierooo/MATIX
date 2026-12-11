import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/universidad_activa.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Universidad arranca apagada y el cambio se guarda', () async {
    SharedPreferences.setMockInitialValues({});
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(c.read(universidadActivaProvider), isFalse);
    await c.read(universidadActivaProvider.notifier).cambiar(true);
    expect(c.read(universidadActivaProvider), isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(kUniversidadActiva), isTrue);
  });

  test('lee la preferencia guardada', () async {
    SharedPreferences.setMockInitialValues({kUniversidadActiva: true});
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.read(universidadActivaProvider);
    await Future<void>.delayed(Duration.zero);
    expect(c.read(universidadActivaProvider), isTrue);
  });
}
