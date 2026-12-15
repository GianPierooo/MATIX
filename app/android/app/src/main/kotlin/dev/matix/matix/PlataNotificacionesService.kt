package dev.matix.matix

import android.app.Activity
import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.time.Instant
import java.util.concurrent.Executors

/**
 * Plata · captura automática por avisos (solo Android).
 *
 * Lee las notificaciones que el sistema le pasa y se queda SOLO con las de
 * Yape y las apps de bancos (lista blanca de paquetes) que además traigan un
 * monto en soles. Todo lo demás se descarta aquí, en el teléfono, sin salir
 * de él. A lo que pasa el filtro le borra los códigos de seguridad y lo manda
 * a `fin_capturas` en Supabase (anon key, como el resto de la app). El
 * parseo, el dedupe y la categoría los hace el trigger SQL (migración 0081).
 *
 * Si no hay internet, el aviso queda en una cola local y se reintenta con el
 * siguiente aviso o al reconectar el lector. Nunca loguea el contenido.
 */
class PlataNotificacionesService : NotificationListenerService() {
    override fun onListenerConnected() {
        PlataCaptura.vaciarCola(applicationContext)
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        try {
            PlataCaptura.procesar(applicationContext, sbn)
        } catch (_: Throwable) {
            // Un aviso raro nunca debe tumbar el lector.
        }
    }
}

object PlataCaptura {
    private const val PREFS = "matix_plata_captura"
    private const val CANAL = "dev.matix.matix/plata_captura"
    private const val MAX_COLA = 200

    /** Yape y las apps de bancos. Por prefijo: cada banco tiene varias apps. */
    private val PAQUETES = listOf(
        "com.bcp.innovacxion.yapeapp", // Yape
        "com.bcp.",                    // BCP
        "pe.com.interbank", "pe.interbank", "com.interbank", "pe.com.ibk", // Interbank y Plin
        "com.bbva",                    // BBVA
        "pe.com.scotiabank", "com.scotiabank", // Scotiabank
        "pe.sip", "com.sip", "pe.com.sip", // Sip
        "pe.agora", "com.agora", "com.intercorp", // agora
    )

    private val MONTO = Regex("""(S/\.?|PEN)\s*\d""", RegexOption.IGNORE_CASE)
    private val CODIGO = Regex(
        """((?:c[oó]d(?:igo)?\.?|clave|token|otp)[^0-9\n]{0,30})\d{3,}""",
        RegexOption.IGNORE_CASE,
    )
    private val hilo = Executors.newSingleThreadExecutor()
    private val candado = Any()

    private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun esBanco(paquete: String): Boolean = PAQUETES.any { paquete.startsWith(it) }

    fun procesar(ctx: Context, sbn: StatusBarNotification) {
        val p = prefs(ctx)
        if (!p.getBoolean("activo", false)) return
        if (!esBanco(sbn.packageName)) return
        val n = sbn.notification ?: return
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        val extras = n.extras ?: return
        val titulo = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val cuerpo = (extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
            ?: extras.getCharSequence(Notification.EXTRA_TEXT))?.toString() ?: ""
        if (!MONTO.containsMatchIn("$titulo\n$cuerpo")) return

        val texto = CODIGO.replace(cuerpo) { "${it.groupValues[1]}***" }.take(2000)
        val fila = JSONObject()
            .put("via", "notificacion")
            .put("origen_id", "${sbn.packageName}|${sbn.postTime}|${(titulo + texto).hashCode()}")
            .put("remitente", sbn.packageName)
            .put("asunto", CODIGO.replace(titulo) { "${it.groupValues[1]}***" }.take(300))
            .put("texto", texto)
            .put("recibido_en", Instant.ofEpochMilli(sbn.postTime).toString())
        synchronized(candado) {
            val cola = leerCola(ctx)
            cola.put(fila)
            while (cola.length() > MAX_COLA) cola.remove(0)
            p.edit()
                .putString("cola", cola.toString())
                .putLong("ultimo_aviso", System.currentTimeMillis())
                .apply()
        }
        vaciarCola(ctx)
    }

    private fun leerCola(ctx: Context): JSONArray =
        try { JSONArray(prefs(ctx).getString("cola", "[]")) } catch (_: Exception) { JSONArray() }

    /** Manda lo pendiente a Supabase. Lo que ya estaba se ignora allá. */
    fun vaciarCola(ctx: Context) {
        hilo.execute {
            val p = prefs(ctx)
            val url = p.getString("url", null)
            val clave = p.getString("clave", null)
            if (url.isNullOrBlank() || clave.isNullOrBlank()) return@execute
            val lote = synchronized(candado) { leerCola(ctx) }
            if (lote.length() == 0) return@execute
            val ok = try {
                val con = URL("$url/rest/v1/fin_capturas?on_conflict=via,origen_id")
                    .openConnection() as HttpURLConnection
                con.requestMethod = "POST"
                con.connectTimeout = 15000
                con.readTimeout = 15000
                con.doOutput = true
                con.setRequestProperty("apikey", clave)
                // Las claves nuevas (sb_publishable_…) no son JWT: solo apikey.
                if (!clave.startsWith("sb_")) con.setRequestProperty("Authorization", "Bearer $clave")
                con.setRequestProperty("Content-Type", "application/json")
                con.setRequestProperty("Prefer", "resolution=ignore-duplicates,return=minimal")
                con.outputStream.use { it.write(lote.toString().toByteArray()) }
                val codigo = con.responseCode
                con.disconnect()
                codigo in 200..299
            } catch (_: Exception) {
                false
            }
            synchronized(candado) {
                if (ok) {
                    // Quita lo enviado; deja lo que llegó mientras tanto.
                    val enviados = (0 until lote.length())
                        .map { lote.getJSONObject(it).getString("origen_id") }.toSet()
                    val actual = leerCola(ctx)
                    val resto = JSONArray()
                    for (i in 0 until actual.length()) {
                        val f = actual.getJSONObject(i)
                        if (f.getString("origen_id") !in enviados) resto.put(f)
                    }
                    p.edit().putString("cola", resto.toString())
                        .putLong("ultimo_envio", System.currentTimeMillis()).apply()
                } else {
                    p.edit().putLong("ultimo_error", System.currentTimeMillis()).apply()
                }
            }
        }
    }

    fun tieneAcceso(ctx: Context): Boolean {
        val activos = Settings.Secure.getString(ctx.contentResolver, "enabled_notification_listeners")
            ?: return false
        return activos.split(":").any {
            ComponentName.unflattenFromString(it)?.packageName == ctx.packageName
        }
    }

    private fun ignoraBateria(ctx: Context): Boolean {
        val pm = ctx.getSystemService(Context.POWER_SERVICE) as PowerManager
        return pm.isIgnoringBatteryOptimizations(ctx.packageName)
    }

    private fun abrir(act: Activity, intent: Intent): Boolean = try {
        act.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); true
    } catch (_: Exception) { false }

    /** Canal con Flutter: configurar, estado, abrirAcceso, pedirBateria. */
    fun registrar(act: Activity, messenger: BinaryMessenger) {
        MethodChannel(messenger, CANAL).setMethodCallHandler { call, result ->
            when (call.method) {
                "configurar" -> {
                    prefs(act).edit()
                        .putString("url", call.argument<String>("url"))
                        .putString("clave", call.argument<String>("clave"))
                        .putBoolean("activo", call.argument<Boolean>("activo") ?: false)
                        .apply()
                    vaciarCola(act.applicationContext)
                    result.success(true)
                }
                "estado" -> {
                    val p = prefs(act)
                    result.success(mapOf(
                        "acceso" to tieneAcceso(act),
                        "bateria" to ignoraBateria(act),
                        "activo" to p.getBoolean("activo", false),
                        "ultimoAviso" to p.getLong("ultimo_aviso", 0L),
                        "ultimoEnvio" to p.getLong("ultimo_envio", 0L),
                        "ultimoError" to p.getLong("ultimo_error", 0L),
                        "pendientes" to synchronized(candado) { leerCola(act).length() },
                    ))
                }
                "abrirAcceso" -> {
                    val detalle = if (Build.VERSION.SDK_INT >= 30) {
                        Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS).putExtra(
                            Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
                            ComponentName(act, PlataNotificacionesService::class.java).flattenToString(),
                        )
                    } else null
                    result.success(
                        (detalle != null && abrir(act, detalle)) ||
                            abrir(act, Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)),
                    )
                }
                "pedirBateria" -> {
                    if (ignoraBateria(act)) {
                        result.success(true)
                    } else {
                        val pedir = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
                            .setData(Uri.parse("package:${act.packageName}"))
                        if (!abrir(act, pedir)) {
                            abrir(act, Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                        }
                        result.success(false)
                    }
                }
                "reconectar" -> {
                    NotificationListenerService.requestRebind(
                        ComponentName(act, PlataNotificacionesService::class.java),
                    )
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }
}
