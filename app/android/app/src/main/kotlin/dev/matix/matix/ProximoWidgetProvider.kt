package dev.matix.matix

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent

/**
 * Widget "Próximo": una sola cosa (lo que toca ahora o lo siguiente) con cuánto
 * falta, y Hecho de un toque si es una tarea (sin abrir la app: va a la cola).
 *
 * El nativo SOLO pinta las claves que empuja Dart (`WidgetService`, con la
 * misma lógica de la pantalla Hoy). Sin lógica de negocio aquí.
 */
class ProximoWidgetProvider : WidgetMatix() {
    override fun pintar(ctx: Context, id: Int, p: SharedPreferences, ancho: Int, alto: Int): RemoteViews {
        val v = RemoteViews(ctx.packageName, R.layout.widget_proximo)
        val s = { k: String -> WidgetsMatix.s(p, k) }
        val vacio = s("vacio").ifEmpty { "1" } != "0"
        val hay = s("prox_hay") == "1"
        val sinPend = s("sin_pendientes") == "1"
        val payload = s("prox_payload").ifEmpty { "hoy" }
        val tareaId = if (payload.startsWith("tarea:")) payload.removePrefix("tarea:") else ""
        val hecha = WidgetsMatix.pendiente(p, "completar", tareaId)

        v.setOnClickPendingIntent(R.id.prox_root, WidgetsMatix.abrir(ctx, payload, id * 16))
        if (vacio || !hay || hecha) {
            v.setViewVisibility(R.id.prox_content, View.GONE)
            v.setViewVisibility(R.id.prox_bar, View.GONE)
            v.setViewVisibility(R.id.prox_hecho, View.GONE)
            v.setViewVisibility(R.id.prox_empty, View.VISIBLE)
            v.setTextViewText(
                R.id.prox_empty,
                when {
                    hecha -> "Listo. Abre Matix para ver lo que sigue."
                    sinPend -> "Todo hecho por hoy."
                    else -> "Abre Matix para ver tu día"
                },
            )
            return v
        }
        v.setViewVisibility(R.id.prox_content, View.VISIBLE)
        v.setViewVisibility(R.id.prox_bar, View.VISIBLE)
        v.setViewVisibility(R.id.prox_empty, View.GONE)
        val rel = s("prox_rel")
        v.setTextViewText(R.id.prox_rel, rel.ifEmpty { "Lo que sigue" })
        v.setTextViewText(R.id.prox_titulo, s("prox_titulo"))
        val hora = s("prox_hora")
        val sub = s("prox_sub")
        v.setTextViewText(R.id.prox_sub, listOf(hora, sub).filter { it.isNotEmpty() }.joinToString(" · "))
        v.setInt(R.id.prox_bar, "setBackgroundResource", WidgetsMatix.barra(s("prox_color")))

        // Hecho: solo tareas y si hay espacio (en 2x1 se toca la fila).
        val conBoton = tareaId.isNotEmpty() && (ancho == 0 || ancho >= 220)
        v.setViewVisibility(R.id.prox_hecho, if (conBoton) View.VISIBLE else View.GONE)
        if (conBoton) {
            v.setOnClickPendingIntent(R.id.prox_hecho, WidgetsMatix.accion(ctx, "completar", tareaId))
        }
        return v
    }
}

/**
 * PendingIntent que lanza Matix con el payload del ítem (deep link). El lado
 * Flutter lo recibe vía `HomeWidget.widgetClicked` / `initiallyLaunched`.
 *
 * Usamos un `requestCode` ÚNICO por ítem: el helper del plugin
 * (`HomeWidgetLaunchIntent.getActivity`) hardcodea requestCode=0 y con
 * FLAG_UPDATE_CURRENT todos los botones terminaban con el último payload.
 * Mantenemos la ACCIÓN del plugin para que reconozca el launch.
 */
internal fun deepLink(context: Context, payload: String, requestCode: Int): PendingIntent {
    val uri = Uri.parse("matixwidget://abrir")
        .buildUpon()
        .appendQueryParameter("payload", payload)
        .build()
    val intent = Intent(context, MainActivity::class.java).apply {
        action = HomeWidgetLaunchIntent.HOME_WIDGET_LAUNCH_ACTION
        data = uri
    }
    var flags = PendingIntent.FLAG_UPDATE_CURRENT
    if (Build.VERSION.SDK_INT >= 23) {
        flags = flags or PendingIntent.FLAG_IMMUTABLE
    }
    return PendingIntent.getActivity(context, requestCode, intent, flags)
}
