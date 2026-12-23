package dev.matix.matix

import android.app.AlarmManager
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
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundReceiver
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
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

    /** Toques que solo cambian lo que muestra el widget (no van a la cola). */
    const val ACCION_LOCAL = "dev.matix.matix.WIDGET_LOCAL"

    /** Cuánto se ve "Deshacer" después de marcar Hecho. */
    const val VENTANA_DESHACER = 6_000L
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
        CalendarioWidgetProvider::class.java,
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

    /**
     * Botón que corre una acción SIN abrir la app. [nombre] es lo que dice
     * la franja de Deshacer después de un Hecho ("Hecho: Comprar pan").
     */
    fun accion(ctx: Context, tipo: String, arg: String, nombre: String = ""): PendingIntent {
        val i = Intent(ctx, AccionWidgetReceiver::class.java).apply {
            action = ACCION
            // El data distingue un PendingIntent de otro (tipo + argumento).
            data = Uri.parse("matixwidget://accion/$tipo?a=${Uri.encode(arg)}")
            putExtra("t", tipo)
            putExtra("a", arg)
            putExtra("n", nombre)
        }
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= 23) flags = flags or PendingIntent.FLAG_IMMUTABLE
        return PendingIntent.getBroadcast(ctx, (tipo + arg).hashCode(), i, flags)
    }

    /**
     * Toque que solo cambia lo que se ve, sin subir nada: "Siguiente" (pasar
     * al que sigue), tocar un día del calendario y Deshacer.
     */
    fun local(ctx: Context, tipo: String, arg: String): PendingIntent {
        val i = Intent(ctx, AccionWidgetReceiver::class.java).apply {
            action = ACCION_LOCAL
            data = Uri.parse("matixwidget://local/$tipo?a=${Uri.encode(arg)}")
            putExtra("t", tipo)
            putExtra("a", arg)
        }
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= 23) flags = flags or PendingIntent.FLAG_IMMUTABLE
        return PendingIntent.getBroadcast(ctx, ("local$tipo$arg").hashCode(), i, flags)
    }

    /** El Hecho recién marcado, si todavía se puede deshacer. */
    fun deshacerActivo(p: SharedPreferences): JSONObject? = try {
        val o = JSONObject(s(p, "deshacer", "{}"))
        val en = o.optLong("en")
        val ahora = System.currentTimeMillis()
        if (en > 0 && ahora - en in 0 until VENTANA_DESHACER && o.optString("a").isNotEmpty()) o else null
    } catch (_: Exception) {
        null
    }

    /**
     * La franja "Hecho: X · Deshacer" de los widgets con tareas. Devuelve si
     * se ve. Desaparece sola (el receptor repinta al cerrarse la ventana).
     */
    fun pintarDeshacer(ctx: Context, v: RemoteViews, p: SharedPreferences, fila: Int, texto: Int, btn: Int): Boolean {
        val o = deshacerActivo(p)
        if (o == null) {
            v.setViewVisibility(fila, View.GONE)
            return false
        }
        val n = o.optString("n")
        v.setViewVisibility(fila, View.VISIBLE)
        v.setTextViewText(texto, if (n.isEmpty()) "Listo, marcada." else "Hecho: $n")
        v.setOnClickPendingIntent(btn, local(ctx, "deshacer", o.optString("a")))
        return true
    }

    /** Hoy en Lima, "yyyy-mm-dd". */
    fun hoyIso(): String = LocalDate.now(LIMA).toString()

    /** Lo que se pasó con "Siguiente" hoy (payloads). */
    fun saltados(p: SharedPreferences): Set<String> = try {
        val o = JSONObject(s(p, "sig_saltados", "{}"))
        if (o.optString("d") != hoyIso()) emptySet() else {
            val a = o.optJSONArray("l") ?: JSONArray()
            (0 until a.length()).map { a.optString(it) }.toSet()
        }
    } catch (_: Exception) {
        emptySet()
    }

    /**
     * Programa el próximo repintado: cuando empieza o termina lo de la lista
     * Siguiente, cuando cambia el modo de Sueño o de Matix (noche) y, si no hay
     * nada antes, la medianoche de Lima (ahí además se pide a Dart la foto del
     * día nuevo). Alarma inexacta y que NO despierta el teléfono: si la
     * pantalla está apagada, llega al prenderla. Nunca lanza.
     */
    fun programarReloj(ctx: Context) {
        try {
            val p = datos(ctx)
            val ahora = System.currentTimeMillis()
            val c = mutableListOf<Long>()
            try {
                val a = JSONArray(s(p, "sig_json", "[]"))
                for (k in 0 until a.length()) {
                    val o = a.optJSONObject(k) ?: continue
                    val i = o.optLong("i")
                    val f = o.optLong("f")
                    if (i > 0) { c.add(i); c.add(i + 30 * 60_000L) }
                    if (f > 0) c.add(f)
                }
            } catch (_: Exception) {}
            for (k in 0..1) {
                c.add(n(p, "noche_${k}_ini_ms"))
                c.add(n(p, "noche_${k}_fin_ms"))
            }
            val hora = 3_600_000L
            val dormir = n(p, "sueno_dormir_ms")
            if (dormir > 0) c.add(dormir - hora * 3)
            for (d in listOf(n(p, "sueno_despertar_ms"), n(p, "sueno_desp_hoy_ms"))) {
                if (d > 0) { c.add(d - 30 * 60_000L); c.add(d + hora * 3) }
            }
            val medianoche = LocalDate.now(LIMA).plusDays(1).atStartOfDay(LIMA)
                .toInstant().toEpochMilli() + 60_000L
            val prox = c.filter { it > ahora + 30_000L }.minOrNull()
            val esMedianoche = prox == null || prox >= medianoche
            val cuando = if (esMedianoche) medianoche else prox!!
            val i = Intent(ctx, RelojWidgetsReceiver::class.java)
                .setAction("dev.matix.matix.WIDGET_RELOJ")
                .putExtra("medianoche", esMedianoche)
            var flags = PendingIntent.FLAG_UPDATE_CURRENT
            if (Build.VERSION.SDK_INT >= 23) flags = flags or PendingIntent.FLAG_IMMUTABLE
            val pi = PendingIntent.getBroadcast(ctx, 7301, i, flags)
            val am = ctx.getSystemService(AlarmManager::class.java) ?: return
            am.setAndAllowWhileIdle(AlarmManager.RTC, cuando, pi)
        } catch (e: Exception) {
            Log.w(TAG, "No pude programar el repintado: ${e.message}")
        }
    }

    /** Pide a Dart (segundo plano de home_widget) subir la cola y publicar. */
    fun despertarDart(ctx: Context, motivo: String) {
        try {
            ctx.sendBroadcast(
                Intent(ctx, HomeWidgetBackgroundReceiver::class.java)
                    .setAction("es.antonborri.home_widget.action.BACKGROUND")
                    .setData(Uri.parse("matixwidget://$motivo")),
            )
        } catch (e: Exception) {
            Log.w(TAG, "No pude despertar el segundo plano: ${e.message}")
        }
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

    /** Barrita de color de una fila según el color que manda Dart. */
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
        WidgetsMatix.programarReloj(context)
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
 * Recibe el toque de un botón de un widget.
 *
 *  - Acción (Hecho, Posponer, Ya pagué, +1 vaso, Me voy a dormir...): la guarda
 *    en la cola local, repinta al instante y pide a Dart que la suba. Si el
 *    proceso muere aquí, la cola sigue y se sube luego. Un Hecho deja además
 *    la franja "Deshacer" unos segundos.
 *  - Local (Siguiente, un día del calendario): solo cambia lo que se ve.
 *  - Deshacer: saca el Hecho de la cola si aún no subió y encola el
 *    contrario (por si ya subió). El orden de la cola lo deja bien.
 */
class AccionWidgetReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val tipo = intent.getStringExtra("t") ?: return
        val arg = intent.getStringExtra("a") ?: ""
        val p = WidgetsMatix.datos(context)
        if (intent.action == WidgetsMatix.ACCION_LOCAL) {
            local(context, p, tipo, arg)
            return
        }
        val ahora = System.currentTimeMillis()
        val cola = leerCola(p)
        // Doble toque accidental: el mismo botón dentro de 1,5 s cuenta una vez.
        for (i in 0 until cola.length()) {
            val o = cola.optJSONObject(i) ?: continue
            if (o.optString("t") == tipo && o.optString("a") == arg &&
                ahora - o.optLong("en") < 1500
            ) {
                return
            }
        }
        encolar(cola, tipo, arg, ahora)
        val ed = p.edit()
            .putString("cola", cola.toString())
            .putString("ultimo_toque_ms", ahora.toString())
        if (tipo == "completar") {
            ed.putString(
                "deshacer",
                JSONObject().put("a", arg).put("n", intent.getStringExtra("n") ?: "").put("en", ahora).toString(),
            )
        }
        ed.commit()
        WidgetsMatix.repintar(context)
        WidgetsMatix.despertarDart(context, "cola")
        if (tipo == "completar") repintarAlCerrarDeshacer(context)
    }

    private fun local(ctx: Context, p: SharedPreferences, tipo: String, arg: String) {
        when (tipo) {
            "saltar" -> {
                val hoy = WidgetsMatix.hoyIso()
                val l = JSONArray()
                for (x in WidgetsMatix.saltados(p)) l.put(x)
                l.put(arg)
                p.edit().putString("sig_saltados", JSONObject().put("d", hoy).put("l", l).toString()).commit()
            }
            "cal_dia" -> {
                val sel = WidgetsMatix.s(p, "cal_sel")
                p.edit().putString("cal_sel", if (sel == arg) "" else arg).commit()
            }
            "deshacer" -> {
                val ahora = System.currentTimeMillis()
                val viejo = leerCola(p)
                val cola = JSONArray()
                for (i in 0 until viejo.length()) {
                    val o = viejo.optJSONObject(i) ?: continue
                    if (o.optString("t") == "completar" && o.optString("a") == arg) continue
                    cola.put(o)
                }
                encolar(cola, "descompletar", arg, ahora)
                p.edit()
                    .putString("cola", cola.toString())
                    .putString("deshacer", "")
                    .putString("ultimo_toque_ms", ahora.toString())
                    .commit()
                WidgetsMatix.repintar(ctx)
                WidgetsMatix.despertarDart(ctx, "cola")
                return
            }
            else -> return
        }
        WidgetsMatix.repintar(ctx)
    }

    /** Quita la franja Deshacer cuando se acaba su ventana. */
    private fun repintarAlCerrarDeshacer(ctx: Context) {
        val pendiente = goAsync()
        val app = ctx.applicationContext
        Handler(Looper.getMainLooper()).postDelayed({
            try {
                WidgetsMatix.repintar(app)
            } finally {
                pendiente.finish()
            }
        }, WidgetsMatix.VENTANA_DESHACER + 500L)
    }

    private fun leerCola(p: SharedPreferences): JSONArray = try {
        JSONArray(WidgetsMatix.s(p, "cola", "[]"))
    } catch (_: Exception) {
        JSONArray()
    }

    private fun encolar(cola: JSONArray, tipo: String, arg: String, ahora: Long) {
        cola.put(
            JSONObject()
                .put("id", "$ahora-${Random.nextInt(100000, 999999)}")
                .put("t", tipo)
                .put("a", arg)
                .put("en", ahora),
        )
    }
}

/**
 * La alarma de [WidgetsMatix.programarReloj]: repinta (cambia el modo de
 * Sueño, pasa al siguiente, Matix se duerme) y a medianoche pide a Dart la
 * foto del día nuevo. Luego programa la siguiente.
 */
class RelojWidgetsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        WidgetsMatix.repintar(context)
        if (intent.getBooleanExtra("medianoche", false)) {
            WidgetsMatix.despertarDart(context, "medianoche")
        }
        WidgetsMatix.programarReloj(context)
    }
}
