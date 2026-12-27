import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/aprender/aprender_providers.dart';
import '../../../core/aprender/memoria.dart';
import '../../../core/aprender/motor.dart';
import '../../../core/aprender/sabido.dart';
import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../asistente/aprendizaje/aprendizaje_providers.dart';
import '../../asistente/aprendizaje/aprendizaje_repository.dart';
import '../../asistente/conversar/conversar_providers.dart';
import '../../asistente/conversar/habitos.dart';
import '../../avisos/application/aprender_avisos_app.dart'
    show sabidoAvisosProvider;
import '../../finanzas/providers/aprendido_plata_providers.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../../hoy/domain/aviso_hoy.dart';
import '../../sueno/application/recuperar_sueno.dart' show sabidoSuenoProvider;
import '../../tareas/providers/aprendido_tareas_providers.dart';
import '../../tareas/providers/tareas_providers.dart';

/// Quién aprende qué. Para sumar un área: un `Provider<List<Sabido>>` aquí.
final List<ProviderListenable<List<Sabido>>> fuentesSabido = [
  sabidoPlataProvider,
  sabidoTareasProvider,
  sabidoAvisosProvider,
  sabidoSuenoProvider,
  _deTusRespuestas,
  _deTusCorrecciones,
];

/// Lo que ya contaba el chat de tus respuestas (cuánto te toman las cosas,
/// qué preguntas saltas). Se guarda y se olvida en su propio repositorio.
final _deTusRespuestas = Provider.autoDispose<List<Sabido>>((ref) {
  final app = ref.container;
  final l = ref.watch(loAprendidoProvider).valueOrNull ?? const <Aprendido>[];
  return [
    for (final a in l)
      Sabido(
        id: 'respuestas|${a.texto}',
        area: AreaAprender.tareas,
        texto: a.texto,
        porque: a.detalle,
        nivel: a.seguro ? NivelAprender.sugiere : NivelAprender.nada,
        alOlvidar: () async {
          final repo = app.read(habitosRepoProvider);
          final cat = a.olvidarCategoria;
          await (cat != null
              ? repo.anotar(cat, 'categoria', 'olvidado')
              : repo.olvidar(a.filas));
          app.invalidate(loAprendidoProvider);
        },
      ),
  ];
});

final _deTusCorrecciones = Provider<List<Sabido>>((ref) {
  final app = ref.container;
  final l =
      ref.watch(aliasAprendidosProvider).valueOrNull ??
      const <AliasAprendido>[];
  return [
    for (final a in l)
      Sabido(
        id: 'alias|${a.tipo.name}|${a.clave}',
        area: AreaAprender.chat,
        texto: a.describir(),
        porque: 'Me corregiste en el chat',
        alOlvidar: () async {
          await app.read(aprendizajeRepoProvider).olvidar(a);
          app.invalidate(aliasAprendidosProvider);
        },
      ),
  ];
});

final todoLoSabidoProvider = Provider.autoDispose<List<Sabido>>(
  (ref) => [for (final f in fuentesSabido) ...ref.watch(f)],
);

/// Borra todo lo aprendido, de todas las áreas. No toca tus datos.
/// Recibe el contenedor de la app para terminar aunque salgas de la pantalla.
Future<void> olvidarTodoLoSabido(ProviderContainer ref) async {
  final memoria = ref.read(memoriaAprenderProvider.notifier);
  final habitos = ref.read(habitosRepoProvider);
  final alias = ref.read(aprendizajeRepoProvider);
  final respuestas =
      ref.read(loAprendidoProvider).valueOrNull ?? const <Aprendido>[];
  final correcciones =
      ref.read(aliasAprendidosProvider).valueOrNull ?? const <AliasAprendido>[];
  await memoria.olvidarTodo();
  await habitos.olvidarTodo();
  for (final a in respuestas) {
    final cat = a.olvidarCategoria;
    if (cat != null) await habitos.anotar(cat, 'categoria', 'olvidado');
  }
  for (final a in correcciones) {
    await alias.olvidar(a);
  }
  ref.invalidate(loAprendidoProvider);
  ref.invalidate(aliasAprendidosProvider);
}

/// "Sí, déjalo así" a la frase de la semana.
Future<void> aceptarFrase(MemoriaAprenderNotifier m, Sabido s) async {
  await m.confirmar(s.tema!, s.valor!);
  await m.responderFrase();
}

/// "No": lo olvida y vuelve a mirar desde cero.
Future<void> rechazarFrase(MemoriaAprenderNotifier m, Sabido s) async {
  await m.olvidar(s.tema!);
  await m.responderFrase();
}

/// La frase de la semana, con la forma de un aviso de Hoy. Sale solo el día
/// en que Matix la dice por primera vez; después queda en la pantalla.
/// Hoy la suma en `avisosHoyProvider`; no va a notificaciones ni widgets.
final avisosAprenderProvider = FutureProvider<List<AvisoHoy>>((ref) async {
  final memoria = ref.watch(memoriaAprenderProvider);
  final notifier = ref.read(memoriaAprenderProvider.notifier);
  await notifier.listo;
  await ref.watch(movimientosListProvider.future).catchError((_) => <Never>[]);
  await ref.watch(tareasProvider.future).catchError((_) => <Never>[]);
  final ahora = DateTime.now();
  final s = fraseDeLaSemana(
    [...ref.watch(sabidoPlataProvider), ...ref.watch(sabidoTareasProvider)],
    memoria,
    ahora,
  );
  if (s == null) return const [];
  final f = memoria.frase;
  if (f?.clave != s.id) {
    await notifier.verFrase(s.id);
  } else if (!_mismoDia(f!, ahora)) {
    return const [];
  }
  return [
    AvisoHoy(
      id: 'aprender:${s.id}',
      area: s.area == AreaAprender.plata ? AreaAviso.plata : AreaAviso.tareas,
      prioridad: 20,
      // En Hoy cada línea se corta: va lo aprendido en corto, no la pregunta
      // entera (esa está en la pantalla que abre al tocar).
      titulo: s.texto,
      detalle: s.porque,
      accion: 'Déjalo así',
      ruta: 'aprender',
      soloHoy: true,
      alAccionar: () => aceptarFrase(notifier, s),
    ),
  ];
});

bool _mismoDia(FraseVista f, DateTime ahora) {
  final a = ahoraLima(f.vista), b = ahoraLima(ahora);
  return a.year == b.year && a.month == b.month && a.day == b.day;
}
