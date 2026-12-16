package dev.matix.matix

import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import java.util.Locale

/**
 * Widget "Agua y comida": el anillo de agua de hoy con +1 vaso (el vaso del
 * perfil de Nutrición) y, en ancho, calorías y proteína. Los vasos tocados que
 * aún no suben ya se suman al anillo.
 */
class AguaWidgetProvider : WidgetMatix() {
    override fun pintar(ctx: Context, id: Int, p: SharedPreferences, ancho: Int, alto: Int): RemoteViews {
        val v = RemoteViews(ctx.packageName, R.layout.widget_agua)
        val s = { k: String -> WidgetsMatix.s(p, k) }
        val vaso = s("agua_vaso_ml").toIntOrNull()?.takeIf { it > 0 } ?: 250
        val meta = s("agua_meta_ml").toIntOrNull()?.takeIf { it > 0 } ?: 2000
        val enCola = WidgetsMatix.pendientes(p, "agua").sumOf { it.optString("a").toIntOrNull() ?: 0 }
        val ml = (s("agua_ml").toIntOrNull() ?: 0) + enCola

        v.setProgressBar(R.id.agua_anillo, 100, (ml * 100 / meta).coerceIn(0, 100), false)
        v.setTextViewText(R.id.agua_ml, litros(ml))
        v.setTextViewText(R.id.agua_sub, "de ${litros(meta)} · ${ml / vaso} vasos")
        v.setOnClickPendingIntent(R.id.agua_btn, WidgetsMatix.accion(ctx, "agua", vaso.toString()))
        v.setOnClickPendingIntent(R.id.agua_root, WidgetsMatix.abrir(ctx, "nutricion", id * 16 + 1))

        val ancho2 = ancho == 0 || ancho >= 230
        v.setViewVisibility(R.id.agua_comida, if (ancho2) View.VISIBLE else View.GONE)
        if (ancho2) {
            val kcal = s("kcal").toIntOrNull() ?: 0
            val kcalMeta = s("kcal_meta").toIntOrNull() ?: 0
            val prot = s("prot").toIntOrNull() ?: 0
            val protMeta = s("prot_meta").toIntOrNull() ?: 0
            v.setTextViewText(R.id.agua_kcal, if (kcalMeta > 0) "$kcal / $kcalMeta" else "$kcal")
            v.setTextViewText(R.id.agua_prot, if (protMeta > 0) "$prot / $protMeta g" else "$prot g")
            v.setProgressBar(R.id.agua_kcal_barra, 100, pct(kcal, kcalMeta), false)
            v.setProgressBar(R.id.agua_prot_barra, 100, pct(prot, protMeta), false)
        }
        return v
    }

    private fun pct(a: Int, b: Int) = if (b <= 0) 0 else (a * 100 / b).coerceIn(0, 100)

    /** "800 ml", "1.2 L", "2 L". */
    private fun litros(ml: Int): String = when {
        ml < 1000 -> "$ml ml"
        ml % 1000 == 0 -> "${ml / 1000} L"
        else -> String.format(Locale.US, "%.1f L", ml / 1000.0)
    }
}
