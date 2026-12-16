import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferencias de Plata que viven en el teléfono (como la apariencia):
/// si el asistente de primer uso ya se hizo o saltó, y el día del mes en
/// que te pagan (null = no lo dijiste).
class PrefsPlata {
  const PrefsPlata({this.asistenteHecho = false, this.diaPago});
  final bool asistenteHecho;
  final int? diaPago;
}

const kAsistentePlataHecho = 'matix.plata.asistente_hecho';
const kDiaPagoPlata = 'matix.plata.dia_pago';

class PrefsPlataNotifier extends Notifier<PrefsPlata> {
  /// Mientras carga se asume «hecho» para no mostrar el asistente de golpe.
  @override
  PrefsPlata build() {
    _cargar();
    return const PrefsPlata(asistenteHecho: true);
  }

  Future<void> _cargar() async {
    try {
      final p = await SharedPreferences.getInstance();
      state = PrefsPlata(
        asistenteHecho: p.getBool(kAsistentePlataHecho) ?? false,
        diaPago: p.getInt(kDiaPagoPlata),
      );
    } catch (_) {
      // Sin preferencias: no se ofrece el asistente.
    }
  }

  Future<void> terminarAsistente() async {
    state = PrefsPlata(asistenteHecho: true, diaPago: state.diaPago);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(kAsistentePlataHecho, true);
    } catch (_) {}
  }

  Future<void> guardarDiaPago(int? dia) async {
    state = PrefsPlata(asistenteHecho: state.asistenteHecho, diaPago: dia);
    try {
      final p = await SharedPreferences.getInstance();
      if (dia == null) {
        await p.remove(kDiaPagoPlata);
      } else {
        await p.setInt(kDiaPagoPlata, dia);
      }
    } catch (_) {}
  }
}

final prefsPlataProvider = NotifierProvider<PrefsPlataNotifier, PrefsPlata>(
  PrefsPlataNotifier.new,
);

const kDescartesPlata = 'matix.plata.descartes';

/// Preguntas de Plata a las que ya dijiste «no» o «ahora no» («¿esto es tu
/// luz?», «¿apartas para tus metas?»), por clave. Viven en el teléfono y
/// guardan solo las últimas 200.
class DescartesPlataNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    _cargar();
    return const {};
  }

  Future<void> _cargar() async {
    try {
      final p = await SharedPreferences.getInstance();
      state = {...state, ...?p.getStringList(kDescartesPlata)};
    } catch (_) {}
  }

  Future<void> descartar(String clave) async {
    final lista = [...state.where((c) => c != clave), clave];
    final recorte = lista.length > 200
        ? lista.sublist(lista.length - 200)
        : lista;
    state = recorte.toSet();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(kDescartesPlata, recorte);
    } catch (_) {}
  }
}

final descartesPlataProvider =
    NotifierProvider<DescartesPlataNotifier, Set<String>>(
      DescartesPlataNotifier.new,
    );
