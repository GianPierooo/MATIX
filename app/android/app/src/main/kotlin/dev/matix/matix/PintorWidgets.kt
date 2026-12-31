package dev.matix.matix

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.text.SpannableString
import android.text.Spanned
import android.text.style.RelativeSizeSpan
import android.util.Log
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import kotlin.math.abs

/**
 * Lo que leen los widgets: la foto que publica Dart (una sola clave, `foto`,
 * en JSON) y, encima, lo que escribe el nativo (cola, deshacer, día elegido).
 * Si no hay foto (recién actualizado), valen las claves sueltas de antes.
 * [demo] trae datos inventados y sin toques, para las vistas previas.
 */
class DatosWidgets private constructor(
    private val prefs: SharedPreferences?,
    private val foto: Map<String, String>,
    val demo: Boolean,
) {
    fun s(k: String, def: String = ""): String = foto[k] ?: try {
        prefs?.getString(k, null) ?: def
    } catch (_: ClassCastException) {
        def
    }

    /** Lo tocado que aún no sube, en orden (se lee una vez por pintada). */
    val cola: List<JSONObject> by lazy {
        try {
            val a = JSONArray(s("cola", "[]"))
            (0 until a.length()).mapNotNull { a.optJSONObject(it) }
        } catch (_: Exception) {
            emptyList()
        }
    }

    companion object {
        /** La última foto leída: el JSON se abre una vez, no por widget. */
        @Volatile
        private var ultima: Pair<String, Map<String, String>> = "" to emptyMap()

        fun de(p: SharedPreferences): DatosWidgets {
            val texto = try {
                p.getString("foto", "") ?: ""
            } catch (_: ClassCastException) {
                ""
            }
            var u = ultima
            if (u.first != texto) {
                u = texto to abrir(texto)
                ultima = u
            }
            return DatosWidgets(p, u.second, false)
        }

        fun demo(m: Map<String, String>) = DatosWidgets(null, m, true)

        private fun abrir(texto: String): Map<String, String> = try {
            val o = JSONObject(texto)
            o.keys().asSequence().associateWith { o.optString(it) }
        } catch (_: Exception) {
            emptyMap()
        }
    }
}

/** El hilo donde se pinta. Uno solo: las pintadas salen en orden. */
object PintorWidgets {
    private const val TAG = "WidgetsMatix"
    private val hilo = Executors.newSingleThreadExecutor { r -> Thread(r, "widgets-matix") }

    /** Con qué tamaño se pintó cada widget por última vez. */
    private val tamanos = ConcurrentHashMap<Int, Pair<Int, Int>>()

    fun correr(alTerminar: () -> Unit, trabajo: () -> Unit) {
        hilo.execute {
            try {
                trabajo()
            } catch (e: Exception) {
                Log.w(TAG, "No pude pintar: ${e.message}")
            } finally {
                alTerminar()
            }
        }
    }

    fun cambioTamano(id: Int, t: Pair<Int, Int>): Boolean = tamanos[id] != t

    fun olvidar(id: Int) {
        tamanos.remove(id)
    }

    /** Pinta UN widget (ya en el hilo del pintor). Deja en el log cuánto tardó. */
    fun pintar(ctx: Context, mgr: AppWidgetManager, w: WidgetMatix, id: Int, p: DatosWidgets, op: Bundle?) {
        val nombre = w.javaClass.simpleName.removeSuffix("WidgetProvider")
        try {
            val t0 = SystemClock.elapsedRealtime()
            val t = WidgetsMatix.tamano(op)
            val v = w.pintar(ctx, id, p, t.first, t.second)
            val t1 = SystemClock.elapsedRealtime()
            mgr.updateAppWidget(id, v)
            tamanos[id] = t
            Log.i(TAG, "$nombre ${t.first}x${t.second}: armar ${t1 - t0} ms, entregar ${SystemClock.elapsedRealtime() - t1} ms")
        } catch (e: Exception) {
            Log.w(TAG, "No pude pintar $nombre: ${e.message}")
        }
    }
}

// ── Piezas que comparten los widgets ────────────────────────────────────

/** Menos de tres celdas de ancho. 0 es "no se sabe": se pinta el grande. */
internal fun esChico(ancho: Int) = ancho in 1..239

/** Una sola celda de alto: la tira [barra]. */
internal fun esBajo(alto: Int) = alto in 1..109

internal fun RemoteViews.ver(id: Int, si: Boolean) = setViewVisibility(id, if (si) View.VISIBLE else View.GONE)

/** Pone el texto y esconde la vista si está vacío. */
internal fun RemoteViews.texto(id: Int, t: CharSequence) {
    ver(id, t.isNotEmpty())
    setTextViewText(id, t)
}

/** Color que sigue el tema claro u oscuro aunque no se repinte (Android 12+). */
internal fun RemoteViews.color(ctx: Context, id: Int, res: Int) {
    if (Build.VERSION.SDK_INT >= 31) setColor(id, "setTextColor", res) else setTextColor(id, ctx.getColor(res))
}

internal fun RemoteViews.fondo(id: Int, res: Int) = setInt(id, "setBackgroundResource", res)

/** El toque de una vista. En las vistas previas no hay toques. */
internal inline fun RemoteViews.toque(p: DatosWidgets, id: Int, pi: () -> android.app.PendingIntent) {
    if (!p.demo) setOnClickPendingIntent(id, pi())
}

private val UNIDADES = Regex("""S/\s?|\.\d\d$|(?<=\d) ?(?:h|min|%|L)(?![a-z])""")

/** "S/ 48.50" o "7 h 16 min" con lo que no es el número a la mitad. */
internal fun cifra(t: String): CharSequence {
    val s = SpannableString(t)
    for (m in UNIDADES.findAll(t)) {
        s.setSpan(RelativeSizeSpan(0.5f), m.range.first, m.range.last + 1, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
    }
    return s
}

/** Grosor del anillo en dp (igual que la pista, w_anillo_pista.xml). */
private const val GROSOR_ANILLO = 11

/**
 * El avance del anillo, con puntas redondas (los drawables no las tienen): una
 * imagen chica en blanco que el launcher tiñe con el color del tema.
 */
internal fun RemoteViews.anillo(ctx: Context, dp: Int, avance: Float, colorRes: Int) {
    val lado = dp * 2
    val g = GROSOR_ANILLO * 2f
    val b = Bitmap.createBitmap(lado, lado, Bitmap.Config.ARGB_8888)
    if (avance > 0f) {
        val pincel = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = g
            strokeCap = Paint.Cap.ROUND
            color = Color.WHITE
        }
        val grados = (avance.coerceAtMost(1f) * 360f).coerceAtLeast(4f)
        Canvas(b).drawArc(g / 2, g / 2, lado - g / 2, lado - g / 2, -90f, grados, false, pincel)
    }
    setImageViewBitmap(R.id.anillo, b)
    if (Build.VERSION.SDK_INT >= 31) setColor(R.id.anillo, "setColorFilter", colorRes)
    else setInt(R.id.anillo, "setColorFilter", ctx.getColor(colorRes))
}

/** Un botón: su texto, su fondo, su color y qué hace. */
internal class BotonWidget(
    val texto: String,
    val fondo: Int,
    val color: Int = R.color.w_sobre_color,
    val toque: () -> android.app.PendingIntent,
)

internal fun RemoteViews.boton(ctx: Context, p: DatosWidgets, id: Int, b: BotonWidget?) {
    ver(id, b != null)
    if (b == null) return
    setTextViewText(id, b.texto)
    fondo(id, b.fondo)
    color(ctx, id, b.color)
    toque(p, id, b.toque)
}

/** Sin nada que mostrar: Matix, qué pasa y qué hacer. Nunca un widget en blanco. */
internal fun vacio(
    ctx: Context,
    p: DatosWidgets,
    ancho: Int,
    alto: Int,
    fondo: Int,
    pose: String,
    titulo: String,
    sub: String,
    abrir: () -> android.app.PendingIntent,
    boton: BotonWidget? = null,
): RemoteViews {
    val chico = esChico(ancho)
    val bajo = esBajo(alto)
    val v = RemoteViews(ctx.packageName, if (chico && !bajo) R.layout.widget_vacio_chico else R.layout.widget_vacio)
    v.fondo(R.id.w_root, fondo)
    v.setImageViewResource(R.id.vacio_img, WidgetsMatix.pose(pose))
    v.ver(R.id.vacio_img, !(chico && bajo))
    v.setTextViewText(R.id.vacio_titulo, titulo)
    // Con botón en el 2x2 solo entra una línea debajo del título.
    val conBoton = chico && !bajo && boton != null
    v.texto(R.id.vacio_sub, if ((bajo || conBoton) && titulo.length > 22) "" else sub)
    v.setInt(R.id.vacio_sub, "setMaxLines", if (conBoton || bajo) 1 else 2)
    // Con alto de sobra, Matix más grande.
    if (Build.VERSION.SDK_INT >= 31 && !chico && alto >= 140) {
        v.setViewLayoutWidth(R.id.vacio_img, 72f, TypedValue.COMPLEX_UNIT_DIP)
        v.setViewLayoutHeight(R.id.vacio_img, 72f, TypedValue.COMPLEX_UNIT_DIP)
    }
    v.boton(ctx, p, R.id.vacio_btn, if (bajo && chico) null else boton)
    v.toque(p, R.id.w_root, abrir)
    return v
}

/** La tira de una celda de alto, igual para todos los widgets. */
internal fun barra(
    ctx: Context,
    p: DatosWidgets,
    ancho: Int,
    fondo: Int,
    imagen: Int,
    eti: String,
    hero: CharSequence,
    sub: String = "",
    colorHero: Int = R.color.w_texto,
    colorSuave: Int = R.color.w_suave,
    boton: BotonWidget? = null,
    soloBotonSiChico: Boolean = false,
    cronoHasta: Long = 0L,
    abrir: () -> android.app.PendingIntent,
): RemoteViews {
    val v = RemoteViews(ctx.packageName, R.layout.widget_barra)
    val chico = esChico(ancho)
    val soloBoton = chico && soloBotonSiChico && boton != null
    v.fondo(R.id.w_root, fondo)
    v.setImageViewResource(R.id.barra_img, imagen)
    v.ver(R.id.barra_img, !chico)
    v.ver(R.id.barra_col, !soloBoton)
    v.texto(R.id.barra_eti, eti)
    v.color(ctx, R.id.barra_eti, colorSuave)
    v.setTextViewText(R.id.barra_hero, hero)
    v.color(ctx, R.id.barra_hero, colorHero)
    v.texto(R.id.barra_sub, sub)
    v.color(ctx, R.id.barra_sub, colorSuave)
    v.cuentaAtras(ctx, R.id.barra_crono, cronoHasta, colorHero)
    v.boton(ctx, p, R.id.barra_btn, if (chico && !soloBoton) null else boton)
    v.toque(p, R.id.w_root, abrir)
    return v
}

/** Cuenta regresiva que mueve el launcher solo, sin despertar a la app. */
internal fun RemoteViews.cuentaAtras(ctx: Context, id: Int, hasta: Long, colorRes: Int) {
    ver(id, hasta > 0)
    if (hasta <= 0) return
    setChronometer(id, SystemClock.elapsedRealtime() + (hasta - System.currentTimeMillis()), null, true)
    setChronometerCountDown(id, true)
    color(ctx, id, colorRes)
}

/** 1240 → "1,240". */
internal fun miles(n: Int): String = if (abs(n) < 1000) "$n" else "${n / 1000},${"%03d".format(abs(n) % 1000)}"
