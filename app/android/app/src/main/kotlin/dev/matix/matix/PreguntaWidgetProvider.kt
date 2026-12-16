package dev.matix.matix

import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews

/**
 * Widget "Pregúntale a Matix": el texto abre el asistente para escribir y el
 * micrófono lo abre escuchando. La app decide adónde va según el flag del
 * asistente sin IA (`asistente` / `asistente:voz` en main.dart).
 */
class PreguntaWidgetProvider : WidgetMatix() {
    override fun pintar(ctx: Context, id: Int, p: SharedPreferences, ancho: Int, alto: Int): RemoteViews {
        val v = RemoteViews(ctx.packageName, R.layout.widget_pregunta)
        val asistente = WidgetsMatix.s(p, "preg_asistente") == "1"
        v.setTextViewText(R.id.preg_texto, if (asistente) "Pregúntale a Matix" else "Anota o pregúntale a Matix")
        v.setOnClickPendingIntent(R.id.preg_root, WidgetsMatix.abrir(ctx, "asistente", id * 16 + 1))
        v.setOnClickPendingIntent(R.id.preg_mic, WidgetsMatix.abrir(ctx, "asistente:voz", id * 16 + 2))
        return v
    }
}
