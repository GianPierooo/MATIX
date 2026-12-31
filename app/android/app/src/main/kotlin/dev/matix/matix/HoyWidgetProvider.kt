package dev.matix.matix

import android.content.Context
import android.widget.RemoteViews

/**
 * Widget "Hoy": arriba lo importante de hoy (avisos de otras áreas con su
 * botón: Ya pagué, Hoy lo hice, +1 vaso), debajo lo próximo por hora con Hecho
 * de un toque en las tareas. Los botones van a la cola (sin abrir la app) y la
 * fila se pinta ya resuelta mientras sube.
 *
 * Según el alto entran más o menos filas; lo importante solo aparece si queda
 * espacio para dos filas del día.
 */
class HoyWidgetProvider : WidgetMatix() {

    private class Imp(val fila: Int, val titulo: Int, val detalle: Int, val btn: Int)

    private val imps = listOf(
        Imp(R.id.hoy_imp_0, R.id.hoy_imp_titulo_0, R.id.hoy_imp_detalle_0, R.id.hoy_imp_btn_0),
        Imp(R.id.hoy_imp_1, R.id.hoy_imp_titulo_1, R.id.hoy_imp_detalle_1, R.id.hoy_imp_btn_1),
    )

    override fun pintar(ctx: Context, id: Int, p: DatosWidgets, ancho: Int, alto: Int): RemoteViews {
        val abrirHoy = { WidgetsMatix.abrir(ctx, "hoy", id * 16 + 15) }
        val sinDatos = p.s("vacio").ifEmpty { "1" } != "0"
        val chico = esChico(ancho)

        // Lo importante (sin los que ya se tocaron) y lo del día (sin las
        // tareas ya marcadas Hecho que siguen en cola).
        val nImp = (p.s("imp_count").toIntOrNull() ?: 0).coerceAtMost(imps.size)
        val importantes = (0 until nImp).filter { !WidgetsMatix.pendiente(p, "aviso", p.s("imp_${it}_id")) }
        val count = p.s("hoy_count").toIntOrNull() ?: 0
        val items = (0 until count).filter { i ->
            val pl = p.s("hoy_${i}_payload")
            !(pl.startsWith("tarea:") && WidgetsMatix.pendiente(p, "completar", pl.removePrefix("tarea:")))
        }
        // Matix: la pose que manda Dart; duerme de noche y celebra si lo
        // último de hoy se marcó Hecho desde el widget (sigue en cola).
        val nada = importantes.isEmpty() && items.isEmpty()
        val base = p.s("hoy_pose").ifEmpty { if (sinDatos) "visor-vacio" else "feliz" }
        val pose = when {
            base == "visor-vacio" -> base
            WidgetsMatix.esNoche(p) -> "duerme"
            nada -> "celebra"
            else -> base
        }
        val deshacer = WidgetsMatix.deshacerActivo(p)
        if (sinDatos || (nada && deshacer == null)) {
            return vacio(
                ctx, p, ancho, alto, R.drawable.w_fondo_azul, pose,
                if (sinDatos) "Tu día aparece aquí" else "Todo hecho por hoy",
                if (sinDatos) "Abre Matix una vez" else p.s("manana_txt").ifEmpty { "Descansa, te lo ganaste" },
                abrirHoy,
            )
        }
        if (esBajo(alto)) {
            val i = items.firstOrNull()
            val titulo = if (i != null) p.s("hoy_${i}_titulo") else p.s("imp_${importantes.firstOrNull() ?: 0}_titulo")
            val v = barra(
                ctx, p, ancho, R.drawable.w_fondo_azul, WidgetsMatix.pose(pose),
                eti = listOf("Hoy", if (i != null) p.s("hoy_${i}_hora") else "").filter { it.isNotEmpty() }.distinct().joinToString(" · "),
                hero = titulo.ifEmpty { "Todo hecho" }, abrir = abrirHoy,
            )
            v.setTextViewTextSize(R.id.barra_hero, android.util.TypedValue.COMPLEX_UNIT_DIP, 17f)
            return v
        }

        val v = RemoteViews(ctx.packageName, R.layout.widget_hoy)
        v.toque(p, R.id.w_root, abrirHoy)
        v.setImageViewResource(R.id.hoy_matix, WidgetsMatix.pose(pose))
        val conDeshacer = WidgetsMatix.pintarDeshacer(ctx, v, p)

        // El espacio, en dp: 24 de márgenes, 38 del encabezado.
        val libre = (if (alto <= 0) 250 else alto) - 62 - (if (conDeshacer) 40 else 0)
        val filasMin = items.size.coerceAtMost(2) * ALTO_FILA
        val cabenImp = importantes.indices.count { (it + 1) * ALTO_IMP + filasMin <= libre }
        imps.forEachIndexed { k, w ->
            val i = importantes.getOrNull(k)?.takeIf { k < cabenImp }
            v.ver(w.fila, i != null)
            if (i == null) return@forEachIndexed
            v.setTextViewText(w.titulo, p.s("imp_${i}_titulo"))
            v.texto(w.detalle, p.s("imp_${i}_detalle"))
            v.toque(p, w.fila) { WidgetsMatix.abrir(ctx, p.s("imp_${i}_ruta").ifEmpty { "hoy" }, id * 16 + 8 + k) }
            val accion = p.s("imp_${i}_accion")
            v.boton(
                ctx, p, w.btn,
                if (accion.isEmpty() || chico) null
                else BotonWidget(accion, fondoArea(p.s("imp_${i}_area"))) {
                    WidgetsMatix.accion(ctx, "aviso", p.s("imp_${i}_id"))
                },
            )
        }
        val cabenFilas = ((libre - cabenImp * ALTO_IMP) / ALTO_FILA).coerceIn(0, FilasWidget.hoy.size)
        FilasWidget.hoy.forEachIndexed { k, f ->
            val i = items.getOrNull(k)?.takeIf { k < cabenFilas }
            if (i == null) {
                v.ver(f.row, false)
                return@forEachIndexed
            }
            val sub = p.s("hoy_${i}_rel").ifEmpty { p.s("hoy_${i}_sub") }
            f.pintar(
                ctx, v, p, id * 16 + k, chico,
                titulo = p.s("hoy_${i}_titulo"), sub = sub, hora = p.s("hoy_${i}_hora"),
                payload = p.s("hoy_${i}_payload").ifEmpty { "hoy" }, color = p.s("hoy_${i}_color"),
                urgente = p.s("hoy_${i}_sub") == "Atrasada",
            )
        }
        v.texto(R.id.hoy_nada, if (items.isEmpty()) "Nada más por hoy." else "")
        val mas = (items.size - minOf(items.size, cabenFilas)) +
            (importantes.size - cabenImp) + (p.s("hoy_overflow_n").toIntOrNull() ?: 0)
        v.setTextViewText(
            R.id.hoy_fecha,
            listOf(p.s("fecha").takeIf { !chico } ?: "", if (mas > 0) "+$mas más" else "")
                .filter { it.isNotEmpty() }.joinToString(" · "),
        )
        return v
    }

    private fun fondoArea(area: String): Int = when (area) {
        "plata" -> R.drawable.w_btn_verde
        "comida" -> R.drawable.w_btn_teal
        "sueno", "metas" -> R.drawable.w_btn_morado
        "entreno" -> R.drawable.w_btn_naranja
        "tareas" -> R.drawable.w_btn_rojo
        else -> R.drawable.w_btn_azul
    }

    private companion object {
        const val ALTO_FILA = 42
        const val ALTO_IMP = 58
    }
}
