/// Providers de Sueño (sesión SUEÑO).
///
/// Contratos para otras sesiones:
/// - `horarioSuenoProvider` (NOTIFICACIONES: silencio con
///   `HorarioSueno.enSueno(instante)`; CALENDARIO: `nocheDe(diaLima)`).
/// - `avisosHoySuenoProvider` (REDISEÑO, Hoy): avisos de dormir y despertar.
/// - `metasSuenoProvider` (METAS): la meta de hábito "Dormir 7-8 h".
/// - `resumenSuenoCuerpoProvider` (REDISEÑO, cabecera de Cuerpo).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/supabase/supabase_base.dart';
import '../../metas/domain/resumen_meta.dart';
import '../data/alarma_nativa.dart';
import '../data/salud_nativa.dart';
import '../data/sueno_rapido_nativo.dart';
import '../data/sueno_repository.dart';
import '../domain/avisos_sueno.dart';
import '../domain/horario_sueno.dart';
import '../domain/registro_sueno.dart';
import '../presentation/sueno_screen.dart';

final suenoRepositoryProvider = Provider<SuenoRepository>(
  (ref) => SuenoRepository(ref.watch(supabaseClientProvider)),
);

final alarmaNativaProvider = Provider<AlarmaNativa>(
  (ref) => const AlarmaNativa(),
);

/// El horario de sueño por día de la semana (hora de Lima).
final horarioSuenoProvider = FutureProvider<HorarioSueno>(
  (ref) => ref.watch(suenoRepositoryProvider).horario(),
);

/// Noches registradas de los últimos 60 días, la más nueva primero.
final nochesSuenoProvider = FutureProvider<List<NocheSueno>>((ref) {
  final p = ahoraLima();
  final desde = DateTime.utc(
    p.year,
    p.month,
    p.day,
  ).subtract(const Duration(days: 60));
  return ref.watch(suenoRepositoryProvider).noches(desde: desde);
});

/// Qué alarma puede dar el teléfono y qué permiso falta.
final estadoAlarmaProvider = FutureProvider<EstadoAlarma>(
  (ref) => ref.watch(alarmaNativaProvider).estado(),
);

/// Preferencias del teléfono (no van a Supabase: cada teléfono decide si
/// suena su alarma).
class PrefsSueno {
  const PrefsSueno({
    this.alarma = true,
    this.rutina = true,
    this.salud = false,
    this.estimar = false,
  });

  /// La alarma de despertar está prendida en este teléfono.
  final bool alarma;

  /// Avisos de -60 y -15 min antes de dormir.
  final bool rutina;

  /// Leer el sueño de Health Connect (Android). Apagado hasta que lo active.
  final bool salud;

  /// Estimar a qué hora se durmió con el último uso del teléfono (Android,
  /// permiso de Acceso al uso). Apagado hasta que lo active.
  final bool estimar;

  PrefsSueno copyWith({
    bool? alarma,
    bool? rutina,
    bool? salud,
    bool? estimar,
  }) => PrefsSueno(
    alarma: alarma ?? this.alarma,
    rutina: rutina ?? this.rutina,
    salud: salud ?? this.salud,
    estimar: estimar ?? this.estimar,
  );
}

class PrefsSuenoNotifier extends AsyncNotifier<PrefsSueno> {
  static const _kAlarma = 'sueno_alarma';
  static const _kRutina = 'sueno_rutina';
  static const _kSalud = 'sueno_salud';
  static const _kEstimar = 'sueno_estimar';

  @override
  Future<PrefsSueno> build() async {
    try {
      final p = await SharedPreferences.getInstance();
      return PrefsSueno(
        alarma: p.getBool(_kAlarma) ?? true,
        rutina: p.getBool(_kRutina) ?? true,
        salud: p.getBool(_kSalud) ?? false,
        estimar: p.getBool(_kEstimar) ?? false,
      );
    } catch (_) {
      return const PrefsSueno();
    }
  }

  Future<void> guardar(PrefsSueno n) async {
    state = AsyncData(n);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_kAlarma, n.alarma);
      await p.setBool(_kRutina, n.rutina);
      await p.setBool(_kSalud, n.salud);
      await p.setBool(_kEstimar, n.estimar);
    } catch (_) {}
  }
}

final prefsSuenoProvider =
    AsyncNotifierProvider<PrefsSuenoNotifier, PrefsSueno>(
      PrefsSuenoNotifier.new,
    );

/// Noches sin hora de dormir que dijo que no recuerda (fechas ISO): ya no se
/// le piden. Solo en este teléfono.
class OmitidasSuenoNotifier extends AsyncNotifier<Set<String>> {
  static const _k = 'sueno_sin_hora_omitidas';

  @override
  Future<Set<String>> build() async {
    try {
      final p = await SharedPreferences.getInstance();
      return (p.getStringList(_k) ?? const []).toSet();
    } catch (_) {
      return {};
    }
  }

  Future<void> agregar(String fecha) async {
    final s = {...?state.valueOrNull, fecha};
    state = AsyncData(s);
    try {
      final p = await SharedPreferences.getInstance();
      // Las más nuevas bastan: las viejas salen de la ventana de 60 días.
      final l = s.toList()..sort();
      await p.setStringList(_k, l.length > 90 ? l.sublist(l.length - 90) : l);
    } catch (_) {}
  }
}

final omitidasSuenoProvider =
    AsyncNotifierProvider<OmitidasSuenoNotifier, Set<String>>(
      OmitidasSuenoNotifier.new,
    );

final saludNativaProvider = Provider<SaludNativa>((_) => const SaludNativa());

final suenoRapidoProvider = Provider<SuenoRapidoNativo>(
  (_) => const SuenoRapidoNativo(),
);

/// Si dio el permiso de Acceso al uso (Android).
final usoPermisoSuenoProvider = FutureProvider<bool>(
  (ref) => ref.watch(suenoRapidoProvider).usoPermiso(),
);

/// Si hay Health Connect y si ya dio permiso.
final estadoSaludProvider = FutureProvider<EstadoSalud>(
  (ref) => ref.watch(saludNativaProvider).estado(),
);

/// Avisos para "Lo importante hoy": de noche "Hora de dormir" y de mañana
/// "Ya tienes que levantarte". Vacío si no carga.
final avisosHoySuenoProvider = FutureProvider<List<AvisoSueno>>((ref) async {
  final h = await ref.watch(horarioSuenoProvider.future);
  final noches = await ref.watch(nochesSuenoProvider.future);
  return avisosSueno(horario: h, noches: noches, ahora: DateTime.now());
});

/// "6 h 40 min anoche" para la cabecera de Cuerpo (null si no hay dato).
final resumenSuenoCuerpoProvider = FutureProvider<String?>((ref) async {
  final noches = await ref.watch(nochesSuenoProvider.future);
  final p = ahoraLima();
  final anoche = DateTime.utc(
    p.year,
    p.month,
    p.day,
  ).subtract(const Duration(days: 1));
  final d = noches.where((n) => n.noche == anoche).firstOrNull?.dormido;
  return d == null ? null : '${duracionTexto(d)} anoche';
});

/// La meta "Dormir 7-8 h" para Mis metas.
final metasSuenoProvider = FutureProvider<List<ResumenMeta>>((ref) async {
  final h = await ref.watch(horarioSuenoProvider.future);
  final noches = await ref.watch(nochesSuenoProvider.future);
  final ahora = DateTime.now();
  final p = progresoMetaSueno(noches, h, ahora);
  // Criterio acordado con METAS: 7 de 7 adelantada; si ya no llega esta
  // semana, en riesgo; por debajo del ritmo, atrasada; si no, al día.
  final estado = p.cumplidas >= 7
      ? EstadoAvanceMeta.adelantada
      : p.enRiesgo
      ? EstadoAvanceMeta.enRiesgo
      : p.atrasada
      ? EstadoAvanceMeta.atrasada
      : EstadoAvanceMeta.enCamino;
  final consejo = consejoDeHoy(noches, h, ahora);
  return [
    ResumenMeta(
      id: 'sueno-7-8',
      titulo: tituloMetaSueno(h, ahora),
      area: AreaMeta.sueno,
      progreso: p.progreso.clamp(0, 1).toDouble(),
      estado: estado,
      detalle:
          'Llevas ${p.cumplidas} de 7 noches esta semana'
          '${p.racha > 1 ? '; racha de ${p.racha}' : ''}.',
      siguientePaso: consejo,
      abrir: (_) => const SuenoScreen(),
    ),
  ];
});
