# Distribución privada de Matix (Android + iPhone)

Vigente desde el 10-dic-2026 (Plan sin servidor). Reemplaza a
`SETUP_DISTRIBUCION.md` (Firebase App Distribution, ya no se usa).

## Regla de oro

El repo es **público** y la app lleva la anon key de Supabase (sin login). Por
eso **ningún APK ni IPA puede quedar en un sitio público**: nada de releases de
GitHub, nada de `actions/upload-artifact` con el instalable, nada de buckets
públicos. Los logs de Actions también son públicos: nunca imprimir llaves.

## Actualizaciones por aire (Shorebird)

Desde el 10-dic-2026 la app trae el actualizador de Shorebird (app `Matix`,
`app/shorebird.yaml`; plan gratis Hobby, 5,000 instalaciones de patches al mes).
**Publicar es a propósito** (decisión de Gian, 10-dic-2026: "mejoremos mucho antes
de enviar"): un push a `main` corre solo el gate (analyze + tests) y no manda nada a
los teléfonos. Se publica a mano (Actions → workflow → Run workflow → `modo`) o con
un tag de versión: `git tag v1.1.0 && git push origin v1.1.0` (release completo).
Al publicar, el modo es:

- **patch** (lo normal): solo cambió código Dart o assets. Se publica un patch y
  la app lo baja sola al abrirse; se aplica la siguiente vez que se abre. No pasa
  por el bucket de APKs ni por TestFlight. Tarda lo que dura el job, sin el
  procesado de Apple.
- **release**: cambió algo nativo (`app/android`, `app/ios`, `app/third_party`,
  `pubspec.lock`, `shorebird.yaml`). Build completo: APK al bucket privado +
  TestFlight, y queda registrado como base para los patches siguientes.
- A mano se elige `modo` = release o patch; con tag `v*` siempre es release.

Si se agrega o cambia un plugin, el `pubspec.lock` cambia y va release. Un patch
con cambios nativos lo rechaza Shorebird solo (no se fuerza con
`--allow-native-diffs`). El secret `SHOREBIRD_TOKEN` es la clave de la cuenta de
servicio `matix-ci` (rol App Manager; vence en 1 año, dic-2027).

## Android

- El CI (`.github/workflows/release.yml`, job `build-and-publish`) construye el
  APK arm64 firmado con la llave estable y lo sube al bucket **privado** `apks`
  de Supabase Storage (`migración 0050`). Registra la versión en
  `app_versions` con `apk_objeto` (nombre del objeto, nunca una URL pública).
- La app ya instalada (Ajustes > Versión, y al abrir) lee `app_versions` con la
  anon key, y si hay un build mayor pide una **URL firmada de 6 horas** y abre
  el navegador para bajarla (`app/lib/features/autoupdate/`).
- **Primera instalación** (o si la app instalada es vieja y apuntaba al
  cerebro): se genera a mano una URL firmada de corta vida para el último
  objeto, con la service role desde la PC, y se le pasa a Gian por un canal
  privado. Nunca se pega en el repo ni en issues.
- La URL `.../object/public/apks/...` ya no existe (devuelve error).

### Bucket podado (11-dic-2026)

Con el OK de Gian se borraron a mano los 125 APKs viejos (~3.6 GB) del bucket
`apks`; queda solo `matix-242-d4affb4.apk` (el de la fila más nueva de
`app_versions` y base de Shorebird). Las filas viejas de `app_versions` siguen
ahí, apuntando a objetos que ya no existen. El paso "Prune APKs viejos" del CI
sigue **pausado**: cada release completo vuelve a sumar un APK (~50 MB) hasta
que se cree la variable de repo `PODAR_APKS=si`.

### Versión de Flutter del build

`app/android` está en AGP 9.1.1 / Gradle 9.3.1 / Kotlin 2.3.20 desde el
11-dic-2026 y compila con Flutter 3.44.1. El job `android-build-check` lo
comprueba en cada push que toque Android, sin publicar nada. También prueba
3.50.x, pero solo como aviso: 3.50 exige Kotlin 2.4.10, y con esa versión
`flutter_onnxruntime` 1.7.1 (wake word) no compila. Pasar a 3.50 significa
subir Kotlin y `flutter_onnxruntime` a 1.8.2 o más, y probar el wake word en
el teléfono.

Publicar sigue fijado a Flutter 3.44.1, el de la base de Shorebird
(1.0.0+242). **El próximo envío a los teléfonos tiene que ser un release
completo (modo `release`), no un patch.** La base 242 se compiló con AGP 8, y
un patch con el nativo recompilado en AGP 9 tiene diferencias nativas que
Shorebird rechaza. Si se lanza un patch, falla y no envía nada. Desde ese
release los patches vuelven a funcionar normalmente. En ese mismo release se
puede subir Flutter a 3.50.x en Android e iOS (ver comentarios de
`release.yml`).

## iPhone (TestFlight)

- Plataforma `app/ios/` con CocoaPods (SPM desactivado en `pubspec.yaml`),
  bundle id `dev.matix.matix`, iOS 16+, solo iPhone. Permisos: micrófono, voz,
  cámara, fotos, contactos y notificaciones (textos en `Info.plist`, macros de
  `permission_handler` en el `Podfile`). Push con `aps-environment` de
  producción.
- Lo solo-Android (wake word en segundo plano, lectura de pantalla, widgets,
  intents del dispositivo, autoupdate por APK) se esconde o se salta en iPhone
  con `esAndroid` (`app/lib/core/plataforma.dart`).
- Firebase iOS: la app iOS ya está registrada en el proyecto de Firebase. Su
  `GoogleService-Info.plist` **no va al repo** (está en `.gitignore`): el CI lo
  escribe desde el secret `GOOGLE_SERVICE_INFO_PLIST_B64`.
- Build y firma en la nube, sin Mac: job `ios-testflight` en GitHub Actions
  (macOS, gratis en repo público) con `codemagic-cli-tools`:
  registra el bundle id, activa Push, crea certificado de distribución y perfil
  App Store, construye el IPA y lo sube a App Store Connect. Los testers
  internos de TestFlight lo reciben tras el procesado de Apple. Si falta algún
  secret de Apple, el job se salta sin poner el CI en rojo.
- Se eligió GitHub Actions frente a Codemagic: gratis sin tope de minutos en
  repo público, mismos secrets y mismo gate que Android. Codemagic queda como
  plan B (500 min/mes gratis) si la firma en Actions diera problemas.

### Secrets de GitHub para iOS

| Secret | Qué es | Quién |
|---|---|---|
| `APP_STORE_CONNECT_ISSUER_ID` | Issuer ID de la API key | Gian (App Store Connect > Usuarios y acceso > Integraciones) |
| `APP_STORE_CONNECT_KEY_IDENTIFIER` | Key ID | Gian |
| `APP_STORE_CONNECT_PRIVATE_KEY` | contenido del `.p8` (rol Admin o App Manager) | Gian |
| `IOS_CERTIFICATE_PRIVATE_KEY` | llave RSA para el certificado de distribución | se genera en la PC y va solo al secret |
| `GOOGLE_SERVICE_INFO_PLIST_B64` | config de Firebase iOS en base64 | se baja de Firebase con la cuenta de servicio |

### Pasos de Gian (una vez)

1. Confirmar que su cuenta es del Apple Developer Program pagado.
2. Crear la API key de App Store Connect y cargar los 3 secrets de arriba.
3. Tras el primer run del CI (que registra el bundle id), crear la app en App
   Store Connect con el bundle id `dev.matix.matix`.
4. En TestFlight, añadirse a un grupo de testers internos e instalar la app
   TestFlight en el iPhone.
5. Para push en iPhone (más adelante): subir una llave APNs a Firebase.
