import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config.dart';
import '../../../core/notificaciones_service.dart';
import '../../../core/providers.dart';
import '../../../core/supabase/supabase_base.dart';
import '../../google/application/empuje_google.dart';
import '../data/eventos_repository.dart';
import '../domain/evento.dart';
import '../domain/recurrencia.dart';

/// Eventos del calendario: Supabase directo (por defecto) o el cerebro si se
/// compila con `--dart-define MATIX_CEREBRO_SECCIONES=calendario`.
final eventosRepositoryProvider = Provider<EventosRepository>((ref) {
  final notif = ref.watch(notificacionesServiceProvider);
  if (MatixConfig.usaSupabase('calendario')) {
    return EventosRepositorySupabase(
      () => ref.read(supabaseClientProvider),
      notif,
    )..alCambiar = () => ref.read(empujeGoogleProvider.notifier).programar();
  }
  return EventosRepositoryCerebro(ref.watch(matixClientProvider), notif);
});

final eventosProvider = FutureProvider<List<Evento>>((ref) async {
  return ref.watch(eventosRepositoryProvider).listar();
});

/// Eventos que ocurren en `dia` (solo fecha, no hora). Para series recurrentes
/// devuelve una ocurrencia desplazada por cada vez que la regla cae ese día
/// (vía `copyConInicio`, que recuerda la serie de origen); para eventos
/// únicos, el evento tal cual.
final eventosDelDiaProvider =
    Provider.family<AsyncValue<List<Evento>>, DateTime>((ref, dia) {
  final base = ref.watch(eventosProvider);
  return base.whenData((todos) => eventosDelDia(todos, dia));
});

/// Eventos que ocurren en [dia] (solo fecha). PURO: lo usa el provider y el
/// refresco del widget en segundo plano (sin Riverpod).
List<Evento> eventosDelDia(List<Evento> todos, DateTime dia) {
  final lista = <Evento>[];
  for (final e in todos) {
    final regla = e.regla;
    if (regla == null) {
      if (e.ocurreEn(dia)) lista.add(e);
      continue;
    }
    final ocurrencias = ocurrenciasEnDia(
      regla: regla,
      inicioSerie: e.iniciaEn.toLocal(),
      dia: dia,
    );
    for (final occ in ocurrencias) {
      lista.add(e.copyConInicio(occ.toUtc()));
    }
  }
  lista.sort((a, b) => a.iniciaEn.compareTo(b.iniciaEn));
  return lista;
}
