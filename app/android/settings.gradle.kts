pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.1.1" apply false
    // Kotlin 2.3.20 (el de la plantilla de Flutter 3.44.1): con 2.4.x
    // flutter_onnxruntime 1.7.1 no compila ("Check for instance is always
    // 'false'"); el arreglo está en 1.8.2+. Flutter 3.50 exige 2.4.10, así que
    // subir a 3.50 = subir Kotlin + flutter_onnxruntime y probar el wake word.
    id("org.jetbrains.kotlin.android") version "2.3.20" apply false
    // Google Services: lee `google-services.json` y configura
    // Firebase en compile-time. Lo declaramos acá con `apply false`
    // para que esté disponible en el classpath; el módulo `:app`
    // lo aplica donde hace falta.
    id("com.google.gms.google-services") version "4.4.4" apply false
}

include(":app")
