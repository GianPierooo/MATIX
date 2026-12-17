package dev.matix.matix

import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews

/**
 * Widget "Plata": cuánto puedes gastar hoy (de `disponible_hoy` en Dart), + gasto
 * y el próximo pago con Ya pagué. Ya pagué corre el mismo aviso de Lo importante
 * hoy (`aviso:<id>`) sin abrir la app; mientras sube, el botón dice Listo.
 */
class PlataWidgetProvider : WidgetMatix() {
    override fun pintar(ctx: Context, id: Int, p: SharedPreferences, ancho: Int, alto: Int): RemoteViews {
        val v = RemoteViews(ctx.packageName, R.layout.widget_plata)
        val s = { k: String -> WidgetsMatix.s(p, k) }
        val chico = ancho in 1..219
        val bajo = alto in 1..139

        v.setOnClickPendingIntent(R.id.plata_root, WidgetsMatix.abrir(ctx, "finanzas", id * 16 + 1))
        v.setOnClickPendingIntent(R.id.plata_gasto, WidgetsMatix.abrir(ctx, "anotar:gasto", id * 16 + 2))

        if (s("plata_hay") != "1") {
            v.setTextViewText(R.id.plata_eti, "Plata")
            v.setTextViewText(R.id.plata_monto, "S/ --")
            v.setTextViewText(R.id.plata_sub, "Abre Finanzas para calcularlo")
            v.setViewVisibility(R.id.plata_tc, View.GONE)
            v.setViewVisibility(R.id.plata_pago, View.GONE)
            return v
        }
        val neg = s("plata_neg") == "1"
        v.setTextViewText(R.id.plata_eti, if (chico) s("plata_eti_corta") else s("plata_eti"))
        v.setTextViewText(R.id.plata_monto, if (chico) s("plata_monto_corto") else s("plata_monto"))
        v.setTextColor(R.id.plata_monto, ctx.getColor(if (neg) R.color.w_rojo else R.color.w_verde))
        v.setTextViewText(R.id.plata_sub, s("plata_sub"))
        // El tipo de cambio (solo con cuentas en dólares), con el texto que
        // manda Finanzas; en ámbar si no es el de hoy. No entra en el chico.
        val tc = if (chico) "" else s("plata_tc")
        v.setViewVisibility(R.id.plata_tc, if (tc.isEmpty()) View.GONE else View.VISIBLE)
        v.setTextViewText(R.id.plata_tc, tc)
        v.setTextColor(
            R.id.plata_tc,
            ctx.getColor(if (s("plata_tc_viejo") == "1") R.color.w_ambar else R.color.w_suave),
        )

        if (chico || bajo || s("plata_pago_hay") != "1") {
            v.setViewVisibility(R.id.plata_pago, View.GONE)
            return v
        }
        v.setViewVisibility(R.id.plata_pago, View.VISIBLE)
        v.setTextViewText(R.id.plata_pago_titulo, s("plata_pago_titulo"))
        v.setTextViewText(R.id.plata_pago_sub, s("plata_pago_sub"))
        v.setOnClickPendingIntent(
            R.id.plata_pago,
            WidgetsMatix.abrir(ctx, s("plata_pago_ruta").ifEmpty { "pagos" }, id * 16 + 3),
        )
        val avisoId = s("plata_pago_id")
        val textoBoton = s("plata_pago_accion")
        when {
            avisoId.isEmpty() || textoBoton.isEmpty() ->
                v.setViewVisibility(R.id.plata_pago_btn, View.GONE)
            WidgetsMatix.pendiente(p, "aviso", avisoId) -> {
                v.setViewVisibility(R.id.plata_pago_btn, View.VISIBLE)
                v.setTextViewText(R.id.plata_pago_btn, "Listo")
                v.setInt(R.id.plata_pago_btn, "setBackgroundResource", R.drawable.w_btn_suave)
                v.setTextColor(R.id.plata_pago_btn, ctx.getColor(R.color.w_suave))
            }
            else -> {
                v.setViewVisibility(R.id.plata_pago_btn, View.VISIBLE)
                v.setTextViewText(R.id.plata_pago_btn, textoBoton)
                v.setOnClickPendingIntent(R.id.plata_pago_btn, WidgetsMatix.accion(ctx, "aviso", avisoId))
            }
        }
        return v
    }
}
