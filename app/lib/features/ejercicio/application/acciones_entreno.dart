/// Acciones de Entreno que tocan la base: armar el plan desde plantillas,
/// guardar un entreno (con récords y sugerencias de nivel) y registrar box.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../metas/providers/metas_providers.dart';
import '../domain/carrera.dart';
import '../domain/entreno_vivo.dart';
import '../domain/historial.dart';
import '../domain/plan_semanal.dart' show diaDe;
import '../domain/planes_listos.dart';
import '../domain/plantillas.dart';
import '../domain/progresiones.dart';
import '../domain/rutina.dart';
import '../domain/sesion.dart';
import '../providers/ejercicio_providers.dart';

/// Crea las rutinas de [plantillas] (las que aún no tenga) y devuelve todas
/// las rutinas creadas o encontradas, en el mismo orden.
Future<List<Rutina>> usarPlantillas(
  WidgetRef ref,
  List<Plantilla> plantillas,
) async {
  final repo = ref.read(ejercicioRepoProvider);
  final actuales = await repo.rutinas();
  var orden = actuales.length;
  final res = <Rutina>[];
  for (final p in plantillas) {
    final ya = actuales.where((r) => r.plantilla == p.clave);
    if (ya.isNotEmpty) {
      res.add(ya.first);
      continue;
    }
    res.add(await repo.guardarRutina(p.paraGuardar(orden: orden++)));
  }
  refrescarEntreno(ref);
  return res;
}

/// Activa un plan listo: crea las rutinas que falten y deja la semana
/// armada (los días fuera del plan, de descanso). Lo elige el usuario.
Future<void> usarPlanListo(WidgetRef ref, PlanListo plan) async {
  final rutinas = await usarPlantillas(ref, plan.plantillas);
  final porClave = {for (final r in rutinas) r.plantilla: r.id};
  await ref
      .read(ejercicioRepoProvider)
      .guardarPlan(plan.diasPlan((c) => porClave[c]));
  refrescarEntreno(ref);
}

class ResultadoEntreno {
  const ResultadoEntreno({
    required this.sesion,
    required this.records,
    required this.sugerencias,
  });
  final Sesion sesion;
  final List<String> records;
  final List<SugerenciaNivel> sugerencias;
}

/// Las sugerencias de subir de nivel que deja [registros]: solo para el
/// nivel en el que está el usuario (si entrenó una variante más fácil a
/// propósito, no insiste).
List<SugerenciaNivel> sugerenciasDe(
  List<SerieRegistrada> registros,
  Map<String, int> niveles,
) {
  final grupos = <String, List<SerieRegistrada>>{};
  for (final r in registros) {
    if (r.progresion == null || r.nivel == null) continue;
    (grupos['${r.progresion}#${r.nivel}'] ??= []).add(r);
  }
  final res = <SugerenciaNivel>[];
  final vistas = <String>{};
  for (final g in grupos.values) {
    final clave = g.first.progresion!;
    final nivel = g.first.nivel!;
    final actual = niveles[clave] ?? 0;
    if (nivel < actual || vistas.contains(clave)) continue;
    final s = sugerirSubida(clave, nivel, [
      for (final x in g) SerieHecha(reps: x.reps, segundos: x.segundos),
    ]);
    if (s != null) {
      vistas.add(clave);
      res.add(s);
    }
  }
  return res;
}

Future<ResultadoEntreno> guardarEntreno(WidgetRef ref, EntrenoVivo v) {
  final ahora = DateTime.now();
  return guardarSesionHecha(ref, v.aSesion(ahora, diaDe(ahoraLima(ahora))));
}

/// Guarda [nueva] y devuelve los récords y las subidas de nivel que deja.
Future<ResultadoEntreno> guardarSesionHecha(WidgetRef ref, Sesion nueva) async {
  final repo = ref.read(ejercicioRepoProvider);
  List<Sesion> antes = const [];
  Map<String, int> niveles = const {};
  try {
    antes = await ref.read(sesionesProvider.future);
    niveles = await ref.read(nivelesProvider.future);
  } catch (_) {}
  final sesion = await repo.guardarSesion(nueva);
  refrescarEntreno(ref);
  return ResultadoEntreno(
    sesion: sesion,
    records: recordsNuevos(antes, sesion),
    sugerencias: sugerenciasDe(sesion.series, niveles),
  );
}

/// Guarda una sesión de box y suma un avance a la meta "Volver al box".
Future<Sesion> guardarBox(
  WidgetRef ref, {
  required InfoBox box,
  DateTime? inicio,
  DateTime? fin,
  String? notas,
}) async {
  final repo = ref.read(ejercicioRepoProvider);
  final hoy = diaDe(ahoraLima());
  final s = await repo.guardarSesion(
    Sesion(
      tipo: TipoSesion.box,
      titulo: 'Box · ${box.modalidad.etiqueta}',
      dia: hoy,
      inicio: inicio,
      fin: fin,
      minutos: inicio != null && fin != null
          ? fin.difference(inicio).inMinutes
          : box.minutos,
      box: box,
      notas: notas,
    ),
  );
  await repo.avanceMeta(
    'box',
    hoy,
    nota: '${box.rounds} rounds de ${box.modalidad.etiqueta.toLowerCase()}',
  );
  refrescarEntreno(ref);
  // La meta "Volver al box" sumó un avance: Mis metas lo muestra al toque.
  ref.invalidate(metasProvider);
  return s;
}

/// "Ya entrené": registra un entreno sin series (lo hizo sin la app).
Future<Sesion> registrarRapido(
  WidgetRef ref, {
  required String titulo,
  required int minutos,
  String? rutinaId,
  DateTime? dia,
}) async {
  final s = await ref
      .read(ejercicioRepoProvider)
      .guardarSesion(
        Sesion(
          tipo: TipoSesion.calistenia,
          titulo: titulo,
          rutinaId: rutinaId,
          dia: diaDe(dia ?? ahoraLima()),
          minutos: minutos,
        ),
      );
  refrescarEntreno(ref);
  return s;
}

/// Los ejercicios de una rutina con el nivel del usuario ya aplicado.
List<EjercicioRutina> ejerciciosResueltos(Rutina r, Map<String, int> niveles) =>
    [for (final e in r.ejercicios) resolverEjercicio(e, niveles)];

/// Una salida completa en UNA sesión: trote (si hubo), series y sensación.
/// Solo trote va como "otro"; con series es calistenia.
Sesion sesionDeSalida({
  required String titulo,
  required DateTime dia,
  required int minutos,
  String? rutinaId,
  DateTime? inicio,
  DateTime? fin,
  int troteMin = 0,
  double? km,
  Sensacion? sensacion,
  List<SerieRegistrada> series = const [],
}) => Sesion(
  tipo: series.isEmpty && troteMin > 0
      ? TipoSesion.otro
      : TipoSesion.calistenia,
  titulo: titulo,
  rutinaId: rutinaId,
  dia: diaDe(dia),
  inicio: inicio,
  fin: fin,
  minutos: minutos,
  series: series,
  carrera: troteMin > 0 ? Carrera(minutos: troteMin, km: km) : null,
  sensacion: sensacion,
);

/// Series marcadas como hechas sin contar repeticiones ("Ya lo hice"): no
/// se inventa cuántas fueron.
List<SerieRegistrada> seriesSinContar(List<EjercicioRutina> ejercicios) => [
  for (final (i, e) in ejercicios.indexed)
    for (var s = 1; s <= e.series; s++)
      SerieRegistrada(
        ejercicio: e.nombre,
        progresion: e.progresion,
        nivel: e.nivel,
        orden: i,
        serie: s,
      ),
];
