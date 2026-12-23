package dev.matix.matix

import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/**
 * Widget "Calendario + urgentes": el mes en 6 semanas con un punto por día
 * (rojo si quedó algo atrasado, azul si hay tareas, verde si solo eventos) y
 * debajo lo urgente (atrasado, hoy, próximos días) con Hecho de un toque.
 *
 * Tocar un día muestra ese día abajo (local, no sube nada); tocarlo de nuevo
 * o "Volver a hoy" vuelve a lo urgente. Con poco alto se ve solo la semana de
 * hoy o la del día elegido. Dart arma todo (`cal_json`, con la lógica de Hoy);
 * aquí solo se pinta, y lo que sigue en cola (Hecho) ya sale aplicado.
 */
class CalendarioWidgetProvider : WidgetMatix() {

    override fun pintar(ctx: Context, id: Int, p: SharedPreferences, ancho: Int, alto: Int): RemoteViews {
        val v = RemoteViews(ctx.packageName, R.layout.widget_calendario)
        val s = { k: String -> WidgetsMatix.s(p, k) }
        val ids = Ids(ctx)
        v.setOnClickPendingIntent(R.id.cal_mes, WidgetsMatix.abrir(ctx, "calendario", id * 100))

        val cal = try {
            JSONObject(s("cal_json"))
        } catch (_: Exception) {
            null
        }
        val ini = try {
            LocalDate.parse(cal?.optString("ini"))
        } catch (_: Exception) {
            null
        }
        if (cal == null || ini == null) {
            for (w in 0 until 6) v.setViewVisibility(ids.semana[w], View.GONE)
            for (u in 0 until 6) v.setViewVisibility(ids.fila[u], View.GONE)
            v.setViewVisibility(R.id.cal_lista_eti, View.GONE)
            v.setViewVisibility(R.id.cal_vacio, View.VISIBLE)
            v.setTextViewText(R.id.cal_vacio, "Abre Matix para ver tu mes")
            v.setOnClickPendingIntent(R.id.cal_vacio, WidgetsMatix.abrir(ctx, "hoy", id * 100 + 1))
            return v
        }
        v.setTextViewText(R.id.cal_mes, cal.optString("mes", "Calendario"))
        val dias = cal.optJSONArray("d") ?: JSONArray()
        val mes = cal.optInt("mesn")
        // Hoy real (pasada la medianoche, aunque la foto sea de ayer).
        val hoy = LocalDate.parse(WidgetsMatix.hoyIso())
        val sel = try {
            LocalDate.parse(s("cal_sel"))
        } catch (_: Exception) {
            null
        }?.takeIf { d -> d != hoy && indice(ini, d) in 0 until 42 }

        // Cuántas semanas entran: con poco alto, solo la del foco.
        val foco = indice(ini, sel ?: hoy).coerceIn(0, 41) / 7
        val todas = alto <= 0 || alto >= 280
        for (w in 0 until 6) {
            v.setViewVisibility(ids.semana[w], if (todas || w == foco) View.VISIBLE else View.GONE)
        }
        val semanas = if (todas) 6 else 1

        for (i in 0 until 42) {
            val d = ini.plusDays(i.toLong())
            val o = dias.optJSONObject(i) ?: JSONObject()
            v.setTextViewText(ids.numero[i], d.dayOfMonth.toString())
            val color = when {
                d == hoy -> R.color.w_sobre_color
                d.monthValue != mes -> R.color.w_suave
                else -> R.color.w_texto
            }
            v.setTextColor(ids.numero[i], ctx.getColor(color))
            v.setInt(
                ids.celda[i],
                "setBackgroundResource",
                when (d) {
                    hoy -> R.drawable.w_dia_hoy
                    sel -> R.drawable.w_dia_sel
                    else -> 0
                },
            )
            val punto = when {
                o.optInt("v") > 0 -> R.drawable.w_punto_rojo
                o.optInt("n") > 0 -> R.drawable.w_punto_azul
                o.optInt("e") > 0 -> R.drawable.w_punto_verde
                else -> 0
            }
            if (punto == 0) {
                v.setViewVisibility(ids.punto[i], View.INVISIBLE)
            } else {
                v.setViewVisibility(ids.punto[i], View.VISIBLE)
                v.setImageViewResource(ids.punto[i], punto)
            }
            v.setOnClickPendingIntent(ids.celda[i], WidgetsMatix.local(ctx, "cal_dia", d.toString()))
        }

        v.setViewVisibility(R.id.cal_hoy_btn, if (sel != null) View.VISIBLE else View.GONE)
        if (sel != null) {
            v.setOnClickPendingIntent(R.id.cal_hoy_btn, WidgetsMatix.local(ctx, "cal_dia", sel.toString()))
        }

        // La lista: lo urgente o el día elegido, sin lo marcado que sigue en cola.
        data class Fila(val titulo: String, val sub: String, val payload: String, val color: String, val urgente: Boolean)
        val filas = mutableListOf<Fila>()
        var mas = 0
        if (sel == null) {
            val u = cal.optJSONArray("u") ?: JSONArray()
            for (k in 0 until u.length()) {
                val o = u.optJSONObject(k) ?: continue
                filas.add(Fila(o.optString("t"), o.optString("s"), o.optString("p"), "", o.optString("k") == "v"))
            }
            mas = cal.optInt("um")
            v.setTextViewText(R.id.cal_lista_eti, "Lo urgente")
        } else {
            val o = dias.optJSONObject(indice(ini, sel)) ?: JSONObject()
            val items = o.optJSONArray("it") ?: JSONArray()
            for (k in 0 until items.length()) {
                val x = items.optJSONObject(k) ?: continue
                filas.add(Fila(x.optString("t"), x.optString("h"), x.optString("p"), x.optString("c"), false))
            }
            mas = o.optInt("mas")
            v.setTextViewText(R.id.cal_lista_eti, diaLargo(sel))
        }
        val visibles = filas.filter { f ->
            val t = tarea(f.payload)
            t.isEmpty() || !(WidgetsMatix.pendiente(p, "completar", t) || WidgetsMatix.pendiente(p, "posponer", t))
        }
        // Unas 40 dp por fila tras el encabezado y las semanas.
        val caben = if (alto <= 0) 4 else ((alto - 70 - semanas * 32 - 24) / 40).coerceIn(1, 6)
        v.setViewVisibility(R.id.cal_lista_eti, View.VISIBLE)
        for (k in 0 until 6) {
            val f = visibles.getOrNull(k)
            if (f == null || k >= caben) {
                v.setViewVisibility(ids.fila[k], View.GONE)
                continue
            }
            v.setViewVisibility(ids.fila[k], View.VISIBLE)
            v.setTextViewText(ids.titulo[k], f.titulo)
            v.setTextViewText(ids.sub[k], f.sub)
            v.setTextColor(ids.sub[k], ctx.getColor(if (f.urgente) R.color.w_rojo else R.color.w_suave))
            v.setOnClickPendingIntent(ids.fila[k], WidgetsMatix.abrir(ctx, f.payload.ifEmpty { "hoy" }, id * 100 + 10 + k))
            val t = tarea(f.payload)
            if (t.isNotEmpty()) {
                v.setViewVisibility(ids.check[k], View.VISIBLE)
                v.setViewVisibility(ids.barra[k], View.GONE)
                v.setImageViewResource(ids.check[k], if (f.urgente) R.drawable.w_check_rojo else R.drawable.w_check)
                v.setOnClickPendingIntent(ids.check[k], WidgetsMatix.accion(ctx, "completar", t, f.titulo))
            } else {
                v.setViewVisibility(ids.check[k], View.GONE)
                v.setViewVisibility(ids.barra[k], View.VISIBLE)
                v.setInt(ids.barra[k], "setBackgroundResource", WidgetsMatix.barra(f.color))
            }
        }
        val fuera = (visibles.size - minOf(visibles.size, caben)) + mas
        v.setViewVisibility(R.id.cal_mas, if (fuera > 0) View.VISIBLE else View.GONE)
        v.setTextViewText(R.id.cal_mas, "+$fuera más")
        v.setOnClickPendingIntent(R.id.cal_mas, WidgetsMatix.abrir(ctx, if (sel == null) "hoy" else "calendario", id * 100 + 2))

        val vacio = visibles.isEmpty()
        v.setViewVisibility(R.id.cal_vacio, if (vacio) View.VISIBLE else View.GONE)
        if (vacio) {
            v.setTextViewText(
                R.id.cal_vacio,
                if (sel == null) "Nada urgente. Vas al día." else "Nada ese día.",
            )
            v.setOnClickPendingIntent(R.id.cal_vacio, WidgetsMatix.abrir(ctx, "anotar:tarea", id * 100 + 3))
        }
        WidgetsMatix.pintarDeshacer(ctx, v, p, R.id.cal_deshacer, R.id.cal_deshacer_txt, R.id.cal_deshacer_btn)
        return v
    }

    private fun indice(ini: LocalDate, d: LocalDate): Int = ChronoUnit.DAYS.between(ini, d).toInt()

    private fun tarea(payload: String): String =
        if (payload.startsWith("tarea:")) payload.removePrefix("tarea:") else ""

    private fun diaLargo(d: LocalDate): String {
        val dias = arrayOf("lun", "mar", "mié", "jue", "vie", "sáb", "dom")
        val meses = arrayOf("ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic")
        return "${dias[d.dayOfWeek.value - 1]} ${d.dayOfMonth} ${meses[d.monthValue - 1]}"
    }

    /** Ids de las vistas repetidas (generadas en el layout con sufijo). */
    private class Ids(ctx: Context) {
        private val r = ctx.resources
        private val pkg = ctx.packageName
        private fun id(n: String): Int = r.getIdentifier(n, "id", pkg)
        val semana = IntArray(6) { id("cal_w_$it") }
        val celda = IntArray(42) { id("cal_c_$it") }
        val numero = IntArray(42) { id("cal_n_$it") }
        val punto = IntArray(42) { id("cal_p_$it") }
        val fila = IntArray(6) { id("cal_u_$it") }
        val check = IntArray(6) { id("cal_uk_$it") }
        val barra = IntArray(6) { id("cal_ub_$it") }
        val titulo = IntArray(6) { id("cal_ut_$it") }
        val sub = IntArray(6) { id("cal_us_$it") }
    }
}
