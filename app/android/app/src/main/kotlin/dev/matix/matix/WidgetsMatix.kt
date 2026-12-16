package dev.matix.matix

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundReceiver
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlin.random.Random

/**
 * Lo común de los widgets de inicio de Matix (docs/Widgets.md).
 *
 * Reglas:
 *  - El nativo solo pinta la "foto" que deja Dart (`publicarWidgets`) en el
 *    almacenamiento de `home_widget`. Sin lógica de negocio aquí.
 *  - Un botón de acción (Hecho, Ya pagué, +1 vaso, Me voy a dormir...) escribe
 *    PRIMERO en la cola local ([AccionWidgetReceiver]) y repinta al instante con
 *    la acción aplicada ([pendientes]); Dart la sube a Supabase después (en
 *    segundo plano, al abrir la app o con WorkManager cuando hay red). Así el
 *    toque nunca se pierde aunque MagicOS mate el proceso o no haya red.
 */
object WidgetsMatix {
    const val ACCION = "dev.matix.matix.WIDGET_ACCION"
    private const val TAG = "WidgetsMatix"
    private val LIMA: ZoneId = ZoneId.of("America/Lima")
    private val HHMM: DateTimeFormatter = DateTimeFormatter.ofPattern("HH:mm")

    /** Todos los widgets de Matix (para repintarlos juntos). */
    private val proveedores: List<Class<*>> = listOf(
        AnotarWidgetProvider::class.java,
        HoyWidgetProvider::class.java,
        ProximoWidgetProvider::class.java,
        PlataWidgetProvider::class.java,
        SuenoWidgetProvider::class.java,
        AguaWidgetProvider::class.java,
        MetaWidgetProvider::class.java,
        PreguntaWidgetProvider::class.java,
    )

    fun datos(ctx: Context): SharedPreferences = HomeWidgetPlugin.getData(ctx)

    /** Texto guardado por Dart (siempre String). */
    fun s(p: SharedPreferences, k: String, def: String = ""): String = try {
        p.getString(k, def) ?: def
    } catch (_: ClassCastException) {
        def
    }

    fun n(p: SharedPreferences, k: String): Long = s(p, k).toLongOrNull() ?: 0L

    // ── Cola ────────────────────────────────────────────────────────────

    /** Lo tocado que aún no sube, en orden. */
    fun cola(p: SharedPreferences): List<JSONObject> = try {
        val a = JSONArray(s(p, "cola", "[]"))
        (0 until a.length()).mapNotNull { a.optJSONObject(it) }
    } catch (_: Exception) {
        emptyList()
    }

    /** Acciones pendientes de un tipo (para pintarlas ya aplicadas). */
    fun pendientes(p: SharedPreferences, tipo: String): List<JSONObject> =
        cola(p).filter { it.optString("t") == tipo }

    fun pendiente(p: SharedPreferences, tipo: String, arg: String): Boolean =
        arg.isNotEmpty() && pendientes(p, tipo).any { it.optString("a") == arg }

    // ── Intents ─────────────────────────────────────────────────────────

    /** Abre Matix en la pantalla del payload (deep link). */
    fun abrir(ctx: Context, payload: String, codigo: Int): PendingIntent =
        deepLink(ctx, payload, codigo)

    /** Botón que corre una acción SIN abrir la app. */
    fun accion(ctx: Context, tipo: String, arg: String): PendingIntent {
        val i = Intent(ctx, AccionWidgetReceiver::class.java).apply {
            action = ACCION
            // El data distingue un PendingIntent de otro (tipo + argumento).
            data = Uri.parse("matixwidget://accion/$tipo?a=${Uri.encode(arg)}")
            putExtra("t", tipo)
            putExtra("a", arg)
        }
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= 23) flags = flags or PendingIntent.FLAG_IMMUTABLE
        return PendingIntent.getBroadcast(ctx, (tipo + arg).hashCode(), i, flags)
    }

    /** Repinta todos los widgets de Matix que estén puestos. */
    fun repintar(ctx: Context) {
        val mgr = AppWidgetManager.getInstance(ctx)
        for (cls in proveedores) {
            try {
                val ids = mgr.getAppWidgetIds(ComponentName(ctx, cls))
                if (ids.isEmpty()) continue
                ctx.sendBroadcast(
                    Intent(ctx, cls)
                        .setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
                        .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids),
                )
            } catch (e: Exception) {
                Log.w(TAG, "No pude repintar ${cls.simpleName}: ${e.message}")
            }
        }
    }

    // ── Formato ─────────────────────────────────────────────────────────

    /** "23:10" en hora de Lima. */
    fun hora(ms: Long): String =
        Instant.ofEpochMilli(ms).atZone(LIMA).format(HHMM)

    /** "7 h 20 min", "6 h", "45 min" (igual que Sueño en Dart). */
    fun duracion(ms: Long): String {
        val total = (ms / 60000).coerceAtLeast(0)
        val h = total / 60
        val m = total % 60
        return when {
            h == 0L -> "$m min"
            m == 0L -> "$h h"
            else -> "$h h $m min"
        }
    }

    /** Barrita de color de una fila según el color que manda Dart. */
    /**
     * Si ahora cae dentro de una de las dos noches del horario de sueño que
     * publica Dart (`noche_0_*`, `noche_1_*`): ahí Matix duerme en el widget.
     */
    fun esNoche(p: SharedPreferences): Boolean {
        val ahora = System.currentTimeMillis()
        for (i in 0..1) {
            val ini = n(p, "noche_${i}_ini_ms")
            val fin = n(p, "noche_${i}_fin_ms")
            if (ini > 0L && ahora >= ini && ahora < fin) return true
        }
        return false
    }

    /** El drawable de cada pose de Matix (nombres de `assets/mascota/`). */
    fun pose(nombre: String): Int = when (nombre) {
        "sorpresa" -> R.drawable.w_matix_sorpresa
        "celebra" -> R.drawable.w_matix_celebra
        "duerme" -> R.drawable.w_matix_duerme
        "visor-vacio" -> R.drawable.w_matix_visor_vacio
        else -> R.drawable.w_matix_feliz
    }

    fun barra(hex: String): Int = when (hex.uppercase()) {
        "#FF4D5E", "#D42A3C" -> R.drawable.w_barra_rojo
        "#21D07A", "#0B7A43" -> R.drawable.w_barra_verde
        "#E0A33A", "#9A5B00" -> R.drawable.w_barra_ambar
        else -> R.drawable.w_barra_azul
    }

    /** Ancho y alto actuales del widget en dp (vertical). */
    fun tamano(options: Bundle?): Pair<Int, Int> {
        val ancho = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0) ?: 0
        val alto = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0) ?: 0
        return Pair(ancho, alto)
    }
}

/**
 * Base de los widgets nuevos: pinta en cada update y al cambiar de tamaño.
 * Un fallo al pintar deja el widget como estaba (nunca rompe el launcher).
 */
abstract class WidgetMatix : HomeWidgetProvider() {

    abstract fun pintar(
        ctx: Context,
        id: Int,
        p: SharedPreferences,
        ancho: Int,
        alto: Int,
    ): RemoteViews

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        appWidgetIds.forEach { id ->
            render(context, appWidgetManager, id, widgetData, appWidgetManager.getAppWidgetOptions(id))
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        render(context, appWidgetManager, appWidgetId, HomeWidgetPlugin.getData(context), newOptions)
    }

    private fun render(
        ctx: Context,
        mgr: AppWidgetManager,
        id: Int,
        p: SharedPreferences,
        options: Bundle?,
    ) {
        try {
            val (ancho, alto) = WidgetsMatix.tamano(options)
            mgr.updateAppWidget(id, pintar(ctx, id, p, ancho, alto))
        } catch (e: Exception) {
            Log.w("WidgetsMatix", "No pude pintar ${javaClass.simpleName}: ${e.message}")
        }
    }
}

/**
 * Recibe el toque de un botón de acción de un widget: lo guarda en la cola
 * local, repinta al instante y pide a Dart (segundo plano de `home_widget`)
 * que lo suba. Si el proceso muere aquí, la cola sigue y se sube luego.
 */
class AccionWidgetReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val tipo = intent.getStringExtra("t") ?: return
        val arg = intent.getStringExtra("a") ?: ""
        val p = WidgetsMatix.datos(context)
        val ahora = System.currentTimeMillis()
        val cola = try {
            JSONArray(WidgetsMatix.s(p, "cola", "[]"))
        } catch (_: Exception) {
            JSONArray()
        }
        // Doble toque accidental: el mismo botón dentro de 1,5 s cuenta una vez.
        for (i in 0 until cola.length()) {
            val o = cola.optJSONObject(i) ?: continue
            if (o.optString("t") == tipo && o.optString("a") == arg &&
                ahora - o.optLong("en") < 1500
            ) {
                return
            }
        }
        cola.put(
            JSONObject()
                .put("id", "$ahora-${Random.nextInt(100000, 999999)}")
                .put("t", tipo)
                .put("a", arg)
                .put("en", ahora),
        )
        p.edit()
            .putString("cola", cola.toString())
            .putString("ultimo_toque_ms", ahora.toString())
            .commit()
        WidgetsMatix.repintar(context)
        try {
            context.sendBroadcast(
                Intent(context, HomeWidgetBackgroundReceiver::class.java)
                    .setAction("es.antonborri.home_widget.action.BACKGROUND")
                    .setData(Uri.parse("matixwidget://cola")),
            )
        } catch (e: Exception) {
            Log.w("WidgetsMatix", "No pude despertar el segundo plano: ${e.message}")
        }
    }
}
