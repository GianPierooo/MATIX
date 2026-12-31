/// Correr como parte real de Entreno: minutos, distancia opcional y cómo te
/// sentiste. Va en la misma sesión que las barras (una salida, un registro).
/// Columnas `carrera` y `sensacion` de `ejercicio_sesiones` (0126). Puro.
library;

/// Cómo se sintió el entreno entero. Decide cuánto se propone después.
enum Sensacion {
  facil('Fácil'),
  bien('Bien'),
  duro('Duro');

  const Sensacion(this.etiqueta);
  final String etiqueta;

  static Sensacion? deNombre(String? n) {
    for (final s in Sensacion.values) {
      if (s.name == n) return s;
    }
    return null;
  }
}

class Carrera {
  const Carrera({required this.minutos, this.km});

  /// Minutos trotando en total (ida y vuelta).
  final int minutos;

  /// Solo si la sabes; nunca se estima.
  final double? km;

  /// "6:30 min/km", solo si hay distancia.
  String? get ritmo {
    final k = km;
    if (k == null || k <= 0 || minutos <= 0) return null;
    final seg = (minutos * 60 / k).round();
    return '${seg ~/ 60}:${(seg % 60).toString().padLeft(2, '0')} min/km';
  }

  static Carrera? fromJson(Object? j) {
    if (j is! Map) return null;
    final m = (j['minutos'] as num?)?.round() ?? 0;
    if (m <= 0) return null;
    return Carrera(minutos: m, km: (j['km'] as num?)?.toDouble());
  }

  Map<String, dynamic> toJson() => {
    'minutos': minutos,
    if (km != null) 'km': km,
  };
}
