package dev.matix.matix

import android.content.Context
import android.widget.RemoteViews

/**
 * Widget "Meta": la meta más atrasada (la de la tarjeta Tus metas de Hoy), su
 * avance y su racha. Hoy sí corre el aviso "Hoy lo hice" de Metas sin abrir la
 * app; tocar el resto abre la meta.
 */
class MetaWidgetProvider : WidgetMatix() {
    override fun pintar(ctx: Context, id: Int, p: DatosWidgets, ancho: Int, alto: Int): RemoteViews {
        val hay = p.s("meta_hay")
        if (hay != "1") {
            return vacio(
                ctx, p, ancho, alto, R.drawable.w_fondo_morado,
                if (hay.isEmpty()) "visor-vacio" else "celebra",
                if (hay.isEmpty()) "Tu meta aparece aquí" else "Vas al día con tus metas",
                if (hay.isEmpty()) "Abre Matix una vez" else "Sigue así",
                { WidgetsMatix.abrir(ctx, "metas", id * 16 + 1) },
            )
        }
        val atrasada = p.s("meta_atrasada") == "1"
        val color = if (atrasada) R.color.w_ambar else R.color.w_morado
        val pct = p.s("meta_progreso").toIntOrNull() ?: 0
        val eti = p.s("meta_racha").ifEmpty { if (atrasada) "Meta atrasada" else "Tu meta" }
        val abrir = { WidgetsMatix.abrir(ctx, "meta:${p.s("meta_id")}", id * 16 + 1) }
        val aviso = p.s("meta_aviso_id")
        val boton = when {
            aviso.isEmpty() -> null
            WidgetsMatix.pendiente(p, "aviso", aviso) ->
                BotonWidget("Listo por hoy", R.drawable.w_btn_suave, R.color.w_texto, abrir)
            else -> BotonWidget("Hoy sí", R.drawable.w_btn_morado) { WidgetsMatix.accion(ctx, "aviso", aviso) }
        }
        if (esBajo(alto)) {
            return barra(
                ctx, p, ancho, R.drawable.w_fondo_morado, R.drawable.w_ic_meta,
                eti = p.s("meta_titulo"), hero = cifra("$pct%"), colorHero = color, boton = boton, abrir = abrir,
            )
        }
        // A tres celdas el anillo le quita el sitio al título: va el diseño chico.
        val chico = ancho in 1..299
        val v = RemoteViews(ctx.packageName, if (chico) R.layout.widget_meta_chico else R.layout.widget_meta)
        v.setTextViewText(R.id.meta_racha, eti)
        v.setTextViewText(R.id.meta_pct, cifra("$pct%"))
        v.setTextViewText(R.id.meta_titulo, p.s("meta_titulo"))
        v.texto(R.id.meta_detalle, if (chico && boton != null) "" else p.s("meta_detalle"))
        v.boton(ctx, p, R.id.meta_btn, boton)
        v.toque(p, R.id.w_root, abrir)
        if (chico) {
            v.color(ctx, R.id.meta_pct, color)
            v.setInt(R.id.meta_titulo, "setMaxLines", 2)
        } else v.anillo(ctx, 104, pct / 100f, color)
        return v
    }
}
