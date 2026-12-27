import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/aprender/aprender_providers.dart';
import '../../../core/aprender/memoria.dart';
import '../../../core/aprender/motor.dart';
import '../../../core/aprender/sabido.dart';
import '../../../core/notificaciones/memoria_avisos.dart';
import '../../../core/notificaciones/plan_avisos.dart';
import '../../../core/notificaciones/registro_avisos.dart';
import '../../../core/notificaciones_service.dart';
import '../../../core/plataforma.dart' show esIos;
import '../domain/aprender_avisos.dart';

/// Lee y guarda las cuentas por tipo de aviso.
Future<Map<String, CuentaAviso>> leerCuentas() async => {
  for (final e in (await RegistroAvisos.cuentasCrudas()).entries)
    e.key: CuentaAviso.deJson(e.value),
};

/// Pone al día las cuentas con lo que ya sonó (lo llama el sincronizador y
/// la bandeja). No pregunta nada: solo cuenta. Con lo de avisos en pausa no
/// mira nada.
Future<Map<String, CuentaAviso>> contarAvisos(NotificacionesService svc) async {
  final antes = await leerCuentas();
  final memoria = await RegistroAvisos.memoriaComun();
  if (memoria.estaPausada(AreaAprender.avisos)) return antes;
  final nuevas = actualizarCuentas(
    antes,
    entregados: await RegistroAvisos.entregados(),
    bitacora: await RegistroAvisos.bitacora(),
    activas: await svc.activas(),
    hechos: await RegistroAvisos.hechos(),
    ahora: DateTime.now(),
  );
  await RegistroAvisos.guardarCuentasCrudas({
    for (final e in nuevas.entries) e.key: e.value.toJson(),
  });
  return nuevas;
}

Future<void>? _pasando;

/// Pasa a la memoria común lo que respondiste en la ronda 3 (una sola vez):
/// lo ya decidido sigue igual y la pregunta no vuelve a salir.
Future<void> pasarAvisosAMemoriaComun(MemoriaAprenderNotifier m) =>
    _pasando ??= _pasar(m).whenComplete(() => _pasando = null);

Future<void> _pasar(MemoriaAprenderNotifier m) async {
  if (await RegistroAvisos.enMemoria()) return;
  final ajustes = await RegistroAvisos.aprendidoViejo();
  final preguntados = await RegistroAvisos.preguntados();
  final todos = {...preguntados, ...ajustes.keys};
  if (todos.isNotEmpty) {
    await m.migrar(
      (mem) => migrarAvisos(
        mem,
        ajustes: ajustes,
        preguntados: preguntados,
        ahora: DateTime.now(),
      ),
    );
    // Solo se da por pasado si quedó en el disco; si no, se reintenta.
    final guardado = respondidos(await RegistroAvisos.memoriaComun());
    if (!guardado.containsAll(todos)) return;
  }
  await RegistroAvisos.marcarEnMemoria();
}

/// Lo que la bandeja pregunta hoy (o nada): (tipo, su cuenta).
typedef PreguntaAviso = ({String tipo, CuentaAviso cuenta, DateTime? desde});

final preguntaAvisoProvider = FutureProvider.autoDispose<PreguntaAviso?>((
  ref,
) async {
  final svc = ref.read(notificacionesServiceProvider);
  final notifier = ref.read(memoriaAprenderProvider.notifier);
  await notifier.listo;
  await pasarAvisosAMemoriaComun(notifier);
  final memoria = ref.watch(memoriaAprenderProvider);
  final cuentas = await contarAvisos(svc);
  final tipo = tipoParaPreguntar(
    cuentas,
    memoria: memoria,
    sabeSiLoQuitaste: await svc.activas() != null,
    ahora: DateTime.now(),
  );
  return tipo == null
      ? null
      : (
          tipo: tipo,
          cuenta: cuentas[tipo]!,
          desde: memoria.olvidadoDesde(temaAviso(tipo)),
        );
});

/// Guarda lo que respondiste en la memoria común y rearma los avisos.
/// [ajuste] `null` = "No": suena como siempre y no se vuelve a preguntar.
Future<void> responderPregunta(
  MemoriaAprenderNotifier memoria,
  NotificacionesService svc,
  String tipo,
  AjusteAprendido? ajuste,
) async {
  await memoria.corregir(temaAviso(tipo), valorDeAjuste(ajuste));
  await svc.reaplicar();
}

/// Deshace un ajuste: vuelve a sonar como antes, sin volver a preguntar.
Future<void> deshacerAjuste(
  MemoriaAprenderNotifier memoria,
  NotificacionesService svc,
  String tipo,
) async {
  await memoria.corregir(temaAviso(tipo), kValorIgual);
  await svc.reaplicar();
}

/// Las cuentas, para "Lo que Matix sabe de ti".
final cuentasAvisosProvider =
    FutureProvider.autoDispose<Map<String, CuentaAviso>>(
      (ref) => leerCuentas(),
    );

/// Lo aprendido de tus avisos, en "Lo que Matix sabe de ti".
final sabidoAvisosProvider = Provider.autoDispose<List<Sabido>>((ref) {
  final memoria = ref.watch(memoriaAprenderProvider);
  final notifier = ref.read(memoriaAprenderProvider.notifier);
  return sabidoDeAvisos(
    memoria,
    ref.watch(cuentasAvisosProvider).valueOrNull ?? const {},
    sabeSiLoQuitaste: !esIos,
    olvidar: notifier.olvidar,
  );
});

/// Cuando cambia lo que se aplica a tus avisos desde "Lo que Matix sabe de
/// ti" (corregir, olvidar, pausar), los rearma.
class VigiaAprenderAvisos {
  VigiaAprenderAvisos(this._ref);
  final Ref _ref;
  bool _escuchando = false;

  Future<void> iniciar() async {
    if (_escuchando) return;
    _escuchando = true;
    final notifier = _ref.read(memoriaAprenderProvider.notifier);
    await notifier.listo;
    try {
      await pasarAvisosAMemoriaComun(notifier);
    } catch (_) {}
    var firma = firmaAvisos(_ref.read(memoriaAprenderProvider));
    _ref.listen<Memoria>(memoriaAprenderProvider, (_, m) {
      final f = firmaAvisos(m);
      if (f == firma) return;
      firma = f;
      _ref.read(notificacionesServiceProvider).reaplicar().catchError((_) {});
    });
  }
}

final vigiaAprenderAvisosProvider = Provider<VigiaAprenderAvisos>(
  VigiaAprenderAvisos.new,
);
