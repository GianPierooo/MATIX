import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../eventos/providers/eventos_providers.dart';
import '../../hoy/domain/aviso_hoy.dart';
import '../../hoy/domain/hoy.dart' show pared;
import '../domain/avisos_agenda.dart';

/// "Lo importante hoy" de la Agenda: eventos que empiezan en menos de 2 horas
/// (hoy o pasada la medianoche). Hoy y NOTIFICACIONES lo juntan con el resto.
final avisosHoyAgendaProvider = FutureProvider<List<AvisoHoy>>((ref) async {
  final todos = await ref.watch(eventosProvider.future);
  final ahora = DateTime.now();
  final p = pared(ahora);
  final hoy = DateTime(p.year, p.month, p.day);
  return avisosAgenda([
    ...eventosDelDia(todos, hoy),
    ...eventosDelDia(todos, hoy.add(const Duration(days: 1))),
  ], ahora);
});
