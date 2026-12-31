package dev.matix.matix

import android.content.Context
import android.widget.RemoteViews

/**
 * Widget "Plata": cuánto puedes gastar hoy (de `disponible_hoy` en Dart), +
 * Gasto y el próximo pago con Ya pagué. Ya pagué corre el mismo aviso de Lo
 * importante hoy (`aviso:<id>`) sin abrir la app; mientras sube dice Listo.
 */
class PlataWidgetProvider : WidgetMatix() {
    override fun pintar(ctx: Context, id: Int, p: DatosWidgets, ancho: Int, alto: Int): RemoteViews {
        val abrir = { WidgetsMatix.abrir(ctx, "finanzas", id * 16 + 1) }
        val gasto = { WidgetsMatix.abrir(ctx, "anotar:gasto", id * 16 + 2) }
        val masGasto = BotonWidget("+ Gasto", R.drawable.w_btn_suave, R.color.w_texto, gasto)
        if (p.s("plata_hay") != "1") {
            return vacio(
                ctx, p, ancho, alto, R.drawable.w_fondo_verde, "feliz",
                "Cuánto puedes gastar hoy", "Abre Finanzas para calcularlo", abrir, masGasto,
            )
        }
        val neg = p.s("plata_neg") == "1"
        val fondo = if (neg) R.drawable.w_fondo_naranja else R.drawable.w_fondo_verde
        val colorMonto = if (neg) R.color.w_rojo else R.color.w_texto
        val chico = esChico(ancho)
        if (esBajo(alto)) {
            return barra(
                ctx, p, ancho, fondo, R.drawable.w_ic_gasto,
                eti = p.s("plata_eti_corta"), hero = cifra(p.s(if (chico) "plata_monto_corto" else "plata_monto")),
                colorHero = colorMonto, boton = masGasto, abrir = abrir,
            )
        }
        val v = RemoteViews(ctx.packageName, if (chico) R.layout.widget_plata_chico else R.layout.widget_plata)
        v.fondo(R.id.w_root, fondo)
        v.setTextViewText(R.id.plata_eti, p.s(if (chico) "plata_eti_corta" else "plata_eti"))
        v.setTextViewText(R.id.plata_monto, cifra(p.s(if (chico) "plata_monto_corto" else "plata_monto")))
        v.color(ctx, R.id.plata_monto, colorMonto)
        v.setTextViewText(R.id.plata_sub, p.s("plata_sub"))
        v.toque(p, R.id.w_root, abrir)
        v.toque(p, R.id.plata_gasto, gasto)
        if (chico) return v

        // El tipo de cambio (solo con cuentas en dólares), con el texto que
        // manda Finanzas; en ámbar si no es el de hoy.
        val conPago = p.s("plata_pago_hay") == "1" && (alto == 0 || alto >= 140)
        v.texto(R.id.plata_tc, if (conPago && alto in 1..179) "" else p.s("plata_tc"))
        v.color(ctx, R.id.plata_tc, if (p.s("plata_tc_viejo") == "1") R.color.w_ambar else R.color.w_suave)

        v.ver(R.id.plata_pago, conPago)
        if (!conPago) return v
        v.setTextViewText(R.id.plata_pago_titulo, p.s("plata_pago_titulo"))
        val cuando = p.s("plata_pago_sub")
        v.setTextViewText(R.id.plata_pago_sub, if (ancho in 1..299) cuando.substringBefore(" · ") else cuando)
        v.toque(p, R.id.plata_pago) {
            WidgetsMatix.abrir(ctx, p.s("plata_pago_ruta").ifEmpty { "pagos" }, id * 16 + 3)
        }
        val aviso = p.s("plata_pago_id")
        val texto = p.s("plata_pago_accion")
        v.boton(
            ctx, p, R.id.plata_pago_btn,
            when {
                aviso.isEmpty() || texto.isEmpty() -> null
                WidgetsMatix.pendiente(p, "aviso", aviso) ->
                    BotonWidget("Listo", R.drawable.w_btn_suave, R.color.w_suave, abrir)
                else -> BotonWidget(texto, R.drawable.w_btn_verde) { WidgetsMatix.accion(ctx, "aviso", aviso) }
            },
        )
        return v
    }
}
