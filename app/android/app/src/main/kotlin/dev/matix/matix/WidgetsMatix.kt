package dev.matix.matix

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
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
    val proveedores: List<Class<out WidgetMatix>> = listOf(
        AnotarWidgetProvider::class.java,
        HoyWidgetProvider::class.java,
        ProximoWidgetProvider::class.java,
        PlataWidgetProvider::class.java,
        SuenoWidgetProvider::class.java,
        AguaWidgetProvider::class.java,
        MetaWidgetProvider::class.java,
        PreguntaWidgetProvider::class.java,
        CalendarioWidgetProvider::class.java,
        EntrenoWidgetProvider::class.java,
    )

    /** El almacenamiento de `home_widget` (para escribir la cola). */
    fun prefs(ctx: Context): SharedPreferences = HomeWidgetPlugin.getData(ctx)

    fun datos(ctx: Context): DatosWidgets = DatosWidgets.de(prefs(ctx))

    fun n(p: DatosWidgets, k: String): Long = p.s(k).toLongOrNull() ?: 0L

    // ── Cola ────────────────────────────────────────────────────────────

    /** Lo tocado que aún no sube, en orden. */
    fun cola(p: DatosWidgets): List<JSONObject> = p.cola

    /** Acciones pendientes de un tipo (para pintarlas ya aplicadas). */
    fun pendientes(p: DatosWidgets, tipo: String): List<JSONObject> =
        p.cola.filter { it.optString("t") == tipo }

    fun pendiente(p: DatosWidgets, tipo: String, arg: String): Boolean =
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
            // En primer plano: el toque no hace cola detrás de otros avisos.
            addFlags(Intent.FLAG_RECEIVER_FOREGROUND)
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
            addFlags(Intent.FLAG_RECEIVER_FOREGROUND)
        }
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= 23) flags = flags or PendingIntent.FLAG_IMMUTABLE
        return PendingIntent.getBroadcast(ctx, ("local$tipo$arg").hashCode(), i, flags)
    }

    /** El Hecho recién marcado, si todavía se puede deshacer. */
    fun deshacerActivo(p: DatosWidgets): JSONObject? = try {
        val o = JSONObject(p.s("deshacer", "{}"))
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
    fun pintarDeshacer(ctx: Context, v: RemoteViews, p: DatosWidgets): Boolean {
        val o = deshacerActivo(p)
        if (o == null) {
            v.setViewVisibility(R.id.deshacer, View.GONE)
            return false
        }
        val n = o.optString("n")
        v.setViewVisibility(R.id.deshacer, View.VISIBLE)
        v.setTextViewText(R.id.deshacer_txt, if (n.isEmpty()) "Listo, marcada." else "Hecho: $n")
        v.setOnClickPendingIntent(R.id.deshacer_btn, local(ctx, "deshacer", o.optString("a")))
        return true
    }

    /** Hoy en Lima, "yyyy-mm-dd". */
    fun hoyIso(): String = LocalDate.now(LIMA).toString()

    /** Lo que se pasó con "Siguiente" hoy (payloads). */
    fun saltados(p: DatosWidgets): Set<String> = try {
        val o = JSONObject(p.s("sig_saltados", "{}"))
        if (o.optString("d") != hoyIso()) emptySet() else {
            val a = o.optJSONArray("l") ?: JSONArray()
            (0 until a.length()).map { a.optString(it) }.toSet()
        }
    } catch (_: Exception) {
        emptySet()
    }

    /** Para cuándo está puesta la alarma en este proceso (0 = no se sabe). */
    @Volatile
    var relojPuesto = 0L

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
                val a = JSONArray(p.s("sig_json", "[]"))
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
            // Ya está puesta para esa hora (cada widget la pedía de nuevo).
            if (cuando == relojPuesto) return
            val i = Intent(ctx, RelojWidgetsReceiver::class.java)
                .setAction("dev.matix.matix.WIDGET_RELOJ")
                .putExtra("medianoche", esMedianoche)
            var flags = PendingIntent.FLAG_UPDATE_CURRENT
            if (Build.VERSION.SDK_INT >= 23) flags = flags or PendingIntent.FLAG_IMMUTABLE
            val pi = PendingIntent.getBroadcast(ctx, 7301, i, flags)
            val am = ctx.getSystemService(AlarmManager::class.java) ?: return
            am.setAndAllowWhileIdle(AlarmManager.RTC, cuando, pi)
            relojPuesto = cuando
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

    /**
     * Repinta todos los widgets de Matix que estén puestos, fuera del hilo
     * principal y sin mandarle un aviso a cada uno. [alTerminar] corre siempre.
     */
    fun repintar(ctx: Context, alTerminar: () -> Unit = {}) {
        val app = ctx.applicationContext
        PintorWidgets.correr(alTerminar) {
            val mgr = AppWidgetManager.getInstance(app)
            val p = datos(app)
            for (cls in proveedores) {
                val ids = mgr.getAppWidgetIds(ComponentName(app, cls))
                if (ids.isEmpty()) continue
                val w = cls.getDeclaredConstructor().newInstance()
                for (id in ids) PintorWidgets.pintar(app, mgr, w, id, p, mgr.getAppWidgetOptions(id))
            }
            programarReloj(app)
            VistaPreviaWidgets.publicar(app)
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
    fun esNoche(p: DatosWidgets): Boolean {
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
 * Base de los widgets: pinta en cada update y al cambiar de tamaño, siempre
 * fuera del hilo principal ([PintorWidgets]). Un fallo al pintar deja el
 * widget como estaba (nunca rompe el launcher).
 */
abstract class WidgetMatix : AppWidgetProvider() {

    abstract fun pintar(ctx: Context, id: Int, p: DatosWidgets, ancho: Int, alto: Int): RemoteViews

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        val app = context.applicationContext
        val fin: BroadcastReceiver.PendingResult? = goAsync()
        PintorWidgets.correr({ fin?.finish() }) {
            val p = WidgetsMatix.datos(app)
            for (id in appWidgetIds) {
                PintorWidgets.pintar(app, appWidgetManager, this, id, p, appWidgetManager.getAppWidgetOptions(id))
            }
            WidgetsMatix.programarReloj(app)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        // Al soltarlo o estirarlo el launcher avisa varias veces, muchas con el
        // mismo tamaño: solo se repinta si cambió de verdad.
        if (!PintorWidgets.cambioTamano(appWidgetId, WidgetsMatix.tamano(newOptions))) return
        val app = context.applicationContext
        val fin: BroadcastReceiver.PendingResult? = goAsync()
        PintorWidgets.correr({ fin?.finish() }) {
            // El tamaño más nuevo: si ya lo pintó un aviso posterior, nada.
            val op = appWidgetManager.getAppWidgetOptions(appWidgetId)
            if (PintorWidgets.cambioTamano(appWidgetId, WidgetsMatix.tamano(op))) {
                PintorWidgets.pintar(app, appWidgetManager, this, appWidgetId, WidgetsMatix.datos(app), op)
            }
        }
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        appWidgetIds.forEach { PintorWidgets.olvidar(it) }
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
        val p = WidgetsMatix.prefs(context)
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
        // La cola ya está guardada: pintar va en otro hilo y el toque se suelta.
        val fin: PendingResult? = goAsync()
        if (tipo == "completar") {
            WidgetsMatix.repintar(context)
            repintarAlCerrarDeshacer(context, fin)
        } else {
            WidgetsMatix.repintar(context) { fin?.finish() }
        }
        WidgetsMatix.despertarDart(context, "cola")
    }

    private fun local(ctx: Context, p: SharedPreferences, tipo: String, arg: String) {
        when (tipo) {
            "saltar" -> {
                val hoy = WidgetsMatix.hoyIso()
                val l = JSONArray()
                for (x in WidgetsMatix.saltados(WidgetsMatix.datos(ctx))) l.put(x)
                l.put(arg)
                p.edit().putString("sig_saltados", JSONObject().put("d", hoy).put("l", l).toString()).commit()
            }
            "cal_dia" -> {
                val sel = p.getString("cal_sel", "")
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
                WidgetsMatix.despertarDart(ctx, "cola")
            }
            else -> return
        }
        val fin: PendingResult? = goAsync()
        WidgetsMatix.repintar(ctx) { fin?.finish() }
    }

    /** Quita la franja Deshacer cuando se acaba su ventana. */
    private fun repintarAlCerrarDeshacer(ctx: Context, fin: PendingResult?) {
        val app = ctx.applicationContext
        Handler(Looper.getMainLooper()).postDelayed({
            WidgetsMatix.repintar(app) { fin?.finish() }
        }, WidgetsMatix.VENTANA_DESHACER + 500L)
    }

    private fun leerCola(p: SharedPreferences): JSONArray = try {
        JSONArray(p.getString("cola", "[]"))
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
 * Repinta todos los widgets. Lo despiertan dos cosas:
 *  - La alarma de [WidgetsMatix.programarReloj] (cambia el modo de Sueño, pasa
 *    al siguiente, Matix se duerme); a medianoche pide además a Dart la foto
 *    del día nuevo.
 *  - La app, cuando publica una foto nueva (`HomeWidget.updateWidget`): un
 *    solo aviso para todos en vez de uno por widget.
 */
class RelojWidgetsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != AppWidgetManager.ACTION_APPWIDGET_UPDATE) WidgetsMatix.relojPuesto = 0L
        val fin: PendingResult? = goAsync()
        WidgetsMatix.repintar(context) { fin?.finish() }
        if (intent.getBooleanExtra("medianoche", false)) {
            WidgetsMatix.despertarDart(context, "medianoche")
        }
    }
}
