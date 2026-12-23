import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/reloj.dart';

void main() {
  test('el reloj avanza solo al cambiar el minuto y para al soltarlo', () {
    fakeAsync((async) {
      final c = ProviderContainer();
      final vistos = <DateTime>[];
      final sub = c.listen(
        relojMinutoProvider,
        (_, v) => vistos.add(v),
        fireImmediately: true,
      );
      async.elapse(const Duration(minutes: 3));
      expect(vistos.length, greaterThanOrEqualTo(3));
      sub.close();
      c.dispose();
      // El planificador de Riverpod deja una tarea de 0 ms; que corra.
      async.elapse(Duration.zero);
      expect(async.pendingTimers, isEmpty);
    });
  });
}
