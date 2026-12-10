import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Apariencia elegida en Ajustes. Claro por defecto.
enum ModoTema {
  claro('Claro'),
  oscuro('Oscuro'),
  sistema('Sistema');

  const ModoTema(this.etiqueta);
  final String etiqueta;

  /// Brillo efectivo según el modo y el del teléfono.
  Brightness brillo(Brightness delSistema) => switch (this) {
        ModoTema.claro => Brightness.light,
        ModoTema.oscuro => Brightness.dark,
        ModoTema.sistema => delSistema,
      };

  static ModoTema desde(String? nombre) => ModoTema.values.firstWhere(
        (m) => m.name == nombre,
        orElse: () => ModoTema.claro,
      );
}

const _kModoTema = 'matix.modo_tema';

/// Modo leído al arrancar (antes de `runApp`), para no pintar un frame con
/// el modo equivocado.
ModoTema modoTemaInicial = ModoTema.claro;

Future<void> cargarModoTema() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    modoTemaInicial = ModoTema.desde(prefs.getString(_kModoTema));
  } catch (_) {
    modoTemaInicial = ModoTema.claro;
  }
}

class ModoTemaNotifier extends Notifier<ModoTema> {
  @override
  ModoTema build() => modoTemaInicial;

  Future<void> cambiar(ModoTema modo) async {
    if (modo == state) return;
    state = modo;
    modoTemaInicial = modo;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kModoTema, modo.name);
    } catch (_) {
      // Si no se puede guardar, el cambio vale hasta cerrar la app.
    }
  }
}

final modoTemaProvider =
    NotifierProvider<ModoTemaNotifier, ModoTema>(ModoTemaNotifier.new);
