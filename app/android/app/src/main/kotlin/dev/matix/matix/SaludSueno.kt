package dev.matix.matix

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import androidx.activity.ComponentActivity
import androidx.activity.result.ActivityResultLauncher
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.PermissionController
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.SleepSessionRecord
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import java.time.Instant

/**
 * Lectura OPCIONAL de sueño desde Health Connect (sesión SUEÑO).
 *
 * La fuente principal de Sueño son los toques "Me voy a dormir" / "Ya estoy
 * despierto"; esto solo rellena noches sin registro. Solo lee
 * (`READ_SLEEP`), nunca escribe. Health Connect necesita Android 9+ y Google
 * Play services; si no está, la app lo dice y sigue sin él.
 *
 * El permiso se pide desde [SaludPermisoActivity] (una ComponentActivity
 * mínima) para no cambiar MainActivity a FlutterFragmentActivity.
 */
object SaludSueno {
    val PERMISO = HealthPermission.getReadPermission(SleepSessionRecord::class)
    private const val PAQUETE = "com.google.android.apps.healthdata"
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    /** Resultado pendiente del pedido de permiso. */
    @Volatile var pendiente: MethodChannel.Result? = null

    fun estado(ctx: Context): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) return "no_disponible"
        return when (HealthConnectClient.getSdkStatus(ctx, PAQUETE)) {
            HealthConnectClient.SDK_AVAILABLE -> "disponible"
            HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED -> "falta_instalar"
            else -> "no_disponible"
        }
    }

    fun registrar(act: Activity, engine: FlutterEngine) {
        val ctx = act.applicationContext
        MethodChannel(engine.dartExecutor.binaryMessenger, "dev.matix.matix/salud")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "estado" -> {
                        val e = estado(ctx)
                        if (e != "disponible") {
                            result.success(mapOf("estado" to e, "permiso" to false))
                            return@setMethodCallHandler
                        }
                        scope.launch {
                            val ok = try {
                                HealthConnectClient.getOrCreate(ctx).permissionController
                                    .getGrantedPermissions().contains(PERMISO)
                            } catch (_: Exception) {
                                false
                            }
                            result.success(mapOf("estado" to e, "permiso" to ok))
                        }
                    }
                    "pedirPermiso" -> {
                        if (estado(ctx) != "disponible") {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        pendiente?.success(false)
                        pendiente = result
                        act.startActivity(
                            Intent(act, SaludPermisoActivity::class.java)
                                .setAction(SaludPermisoActivity.ACCION_PEDIR),
                        )
                    }
                    "abrirInstalar" -> {
                        try {
                            act.startActivity(
                                Intent(
                                    Intent.ACTION_VIEW,
                                    Uri.parse("market://details?id=$PAQUETE&url=healthconnect%3A%2F%2Fonboarding"),
                                ).setPackage("com.android.vending"),
                            )
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "leerSueno" -> {
                        val desde = (call.argument<Number>("desde") ?: 0).toLong()
                        val hasta = (call.argument<Number>("hasta") ?: System.currentTimeMillis()).toLong()
                        if (estado(ctx) != "disponible") {
                            result.success(emptyList<Map<String, Long>>())
                            return@setMethodCallHandler
                        }
                        scope.launch {
                            try {
                                val r = HealthConnectClient.getOrCreate(ctx).readRecords(
                                    ReadRecordsRequest(
                                        recordType = SleepSessionRecord::class,
                                        timeRangeFilter = TimeRangeFilter.between(
                                            Instant.ofEpochMilli(desde),
                                            Instant.ofEpochMilli(hasta),
                                        ),
                                    ),
                                )
                                result.success(
                                    r.records.map {
                                        mapOf(
                                            "inicio" to it.startTime.toEpochMilli(),
                                            "fin" to it.endTime.toEpochMilli(),
                                        )
                                    },
                                )
                            } catch (e: Exception) {
                                result.error("salud", e.message, null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}

/**
 * Pide el permiso de lectura de sueño, o muestra la explicación de
 * privacidad cuando Health Connect la pide (obligatoria para que el sistema
 * muestre el diálogo de permisos).
 */
class SaludPermisoActivity : ComponentActivity() {
    companion object {
        const val ACCION_PEDIR = "dev.matix.matix.SALUD_PEDIR"
    }

    private lateinit var lanzador: ActivityResultLauncher<Set<String>>

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        lanzador = registerForActivityResult(
            PermissionController.createRequestPermissionResultContract(),
        ) { otorgados ->
            SaludSueno.pendiente?.success(otorgados.contains(SaludSueno.PERMISO))
            SaludSueno.pendiente = null
            finish()
        }
        if (intent?.action == ACCION_PEDIR) {
            if (savedInstanceState == null) lanzador.launch(setOf(SaludSueno.PERMISO))
            return
        }
        // Explicación de privacidad (ACTION_SHOW_PERMISSIONS_RATIONALE /
        // VIEW_PERMISSION_USAGE).
        setContentView(explicacion())
    }

    private fun dp(v: Int) =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), resources.displayMetrics).toInt()

    private fun explicacion(): LinearLayout {
        val raiz = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.WHITE)
            setPadding(dp(28), dp(48), dp(28), dp(48))
        }
        raiz.addView(TextView(this).apply {
            text = "Matix y tu sueño"
            setTextColor(Color.parseColor("#141722"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 22f)
        })
        raiz.addView(TextView(this).apply {
            text = "Matix solo lee a qué hora empezó y terminó cada sesión de sueño, " +
                "para anotar las noches en que no tocaste los botones de Sueño. " +
                "No escribe nada en Health Connect y no comparte tus datos con nadie: " +
                "quedan en tu base de datos personal."
            setTextColor(Color.parseColor("#3A3F52"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
            setPadding(0, dp(12), 0, dp(24))
        })
        raiz.addView(Button(this).apply {
            text = "Entendido"
            isAllCaps = false
            setOnClickListener { finish() }
        })
        return raiz
    }

    override fun onDestroy() {
        if (isFinishing && intent?.action == ACCION_PEDIR && SaludSueno.pendiente != null) {
            SaludSueno.pendiente?.success(false)
            SaludSueno.pendiente = null
        }
        super.onDestroy()
    }
}
