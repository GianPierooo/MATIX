import '../../../core/comandos/fechas_es.dart';
import 'tarea.dart';
import 'vencidas_viejas.dart';

/// Mover tareas de día con un gesto y el rollover local (sin cerebro ni IA).
///
/// El rollover del cerebro buscaba el siguiente hueco libre del horario; eso
/// vuelve con el planificador (Fase 5). Mientras tanto, lo que quedó sin hacer
/// se pasa a hoy o a mañana conservando su hora, y se avisa con honestidad si
/// se está arrastrando demasiado. Lógica pura, testeable sin red.

enum DestinoRapido { hoy, manana }

extension DestinoRapidoX on DestinoRapido {
  String get etiqueta => switch (this) {
    DestinoRapido.hoy => 'Hoy',
    DestinoRapido.manana => 'Mañana',
  };
}

/// Umbrales del aviso honesto (los mismos que usaba el cerebro).
const kUmbralArrastradas = 5;
const kUmbralRepeticiones = 3;

/// El día (fecha de pared de Lima) del destino.
DateTime diaDestino(DestinoRapido d, DateTime ahora) {
  final h = ahoraLima(ahora);
  return DateTime.utc(
    h.year,
    h.month,
    h.day + (d == DestinoRapido.manana ? 1 : 0),
  );
}

/// `true` si la tarea ya está para ese día y no venció (moverla no cambia nada).
bool yaEstaPara(Tarea t, DestinoRapido d, DateTime ahora) {
  final p = t.plazoEfectivo;
  if (p == null || !p.isAfter(ahora)) return false;
  final l = ahoraLima(p);
  final dia = diaDestino(d, ahora);
  return l.year == dia.year && l.month == dia.month && l.day == dia.day;
}

/// Cambios para mover la tarea a hoy o mañana (conserva la hora de Lima,
/// mueve el recordatorio, quita el bloque viejo y suma una reprogramación).
Map<String, dynamic> cambiosMover(Tarea t, DestinoRapido d, DateTime ahora) => {
  ...cambiosReprogramar(t, diaDestino(d, ahora), ahora),
  'veces_reprogramada': t.vecesReprogramada + 1,
};

/// Los valores de antes, para el deshacer.
Map<String, dynamic> cambiosDeshacerMover(Tarea t) => {
  'vence_en': t.venceEn?.toUtc().toIso8601String(),
  'recordar_en': t.recordarEn?.toUtc().toIso8601String(),
  'bloque_inicio': t.bloqueInicio?.toUtc().toIso8601String(),
  'bloque_fin': t.bloqueFin?.toUtc().toIso8601String(),
  'veces_reprogramada': t.vecesReprogramada,
};

/// Lo que quedó sin hacer y todavía no es "viejo": pendientes cuyo plazo
/// ya pasó, pero hace [kDiasVieja] días o menos. La más vieja primero.
List<Tarea> vencidasRecientes(List<Tarea> todas, DateTime ahora) {
  return todas.where((t) {
    final p = t.plazoEfectivo;
    return !t.completada &&
        p != null &&
        p.isBefore(ahora) &&
        !esVencidaVieja(t, ahora);
  }).toList()..sort((a, b) => a.plazoEfectivo!.compareTo(b.plazoEfectivo!));
}

/// Aviso honesto si se arrastra demasiado: una tarea movida muchas veces, o
/// muchas cosas pendientes a la vez. `null` si todo está en orden.
String? avisoArrastre(List<Tarea> arrastradas) {
  Tarea? peor;
  for (final t in arrastradas) {
    if (peor == null || t.vecesReprogramada > peor.vecesReprogramada) peor = t;
  }
  if (peor != null && peor.vecesReprogramada >= kUmbralRepeticiones) {
    return '«${peor.titulo}» ya la moviste ${peor.vecesReprogramada} veces. '
        'Ya no es de cambiarla de día: achícala, divídela o suéltala.';
  }
  if (arrastradas.length >= kUmbralArrastradas) {
    return 'Estás arrastrando ${arrastradas.length} cosas. Más que moverlas, '
        'conviene bajar la carga: suelta o archiva lo que ya no va.';
  }
  return null;
}

/// El día al que se pospone con el gesto (fecha de pared de Lima): lo que
/// venció en días anteriores pasa a HOY; lo de hoy (vencido o no) y lo que
/// no tiene fecha, a mañana; lo que ya tenía un día futuro, un día después.
DateTime diaPosponer(Tarea t, DateTime ahora) {
  final h = ahoraLima(ahora);
  final hoy = DateTime.utc(h.year, h.month, h.day);
  final p = t.plazoEfectivo;
  if (p == null) return hoy.add(const Duration(days: 1));
  final l = ahoraLima(p);
  final dia = DateTime.utc(l.year, l.month, l.day);
  if (dia.isBefore(hoy)) return hoy;
  return dia.add(const Duration(days: 1));
}

/// `true` si posponer la manda a hoy (estaba atrasada de días anteriores).
bool posponeAHoy(Tarea t, DateTime ahora) {
  final h = ahoraLima(ahora);
  final d = diaPosponer(t, ahora);
  return d.year == h.year && d.month == h.month && d.day == h.day;
}

/// Cambios para posponer con el gesto: conserva la hora, mueve el
/// recordatorio y suma una reprogramación (alimenta el aviso honesto).
///
/// Si la tarea tenía un bloque (del plan del día) y su entrega real
/// (`vence_en`) cae el día nuevo o después, solo suelta el bloque: posponer
/// el rato de trabajo no puede adelantar la fecha de entrega.
Map<String, dynamic> cambiosPosponer(Tarea t, DateTime ahora) {
  final dia = diaPosponer(t, ahora);
  final v = t.venceEn;
  if (t.bloqueFin != null && v != null) {
    final l = ahoraLima(v);
    if (!DateTime.utc(l.year, l.month, l.day).isBefore(dia)) {
      return {
        'bloque_inicio': null,
        'bloque_fin': null,
        'veces_reprogramada': t.vecesReprogramada + 1,
      };
    }
  }
  return {
    ...cambiosReprogramar(t, dia, ahora),
    'veces_reprogramada': t.vecesReprogramada + 1,
  };
}
