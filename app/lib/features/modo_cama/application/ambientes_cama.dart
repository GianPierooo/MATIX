import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Punto de enganche para los ambientes (lluvia, ruido suave...) del motor de
/// sonido de APP. Hoy ese motor solo tiene efectos cortos en la app; los
/// ambientes en bucle están en `tools/sonido` y aún no llegan a Dart. Cuando
/// lleguen, APP (o quien los integre) llena [ambientesCamaProvider] y el Modo
/// cama los ofrece en sus ajustes sin más cambios.
abstract class AmbienteCama {
  String get nombre;
  Future<void> tocar();
  Future<void> detener();
}

/// Vacía por ahora: el Modo cama no muestra la sección.
final ambientesCamaProvider = Provider<List<AmbienteCama>>(
  (_) => const <AmbienteCama>[],
);
