package dev.matix.matix

import android.content.Context
import android.widget.RemoteViews
import java.time.LocalDate

/**
 * Widget "Entreno": lo que toca hoy, la racha y la semana, con los mismos
 * datos que la tarjeta de entreno de Hoy. Entrenar abre la app (un entreno se
 * registra dentro, no con un toque).
 */
class EntrenoWidgetProvider : WidgetMatix() {
    private val dias = intArrayOf(
        R.id.ent_d_0, R.id.ent_d_1, R.id.ent_d_2, R.id.ent_d_3, R.id.ent_d_4, R.id.ent_d_5, R.id.ent_d_6,
    )

    override fun pintar(ctx: Context, id: Int, p: DatosWidgets, ancho: Int, alto: Int): RemoteViews {
        val abrir = { WidgetsMatix.abrir(ctx, "ejercicio", id * 16 + 1) }
        val estado = p.s("ent_estado")
        if (estado.isEmpty() || estado == "sinplan") {
            return vacio(
                ctx, p, ancho, alto, R.drawable.w_fondo_naranja, "feliz",
                if (estado.isEmpty()) "Tu entreno aparece aquí" else "Tu entreno de hoy",
                if (estado.isEmpty()) "Abre Matix una vez" else "Matix te propone uno",
                abrir,
            )
        }
        val eti = when (estado) {
            "hecho" -> "Hecho hoy"
            "toca" -> "Hoy toca"
            else -> "Hoy"
        }
        val titulo = if (estado == "descanso") "Descanso" else p.s("ent_titulo").ifEmpty { "Entreno" }
        val racha = p.s("ent_racha")
        val sub = p.s("ent_sub").takeIf { estado != "descanso" } ?: "Recupera para mañana"
        val boton = BotonWidget("Entrenar", R.drawable.w_btn_naranja, toque = abrir).takeIf { estado == "toca" }
        if (esBajo(alto)) {
            return barra(
                ctx, p, ancho, R.drawable.w_fondo_naranja, R.drawable.w_ic_pesa,
                eti = eti, hero = titulo, boton = boton, abrir = abrir,
            )
        }
        // A tres celdas la semana no entra al lado del botón: va el diseño chico.
        val chico = esChico(ancho) || (boton != null && ancho in 1..299)
        val v = RemoteViews(ctx.packageName, if (chico) R.layout.widget_entreno_chico else R.layout.widget_entreno)
        v.setTextViewText(R.id.ent_eti, eti)
        v.setTextViewText(R.id.ent_titulo, titulo)
        v.texto(R.id.ent_sub, if (chico && estado != "toca" && racha.isNotEmpty()) racha else sub)
        v.boton(ctx, p, R.id.ent_btn, boton)
        v.toque(p, R.id.w_root, abrir)
        if (!chico) {
            v.texto(R.id.ent_racha, racha)
            val semana = p.s("ent_semana")
            val hoy = LocalDate.parse(WidgetsMatix.hoyIso()).dayOfWeek.value - 1
            dias.forEachIndexed { k, d ->
                v.setImageViewResource(
                    d,
                    when {
                        semana.getOrNull(k) == 'x' -> R.drawable.w_sem_lleno
                        k == hoy -> R.drawable.w_sem_hoy
                        else -> R.drawable.w_sem_vacio
                    },
                )
            }
        }
        return v
    }
}
