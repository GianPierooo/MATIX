/// Primer arranque: si ya viste la bienvenida (guardado en el teléfono).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../tareas/providers/tareas_providers.dart';

const kBienvenidaVista = 'matix.bienvenida_vista';

/// `true` si la bienvenida ya se vio (o se saltó). Si no se puede leer el
/// teléfono, se asume vista: nunca bloquea la app.
class BienvenidaVistaNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    try {
      final p = await SharedPreferences.getInstance();
      final vista = p.getBool(kBienvenidaVista);
      if (vista != null) return vista;
      // Sin la marca en ESTE teléfono (otro teléfono, reinstalar): si el hub
      // ya tiene tus cosas, no eres nuevo y no se repite la bienvenida
      // (iPhone, 26-dic: le salió a Gian, que ya usaba Matix). Sin internet
      // o sin datos, sí se muestra.
      if (await _yaTieneDatos()) {
        await p.setBool(kBienvenidaVista, true);
        return true;
      }
      return false;
    } catch (_) {
      return true;
    }
  }

  Future<bool> _yaTieneDatos() async {
    try {
      final tareas = await ref
          .read(tareasProvider.future)
          .timeout(const Duration(seconds: 4));
      return tareas.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<void> marcarVista() async {
    state = const AsyncData(true);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(kBienvenidaVista, true);
    } catch (_) {
      // Vale hasta cerrar la app.
    }
  }
}

final bienvenidaVistaProvider =
    AsyncNotifierProvider<BienvenidaVistaNotifier, bool>(
      BienvenidaVistaNotifier.new,
    );

/// Lo que elegiste lograr en la bienvenida ("Ahorrar", "Hacer ejercicio"...).
/// METAS lo puede leer para sugerirte metas armadas.
const kBienvenidaMetas = 'matix.bienvenida_metas';

const kMetasBienvenida = [
  'Ahorrar',
  'Comer mejor',
  'Ordenar mis pagos',
  'Hacer ejercicio',
  'Dormir mejor',
  'Leer más',
];

Future<List<String>> metasElegidasBienvenida() async {
  try {
    final p = await SharedPreferences.getInstance();
    return p.getStringList(kBienvenidaMetas) ?? const [];
  } catch (_) {
    return const [];
  }
}

Future<void> guardarMetasBienvenida(List<String> metas) async {
  try {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(kBienvenidaMetas, metas);
  } catch (_) {}
}
