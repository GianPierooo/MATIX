import 'package:flutter/foundation.dart';

import 'respuesta_asistente.dart';

/// Quién emitió un mensaje del chat con Matix.
enum RolMensaje {
  usuario,
  matix;

  /// Serializa al string que espera el cerebro (`user` / `assistant`).
  String toJsonRol() => switch (this) {
    RolMensaje.usuario => 'user',
    RolMensaje.matix => 'assistant',
  };
}

/// Algo que el chat guardó: una tarea o un apunte.
@immutable
class GuardadoChat {
  const GuardadoChat({
    required this.tipo,
    required this.id,
    required this.resumen,
  });

  /// 'tarea' o 'apunte'.
  final String tipo;
  final String id;

  /// "Pagar internet · viernes 9:00".
  final String resumen;

  String get etiqueta => tipo == 'apunte' ? 'Apunte' : 'Tarea';
}

/// Un mensaje en la conversación con Matix.
///
/// Es inmutable: cada turno se agrega como un mensaje nuevo a la
/// lista del notifier — nada se edita in-place. Eso hace que la UI
/// (que `watch`ea la lista) reconstruya solo cuando hay cambios reales.
@immutable
class Mensaje {
  const Mensaje({
    required this.rol,
    required this.contenido,
    required this.enviadoEn,
    this.imagenPaths = const [],
    this.guardado,
    this.tarjetas = const [],
    this.correcciones = const [],
    this.deshacer,
    this.noEntendido = false,
  });

  /// Tarjetas, chips de corrección y Deshacer del turno (Pregúntale a
  /// Matix). Vacíos en los mensajes del usuario.
  final List<TarjetaAsistente> tarjetas;
  final List<ChipCorreccion> correcciones;
  final DeshacerAccion? deshacer;

  /// Matix no entendió esta frase.
  final bool noEntendido;

  /// Lo que Matix guardó este turno (para "Lo guardé así" con Deshacer y
  /// Editar). null si no guardó nada.
  final GuardadoChat? guardado;

  final RolMensaje rol;
  final String contenido;
  final DateTime enviadoEn;

  /// Rutas locales de las imágenes adjuntas (para las miniaturas en la
  /// burbuja del usuario). Se pueden mandar VARIAS en un mismo mensaje. NO
  /// van al cerebro en `historial` — las imágenes viajan aparte y solo en el
  /// turno actual.
  final List<String> imagenPaths;

  /// Forma que entiende el cerebro en `POST /matix/chat`:
  /// `{"rol": "user"|"assistant", "contenido": "..."}`.
  Map<String, dynamic> toJsonParaCerebro() => {
    'rol': rol.toJsonRol(),
    'contenido': contenido,
  };
}
