/// Nivel de un aviso (Urgente, Importante, Normal) y limpieza del texto que
/// se muestra. Reglas puras, sin IA: lo que manda es la cercanía en el
/// tiempo, si ya se pasó y la prioridad que tú le pusiste a la tarea.
library;

/// Qué tan importante es un aviso. El orden del enum es el orden de la
/// bandeja (lo urgente arriba).
enum NivelAviso {
  /// Ya se pasó, vence hoy (un pago) o empieza en minutos.
  urgente('Urgente'),

  /// Hoy con hora, prioridad alta, lo de mañana que hay que preparar.
  importante('Importante'),

  /// Hábitos, resúmenes y lo demás.
  normal('Normal');

  const NivelAviso(this.etiqueta);
  final String etiqueta;

  static NivelAviso? deNombre(String? n) {
    for (final v in values) {
      if (v.name == n) return v;
    }
    return null;
  }

  /// El más alto de dos.
  NivelAviso max(NivelAviso o) => index <= o.index ? this : o;
}

/// "Por empezar": un evento cuyo aviso suena a esta distancia o menos.
const kMinutosPorEmpezar = 15;

/// Nivel de un aviso de "Lo importante hoy" (prioridad 0-100 de Hoy).
NivelAviso nivelDePrioridadHoy(int prioridad) => prioridad >= 90
    ? NivelAviso.urgente
    : prioridad >= 70
    ? NivelAviso.importante
    : NivelAviso.normal;

final _emoji = RegExp(
  r'[\p{Extended_Pictographic}\u{1F1E6}-\u{1F1FF}\u{1F3FB}-\u{1F3FF}'
  r'\u{FE0E}\u{FE0F}\u{200D}\u{20E3}]',
  unicode: true,
);

/// El texto sin emojis (los títulos de Google los traen). Solo al mostrar:
/// el dato guardado no cambia. Junta los espacios que quedan.
String sinEmojis(String texto) {
  if (!_emoji.hasMatch(texto)) return texto;
  final limpio = texto
      .replaceAll(_emoji, '')
      .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
      .trim();
  return limpio.isEmpty ? texto.replaceAll(_emoji, '').trim() : limpio;
}
