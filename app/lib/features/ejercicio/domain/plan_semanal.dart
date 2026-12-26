/// Plan semanal de entreno: qué días, a qué hora y qué rutina (o box).
/// Todo en hora de pared de Lima (contenedores `DateTime.utc` sin zona, como
/// `core/comandos/fechas_es.dart`). Tabla `ejercicio_plan` (0100).
library;

enum TipoDia {
  rutina,
  box;

  static TipoDia deNombre(String? n) =>
      n == 'box' ? TipoDia.box : TipoDia.rutina;
}

class DiaPlan {
  const DiaPlan({
    required this.dia,
    this.tipo = TipoDia.rutina,
    this.rutinaId,
    this.hora,
    this.minuto = 0,
    this.activo = true,
  });

  /// 1 = lunes ... 7 = domingo.
  final int dia;
  final TipoDia tipo;
  final String? rutinaId;

  /// Hora de Lima (null: sin hora fija).
  final int? hora;
  final int minuto;
  final bool activo;

  String? get horaTexto => hora == null ? null : formatoHora(hora!, minuto);

  factory DiaPlan.fromJson(Map<String, dynamic> j) {
    final h = (j['hora'] as String?)?.split(':');
    return DiaPlan(
      dia: (j['dia'] as num).toInt(),
      tipo: TipoDia.deNombre(j['tipo'] as String?),
      rutinaId: j['rutina_id'] as String?,
      hora: h == null ? null : int.tryParse(h[0]),
      minuto: h == null || h.length < 2 ? 0 : int.tryParse(h[1]) ?? 0,
      activo: j['activo'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toFila() => {
    'dia': dia,
    'tipo': tipo.name,
    'rutina_id': tipo == TipoDia.box ? null : rutinaId,
    'hora': hora == null
        ? null
        : '${hora.toString().padLeft(2, '0')}:${minuto.toString().padLeft(2, '0')}:00',
    'activo': activo,
  };

  DiaPlan copyWith({
    TipoDia? tipo,
    String? rutinaId,
    int? hora,
    int? minuto,
    bool quitarHora = false,
    bool? activo,
  }) => DiaPlan(
    dia: dia,
    tipo: tipo ?? this.tipo,
    rutinaId: rutinaId ?? this.rutinaId,
    hora: quitarHora ? null : (hora ?? this.hora),
    minuto: quitarHora ? 0 : (minuto ?? this.minuto),
    activo: activo ?? this.activo,
  );
}

const nombresDias = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];
const inicialesDias = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

/// "7:00 am", "6:30 pm".
String formatoHora(int h, int m) {
  final am = h < 12;
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${m.toString().padLeft(2, '0')} ${am ? 'am' : 'pm'}';
}

/// El día (sin hora) de un contenedor de pared de Lima.
DateTime diaDe(DateTime paredLima) =>
    DateTime.utc(paredLima.year, paredLima.month, paredLima.day);

class PlanSemanal {
  const PlanSemanal(this.dias);
  final List<DiaPlan> dias;

  static const vacio = PlanSemanal([]);

  /// El plan tal como se ve con "Entreno box" apagado: los días de box
  /// quedan como descanso (en la base no cambia nada).
  PlanSemanal sinBox() => PlanSemanal([
    for (final d in dias)
      d.tipo == TipoDia.box && d.activo ? d.copyWith(activo: false) : d,
  ]);

  /// Solo los días activos, ordenados de lunes a domingo.
  List<DiaPlan> get activos =>
      dias.where((d) => d.activo).toList()..sort((a, b) => a.dia - b.dia);

  int get diasPorSemana => activos.length;

  bool get vacioDeEntrenos => activos.isEmpty;

  /// El plan de un día de la semana (1-7), si está activo.
  DiaPlan? delDia(int diaSemana) {
    for (final d in dias) {
      if (d.dia == diaSemana && d.activo) return d;
    }
    return null;
  }

  /// ¿Toca entrenar ese día (pared de Lima)?
  DiaPlan? queToca(DateTime paredLima) => delDia(paredLima.weekday);

  bool tocaEl(DateTime paredLima) => queToca(paredLima) != null;

  /// Los próximos [n] entrenos con hora (pared de Lima), desde [ahora]
  /// incluido si aún no pasó la hora. Para programar "hoy toca entreno" y
  /// para la Agenda.
  List<({DateTime cuando, DiaPlan dia})> proximos(DateTime ahora, {int n = 7}) {
    final res = <({DateTime cuando, DiaPlan dia})>[];
    if (activos.isEmpty) return res;
    final hoy = diaDe(ahora);
    for (var i = 0; i < 14 && res.length < n; i++) {
      final d = hoy.add(Duration(days: i));
      final p = queToca(d);
      if (p == null || p.hora == null) continue;
      final cuando = d.add(Duration(hours: p.hora!, minutes: p.minuto));
      if (cuando.isAfter(ahora)) res.add((cuando: cuando, dia: p));
    }
    return res;
  }

  /// Los días planificados entre [desde] y [hasta] (días de Lima, ambos
  /// incluidos).
  List<DateTime> diasPlanificados(DateTime desde, DateTime hasta) {
    final res = <DateTime>[];
    for (
      var d = diaDe(desde);
      !d.isAfter(diaDe(hasta));
      d = d.add(const Duration(days: 1))
    ) {
      if (tocaEl(d)) res.add(d);
    }
    return res;
  }
}

/// Lunes de la semana de [paredLima].
DateTime lunesDe(DateTime paredLima) {
  final d = diaDe(paredLima);
  return d.subtract(Duration(days: d.weekday - 1));
}
