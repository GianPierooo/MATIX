package dev.matix.matix

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import org.json.JSONArray

/**
 * Widget "Siguiente" (antes Próximo): lo que toca ahora, con cuenta regresiva
 * nativa ([android.widget.Chronometer]: el launcher la mueve solo, sin
 * despertar a la app), y Hecho, Posponer y Siguiente.
 *
 * Dart deja la lista de lo que queda de hoy (`sig_json`, con la lógica de la
 * pantalla Hoy). El nativo solo elige cuál mostrar: salta lo ya marcado o
 * pospuesto que sigue en cola, lo que se pasó con "Siguiente" hoy y lo que ya
 * terminó. Así, al marcar, entra solo el que sigue, y al terminar un evento la
 * alarma de [WidgetsMatix.programarReloj] repinta y pasa al próximo.
 */
class ProximoWidgetProvider : WidgetMatix() {

    private data class Item(
        val titulo: String,
        val sub: String,
        val hora: String,
        val color: String,
        val payload: String,
        val inicio: Long,
        val fin: Long,
    ) {
        val tareaId: String get() = if (payload.startsWith("tarea:")) payload.removePrefix("tarea:") else ""
    }

    override fun pintar(ctx: Context, id: Int, p: SharedPreferences, ancho: Int, alto: Int): RemoteViews {
        val v = RemoteViews(ctx.packageName, R.layout.widget_proximo)
        val s = { k: String -> WidgetsMatix.s(p, k) }
        val ahora = System.currentTimeMillis()
        val vacio = s("vacio").ifEmpty { "1" } != "0"
        val saltados = WidgetsMatix.saltados(p)
        val lista = items(s("sig_json")).filter { x ->
            val t = x.tareaId
            val marcada = t.isNotEmpty() &&
                (WidgetsMatix.pendiente(p, "completar", t) || WidgetsMatix.pendiente(p, "posponer", t))
            val termino = (x.fin in 1..ahora) ||
                (x.fin == 0L && x.inicio > 0 && t.isEmpty() && ahora - x.inicio > MEDIA_HORA)
            !marcada && !termino && x.payload !in saltados
        }
        val deshacer = WidgetsMatix.pintarDeshacer(
            ctx, v, p, R.id.prox_deshacer, R.id.prox_deshacer_txt, R.id.prox_deshacer_btn,
        )
        val chico = alto in 1..99

        val x = lista.firstOrNull()
        if (vacio || x == null) {
            v.setViewVisibility(R.id.prox_fila, View.GONE)
            v.setViewVisibility(R.id.prox_botones, View.GONE)
            v.setViewVisibility(R.id.prox_empty_box, View.VISIBLE)
            v.setOnClickPendingIntent(R.id.prox_root, WidgetsMatix.abrir(ctx, "hoy", id * 16))
            val manana = s("manana_txt")
            v.setTextViewText(
                R.id.prox_empty,
                when {
                    vacio -> "Abre Matix para ver tu día"
                    saltados.isNotEmpty() -> "Pasaste todo lo de hoy."
                    else -> "Nada más por hoy."
                },
            )
            v.setImageViewResource(
                R.id.prox_matix,
                WidgetsMatix.pose(
                    when {
                        vacio -> "visor-vacio"
                        WidgetsMatix.esNoche(p) -> "duerme"
                        else -> "celebra"
                    },
                ),
            )
            v.setViewVisibility(R.id.prox_manana, if (manana.isEmpty() || chico) View.GONE else View.VISIBLE)
            v.setTextViewText(R.id.prox_manana, manana)
            val conAnotar = !vacio && (ancho == 0 || ancho >= 220)
            v.setViewVisibility(R.id.prox_anotar, if (conAnotar) View.VISIBLE else View.GONE)
            if (conAnotar) {
                v.setOnClickPendingIntent(R.id.prox_anotar, WidgetsMatix.abrir(ctx, "anotar:tarea", id * 16 + 5))
            }
            return v
        }

        v.setViewVisibility(R.id.prox_empty_box, View.GONE)
        v.setViewVisibility(R.id.prox_fila, View.VISIBLE)
        v.setOnClickPendingIntent(R.id.prox_root, WidgetsMatix.abrir(ctx, x.payload, id * 16))
        v.setTextViewText(R.id.prox_titulo, x.titulo)
        v.setTextViewText(R.id.prox_sub, listOf(x.hora, x.sub).filter { it.isNotEmpty() }.joinToString(" · "))
        v.setInt(R.id.prox_bar, "setBackgroundResource", WidgetsMatix.barra(x.color))
        v.setTextViewText(R.id.prox_pos, if (lista.size > 1) "1 de ${lista.size}" else "")

        // Cuándo: cuenta regresiva hasta que empiece (o termine, si ya está en
        // curso) cuando falta poco; si falta mucho, la hora.
        val (eti, meta) = when {
            x.inicio > ahora -> "Empieza en" to x.inicio
            x.inicio > 0 && x.fin > ahora -> "Ahora · termina en" to x.fin
            x.inicio > 0 && x.tareaId.isNotEmpty() -> "Desde las ${WidgetsMatix.hora(x.inicio)}" to 0L
            x.inicio > 0 -> "Ahora" to 0L
            else -> "Cuando puedas" to 0L
        }
        if (meta > 0 && meta - ahora <= TRES_HORAS) {
            v.setTextViewText(R.id.prox_rel, eti)
            v.setViewVisibility(R.id.prox_crono, View.VISIBLE)
            v.setChronometer(R.id.prox_crono, SystemClock.elapsedRealtime() + (meta - ahora), null, true)
            v.setChronometerCountDown(R.id.prox_crono, true)
        } else {
            v.setViewVisibility(R.id.prox_crono, View.GONE)
            v.setTextViewText(
                R.id.prox_rel,
                if (meta > 0) "${if (meta == x.inicio) "A las" else "Hasta las"} ${WidgetsMatix.hora(meta)}" else eti,
            )
        }

        // Botones: Hecho y Posponer en tareas; Siguiente si hay otro después.
        val t = x.tareaId
        val conBotones = !chico && !deshacer && (t.isNotEmpty() || lista.size > 1)
        v.setViewVisibility(R.id.prox_botones, if (conBotones) View.VISIBLE else View.GONE)
        if (conBotones) {
            v.setViewVisibility(R.id.prox_hecho, if (t.isNotEmpty()) View.VISIBLE else View.GONE)
            v.setViewVisibility(R.id.prox_posponer, if (t.isNotEmpty()) View.VISIBLE else View.GONE)
            v.setViewVisibility(R.id.prox_saltar, if (lista.size > 1) View.VISIBLE else View.GONE)
            if (t.isNotEmpty()) {
                v.setOnClickPendingIntent(R.id.prox_hecho, WidgetsMatix.accion(ctx, "completar", t, x.titulo))
                v.setOnClickPendingIntent(R.id.prox_posponer, WidgetsMatix.accion(ctx, "posponer", t))
            }
            if (lista.size > 1) {
                v.setOnClickPendingIntent(R.id.prox_saltar, WidgetsMatix.local(ctx, "saltar", x.payload))
            }
        }
        return v
    }

    private fun items(json: String): List<Item> = try {
        val a = JSONArray(json.ifEmpty { "[]" })
        (0 until a.length()).mapNotNull { k ->
            val o = a.optJSONObject(k) ?: return@mapNotNull null
            Item(
                titulo = o.optString("t"),
                sub = o.optString("s"),
                hora = o.optString("h"),
                color = o.optString("c"),
                payload = o.optString("p").ifEmpty { "hoy" },
                inicio = o.optLong("i"),
                fin = o.optLong("f"),
            )
        }
    } catch (_: Exception) {
        emptyList()
    }

    private companion object {
        const val MEDIA_HORA = 30 * 60_000L
        const val TRES_HORAS = 3 * 3_600_000L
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
