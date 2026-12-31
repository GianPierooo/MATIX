package dev.matix.matix

import android.content.Context
import android.widget.RemoteViews

/**
 * Widget "Sueño": un solo botón que cambia según la hora y lo que tocaste.
 *
 *  - NOCHE: "Me voy a dormir" (desde 3 h antes de tu hora; antes solo informa,
 *    para no anotar una noche por error a media mañana).
 *  - DURMIENDO: "Duermes desde 23:24", con "Ya desperté".
 *  - MAÑANA: desde 30 min antes de la alarma y hasta 3 h después, "Ya
 *    desperté" en grande.
 *  - DESPIERTO: cuánto dormiste y a qué hora te toca hoy (sin botón).
 *
 * Coordinado con la sesión SUEÑO: las acciones son las suyas
 * (`registrarMeVoyADormir` / `registrarDespierto` con la hora REAL del toque),
 * que Dart corre al subir la cola. Lo que sigue en cola ya se pinta aplicado.
 */
class SuenoWidgetProvider : WidgetMatix() {

    private enum class Modo { NOCHE, DURMIENDO, MANANA, DESPIERTO }

    override fun pintar(ctx: Context, id: Int, p: DatosWidgets, ancho: Int, alto: Int): RemoteViews {
        val abrir = { WidgetsMatix.abrir(ctx, "sueno", id * 16 + 1) }
        val s = { k: String -> p.s(k) }
        if (s("sueno_hay") != "1") {
            return vacio(
                ctx, p, ancho, alto, R.drawable.w_fondo_morado, "duerme",
                "Pon tu horario de sueño", "Y Matix te avisa cuándo", abrir,
            )
        }

        val ahora = System.currentTimeMillis()
        var acostado = WidgetsMatix.n(p, "sueno_acostado_ms")
        var despertado = WidgetsMatix.n(p, "sueno_despertado_ms")
        // Lo tocado que aún no sube, en orden.
        for (a in p.cola) {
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
        // De día (mañana y ya despierto) el fondo es el amanecer.
        val alba = modo == Modo.MANANA || modo == Modo.DESPIERTO
        val lleno = if (alba) R.drawable.w_btn_alba else R.drawable.w_btn_noche
        val sobre = if (alba) R.color.w_alba_sobre else R.color.w_noche_sobre
        val tenue = if (alba) R.drawable.w_btn_alba_suave else R.drawable.w_btn_noche_suave
        val texto = if (alba) R.color.w_alba_texto else R.color.w_noche_texto
        val suave = if (alba) R.color.w_alba_suave else R.color.w_noche_suave
        val despertar = { WidgetsMatix.accion(ctx, "despierto", "") }

        val eti: String
        val hero: String
        val sub: String
        var boton: BotonWidget? = null
        when (modo) {
            Modo.NOCHE -> {
                eti = "Hora de dormir"
                hero = horaDormir
                sub = s("sueno_anoche")
                if (dormir > 0 && ahora >= dormir - HORA * 3) {
                    boton = BotonWidget("Me voy a dormir", lleno, sobre) { WidgetsMatix.accion(ctx, "dormir", "") }
                }
            }
            Modo.DURMIENDO -> {
                eti = "Duermes desde"
                hero = WidgetsMatix.hora(acostado)
                sub = if (alarma.isNotEmpty()) "Alarma $alarma" else ""
                boton = BotonWidget("Ya desperté", tenue, texto, despertar)
            }
            Modo.MANANA -> {
                eti = "Buenos días"
                hero = WidgetsMatix.hora(if (despHoy > 0) despHoy else desp)
                sub = if (acostado > 0) "Te acostaste ${WidgetsMatix.hora(acostado)}" else "Hora de levantarte"
                boton = BotonWidget("Ya desperté", lleno, sobre, despertar)
            }
            Modo.DESPIERTO -> {
                val durmio = if (acostado > 0) WidgetsMatix.duracion(despertado - acostado) else ""
                eti = if (durmio.isNotEmpty()) "Dormiste" else "Despierto desde"
                hero = durmio.ifEmpty { WidgetsMatix.hora(despertado) }
                sub = "Hoy a las $horaDormir"
            }
        }

        // "¿A qué hora te dormiste?" cuando a la última noche le falta esa hora
        // (Dart arma la pregunta y las opciones con la regla de Sueño). Solo ya
        // despierto, con la foto al día (sin un "despierto" en cola) y si no se
        // contestó ya.
        val cola = p.cola.map { it.optString("t") }
        val preguntar = modo == Modo.DESPIERTO && s("dormido_preg") == "1" &&
            "despierto" !in cola && "dormido" !in cola && "completar_dormir" !in cola
        val fondo = if (alba) R.drawable.w_fondo_alba else R.drawable.w_fondo_noche

        if (esBajo(alto)) {
            // En una fila no entran las opciones: el botón abre Sueño.
            if (preguntar) {
                boton = if (esChico(ancho)) null else BotonWidget("¿A qué hora dormiste?", tenue, texto) { WidgetsMatix.abrir(ctx, "sueno", id * 16 + 2) }
            }
            return barra(
                ctx, p, ancho, fondo, if (alba) R.drawable.w_matix_feliz else R.drawable.w_matix_duerme,
                eti = if (preguntar) "Despierto" else eti, hero = cifra(hero), colorHero = texto, colorSuave = suave,
                boton = boton, soloBotonSiChico = true, abrir = abrir,
            )
        }

        val v = RemoteViews(ctx.packageName, R.layout.widget_sueno)
        v.fondo(R.id.w_root, fondo)
        v.toque(p, R.id.w_root, abrir)
        v.setImageViewResource(R.id.sueno_ic, if (alba) R.drawable.w_ic_sol else R.drawable.w_ic_luna)
        v.ver(R.id.sueno_matix, !esChico(ancho))
        v.setImageViewResource(R.id.sueno_matix, if (alba) R.drawable.w_matix_feliz else R.drawable.w_matix_duerme)
        v.setTextViewText(R.id.sueno_eti, eti)
        v.color(ctx, R.id.sueno_eti, suave)
        v.setTextViewText(R.id.sueno_hero, cifra(hero))
        v.color(ctx, R.id.sueno_hero, texto)
        v.texto(R.id.sueno_sub, if (preguntar) "" else sub)
        v.color(ctx, R.id.sueno_sub, suave)
        v.boton(ctx, p, R.id.sueno_btn, if (preguntar) null else boton)

        v.ver(R.id.sueno_preg, preguntar)
        v.texto(
            R.id.sueno_preg_txt,
            when {
                !preguntar -> ""
                s("dormido_est") == "1" -> "¿Te dormiste a esta hora?"
                esChico(ancho) -> "¿A qué hora dormiste?"
                else -> "¿A qué hora te dormiste?"
            },
        )
        v.color(ctx, R.id.sueno_preg_txt, suave)
        if (!preguntar) return v
        val n = (s("dormido_n").toIntOrNull() ?: 0).coerceAtMost(if (esChico(ancho)) 2 else if (ancho in 1..279) 3 else 4)
        intArrayOf(R.id.sueno_op_0, R.id.sueno_op_1, R.id.sueno_op_2, R.id.sueno_op_3).forEachIndexed { i, op ->
            v.boton(
                ctx, p, op,
                if (i >= n) null
                else BotonWidget(s("dormido_hora_$i"), tenue, texto) {
                    WidgetsMatix.accion(ctx, s("dormido_tipo").ifEmpty { "dormido" }, s("dormido_arg_$i"))
                },
            )
        }
        return v
    }

    private companion object {
        const val MIN = 60_000L
        const val HORA = 3_600_000L
    }
}
