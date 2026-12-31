package dev.matix.matix

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.util.TypedValue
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
        val payload: String,
        val inicio: Long,
        val fin: Long,
    ) {
        val tareaId: String get() = if (payload.startsWith("tarea:")) payload.removePrefix("tarea:") else ""
    }

    override fun pintar(ctx: Context, id: Int, p: DatosWidgets, ancho: Int, alto: Int): RemoteViews {
        val ahora = System.currentTimeMillis()
        val sinDatos = p.s("vacio").ifEmpty { "1" } != "0"
        val saltados = WidgetsMatix.saltados(p)
        val lista = items(p.s("sig_json")).filter { x ->
            val t = x.tareaId
            val marcada = t.isNotEmpty() &&
                (WidgetsMatix.pendiente(p, "completar", t) || WidgetsMatix.pendiente(p, "posponer", t))
            val termino = (x.fin in 1..ahora) ||
                (x.fin == 0L && x.inicio > 0 && t.isEmpty() && ahora - x.inicio > MEDIA_HORA)
            !marcada && !termino && x.payload !in saltados
        }
        val chico = esChico(ancho)
        val x = lista.firstOrNull()
        if (sinDatos || x == null) {
            val deshacer = WidgetsMatix.deshacerActivo(p)
            return vacio(
                ctx, p, ancho, alto, R.drawable.w_fondo_azul,
                when {
                    sinDatos -> "visor-vacio"
                    WidgetsMatix.esNoche(p) -> "duerme"
                    else -> "celebra"
                },
                when {
                    sinDatos -> "Tu día aparece aquí"
                    saltados.isNotEmpty() -> "Pasaste todo lo de hoy"
                    else -> "Nada más por hoy"
                },
                if (sinDatos) "Abre Matix una vez" else p.s("manana_txt"),
                { WidgetsMatix.abrir(ctx, "hoy", id * 16) },
                when {
                    sinDatos -> null
                    // Lo último de hoy recién marcado: que se pueda deshacer.
                    deshacer != null -> BotonWidget("Deshacer", R.drawable.w_btn_suave, R.color.w_texto) {
                        WidgetsMatix.local(ctx, "deshacer", deshacer.optString("a"))
                    }
                    else -> BotonWidget("Anotar", R.drawable.w_btn_azul) {
                        WidgetsMatix.abrir(ctx, "anotar:tarea", id * 16 + 5)
                    }
                },
            )
        }

        // Cuándo: cuenta regresiva hasta que empiece (o termine, si ya está en
        // curso) cuando falta poco; si falta mucho, la hora.
        val (eti, meta) = when {
            x.inicio > ahora -> "Empieza en" to x.inicio
            x.inicio > 0 && x.fin > ahora -> "Ahora, termina en" to x.fin
            x.inicio > 0 && x.tareaId.isNotEmpty() -> "Desde las ${WidgetsMatix.hora(x.inicio)}" to 0L
            x.inicio > 0 -> "Ahora" to 0L
            else -> "Cuando puedas" to 0L
        }
        val cuenta = if (meta > 0 && meta - ahora <= TRES_HORAS) meta else 0L
        val rotulo = when {
            meta <= 0 || cuenta > 0 -> eti
            meta == x.inicio -> "Empieza a las"
            else -> "Ahora, hasta las"
        }
        val hora = if (meta > 0 && cuenta == 0L) WidgetsMatix.hora(meta) else ""
        val sub = listOf(x.hora.takeIf { it != hora } ?: "", x.sub).filter { it.isNotEmpty() }.joinToString(" · ")
        val abrir = { WidgetsMatix.abrir(ctx, x.payload, id * 16) }
        val t = x.tareaId
        val hecho = { WidgetsMatix.accion(ctx, "completar", t, x.titulo) }

        if (esBajo(alto)) {
            val v = barra(
                ctx, p, ancho, R.drawable.w_fondo_azul, R.drawable.w_ic_reloj,
                eti = listOf(rotulo, hora).filter { it.isNotEmpty() }.joinToString(" "),
                hero = x.titulo, cronoHasta = cuenta,
                boton = if (t.isEmpty()) null else BotonWidget("Hecho", R.drawable.w_btn_azul, toque = hecho),
                abrir = abrir,
            )
            v.ver(R.id.barra_img, false)
            v.color(ctx, R.id.barra_crono, R.color.w_azul)
            v.setTextViewTextSize(R.id.barra_hero, TypedValue.COMPLEX_UNIT_DIP, 17f)
            return v
        }

        val v = RemoteViews(ctx.packageName, if (chico) R.layout.widget_proximo_chico else R.layout.widget_proximo)
        val deshacer = WidgetsMatix.pintarDeshacer(ctx, v, p)
        v.toque(p, R.id.w_root, abrir)
        v.setTextViewText(R.id.prox_rel, if (chico && rotulo == "Cuando puedas") "Sin hora" else rotulo)
        v.setTextViewText(R.id.prox_titulo, x.titulo)
        v.cuentaAtras(ctx, R.id.prox_crono, cuenta, R.color.w_azul)
        v.texto(R.id.prox_hora, hora)
        v.texto(R.id.prox_sub, sub)
        // Sin hora, el título es el dato grande.
        val grande = cuenta == 0L && hora.isEmpty()
        v.setTextViewTextSize(
            R.id.prox_titulo,
            TypedValue.COMPLEX_UNIT_SP,
            if (grande && !chico) 20f else if (chico) 16f else 18f,
        )
        v.setInt(R.id.prox_titulo, "setMaxLines", if (chico && grande) 3 else if (chico || grande || alto >= 200) 2 else 1)
        if (chico) {
            v.ver(R.id.prox_sub, !deshacer && sub.isNotEmpty())
            v.ver(R.id.prox_hecho, t.isNotEmpty())
            if (t.isNotEmpty()) v.toque(p, R.id.prox_hecho, hecho)
            return v
        }
        v.setTextViewText(R.id.prox_pos, if (lista.size > 1) "1 de ${lista.size}" else "")
        // Botones: Hecho y Posponer en tareas; Siguiente si hay otro después.
        val conBotones = !deshacer && (t.isNotEmpty() || lista.size > 1)
        v.ver(R.id.prox_botones, conBotones)
        if (conBotones) {
            v.ver(R.id.prox_hecho, t.isNotEmpty())
            v.ver(R.id.prox_posponer, t.isNotEmpty())
            v.ver(R.id.prox_saltar, lista.size > 1)
            if (t.isNotEmpty()) {
                v.toque(p, R.id.prox_hecho, hecho)
                v.toque(p, R.id.prox_posponer) { WidgetsMatix.accion(ctx, "posponer", t) }
            }
            if (lista.size > 1) v.toque(p, R.id.prox_saltar) { WidgetsMatix.local(ctx, "saltar", x.payload) }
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
