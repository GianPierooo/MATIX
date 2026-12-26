package dev.matix.matix

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.LoadParams
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors

/**
 * Lector de PDF en el teléfono, sin librerías extra (`dev.matix.matix/pdf`).
 *
 *  - `info`: cuántas páginas tiene; avisa si pide clave.
 *  - `pagina`: el texto de una página con su posición (Android 15+, donde
 *    PdfRenderer lo expone) y/o la página como imagen JPEG en el caché, para
 *    leerla con el OCR de ML Kit que ya usa la app.
 *  - Lo que se comparte o se abre con Matix desde otra app se copia al caché
 *    y se le pasa a Flutter (`recibidoInicial` / `onPdfRecibido`).
 *
 * El archivo nunca sale del teléfono y su contenido no se escribe en ningún
 * log. La clave solo vive en memoria mientras dura la llamada.
 */
object LectorPdf {
    private const val CANAL = "dev.matix.matix/pdf"
    private const val MAX_BYTES = 50L * 1024 * 1024
    private val hilo = Executors.newSingleThreadExecutor()
    private val principal = Handler(Looper.getMainLooper())
    private var canal: MethodChannel? = null
    private var pendiente: String? = null
    // Flutter ya preguntó por el PDF de arranque: si la copia termina
    // después, se le avisa por `onPdfRecibido` en vez de guardarlo.
    private var inicialPedido = false

    fun registrar(activity: Activity, engine: FlutterEngine) {
        canal = MethodChannel(engine.dartExecutor.binaryMessenger, CANAL).also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "recibidoInicial" -> {
                        inicialPedido = true
                        result.success(pendiente)
                        pendiente = null
                    }
                    "info" -> enHilo(result) {
                        abrir(call.argument<String>("ruta") ?: "", call.argument("clave")) { r ->
                            mapOf("paginas" to r.pageCount)
                        }
                    }
                    "pagina" -> enHilo(result) {
                        abrir(call.argument<String>("ruta") ?: "", call.argument("clave")) { r ->
                            leerPagina(
                                activity,
                                r,
                                call.argument<Int>("indice") ?: 0,
                                call.argument<Boolean>("texto") ?: true,
                                call.argument<Boolean>("imagen") ?: false,
                            )
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    /** Si el intent trae un PDF (compartir o abrir con), lo copia al caché y
     *  avisa a Flutter. Devuelve true si lo tomó. */
    fun recibir(activity: Activity, intent: Intent?, appAbierta: Boolean): Boolean {
        val uri = uriDePdf(intent) ?: return false
        hilo.execute {
            val ruta = copiarAlCache(activity, uri)
            principal.post {
                if ((appAbierta || inicialPedido) && canal != null) {
                    canal?.invokeMethod("onPdfRecibido", ruta ?: "")
                } else {
                    pendiente = ruta ?: ""
                }
            }
        }
        return true
    }

    private fun uriDePdf(intent: Intent?): Uri? {
        if (intent == null) return null
        val tipo = intent.type ?: ""
        if (tipo != "application/pdf") return null
        return when (intent.action) {
            Intent.ACTION_SEND ->
                if (Build.VERSION.SDK_INT >= 33) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri
                }
            Intent.ACTION_VIEW -> intent.data
            else -> null
        }
    }

    /** Copia el PDF al caché (borrando copias viejas). Devuelve la ruta,
     *  "MUY_PESADO" si pasa de 50 MB, o null si no se pudo leer. */
    private fun copiarAlCache(activity: Activity, uri: Uri): String? {
        return try {
            // Una sola copia a la vez: la carpeta se vacía antes de copiar.
            val carpeta = File(activity.cacheDir, "pdf_recibido")
            carpeta.deleteRecursively()
            carpeta.mkdirs()
            var tamano = -1L
            var nombre = ""
            activity.contentResolver.query(
                uri, arrayOf(OpenableColumns.SIZE, OpenableColumns.DISPLAY_NAME), null, null, null,
            )?.use { c ->
                if (c.moveToFirst()) {
                    if (!c.isNull(0)) tamano = c.getLong(0)
                    if (!c.isNull(1)) nombre = c.getString(1) ?: ""
                }
            }
            if (tamano > MAX_BYTES) return "MUY_PESADO"
            // El nombre original sirve de título del apunte; se limpia de
            // separadores de carpeta.
            nombre = nombre.replace(Regex("[\\\\/:*?\"<>|]"), "_").trim()
            if (nombre.isEmpty()) nombre = "Documento.pdf"
            if (!nombre.lowercase().endsWith(".pdf")) nombre += ".pdf"
            val destino = File(carpeta, nombre)
            activity.contentResolver.openInputStream(uri)?.use { entrada ->
                FileOutputStream(destino).use { salida ->
                    val buf = ByteArray(64 * 1024)
                    var total = 0L
                    while (true) {
                        val n = entrada.read(buf)
                        if (n < 0) break
                        total += n
                        if (total > MAX_BYTES) {
                            salida.close()
                            destino.delete()
                            return "MUY_PESADO"
                        }
                        salida.write(buf, 0, n)
                    }
                }
            } ?: return null
            destino.absolutePath
        } catch (_: Exception) {
            null
        }
    }

    private fun enHilo(result: MethodChannel.Result, trabajo: () -> Any?) {
        hilo.execute {
            try {
                val r = trabajo()
                principal.post { result.success(r) }
            } catch (e: ErrorPdf) {
                principal.post { result.error(e.codigo, e.codigo, null) }
            } catch (e: OutOfMemoryError) {
                principal.post { result.error("MEMORIA", "MEMORIA", null) }
            } catch (e: Exception) {
                principal.post { result.error("DANADO", "DANADO", null) }
            }
        }
    }

    private class ErrorPdf(val codigo: String) : Exception(codigo)

    private fun <T> abrir(ruta: String, clave: String?, uso: (PdfRenderer) -> T): T {
        val archivo = File(ruta)
        if (!archivo.exists()) throw ErrorPdf("NO_EXISTE")
        val pfd = ParcelFileDescriptor.open(archivo, ParcelFileDescriptor.MODE_READ_ONLY)
        try {
            val renderer = try {
                if (Build.VERSION.SDK_INT >= 35 && !clave.isNullOrEmpty()) {
                    PdfRenderer(pfd, LoadParams.Builder().setPassword(clave).build())
                } else {
                    PdfRenderer(pfd)
                }
            } catch (e: SecurityException) {
                throw ErrorPdf(
                    when {
                        Build.VERSION.SDK_INT < 35 -> "CLAVE_NO_SOPORTADA"
                        clave.isNullOrEmpty() -> "CLAVE"
                        else -> "CLAVE_MALA"
                    },
                )
            } catch (e: java.io.IOException) {
                throw ErrorPdf("DANADO")
            }
            try {
                return uso(renderer)
            } finally {
                renderer.close()
            }
        } finally {
            try { pfd.close() } catch (_: Exception) {}
        }
    }

    private fun leerPagina(
        activity: Activity,
        r: PdfRenderer,
        indice: Int,
        conTexto: Boolean,
        conImagen: Boolean,
    ): Map<String, Any?> {
        if (indice < 0 || indice >= r.pageCount) throw ErrorPdf("PAGINA")
        val pagina = r.openPage(indice)
        try {
            val ancho = pagina.width
            val alto = pagina.height
            val fragmentos = ArrayList<List<Any>>()
            if (conTexto && Build.VERSION.SDK_INT >= 35) {
                for (c in pagina.textContents) {
                    val texto = c.text ?: continue
                    val cajas = c.bounds
                    val lineas = texto.split('\n')
                    if (cajas.size == lineas.size) {
                        for (i in lineas.indices) {
                            val b = cajas[i]
                            fragmentos.add(listOf(lineas[i], b.left.toDouble(), b.top.toDouble(), b.width().toDouble(), b.height().toDouble()))
                        }
                    } else if (cajas.isNotEmpty()) {
                        val b = cajas[0]
                        fragmentos.add(listOf(texto, b.left.toDouble(), b.top.toDouble(), b.width().toDouble(), b.height().toDouble()))
                    } else {
                        fragmentos.add(listOf(texto, 0.0, fragmentos.size * 20.0, 100.0, 10.0))
                    }
                }
            }
            var imagen: String? = null
            if (conImagen) {
                // ~200 ppp, con tope de 2200 px por lado: ML Kit lee bien y el
                // teléfono no se queda sin memoria con páginas grandes.
                var escala = 200f / 72f
                val mayor = maxOf(ancho, alto) * escala
                if (mayor > 2200f) escala *= 2200f / mayor
                val w = maxOf(1, (ancho * escala).toInt())
                val h = maxOf(1, (alto * escala).toInt())
                val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                try {
                    // PdfRenderer pinta sobre transparente: fondo blanco para el OCR.
                    bmp.eraseColor(Color.WHITE)
                    pagina.render(bmp, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                    val f = File(activity.cacheDir, "pdf_pagina_${System.nanoTime()}.jpg")
                    FileOutputStream(f).use { bmp.compress(Bitmap.CompressFormat.JPEG, 90, it) }
                    imagen = f.absolutePath
                } finally {
                    bmp.recycle()
                }
            }
            return mapOf(
                "ancho" to ancho,
                "alto" to alto,
                "texto" to fragmentos,
                "textoDisponible" to (Build.VERSION.SDK_INT >= 35),
                "imagen" to imagen,
            )
        } finally {
            pagina.close()
        }
    }
}
