package dev.matix.matix

import android.content.Context
import android.view.View
import android.widget.RemoteViews

/**
 * Widget "Agua y comida": el anillo de agua de hoy con +1 vaso (el vaso del
 * perfil de Nutrición) y, en ancho, calorías y proteína. Los vasos tocados que
 * aún no suben ya se suman al anillo.
 */
class AguaWidgetProvider : WidgetMatix() {

    override fun pintar(ctx: Context, id: Int, p: DatosWidgets, ancho: Int, alto: Int): RemoteViews {
        fun n(k: String) = p.s(k).toIntOrNull() ?: 0
        val vaso = n("agua_vaso_ml").takeIf { it > 0 } ?: 250
        val meta = n("agua_meta_ml").takeIf { it > 0 } ?: 2000
        val enCola = WidgetsMatix.pendientes(p, "agua").sumOf { it.optString("a").toIntOrNull() ?: 0 }
        val ml = n("agua_ml") + enCola
        val mas = { WidgetsMatix.accion(ctx, "agua", vaso.toString()) }
        val abrir = { WidgetsMatix.abrir(ctx, "nutricion", id * 16 + 1) }
        if (esBajo(alto)) {
            return barra(
                ctx, p, ancho, R.drawable.w_fondo_teal, R.drawable.w_ic_agua,
                eti = "Agua de hoy", hero = "${litros(ml)} de ${litros(meta)}",
                boton = BotonWidget("+1 vaso", R.drawable.w_btn_teal, toque = mas), abrir = abrir,
            )
        }
        val chico = esChico(ancho)
        val v = RemoteViews(ctx.packageName, if (chico) R.layout.widget_agua_chico else R.layout.widget_agua)
        v.anillo(ctx, 84, ml.toFloat() / meta, R.color.w_teal)
        v.setTextViewText(R.id.agua_ml, litros(ml))
        v.setTextViewText(R.id.agua_sub, if (ml >= meta) "Meta lista" else "de ${litros(meta)}")
        v.toque(p, R.id.agua_btn, mas)
        v.toque(p, R.id.w_root, abrir)
        if (!chico) {
            val conMeta = ancho == 0 || ancho >= 300
            macro(v, R.id.agua_kcal, R.id.agua_kcal_barra, n("kcal"), n("kcal_meta"), "", conMeta)
            macro(v, R.id.agua_prot, R.id.agua_prot_barra, n("prot"), n("prot_meta"), " g", conMeta)
        }
        return v
    }

    private fun macro(v: RemoteViews, texto: Int, barra: Int, hay: Int, meta: Int, u: String, conMeta: Boolean) {
        v.setTextViewText(texto, conMeta("${miles(hay)}$u", if (conMeta && meta > 0) " de ${miles(meta)}$u" else ""))
        v.setViewVisibility(barra, if (meta > 0) View.VISIBLE else View.INVISIBLE)
        v.setProgressBar(barra, 100, if (meta <= 0) 0 else (hay * 100 / meta).coerceIn(0, 100), false)
    }

    private fun conMeta(a: String, b: String): CharSequence {
        val s = android.text.SpannableString(a + b)
        s.setSpan(android.text.style.RelativeSizeSpan(0.65f), a.length, s.length, 0)
        s.setSpan(android.text.style.TypefaceSpan("sans-serif"), a.length, s.length, 0)
        return s
    }

    /** "1.2 L" (igual que Nutrición en Dart). */
    private fun litros(ml: Int): String {
        val d = Math.round(ml / 100.0) / 10.0
        return if (d % 1.0 == 0.0) "${d.toInt()} L" else "$d L"
    }
}
