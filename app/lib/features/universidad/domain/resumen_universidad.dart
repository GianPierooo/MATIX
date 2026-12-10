import '../../evaluaciones/domain/evaluacion.dart';

/// Lógica pura del uso diario de Universidad: qué se viene, qué falta
/// calificar, cuánto falta y qué nota necesitas. Sin IA, sin red, testeable.
/// Las fechas se comparan por DÍA CALENDARIO en la hora del teléfono (Lima).

/// Escala peruana: notas de 0 a 20; se aprueba con 10.5 (que redondea a 11).
const notaAprobatoria = 10.5;

DateTime _dia(DateTime d) {
  final l = d.toLocal();
  return DateTime(l.year, l.month, l.day);
}

/// Días calendario entre hoy y [fecha] (negativo si ya pasó).
int diasHasta(DateTime fecha, DateTime ahora) =>
    _dia(fecha).difference(_dia(ahora)).inDays;

/// "Hoy", "Mañana", "En 3 días", "Ayer", "Hace 4 días". Puro.
String cuandoLegible(DateTime fecha, DateTime ahora) {
  final d = diasHasta(fecha, ahora);
  if (d == 0) return 'Hoy';
  if (d == 1) return 'Mañana';
  if (d == -1) return 'Ayer';
  if (d > 1) return 'En $d días';
  return 'Hace ${-d} días';
}

/// Sin nota y desde hoy hasta [dias] días adelante, la más cercana primero.
List<Evaluacion> proximasEvaluaciones(
  List<Evaluacion> evs,
  DateTime ahora, {
  int dias = 21,
}) {
  final out = evs.where((e) {
    if (e.tieneNota) return false;
    final d = diasHasta(e.fecha, ahora);
    return d >= 0 && d <= dias;
  }).toList()..sort((a, b) => a.fecha.compareTo(b.fecha));
  return out;
}

/// Ya pasaron (antes de hoy) y no tienen nota: "¿cómo te fue?". Las de los
/// últimos [dias] días, la más reciente primero.
List<Evaluacion> pendientesDeNota(
  List<Evaluacion> evs,
  DateTime ahora, {
  int dias = 60,
}) {
  final out = evs.where((e) {
    if (e.tieneNota) return false;
    final d = diasHasta(e.fecha, ahora);
    return d < 0 && d >= -dias;
  }).toList()..sort((a, b) => b.fecha.compareTo(a.fecha));
  return out;
}

/// Nota llevada a la escala de 20 (respeta `nota_maxima` si es otra).
double _sobre20(Evaluacion e) {
  final max = (e.notaMaxima == null || e.notaMaxima == 0)
      ? 20.0
      : e.notaMaxima!;
  return (e.notaObtenida ?? 0) * 20 / max;
}

/// Promedio del curso sobre 20. Si todas las calificadas tienen peso,
/// ponderado por peso; si no, simple. `null` si no hay notas.
double? promedioSobre20(List<Evaluacion> evs) {
  final cal = evs.where((e) => e.tieneNota).toList();
  if (cal.isEmpty) return null;
  if (cal.every((e) => e.peso != null)) {
    final sumaPeso = cal.fold<double>(0, (a, e) => a + e.peso!);
    if (sumaPeso > 0) {
      return cal.fold<double>(0, (a, e) => a + _sobre20(e) * e.peso!) /
          sumaPeso;
    }
  }
  return cal.fold<double>(0, (a, e) => a + _sobre20(e)) / cal.length;
}

/// Cuánto necesitas en lo que falta del curso para llegar a [meta].
class NotaNecesaria {
  const NotaNecesaria({
    required this.pesoRestante,
    required this.necesaria,
    required this.acumulado,
  });

  /// % del curso que aún no tiene nota (0..100).
  final double pesoRestante;

  /// Promedio que necesitas en ese % restante (puede ser < 0 o > 20).
  final double necesaria;

  /// Puntos ya asegurados sobre 20 (nota × peso de lo calificado).
  final double acumulado;

  bool get yaAprobado => necesaria <= 0;
  bool get imposible => necesaria > 20;

  /// Frase para la pantalla. Tono de pana, sin drama.
  String frase({double meta = notaAprobatoria}) {
    final metaTxt = meta.toStringAsFixed(1);
    if (yaAprobado) return 'Ya tienes asegurado el $metaTxt. Bien ahí.';
    if (imposible) {
      return 'Con lo que falta ya no se llega al $metaTxt. Habla con tu '
          'profesor por un sustitutorio o recuperación.';
    }
    return 'Para llegar a $metaTxt necesitas '
        '${necesaria.toStringAsFixed(1)} en promedio en el '
        '${pesoRestante.toStringAsFixed(0)}% que falta.';
  }
}

/// Solo se calcula si TODAS las evaluaciones del curso tienen peso, los pesos
/// suman hasta 100 y queda algo por calificar. Si no, `null` (no adivina).
NotaNecesaria? notaNecesaria(
  List<Evaluacion> evs, {
  double meta = notaAprobatoria,
}) {
  if (evs.isEmpty || evs.any((e) => e.peso == null)) return null;
  final total = evs.fold<double>(0, (a, e) => a + e.peso!);
  if (total <= 0 || total > 100.001) return null;
  final cal = evs.where((e) => e.tieneNota);
  final pesoCal = cal.fold<double>(0, (a, e) => a + e.peso!);
  final restante = 100 - pesoCal;
  if (restante <= 0.001) return null;
  final acumulado = cal.fold<double>(
    0,
    (a, e) => a + _sobre20(e) * e.peso! / 100,
  );
  return NotaNecesaria(
    pesoRestante: restante,
    necesaria: (meta - acumulado) / (restante / 100),
    acumulado: acumulado,
  );
}

/// Lee una nota escrita a mano ("15", "15,5", "15.5"). `null` si no es válida
/// o se sale de 0..[maxima]. Puro.
double? parsearNota(String texto, {double maxima = 20}) {
  final v = double.tryParse(texto.trim().replaceAll(',', '.'));
  if (v == null || v < 0 || v > maxima) return null;
  return v;
}
