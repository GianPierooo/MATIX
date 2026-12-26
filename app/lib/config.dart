/// Configuración inyectada en tiempo de compilación vía `--dart-define`.
///
/// Matix va sin servidor y sin IA: la app habla directo con Supabase (URL y
/// anon key llegan como `SUPABASE_URL` y `SUPABASE_ANON_KEY`). Ver
/// docs/Plan_Sin_Servidor.md.
class MatixConfig {
  const MatixConfig._();

  /// Build number inyectado en compile-time por el workflow CI
  /// (= `GITHUB_RUN_NUMBER`). Monótono creciente.
  ///
  /// NO se usa el `versionCode` del AndroidManifest porque
  /// `flutter build --split-per-abi` lo multiplica por una constante
  /// (versionCode = base * 1000 + abi_offset) para diferenciar
  /// APKs por ABI. Eso hace que `package_info_plus.buildNumber` no
  /// se corresponda con el build "lógico" que conoce el cerebro,
  /// y rompe la comparación al chequear updates.
  ///
  /// Default 0 cuando se buildea sin pasar el define (dev local),
  /// lo que hace que cualquier versión publicada del servidor se
  /// detecte como "nueva" en builds locales — comportamiento OK
  /// para desarrollo.
  static const int buildNumber = int.fromEnvironment(
    'MATIX_BUILD_NUMBER',
    defaultValue: 0,
  );

  /// Google Calendar en Ajustes > Conexiones: visible por defecto desde que
  /// la Edge Function google-calendar está desplegada (dic-2026). El
  /// calendario nativo sigue siendo la fuente. Para esconderla,
  /// compilar con
  /// `--dart-define MATIX_GOOGLE_VISIBLE=false`.
  static const bool googleVisible = bool.fromEnvironment(
    'MATIX_GOOGLE_VISIBLE',
    defaultValue: true,
  );

  // ---------------------------------------------------------------------
  // Supabase directo (Plan sin servidor, Fase 0.5). Sin login: la app usa
  // la anon key con las políticas de `0051_acceso_anon.sql`. Ambos valores
  // llegan por `--dart-define` (secrets `SUPABASE_URL` y `SUPABASE_ANON_KEY`
  // del CI). La anon key es pública por diseño, pero igual NUNCA se
  // hardcodea ni se commitea: el repo es público.
  // ---------------------------------------------------------------------

  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
  );

  /// `true` si el build trae URL y anon key de Supabase.
  static bool get tieneSupabase =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// ¿"Pregúntale a Matix" (el asistente SIN IA, docs/Asistente_Sin_IA.md)
  /// está encendido? Es el chat local y
  /// determinista (Matix no usa IA en ningún sentido desde el 26-dic-2026).
  /// Apagado, el botón sigue "Conversar · Pronto".
  /// Encendido desde el 16-dic-2026 (banco de frases al 100 %). Se apaga con
  /// `--dart-define MATIX_ASISTENTE=false`. En la app se lee por
  /// `asistenteLocalProvider` (para poder probarlo en tests).
  static const bool asistenteLocal =
      bool.fromEnvironment('MATIX_ASISTENTE', defaultValue: true);
}
