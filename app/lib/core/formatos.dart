/// LOS formatos de Matix para mostrar números, horas y duraciones. Antes
/// cada pantalla tenía el suyo (2.147, 2147 y 2,147.00; 23:10 y 11:10 pm;
/// "7,3 h" y "7 h 20 min"). Toda pantalla nueva usa estos.
///
/// Convención de Perú (la de la plata, que es lo que más se lee):
/// - Miles con coma y decimales con punto: 2,147 · 2,147.50 · 72.5.
/// - Hora de 12 horas con "am" / "pm" (la forma corta de Sueño, la única de
///   la app; "p. m." partía en dos líneas las columnas): 9:05 am · 11:10 pm.
/// - Duraciones en horas y minutos: 7 h 20 min · 45 min · 8 h.
library;

import 'package:intl/intl.dart';

final NumberFormat _enteros = NumberFormat('#,##0', 'en_US');

/// Número con miles: `numeroMatix(2147)` → "2,147".
/// Con [decimales], fijos: `numeroMatix(2147.5, decimales: 2)` → "2,147.50".
/// Con [hastaDecimales], solo si hacen falta: `numeroMatix(72.0,
/// hastaDecimales: 1)` → "72"; `numeroMatix(72.46, hastaDecimales: 1)` →
/// "72.5".
String numeroMatix(num n, {int decimales = 0, int? hastaDecimales}) {
  if (hastaDecimales != null) {
    final f = NumberFormat('#,##0.${'#' * hastaDecimales}', 'en_US');
    return f.format(n);
  }
  if (decimales <= 0) return _enteros.format(n.round());
  return NumberFormat('#,##0.${'0' * decimales}', 'en_US').format(n);
}

/// "am" o "pm" para una hora de 0 a 23: el sufijo único de la app.
String sufijoMatix(int hora) => hora % 24 < 12 ? 'am' : 'pm';

/// Hora de reloj (ya en hora de Lima): "9:05 am", "11:10 pm",
/// "12:00 pm" (mediodía), "12:00 am" (medianoche).
String horaMatix(DateTime pared) {
  final h12 = pared.hour % 12 == 0 ? 12 : pared.hour % 12;
  final mm = pared.minute.toString().padLeft(2, '0');
  return '$h12:$mm ${sufijoMatix(pared.hour)}';
}

/// Hora corta de 24 horas ("14:30") SOLO para huecos fijos donde "2:30 pm"
/// no cabe: la columna de 40 dp de los widgets de inicio. En pantallas, usa
/// [horaMatix].
String horaCompactaMatix(DateTime pared) =>
    '${pared.hour.toString().padLeft(2, '0')}:'
    '${pared.minute.toString().padLeft(2, '0')}';

/// Fecha + hora: `fechaYHoraMatix(p, 'EEE d MMM')` → "mié 23 dic 2:30 pm".
/// [patronFecha] es un patrón de intl en español; [union] va entre las dos
/// ("' a las '", "' · '").
String fechaYHoraMatix(
  DateTime pared,
  String patronFecha, {
  String union = ' ',
}) => '${DateFormat(patronFecha, 'es').format(pared)}$union${horaMatix(pared)}';

/// Duración: "7 h 20 min", "8 h", "45 min" (nunca "7,3 h").
String duracionMatix(Duration d) {
  final total = d.inMinutes.abs();
  final h = total ~/ 60;
  final m = total % 60;
  if (h == 0) return '$m min';
  if (m == 0) return '$h h';
  return '$h h $m min';
}
