package dev.matix.matix

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Compartir-a-Matix (Capa 7): MainActivity recibe el intent ACTION_SEND
 * de texto/URL (declarado en el manifest) y se lo pasa a Flutter por un
 * MethodChannel. Dos casos:
 *
 *  - App CERRADA al compartir: el intent llega en `configureFlutterEngine`.
 *    Lo guardamos y Flutter lo pide con `getInitialSharedText` (se consume
 *    una sola vez).
 *  - App ABIERTA (singleTop): el intent llega en `onNewIntent`; lo
 *    empujamos a Flutter invocando `onSharedText`.
 *
 * Solo `text/plain`. Las URLs vienen como texto en EXTRA_TEXT.
 *
 * Permisos (`dev.matix.matix/permisos`): alarmas exactas y pantalla completa,
 * que usan los avisos y la alarma de Sueño.
 */
class MainActivity : FlutterActivity() {
    private val canalShare = "dev.matix.matix/share"
    private val canalPermisos = "dev.matix.matix/permisos"
    private var channelShare: MethodChannel? = null
    private var textoInicialCompartido: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Texto compartido que ARRANCÓ la app (compartir con la app cerrada).
        textoInicialCompartido = extraerTextoCompartido(intent)
        if (textoInicialCompartido != null) consumirIntent()

        // PDF compartido o abierto con Matix (se lee en el teléfono).
        LectorPdf.registrar(this, flutterEngine)
        if (LectorPdf.recibir(this, intent, appAbierta = false)) consumirIntent()

        // Sonidos · servicio mientras suena un ambiente (AmbienteSonando.kt).
        AmbienteCanal.registrar(this, flutterEngine)

        // Plata · captura automática por avisos (PlataNotificacionesService.kt).
        PlataCaptura.registrar(this, flutterEngine.dartExecutor.binaryMessenger)

        channelShare = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, canalShare).also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialSharedText" -> {
                        result.success(textoInicialCompartido)
                        textoInicialCompartido = null
                    }
                    else -> result.notImplemented()
                }
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, canalPermisos).setMethodCallHandler { call, result ->
            when (call.method) {
                // Full-screen intent: en Android 14+ hace falta el permiso
                // CONCEDIDO para que un aviso pueda abrir la pantalla completa.
                "puedeFullScreenIntent" -> result.success(puedeFullScreenIntent())
                "pedirFullScreenIntent" -> result.success(pedirFullScreenIntent())
                // Alarmas exactas (Android 12+): el plugin de notificaciones
                // expone un requestExactAlarmsPermission(), pero en Android
                // 13+ con USE_EXACT_ALARM declarado devuelve null y NO abre
                // ningún sheet. Abrimos la pantalla del sistema de verdad.
                "puedeAlarmasExactas" -> result.success(puedeAlarmasExactas())
                "pedirAlarmasExactas" -> result.success(pedirAlarmasExactas())
                else -> result.notImplemented()
            }
        }

        // Sueño: alarma de despertar nativa (setAlarmClock + pantalla completa).
        AlarmaCanal.registrar(this, flutterEngine)
        // Sueño: lectura opcional de Health Connect.
        SaludSueno.registrar(this, flutterEngine)
        SuenoRapido.registrar(this, flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val texto = extraerTextoCompartido(intent)
        if (texto != null) {
            channelShare?.invokeMethod("onSharedText", texto)
            consumirIntent()
        } else if (LectorPdf.recibir(this, intent, appAbierta = true)) {
            consumirIntent()
        }
    }

    /** ¿La app puede usar full-screen intents para auto-lanzar UI? Antes de
     * Android 14 (SDK 34) siempre sí; desde 14 requiere permiso especial. */
    private fun puedeFullScreenIntent(): Boolean {
        if (Build.VERSION.SDK_INT < 34) return true
        val nm = getSystemService(Context.NOTIFICATION_SERVICE)
            as android.app.NotificationManager
        return nm.canUseFullScreenIntent()
    }

    /** Abre los Ajustes del sistema para que el usuario conceda el full-screen
     * intent (Android 14+). Devuelve true si ya estaba concedido. */
    private fun pedirFullScreenIntent(): Boolean {
        if (puedeFullScreenIntent()) return true
        return try {
            startActivity(
                Intent(
                    Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                    Uri.parse("package:$packageName"),
                ),
            )
            true
        } catch (_: Exception) {
            false
        }
    }

    /** ¿Tenemos permiso de alarmas exactas? Android 12+ (API 31): consulta al
     * AlarmManager; en Android 13+ con `USE_EXACT_ALARM` declarado se concede
     * por defecto y devuelve true sin sheet. */
    private fun puedeAlarmasExactas(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        val am = getSystemService(Context.ALARM_SERVICE) as android.app.AlarmManager
        return am.canScheduleExactAlarms()
    }

    /** Abre la pantalla del sistema para conceder el permiso de alarmas exactas
     * (Android 12+). Antes intentábamos abrirlo con el plugin de notificaciones,
     * que en Android 13+ devuelve null sin abrir nada — en el Honor del user
     * resultaba en "el botón no hace nada". Acá lanzamos el intent OFICIAL del
     * SO: `Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM`. */
    private fun pedirAlarmasExactas(): Boolean {
        if (puedeAlarmasExactas()) return true
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        return try {
            startActivity(
                Intent(
                    Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                    Uri.parse("package:$packageName"),
                ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) },
            )
            true
        } catch (_: Exception) {
            // Algunos OEM esconden la pantalla concreta; caemos a "Apps > Matix
            // > Notificaciones" como red de seguridad.
            try {
                startActivity(
                    Intent(
                        Settings.ACTION_APP_NOTIFICATION_SETTINGS,
                    ).apply {
                        putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    },
                )
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    private fun consumirIntent() {
        val limpio = Intent(Intent.ACTION_MAIN)
        limpio.setPackage(packageName)
        setIntent(limpio)
    }

    private fun extraerTextoCompartido(intent: Intent?): String? {
        if (intent == null || intent.action != Intent.ACTION_SEND) return null
        val tipo = intent.type ?: return null
        if (!tipo.startsWith("text/")) return null
        val texto = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim()
        return if (texto.isNullOrEmpty()) null else texto
    }
}
