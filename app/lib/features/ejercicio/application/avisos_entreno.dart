/// Avisos del teléfono de Entreno: fin del descanso, campanas de los rounds
/// de box y "hoy toca entreno". Son notificaciones locales programadas, así
/// suenan aunque la pantalla esté apagada o la app en segundo plano.
library;

import 'package:flutter/foundation.dart' show debugPrint;

import '../../../core/comandos/fechas_es.dart' show limaAInstante;
import '../../../core/notificaciones_service.dart';
import '../domain/plan_semanal.dart';
import '../domain/temporizador.dart';

/// Payload que abre Cuerpo > Entreno.
const payloadEjercicio = 'ejercicio';

/// El canal Ejercicio (de NOTIFICACIONES): sin tope diario ni agrupación.
const canalEjercicio = CanalNotif.ejercicio;

/// Id estable para un aviso de Entreno (FNV-1a de 31 bits).
int idAvisoEjercicio(String clave) {
  var hash = 0x811c9dc5;
  for (final code in 'ejercicio#$clave'.codeUnits) {
    hash ^= code;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}

/// Máximo de rounds con campana (más que esto no se programa).
const kMaxRoundsAviso = 15;

class AvisosEntreno {
  AvisosEntreno(this._notif);
  final NotificacionesService _notif;

  static final _idDescanso = idAvisoEjercicio('descanso');

  /// [prioridad]: fin del descanso y campanas. Lo pediste tú en ese
  /// momento, así que suena con prioridad (pantalla apagada, horas de
  /// silencio). "Hoy toca" va normal y respeta el silencio.
  Future<void> _poner(
    int id,
    String titulo,
    String cuerpo,
    DateTime cuando, {
    bool prioridad = true,
  }) async {
    if (!cuando.isAfter(DateTime.now())) return;
    try {
      if (prioridad) {
        await _notif.programarConPrioridad(
          id: id,
          titulo: titulo,
          cuerpo: cuerpo,
          cuando: cuando,
          payload: payloadEjercicio,
        );
      } else {
        await _notif.programar(
          id: id,
          titulo: titulo,
          cuerpo: cuerpo,
          cuando: cuando,
          exacto: true,
          canal: canalEjercicio,
          payload: payloadEjercicio,
        );
      }
    } catch (e) {
      debugPrint('Entreno: no pude programar el aviso ($e).');
    }
  }

  Future<void> _quitar(int id) async {
    try {
      await _notif.cancelar(id);
    } catch (_) {}
  }

  /// Avisa cuando termina el descanso (reemplaza el anterior).
  Future<void> finDescanso(DateTime fin, String siguiente) =>
      _poner(_idDescanso, 'Se acabó el descanso', 'Vamos con $siguiente.', fin);

  /// Avisa cuando se cumple el tiempo de trote (usa el mismo hueco que el
  /// descanso: nunca corren a la vez).
  Future<void> finTrote(DateTime fin, String siguiente) =>
      _poner(_idDescanso, 'Trote cumplido', siguiente, fin);

  Future<void> quitarDescanso() => _quitar(_idDescanso);

  /// Programa todas las campanas de los rounds que empezaron en [inicio].
  Future<void> campanas(ConfigRounds c, DateTime inicio) async {
    await quitarCampanas();
    for (final x in campanasRounds(c, inicio)) {
      if (x.round > kMaxRoundsAviso) break;
      await _poner(
        idAvisoEjercicio('round#${x.round}#${x.tipo.name}'),
        x.titulo,
        x.cuerpo,
        x.cuando,
      );
    }
  }

  Future<void> quitarCampanas() async {
    for (var i = 1; i <= kMaxRoundsAviso; i++) {
      for (final t in TipoCampana.values) {
        await _quitar(idAvisoEjercicio('round#$i#${t.name}'));
      }
    }
  }

  /// "Hoy toca entreno" a la hora del plan, para los próximos 7 días. Quita
  /// los de días que ya no tocan.
  Future<void> hoyToca(
    PlanSemanal plan,
    DateTime ahoraLima,
    String Function(DiaPlan) nombreDe,
    int Function(DiaPlan) minutosDe, {
    bool hechoHoy = false,
  }) async {
    final hoy = diaDe(ahoraLima);
    final proximos = plan.proximos(ahoraLima, n: 7);
    final claves = <int>{};
    for (final p in proximos) {
      if (hechoHoy && diaDe(p.cuando) == hoy) continue;
      final id = idAvisoEjercicio('hoy#${diaDe(p.cuando).toIso8601String()}');
      claves.add(id);
      final n = nombreDe(p.dia);
      await _poner(
        id,
        'Hoy toca $n',
        'Son las ${p.dia.horaTexto}: unos ${minutosDe(p.dia)} min y listo.',
        limaAInstante(p.cuando),
        prioridad: false,
      );
    }
    for (var i = 0; i < 8; i++) {
      final d = hoy.add(Duration(days: i));
      final id = idAvisoEjercicio('hoy#${d.toIso8601String()}');
      if (!claves.contains(id)) await _quitar(id);
    }
  }
}
