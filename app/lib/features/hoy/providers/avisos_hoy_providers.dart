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
import '../../agenda/providers/avisos_agenda_providers.dart';
import '../../aprender/providers/lo_que_sabe_providers.dart'
    show avisosAprenderProvider;
import '../../asistente/conversar/conversar_providers.dart';
import '../../asistente/entender/por_confirmar.dart';
import '../../ejercicio/providers/ejercicio_providers.dart';
import '../../finanzas/application/avisos_hoy_finanzas.dart';
import '../../metas/providers/metas_providers.dart';
import '../../nutricion/providers/nutricion_providers.dart';
import '../../tareas/providers/avisos_hoy_tareas.dart';
import '../../sueno/application/acciones_sueno.dart';
import '../../sueno/domain/avisos_sueno.dart';
import '../../sueno/providers/sueno_providers.dart';
import '../domain/aviso_hoy.dart';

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
        // "Completar" no corre nada aquí: abre Sueño, donde elige la hora.
        alAccionar: a.accion == AccionSueno.completarNoche
            ? null
            : () async {
                switch (a.accion) {
                  case AccionSueno.meVoyADormir:
                    await acciones.meVoyADormir();
                  case AccionSueno.yaEstoyDespierto:
                    await acciones.yaEstoyDespierto();
                  case AccionSueno.completarNoche:
                    return;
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

/// Fuentes de avisos de cada área.
final List<FutureProvider<List<AvisoHoy>>> _fuentes = [
  avisosHoyTareasProvider,
  avisosHoyAgendaProvider,
  avisosHoyFinanzasProvider,
  avisosHoyNutricionProvider,
  avisosHoyMetasProvider,
  _avisosSuenoComoHoy,
  _avisosEjercicioComoHoy,
  avisosSeguimientoProvider,
  avisosPorConfirmarProvider,
  avisosAprenderProvider,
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
