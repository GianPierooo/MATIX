/// Interfaz común de "Lo importante hoy" (docs/Revision_Apartados.md §1).
///
/// Cada área expone `avisosHoy<Area>Provider` (un `FutureProvider<List<
/// AvisoHoy>>` o uno que se traduzca a esto). Hoy los junta, quita los
/// descartados de hoy, los ordena por [AvisoHoy.prioridad] y muestra hasta 3.
/// NOTIFICACIONES reusa la misma lista para el resumen de la mañana y la
/// bandeja, así lo que dice el aviso y lo que muestra Hoy salen de una fuente.
///
/// Dart puro (sin Flutter) para poder probarlo y usarlo desde cualquier capa.
library;

import 'dart:async';

/// Área del aviso: define el color y el ícono con que lo pinta Hoy.
enum AreaAviso { tareas, agenda, plata, comida, entreno, sueno, metas }

/// Guía de prioridades (0-100, más alto = más arriba). Úsalas como base y
/// suma o resta unos puntos dentro de tu área si hace falta.
abstract final class PrioridadAviso {
  /// Pago que vence hoy; evento en menos de 2 horas; alarma sin confirmar.
  static const urgente = 90;

  /// Pago de mañana; tope de gasto al 100 %; atrasadas.
  static const alta = 75;

  /// Tope al 80 %; hoy toca entreno ya pasada su hora; hora de dormir.
  static const media = 60;

  /// Meta en riesgo; agua o proteína pendiente; entreno más tarde.
  static const baja = 40;
}

class AvisoHoy {
  const AvisoHoy({
    required this.id,
    required this.area,
    required this.prioridad,
    required this.titulo,
    this.detalle = '',
    this.accion,
    this.ruta,
    this.descartable = true,
    this.alAccionar,
    this.soloHoy = false,
  });

  /// Se ve en Hoy pero no va al resumen de la mañana ni a los widgets.
  final bool soloHoy;

  /// Único y ESTABLE durante el día (p. ej. 'pago:<uuid>', 'sueno:dormir'):
  /// con él se recuerda "descartado por hoy".
  final String id;
  final AreaAviso area;

  /// 0-100; ver [PrioridadAviso].
  final int prioridad;

  /// Corto, una línea: "Pagar luz vence hoy".
  final String titulo;

  /// Opcional, una línea: "S/ 89.90 · BCP".
  final String detalle;

  /// Texto del botón: "Ya pagué", "Mover a hoy", "Empezar". Null = sin botón
  /// (tocar el aviso abre [ruta]).
  final String? accion;

  /// Adónde lleva tocar el aviso (y el botón si no hay [alAccionar]). Es un
  /// payload de notificación de los que ya enruta `main.dart`:
  /// 'finanzas', 'pagos', 'nutricion', 'ejercicio', 'sueno', 'vencidas',
  /// 'metas', 'agenda', 'hoy'...
  final String? ruta;

  /// Si se puede descartar por hoy (vuelve mañana si sigue aplicando).
  final bool descartable;

  /// Lo que hace el botón en un toque, sin salir de Hoy (marcar pagado, mover
  /// a hoy, "Me voy a dormir"). Si es null, el botón abre [ruta]. Tras correr,
  /// Hoy refresca los avisos.
  final FutureOr<void> Function()? alAccionar;

  AvisoHoy copyWith({
    int? prioridad,
    String? titulo,
    String? detalle,
    FutureOr<void> Function()? alAccionar,
  }) => AvisoHoy(
    id: id,
    area: area,
    prioridad: prioridad ?? this.prioridad,
    titulo: titulo ?? this.titulo,
    detalle: detalle ?? this.detalle,
    accion: accion,
    ruta: ruta,
    soloHoy: soloHoy,
    descartable: descartable,
    alAccionar: alAccionar ?? this.alAccionar,
  );
}

/// Junta, quita los descartados y ordena: prioridad desc, luego título.
List<AvisoHoy> ordenarAvisos(
  Iterable<AvisoHoy> avisos, {
  Set<String> descartados = const {},
}) {
  final vistos = <String>{};
  final l = [
    for (final a in avisos)
      if (!(a.descartable && descartados.contains(a.id)) && vistos.add(a.id)) a,
  ];
  l.sort((a, b) {
    final p = b.prioridad.compareTo(a.prioridad);
    return p != 0 ? p : a.titulo.compareTo(b.titulo);
  });
  return l;
}

/// ¿[a] es el aviso de Agenda del evento [eventoId]? (Los de Agenda llevan
/// id `agenda:<eventoId>:<inicio>`.) Para no repetir en "Lo importante hoy"
/// el evento que ya está en la tarjeta AHORA.
bool esAvisoDelEvento(AvisoHoy a, String? eventoId) =>
    eventoId != null && a.id.startsWith('agenda:$eventoId:');
