import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../config.dart';
import '../../../core/supabase/supabase_base.dart';
import '../data/config_plata_repository.dart';

export '../data/config_plata_repository.dart' show ConfigPago;

/// Preferencias de Plata: si el asistente de primer uso ya se hizo o saltó
/// (en el teléfono) y cuándo te pagan: día de pago, segundo día si cobras
/// por quincena y si tu pago es irregular. Cuándo te pagan vive en la base
/// (0122) y el teléfono guarda una copia para arrancar sin red.
class PrefsPlata {
  const PrefsPlata({
    this.asistenteHecho = false,
    this.diaPago,
    this.diaPago2,
    this.pagoIrregular = false,
  });
  final bool asistenteHecho;
  final int? diaPago;

  /// Segundo día de pago (quincena). Solo si hay [diaPago].
  final int? diaPago2;

  /// Sin día fijo: el disponible va hasta fin de mes y no se pide el día.
  final bool pagoIrregular;

  /// Si ya dijiste cuándo te pagan (un día o que es irregular).
  bool get sabeCuandoCobra => diaPago != null || pagoIrregular;

  PrefsPlata con({bool? asistenteHecho, ConfigPago? pago}) => PrefsPlata(
    asistenteHecho: asistenteHecho ?? this.asistenteHecho,
    diaPago: pago == null ? diaPago : (pago.irregular ? null : pago.dia),
    diaPago2: pago == null
        ? diaPago2
        : (pago.irregular || pago.dia == null ? null : pago.dia2),
    pagoIrregular: pago?.irregular ?? pagoIrregular,
  );

  ConfigPago get pago => (dia: diaPago, dia2: diaPago2, irregular: pagoIrregular);
}

const kAsistentePlataHecho = 'matix.plata.asistente_hecho';
const kDiaPagoPlata = 'matix.plata.dia_pago';
const kDiaPago2Plata = 'matix.plata.dia_pago_2';
const kPagoIrregularPlata = 'matix.plata.pago_irregular';

/// Dónde vive «cuándo te pagan» (Supabase o, sin él, solo el teléfono).
final configPlataRepoProvider = Provider<ConfigPlataRepository>((ref) {
  if (MatixConfig.usaSupabase('finanzas')) {
    return ConfigPlataRepositorySupabase(
      () => ref.read(supabaseClientProvider),
    );
  }
  return const ConfigPlataRepositoryVacio();
});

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
        diaPago2: p.getInt(kDiaPago2Plata),
        pagoIrregular: p.getBool(kPagoIrregularPlata) ?? false,
      );
    } catch (_) {
      // Sin preferencias: no se ofrece el asistente.
    }
    // La base manda. Si allá no hay nada pero el teléfono sí lo sabía (lo
    // guardaste antes de 0122), se sube una vez.
    try {
      final repo = ref.read(configPlataRepoProvider);
      final enBase = await repo.leer();
      final vacia = enBase == null ||
          (enBase.dia == null && !enBase.irregular);
      if (vacia && state.sabeCuandoCobra) {
        await repo.guardar(state.pago);
      } else if (enBase != null && !vacia) {
        state = state.con(pago: enBase);
        await _guardarLocal(state.pago);
      }
    } catch (_) {
      // Sin red: sigue con la copia del teléfono.
    }
  }

  Future<void> terminarAsistente() async {
    state = state.con(asistenteHecho: true);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(kAsistentePlataHecho, true);
    } catch (_) {}
  }

  /// Guarda cuándo te pagan en la base y en el teléfono. Lanza si la base
  /// falla, para que la pantalla lo diga (la copia local queda igual).
  Future<void> guardarPago(ConfigPago pago) async {
    state = state.con(pago: pago);
    await _guardarLocal(state.pago);
    await ref.read(configPlataRepoProvider).guardar(state.pago);
  }

  /// Solo el día (compatibilidad): sin quincena ni irregular.
  Future<void> guardarDiaPago(int? dia) =>
      guardarPago((dia: dia, dia2: null, irregular: false));

  Future<void> _guardarLocal(ConfigPago c) async {
    try {
      final p = await SharedPreferences.getInstance();
      Future<void> entero(String k, int? v) =>
          v == null ? p.remove(k) : p.setInt(k, v);
      await entero(kDiaPagoPlata, c.dia);
      await entero(kDiaPago2Plata, c.dia2);
      await p.setBool(kPagoIrregularPlata, c.irregular);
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
