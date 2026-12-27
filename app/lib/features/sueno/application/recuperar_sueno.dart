/// Recuperar sueño en el día: lo que se guarda en el teléfono (la siesta de
/// hoy y "Hoy no"), los avisos de la siesta y el provider de la tarjeta.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/notif_id.dart';
import '../../../core/notificaciones_service.dart';
import '../../agenda/domain/linea_tiempo.dart';
import '../../eventos/domain/evento.dart';
import '../../eventos/providers/eventos_providers.dart';
import '../../tareas/domain/tarea.dart';
import '../../tareas/providers/tareas_providers.dart';
import '../../../core/aprender/aprender_providers.dart';
import '../../../core/aprender/sabido.dart';
import '../domain/ajuste_sueno.dart';
import '../domain/aprendido_sueno.dart';
import '../../modo_cama/data/lo_aprendido_cama.dart';
import '../../modo_cama/domain/aprendizaje_cama.dart' show sabidoCama;
import '../domain/horario_sueno.dart';
import '../domain/recuperar_sueno.dart';
import '../domain/registro_sueno.dart';
import '../providers/sueno_providers.dart';
import 'acciones_sueno.dart' show payloadSueno;

/// Lo de hoy guardado en el teléfono. La siesta va aparte de las noches:
/// no se suma a las horas de ninguna noche ni la cambia.
class RecuperarHoy {
  const RecuperarHoy({this.siesta, this.hoyNo = false});

  final Intervalo? siesta;
  final bool hoyNo;
}

/// Ids de los dos avisos de la siesta: acostarse (0) y levantarse (1).
int idSiesta(int aviso) => notifIdDeNudge('sueno-siesta', aviso);

String _hoyIso() => fechaIso(_hoyLima());

DateTime _hoyLima() {
  final p = ahoraLima();
  return DateTime.utc(p.year, p.month, p.day);
}

class RecuperarHoyNotifier extends AsyncNotifier<RecuperarHoy> {
  static const _kSiesta = 'sueno_siesta_hoy';
  static const _kHoyNo = 'sueno_recuperar_hoy_no';

  @override
  Future<RecuperarHoy> build() async {
    try {
      final p = await SharedPreferences.getInstance();
      final hoy = _hoyIso();
      return RecuperarHoy(
        siesta: _leerSiesta(p.getString(_kSiesta), hoy),
        hoyNo: p.getString(_kHoyNo) == hoy,
      );
    } catch (_) {
      return const RecuperarHoy();
    }
  }

  static Intervalo? _leerSiesta(String? s, String hoy) {
    final partes = (s ?? '').split('|');
    if (partes.length != 3 || partes[0] != hoy) return null;
    final a = int.tryParse(partes[1]);
    final b = int.tryParse(partes[2]);
    if (a == null || b == null) return null;
    return (
      inicio: DateTime.fromMillisecondsSinceEpoch(a, isUtc: true),
      fin: DateTime.fromMillisecondsSinceEpoch(b, isUtc: true),
    );
  }

  Future<void> guardarSiesta(Intervalo? s) async {
    state = AsyncData(
      RecuperarHoy(siesta: s, hoyNo: state.valueOrNull?.hoyNo ?? false),
    );
    try {
      final p = await SharedPreferences.getInstance();
      if (s == null) {
        await p.remove(_kSiesta);
      } else {
        await p.setString(
          _kSiesta,
          '${_hoyIso()}|${s.inicio.millisecondsSinceEpoch}|'
          '${s.fin.millisecondsSinceEpoch}',
        );
      }
    } catch (_) {}
  }

  Future<void> hoyNo() async {
    state = AsyncData(
      RecuperarHoy(siesta: state.valueOrNull?.siesta, hoyNo: true),
    );
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kHoyNo, _hoyIso());
    } catch (_) {}
  }
}

final recuperarHoyProvider =
    AsyncNotifierProvider<RecuperarHoyNotifier, RecuperarHoy>(
      RecuperarHoyNotifier.new,
    );

/// Lo ocupado de un día: eventos con hora y tareas con hora (el bloque si
/// está agendada; si no, la media hora antes de que venza).
List<Intervalo> ocupadoDe(DiaAgenda dia) => [
  for (final i in dia.conHora)
    if (i.evento case final Evento e)
      (
        inicio: e.iniciaEn,
        fin: e.terminaEn ?? e.iniciaEn.add(const Duration(hours: 1)),
      )
    else if (i.tarea case final Tarea t)
      if (t.bloqueInicio != null)
        (
          inicio: t.bloqueInicio!,
          fin: t.bloqueFin ?? t.bloqueInicio!.add(const Duration(minutes: 30)),
        )
      else
        (inicio: i.cuando.subtract(const Duration(minutes: 30)), fin: i.cuando),
];

/// Lo primero con hora de [eventosManana] (o null).
PrimeroManana? primeroDe(List<Evento> eventosManana) {
  for (final e in eventosManana) {
    if (!e.todoElDia) return (titulo: e.titulo, inicio: e.iniciaEn);
  }
  return null;
}

/// El plan de ajuste gradual para la próxima noche (null sin noches
/// suficientes). Solo sugiere: el horario guardado no cambia.
final ajusteSuenoProvider = FutureProvider<AjusteSueno?>((ref) async {
  final horario = await ref.watch(horarioSuenoProvider.future);
  final todas = await ref.watch(nochesSuenoProvider.future);
  // Con el aprendizaje común: en pausa no hay plan gradual; lo olvidado no
  // cuenta. Hasta leer tus decisiones no se arma nada a ciegas.
  await ref.read(memoriaAprenderProvider.notifier).listo;
  final noches = nochesParaAprender(todas, ref.watch(memoriaAprenderProvider));
  if (noches == null) return null;
  return ajusteSueno(
    horario: horario,
    noches: noches,
    ahora: DateTime.now().toUtc(),
  );
});

/// La sugerencia de hoy para la tarjeta "Recupera tu sueño" (null = no se
/// muestra). Usa la agenda de hoy y la de mañana; si no cargan, sigue sin
/// ellas (sin siesta propuesta a ciegas: con agenda vacía igual se busca
/// hueco, pero sin la de mañana no se avisa la salida).
final recuperarSuenoProvider = FutureProvider<SugerenciaSueno?>((ref) async {
  final horario = await ref.watch(horarioSuenoProvider.future);
  final noches = await ref.watch(nochesSuenoProvider.future);
  final local = await ref.watch(recuperarHoyProvider.future);
  final plan = await ref.watch(ajusteSuenoProvider.future);
  var eventos = const <Evento>[];
  var tareas = const <Tarea>[];
  try {
    eventos = await ref.watch(eventosProvider.future);
  } catch (_) {}
  try {
    tareas = await ref.watch(tareasProvider.future);
  } catch (_) {}
  final p = ahoraLima();
  final hoy = DateTime(p.year, p.month, p.day);
  final manana = hoy.add(const Duration(days: 1));
  return sugerenciaSueno(
    horario: horario,
    noches: noches,
    ocupadoHoy: ocupadoDe(armarDia(hoy, eventosDelDia(eventos, hoy), tareas)),
    primeroManana: primeroDe(eventosDelDia(eventos, manana)),
    ahora: DateTime.now().toUtc(),
    siestaHoy: local.siesta,
    hoyNo: local.hoyNo,
    metaPlan: plan?.metaHoy,
  );
});

/// Agenda la siesta: la guarda y programa el aviso para acostarse y el de
/// levantarse (este suena sí o sí, como una alarma). Devuelve si quedaron.
Future<bool> agendarSiesta(Ref ref, Intervalo s) async {
  await ref.read(recuperarHoyProvider.notifier).guardarSiesta(s);
  final n = ref.read(notificacionesServiceProvider);
  final hora = horaAmPm(minutoLima(s.fin));
  var ok = true;
  try {
    await n.programar(
      id: idSiesta(0),
      titulo: 'Hora de tu siesta',
      cuerpo: 'Acuéstate ya: te despierto a las $hora.',
      cuando: s.inicio,
      exacto: true,
      payload: payloadSueno,
      canal: CanalNotif.sueno,
    );
    ok = await n.programarConPrioridad(
      id: idSiesta(1),
      titulo: 'Arriba, terminó tu siesta',
      cuerpo: 'Levántate y toma un poco de luz o agua para despejarte.',
      cuando: s.fin,
      payload: payloadSueno,
      canal: CanalNotif.sueno,
    );
  } catch (e) {
    debugPrint('Sueño: no pude programar los avisos de la siesta ($e).');
    ok = false;
  }
  ref.invalidate(recuperarSuenoProvider);
  return ok;
}

/// Quita la siesta de hoy y sus dos avisos.
Future<void> quitarSiesta(Ref ref) async {
  await ref.read(recuperarHoyProvider.notifier).guardarSiesta(null);
  final n = ref.read(notificacionesServiceProvider);
  for (final i in [0, 1]) {
    try {
      await n.cancelar(idSiesta(i));
    } catch (_) {}
  }
  ref.invalidate(recuperarSuenoProvider);
}

/// "Hoy no": la tarjeta se calla hasta mañana.
Future<void> recuperarHoyNo(Ref ref) async {
  await ref.read(recuperarHoyProvider.notifier).hoyNo();
  ref.invalidate(recuperarSuenoProvider);
}

/// Para llamar desde widgets.
final accionesRecuperarProvider = Provider<AccionesRecuperar>(
  AccionesRecuperar.new,
);

class AccionesRecuperar {
  AccionesRecuperar(this._ref);
  final Ref _ref;

  Future<bool> agendar(Intervalo s) => agendarSiesta(_ref, s);
  Future<void> quitar() => quitarSiesta(_ref);
  Future<void> hoyNo() => recuperarHoyNo(_ref);
}

/// Lo que Sueño y el Modo cama saben de ti, para "Lo que Matix sabe de ti".
final sabidoSuenoProvider = Provider<List<Sabido>>((ref) {
  final memoria = ref.watch(memoriaAprenderProvider);
  return [
    ...sabidoSueno(ref.watch(ajusteSuenoProvider).valueOrNull),
    ...sabidoCama(
      ref.watch(loAprendidoCamaProvider).valueOrNull ?? const [],
      memoria,
      ahoraLima(),
    ),
  ];
});
