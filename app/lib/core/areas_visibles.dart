import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/area_colors.dart';

/// Áreas que el usuario ve (Más > Áreas que ves). Apagar un área la oculta de
/// Vida, Hoy y la captura, sin borrar nada. Universidad tiene su propio
/// interruptor (`universidad_activa.dart`) porque además apaga sus avisos.
const kAreasOcultas = 'matix.areas_ocultas';

/// Las áreas que se pueden ocultar desde Más.
const areasConInterruptor = [
  AreaMatix.finanzas,
  AreaMatix.nutricion,
  AreaMatix.proyectos,
  AreaMatix.apuntes,
];

class AreasOcultasNotifier extends Notifier<Set<AreaMatix>> {
  @override
  Set<AreaMatix> build() {
    _cargar();
    return const {};
  }

  Future<void> _cargar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final nombres = prefs.getStringList(kAreasOcultas) ?? const [];
      final v = {
        for (final a in AreaMatix.values)
          if (nombres.contains(a.name)) a,
      };
      if (v.isNotEmpty) state = v;
    } catch (_) {
      // Sin preferencias: se ven todas.
    }
  }

  Future<void> mostrar(AreaMatix area, bool visible) async {
    state = visible ? ({...state}..remove(area)) : {...state, area};
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(kAreasOcultas, [for (final a in state) a.name]);
    } catch (_) {
      // Si no se puede guardar, vale hasta cerrar la app.
    }
  }
}

final areasOcultasProvider =
    NotifierProvider<AreasOcultasNotifier, Set<AreaMatix>>(
      AreasOcultasNotifier.new,
    );

/// Atajo: ¿se ve esta área?
bool areaVisible(Set<AreaMatix> ocultas, AreaMatix area) =>
    !ocultas.contains(area);
