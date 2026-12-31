package dev.matix.matix

import android.content.Context
import android.widget.RemoteViews

/** Una fila de tarea o evento de los widgets Hoy y Calendario (42 dp de alto). */
internal class FilaWidget(
    val row: Int,
    private val check: Int,
    private val bar: Int,
    private val titulo: Int,
    private val sub: Int,
    private val hora: Int,
) {
    /** Las tareas llevan el círculo de Hecho; lo demás, su barrita de color. */
    fun pintar(
        ctx: Context,
        v: RemoteViews,
        p: DatosWidgets,
        codigo: Int,
        chico: Boolean,
        titulo: String,
        sub: String,
        hora: String,
        payload: String,
        color: String,
        urgente: Boolean,
    ) {
        v.ver(row, true)
        v.setTextViewText(this.titulo, titulo)
        v.texto(this.sub, if (chico) listOf(hora, sub).filter { it.isNotEmpty() }.joinToString(" · ") else sub)
        v.color(ctx, this.sub, if (urgente) R.color.w_rojo else R.color.w_suave)
        v.texto(this.hora, if (chico) "" else hora)
        v.toque(p, row) { WidgetsMatix.abrir(ctx, payload.ifEmpty { "hoy" }, codigo) }
        val tarea = if (payload.startsWith("tarea:")) payload.removePrefix("tarea:") else ""
        v.ver(check, tarea.isNotEmpty())
        v.ver(bar, tarea.isEmpty())
        if (tarea.isNotEmpty()) {
            v.setImageViewResource(check, if (urgente) R.drawable.w_check_rojo else R.drawable.w_check)
            v.toque(p, check) { WidgetsMatix.accion(ctx, "completar", tarea, titulo) }
        } else {
            v.setImageViewResource(bar, WidgetsMatix.barra(color))
        }
    }
}

/** Los ids de las vistas repetidas, escritos (buscarlos por nombre era lento). */
internal object FilasWidget {
    val hoy = listOf(
        FilaWidget(R.id.hoy_row_0, R.id.hoy_check_0, R.id.hoy_bar_0, R.id.hoy_titulo_0, R.id.hoy_sub_0, R.id.hoy_hora_0),
        FilaWidget(R.id.hoy_row_1, R.id.hoy_check_1, R.id.hoy_bar_1, R.id.hoy_titulo_1, R.id.hoy_sub_1, R.id.hoy_hora_1),
        FilaWidget(R.id.hoy_row_2, R.id.hoy_check_2, R.id.hoy_bar_2, R.id.hoy_titulo_2, R.id.hoy_sub_2, R.id.hoy_hora_2),
        FilaWidget(R.id.hoy_row_3, R.id.hoy_check_3, R.id.hoy_bar_3, R.id.hoy_titulo_3, R.id.hoy_sub_3, R.id.hoy_hora_3),
        FilaWidget(R.id.hoy_row_4, R.id.hoy_check_4, R.id.hoy_bar_4, R.id.hoy_titulo_4, R.id.hoy_sub_4, R.id.hoy_hora_4),
        FilaWidget(R.id.hoy_row_5, R.id.hoy_check_5, R.id.hoy_bar_5, R.id.hoy_titulo_5, R.id.hoy_sub_5, R.id.hoy_hora_5),
    )
    val calendario = listOf(
        FilaWidget(R.id.cal_row_0, R.id.cal_check_0, R.id.cal_bar_0, R.id.cal_titulo_0, R.id.cal_sub_0, R.id.cal_hora_0),
        FilaWidget(R.id.cal_row_1, R.id.cal_check_1, R.id.cal_bar_1, R.id.cal_titulo_1, R.id.cal_sub_1, R.id.cal_hora_1),
        FilaWidget(R.id.cal_row_2, R.id.cal_check_2, R.id.cal_bar_2, R.id.cal_titulo_2, R.id.cal_sub_2, R.id.cal_hora_2),
        FilaWidget(R.id.cal_row_3, R.id.cal_check_3, R.id.cal_bar_3, R.id.cal_titulo_3, R.id.cal_sub_3, R.id.cal_hora_3),
        FilaWidget(R.id.cal_row_4, R.id.cal_check_4, R.id.cal_bar_4, R.id.cal_titulo_4, R.id.cal_sub_4, R.id.cal_hora_4),
        FilaWidget(R.id.cal_row_5, R.id.cal_check_5, R.id.cal_bar_5, R.id.cal_titulo_5, R.id.cal_sub_5, R.id.cal_hora_5),
    )
    val semanas = intArrayOf(
        R.id.cal_w_0, R.id.cal_w_1, R.id.cal_w_2, R.id.cal_w_3, R.id.cal_w_4, R.id.cal_w_5,
    )
    val dias = intArrayOf(
        R.id.cal_c_0, R.id.cal_c_1, R.id.cal_c_2, R.id.cal_c_3, R.id.cal_c_4, R.id.cal_c_5, R.id.cal_c_6,
        R.id.cal_c_7, R.id.cal_c_8, R.id.cal_c_9, R.id.cal_c_10, R.id.cal_c_11, R.id.cal_c_12, R.id.cal_c_13,
        R.id.cal_c_14, R.id.cal_c_15, R.id.cal_c_16, R.id.cal_c_17, R.id.cal_c_18, R.id.cal_c_19, R.id.cal_c_20,
        R.id.cal_c_21, R.id.cal_c_22, R.id.cal_c_23, R.id.cal_c_24, R.id.cal_c_25, R.id.cal_c_26, R.id.cal_c_27,
        R.id.cal_c_28, R.id.cal_c_29, R.id.cal_c_30, R.id.cal_c_31, R.id.cal_c_32, R.id.cal_c_33, R.id.cal_c_34,
        R.id.cal_c_35, R.id.cal_c_36, R.id.cal_c_37, R.id.cal_c_38, R.id.cal_c_39, R.id.cal_c_40, R.id.cal_c_41,
    )
}
