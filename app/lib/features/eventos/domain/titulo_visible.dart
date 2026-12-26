/// Títulos de eventos para MOSTRAR sin emojis (regla del proyecto). Los de
/// Google traen "🛌 A DORMIR" o "☀️ Despertar"; el dato guardado no cambia.
/// Reusa el limpiador común de avisos ([sinEmojis]) y además quita los
/// separadores que quedan colgando. Pura e idempotente.
library;

import '../../../core/notificaciones/nivel_aviso.dart' show sinEmojis;

// Separadores que quedan colgando al inicio o al final ("— Oficina", "X ·").
final _reBordes = RegExp(r'^[\s\-–—·:|,]+|[\s\-–—·:|,]+$');

String tituloVisible(String titulo) {
  if (titulo.isEmpty) return titulo;
  final sin = sinEmojis(titulo).replaceAll(_reBordes, '').trim();
  // Un título que era solo emojis: mejor algo que nada.
  return sin.isEmpty ? 'Evento' : sin;
}
