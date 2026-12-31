/// Una sesión de entreno registrada (calistenia o box) y sus series.
/// Tablas `ejercicio_sesiones` y `ejercicio_series` (0100).
library;

import 'carrera.dart';
import 'plan_semanal.dart' show diaDe;

enum TipoSesion {
  calistenia,
  box,
  otro;

  static TipoSesion deNombre(String? n) => TipoSesion.values.firstWhere(
    (t) => t.name == n,
    orElse: () => TipoSesion.calistenia,
  );
}

enum ModalidadBox {
  saco,
  sombra,
  cuerda,
  sparring;

  static ModalidadBox deNombre(String? n) => ModalidadBox.values.firstWhere(
    (m) => m.name == n,
    orElse: () => ModalidadBox.saco,
  );

  String get etiqueta => switch (this) {
    ModalidadBox.saco => 'Saco',
    ModalidadBox.sombra => 'Sombra',
    ModalidadBox.cuerda => 'Cuerda',
    ModalidadBox.sparring => 'Sparring',
  };
}

class InfoBox {
  const InfoBox({
    this.modalidad = ModalidadBox.saco,
    required this.rounds,
    this.roundSeg = 180,
    this.descansoSeg = 60,
  });

  final ModalidadBox modalidad;
  final int rounds;
  final int roundSeg;
  final int descansoSeg;

  int get minutos =>
      ((rounds * roundSeg + (rounds - 1).clamp(0, 99) * descansoSeg) / 60)
          .round();

  factory InfoBox.fromJson(Map<String, dynamic> j) => InfoBox(
    modalidad: ModalidadBox.deNombre(j['modalidad'] as String?),
    rounds: (j['rounds'] as num?)?.toInt() ?? 0,
    roundSeg: (j['round_seg'] as num?)?.toInt() ?? 180,
    descansoSeg: (j['descanso_seg'] as num?)?.toInt() ?? 60,
  );

  Map<String, dynamic> toJson() => {
    'modalidad': modalidad.name,
    'rounds': rounds,
    'round_seg': roundSeg,
    'descanso_seg': descansoSeg,
  };
}

class SerieRegistrada {
  const SerieRegistrada({
    this.id,
    this.sesionId,
    required this.ejercicio,
    this.progresion,
    this.nivel,
    this.orden = 0,
    this.serie = 1,
    this.reps,
    this.segundos,
    this.lastreKg,
    this.rir,
  });

  final String? id;
  final String? sesionId;
  final String ejercicio;
  final String? progresion;
  final int? nivel;
  final int orden;
  final int serie;
  final int? reps;
  final int? segundos;
  final double? lastreKg;

  /// Esfuerzo: repeticiones que te sobraban (0 = al fallo). Opcional (0101).
  final int? rir;

  /// Se sabe cuánto hizo. Una serie marcada con "Ya lo hice" cuenta como
  /// serie, pero sin repeticiones inventadas.
  bool get conValor => (reps ?? 0) > 0 || (segundos ?? 0) > 0;

  factory SerieRegistrada.fromJson(Map<String, dynamic> j) => SerieRegistrada(
    id: j['id'] as String?,
    sesionId: j['sesion_id'] as String?,
    ejercicio: j['ejercicio'] as String? ?? '',
    progresion: j['progresion'] as String?,
    nivel: (j['nivel'] as num?)?.toInt(),
    orden: (j['orden'] as num?)?.toInt() ?? 0,
    serie: (j['serie'] as num?)?.toInt() ?? 1,
    reps: (j['reps'] as num?)?.toInt(),
    segundos: (j['segundos'] as num?)?.toInt(),
    lastreKg: (j['lastre_kg'] as num?)?.toDouble(),
    rir: (j['rir'] as num?)?.toInt(),
  );

  Map<String, dynamic> toFila(String sesionId) => {
    'sesion_id': sesionId,
    'ejercicio': ejercicio,
    'progresion': progresion,
    'nivel': nivel,
    'orden': orden,
    'serie': serie,
    'reps': reps,
    'segundos': segundos,
    'lastre_kg': lastreKg,
    if (rir != null) 'rir': rir,
  };

  SerieRegistrada conRir(int? rir) => SerieRegistrada(
    id: id,
    sesionId: sesionId,
    ejercicio: ejercicio,
    progresion: progresion,
    nivel: nivel,
    orden: orden,
    serie: serie,
    reps: reps,
    segundos: segundos,
    lastreKg: lastreKg,
    rir: rir,
  );
}

class Sesion {
  const Sesion({
    this.id,
    this.tipo = TipoSesion.calistenia,
    this.titulo = 'Entreno',
    this.rutinaId,
    required this.dia,
    this.inicio,
    this.fin,
    this.minutos,
    this.box,
    this.notas,
    this.series = const [],
    this.carrera,
    this.sensacion,
  });

  final String? id;
  final TipoSesion tipo;
  final String titulo;
  final String? rutinaId;

  /// Día de Lima (contenedor UTC sin hora).
  final DateTime dia;
  final DateTime? inicio;
  final DateTime? fin;
  final int? minutos;
  final InfoBox? box;
  final String? notas;
  final List<SerieRegistrada> series;

  /// El trote de la salida, si hubo (0126).
  final Carrera? carrera;

  /// Cómo se sintió, si lo dijo (0126).
  final Sensacion? sensacion;

  int get totalReps => series.fold(0, (s, x) => s + (x.reps ?? 0));

  int? get duracionMin {
    if (minutos != null) return minutos;
    if (inicio != null && fin != null)
      return fin!.difference(inicio!).inMinutes;
    return box?.minutos;
  }

  factory Sesion.fromJson(Map<String, dynamic> j) {
    final d = DateTime.parse(j['dia'] as String);
    return Sesion(
      id: j['id'] as String?,
      tipo: TipoSesion.deNombre(j['tipo'] as String?),
      titulo: j['titulo'] as String? ?? 'Entreno',
      rutinaId: j['rutina_id'] as String?,
      dia: DateTime.utc(d.year, d.month, d.day),
      inicio: _fecha(j['inicio']),
      fin: _fecha(j['fin']),
      minutos: (j['minutos'] as num?)?.toInt(),
      box: j['box'] is Map
          ? InfoBox.fromJson(Map<String, dynamic>.from(j['box'] as Map))
          : null,
      notas: j['notas'] as String?,
      series:
          [
            for (final s in (j['ejercicio_series'] as List? ?? const []))
              SerieRegistrada.fromJson(Map<String, dynamic>.from(s as Map)),
          ]..sort(
            (a, b) =>
                a.orden != b.orden ? a.orden - b.orden : a.serie - b.serie,
          ),
      carrera: Carrera.fromJson(j['carrera']),
      sensacion: Sensacion.deNombre(j['sensacion'] as String?),
    );
  }

  Map<String, dynamic> toFila() => {
    'tipo': tipo.name,
    'titulo': titulo,
    'rutina_id': rutinaId,
    'dia': _isoDia(dia),
    'inicio': inicio?.toUtc().toIso8601String(),
    'fin': fin?.toUtc().toIso8601String(),
    'minutos': minutos,
    'box': box?.toJson(),
    'notas': notas,
    if (carrera != null) 'carrera': carrera!.toJson(),
    if (sensacion != null) 'sensacion': sensacion!.name,
  };
}

DateTime? _fecha(Object? v) => v is String ? DateTime.tryParse(v) : null;

String _isoDia(DateTime d) {
  final x = diaDe(d);
  return '${x.year.toString().padLeft(4, '0')}-'
      '${x.month.toString().padLeft(2, '0')}-'
      '${x.day.toString().padLeft(2, '0')}';
}
