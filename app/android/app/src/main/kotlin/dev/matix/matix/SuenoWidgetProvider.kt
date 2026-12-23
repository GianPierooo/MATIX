package dev.matix.matix

import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews

/**
 * Widget "Sueño": un solo botón que cambia según la hora y lo que tocaste.
 *
 *  - NOCHE: "Me voy a dormir" (desde 3 h antes de tu hora; antes solo informa,
 *    para no anotar una noche por error a media mañana).
 *  - DURMIENDO: "Durmiendo desde las 23:10", con "Ya estoy despierto" chico.
 *  - MAÑANA: desde 30 min antes de la alarma y hasta 3 h después, "Ya estoy
 *    despierto" en grande.
 *  - DESPIERTO: cuánto dormiste y a qué hora te toca hoy (sin botón).
 *
 * Coordinado con la sesión SUEÑO: las acciones son las suyas
 * (`registrarMeVoyADormir` / `registrarDespierto` con la hora REAL del toque),
 * que Dart corre al subir la cola. Lo que sigue en cola ya se pinta aplicado.
 */
class SuenoWidgetProvider : WidgetMatix() {

    private enum class Modo { NOCHE, DURMIENDO, MANANA, DESPIERTO }

    override fun pintar(ctx: Context, id: Int, p: SharedPreferences, ancho: Int, alto: Int): RemoteViews {
        val bajo = alto in 1..109
        val v = RemoteViews(
            ctx.packageName,
            if (bajo) R.layout.widget_sueno_ancho else R.layout.widget_sueno,
        )
        v.setOnClickPendingIntent(R.id.sueno_root, WidgetsMatix.abrir(ctx, "sueno", id * 16 + 1))
        val s = { k: String -> WidgetsMatix.s(p, k) }
        if (s("sueno_hay") != "1") {
            v.setTextViewText(R.id.sueno_eti, "Sueño")
            v.setTextViewText(R.id.sueno_med, "Pon tu horario de sueño")
            v.setTextViewText(R.id.sueno_sub, "")
            v.setViewVisibility(R.id.sueno_btn, View.GONE)
            return v
        }

        val ahora = System.currentTimeMillis()
        var acostado = WidgetsMatix.n(p, "sueno_acostado_ms")
        var despertado = WidgetsMatix.n(p, "sueno_despertado_ms")
        // Lo tocado que aún no sube, en orden.
        for (a in WidgetsMatix.cola(p)) {
            when (a.optString("t")) {
                "dormir" -> { acostado = a.optLong("en"); despertado = 0 }
                "despierto" -> despertado = a.optLong("en")
            }
        }
        // Registros viejos no cuentan.
        if (despertado in 1 until acostado) despertado = 0
        if (despertado > 0 && ahora - despertado > HORA * 10) { acostado = 0; despertado = 0 }
        if (acostado > 0 && despertado == 0L && ahora - acostado > HORA * 16) acostado = 0

        val dormir = WidgetsMatix.n(p, "sueno_dormir_ms")
        val desp = WidgetsMatix.n(p, "sueno_despertar_ms")
        val despHoy = WidgetsMatix.n(p, "sueno_desp_hoy_ms")
        val enVentanaManana = listOf(desp, despHoy).any { d ->
            d > 0 && ahora >= d - MIN * 30 && ahora <= d + HORA * 3
        }
        val modo = when {
            acostado > 0 && despertado == 0L ->
                if (enVentanaManana) Modo.MANANA else Modo.DURMIENDO
            despertado > 0 -> Modo.DESPIERTO
            enVentanaManana -> Modo.MANANA
            else -> Modo.NOCHE
        }

        val horaDormir = s("sueno_hora_dormir")
        val alarma = s("sueno_alarma")
        when (modo) {
            Modo.NOCHE -> {
                v.setTextViewText(R.id.sueno_eti, "Sueño")
                v.setTextViewText(R.id.sueno_med, "Tu hora: $horaDormir")
                v.setTextViewText(R.id.sueno_sub, s("sueno_anoche"))
                if (dormir > 0 && ahora >= dormir - HORA * 3) {
                    boton(ctx, v, "Me voy a dormir", R.drawable.w_btn_morado, "dormir")
                } else {
                    v.setViewVisibility(R.id.sueno_btn, View.GONE)
                }
            }
            Modo.DURMIENDO -> {
                v.setTextViewText(R.id.sueno_eti, "Durmiendo")
                v.setTextViewText(R.id.sueno_med, "desde las ${WidgetsMatix.hora(acostado)}")
                v.setTextViewText(R.id.sueno_sub, if (alarma.isNotEmpty()) "Alarma $alarma" else "")
                boton(ctx, v, "Ya estoy despierto", R.drawable.w_btn_suave, "despierto", suave = true)
            }
            Modo.MANANA -> {
                v.setTextViewText(R.id.sueno_eti, "Buenos días")
                v.setTextViewText(
                    R.id.sueno_med,
                    if (acostado > 0) "Te acostaste ${WidgetsMatix.hora(acostado)}" else "Hora de levantarte",
                )
                v.setTextViewText(R.id.sueno_sub, "")
                boton(ctx, v, "Ya estoy despierto", R.drawable.w_btn_ambar, "despierto")
            }
            Modo.DESPIERTO -> {
                v.setTextViewText(R.id.sueno_eti, "Buenos días")
                v.setTextViewText(
                    R.id.sueno_med,
                    if (acostado > 0) "Dormiste ${WidgetsMatix.duracion(despertado - acostado)}" else "Ya estás despierto",
                )
                v.setTextViewText(R.id.sueno_sub, "Hoy duermes a las $horaDormir")
                v.setViewVisibility(R.id.sueno_btn, View.GONE)
            }
        }
        if (bajo) v.setViewVisibility(R.id.sueno_sub, View.GONE)
        preguntaDormido(ctx, v, p, id, modo == Modo.DESPIERTO, bajo, ancho)
        return v
    }

    /**
     * "¿A qué hora te dormiste?" cuando a la última noche le falta esa hora
     * (Dart arma la pregunta y las opciones con la regla de Sueño). Solo ya
     * despierto, con la foto al día (sin un "despierto" en cola) y si no se
     * contestó ya. En el ancho (4x1) no entra: el botón abre Sueño.
     */
    private fun preguntaDormido(
        ctx: Context,
        v: RemoteViews,
        p: SharedPreferences,
        id: Int,
        despierto: Boolean,
        bajo: Boolean,
        ancho: Int,
    ) {
        val s = { k: String -> WidgetsMatix.s(p, k) }
        val cola = WidgetsMatix.cola(p).map { it.optString("t") }
        val preguntar = despierto && s("dormido_preg") == "1" &&
            "despierto" !in cola && "dormido" !in cola && "completar_dormir" !in cola
        if (bajo) {
            if (preguntar) {
                v.setViewVisibility(R.id.sueno_btn, View.VISIBLE)
                v.setTextViewText(R.id.sueno_btn, "¿A qué hora te dormiste?")
                v.setInt(R.id.sueno_btn, "setBackgroundResource", R.drawable.w_btn_suave)
                v.setTextColor(R.id.sueno_btn, ctx.getColor(R.color.w_texto))
                v.setOnClickPendingIntent(R.id.sueno_btn, WidgetsMatix.abrir(ctx, "sueno", id * 16 + 2))
            }
            return
        }
        if (!preguntar) {
            v.setViewVisibility(R.id.sueno_preg, View.GONE)
            return
        }
        v.setViewVisibility(R.id.sueno_preg, View.VISIBLE)
        v.setViewVisibility(R.id.sueno_sub, View.GONE)
        v.setTextViewText(
            R.id.sueno_preg_txt,
            if (s("dormido_est") == "1") "¿Te dormiste a esta hora?" else "¿A qué hora te dormiste?",
        )
        val n = (s("dormido_n").toIntOrNull() ?: 0).coerceAtMost(
            when {
                ancho in 1..199 -> 2
                ancho in 200..279 -> 3
                else -> 4
            },
        )
        val ops = intArrayOf(R.id.sueno_op_0, R.id.sueno_op_1, R.id.sueno_op_2, R.id.sueno_op_3)
        ops.forEachIndexed { i, op ->
            if (i >= n) {
                v.setViewVisibility(op, View.GONE)
                return@forEachIndexed
            }
            v.setViewVisibility(op, View.VISIBLE)
            v.setTextViewText(op, s("dormido_hora_$i"))
            v.setOnClickPendingIntent(op, WidgetsMatix.accion(ctx, s("dormido_tipo").ifEmpty { "dormido" }, s("dormido_arg_$i")))
        }
    }

    private fun boton(
        ctx: Context,
        v: RemoteViews,
        texto: String,
        fondo: Int,
        accion: String,
        suave: Boolean = false,
    ) {
        v.setViewVisibility(R.id.sueno_btn, View.VISIBLE)
        v.setTextViewText(R.id.sueno_btn, texto)
        v.setInt(R.id.sueno_btn, "setBackgroundResource", fondo)
        v.setTextColor(R.id.sueno_btn, ctx.getColor(if (suave) R.color.w_texto else R.color.w_sobre_color))
        v.setOnClickPendingIntent(R.id.sueno_btn, WidgetsMatix.accion(ctx, accion, ""))
    }

    private companion object {
        const val MIN = 60_000L
        const val HORA = 3_600_000L
    }
}
