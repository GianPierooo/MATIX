import '../../../core/comandos/fechas_es.dart';
import '../../finanzas/domain/movimiento.dart';
import '../../proyectos/domain/proyecto.dart';
import '../../sueno/domain/registro_sueno.dart';
import '../../tareas/domain/tarea.dart';

const _dias = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];

/// Los números de "Tu semana" (de lunes a domingo, en días de Lima). Lógica
/// pura: la pantalla solo la pinta.
class ResumenSemana {
  const ResumenSemana({
    required this.lunes,
    required this.hechasPorDia,
    required this.hechasAnterior,
    required this.gastado,
    required this.categoriaTop,
    required this.montoTop,
    required this.activos,
    required this.avanzaron,
    required this.atrasado,
  });

  /// Lunes de la semana (fecha de pared, UTC a medianoche).
  final DateTime lunes;

  /// Tareas hechas de lunes [0] a domingo [6].
  final List<int> hechasPorDia;
  final int hechasAnterior;
  final double gastado;
  final String? categoriaTop;
  final double montoTop;
  final int activos;
  final int avanzaron;

  /// El proyecto activo más quieto (el que más se atrasó), o null.
  final Proyecto? atrasado;

  int get hechas => hechasPorDia.fold(0, (a, b) => a + b);

  /// Índice (0 = lunes) del día con más tareas hechas; null si no hubo.
  int? get mejorDia {
    if (hechas == 0) return null;
    var m = 0;
    for (var i = 1; i < 7; i++) {
      if (hechasPorDia[i] > hechasPorDia[m]) m = i;
    }
    return m;
  }

  String get comparacion {
    final d = hechas - hechasAnterior;
    if (d > 0) return '$d más que la anterior';
    if (d < 0) return '${-d} menos que la anterior';
    return 'Igual que la anterior';
  }

  /// "Tu mejor día fue el miércoles. Lo que más se atrasó: X. ¿Lo dejamos
  /// como foco de la próxima semana?"
  String get sugerencia {
    final partes = <String>[];
    final m = mejorDia;
    partes.add(
      m == null
          ? 'Esta semana no cerraste tareas. La próxima arrancamos suave.'
          : 'Tu mejor día fue el ${_dias[m]}.',
    );
    final a = atrasado;
    if (a != null) {
      partes.add(
        'Lo que más se atrasó: ${a.nombre}. '
        '¿Lo dejamos como foco de la próxima semana?',
      );
    }
    return partes.join(' ');
  }
}

DateTime _diaLima(DateTime instante) {
  final l = ahoraLima(instante);
  return DateTime.utc(l.year, l.month, l.day);
}

/// Arma el resumen de la semana que contiene [ahora] (lunes a domingo).
ResumenSemana armarSemana({
  required List<Tarea> tareas,
  required List<Movimiento> movimientos,
  required List<Proyecto> proyectos,
  required DateTime ahora,
}) {
  final hoy = _diaLima(ahora);
  final lunes = hoy.subtract(Duration(days: hoy.weekday - 1));
  final porDia = List<int>.filled(7, 0);
  var anterior = 0;
  for (final t in tareas) {
    final c = t.completadaEn;
    if (!t.completada || c == null) continue;
    final d = _diaLima(c).difference(lunes).inDays;
    if (d >= 0 && d < 7) {
      porDia[d]++;
    } else if (d >= -7 && d < 0) {
      anterior++;
    }
  }

  var gastado = 0.0;
  final porCat = <String, double>{};
  for (final m in movimientos) {
    if (!m.tipo.esGasto) continue;
    final f = DateTime.utc(m.fecha.year, m.fecha.month, m.fecha.day);
    final d = f.difference(lunes).inDays;
    if (d < 0 || d >= 7) continue;
    gastado += m.monto.abs();
    porCat[m.categoria] = (porCat[m.categoria] ?? 0) + m.monto.abs();
  }
  String? top;
  var montoTop = 0.0;
  porCat.forEach((k, v) {
    if (v > montoTop) {
      top = k;
      montoTop = v;
    }
  });

  final activos = proyectos
      .where((p) => p.estado == EstadoProyecto.activo)
      .toList();
  final avanzaron = activos
      .where((p) => !_diaLima(p.ultimaActividadEn).isBefore(lunes))
      .length;
  Proyecto? atrasado;
  for (final p in activos) {
    if (!_diaLima(p.ultimaActividadEn).isBefore(lunes)) continue;
    if (atrasado == null ||
        p.ultimaActividadEn.isBefore(atrasado.ultimaActividadEn)) {
      atrasado = p;
    }
  }

  return ResumenSemana(
    lunes: lunes,
    hechasPorDia: porDia,
    hechasAnterior: anterior,
    gastado: gastado,
    categoriaTop: top,
    montoTop: montoTop,
    activos: activos.length,
    avanzaron: avanzaron,
    atrasado: atrasado,
  );
}

/// El sueño de la semana: promedio dormido de las noches que despiertan de
/// lunes a domingo (la del domingo al lunes cuenta para el lunes). Solo las
/// noches completas (con "Me voy a dormir" y "Ya estoy despierto").
({Duration? promedio, int noches}) suenoDeLaSemana(
  List<NocheSueno> noches,
  DateTime lunes,
) {
  final desde = lunes.subtract(const Duration(days: 1));
  final hasta = lunes.add(const Duration(days: 5));
  var total = Duration.zero;
  var n = 0;
  for (final x in noches) {
    final d = DateTime.utc(x.noche.year, x.noche.month, x.noche.day);
    if (d.isBefore(desde) || d.isAfter(hasta)) continue;
    final dormido = x.dormido;
    if (dormido == null) continue;
    total += dormido;
    n++;
  }
  return (
    promedio: n == 0 ? null : Duration(minutes: total.inMinutes ~/ n),
    noches: n,
  );
}
