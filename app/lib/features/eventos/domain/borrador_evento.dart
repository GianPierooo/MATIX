import '../../../core/comandos/fechas_ampliadas.dart';
import '../../../core/comandos/fechas_es.dart' as fechas;
import 'recurrencia.dart';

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
      dia.year == ahora.year &&
      dia.month == ahora.month &&
      dia.day == ahora.day;
  if (!esHoy) return DateTime(dia.year, dia.month, dia.day, 9);
  final siguiente = ahora.hour + 1;
  return DateTime(
    dia.year,
    dia.month,
    dia.day,
    siguiente > 23 ? 23 : siguiente,
  );
}

/// Lo que se entendió del texto: el título limpio y, si había una fecha
/// clara, el inicio (hora local del teléfono), el fin de un rango ("de 3 a
/// 5"), la repetición ("cada lunes") y la otra lectura de una hora sin
/// a. m./p. m. ([alternativa]).
class LecturaTitulo {
  const LecturaTitulo(
    this.titulo,
    this.inicio, {
    this.fin,
    this.regla,
    this.repeticion,
    this.alternativa,
  });
  final String titulo;
  final DateTime? inicio;
  final DateTime? fin;
  final ReglaRecurrencia? regla;

  /// "cada lunes", "todos los días": cómo se dijo la repetición.
  final String? repeticion;

  /// La otra hora posible ("a las 5" → 5 a. m. si se tomó 5 p. m.).
  final DateTime? alternativa;
}

/// Lee "Dentista mañana a las 5pm" → título "Dentista", inicio mañana 17:00.
/// Con `interpretarFecha` (SIN-IA, §10) entiende también rangos, duraciones,
/// "en 2 horas", "a las 5" (la hora probable, con la otra como alternativa)
/// y repeticiones. Si no hay fecha o queda vaga, devuelve el texto tal cual
/// e `inicio` null. [ahora] es un instante real.
LecturaTitulo leerTitulo(String texto, DateTime ahora) {
  final limpio = texto.trim();
  final l = interpretarFecha(limpio, fechas.ahoraLima(ahora));
  if (l == null) return LecturaTitulo(limpio, null);
  final titulo = l.textoLimpio.trim();
  DateTime local(DateTime pared) => fechas.limaAInstante(pared).toLocal();
  final rec = l.recurrencia;
  final regla = rec == null ? null : reglaDesdeLeida(rec);
  return LecturaTitulo(
    titulo.isEmpty ? limpio : _capitalizar(titulo),
    local(l.inicio),
    fin: l.fin == null ? null : local(l.fin!),
    regla: regla,
    repeticion: regla == null ? null : rec!.describir(),
    alternativa: l.alternativa == null ? null : local(l.alternativa!),
  );
}

/// La repetición leída como regla de evento (la que se guarda y viaja a
/// Google, con INTERVAL si es "cada 2 semanas" o "cada 3 meses").
ReglaRecurrencia reglaDesdeLeida(RecurrenciaLeida r) {
  final cada = r.intervalo < 1 ? 1 : r.intervalo;
  return switch (r.frecuencia) {
    FrecuenciaLeida.diaria => ReglaRecurrencia(
      frecuencia: FrecuenciaRecurrencia.diaria,
      intervalo: cada,
    ),
    FrecuenciaLeida.semanal => ReglaRecurrencia(
      frecuencia: FrecuenciaRecurrencia.semanal,
      diasSemana: r.diasSemana,
      intervalo: cada,
    ),
    // El día del mes lo da el inicio (interpretarFecha ya lo pone ahí).
    FrecuenciaLeida.mensual => ReglaRecurrencia(
      frecuencia: FrecuenciaRecurrencia.mensual,
      intervalo: cada,
    ),
  };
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
