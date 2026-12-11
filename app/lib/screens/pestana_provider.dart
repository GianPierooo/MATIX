import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Pestañas fijas de la barra inferior (rediseño).
abstract final class Pestana {
  static const hoy = 0;
  static const agenda = 1;
  static const matix = 2;
  static const vida = 3;
  static const mas = 4;
}

/// Pestaña visible en la cáscara. Cualquier pantalla puede cambiarla
/// (p. ej. "Ver agenda" desde Hoy).
final pestanaProvider = StateProvider<int>((_) => Pestana.hoy);
