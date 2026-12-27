import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memoria.dart';
import 'motor.dart';

/// Tus decisiones sobre lo aprendido, guardadas en el teléfono.
final memoriaAprenderProvider =
    NotifierProvider<MemoriaAprenderNotifier, Memoria>(
      MemoriaAprenderNotifier.new,
    );

class MemoriaAprenderNotifier extends Notifier<Memoria> {
  static const clavePrefs = 'matix_aprender_v1';

  late Future<void> _listo;
  Future<void> _fila = Future.value();

  /// Cuando ya se leyó lo guardado.
  Future<void> get listo => _listo;

  @override
  Memoria build() {
    _listo = _leer();
    // Hasta leer lo guardado va en pausa: no propone algo que olvidaste.
    return const Memoria(pausaTotal: true);
  }

  Future<void> _leer() async {
    String? s;
    try {
      s = (await SharedPreferences.getInstance()).getString(clavePrefs);
    } catch (_) {}
    state = Memoria.deTexto(s);
  }

  Future<void> _cambiar(Memoria Function(Memoria) f) => _fila = _fila.then((
    _,
  ) async {
    await _listo;
    final nueva = f(state);
    if (identical(nueva, state)) return;
    state = nueva;
    try {
      await (await SharedPreferences.getInstance()).setString(
        clavePrefs,
        nueva.aTexto(),
      );
    } catch (_) {
      // Sin disco sigue valiendo mientras la app esté abierta.
    }
  });

  Future<void> confirmar(Tema t, String valor) =>
      _cambiar((m) => m.anotar(t, valor, Gesto.confirmado, DateTime.now()));

  Future<void> deshacer(Tema t, String valor) =>
      _cambiar((m) => m.anotar(t, valor, Gesto.deshecho, DateTime.now()));

  Future<void> olvidar(Tema t) =>
      _cambiar((m) => m.olvidar(t, DateTime.now()));

  Future<void> olvidarTodo() =>
      _cambiar((m) => m.olvidarTodo(DateTime.now()));

  Future<void> corregir(Tema t, String valor) =>
      _cambiar((m) => m.corregir(t, valor, DateTime.now()));

  Future<void> pausar(AreaAprender a, bool si) =>
      _cambiar((m) => m.pausar(a, si));

  Future<void> pausarTodo(bool si) => _cambiar((m) => m.pausarTodo(si));

  Future<void> verFrase(String id) =>
      _cambiar((m) => m.verFrase(id, DateTime.now()));

  Future<void> responderFrase() => _cambiar((m) => m.responderFrase());

  /// Para que un área pase a la memoria lo que guardaba aparte. Va en la
  /// misma fila que los demás cambios, así no pisa nada.
  Future<void> migrar(Memoria Function(Memoria) f) => _cambiar(f);
}
