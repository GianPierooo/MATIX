package dev.matix.matix

import android.app.Activity
import android.app.AlarmManager
import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.graphics.Typeface
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.AlarmClock
import android.provider.Settings
import android.util.TypedValue
import android.view.Gravity
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.lang.ref.WeakReference
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * Alarma de despertar de Sueño (sesión SUEÑO).
 *
 * - Se programa con `AlarmManager.setAlarmClock`: exacta, sobrevive a Doze y
 *   el sistema la muestra como "próxima alarma".
 * - Al sonar, [AlarmaReceiver] arranca [AlarmaService] (servicio en primer
 *   plano, permitido porque lo dispara una alarma exacta), que reproduce el
 *   tono de alarma del teléfono por el canal de ALARMA (suena aunque el
 *   teléfono esté en silencio) y publica una notificación con pantalla
 *   completa hacia [AlarmaActivity].
 * - "Ya estoy despierto" detiene todo en un toque. "5 min más" reprograma
 *   a +5 min, con tope (2 veces por defecto).
 * - Lo que el usuario tocó queda como evento en SharedPreferences y Flutter
 *   lo consume al volver (`eventos`) para registrar la hora real en Supabase.
 * - Tras reiniciar, cambiar la hora o actualizar la app, [AlarmaReinicioReceiver]
 *   reprograma desde lo guardado.
 */
object AlarmaStore {
    private const val PREFS = "matix_alarma_sueno"
    const val ID_POSPUESTA = 99

    private fun p(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun guardarAlarmas(ctx: Context, alarmas: JSONArray) =
        p(ctx).edit().putString("alarmas", alarmas.toString()).apply()

    fun alarmas(ctx: Context): JSONArray =
        try { JSONArray(p(ctx).getString("alarmas", "[]")) } catch (_: Exception) { JSONArray() }

    fun titulo(ctx: Context): String =
        p(ctx).getString("titulo", null) ?: "Ya tienes que levantarte"

    fun guardarConfig(ctx: Context, titulo: String, posponerMax: Int, posponerMin: Int) =
        p(ctx).edit()
            .putString("titulo", titulo)
            .putInt("posponer_max", posponerMax)
            .putInt("posponer_min", posponerMin)
            .apply()

    fun posponerMax(ctx: Context) = p(ctx).getInt("posponer_max", 2)
    fun posponerMin(ctx: Context) = p(ctx).getInt("posponer_min", 5)

    fun pospuso(ctx: Context) = p(ctx).getInt("pospuso", 0)
    fun ponerPospuso(ctx: Context, n: Int) = p(ctx).edit().putInt("pospuso", n).apply()

    fun pospuestaEn(ctx: Context) = p(ctx).getLong("pospuesta_en", 0L)
    fun ponerPospuestaEn(ctx: Context, en: Long) =
        p(ctx).edit().putLong("pospuesta_en", en).apply()

    @Synchronized
    fun agregarEvento(ctx: Context, tipo: String, en: Long = System.currentTimeMillis()) {
        val arr = try { JSONArray(p(ctx).getString("eventos", "[]")) } catch (_: Exception) { JSONArray() }
        arr.put(JSONObject().put("tipo", tipo).put("en", en))
        // Nunca más de 30 pendientes (si Flutter no abre en días).
        while (arr.length() > 30) arr.remove(0)
        p(ctx).edit().putString("eventos", arr.toString()).apply()
    }

    @Synchronized
    fun consumirEventos(ctx: Context): List<Map<String, Any>> {
        val arr = try { JSONArray(p(ctx).getString("eventos", "[]")) } catch (_: Exception) { JSONArray() }
        p(ctx).edit().putString("eventos", "[]").apply()
        return (0 until arr.length()).map {
            val o = arr.getJSONObject(it)
            mapOf("tipo" to o.optString("tipo"), "en" to o.optLong("en"))
        }
    }
}

object AlarmaProgramador {
    const val ACCION_SUENA = "dev.matix.matix.ALARMA_SUENA"

    private fun disparo(ctx: Context, id: Int): PendingIntent =
        PendingIntent.getBroadcast(
            ctx,
            7000 + id,
            Intent(ctx, AlarmaReceiver::class.java).setAction(ACCION_SUENA).putExtra("id", id),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun mostrar(ctx: Context): PendingIntent =
        PendingIntent.getActivity(
            ctx,
            7999,
            Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    fun puedeExactas(ctx: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        return am.canScheduleExactAlarms()
    }

    private fun programarUna(ctx: Context, id: Int, en: Long): Boolean {
        if (en <= System.currentTimeMillis()) return false
        if (!puedeExactas(ctx)) return false
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        return try {
            am.setAlarmClock(AlarmManager.AlarmClockInfo(en, mostrar(ctx)), disparo(ctx, id))
            true
        } catch (e: SecurityException) {
            DiagLog.log(ctx, "Alarma: sin permiso de alarmas exactas ($e)")
            false
        }
    }

    fun cancelarTodas(ctx: Context) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val arr = AlarmaStore.alarmas(ctx)
        for (i in 0 until arr.length()) {
            am.cancel(disparo(ctx, arr.getJSONObject(i).optInt("id")))
        }
        am.cancel(disparo(ctx, AlarmaStore.ID_POSPUESTA))
        AlarmaStore.ponerPospuestaEn(ctx, 0L)
    }

    /** Reemplaza todas las alarmas. Devuelve cuántas quedaron programadas. */
    fun programar(ctx: Context, nuevas: JSONArray): Int {
        cancelarTodas(ctx)
        AlarmaStore.guardarAlarmas(ctx, nuevas)
        return reprogramar(ctx)
    }

    /** Vuelve a entregar al sistema lo guardado (tras reinicio, etc.). */
    fun reprogramar(ctx: Context): Int {
        var n = 0
        val arr = AlarmaStore.alarmas(ctx)
        for (i in 0 until arr.length()) {
            val o = arr.getJSONObject(i)
            if (programarUna(ctx, o.optInt("id"), o.optLong("en"))) n++
        }
        val pospuesta = AlarmaStore.pospuestaEn(ctx)
        if (pospuesta > System.currentTimeMillis()) {
            programarUna(ctx, AlarmaStore.ID_POSPUESTA, pospuesta)
        }
        return n
    }

    fun posponer(ctx: Context, minutos: Int) {
        val en = System.currentTimeMillis() + minutos * 60_000L
        AlarmaStore.ponerPospuestaEn(ctx, en)
        programarUna(ctx, AlarmaStore.ID_POSPUESTA, en)
    }

    fun cancelarPospuesta(ctx: Context) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        am.cancel(disparo(ctx, AlarmaStore.ID_POSPUESTA))
        AlarmaStore.ponerPospuestaEn(ctx, 0L)
    }
}

class AlarmaReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        if (intent.action != AlarmaProgramador.ACCION_SUENA) return
        val id = intent.getIntExtra("id", 0)
        // Una alarma nueva (no la pospuesta) reinicia el contador de "5 min más".
        if (id != AlarmaStore.ID_POSPUESTA) AlarmaStore.ponerPospuso(ctx, 0)
        else AlarmaStore.ponerPospuestaEn(ctx, 0L)
        AlarmaStore.agregarEvento(ctx, "sono")
        val s = Intent(ctx, AlarmaService::class.java).setAction(AlarmaService.ACCION_SONAR)
        try {
            ContextCompat.startForegroundService(ctx, s)
        } catch (e: Exception) {
            DiagLog.log(ctx, "Alarma: no pude arrancar el servicio ($e)")
        }
    }
}

class AlarmaReinicioReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        AlarmaProgramador.reprogramar(ctx)
    }
}

class AlarmaService : Service() {
    companion object {
        const val ACCION_SONAR = "dev.matix.matix.ALARMA_SONAR"
        const val ACCION_DESPIERTO = "dev.matix.matix.ALARMA_DESPIERTO"
        const val ACCION_POSPONER = "dev.matix.matix.ALARMA_POSPONER"
        const val CANAL = "matix_alarma"
        const val NOTIF_ID = 47_001
        private const val MAX_SONANDO_MS = 10 * 60_000L

        @Volatile var sonando = false
            private set

        fun intent(ctx: Context, accion: String) =
            Intent(ctx, AlarmaService::class.java).setAction(accion)
    }

    private var reproductor: MediaPlayer? = null
    private var wake: PowerManager.WakeLock? = null
    private val handler = Handler(Looper.getMainLooper())
    private val cortar = Runnable { terminar() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACCION_DESPIERTO -> {
                AlarmaStore.agregarEvento(this, "despierto")
                AlarmaProgramador.cancelarPospuesta(this)
                terminar()
            }
            ACCION_POSPONER -> {
                val n = AlarmaStore.pospuso(this)
                if (n < AlarmaStore.posponerMax(this)) {
                    AlarmaStore.ponerPospuso(this, n + 1)
                    AlarmaStore.agregarEvento(this, "pospuso")
                    AlarmaProgramador.posponer(this, AlarmaStore.posponerMin(this))
                    terminar()
                }
            }
            else -> sonar()
        }
        return START_NOT_STICKY
    }

    private fun sonar() {
        crearCanal(this)
        val n = notificacion()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIF_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        } else {
            startForeground(NOTIF_ID, n)
        }
        sonando = true
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        wake = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "matix:alarma").also {
            it.acquire(MAX_SONANDO_MS + 5_000L)
        }
        tocarSonido()
        vibrar()
        // Si no hay pantalla completa (permiso apagado), al menos se abre la
        // pantalla de alarma cuando el teléfono está desbloqueado.
        handler.removeCallbacks(cortar)
        handler.postDelayed(cortar, MAX_SONANDO_MS)
    }

    private fun tocarSonido() {
        detenerSonido()
        val uri: Uri? = RingtoneManager.getActualDefaultRingtoneUri(this, RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
        if (uri == null) return
        try {
            reproductor = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
                setDataSource(this@AlarmaService, uri)
                isLooping = true
                prepare()
                start()
            }
        } catch (e: Exception) {
            DiagLog.log(this@AlarmaService, "Alarma: no pude reproducir el tono ($e)")
        }
    }

    @Suppress("DEPRECATION")
    private fun vibrar() {
        val v: Vibrator? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
        } else {
            getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
        v ?: return
        val patron = longArrayOf(0, 800, 600)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            v.vibrate(VibrationEffect.createWaveform(patron, 0))
        } else {
            v.vibrate(patron, 0)
        }
    }

    @Suppress("DEPRECATION")
    private fun detenerVibracion() {
        val v: Vibrator? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
        } else {
            getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
        v?.cancel()
    }

    private fun detenerSonido() {
        try {
            reproductor?.stop()
        } catch (_: Exception) {
        }
        reproductor?.release()
        reproductor = null
    }

    private fun terminar() {
        handler.removeCallbacks(cortar)
        detenerSonido()
        detenerVibracion()
        sonando = false
        try { wake?.release() } catch (_: Exception) {}
        wake = null
        AlarmaActivity.cerrar()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    override fun onDestroy() {
        handler.removeCallbacks(cortar)
        detenerSonido()
        detenerVibracion()
        sonando = false
        try { wake?.release() } catch (_: Exception) {}
        super.onDestroy()
    }

    private fun notificacion(): Notification {
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val pantalla = PendingIntent.getActivity(
            this, 7101,
            Intent(this, AlarmaActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_USER_ACTION),
            flags,
        )
        val despierto = PendingIntent.getService(this, 7102, intent(this, ACCION_DESPIERTO), flags)
        val b = NotificationCompat.Builder(this, CANAL)
            .setSmallIcon(R.drawable.ic_stat_matix)
            .setColor(0xFF7C3AED.toInt())
            .setContentTitle(AlarmaStore.titulo(this))
            .setContentText(horaAhora())
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .setContentIntent(pantalla)
            .setFullScreenIntent(pantalla, true)
            .addAction(0, "Ya estoy despierto", despierto)
        val n = AlarmaStore.pospuso(this)
        val max = AlarmaStore.posponerMax(this)
        if (n < max) {
            val posponer = PendingIntent.getService(this, 7103, intent(this, ACCION_POSPONER), flags)
            b.addAction(0, "${AlarmaStore.posponerMin(this)} min más", posponer)
        }
        return b.build()
    }

    private fun horaAhora(): String {
        val f = SimpleDateFormat("h:mm a", Locale("es", "PE"))
        f.timeZone = TimeZone.getTimeZone("America/Lima")
        return f.format(Date())
    }
}

fun crearCanal(ctx: Context) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
    val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    if (nm.getNotificationChannel(AlarmaService.CANAL) != null) return
    val c = NotificationChannel(AlarmaService.CANAL, "Alarma de despertar", NotificationManager.IMPORTANCE_HIGH)
    c.description = "La alarma de Sueño. Suena aunque el teléfono esté en silencio."
    // El sonido lo pone el servicio por el canal de alarma.
    c.setSound(null, null)
    c.enableVibration(false)
    c.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
    c.setBypassDnd(true)
    nm.createNotificationChannel(c)
}

/** Pantalla de alarma sobre la pantalla de bloqueo. Dos botones, sin Flutter. */
class AlarmaActivity : Activity() {
    companion object {
        private var actual: WeakReference<AlarmaActivity>? = null
        fun cerrar() {
            actual?.get()?.finish()
            actual = null
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        actual = WeakReference(this)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
            (getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager)
                ?.requestDismissKeyguard(this, null)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD,
            )
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (!AlarmaService.sonando) {
            finish()
            return
        }
        setContentView(construir())
    }

    override fun onDestroy() {
        if (actual?.get() === this) actual = null
        super.onDestroy()
    }

    private fun dp(v: Int) =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), resources.displayMetrics).toInt()

    private fun construir(): LinearLayout {
        val raiz = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            // Boceto "Despertar" (lienzo fila 7): amanecer ámbar.
            background = android.graphics.drawable.GradientDrawable(
                android.graphics.drawable.GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(
                    Color.parseColor("#FDE68A"),
                    Color.parseColor("#F59E0B"),
                    Color.parseColor("#B45309"),
                ),
            )
            setPadding(dp(28), dp(48), dp(28), dp(48))
        }
        val f = SimpleDateFormat("h:mm", Locale("es", "PE"))
        f.timeZone = TimeZone.getTimeZone("America/Lima")
        raiz.addView(TextView(this).apply {
            text = "Alarma de Matix"
            setTextColor(Color.parseColor("#141722"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            gravity = Gravity.CENTER
        })
        raiz.addView(TextView(this).apply {
            text = f.format(Date())
            setTextColor(Color.parseColor("#141722"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 72f)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
        })
        raiz.addView(TextView(this).apply {
            text = AlarmaStore.titulo(this@AlarmaActivity)
            setTextColor(Color.parseColor("#141722"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 22f)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setPadding(0, dp(8), 0, dp(4))
        })
        raiz.addView(TextView(this).apply {
            text = "Toca una vez y dejo de sonar."
            setTextColor(Color.parseColor("#3A2A0A"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, dp(48))
        })
        raiz.addView(Button(this).apply {
            text = "Ya estoy despierto"
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 22f)
            setTextColor(Color.WHITE)
            background = android.graphics.drawable.GradientDrawable().apply {
                setColor(Color.parseColor("#141722"))
                cornerRadius = dp(20).toFloat()
            }
            isAllCaps = false
            minHeight = dp(72)
            setOnClickListener {
                startService(AlarmaService.intent(this@AlarmaActivity, AlarmaService.ACCION_DESPIERTO))
                finish()
            }
        }, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))
        val usadas = AlarmaStore.pospuso(this)
        val max = AlarmaStore.posponerMax(this)
        if (usadas < max) {
            val quedan = max - usadas
            raiz.addView(Button(this).apply {
                text = "${AlarmaStore.posponerMin(this@AlarmaActivity)} min más (te queda${if (quedan == 1) "" else "n"} $quedan)"
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
                setTextColor(Color.parseColor("#141722"))
                setBackgroundColor(Color.TRANSPARENT)
                isAllCaps = false
                setOnClickListener {
                    startService(AlarmaService.intent(this@AlarmaActivity, AlarmaService.ACCION_POSPONER))
                    finish()
                }
            }, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT).apply {
                topMargin = dp(16)
            })
        }
        return raiz
    }

    @Deprecated("Atrás no apaga la alarma: hay que tocar un botón.")
    override fun onBackPressed() {
        // A propósito: no se cierra con Atrás para que no se apague sin querer.
    }
}

/** Puente con Flutter: `dev.matix.matix/alarma`. */
object AlarmaCanal {
    fun registrar(act: Activity, engine: FlutterEngine) {
        val ctx = act.applicationContext
        MethodChannel(engine.dartExecutor.binaryMessenger, "dev.matix.matix/alarma")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "programar" -> {
                            val lista = call.argument<List<Map<String, Any>>>("alarmas") ?: emptyList()
                            AlarmaStore.guardarConfig(
                                ctx,
                                call.argument<String>("titulo") ?: "Ya tienes que levantarte",
                                call.argument<Int>("posponerMax") ?: 2,
                                call.argument<Int>("posponerMin") ?: 5,
                            )
                            val arr = JSONArray()
                            for (m in lista) {
                                arr.put(
                                    JSONObject()
                                        .put("id", (m["id"] as Number).toInt())
                                        .put("en", (m["en"] as Number).toLong()),
                                )
                            }
                            result.success(AlarmaProgramador.programar(ctx, arr))
                        }
                        "cancelar" -> {
                            AlarmaProgramador.cancelarTodas(ctx)
                            AlarmaStore.guardarAlarmas(ctx, JSONArray())
                            result.success(true)
                        }
                        "estado" -> {
                            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                            val pantalla = if (Build.VERSION.SDK_INT >= 34) nm.canUseFullScreenIntent() else true
                            result.success(
                                mapOf(
                                    "plataforma" to "android",
                                    "soportada" to true,
                                    "autorizada" to AlarmaProgramador.puedeExactas(ctx),
                                    "pantallaCompleta" to pantalla,
                                    "notificaciones" to nm.areNotificationsEnabled(),
                                    "sonando" to AlarmaService.sonando,
                                ),
                            )
                        }
                        "pedirPermiso", "abrirAjustesExactas" -> {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                                !AlarmaProgramador.puedeExactas(ctx)
                            ) {
                                act.startActivity(
                                    Intent(
                                        Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                                        Uri.parse("package:${ctx.packageName}"),
                                    ),
                                )
                            }
                            result.success(AlarmaProgramador.puedeExactas(ctx))
                        }
                        "abrirAjustesPantallaCompleta" -> {
                            if (Build.VERSION.SDK_INT >= 34) {
                                act.startActivity(
                                    Intent(
                                        Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                                        Uri.parse("package:${ctx.packageName}"),
                                    ),
                                )
                            }
                            result.success(true)
                        }
                        "eventos" -> result.success(AlarmaStore.consumirEventos(ctx))
                        "detener" -> {
                            if (AlarmaService.sonando) {
                                ctx.startService(AlarmaService.intent(ctx, AlarmaService.ACCION_DESPIERTO))
                            }
                            result.success(true)
                        }
                        "crearEnReloj" -> {
                            val i = Intent(AlarmClock.ACTION_SET_ALARM)
                                .putExtra(AlarmClock.EXTRA_HOUR, call.argument<Int>("hora") ?: 6)
                                .putExtra(AlarmClock.EXTRA_MINUTES, call.argument<Int>("minuto") ?: 0)
                                .putExtra(AlarmClock.EXTRA_MESSAGE, call.argument<String>("mensaje") ?: "Matix")
                            val dias = call.argument<List<Int>>("dias")
                            if (!dias.isNullOrEmpty()) i.putExtra(AlarmClock.EXTRA_DAYS, ArrayList(dias))
                            if (i.resolveActivity(act.packageManager) != null) {
                                act.startActivity(i)
                                result.success(true)
                            } else {
                                result.success(false)
                            }
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("alarma", e.message, null)
                }
            }
    }
}
