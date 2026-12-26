/// La conversación abierta sobre una cosa: qué falta preguntar y qué se sabe.
/// La cosa ya está guardada antes de la primera pregunta; esto solo la
/// completa. Se guarda en el teléfono para seguir si cierra a mitad. Puro.
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;
import 'asunto.dart';
import 'habitos.dart';
import 'respuestas.dart';

/// Un botón. Si trae [inicio], tocarlo elige ese momento exacto.
class Opcion {
  const Opcion(this.texto, {this.inicio, this.conHora = false, this.minutos});
  final String texto;
  final DateTime? inicio;
  final bool conHora;

  /// Es un rato libre de la agenda: se separa ese tiempo.
  final int? minutos;

  Map<String, dynamic> toJson() => {
    't': texto,
    'i': inicio?.toIso8601String(),
    'h': conHora,
    'm': minutos,
  };
  factory Opcion.fromJson(Map<String, dynamic> j) => Opcion(
    j['t'] as String,
    inicio: _f(j['i']),
    conHora: j['h'] == true,
    minutos: j['m'] as int?,
  );
}

DateTime? _f(Object? s) => s == null ? null : DateTime.parse(s as String);

class Charla {
  Charla({
    required this.esEvento,
    required this.id,
    required this.titulo,
    required this.asunto,
    required this.tocada,
    this.inicio,
    this.conHora = false,
    this.franja,
    this.noAntes,
    this.minutos,
    this.lugar,
    this.tope,
    this.nota,
    this.mensual = false,
    this.separado,
    this.temprano = false,
    this.propuesta,
    this.aviso = true,
    List<String>? pasos,
    List<Pregunta>? cola,
    this.actual,
    this.hechas = 0,
    this.raras = 0,
    this.nPasos = 0,
    this.borrando = false,
    List<Opcion>? opciones,
  }) : pasos = pasos ?? [],
       cola = cola ?? [],
       opciones = opciones ?? [];

  static const maxPreguntas = 3;

  bool esEvento;
  String id;
  final String titulo;
  final Asunto asunto;
  DateTime tocada;

  /// Hora de pared de Lima.
  DateTime? inicio;
  bool conHora;
  String? franja;
  DateTime? noAntes;
  int? minutos;
  String? lugar;
  double? tope;

  /// Lo que la nota ya decía antes de preguntar.
  String? nota;
  bool mensual;

  /// Dijo "temprano" sin hora.
  bool temprano;

  /// Dijo "en la tarde" y la hora la puse yo: se pregunta y se puede cambiar.
  String? propuesta;

  /// La hora salió de "saliendo del trabajo": no dice nada de su costumbre.
  bool deMomento = false;

  /// Si lo que tenga hora lleva su aviso previo (lo apagó en la hoja).
  bool aviso;

  /// El rato separado en la agenda.
  DateTime? separado;

  /// Pasos propuestos que todavía no se guardan.
  List<String> pasos;
  int nPasos;
  List<Pregunta> cola;
  Pregunta? actual;
  int hechas;
  int raras;
  bool borrando;
  List<Opcion> opciones;

  bool get abierta => actual != null || borrando;

  Map<String, dynamic> toJson() => {
    'evento': esEvento,
    'id': id,
    'titulo': titulo,
    'asunto': asunto.name,
    'tocada': tocada.toIso8601String(),
    'inicio': inicio?.toIso8601String(),
    'conHora': conHora,
    'franja': franja,
    'noAntes': noAntes?.toIso8601String(),
    'minutos': minutos,
    'lugar': lugar,
    'tope': tope,
    'nota': nota,
    'mensual': mensual,
    'separado': separado?.toIso8601String(),
    'temprano': temprano,
    'propuesta': propuesta,
    'aviso': aviso,
    'pasos': pasos,
    'nPasos': nPasos,
    'cola': [for (final p in cola) p.name],
    'actual': actual?.name,
    'hechas': hechas,
    'opciones': [for (final o in opciones) o.toJson()],
  };

  factory Charla.fromJson(Map<String, dynamic> j) => Charla(
    esEvento: j['evento'] == true,
    id: j['id'] as String,
    titulo: j['titulo'] as String,
    asunto: Asunto.de(j['asunto'] as String?),
    tocada: DateTime.parse(j['tocada'] as String),
    inicio: _f(j['inicio']),
    conHora: j['conHora'] == true,
    franja: j['franja'] as String?,
    noAntes: _f(j['noAntes']),
    minutos: j['minutos'] as int?,
    lugar: j['lugar'] as String?,
    tope: (j['tope'] as num?)?.toDouble(),
    nota: j['nota'] as String?,
    mensual: j['mensual'] == true,
    separado: _f(j['separado']),
    temprano: j['temprano'] == true,
    propuesta: j['propuesta'] as String?,
    aviso: j['aviso'] != false,
    pasos: (j['pasos'] as List? ?? const []).cast<String>().toList(),
    nPasos: j['nPasos'] as int? ?? 0,
    cola: [
      for (final p in j['cola'] as List? ?? const []) ?Pregunta.de(p as String),
    ],
    actual: Pregunta.de(j['actual'] as String?),
    hechas: j['hechas'] as int? ?? 0,
    opciones: [
      for (final o in j['opciones'] as List? ?? const [])
        Opcion.fromJson(Map<String, dynamic>.from(o as Map)),
    ],
  );
}

const _plan = <Asunto, List<Pregunta>>{
  Asunto.tramite: [Pregunta.cuando, Pregunta.papeles],
  Asunto.entrega: [Pregunta.limite, Pregunta.duracion, Pregunta.hueco],
  Asunto.reunion: [Pregunta.cita, Pregunta.lugar],
  Asunto.compra: [Pregunta.cuando, Pregunta.tope],
  Asunto.pago: [Pregunta.limite, Pregunta.repite],
  Asunto.llamada: [Pregunta.cuando],
  Asunto.viaje: [Pregunta.cuando, Pregunta.lista],
  Asunto.grande: [Pregunta.limite, Pregunta.pasos, Pregunta.hueco],
  Asunto.general: [Pregunta.cuando],
};

final _mensuales = RegExp(
  r'\b(?:luz|agua|gas|internet|cable|telefono|celular|plan|alquiler|renta|cuota|tarjeta|mensualidad|pension|netflix|spotify|suscripcion|gym|gimnasio|seguro|recibo|recibos|mantenimiento|arbitrios|prestamo|colegio|universidad)\b',
);
final _yaDiceLugar = RegExp(
  r'\sen\s+(?:el|la|los|las|mi|su|casa|un|una)?\s*[a-z]{3,}|\b(?:zoom|meet|teams|videollamada|virtual|llamada|online)\b',
);
final _sinLugar = RegExp(r'\b(?:cumple(?:anos)?|aniversario|feriado)\b');

/// Qué preguntar, en orden y sin lo que ya dijo ni lo que suele saltar.
List<Pregunta> planPreguntas(Charla c, Habitos h, {bool recurrente = false}) {
  if (recurrente) return [];
  final n = normFecha(c.titulo);
  final base =
      c.esEvento && c.asunto != Asunto.entrega && c.asunto != Asunto.viaje
      ? _plan[Asunto.reunion]!
      : _plan[c.asunto]!;
  final out = <Pregunta>[];
  for (final p in base) {
    switch (p) {
      case Pregunta.cuando || Pregunta.limite:
        if (c.inicio != null) continue;
      case Pregunta.cita:
        if (c.inicio != null) {
          if (!c.conHora && !_sinLugar.hasMatch(n)) out.add(Pregunta.hora);
          continue;
        }
      case Pregunta.lugar:
        if (c.lugar != null ||
            _yaDiceLugar.hasMatch(' $n') ||
            _sinLugar.hasMatch(n))
          continue;
      case Pregunta.repite:
        if (!_mensuales.hasMatch(n)) continue;
      case Pregunta.tope:
        if (!conPrecio.hasMatch(n)) continue;
      case Pregunta.duracion:
        // Ya sabe cuánto suele tomarte: no pregunta.
        final d = h.duracion(c.asunto);
        if (d != null) {
          c.minutos = d;
          continue;
        }
      case Pregunta.lista:
        if (RegExp(r'\b(?:maleta|mochila)\b').hasMatch(n)) break;
      default:
        break;
    }
    out.add(p);
  }
  return out
      .where((p) => !h.seSalta(c.asunto, p))
      .take(Charla.maxPreguntas)
      .toList();
}
