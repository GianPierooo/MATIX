import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/proyecto.dart';

/// El proyecto foco de la semana (lo elige Tu semana). Se guarda en el
/// teléfono; si no hay uno o ya no está activo, el foco es el primer activo.
const kProyectoFoco = 'matix.proyecto_foco';

class FocoNotifier extends Notifier<String?> {
  @override
  String? build() {
    _cargar();
    return null;
  }

  Future<void> _cargar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final id = prefs.getString(kProyectoFoco);
      if (id != null) state = id;
    } catch (_) {
      // Sin preferencias: sin foco elegido.
    }
  }

  Future<void> elegir(String id) async {
    state = id;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kProyectoFoco, id);
    } catch (_) {
      // Si no se puede guardar, vale hasta cerrar la app.
    }
  }
}

final focoProvider = NotifierProvider<FocoNotifier, String?>(FocoNotifier.new);

/// El foco elegido si sigue activo; si no, el primero de [activos].
Proyecto? proyectoFoco(List<Proyecto> activos, String? elegido) {
  if (activos.isEmpty) return null;
  for (final p in activos) {
    if (p.id == elegido) return p;
  }
  return activos.first;
}
