package dev.matix.matix

import android.content.Context
import android.view.View
import android.widget.RemoteViews

/**
 * Widget "Pregúntale a Matix": el texto abre el asistente para escribir y el
 * micrófono lo abre escuchando. La app decide adónde va según el flag del
 * asistente sin IA (`asistente` / `asistente:voz` en main.dart).
 */
class PreguntaWidgetProvider : WidgetMatix() {
    override fun pintar(ctx: Context, id: Int, p: DatosWidgets, ancho: Int, alto: Int): RemoteViews {
        val v = RemoteViews(ctx.packageName, R.layout.widget_pregunta)
        val asistente = p.s("preg_asistente") == "1"
        val chico = esChico(ancho)
        v.setTextViewText(R.id.preg_texto, if (asistente) "Pregúntale a Matix" else "Anota con Matix")
        v.setTextViewText(R.id.preg_sub, if (asistente) "o anota algo" else "Escribe o habla")
        // Invisible y no fuera: sigue empujando el micrófono a la derecha.
        v.setViewVisibility(R.id.preg_col, if (chico) View.INVISIBLE else View.VISIBLE)
        if (WidgetsMatix.esNoche(p)) v.setImageViewResource(R.id.preg_matix, R.drawable.w_matix_duerme)
        else v.setImageViewResource(R.id.preg_matix, R.drawable.w_matix_feliz)
        v.toque(p, R.id.w_root) { WidgetsMatix.abrir(ctx, "asistente", id * 16 + 1) }
        v.toque(p, R.id.preg_mic) { WidgetsMatix.abrir(ctx, "asistente:voz", id * 16 + 2) }
        return v
    }
}
