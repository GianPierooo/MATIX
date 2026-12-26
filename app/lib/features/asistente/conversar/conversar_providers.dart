import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/supabase/supabase_base.dart';
import '../../../core/universidad_activa.dart';
import '../../cursos/domain/sesion_clase.dart';
import '../../eventos/providers/eventos_providers.dart';
import '../../hoy/domain/aviso_hoy.dart';
import '../../planificador/application/plan_dia_controller.dart';
import '../../tareas/providers/tareas_providers.dart';
import '../../universidad/providers/universidad_providers.dart';
import '../aprendizaje/aprendizaje_providers.dart';
import 'conversador.dart';
import 'habitos.dart';
import 'habitos_repository.dart';
import 'seguimiento.dart';

final habitosRepoProvider = Provider<HabitosRepository>(
  (ref) => HabitosRepository(
    remoto: HabitosRemotoSupabase(() => ref.read(supabaseClientProvider)),
  ),
);

/// La agenda real, para ofrecer ratos que de verdad están libres.
final agendaLibreProvider = Provider<Future<AgendaLibre> Function()>(
  (ref) => () async {
    await ref.read(disponibilidadProvider.notifier).ready;
    return AgendaLibre(
      disponibilidad: ref.read(disponibilidadProvider),
      eventos: await ref.read(eventosProvider.future),
      sesiones: ref.read(universidadActivaProvider)
          ? await ref.read(sesionesClaseProvider.future)
          : const <SesionClase>[],
      tareas: await ref.read(tareasProvider.future),
    );
  },
);

/// "Matix me pregunta lo que falta": encendido de fábrica, se recuerda en el
/// teléfono.
class MePregunta extends AsyncNotifier<bool> {
  static const _clave = 'matix_me_pregunta';

  @override
  Future<bool> build() async {
    try {
      return (await SharedPreferences.getInstance()).getBool(_clave) ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> poner(bool v) async {
    state = AsyncData(v);
    if (!v) await ref.read(conversadorProvider).cerrar();
    try {
      await (await SharedPreferences.getInstance()).setBool(_clave, v);
    } catch (_) {}
  }
}

final mePreguntaProvider = AsyncNotifierProvider<MePregunta, bool>(
  MePregunta.new,
);

final conversadorProvider = Provider<Conversador>(
  (ref) => Conversador(
    tareas: ref.watch(tareasRepositoryProvider),
    eventos: ref.watch(eventosRepositoryProvider),
    habitos: ref.watch(habitosRepoProvider),
    agenda: ref.watch(agendaLibreProvider),
    aprendizaje: ref.watch(aprendizajeRepoProvider),
    encendida: () => ref.read(mePreguntaProvider.future),
    categorias: () async => {
      for (final c in await ref.read(categoriasProvider.future)) c.id: c.nombre,
    },
  ),
);

/// Lo aprendido, para verlo y olvidarlo.
final loAprendidoProvider = FutureProvider.autoDispose<List<Aprendido>>((
  ref,
) async {
  final filas = await ref.watch(habitosRepoProvider).listar();
  final tareas = await ref
      .watch(tareasProvider.future)
      .catchError((Object _) => <Never>[]);
  final cats = await ref
      .watch(categoriasProvider.future)
      .catchError((Object _) => <Never>[]);
  return Habitos(
    filas,
    DateTime.now(),
    tareas: tareas,
  ).lista(categorias: {for (final c in cats) c.id: c.nombre});
});

/// "¿Cómo te fue?" en Hoy: una sola tarjeta y nunca una notificación.
final avisosSeguimientoProvider = FutureProvider<List<AvisoHoy>>((ref) async {
  final s = paraPreguntar(
    await ref.watch(tareasProvider.future),
    await ref.watch(habitosRepoProvider).listar(),
    DateTime.now(),
  );
  if (s == null) return const [];
  return [
    AvisoHoy(
      // Fijo: "ahora no" vale para todo el día.
      id: 'seguimiento',
      area: AreaAviso.tareas,
      prioridad: 30,
      titulo: s.hecha
          ? '¿Cuánto te tomó «${s.tarea.titulo}»?'
          : '¿Cómo te fue con «${s.tarea.titulo}»?',
      detalle: s.hecha
          ? 'Así calculo mejor la próxima'
          : 'Me dices y lo acomodamos',
      accion: 'Contar',
      ruta: 'como_te_fue:${s.tarea.id}',
      soloHoy: true,
    ),
  ];
});
