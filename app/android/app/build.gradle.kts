import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// google-services: aplicado SOLO si `google-services.json` está
// presente. Así un checkout fresco (sin Firebase configurado
// localmente) sigue compilando — útil para CI local debug y para
// onboarding del repo. El workflow de release siempre baja el
// archivo desde un secret antes de buildear, y todos los APK release
// quedan listos para App Distribution.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

// Keystore de release. Si existe `android/key.properties`, lo usamos
// para firmar la build de release con una llave estable. Sin él
// (clean checkout, dev local), caemos a la debug keystore para que
// `flutter run --release` siga funcionando.
//
// IMPORTANTE: cada APK que distribuimos por OTA tiene que ir firmado
// con LA MISMA llave. Si dos builds tienen firma distinta, Android
// rechaza la actualización en silencio (el instalador cierra sin
// mensaje). Antes (todos los builds del CI con la debug keystore
// efímera de la VM), ningún update OTA funcionaba.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
val hayKeystoreRelease = keystorePropertiesFile.exists()
if (hayKeystoreRelease) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    namespace = "dev.matix.matix"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Requerido por `flutter_local_notifications` para usar las APIs
        // de java.time en versiones de Android sin soporte nativo.
        isCoreLibraryDesugaringEnabled = true
    }


    defaultConfig {
        applicationId = "dev.matix.matix"
        // Health Connect (lectura opcional de sueño) pide minSdk 26 (Android 8).
        minSdk = maxOf(flutter.minSdkVersion, 26)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hayKeystoreRelease) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                // `storeFile` en key.properties es relativa a android/.
                storeFile = rootProject.file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                // Firmamos v1 (JAR) y v2, como los builds anteriores. El rechazo
                // del Honor ("el paquete no es válido") NO era por la firma: la
                // causa (confirmada: la 488 ya instaló) fue el
                // downgrade de versionCode, que AOSP reporta como
                // STATUS_FAILURE_INVALID. Ver .github/scripts/version_android.py.
                enableV1Signing = true
                enableV2Signing = true
            }
        }
    }

    buildTypes {
        release {
            // Si hay key.properties → firmamos con la llave estable
            // (caso CI release, que distribuye OTA).
            // Si no → debug keystore para que `flutter run --release`
            // local siga funcionando sin obligar al desarrollador a
            // generar una llave propia.
            signingConfig = if (hayKeystoreRelease) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            // El plugin de Flutter activa R8 (minify) en release por
            // defecto. Sumamos reglas propias: `google_mlkit_text_recognition`
            // referencia reconocedores de scripts que no empaquetamos, y sin
            // estas reglas R8 falla con "Missing class" (ver proguard-rules.pro).
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }

    // Comprimir las librerías nativas (.so) DENTRO del APK.
    //
    // AGP 8+ por defecto las guarda sin comprimir (`useLegacyPackaging=false`,
    // extractNativeLibs=false): más rápido de cargar, pero infla el APK. Con
    // el wake word, `libonnxruntime.so` (~18 MB) + ML Kit + Flutter dejaron el
    // APK arm64 en ~57 MB, por encima del tope de subida de Supabase Storage
    // del plan free (50 MB), y el publish del OTA fallaba con 413.
    //
    // Comprimiéndolas (DEFLATE) el APK baja muy por debajo de 50 MB. El costo
    // es que se extraen al instalar (algo más de disco/instalación), aceptable
    // para distribución por sideload. Mantiene el APK arm64 (sin cambiar de
    // ABI, así no hay downgrade de versionCode en el device ya instalado).
    packaging {
        jniLibs {
            useLegacyPackaging = true
            // `--target-platform android-arm64` solo filtra lo de Flutter: los
            // plugins (ML Kit, cámara) metían también sus .so de 32 bits y x86,
            // ~8 MB que ningún teléfono arm64 usa. Fuera las otras ABI.
            val abis = mapOf(
                "android-arm" to "armeabi-v7a", "android-arm64" to "arm64-v8a",
                "android-x64" to "x86_64", "android-x86" to "x86",
            )
            val pedidas = (findProperty("target-platform") as String?)
                ?.split(",")?.mapNotNull { abis[it.trim()] }.orEmpty()
            if (pedidas.isNotEmpty()) {
                excludes += abis.values.filter { it !in pedidas }.map { "lib/$it/**" }
            }
        }
    }
}

// KGP 2.x: `kotlinOptions` dentro de `android {}` ya no existe; el target
// de la JVM va en `compilerOptions` (igual a Java 17 de compileOptions).
kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

flutter {
    source = "../.."
}

dependencies {
    // Core library desugaring para `flutter_local_notifications`.
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")

    // AndroidX core para NotificationCompat (full-screen intent del wake word).
    implementation("androidx.core:core-ktx:1.13.1")

    // Sueño: lectura opcional de sesiones de sueño de Health Connect
    // (SaludSueno.kt). El permiso se pide desde una ComponentActivity propia.
    implementation("androidx.health.connect:connect-client:1.1.0")
    implementation("androidx.activity:activity-ktx:1.9.3")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.8.1")
}
