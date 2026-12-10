import 'matix_chat_repository.dart';

/// Una sección que enseña frases nuevas al chat local de Matix (sin IA).
///
/// `MatixChatLocal` pregunta a cada extensión ANTES de sus reglas de
/// tareas; la primera que devuelve un turno se queda con el mensaje. Así
/// cada sección (Nutrición, Finanzas...) vive en su carpeta y no toca el
/// archivo del chat. Si la extensión deja una pregunta abierta (elegir entre
/// opciones), la resuelve ella misma en su siguiente `intentar`.
abstract class ExtensionChatLocal {
  /// El turno de respuesta si la frase es de esta sección; null si no.
  Future<ChatTurno?> intentar(String mensaje);

  /// Ejemplos de frases para el mensaje de ayuda ("«almorcé lomo saltado»").
  String get ayuda;
}
