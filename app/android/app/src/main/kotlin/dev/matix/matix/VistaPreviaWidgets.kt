package dev.matix.matix

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProviderInfo
import android.content.ComponentName
import android.content.Context
import android.os.Build
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate

/**
 * Las vistas previas del selector de widgets, con datos INVENTADOS.
 *
 * Tres caminos, para que ningún launcher muestre solo el ícono:
 *  - `previewImage`: imagen fija (`w_previa_*`). La usan los launchers que no
 *    leen `previewLayout`, como el selector de widgets clásicos de Honor.
 *  - `previewLayout`: la misma imagen, que además sigue el tema oscuro.
 *  - Android 15+: el widget de verdad pintado con [DatosDemo] ([publicar]).
 */
object VistaPreviaWidgets {
    private const val TAG = "WidgetsMatix"
    private const val PREFS = "widgets_vista_previa"

    /** Tamaño en dp con el que se pinta cada una (el que ocupa al soltarlo). */
    val tamanos: Map<Class<out WidgetMatix>, Pair<Int, Int>> = mapOf(
        ProximoWidgetProvider::class.java to Pair(344, 164),
        HoyWidgetProvider::class.java to Pair(344, 250),
        CalendarioWidgetProvider::class.java to Pair(344, 344),
        SuenoWidgetProvider::class.java to Pair(164, 164),
        PlataWidgetProvider::class.java to Pair(344, 164),
        AguaWidgetProvider::class.java to Pair(164, 164),
        EntrenoWidgetProvider::class.java to Pair(164, 164),
        MetaWidgetProvider::class.java to Pair(344, 164),
        AnotarWidgetProvider::class.java to Pair(344, 76),
        PreguntaWidgetProvider::class.java to Pair(344, 76),
    )

    /**
     * Android 15+: entrega las vistas previas una vez por versión de la app (el
     * sistema las guarda y limita cuántas se pueden mandar). Nunca lanza.
     */
    fun publicar(ctx: Context) {
        if (Build.VERSION.SDK_INT < 35) return
        try {
            val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val version = ctx.packageManager.getPackageInfo(ctx.packageName, 0).longVersionCode
            if (p.getLong("version", 0L) == version) return
            // Si el sistema dijo que no (tiene un tope por hora), más tarde.
            val ahora = System.currentTimeMillis()
            if (ahora - p.getLong("intento", 0L) in 0 until 3_600_000L) return
            p.edit().putLong("intento", ahora).apply()
            val mgr = AppWidgetManager.getInstance(ctx)
            val datos = DatosDemo.lleno()
            var todas = true
            for ((cls, t) in tamanos) {
                val v = cls.getDeclaredConstructor().newInstance().pintar(ctx, 0, datos, t.first, t.second)
                if (!mgr.setWidgetPreview(ComponentName(ctx, cls), AppWidgetProviderInfo.WIDGET_CATEGORY_HOME_SCREEN, v)) {
                    todas = false
                }
            }
            if (todas) p.edit().putLong("version", version).apply()
        } catch (e: Exception) {
            Log.w(TAG, "No pude dejar las vistas previas: ${e.message}")
        }
    }
}

/** Datos inventados para las vistas previas y la galería de pruebas. */
object DatosDemo {
    private const val MIN = 60_000L

    fun lleno(cambios: Map<String, String> = emptyMap()): DatosWidgets = DatosWidgets.demo(base() + cambios)

    fun sinDatos(): DatosWidgets = DatosWidgets.demo(emptyMap())

    fun base(): Map<String, String> {
        val ahora = System.currentTimeMillis()
        val hoy = LocalDate.parse(WidgetsMatix.hoyIso())
        val inicio = ahora + 24 * MIN + 10_000L
        val sig = JSONArray()
            .put(item("Taller de diseño", "Aula 302", inicio, inicio + 90 * MIN, "tarea:demo1"))
            .put(item("Comprar pan", "Casa", inicio + 150 * MIN, 0, "tarea:demo2"))
            .put(item("Llamar a Ana", "", inicio + 200 * MIN, 0, "tarea:demo3"))
        return mapOf(
            "vacio" to "0",
            "fecha" to "${DIAS[hoy.dayOfWeek.value - 1]} ${hoy.dayOfMonth} ${MESES[hoy.monthValue - 1].take(3).lowercase()}",
            "hoy_pose" to "feliz",
            "manana_txt" to "Mañana: 09:00 Reunión",
            "sig_json" to sig.toString(),
            "hoy_count" to "3",
            "hoy_0_titulo" to "Taller de diseño", "hoy_0_sub" to "Evento", "hoy_0_rel" to "En 24 min",
            "hoy_0_hora" to WidgetsMatix.hora(inicio), "hoy_0_color" to "#21D07A", "hoy_0_payload" to "evento:demo",
            "hoy_1_titulo" to "Comprar pan", "hoy_1_sub" to "Tarea",
            "hoy_1_hora" to WidgetsMatix.hora(inicio + 150 * MIN), "hoy_1_payload" to "tarea:demo2",
            "hoy_2_titulo" to "Entregar el informe", "hoy_2_sub" to "Atrasada",
            "hoy_2_hora" to "Ayer", "hoy_2_payload" to "tarea:demo4",
            "imp_count" to "1",
            "imp_0_titulo" to "Pagar el internet", "imp_0_detalle" to "Vence hoy · S/ 60",
            "imp_0_id" to "demo", "imp_0_accion" to "Ya pagué", "imp_0_area" to "plata",
            "cal_json" to calendario(hoy),
            "plata_hay" to "1", "plata_neg" to "0",
            "plata_eti" to "Hoy puedes gastar", "plata_eti_corta" to "Hoy puedes",
            "plata_monto" to "S/ 48.50", "plata_monto_corto" to "S/ 48", "plata_sub" to "12 días al cobro",
            "plata_pago_hay" to "1", "plata_pago_titulo" to "Internet", "plata_pago_sub" to "Vence mañana · S/ 60",
            "plata_pago_id" to "demo", "plata_pago_accion" to "Ya pagué",
            "sueno_hay" to "1", "sueno_hora_dormir" to "23:10", "sueno_alarma" to "06:40",
            "sueno_dormir_ms" to "${ahora + 60 * MIN}", "sueno_despertar_ms" to "${ahora + 510 * MIN}",
            "sueno_anoche" to "Anoche 7 h 20 min",
            "agua_ml" to "1250", "agua_meta_ml" to "2000", "agua_vaso_ml" to "250",
            "kcal" to "1240", "kcal_meta" to "2200", "prot" to "68", "prot_meta" to "120",
            "meta_hay" to "1", "meta_id" to "demo", "meta_titulo" to "Leer 12 libros este año",
            "meta_detalle" to "Van 5 de 8", "meta_progreso" to "62", "meta_racha" to "Racha 3 semanas",
            "meta_aviso_id" to "demo",
            "preg_asistente" to "1",
            "ent_estado" to "toca", "ent_titulo" to "Empuje", "ent_sub" to "7:00 am · 45 min",
            "ent_racha" to "Racha 6",
            "ent_semana" to "x".repeat(hoy.dayOfWeek.value - 1).padEnd(7, '.'),
        )
    }

    private fun item(t: String, s: String, i: Long, f: Long, p: String) = JSONObject()
        .put("t", t).put("s", s).put("h", WidgetsMatix.hora(i)).put("i", i).put("f", f).put("p", p)

    private fun calendario(hoy: LocalDate): String {
        val primero = hoy.withDayOfMonth(1)
        val ini = primero.minusDays(primero.dayOfWeek.value - 1L)
        val dias = JSONArray()
        for (k in 0 until 42) {
            val o = JSONObject()
            when (k % 11) {
                2 -> o.put("e", 1)
                5 -> o.put("n", 1)
                8 -> o.put("n", 2)
            }
            dias.put(o)
        }
        val urgentes = JSONArray()
            .put(JSONObject().put("t", "Entregar el informe").put("s", "Atrasada · Ayer").put("k", "v").put("p", "tarea:demo4"))
            .put(JSONObject().put("t", "Comprar pan").put("s", "Hoy 18:00").put("k", "h").put("p", "tarea:demo2"))
        return JSONObject()
            .put("mes", "${MESES[hoy.monthValue - 1]} ${hoy.year}").put("mesn", hoy.monthValue)
            .put("ini", ini.toString()).put("d", dias).put("u", urgentes).toString()
    }

    private val DIAS = arrayOf("lun", "mar", "mié", "jue", "vie", "sáb", "dom")
    private val MESES = arrayOf(
        "Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio", "Julio",
        "Agosto", "Setiembre", "Octubre", "Noviembre", "Diciembre",
    )
}
