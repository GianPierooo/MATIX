package dev.matix.matix

import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews

/**
 * Widget "Hoy": arriba lo importante de hoy (avisos de otras áreas con su botón:
 * Ya pagué, Hoy lo hice, +1 vaso), debajo lo próximo por hora con Hecho de un
 * toque en las tareas. Los botones van a la cola (sin abrir la app) y la fila se
 * pinta ya resuelta mientras sube.
 *
 * Responsive: según el alto entran más o menos filas; lo importante solo
 * aparece si hay espacio para al menos dos filas del día debajo.
 */
class HoyWidgetProvider : WidgetMatix() {

    private data class Imp(val fila: Int, val titulo: Int, val detalle: Int, val btn: Int)
    private data class Fila(val row: Int, val check: Int, val bar: Int, val titulo: Int, val sub: Int)

    private val imps = listOf(
        Imp(R.id.hoy_imp_0, R.id.hoy_imp_titulo_0, R.id.hoy_imp_detalle_0, R.id.hoy_imp_btn_0),
        Imp(R.id.hoy_imp_1, R.id.hoy_imp_titulo_1, R.id.hoy_imp_detalle_1, R.id.hoy_imp_btn_1),
    )
    private val filas = listOf(
        Fila(R.id.hoy_row_0, R.id.hoy_check_0, R.id.hoy_bar_0, R.id.hoy_titulo_0, R.id.hoy_sub_0),
        Fila(R.id.hoy_row_1, R.id.hoy_check_1, R.id.hoy_bar_1, R.id.hoy_titulo_1, R.id.hoy_sub_1),
        Fila(R.id.hoy_row_2, R.id.hoy_check_2, R.id.hoy_bar_2, R.id.hoy_titulo_2, R.id.hoy_sub_2),
        Fila(R.id.hoy_row_3, R.id.hoy_check_3, R.id.hoy_bar_3, R.id.hoy_titulo_3, R.id.hoy_sub_3),
    )

    override fun pintar(ctx: Context, id: Int, p: SharedPreferences, ancho: Int, alto: Int): RemoteViews {
        val v = RemoteViews(ctx.packageName, R.layout.widget_hoy)
        val s = { k: String -> WidgetsMatix.s(p, k) }
        val fecha = s("fecha")
        v.setTextViewText(R.id.hoy_fecha, if (fecha.isEmpty()) "Hoy" else "Hoy · $fecha")
        v.setTextViewText(R.id.hoy_actualizado, s("actualizado"))
        v.setOnClickPendingIntent(R.id.hoy_header, WidgetsMatix.abrir(ctx, "hoy", id * 16 + 15))

        // Espacio: unas 50 dp por fila tras el encabezado.
        val espacio = if (alto <= 0) 4 else ((alto - 40) / 50).coerceIn(1, 6)

        // Lo importante (sin los que ya se tocaron).
        val nImp = (s("imp_count").toIntOrNull() ?: 0).coerceAtMost(imps.size)
        val importantes = (0 until nImp).filter { i ->
            !WidgetsMatix.pendiente(p, "aviso", s("imp_${i}_id"))
        }
        val cabenImp = (espacio - 2).coerceIn(0, imps.size)
        imps.forEachIndexed { k, w ->
            val i = importantes.getOrNull(k)
            if (i == null || k >= cabenImp) {
                v.setViewVisibility(w.fila, View.GONE)
                return@forEachIndexed
            }
            v.setViewVisibility(w.fila, View.VISIBLE)
            v.setTextViewText(w.titulo, s("imp_${i}_titulo"))
            val det = s("imp_${i}_detalle")
            v.setTextViewText(w.detalle, det)
            v.setViewVisibility(w.detalle, if (det.isEmpty()) View.GONE else View.VISIBLE)
            v.setOnClickPendingIntent(
                w.fila,
                WidgetsMatix.abrir(ctx, s("imp_${i}_ruta").ifEmpty { "hoy" }, id * 16 + 8 + k),
            )
            val accion = s("imp_${i}_accion")
            if (accion.isEmpty()) {
                v.setViewVisibility(w.btn, View.GONE)
            } else {
                v.setViewVisibility(w.btn, View.VISIBLE)
                v.setTextViewText(w.btn, accion)
                v.setInt(w.btn, "setBackgroundResource", fondoArea(s("imp_${i}_area")))
                v.setOnClickPendingIntent(w.btn, WidgetsMatix.accion(ctx, "aviso", s("imp_${i}_id")))
            }
        }
        val usadosImp = minOf(importantes.size, cabenImp)

        // Lo del día (sin las tareas ya marcadas Hecho que siguen en cola).
        val vacio = s("vacio").ifEmpty { "1" } != "0"
        val sinPend = s("sin_pendientes") == "1"
        val count = (s("hoy_count").toIntOrNull() ?: 0).coerceAtMost(filas.size)
        val items = (0 until count).filter { i ->
            val pl = s("hoy_${i}_payload")
            !(pl.startsWith("tarea:") && WidgetsMatix.pendiente(p, "completar", pl.removePrefix("tarea:")))
        }
        val cabenFilas = (espacio - usadosImp).coerceIn(1, filas.size)
        filas.forEachIndexed { k, f ->
            val i = items.getOrNull(k)
            if (i == null || k >= cabenFilas) {
                v.setViewVisibility(f.row, View.GONE)
                return@forEachIndexed
            }
            v.setViewVisibility(f.row, View.VISIBLE)
            val pl = s("hoy_${i}_payload").ifEmpty { "hoy" }
            val hora = s("hoy_${i}_hora")
            val sub = s("hoy_${i}_sub")
            val rel = s("hoy_${i}_rel")
            v.setTextViewText(f.titulo, s("hoy_${i}_titulo"))
            v.setTextViewText(f.sub, listOf(hora, rel.ifEmpty { sub }).filter { it.isNotEmpty() }.joinToString(" · "))
            v.setOnClickPendingIntent(f.row, WidgetsMatix.abrir(ctx, pl, id * 16 + k))
            if (pl.startsWith("tarea:")) {
                v.setViewVisibility(f.check, View.VISIBLE)
                v.setViewVisibility(f.bar, View.GONE)
                v.setImageViewResource(
                    f.check,
                    if (sub == "Atrasada") R.drawable.w_check_rojo else R.drawable.w_check,
                )
                v.setOnClickPendingIntent(
                    f.check,
                    WidgetsMatix.accion(ctx, "completar", pl.removePrefix("tarea:"), s("hoy_${i}_titulo")),
                )
            } else {
                v.setViewVisibility(f.check, View.GONE)
                v.setViewVisibility(f.bar, View.VISIBLE)
                v.setInt(f.bar, "setBackgroundResource", WidgetsMatix.barra(s("hoy_${i}_color")))
            }
        }
        val mostradas = minOf(items.size, cabenFilas)
        val overflow = (items.size - mostradas) + (s("hoy_overflow_n").toIntOrNull() ?: 0)
        if (overflow > 0) {
            v.setViewVisibility(R.id.hoy_overflow, View.VISIBLE)
            v.setTextViewText(R.id.hoy_overflow, "+$overflow más")
            v.setOnClickPendingIntent(R.id.hoy_overflow, WidgetsMatix.abrir(ctx, "hoy", id * 16 + 14))
        } else {
            v.setViewVisibility(R.id.hoy_overflow, View.GONE)
        }

        WidgetsMatix.pintarDeshacer(ctx, v, p, R.id.hoy_deshacer, R.id.hoy_deshacer_txt, R.id.hoy_deshacer_btn)

        val nada = mostradas == 0 && usadosImp == 0
        v.setViewVisibility(R.id.hoy_vacio, if (nada) View.VISIBLE else View.GONE)
        if (nada) {
            v.setTextViewText(
                R.id.hoy_vacio,
                if (!vacio && (sinPend || count == 0 || items.isEmpty())) "Todo hecho por hoy." else "Abre Matix para ver tu día",
            )
            v.setOnClickPendingIntent(R.id.hoy_vacio, WidgetsMatix.abrir(ctx, "hoy", id * 16 + 13))
        }

        // Matix: la pose que manda Dart; duerme de noche y celebra si lo
        // último de hoy se marcó Hecho desde el widget (sigue en cola).
        val base = s("hoy_pose").ifEmpty { if (vacio) "visor-vacio" else "feliz" }
        val todoHecho = nada && !vacio && count > 0 && items.isEmpty()
        val pose = when {
            base == "visor-vacio" -> base
            WidgetsMatix.esNoche(p) -> "duerme"
            todoHecho -> "celebra"
            else -> base
        }
        v.setImageViewResource(R.id.hoy_matix, WidgetsMatix.pose(pose))
        return v
    }

    private fun fondoArea(area: String): Int = when (area) {
        "plata" -> R.drawable.w_btn_verde
        "comida" -> R.drawable.w_btn_teal
        "sueno", "metas" -> R.drawable.w_btn_morado
        "entreno" -> R.drawable.w_btn_ambar
        "tareas" -> R.drawable.w_btn_rojo
        else -> R.drawable.w_btn_azul
    }
}
