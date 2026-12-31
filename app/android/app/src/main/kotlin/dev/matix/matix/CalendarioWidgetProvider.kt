package dev.matix.matix

import android.content.Context
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/**
 * Widget "Calendario + urgentes": el día en grande, el mes con un punto por
 * día (rojo si quedó algo atrasado, azul si hay tareas, verde si solo eventos)
 * y debajo lo urgente con Hecho de un toque.
 *
 * Tocar un día muestra ese día abajo (local, no sube nada); tocarlo de nuevo o
 * "Volver a hoy" vuelve a lo urgente. Con poco alto se ve solo la semana de hoy
 * o la del día elegido. Dart arma todo (`cal_json`, con la lógica de Hoy); aquí
 * solo se pinta, y lo que sigue en cola (Hecho) ya sale aplicado.
 */
class CalendarioWidgetProvider : WidgetMatix() {

    private class Item(
        val titulo: String,
        val sub: String,
        val hora: String,
        val payload: String,
        val color: String,
        val urgente: Boolean,
    )

    override fun pintar(ctx: Context, id: Int, p: DatosWidgets, ancho: Int, alto: Int): RemoteViews {
        val cal = json(p.s("cal_json"))
        val ini = fecha(cal?.optString("ini"))
        if (cal == null || ini == null) {
            return vacio(
                ctx, p, ancho, alto, R.drawable.w_fondo_azul, "visor-vacio",
                "Tu mes aparece aquí", "Abre Matix una vez",
                { WidgetsMatix.abrir(ctx, "hoy", id * 100 + 1) },
            )
        }
        val v = RemoteViews(ctx.packageName, R.layout.widget_calendario)
        v.toque(p, R.id.cal_header) { WidgetsMatix.abrir(ctx, "calendario", id * 100) }
        val dias = cal.optJSONArray("d") ?: JSONArray()
        val mes = cal.optInt("mesn")
        // Hoy real (pasada la medianoche, aunque la foto sea de ayer).
        val hoy = LocalDate.parse(WidgetsMatix.hoyIso())
        val sel = fecha(p.s("cal_sel"))?.takeIf { it != hoy && indice(ini, it) in 0..41 }
        v.setTextViewText(R.id.cal_num, hoy.dayOfMonth.toString())
        v.setTextViewText(R.id.cal_dia, DIAS[hoy.dayOfWeek.value - 1])
        v.setTextViewText(R.id.cal_mes, cal.optString("mes", "Calendario"))

        // Las semanas del mes que existen (4 a 6) o, con poco alto, la del foco.
        val delMes = (0..5).filter { s -> (0..6).any { ini.plusDays(s * 7L + it).monthValue == mes } }
        val todas = alto <= 0 || alto >= FIJO + delMes.size * SEMANA + FILA
        val foco = indice(ini, sel ?: hoy).coerceIn(0, 41) / 7
        val semanas = if (todas) delMes else listOf(foco)
        for (s in 0..5) {
            v.ver(FilasWidget.semanas[s], s in semanas)
            if (s in semanas) for (i in s * 7 until s * 7 + 7) dia(ctx, v, p, i, ini, hoy, sel, mes, dias)
        }

        // La lista: lo urgente o el día elegido, sin lo marcado que sigue en cola.
        val filas = mutableListOf<Item>()
        var mas: Int
        v.ver(R.id.cal_sel, sel != null)
        if (sel == null) {
            val u = cal.optJSONArray("u") ?: JSONArray()
            for (k in 0 until u.length()) {
                val o = u.optJSONObject(k) ?: continue
                filas.add(Item(o.optString("t"), o.optString("s"), "", o.optString("p"), "", o.optString("k") == "v"))
            }
            mas = cal.optInt("um")
        } else {
            val o = dias.optJSONObject(indice(ini, sel)) ?: JSONObject()
            val items = o.optJSONArray("it") ?: JSONArray()
            for (k in 0 until items.length()) {
                val x = items.optJSONObject(k) ?: continue
                filas.add(Item(x.optString("t"), "", x.optString("h"), x.optString("p"), x.optString("c"), false))
            }
            mas = o.optInt("mas")
            v.setTextViewText(R.id.cal_lista_eti, "${DIAS[sel.dayOfWeek.value - 1]} ${sel.dayOfMonth}")
            v.toque(p, R.id.cal_hoy_btn) { WidgetsMatix.local(ctx, "cal_dia", sel.toString()) }
        }
        val visibles = filas.filter { f ->
            val t = if (f.payload.startsWith("tarea:")) f.payload.removePrefix("tarea:") else ""
            t.isEmpty() || !(WidgetsMatix.pendiente(p, "completar", t) || WidgetsMatix.pendiente(p, "posponer", t))
        }
        val conDeshacer = WidgetsMatix.pintarDeshacer(ctx, v, p)
        val libre = (if (alto <= 0) 344 else alto) - FIJO - semanas.size * SEMANA -
            (if (sel != null) 34 else 0) - (if (conDeshacer) 40 else 0)
        val caben = (libre / FILA).coerceIn(0, FilasWidget.calendario.size)
        FilasWidget.calendario.forEachIndexed { k, f ->
            val x = visibles.getOrNull(k)?.takeIf { k < caben }
            if (x == null) {
                v.ver(f.row, false)
            } else {
                f.pintar(
                    ctx, v, p, id * 100 + 10 + k, false,
                    x.titulo, x.sub, x.hora, x.payload, x.color, x.urgente,
                )
            }
        }
        mas += visibles.size - minOf(visibles.size, caben)
        v.texto(R.id.cal_mas, if (mas > 0) "+$mas más" else "")
        v.toque(p, R.id.cal_mas) { WidgetsMatix.abrir(ctx, if (sel == null) "hoy" else "calendario", id * 100 + 2) }
        v.texto(
            R.id.cal_vacio,
            if (visibles.isNotEmpty() || libre < 24) "" else if (sel == null) "Nada urgente. Vas al día." else "Nada ese día.",
        )
        v.toque(p, R.id.cal_vacio) { WidgetsMatix.abrir(ctx, "anotar:tarea", id * 100 + 3) }
        return v
    }

    private fun dia(
        ctx: Context,
        v: RemoteViews,
        p: DatosWidgets,
        i: Int,
        ini: LocalDate,
        hoy: LocalDate,
        sel: LocalDate?,
        mes: Int,
        dias: JSONArray,
    ) {
        val d = ini.plusDays(i.toLong())
        val o = dias.optJSONObject(i)
        val vista = FilasWidget.dias[i]
        v.setTextViewText(vista, d.dayOfMonth.toString())
        v.color(
            ctx, vista,
            when {
                d == hoy -> R.color.w_sobre_color
                d.monthValue != mes -> R.color.w_suave
                else -> R.color.w_texto
            },
        )
        v.fondo(vista, if (d == hoy) R.drawable.w_dia_hoy else if (d == sel) R.drawable.w_dia_sel else 0)
        val punto = when {
            o == null || d == hoy -> R.drawable.w_punto_nada
            o.optInt("v") > 0 -> R.drawable.w_punto_rojo
            o.optInt("n") > 0 -> R.drawable.w_punto_azul
            o.optInt("e") > 0 -> R.drawable.w_punto_verde
            else -> R.drawable.w_punto_nada
        }
        v.setTextViewCompoundDrawables(vista, 0, 0, 0, punto)
        v.toque(p, vista) { WidgetsMatix.local(ctx, "cal_dia", d.toString()) }
    }

    private fun indice(ini: LocalDate, d: LocalDate): Int = ChronoUnit.DAYS.between(ini, d).toInt()

    private fun json(s: String): JSONObject? = try {
        JSONObject(s)
    } catch (_: Exception) {
        null
    }

    private fun fecha(s: String?): LocalDate? = try {
        LocalDate.parse(s)
    } catch (_: Exception) {
        null
    }

    private companion object {
        /** Márgenes (24), encabezado (40) e iniciales de los días (18), en dp. */
        const val FIJO = 82
        const val SEMANA = 28
        const val FILA = 42
        val DIAS = arrayOf("lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo")
    }
}
