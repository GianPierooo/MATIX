/// Configuración inyectada en tiempo de compilación vía `--dart-define`.
///
/// Hay dos perfiles típicos:
///
/// **Debug local** — el cerebro corre en la PC, la app se conecta vía
/// `adb reverse` o `10.0.2.2` (emulador):
/// ```powershell
/// flutter run `
///   --dart-define MATIX_API_URL=http://localhost:8000 `
///   --dart-define MATIX_API_KEY=<el de cerebro/.env> `
///   --dart-define MATIX_ENV=dev
/// ```
///
/// **Release prod (post-despliegue Capa 2)** — el cerebro corre en
/// Railway con HTTPS:
/// ```powershell
/// flutter build apk --release `
///   --dart-define MATIX_API_URL=https://<tu-proyecto>.up.railway.app `
///   --dart-define MATIX_API_KEY=<la nueva MATIX_API_KEY> `
///   --dart-define MATIX_ENV=prod
/// ```
///
/// El valor por defecto apunta a la PC desde un emulador Android
/// (`10.0.2.2`) — útil cuando alguien tira `flutter run` sin args.
/// Para producción SIEMPRE hay que pasar `--dart-define MATIX_API_URL`.
/// Backend de datos de una sección (ver [MatixConfig.usaSupabase]).
enum Backend { cerebro, supabase }

class MatixConfig {
  const MatixConfig._();

  static const String apiUrl = String.fromEnvironment(
    'MATIX_API_URL',
    defaultValue: 'http://10.0.2.2:8000',
  );

  static const String apiKey = String.fromEnvironment('MATIX_API_KEY');

  static const String env = String.fromEnvironment(
    'MATIX_ENV',
    defaultValue: 'dev',
  );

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

  /// Secciones que TODAVÍA hablan con el cerebro, separadas por coma
  /// (p. ej. `--dart-define MATIX_CEREBRO_SECCIONES=tareas,finanzas`).
  /// Por defecto vacío: todas van a Supabase, porque el cerebro ya no
  /// existe. Es el "flag cerebro/Supabase" del plan: permite volver una
  /// sección atrás con solo recompilar, sin tocar código.
  static const String cerebroSecciones = String.fromEnvironment(
    'MATIX_CEREBRO_SECCIONES',
  );

  /// ¿La sección [seccion] usa Supabase? Ver [backendDe].
  static bool usaSupabase(String seccion) =>
      backendDe(seccion, cerebroSecciones) == Backend.supabase;

  /// Decide el backend de una sección a partir de la lista de secciones que
  /// siguen en el cerebro. Pura, para poder testearla sin `--dart-define`.
  static Backend backendDe(String seccion, String listaCerebro) {
    final enCerebro = listaCerebro
        .split(',')
        .map((s) => s.trim().toLowerCase())
        .where((s) => s.isNotEmpty)
        .toSet();
    return enCerebro.contains(seccion.trim().toLowerCase())
        ? Backend.cerebro
        : Backend.supabase;
  }

  /// ¿Hay un cerebro con IA vivo? Railway ya no existe y Matix va SIN IA
  /// (todo determinista y gratis), así que por defecto es `false`: se
  /// esconde todo lo que dependía del cerebro (modelo, claves, briefing,
  /// cierre, cámara con IA, desglose, consumo de OpenAI, etc.) y nada lo
  /// llama. Solo para revivirlo: `--dart-define MATIX_CEREBRO=true`.
  static const bool cerebroActivo = bool.fromEnvironment('MATIX_CEREBRO');

  /// ¿El chat con IA está disponible? Por ahora no: el botón Matix del centro
  /// solo anota y el chat aparece como "Conversar con Matix · Pronto",
  /// deshabilitado (cabecera de Hoy y pie de la hoja de captura). El código
  /// del chat se queda; para revivirlo: `--dart-define MATIX_CHAT_IA=true`.
  static const bool chatIaActivo = bool.fromEnvironment('MATIX_CHAT_IA');

  /// ¿"Pregúntale a Matix" (el asistente SIN IA, docs/Asistente_Sin_IA.md)
  /// está encendido? Separado de [chatIaActivo]: este es el chat local y
  /// determinista. Apagado, nada cambia: el botón sigue "Conversar · Pronto".
  /// Encendido desde el 16-dic-2026 (banco de frases al 100 %). Se apaga con
  /// `--dart-define MATIX_ASISTENTE=false`. En la app se lee por
  /// `asistenteLocalProvider` (para poder probarlo en tests).
  static const bool asistenteLocal =
      bool.fromEnvironment('MATIX_ASISTENTE', defaultValue: true);

  /// ¿Hay algún servidor (cerebro) al que valga la pena llamar? Solo si se
  /// revivió el cerebro o alguna sección se mandó de vuelta a él. Si no, el
  /// cliente HTTP y las subidas directas fallan al instante con un mensaje
  /// claro, sin esperar un timeout contra un servidor que ya no existe.
  static bool get servidorDisponible =>
      cerebroActivo || cerebroSecciones.trim().isNotEmpty;

  /// Mensaje para lo que dependía del servidor y ya no está.
  static const String sinServidorMensaje =
      'Esto necesitaba el servidor de Matix, que ya no está. '
      'Lo demás de la app funciona igual.';

  static bool get hasApiKey => apiKey.isNotEmpty;

  /// `true` si la URL configurada es HTTPS (i.e. estamos hablando con
  /// el cerebro en la nube). Útil para decidir si mostrar el banner
  /// "dev" / "prod" en la UI, o para no aplicar tweaks de cleartext.
  static bool get esProd => apiUrl.startsWith('https://');
}
