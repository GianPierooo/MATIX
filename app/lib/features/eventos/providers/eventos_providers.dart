import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima, limaAInstante;
import '../../../core/notificaciones_service.dart';
import '../../../core/supabase/supabase_base.dart';
import '../../google/application/empuje_google.dart';
import '../data/eventos_repository.dart';
import '../domain/evento.dart';
import '../domain/recurrencia.dart';

/// Eventos del calendario: Supabase directo.
final eventosRepositoryProvider = Provider<EventosRepository>((ref) {
  final notif = ref.watch(notificacionesServiceProvider);
  return EventosRepositorySupabase(
    () => ref.read(supabaseClientProvider),
    notif,
  )..alCambiar = () => ref.read(empujeGoogleProvider.notifier).programar();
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
    // En hora de Lima, aunque el teléfono esté en otra zona.
    final ocurrencias = ocurrenciasEnDia(
      regla: regla,
      inicioSerie: ahoraLima(e.iniciaEn),
      dia: dia,
    );
    for (final occ in ocurrencias) {
      lista.add(e.copyConInicio(limaAInstante(occ)));
    }
  }
  lista.sort((a, b) => a.iniciaEn.compareTo(b.iniciaEn));
  return lista;
}
