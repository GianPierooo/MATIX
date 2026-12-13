/// Primer arranque: si ya viste la bienvenida (guardado en el teléfono).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const kBienvenidaVista = 'matix.bienvenida_vista';

/// `true` si la bienvenida ya se vio (o se saltó). Si no se puede leer el
/// teléfono, se asume vista: nunca bloquea la app.
class BienvenidaVistaNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getBool(kBienvenidaVista) ?? false;
    } catch (_) {
      return true;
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
