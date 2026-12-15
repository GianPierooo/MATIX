import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../widgets/animados.dart';

/// Día (yyyy-mm-dd de Lima) en que ya se celebró en esta ejecución; evita
/// repetir mientras se guarda en el teléfono.
String? _celebradoEnMemoria;

const _clave = 'nutri_celebrado_dia';

/// Celebra "Cumpliste todas tus metas de hoy" UNA vez por día: confeti y la
/// mascota con `celebrar`. Recuerda el día en el teléfono para no repetir al
/// volver a abrir la pantalla.
Future<void> celebrarMetasDeHoy(BuildContext context, DateTime dia) async {
  final clave = '${dia.year}-${dia.month}-${dia.day}';
  if (_celebradoEnMemoria == clave) return;
  _celebradoEnMemoria = clave;
  try {
    final p = await SharedPreferences.getInstance();
    if (p.getString(_clave) == clave) return;
    await p.setString(_clave, clave);
  } catch (_) {
    // Sin almacenamiento (p. ej. en pruebas): basta con la memoria.
  }
  if (!context.mounted) return;
  celebrar(context, texto: 'Cumpliste todas tus metas de hoy. Así se hace.');
}

/// Solo para pruebas: olvida lo celebrado en memoria.
@visibleForTesting
void olvidarCelebracionNutricion() => _celebradoEnMemoria = null;
