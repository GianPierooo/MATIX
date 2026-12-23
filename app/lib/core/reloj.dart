import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// La hora de ahora, que avanza sola al cambiar cada minuto (en el segundo
/// cero, no cada 60 s desde que se abrió). Para "Ahora", cuentas regresivas y
/// lo que cambia según el momento del día, sin tener que recargar.
///
/// Es autoDispose: el temporizador solo corre mientras alguna pantalla lo
/// mira, y se cancela al salir (no gasta batería ni deja timers en tests).
/// La hora es la del teléfono; para mostrarla en Lima, usa `pared()` /
/// `horaCorta()` como siempre.
final relojMinutoProvider =
    NotifierProvider.autoDispose<RelojMinuto, DateTime>(RelojMinuto.new);

class RelojMinuto extends AutoDisposeNotifier<DateTime> {
  Timer? _t;

  @override
  DateTime build() {
    ref.onDispose(() => _t?.cancel());
    _programar();
    return DateTime.now();
  }

  void _programar() {
    final a = DateTime.now();
    final espera = Duration(
      milliseconds: (60 - a.second) * 1000 - a.millisecond + 50,
    );
    _t = Timer(espera, () {
      state = DateTime.now();
      _programar();
    });
  }
}
