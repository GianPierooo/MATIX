/// Reglas de la papelera: lo borrado se queda [kDiasPapelera] días y luego
/// se va solo. Puro (sin Flutter ni red) para poder probarlo.
library;

/// Días que algo vive en la papelera antes de borrarse para siempre.
const kDiasPapelera = 30;

/// Días enteros que pasaron desde [eliminadoEn] hasta [ahora].
int diasEnPapelera(DateTime eliminadoEn, DateTime ahora) {
  final d = ahora.difference(eliminadoEn).inDays;
  return d < 0 ? 0 : d;
}

/// Cuántos días le quedan antes de borrarse sola (0 = hoy se va).
/// `null` si no sabemos cuándo se borró (no se purga ni se muestra plazo).
int? diasParaBorrar(DateTime? eliminadoEn, DateTime ahora) {
  if (eliminadoEn == null) return null;
  final quedan = kDiasPapelera - diasEnPapelera(eliminadoEn, ahora);
  return quedan < 0 ? 0 : quedan;
}

/// `true` si ya cumplió su plazo y toca borrarla para siempre.
bool vencioEnPapelera(DateTime? eliminadoEn, DateTime ahora) =>
    eliminadoEn != null && diasEnPapelera(eliminadoEn, ahora) >= kDiasPapelera;

/// Texto de la fila: "Se borra en N días", "mañana" u "hoy".
String textoPlazo(int? dias) {
  if (dias == null) return 'En la papelera';
  if (dias <= 0) return 'Se borra hoy';
  if (dias == 1) return 'Se borra mañana';
  return 'Se borra en $dias días';
}

/// Texto del diálogo de "Vaciar". Con [tipo] (ej. "tareas") dice que solo
/// se van esas y que lo demás se queda en la papelera.
String textoVaciar(int n, {String? tipo}) {
  final cuantas = n == 1 ? 'Se borra 1' : 'Se borran $n';
  final que = tipo == null ? (n == 1 ? 'cosa' : 'cosas') : tipo;
  final resto = tipo == null ? '' : ' Lo demás se queda en la papelera.';
  return '$cuantas $que para siempre. Esto no se puede deshacer.$resto';
}
