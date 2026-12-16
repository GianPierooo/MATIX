package dev.matix.matix

import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews

/**
 * Widget "Metas": la meta más atrasada (la de la tarjeta Tus metas de Hoy), su
 * barra y su racha. Hoy sí corre el aviso "Hoy lo hice" de Metas sin abrir la
 * app; tocar el resto abre la meta.
 */
class MetaWidgetProvider : WidgetMatix() {
    override fun pintar(ctx: Context, id: Int, p: SharedPreferences, ancho: Int, alto: Int): RemoteViews {
        val v = RemoteViews(ctx.packageName, R.layout.widget_meta)
        val s = { k: String -> WidgetsMatix.s(p, k) }
        if (s("meta_hay") != "1") {
            v.setTextViewText(R.id.meta_eti, "Metas")
            v.setTextViewText(R.id.meta_titulo, "Vas al día con tus metas")
            v.setTextViewText(R.id.meta_detalle, "")
            v.setTextViewText(R.id.meta_racha, "")
            v.setViewVisibility(R.id.meta_barra, View.GONE)
            v.setViewVisibility(R.id.meta_barra_ok, View.GONE)
            v.setViewVisibility(R.id.meta_btn, View.GONE)
            v.setViewVisibility(R.id.meta_hecho, View.GONE)
            v.setOnClickPendingIntent(R.id.meta_root, WidgetsMatix.abrir(ctx, "metas", id * 16 + 1))
            return v
        }
        val atrasada = s("meta_atrasada") == "1"
        val chico = ancho in 1..219
        v.setTextViewText(R.id.meta_eti, if (atrasada && !chico) "Tu meta más atrasada" else "Meta")
        v.setTextViewText(R.id.meta_titulo, s("meta_titulo"))
        v.setTextViewText(R.id.meta_detalle, s("meta_detalle"))
        v.setTextViewText(R.id.meta_racha, s("meta_racha"))
        val progreso = s("meta_progreso").toIntOrNull() ?: 0
        val barra = if (atrasada) R.id.meta_barra else R.id.meta_barra_ok
        val otra = if (atrasada) R.id.meta_barra_ok else R.id.meta_barra
        v.setViewVisibility(barra, View.VISIBLE)
        v.setViewVisibility(otra, View.GONE)
        v.setProgressBar(barra, 100, progreso, false)
        v.setOnClickPendingIntent(R.id.meta_root, WidgetsMatix.abrir(ctx, "meta:${s("meta_id")}", id * 16 + 1))

        val avisoId = s("meta_aviso_id")
        when {
            avisoId.isEmpty() -> {
                v.setViewVisibility(R.id.meta_btn, View.GONE)
                v.setViewVisibility(R.id.meta_hecho, View.GONE)
            }
            WidgetsMatix.pendiente(p, "aviso", avisoId) -> {
                v.setViewVisibility(R.id.meta_btn, View.GONE)
                v.setViewVisibility(R.id.meta_hecho, View.VISIBLE)
            }
            else -> {
                v.setViewVisibility(R.id.meta_hecho, View.GONE)
                v.setViewVisibility(R.id.meta_btn, View.VISIBLE)
                v.setOnClickPendingIntent(R.id.meta_btn, WidgetsMatix.accion(ctx, "aviso", avisoId))
            }
        }
        return v
    }
}
