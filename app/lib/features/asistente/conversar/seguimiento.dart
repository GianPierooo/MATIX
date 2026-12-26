/// "¿Cómo te fue?": de qué tarea preguntar en Hoy. Una a la vez, solo de lo
/// que tuvo un rato separado, y nunca como notificación. Puro.
library;

import '../../tareas/domain/tarea.dart';
import 'habitos.dart';

class Seguimiento {
  const Seguimiento(this.tarea, {required this.hecha});
  final Tarea tarea;

  /// Ya la completó: solo falta saber cuánto le tomó.
  final bool hecha;
}

/// Hasta cuántas veces al día se pregunta.
const maxSeguimientosPorDia = 2;

/// Cuánto se espera cuando depende de otra persona.
const esperaDeOtro = Duration(days: 3);

Seguimiento? paraPreguntar(
  List<Tarea> tareas,
  List<Habito> habitos,
  DateTime ahora,
) {
  final u = ahora.toUtc();
  // Medianoche de Lima, en instante.
  final l = u.subtract(const Duration(hours: 5));
  final hoy = DateTime.utc(l.year, l.month, l.day, 5);
  final ayer = hoy.subtract(const Duration(days: 1));
  final previos = [
    for (final h in habitos)
      if (h.que == 'seguimiento') h,
  ];
  if (previos.where((h) => !h.creado.isBefore(hoy)).length >=
      maxSeguimientosPorDia) {
    return null;
  }
  final out = <(DateTime, Seguimiento)>[];
  for (final t in tareas) {
    final fin = t.bloqueFin?.toUtc();
    if (t.repeticion != null || t.eliminadoEn != null) continue;
    final suyos = previos.where((h) => h.tareaId == t.id).toList()
      ..sort((a, b) => b.creado.compareTo(a.creado));
    final ultimo = suyos.firstOrNull;
    if (!t.completada && ultimo?.como == 'espera') {
      if (u.difference(ultimo!.creado) >= esperaDeOtro) {
        out.add((ultimo.creado, Seguimiento(t, hecha: false)));
      }
      continue;
    }
    if (fin == null || fin.isAfter(u) || fin.isBefore(ayer)) continue;
    if (ultimo != null && !ultimo.creado.isBefore(fin)) continue;
    if (t.completada && ultimo != null) continue;
    out.add((fin, Seguimiento(t, hecha: t.completada)));
  }
  if (out.isEmpty) return null;
  // Lo que falta va antes que lo que solo es para contar.
  out.sort((a, b) {
    final x = (a.$2.hecha ? 1 : 0) - (b.$2.hecha ? 1 : 0);
    return x != 0 ? x : b.$1.compareTo(a.$1);
  });
  return out.first.$2;
}
