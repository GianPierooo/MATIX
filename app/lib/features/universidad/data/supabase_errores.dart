import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../api/matix_client.dart';

/// Códigos estables que mandan las reglas de la base en el `hint` del error
/// (ver `supabase/migrations/0054_proyectos_reglas.sql`). Son conflictos de
/// negocio: el mensaje ya viene legible para el usuario.
const _codigosConflicto = {
  'tope_proyectos',
  'prioridad_ocupada',
  'conflicto',
  'tarea_no_existe',
};

/// Traduce un error de Supabase al `MatixApiException` que la UI ya sabe
/// mostrar, así las pantallas no cambian al pasar del cerebro a Supabase.
/// Pura para poder testearla.
MatixApiException traducirPostgrest(PostgrestException e) {
  if (_codigosConflicto.contains(e.hint)) {
    return MatixApiException(409, e.message);
  }
  // PGRST116: `.single()` sin filas (el registro ya no existe).
  if (e.code == 'PGRST116') {
    return MatixApiException(404, 'Eso ya no está en el hub.');
  }
  return MatixApiException(400, 'No pude guardar el cambio: ${e.message}');
}

/// Ejecuta [op] y convierte los errores de Supabase en [MatixApiException].
Future<T> conErroresLegibles<T>(Future<T> Function() op) async {
  try {
    return await op();
  } on PostgrestException catch (e) {
    throw traducirPostgrest(e);
  }
}
