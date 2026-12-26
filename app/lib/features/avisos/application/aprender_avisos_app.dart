import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/notificaciones/plan_avisos.dart';
import '../../../core/notificaciones/registro_avisos.dart';
import '../../../core/notificaciones_service.dart';
import '../domain/aprender_avisos.dart';

/// Lee y guarda las cuentas por tipo de aviso.
Future<Map<String, CuentaAviso>> leerCuentas() async => {
  for (final e in (await RegistroAvisos.cuentasCrudas()).entries)
    e.key: CuentaAviso.deJson(e.value),
};

/// Pone al día las cuentas con lo que ya sonó (lo llama el sincronizador y
/// la bandeja). No pregunta nada: solo cuenta.
Future<Map<String, CuentaAviso>> contarAvisos(NotificacionesService svc) async {
  final nuevas = actualizarCuentas(
    await leerCuentas(),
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

/// Lo que la bandeja pregunta hoy (o nada): (tipo, su cuenta).
typedef PreguntaAviso = ({String tipo, CuentaAviso cuenta});

final preguntaAvisoProvider = FutureProvider.autoDispose<PreguntaAviso?>((
  ref,
) async {
  final svc = ref.read(notificacionesServiceProvider);
  final cuentas = await contarAvisos(svc);
  final tipo = tipoParaPreguntar(
    cuentas,
    preguntados: await RegistroAvisos.preguntados(),
    ajustados: (await RegistroAvisos.aprendido()).keys,
    sabeSiLoQuitaste: await svc.activas() != null,
  );
  return tipo == null ? null : (tipo: tipo, cuenta: cuentas[tipo]!);
});

/// Guarda lo que respondiste y rearma los avisos. [ajuste] `null` = "No".
Future<void> responderPregunta(
  NotificacionesService svc,
  String tipo,
  AjusteAprendido? ajuste,
) async {
  await RegistroAvisos.anotarPreguntado(tipo);
  if (ajuste != null) await RegistroAvisos.guardarAprendido(tipo, ajuste);
  await svc.reaplicar();
}

/// Deshace un ajuste (vuelve a sonar como antes).
Future<void> deshacerAjuste(NotificacionesService svc, String tipo) async {
  await RegistroAvisos.olvidarAprendido(tipo);
  await svc.reaplicar();
}
