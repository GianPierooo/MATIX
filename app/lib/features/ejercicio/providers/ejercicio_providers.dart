/// Providers de Entreno (Cuerpo > Entreno).
///
/// Para otras áreas:
/// - [entrenoDeHoyProvider]: Hoy (cajita), Nutrición (ajuste de kcal) y
///   Agenda. Nunca falla: si no carga, [EntrenoDeHoy.nada].
/// - [avisosHoyEjercicioProvider]: "Lo importante hoy".
/// - [resumenMetaEjercicioProvider]: Mis metas (enchufado en
///   `metas/providers/fuentes_metas.dart`).
/// - [planSemanalProvider]: Agenda (entrenos planificados) y NOTIFICACIONES.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/notificaciones_service.dart';
import '../../../core/supabase/supabase_base.dart';
import '../../eventos/providers/eventos_providers.dart';
import '../../metas/domain/resumen_meta.dart';
import '../../sueno/providers/sueno_providers.dart';
import '../application/avisos_entreno.dart';
import '../data/ejercicio_repository.dart';
import '../domain/entrenador.dart';
import '../domain/entreno_hoy.dart';
import '../domain/historial.dart';
import '../domain/meta_ejercicio.dart';
import '../domain/plan_semanal.dart';
import '../domain/propuesta_hoy.dart';
import '../domain/rutina.dart';
import '../domain/sesion.dart';
import '../presentation/entreno_screen.dart';

final ejercicioRepoProvider = Provider<EjercicioRepository>(
  (ref) => EjercicioRepositorySupabase(() => ref.read(supabaseClientProvider)),
);

final avisosEntrenoProvider = Provider<AvisosEntreno>(
  (ref) => AvisosEntreno(ref.watch(notificacionesServiceProvider)),
);

final rutinasProvider = FutureProvider<List<Rutina>>(
  (ref) => ref.watch(ejercicioRepoProvider).rutinas(),
);

/// El plan tal como está guardado (lo edita Plan semanal).
final planGuardadoProvider = FutureProvider<PlanSemanal>(
  (ref) => ref.watch(ejercicioRepoProvider).plan(),
);

/// "Entreno box" encendido. Nunca falla: si no carga, apagado.
final boxActivoProvider = FutureProvider<bool>((ref) async {
  try {
    return (await ref.watch(configEjercicioProvider.future)).boxActivo;
  } catch (_) {
    return false;
  }
});

/// El plan que se ve en todo lado (Entreno, Hoy, Agenda, avisos, metas,
/// Nutrición). Con "Entreno box" apagado, los días de box son descanso.
final planSemanalProvider = FutureProvider<PlanSemanal>((ref) async {
  final plan = await ref.watch(planGuardadoProvider.future);
  return await ref.watch(boxActivoProvider.future) ? plan : plan.sinBox();
});

/// Nivel actual del usuario en cada progresión.
final nivelesProvider = FutureProvider<Map<String, int>>(
  (ref) => ref.watch(ejercicioRepoProvider).niveles(),
);

final configEjercicioProvider = FutureProvider<ConfigEjercicio>(
  (ref) => ref.watch(ejercicioRepoProvider).config(),
);

/// Sesiones de los últimos ~6 meses (historial, racha, récords). Más
/// recientes primero.
final sesionesProvider = FutureProvider<List<Sesion>>((ref) {
  final hoy = diaDe(ahoraLima());
  return ref
      .watch(ejercicioRepoProvider)
      .sesionesEntre(hoy.subtract(const Duration(days: 190)), hoy);
});

/// Días de Lima con algún entreno.
final diasEntrenadosProvider = FutureProvider<Set<DateTime>>((ref) async {
  final ss = await ref.watch(sesionesProvider.future);
  return {for (final s in ss) diaDe(s.dia)};
});

/// El nombre de lo que toca en un día del plan.
String nombreDiaPlan(DiaPlan p, List<Rutina> rutinas) {
  if (p.tipo == TipoDia.box) return 'Box';
  for (final r in rutinas) {
    if (r.id == p.rutinaId) return r.nombre;
  }
  return 'entreno';
}

int minutosDiaPlan(DiaPlan p, List<Rutina> rutinas) {
  if (p.tipo == TipoDia.box) return 30;
  for (final r in rutinas) {
    if (r.id == p.rutinaId) return r.minutosEstimados;
  }
  return 45;
}

final entrenoDeHoyProvider = FutureProvider<EntrenoDeHoy>((ref) async {
  try {
    final ahora = ahoraLima();
    final hoy = diaDe(ahora);
    final datos = await Future.wait([
      ref.watch(planSemanalProvider.future),
      ref.watch(rutinasProvider.future),
      ref.watch(sesionesProvider.future),
    ]);
    final plan = datos[0] as PlanSemanal;
    final rutinas = datos[1] as List<Rutina>;
    final sesiones = datos[2] as List<Sesion>;
    final deHoy = sesiones.where((s) => diaDe(s.dia) == hoy).toList();
    final r = entrenoDeHoy(
      plan: plan,
      rutinas: rutinas,
      sesionesDeHoy: deHoy,
      ahoraLima: ahora,
    );
    unawaited(_sincronizarHoyToca(ref, plan, rutinas, ahora, r.hecho));
    return r;
  } catch (_) {
    return EntrenoDeHoy.nada;
  }
});

String? _firmaAvisos;

/// Reprograma "hoy toca" solo si cambió algo (plan, rutinas, día o hecho).
Future<void> _sincronizarHoyToca(
  Ref ref,
  PlanSemanal plan,
  List<Rutina> rutinas,
  DateTime ahora,
  bool hechoHoy,
) async {
  final firma = [
    diaDe(ahora).toIso8601String(),
    hechoHoy,
    for (final d in plan.activos)
      '${d.dia}${d.tipo.name}${d.rutinaId}${d.hora}:${d.minuto}',
    for (final r in rutinas) '${r.id}${r.nombre}${r.minutosEstimados}',
  ].join('|');
  if (firma == _firmaAvisos) return;
  _firmaAvisos = firma;
  try {
    await ref
        .read(avisosEntrenoProvider)
        .hoyToca(
          plan,
          ahora,
          (p) => nombreDiaPlan(p, rutinas),
          (p) => minutosDiaPlan(p, rutinas),
          hechoHoy: hechoHoy,
        );
  } catch (_) {
    _firmaAvisos = null;
  }
}

/// Avisos para "Lo importante hoy" (Hoy los traduce a `AvisoHoy`).
final avisosHoyEjercicioProvider = FutureProvider<List<AvisoEjercicio>>((
  ref,
) async {
  final hoy = await ref.watch(entrenoDeHoyProvider.future);
  return avisosEjercicio(hoy, ahoraLima());
});

final rachaEntrenoProvider = FutureProvider<int>((ref) async {
  final plan = await ref.watch(planSemanalProvider.future);
  final dias = await ref.watch(diasEntrenadosProvider.future);
  return rachaEntrenos(dias, plan, ahoraLima());
});

/// La meta de entreno para Mis metas. Vacía si no hay plan.
final resumenMetaEjercicioProvider = FutureProvider<List<ResumenMeta>>((
  ref,
) async {
  final plan = await ref.watch(planSemanalProvider.future);
  final rutinas = await ref.watch(rutinasProvider.future);
  final dias = await ref.watch(diasEntrenadosProvider.future);
  final ahora = ahoraLima();
  final desde = await ref.watch(planDesdeProvider.future);
  final m = metaEjercicio(
    planDesde: desde,
    plan: plan,
    diasEntrenados: dias,
    ahoraLima: ahora,
    racha: rachaEntrenos(dias, plan, ahora),
    nombreDe: (p) => nombreDiaPlan(p, rutinas),
  );
  if (m == null) return const [];
  return [
    ResumenMeta(
      id: 'plan-semanal',
      titulo: m.titulo,
      area: AreaMeta.ejercicio,
      progreso: m.progreso,
      estado: m.estado,
      detalle: m.detalle,
      siguientePaso: m.siguientePaso,
      abrir: (BuildContext _) => const EntrenoScreen(),
    ),
  ];
});

/// Refresca todo lo de Entreno tras un cambio.
void refrescarEntreno(WidgetRef ref) {
  ref.invalidate(rutinasProvider);
  ref.invalidate(planGuardadoProvider);
  ref.invalidate(planSemanalProvider);
  ref.invalidate(sesionesProvider);
  ref.invalidate(nivelesProvider);
  ref.invalidate(configEjercicioProvider);
  ref.invalidate(propuestaHoyProvider);
}

/// Horas que dormiste anoche (de SUEÑO), para "listo para entrenar". Nunca
/// falla: sin datos de sueño, null.
final suenoAnocheProvider = FutureProvider<Duration?>((ref) async {
  try {
    final noches = await ref.watch(nochesSuenoProvider.future);
    return suenoDeAnoche([
      for (final n in noches) (noche: n.noche, dormido: n.dormido),
    ], ahoraLima());
  } catch (_) {
    return null;
  }
});

/// Si esta semana es suave (descarga): mitad de series al empezar.
/// Día en que se activó el plan (null si no se sabe: cuenta la semana
/// entera, como antes).
final planDesdeProvider = FutureProvider<DateTime?>((ref) async {
  try {
    return (await ref.watch(configEjercicioProvider.future)).planDesde;
  } catch (_) {
    return null;
  }
});

final semanaSuaveProvider = FutureProvider<bool>((ref) async {
  try {
    final c = await ref.watch(configEjercicioProvider.future);
    return enSemanaSuave(c.semanaSuave, ahoraLima());
  } catch (_) {
    return false;
  }
});

// ---------------------------------------------------------------------------
// La propuesta de hoy
// ---------------------------------------------------------------------------

const claveAjustesHoy = 'entreno_ajustes_hoy_v1';

/// Los ajustes de un toque ("Cansado", "15 min", "En casa"). Viven en el
/// teléfono: minutos y lugar se recuerdan; lo demás vale solo por hoy.
class AjustesHoyNotifier extends StateNotifier<AjustesHoy> {
  AjustesHoyNotifier() : super(const AjustesHoy()) {
    unawaited(_cargar());
  }

  DateTime _dia = diaDe(ahoraLima());
  bool _tocado = false;

  Future<void> _cargar() async {
    try {
      final t = (await SharedPreferences.getInstance()).getString(
        claveAjustesHoy,
      );
      if (t == null || !mounted || _tocado) return;
      final j = jsonDecode(t) as Map<String, dynamic>;
      final deHoy = j['dia'] == isoDia(ahoraLima());
      state = AjustesHoy(
        minutos: const [15, 30, 45].contains(j['minutos'])
            ? j['minutos'] as int
            : 30,
        lugar: j['lugar'] == Lugar.casa.name ? Lugar.casa : Lugar.parque,
        solo: deHoy
            ? Solo.values.firstWhere(
                (s) => s.name == j['solo'],
                orElse: () => Solo.todo,
              )
            : Solo.todo,
        cansado: deHoy && j['cansado'] == true,
        noPuedo: deHoy && j['no_puedo'] == true,
        igual: deHoy && j['igual'] == true,
      );
    } catch (_) {
      // Sin lo guardado, los ajustes de siempre.
    }
  }

  Future<void> poner(AjustesHoy a) async {
    _tocado = true;
    _dia = diaDe(ahoraLima());
    state = a;
    try {
      await (await SharedPreferences.getInstance()).setString(
        claveAjustesHoy,
        jsonEncode({
          'dia': isoDia(_dia),
          'minutos': a.minutos,
          'lugar': a.lugar.name,
          'solo': a.solo.name,
          'cansado': a.cansado,
          'no_puedo': a.noPuedo,
          'igual': a.igual,
        }),
      );
    } catch (_) {}
  }

  /// Si pasó la medianoche con la app abierta, "Cansado" era de ayer.
  void revisarDia() {
    final hoy = diaDe(ahoraLima());
    if (hoy == _dia) return;
    _dia = hoy;
    state = AjustesHoy(minutos: state.minutos, lugar: state.lugar);
  }
}

final ajustesHoyProvider =
    StateNotifierProvider<AjustesHoyNotifier, AjustesHoy>(
      (_) => AjustesHoyNotifier(),
    );

/// Todo lo que muestra la pestaña Entreno arriba.
class EntrenoHoy {
  const EntrenoHoy({
    required this.propuesta,
    required this.semana,
    required this.avance,
    this.hecha,
  });
  final Propuesta propuesta;
  final List<DiaSemana> semana;
  final AvanceSemana avance;

  /// Lo que ya registraste hoy (null: todavía nada).
  final Sesion? hecha;
}

/// La agenda de hoy en pared de Lima. Nunca falla: sin agenda, vacía. Un
/// evento sin hora de fin cuenta una hora; los de todo el día no ocupan.
final _ocupadosHoyProvider = FutureProvider<List<Ocupado>>((ref) async {
  try {
    final eventos = await ref.watch(eventosProvider.future);
    return [
      for (final e in eventosDelDia(eventos, diaDe(ahoraLima())))
        if (!e.todoElDia)
          (
            inicio: ahoraLima(e.iniciaEn),
            fin: ahoraLima(
              e.terminaEn ?? e.iniciaEn.add(const Duration(hours: 1)),
            ),
            titulo: e.titulo,
          ),
    ];
  } catch (_) {
    return const [];
  }
});

/// Tu hora de dormir de hoy, en pared de Lima (null: no se sabe).
final _horaDormirHoyProvider = FutureProvider<DateTime?>((ref) async {
  try {
    final h = await ref.watch(horarioSuenoProvider.future);
    return ahoraLima(h.nocheDe(diaDe(ahoraLima())).inicio);
  } catch (_) {
    return null;
  }
});

/// La propuesta de hoy. Lo que no carga (sueño, agenda, niveles) no la
/// tumba: se arma con valores prudentes y lo dice. Sin tus entrenos sí
/// falla, porque sin ellos podría mandarte de más.
final propuestaHoyProvider = FutureProvider<EntrenoHoy>((ref) async {
  final ajustes = ref.watch(ajustesHoyProvider);
  Future<T?> suelto<T>(Future<T> f) async {
    try {
      return await f;
    } catch (_) {
      return null;
    }
  }

  final fSesiones = ref.watch(sesionesProvider.future);
  final fNiveles = suelto(ref.watch(nivelesProvider.future));
  final fConfig = suelto(ref.watch(configEjercicioProvider.future));
  final fPlan = suelto(ref.watch(planSemanalProvider.future));
  final fRutinas = suelto(ref.watch(rutinasProvider.future));
  final fSueno = ref.watch(suenoAnocheProvider.future);
  final fOcupados = ref.watch(_ocupadosHoyProvider.future);
  final fDormir = ref.watch(_horaDormirHoyProvider.future);

  final sesiones = await fSesiones;
  final config = await fConfig;
  final plan = await fPlan ?? PlanSemanal.vacio;
  final rutinas = await fRutinas ?? const <Rutina>[];
  final ahora = ahoraLima();
  final hoy = diaDe(ahora);
  final toca = plan.queToca(ahora);
  final p = proponerHoy(
    ContextoHoy(
      ahora: ahora,
      sesiones: sesiones,
      niveles: await fNiveles ?? const {},
      bloque: config?.bloque,
      dormido: await fSueno,
      ajustes: ajustes,
      ocupados: await fOcupados,
      horaDormir: await fDormir,
      semanaSuave: enSemanaSuave(config?.semanaSuave, ahora),
      planActivo: !plan.vacioDeEntrenos,
      rutinaPlan: toca == null
          ? null
          : rutinas
                .where((r) => r.id == toca.rutinaId && r.ejercicios.isNotEmpty)
                .firstOrNull,
    ),
  );
  final hechos = diasHechos(sesiones);
  return EntrenoHoy(
    propuesta: p,
    semana: semanaMatix(
      hechos,
      ahora,
      bloque: config?.bloque,
      tipoHoy: p.tipo,
      plan: plan,
    ),
    avance: avanceSemana(hechos, ahora),
    hecha: sesiones.where((s) => diaDe(s.dia) == hoy).firstOrNull,
  );
});
