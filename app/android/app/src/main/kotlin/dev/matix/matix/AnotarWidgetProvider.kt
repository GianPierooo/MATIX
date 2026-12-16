package dev.matix.matix

import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews

/**
 * Widget "Anotar": Tarea, Gasto, Agua y Voz. Cada uno abre la hoja de anotar
 * ya puesta en su área (payload `anotar:<tipo>`); Voz la abre escuchando.
 */
class AnotarWidgetProvider : WidgetMatix() {
    override fun pintar(ctx: Context, id: Int, p: SharedPreferences, ancho: Int, alto: Int): RemoteViews {
        val v = RemoteViews(ctx.packageName, R.layout.widget_anotar)
        val conNombres = ancho == 0 || ancho >= 220
        val vis = if (conNombres) View.VISIBLE else View.GONE
        listOf(R.id.anotar_eti_tarea, R.id.anotar_eti_gasto, R.id.anotar_eti_agua, R.id.anotar_eti_voz)
            .forEach { v.setViewVisibility(it, vis) }
        v.setOnClickPendingIntent(R.id.anotar_tarea, WidgetsMatix.abrir(ctx, "anotar:tarea", id * 16 + 1))
        v.setOnClickPendingIntent(R.id.anotar_gasto, WidgetsMatix.abrir(ctx, "anotar:gasto", id * 16 + 2))
        v.setOnClickPendingIntent(R.id.anotar_agua, WidgetsMatix.abrir(ctx, "anotar:agua", id * 16 + 3))
        v.setOnClickPendingIntent(R.id.anotar_voz, WidgetsMatix.abrir(ctx, "anotar:voz", id * 16 + 4))
        return v
    }
}
