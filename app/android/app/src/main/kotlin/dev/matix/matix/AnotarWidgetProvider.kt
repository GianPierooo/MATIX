package dev.matix.matix

import android.content.Context
import android.widget.RemoteViews

/**
 * Widget "Anotar": Tarea, Gasto, Agua y Voz. Cada uno abre la hoja de anotar
 * ya puesta en su área (payload `anotar:<tipo>`); Voz la abre escuchando.
 */
class AnotarWidgetProvider : WidgetMatix() {
    override fun pintar(ctx: Context, id: Int, p: DatosWidgets, ancho: Int, alto: Int): RemoteViews {
        val v = RemoteViews(ctx.packageName, R.layout.widget_anotar)
        val conNombres = (ancho == 0 || ancho >= 220) && (alto == 0 || alto >= 60)
        for (x in intArrayOf(R.id.anotar_eti_tarea, R.id.anotar_eti_gasto, R.id.anotar_eti_agua, R.id.anotar_eti_voz)) {
            v.ver(x, conNombres)
        }
        v.toque(p, R.id.anotar_tarea) { WidgetsMatix.abrir(ctx, "anotar:tarea", id * 16 + 1) }
        v.toque(p, R.id.anotar_gasto) { WidgetsMatix.abrir(ctx, "anotar:gasto", id * 16 + 2) }
        v.toque(p, R.id.anotar_agua) { WidgetsMatix.abrir(ctx, "anotar:agua", id * 16 + 3) }
        v.toque(p, R.id.anotar_voz) { WidgetsMatix.abrir(ctx, "anotar:voz", id * 16 + 4) }
        return v
    }
}
