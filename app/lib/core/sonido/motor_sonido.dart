/// El motor que de verdad reproduce, detrás de una interfaz: la capa de
/// sonido no sabe si es audioplayers u otro (docs/Sonidos.md, "Motor de
/// audio"). Hasta que Gian elija el estilo, el motor es mudo.
library;

abstract interface class MotorSonido {
  /// Precarga los archivos (para que el primer toque no se demore).
  Future<void> preparar(List<String> rutas);

  /// Reproduce una vez [ruta] a [volumen] (0 a 1). Los efectos van en la
  /// sesión "ambiente": respetan el modo silencio y no cortan la música
  /// de otras apps.
  Future<void> tocar(String ruta, double volumen);

  /// Corta todo lo que suene (llega la voz o algo más importante).
  Future<void> detener();

  /// Vuelve a poner la sesión de los efectos ("ambiente"), por si el
  /// dictado o un ambiente la cambiaron. Nunca se llama con la voz activa.
  Future<void> reafirmarSesion();
}

/// Sin sonido: lo que usa la app hasta integrar el motor, y lo que queda
/// si el motor se cae.
class MotorMudo implements MotorSonido {
  const MotorMudo();

  @override
  Future<void> preparar(List<String> rutas) async {}

  @override
  Future<void> tocar(String ruta, double volumen) async {}

  @override
  Future<void> detener() async {}

  @override
  Future<void> reafirmarSesion() async {}
}
