/// Cómo entran las noches de Health Connect (o Salud) sin pisar lo que el
/// usuario marcó con los botones. Puro.
///
/// La fuente principal son los toques ("Me voy a dormir" / "Ya estoy
/// despierto"). Salud solo:
/// - crea la noche si no hay registro;
/// - actualiza una noche que ya vino de Salud;
/// - completa el dato que falte en una noche de botón (se olvidó de tocar);
/// - nunca toca una noche corregida a mano.
library;

import 'registro_sueno.dart';

/// Un tramo de sueño tal como lo da el teléfono.
class SesionSalud {
  const SesionSalud(this.inicio, this.fin);
  final DateTime inicio;
  final DateTime fin;

  Duration get duracion => fin.difference(inicio);
}

/// Menos que esto es una siesta: no cuenta como noche.
const Duration kNocheMinimaSalud = Duration(hours: 3);

/// Más que esto es un dato raro (reloj olvidado): se descarta.
const Duration kNocheMaximaSalud = Duration(hours: 16);

/// Agrupa las sesiones por la noche en que empezaron (antes del mediodía de
/// Lima cuenta como la noche de ayer) y une los tramos de una misma noche.
Map<DateTime, SesionSalud> nochesDeSalud(List<SesionSalud> sesiones) {
  final porNoche = <DateTime, SesionSalud>{};
  for (final s in sesiones) {
    if (!s.fin.isAfter(s.inicio)) continue;
    final n = nocheDeAcostarse(s.inicio);
    final prev = porNoche[n];
    porNoche[n] = prev == null
        ? s
        : SesionSalud(
            s.inicio.isBefore(prev.inicio) ? s.inicio : prev.inicio,
            s.fin.isAfter(prev.fin) ? s.fin : prev.fin,
          );
  }
  porNoche.removeWhere(
    (_, s) => s.duracion < kNocheMinimaSalud || s.duracion > kNocheMaximaSalud,
  );
  return porNoche;
}

/// Las noches que hay que guardar (nuevas o cambiadas). Las demás se dejan.
List<NocheSueno> importarDeSalud(
  List<SesionSalud> sesiones,
  List<NocheSueno> existentes,
) {
  final porNoche = {for (final n in existentes) n.noche: n};
  final out = <NocheSueno>[];
  nochesDeSalud(sesiones).forEach((noche, s) {
    final ya = porNoche[noche];
    if (ya == null) {
      out.add(
        NocheSueno(
          noche: noche,
          acostado: s.inicio,
          despertado: s.fin,
          fuente: FuenteSueno.salud,
        ),
      );
      return;
    }
    switch (ya.fuente) {
      case FuenteSueno.manual:
        return;
      case FuenteSueno.salud:
        if (ya.acostado != s.inicio || ya.despertado != s.fin) {
          out.add(ya.copyWith(acostado: s.inicio, despertado: s.fin));
        }
      case FuenteSueno.boton:
        if (ya.completa) return;
        out.add(
          ya.copyWith(
            acostado: ya.acostado ?? s.inicio,
            despertado: ya.despertado ?? s.fin,
          ),
        );
    }
  });
  return out;
}
