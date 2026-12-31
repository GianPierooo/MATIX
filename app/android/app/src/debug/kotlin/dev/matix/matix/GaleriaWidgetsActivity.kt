package dev.matix.matix

import android.app.Activity
import android.appwidget.AppWidgetHost
import android.appwidget.AppWidgetHostView
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProviderInfo
import android.content.ComponentName
import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.view.View
import android.widget.FrameLayout
import android.widget.RemoteViews
import org.json.JSONObject
import java.io.File
import kotlin.math.roundToInt

/**
 * SOLO DEBUG. Dos trabajos, sin Flutter y con datos inventados:
 *  1. Coloca cada widget de verdad (bind + broadcasts del sistema) y mide
 *     cuánto tarda en salir y cuánto ocupa el hilo principal.
 *  2. Pinta cada widget en claro y oscuro, en varios tamaños y estados, y
 *     guarda un PNG de cada uno en files/galeria.
 * Avisa "GALERIA LISTA" en el log. La corre .github/workflows/galeria-widgets.yml.
 */
class GaleriaWidgetsActivity : Activity() {
    private val principal = Handler(Looper.getMainLooper())
    private val salida by lazy { File(filesDir, "galeria").apply { deleteRecursively(); mkdirs() } }
    private val medidas = StringBuilder()

    private class Caso(val w: WidgetMatix, val nombre: String, val datos: DatosWidgets, val dp: List<Pair<Int, Int>>)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(FrameLayout(this))
        principal.postDelayed({
            medir()
        }, 3000)
    }

    // ── Fotos ───────────────────────────────────────────────────────────

    private fun casos(): List<Caso> {
        val hora = 3_600_000L
        val ahora = System.currentTimeMillis()
        val todos = listOf(344 to 164, 252 to 164, 164 to 164, 344 to 76, 164 to 76)
        val pocos = listOf(344 to 164, 164 to 164, 344 to 76)
        fun d(vararg c: Pair<String, String>) = DatosDemo.lleno(mapOf(*c))
        val dormi = arrayOf("sueno_acostado_ms" to "${ahora - 7 * hora - 960_000}")
        return listOf(
            Caso(ProximoWidgetProvider(), "proximo", d(), todos + (344 to 250)),
            Caso(ProximoWidgetProvider(), "proximo_vacio", d("sig_json" to "[]"), pocos),
            Caso(ProximoWidgetProvider(), "proximo_sindatos", DatosDemo.sinDatos(), pocos),
            Caso(
                ProximoWidgetProvider(), "proximo_sinhora",
                d("sig_json" to """[{"t":"Ordenar el cuarto antes de que llegue la visita","s":"Tarea","h":"Hoy","p":"tarea:x"}]"""),
                pocos,
            ),
            Caso(HoyWidgetProvider(), "hoy", d(), listOf(344 to 250, 344 to 164, 252 to 250, 164 to 164, 164 to 250, 344 to 344, 344 to 76)),
            Caso(HoyWidgetProvider(), "hoy_vacio", d("hoy_count" to "0", "imp_count" to "0"), listOf(344 to 250, 164 to 164)),
            Caso(CalendarioWidgetProvider(), "calendario", d(), listOf(344 to 344, 344 to 164, 344 to 250, 252 to 344)),
            Caso(
                CalendarioWidgetProvider(), "calendario_dia",
                d("cal_sel" to java.time.LocalDate.parse(WidgetsMatix.hoyIso()).plusDays(1).toString()),
                listOf(344 to 344),
            ),
            Caso(CalendarioWidgetProvider(), "calendario_sindatos", DatosDemo.sinDatos(), listOf(344 to 344)),
            Caso(SuenoWidgetProvider(), "sueno_noche", d(), todos),
            Caso(SuenoWidgetProvider(), "sueno_durmiendo", d("sueno_acostado_ms" to "${ahora - hora}"), pocos),
            Caso(
                SuenoWidgetProvider(), "sueno_manana",
                d("sueno_acostado_ms" to "${ahora - 7 * hora}", "sueno_desp_hoy_ms" to "$ahora"), pocos,
            ),
            Caso(SuenoWidgetProvider(), "sueno_despierto", d(*dormi, "sueno_despertado_ms" to "$ahora"), pocos),
            Caso(
                SuenoWidgetProvider(), "sueno_pregunta",
                d(
                    "sueno_despertado_ms" to "$ahora", "dormido_preg" to "1", "dormido_n" to "4",
                    "dormido_hora_0" to "11:00 pm", "dormido_hora_1" to "11:30 pm",
                    "dormido_hora_2" to "12:00 am", "dormido_hora_3" to "12:30 am",
                ),
                todos,
            ),
            Caso(SuenoWidgetProvider(), "sueno_sindatos", DatosDemo.sinDatos(), pocos),
            Caso(PlataWidgetProvider(), "plata", d(), todos),
            Caso(
                PlataWidgetProvider(), "plata_pasado",
                d(
                    "plata_neg" to "1", "plata_eti" to "Te pasaste", "plata_eti_corta" to "Te pasaste",
                    "plata_monto" to "S/ 1,215.90", "plata_monto_corto" to "S/ 1216", "plata_tc" to "Dólar S/ 3.74",
                    "plata_pago_hay" to "0",
                ),
                pocos,
            ),
            Caso(PlataWidgetProvider(), "plata_sindatos", DatosDemo.sinDatos(), pocos),
            Caso(AguaWidgetProvider(), "agua", d(), todos),
            Caso(AguaWidgetProvider(), "agua_cero", DatosDemo.sinDatos(), pocos),
            Caso(EntrenoWidgetProvider(), "entreno", d(), todos),
            Caso(EntrenoWidgetProvider(), "entreno_hecho", d("ent_estado" to "hecho", "ent_titulo" to "Pierna y abdomen", "ent_sub" to "48 min"), pocos),
            Caso(EntrenoWidgetProvider(), "entreno_descanso", d("ent_estado" to "descanso"), pocos),
            Caso(MetaWidgetProvider(), "meta", d(), todos),
            Caso(MetaWidgetProvider(), "meta_atrasada", d("meta_atrasada" to "1", "meta_racha" to "", "meta_aviso_id" to "", "meta_progreso" to "12"), pocos),
            Caso(MetaWidgetProvider(), "meta_vacio", d("meta_hay" to "0"), pocos),
            Caso(AnotarWidgetProvider(), "anotar", d(), listOf(344 to 76, 164 to 76)),
            Caso(PreguntaWidgetProvider(), "pregunta", d(), listOf(344 to 76, 164 to 76)),
        )
    }

    private fun fotografiar() {
        for (oscuro in listOf(false, true)) {
            val conf = Configuration(resources.configuration).apply {
                uiMode = (uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or
                    if (oscuro) Configuration.UI_MODE_NIGHT_YES else Configuration.UI_MODE_NIGHT_NO
            }
            val base = createConfigurationContext(conf)
            for (c in casos()) for ((an, al) in c.dp) {
                val v = c.w.pintar(this, 0, c.datos, an, al)
                guardar(base, v, an, al, "${c.nombre}_${an}x${al}_${if (oscuro) "oscuro" else "claro"}")
            }
        }
    }

    private fun guardar(ctx: Context, v: RemoteViews, an: Int, al: Int, nombre: String) {
        val d = resources.displayMetrics.density
        val w = (an * d).roundToInt()
        val h = (al * d).roundToInt()
        val caja = FrameLayout(ctx)
        val vista = v.apply(ctx, caja)
        caja.addView(vista, FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT))
        repeat(2) {
            caja.measure(
                View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY),
            )
            caja.layout(0, 0, w, h)
        }
        val b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        caja.draw(Canvas(b))
        File(salida, "$nombre.png").outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    // ── Medidas ─────────────────────────────────────────────────────────

    /** Cuánto se ocupó el hilo principal (mensajes del Looper) mientras corre algo. */
    private var ocupado = 0L
    private var peor = 0L
    private var inicioMensaje = 0L

    private inner class Host : AppWidgetHost(this, 7) {
        override fun onCreateView(c: Context, id: Int, i: AppWidgetProviderInfo?): AppWidgetHostView = Vista(c)
    }

    private inner class Vista(c: Context) : AppWidgetHostView(c) {
        var entregas = 0
        var primera = 0L
        var ultima = 0L
        override fun updateAppWidget(rv: RemoteViews?) {
            super.updateAppWidget(rv)
            if (rv != null) {
                entregas++
                ultima = SystemClock.elapsedRealtime()
                if (primera == 0L) primera = ultima
            }
        }
    }

    private fun medir() {
        val foto = JSONObject()
        for ((k, v) in DatosDemo.base()) foto.put(k, v)
        val p = WidgetsMatix.prefs(this)
        val t0 = SystemClock.elapsedRealtime()
        p.edit().putString("foto", foto.toString()).commit()
        medidas.append("publicar la foto: ${SystemClock.elapsedRealtime() - t0} ms en el hilo principal\n")
        Looper.getMainLooper().setMessageLogging { s ->
            if (s.startsWith(">")) inicioMensaje = SystemClock.elapsedRealtime()
            else {
                val dur = SystemClock.elapsedRealtime() - inicioMensaje
                ocupado += dur
                if (dur > peor) peor = dur
            }
        }
        val host = Host()
        host.startListening()
        colocar(host, WidgetsMatix.proveedores.toList())
    }

    private fun colocar(host: Host, quedan: List<Class<*>>) {
        if (quedan.isEmpty()) {
            Looper.getMainLooper().setMessageLogging(null)
            try {
                fotografiar()
            } catch (e: Exception) {
                medidas.append("FALLO galería: ${Log.getStackTraceString(e)}\n")
            }
            medidas.append("FIN\n")
            File(salida, "medidas.txt").writeText(medidas.toString())
            host.deleteHost()
            Log.i("GALERIA", "GALERIA LISTA")
            return
        }
        val cls = quedan.first()
        val mgr = AppWidgetManager.getInstance(this)
        val id = host.allocateAppWidgetId()
        fun op(an: Int, al: Int) = Bundle().apply {
            putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, an)
            putInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, an)
            putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, al)
            putInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, al)
        }
        ocupado = 0; peor = 0
        val t0 = SystemClock.elapsedRealtime()
        if (!mgr.bindAppWidgetIdIfAllowed(id, ComponentName(this, cls), op(344, 344))) {
            medidas.append("${cls.simpleName}: sin permiso para colocar\n")
            principal.post { colocar(host, quedan.drop(1)) }
            return
        }
        val vista = host.createView(this, id, mgr.getAppWidgetInfo(id)) as Vista
        (findViewById<FrameLayout>(android.R.id.content)).addView(vista)
        // Lo que hace el launcher al soltar y estirar: el mismo tamaño varias veces.
        repeat(3) { mgr.updateAppWidgetOptions(id, op(344, 344)) }
        // Se espera a que llegue (tope 10 s) y un segundo más, por si repinta.
        fun esperar() {
            val ahora = SystemClock.elapsedRealtime()
            if (ahora - t0 < 10_000 && (vista.entregas == 0 || ahora - vista.primera < 1000)) {
                principal.postDelayed({ esperar() }, 100)
                return
            }
            medidas.append(
                "${cls.simpleName}: primero en ${vista.primera - t0} ms, último en ${vista.ultima - t0} ms, " +
                    "${vista.entregas} pintadas, hilo principal $ocupado ms (peor tirón $peor ms)\n",
            )
            (findViewById<FrameLayout>(android.R.id.content)).removeView(vista)
            host.deleteAppWidgetId(id)
            colocar(host, quedan.drop(1))
        }
        esperar()
    }
}
