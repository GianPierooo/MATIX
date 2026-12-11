import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/areas_visibles.dart';
import 'package:matix/features/exportar/exportar_datos.dart';
import 'package:matix/theme/area_colors.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('ocultar y volver a mostrar un área se guarda', () async {
    SharedPreferences.setMockInitialValues({});
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(c.read(areasOcultasProvider), isEmpty);
    await c
        .read(areasOcultasProvider.notifier)
        .mostrar(AreaMatix.finanzas, false);
    expect(
      areaVisible(c.read(areasOcultasProvider), AreaMatix.finanzas),
      isFalse,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList(kAreasOcultas), ['finanzas']);
    await c
        .read(areasOcultasProvider.notifier)
        .mostrar(AreaMatix.finanzas, true);
    expect(c.read(areasOcultasProvider), isEmpty);
  });

  test('la exportación lleva las tablas y la fecha', () {
    final j = armarExportacion({
      'tareas': [
        {'id': 'a'},
      ],
    }, DateTime.utc(2026, 12, 11));
    expect(j, contains('"tareas"'));
    expect(j, contains('2026-12-11T00:00:00.000Z'));
  });
}
