/// "Lo importante hoy": junta los `AvisoHoy` de cada área, quita los que
/// descartaste hoy y los ordena por urgencia (docs/Revision_Apartados.md §1).
///
/// - [avisosHoyProvider]: la lista lista para mostrar (Hoy, bandeja y resumen
///   de la mañana de NOTIFICACIONES).
/// - [descartadosHoyProvider]: ids descartados hoy (se guardan por día en
///   SharedPreferences; mañana vuelven si siguen aplicando).
///
/// Para sumar un área: agrega su `avisosHoy<Area>Provider` en [_fuentes].
/// Una fuente que falla no tumba a las demás.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../ejercicio/providers/ejercicio_providers.dart';
import '../../tareas/domain/mover_tareas.dart';
import '../../tareas/providers/tareas_providers.dart';
import '../../sueno/application/acciones_sueno.dart';
import '../../sueno/domain/avisos_sueno.dart';
import '../../sueno/providers/sueno_providers.dart';
import '../domain/aviso_hoy.dart';
import '../domain/hoy.dart' show atrasadas;

/// Cuántos avisos caben en la franja de Hoy; el resto va como "y N más".
const kMaxAvisosHoy = 3;

String _claveDia() {
  final h = ahoraLima();
  final m = h.month.toString().padLeft(2, '0');
  final d = h.day.toString().padLeft(2, '0');
  return 'matix.avisos_descartados.${h.year}-$m-$d';
}

class DescartadosHoyNotifier extends AsyncNotifier<Set<String>> {
  @override
  Future<Set<String>> build() async {
    try {
      final p = await SharedPreferences.getInstance();
      return (p.getStringList(_claveDia()) ?? const []).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  Future<void> descartar(String id) async {
    final nuevo = {...?state.valueOrNull, id};
    state = AsyncData(nuevo);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(_claveDia(), nuevo.toList());
    } catch (_) {
      // Sin prefs, el descarte dura lo que dure la app abierta.
    }
  }

  Future<void> deshacer(String id) async {
    final nuevo = {...?state.valueOrNull}..remove(id);
    state = AsyncData(nuevo);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(_claveDia(), nuevo.toList());
    } catch (_) {}
  }
}

final descartadosHoyProvider =
    AsyncNotifierProvider<DescartadosHoyNotifier, Set<String>>(
      DescartadosHoyNotifier.new,
    );

/// Sueño: traduce su `AvisoSueno` (la acción corre sin salir de Hoy).
final _avisosSuenoComoHoy = FutureProvider<List<AvisoHoy>>((ref) async {
  final l = await ref.watch(avisosHoySuenoProvider.future);
  final acciones = ref.read(accionesSuenoProvider);
  return [
    for (final a in l)
      AvisoHoy(
        id: 'sueno:${a.id}',
        area: AreaAviso.sueno,
        prioridad: a.prioridad,
        titulo: a.titulo,
        detalle: a.detalle,
        accion: a.textoAccion,
        ruta: 'sueno',
        // La alarma sin confirmar no se descarta: se confirma.
        descartable: a.accion != AccionSueno.yaEstoyDespierto,
        alAccionar: () async {
          switch (a.accion) {
            case AccionSueno.meVoyADormir:
              await acciones.meVoyADormir();
            case AccionSueno.yaEstoyDespierto:
              await acciones.yaEstoyDespierto();
          }
          ref.invalidate(avisosHoySuenoProvider);
        },
      ),
  ];
});

/// Ejercicio: mismos campos; "Empezar" abre su ruta.
final _avisosEjercicioComoHoy = FutureProvider<List<AvisoHoy>>((ref) async {
  final l = await ref.watch(avisosHoyEjercicioProvider.future);
  return [
    for (final a in l)
      AvisoHoy(
        id: 'ejercicio:${a.id}',
        area: AreaAviso.entreno,
        prioridad: a.prioridad,
        titulo: a.titulo,
        detalle: a.detalle,
        accion: a.accion,
        ruta: a.ruta,
        descartable: a.descartable,
      ),
  ];
});

/// Atrasadas (provisional hasta `avisosHoyTareasProvider` de TAREAS): las
/// de la última semana pasan a hoy en un toque; si hay más viejas, abre la
/// revisión una por una.
final _avisosAtrasadas = FutureProvider<List<AvisoHoy>>((ref) async {
  final todas = await ref.watch(tareasProvider.future);
  final ahora = DateTime.now();
  final a = atrasadas(todas, ahora);
  if (a.vacio) return const [];
  final semana = a.semana;
  return [
    AvisoHoy(
      id: 'tareas:atrasadas',
      area: AreaAviso.tareas,
      prioridad: PrioridadAviso.alta,
      titulo: 'Atrasadas: ${a.texto}',
      detalle: semana.isEmpty ? 'Revísalas una por una' : 'Pásalas a hoy',
      accion: semana.isEmpty ? 'Revisar' : 'Mover a hoy',
      ruta: 'vencidas',
      alAccionar: semana.isEmpty
          ? null
          : () async {
              final repo = ref.read(tareasRepositoryProvider);
              for (final t in semana) {
                if (yaEstaPara(t, DestinoRapido.hoy, ahora)) continue;
                await repo.actualizar(
                  t.id,
                  cambiosMover(t, DestinoRapido.hoy, ahora),
                );
              }
              ref.invalidate(tareasProvider);
            },
    ),
  ];
});

/// Fuentes de avisos de cada área.
final List<FutureProvider<List<AvisoHoy>>> _fuentes = [
  _avisosAtrasadas,
  _avisosSuenoComoHoy,
  _avisosEjercicioComoHoy,
];

/// Todos los avisos de hoy, sin descartados y ordenados por urgencia.
final avisosHoyProvider = FutureProvider<List<AvisoHoy>>((ref) async {
  final descartados = await ref.watch(descartadosHoyProvider.future);
  final listas = await Future.wait([
    for (final f in _fuentes)
      ref.watch(f.future).catchError((Object _) => const <AvisoHoy>[]),
  ]);
  return ordenarAvisos(listas.expand((l) => l), descartados: descartados);
});
