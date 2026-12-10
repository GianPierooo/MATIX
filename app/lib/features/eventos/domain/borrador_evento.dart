import '../../../core/comandos/fechas_es.dart' as fechas;

/// Lógica pura de la creación rápida de eventos (hoja "Nuevo evento"):
/// hora sugerida y lectura de la fecha escrita en el título. Sin IA: usa el
/// parser determinista `fechas_es` (el mismo de Tareas); si duda, no adivina.

/// Recordatorio por defecto de un evento nuevo: 10 minutos antes. Que las
/// cosas vuelvan solas es la idea de Matix; se puede quitar al crear.
const int recordatorioPorDefectoMin = 10;

/// Duraciones que ofrece la hoja rápida (minutos).
const List<int> duracionesRapidas = [30, 60, 90, 120];

/// Hora de inicio sugerida para un evento nuevo en [dia]. Hoy: la siguiente
/// hora en punto (14:20 → 15:00), sin pasar de las 23:00. Otro día: 09:00.
DateTime inicioSugerido(DateTime dia, DateTime ahora) {
  final esHoy =
      dia.year == ahora.year && dia.month == ahora.month && dia.day == ahora.day;
  if (!esHoy) return DateTime(dia.year, dia.month, dia.day, 9);
  final siguiente = ahora.hour + 1;
  return DateTime(dia.year, dia.month, dia.day, siguiente > 23 ? 23 : siguiente);
}

/// Lo que se entendió del texto: el título limpio y, si había una fecha
/// clara, el inicio (hora local del teléfono).
class LecturaTitulo {
  const LecturaTitulo(this.titulo, this.inicio);
  final String titulo;
  final DateTime? inicio;
}

/// Lee "Dentista mañana a las 5pm" → título "Dentista", inicio mañana 17:00.
/// Si no hay fecha o es ambigua («a las 3» sin am/pm), devuelve el texto tal
/// cual y `inicio` null. [ahora] es un instante real.
LecturaTitulo leerTitulo(String texto, DateTime ahora) {
  final limpio = texto.trim();
  final r = fechas.parsear(limpio, fechas.ahoraLima(ahora));
  if (r == null) return LecturaTitulo(limpio, null);
  final titulo = r.textoLimpio.trim();
  return LecturaTitulo(
    titulo.isEmpty ? limpio : _capitalizar(titulo),
    fechas.limaAInstante(r.fecha).toLocal(),
  );
}

String _capitalizar(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Texto corto de la duración: "30 min", "1 h", "1 h 30".
String etiquetaDuracion(int minutos) {
  if (minutos < 60) return '$minutos min';
  final h = minutos ~/ 60;
  final m = minutos % 60;
  return m == 0 ? '$h h' : '$h h $m';
}
