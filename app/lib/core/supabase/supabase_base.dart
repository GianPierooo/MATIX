import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../config.dart';

/// Cliente Supabase de la app (Plan sin servidor, Fase 0.5).
///
/// Sin login: se inicializa con la anon key y las políticas de
/// `supabase/migrations/0051_acceso_anon.sql` deciden qué tablas ve la app.
/// Guía para las secciones: `docs/Guia_Repos_Supabase.md`.
class SupabaseBase {
  const SupabaseBase._();

  static bool _listo = false;

  /// `true` cuando [inicializar] conectó el cliente.
  static bool get listo => _listo;

  /// Inicializa Supabase una sola vez, antes de `runApp`. Si el build no trae
  /// `SUPABASE_URL`/`SUPABASE_ANON_KEY` (p. ej. `flutter run` sin defines) no
  /// revienta: deja [listo] en `false` y los repos Supabase avisan con un
  /// error claro al usarse.
  static Future<void> inicializar() async {
    if (_listo) return;
    if (!MatixConfig.tieneSupabase) {
      debugPrint('Supabase: faltan SUPABASE_URL/SUPABASE_ANON_KEY en el build.');
      return;
    }
    try {
      await Supabase.initialize(
        url: MatixConfig.supabaseUrl,
        anonKey: MatixConfig.supabaseAnonKey,
        debug: false,
      );
      _listo = true;
    } catch (e) {
      debugPrint('Supabase: no se pudo inicializar ($e).');
    }
  }
}

/// Error cuando una sección pide Supabase y el build no lo trae configurado.
class SupabaseNoConfigurado implements Exception {
  const SupabaseNoConfigurado();
  @override
  String toString() =>
      'Supabase no está configurado en este build (faltan SUPABASE_URL y '
      'SUPABASE_ANON_KEY).';
}

/// El `SupabaseClient` global. Lanza [SupabaseNoConfigurado] si no hay
/// conexión, para que el error salga en el estado de error de la pantalla y
/// no como un crash.
final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  if (!SupabaseBase.listo) throw const SupabaseNoConfigurado();
  return Supabase.instance.client;
});
