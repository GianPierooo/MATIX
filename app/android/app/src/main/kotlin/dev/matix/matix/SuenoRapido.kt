package dev.matix.matix

import android.app.Activity
import android.app.AppOpsManager
import android.app.StatusBarManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Process
import android.provider.Settings
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.util.Log
import android.widget.Toast
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Marcar el sueño en un toque, sin abrir Matix (sesión SUEÑO):
 *
 *  - [SuenoTileService]: botón "Dormir" del panel de ajustes rápidos (bajas la
 *    cortina, un toque). Alterna "Me voy a dormir" / "Ya estoy despierto".
 *  - [AtajoSuenoActivity]: atajos al mantener presionado el ícono
 *    (res/xml/atajos.xml).
 *
 * No hay lógica propia: los dos escriben en la MISMA cola local que el widget
 * Sueño ([AccionWidgetReceiver], sesión WIDGETS) con la hora real del toque.
 * Dart la sube con `registrarMeVoyADormir` / `registrarDespierto`, que primero
 * cancelan los avisos de rutina de esa noche (sin red) y luego guardan.
 */
object SuenoRapido {
    private const val TAG = "SuenoRapido"
    private const val HORA = 3_600_000L

    /** Acostado sin despertar, con la foto de Dart y lo que sigue en cola. */
    fun acostadoDesde(ctx: Context): Long {
        val p = WidgetsMatix.datos(ctx)
        var acostado = WidgetsMatix.n(p, "sueno_acostado_ms")
        var despertado = WidgetsMatix.n(p, "sueno_despertado_ms")
        for (a in WidgetsMatix.cola(p)) {
            when (a.optString("t")) {
                "dormir" -> { acostado = a.optLong("en"); despertado = 0 }
                "despierto" -> despertado = a.optLong("en")
            }
        }
        if (despertado in 1 until acostado) despertado = 0
        val ahora = System.currentTimeMillis()
        // Lo mismo que el widget: una noche abierta de hace más de 16 h ya no
        // cuenta como "durmiendo".
        if (acostado <= 0 || despertado > 0 || ahora - acostado > HORA * 16) return 0
        return acostado
    }

    /** Encola la acción como si fuera el botón del widget. */
    fun marcar(ctx: Context, tipo: String) {
        try {
            AccionWidgetReceiver().onReceive(
                ctx,
                Intent(ctx, AccionWidgetReceiver::class.java)
                    .setAction(WidgetsMatix.ACCION)
                    .putExtra("t", tipo)
                    .putExtra("a", ""),
            )
        } catch (e: Exception) {
            Log.w(TAG, "No pude encolar $tipo: ${e.message}")
        }
    }

    fun aviso(ctx: Context, tipo: String) {
        val hora = WidgetsMatix.hora(System.currentTimeMillis())
        val texto = if (tipo == "dormir") {
            "Listo, que descanses. Anotado a las $hora"
        } else {
            "Buenos días. Te despertaste a las $hora"
        }
        Toast.makeText(ctx.applicationContext, texto, Toast.LENGTH_SHORT).show()
    }

    /** Canal `dev.matix.matix/sueno_rapido`: ofrecer el botón del panel. */
    fun registrar(activity: Activity, engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "dev.matix.matix/sueno_rapido")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "puedePedirFicha" -> result.success(Build.VERSION.SDK_INT >= 33)
                    "pedirFicha" -> pedirFicha(activity, result)
                    "usoPermiso" -> result.success(tienePermisoUso(activity))
                    "abrirPermisoUso" -> {
                        abrirPermisoUso(activity)
                        result.success(true)
                    }
                    "usos" -> {
                        val desde = (call.argument<Number>("desde"))?.toLong() ?: 0L
                        val hasta = (call.argument<Number>("hasta"))?.toLong() ?: 0L
                        result.success(usos(activity, desde, hasta))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // ── Uso del teléfono (estimar a qué hora te dormiste) ─────────────────

    fun tienePermisoUso(ctx: Context): Boolean = try {
        val ops = ctx.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val modo = if (Build.VERSION.SDK_INT >= 29) {
            ops.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), ctx.packageName)
        } else {
            @Suppress("DEPRECATION")
            ops.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), ctx.packageName)
        }
        modo == AppOpsManager.MODE_ALLOWED
    } catch (_: Exception) {
        false
    }

    private fun abrirPermisoUso(activity: Activity) {
        val directo = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)
            .setData(Uri.parse("package:${activity.packageName}"))
        try {
            activity.startActivity(directo)
        } catch (_: Exception) {
            // Algunas capas (MagicOS) no aceptan el paquete: la lista general.
            try {
                activity.startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
            } catch (e: Exception) {
                Log.w(TAG, "No pude abrir Acceso al uso: ${e.message}")
            }
        }
    }

    /**
     * Ratos usando el teléfono entre [desde] y [hasta] (ms), como pares
     * [inicio, fin]. Un rato empieza cuando una app pasa al frente y termina
     * cuando la pantalla se apaga o se bloquea. Solo horas: nunca qué apps.
     */
    fun usos(ctx: Context, desde: Long, hasta: Long): List<List<Long>> {
        // Antes de Android 9 no hay eventos de pantalla apagada: no se adivina.
        if (Build.VERSION.SDK_INT < 28 || hasta <= desde || !tienePermisoUso(ctx)) return emptyList()
        val lista = mutableListOf<List<Long>>()
        try {
            val usm = ctx.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
            val eventos = usm.queryEvents(desde, hasta)
            val e = UsageEvents.Event()
            var inicio = -1L
            while (eventos.hasNextEvent()) {
                eventos.getNextEvent(e)
                when (e.eventType) {
                    // ACTIVITY_RESUMED (antes MOVE_TO_FOREGROUND).
                    1 -> if (inicio < 0) inicio = e.timeStamp
                    // SCREEN_NON_INTERACTIVE (16) y KEYGUARD_SHOWN (17), API 28+.
                    16, 17 -> if (inicio >= 0) {
                        lista.add(listOf(inicio, e.timeStamp))
                        inicio = -1L
                    }
                }
            }
            if (inicio >= 0) lista.add(listOf(inicio, hasta))
        } catch (e: Exception) {
            Log.w(TAG, "No pude leer el uso: ${e.message}")
        }
        return lista
    }

    /** Android 13+: el diálogo del sistema "Agregar a ajustes rápidos". */
    private fun pedirFicha(activity: Activity, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33) {
            result.success("no_soportado")
            return
        }
        try {
            val sbm = activity.getSystemService(StatusBarManager::class.java)
            sbm.requestAddTileService(
                ComponentName(activity, SuenoTileService::class.java),
                "Dormir",
                Icon.createWithResource(activity, R.drawable.ic_tile_sueno),
                activity.mainExecutor,
            ) { r ->
                result.success(
                    when (r) {
                        StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED -> "agregada"
                        StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED -> "ya_estaba"
                        StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_NOT_ADDED -> "no"
                        else -> "error"
                    },
                )
            }
        } catch (e: Exception) {
            Log.w(TAG, "No pude pedir la ficha: ${e.message}")
            result.success("error")
        }
    }
}

/** Botón "Dormir" del panel de ajustes rápidos. */
class SuenoTileService : TileService() {

    override fun onStartListening() {
        super.onStartListening()
        pintar()
    }

    override fun onClick() {
        super.onClick()
        val tipo = if (SuenoRapido.acostadoDesde(this) > 0) "despierto" else "dormir"
        SuenoRapido.marcar(this, tipo)
        SuenoRapido.aviso(this, tipo)
        pintar()
    }

    private fun pintar() {
        val t = qsTile ?: return
        val desde = SuenoRapido.acostadoDesde(this)
        t.icon = Icon.createWithResource(this, R.drawable.ic_tile_sueno)
        if (desde > 0) {
            t.label = "Durmiendo"
            t.state = Tile.STATE_ACTIVE
            t.contentDescription = "Durmiendo desde las ${WidgetsMatix.hora(desde)}. Toca al despertar."
            if (Build.VERSION.SDK_INT >= 29) t.subtitle = "desde las ${WidgetsMatix.hora(desde)}"
        } else {
            t.label = "Dormir"
            t.state = Tile.STATE_INACTIVE
            t.contentDescription = "Me voy a dormir"
            if (Build.VERSION.SDK_INT >= 29) t.subtitle = "Me voy a dormir"
        }
        t.updateTile()
    }
}

/**
 * Atajo del ícono: encola y se cierra al toque (tema transparente, sin
 * historial). No abre Matix.
 */
class AtajoSuenoActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val tipo = when (intent?.action) {
            ACCION_DORMIR -> "dormir"
            ACCION_DESPIERTO -> "despierto"
            else -> null
        }
        if (tipo != null) {
            SuenoRapido.marcar(this, tipo)
            SuenoRapido.aviso(this, tipo)
        }
        finish()
    }

    companion object {
        const val ACCION_DORMIR = "dev.matix.matix.ATAJO_DORMIR"
        const val ACCION_DESPIERTO = "dev.matix.matix.ATAJO_DESPIERTO"
    }
}
