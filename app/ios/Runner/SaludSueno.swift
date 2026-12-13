import Flutter
import Foundation
#if MATIX_HEALTHKIT
import HealthKit
#endif

/// Lectura OPCIONAL de sueño desde Salud (HealthKit). Canal
/// `dev.matix.matix/salud`, el mismo que Health Connect en Android.
///
/// APAGADA por defecto: el código de HealthKit solo se compila con la
/// condición `MATIX_HEALTHKIT`. Sin ella el binario no toca HealthKit y la
/// firma de TestFlight no cambia. Para encenderla hay que activar HealthKit en
/// el App ID, el entitlement y el texto de permiso (pasos en las notas de
/// SUEÑO, `SUENO.md`). El CI compila esta parte con la bandera en el job
/// `ios-build-check` para que no se pudra.
final class SaludSuenoPlugin: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let canal = FlutterMethodChannel(name: "dev.matix.matix/salud", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(SaludSuenoPlugin(), channel: canal)
  }

  #if MATIX_HEALTHKIT
  private let store = HKHealthStore()
  private var tipo: HKCategoryType { HKObjectType.categoryType(forIdentifier: .sleepAnalysis)! }
  #endif

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    #if MATIX_HEALTHKIT
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "estado":
      guard HKHealthStore.isHealthDataAvailable() else {
        result(["estado": "no_disponible", "permiso": false])
        return
      }
      // HealthKit no dice si se dio permiso de LECTURA (privacidad): solo si
      // ya se preguntó. "permiso" = ya se pidió.
      store.getRequestStatusForAuthorization(toShare: [], read: [tipo]) { estado, _ in
        DispatchQueue.main.async {
          result(["estado": "disponible", "permiso": estado == .unnecessary])
        }
      }
    case "pedirPermiso":
      store.requestAuthorization(toShare: nil, read: [tipo]) { ok, _ in
        DispatchQueue.main.async { result(ok) }
      }
    case "leerSueno":
      let desde = Date(timeIntervalSince1970: ((args["desde"] as? NSNumber)?.doubleValue ?? 0) / 1000)
      let hasta = Date(timeIntervalSince1970: ((args["hasta"] as? NSNumber)?.doubleValue ?? Date().timeIntervalSince1970 * 1000) / 1000)
      let pred = HKQuery.predicateForSamples(withStart: desde, end: hasta)
      let orden = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)
      let q = HKSampleQuery(sampleType: tipo, predicate: pred, limit: HKObjectQueryNoLimit, sortDescriptors: [orden]) { _, muestras, _ in
        let dormido = (muestras as? [HKCategorySample] ?? []).filter { s in
          s.value != HKCategoryValueSleepAnalysis.inBed.rawValue &&
            s.value != HKCategoryValueSleepAnalysis.awake.rawValue
        }
        // Junta tramos separados por menos de 1 h en una sola sesión.
        var sesiones: [(Date, Date)] = []
        for s in dormido {
          if let ult = sesiones.last, s.startDate.timeIntervalSince(ult.1) < 3600 {
            sesiones[sesiones.count - 1].1 = max(ult.1, s.endDate)
          } else {
            sesiones.append((s.startDate, s.endDate))
          }
        }
        let salida = sesiones.map {
          ["inicio": Int64($0.0.timeIntervalSince1970 * 1000), "fin": Int64($0.1.timeIntervalSince1970 * 1000)]
        }
        DispatchQueue.main.async { result(salida) }
      }
      store.execute(q)
    case "abrirInstalar":
      result(false)
    default:
      result(FlutterMethodNotImplemented)
    }
    #else
    switch call.method {
    case "estado":
      result(["estado": "apagado", "permiso": false])
    case "pedirPermiso", "abrirInstalar":
      result(false)
    case "leerSueno":
      result([[String: Int64]]())
    default:
      result(FlutterMethodNotImplemented)
    }
    #endif
  }
}
