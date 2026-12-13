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
