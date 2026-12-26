package dev.matix.matix

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Sonidos · los ambientes siguen con la pantalla apagada.
 *
 * Servicio en primer plano (tipo mediaPlayback) que existe SOLO mientras suena
 * un ambiente: así Android no cierra la app a mitad de la noche. El sonido lo
 * reproduce audioplayers en Flutter; este servicio solo mantiene viva la app y
 * muestra una notificación discreta con el tiempo que falta y Pausar / Apagar.
 *
 * Permisos: FOREGROUND_SERVICE y FOREGROUND_SERVICE_MEDIA_PLAYBACK, que ya
 * estaban (los usa la alarma de Sueño) y son normales: no le preguntan nada al
 * usuario. Si los avisos están apagados, el servicio corre igual y la
 * notificación no se ve. Canal propio "ambiente", de importancia baja (sin
 * sonido ni vibración); no toca los canales de avisos ni el de la alarma.
 *
 * La alarma gana: mientras suena, el servicio mira una vez por segundo si la
 * alarma de Sueño empezó (AlarmaService.sonando, solo lectura) y le avisa a
 * Flutter, que calla el ambiente. La alarma no pide foco de audio, así que
 * sin esta mirada el ambiente seguiría debajo de ella.
 */
object AmbienteCanal {
    private const val CANAL = "dev.matix.matix/ambiente"
    @Volatile private var canal: MethodChannel? = null

    fun registrar(ctx: Context, engine: FlutterEngine) {
        val app = ctx.applicationContext
        canal = MethodChannel(engine.dartExecutor.binaryMessenger, CANAL).also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "mostrar" -> {
                        val i = Intent(app, AmbienteService::class.java)
                            .setAction(AmbienteService.MOSTRAR)
                            .putExtra("titulo", call.argument<String>("titulo") ?: "Ambiente")
                            .putExtra("finMs", call.argument<Number>("finMs")?.toLong() ?: 0L)
                            .putExtra("enPausa", call.argument<Boolean>("enPausa") ?: false)
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                app.startForegroundService(i)
                            } else {
                                app.startService(i)
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            // Android no deja empezarlo desde segundo plano: el
                            // ambiente suena igual, solo sin el servicio.
                            DiagLog.log(app, "Ambiente: no pude empezar el servicio ($e)")
                            result.success(false)
                        }
                    }
                    "ocultar" -> {
                        app.stopService(Intent(app, AmbienteService::class.java))
                        result.success(true)
                    }
                    "alarmaSonando" -> result.success(AlarmaService.sonando)
                    else -> result.notImplemented()
                }
            }
        }
    }

    /** Del servicio a Flutter: "pausar", "seguir", "apagar" o "alarma". */
    fun avisar(que: String) {
        Handler(Looper.getMainLooper()).post {
            try {
                canal?.invokeMethod(que, null)
            } catch (_: Exception) {
            }
        }
    }
}

class AmbienteService : Service() {
    companion object {
        const val MOSTRAR = "dev.matix.matix.ambiente.MOSTRAR"
        const val PAUSAR = "dev.matix.matix.ambiente.PAUSAR"
        const val SEGUIR = "dev.matix.matix.ambiente.SEGUIR"
        const val APAGAR = "dev.matix.matix.ambiente.APAGAR"
        const val CANAL_NOTIF = "ambiente"
        const val NOTIF_ID = 7307
    }

    private val handler = Handler(Looper.getMainLooper())
    private var alarmaAvisada = false
    private val mirarAlarma = object : Runnable {
        override fun run() {
            if (AlarmaService.sonando && !alarmaAvisada) {
                alarmaAvisada = true
                AmbienteCanal.avisar("alarma")
            }
            handler.postDelayed(this, 1000)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            PAUSAR -> AmbienteCanal.avisar("pausar")
            SEGUIR -> AmbienteCanal.avisar("seguir")
            APAGAR -> AmbienteCanal.avisar("apagar")
            else -> {
                val titulo = intent?.getStringExtra("titulo") ?: "Ambiente"
                val finMs = intent?.getLongExtra("finMs", 0L) ?: 0L
                val enPausa = intent?.getBooleanExtra("enPausa", false) ?: false
                val n = notificacion(titulo, finMs, enPausa)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    startForeground(NOTIF_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
                } else {
                    startForeground(NOTIF_ID, n)
                }
                handler.removeCallbacks(mirarAlarma)
                handler.post(mirarAlarma)
            }
        }
        // Si Android lo cierra, no se reinicia solo: sin Flutter no hay sonido.
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        handler.removeCallbacks(mirarAlarma)
        super.onDestroy()
    }

    private fun accion(accion: String, codigo: Int): PendingIntent =
        PendingIntent.getService(
            this, codigo,
            Intent(this, AmbienteService::class.java).setAction(accion),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun notificacion(titulo: String, finMs: Long, enPausa: Boolean): Notification {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (nm.getNotificationChannel(CANAL_NOTIF) == null) {
            val c = NotificationChannel(CANAL_NOTIF, "Ambientes", NotificationManager.IMPORTANCE_LOW)
            c.description = "El ambiente que suena, con Pausar y Apagar."
            c.setSound(null, null)
            c.enableVibration(false)
            c.setShowBadge(false)
            nm.createNotificationChannel(c)
        }
        val abrir = packageManager.getLaunchIntentForPackage(packageName)?.let {
            PendingIntent.getActivity(this, 0, it, PendingIntent.FLAG_IMMUTABLE)
        }
        val b = Notification.Builder(this, CANAL_NOTIF)
            .setSmallIcon(R.drawable.ic_stat_matix)
            .setContentTitle(titulo)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setCategory(Notification.CATEGORY_TRANSPORT)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentIntent(abrir)
        if (enPausa) {
            b.setContentText("En pausa")
            b.addAction(Notification.Action.Builder(null, "Seguir", accion(SEGUIR, 2)).build())
        } else {
            b.setContentText("Se apaga solo")
            if (finMs > System.currentTimeMillis()) {
                // Cuenta regresiva que lleva Android: no hay que actualizarla.
                b.setShowWhen(true)
                b.setWhen(finMs)
                b.setUsesChronometer(true)
                b.setChronometerCountDown(true)
            }
            b.addAction(Notification.Action.Builder(null, "Pausar", accion(PAUSAR, 1)).build())
        }
        b.addAction(Notification.Action.Builder(null, "Apagar", accion(APAGAR, 3)).build())
        return b.build()
    }
}
