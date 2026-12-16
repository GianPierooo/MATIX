import ActivityKit
import Foundation

/// La parte de la app de la actividad en vivo de Sueño (sesión SUEÑO).
///
/// Mientras duermes, en la pantalla de bloqueo y en la Isla dinámica:
/// "Durmiendo desde las 23:10 · Alarma 6:00" con "Ya estoy despierto". La
/// pinta la extensión MatixWidgets (SuenoExtras.swift), que hoy está APAGADA:
/// sin ella, o sin NSSupportsLiveActivities en Info.plist (lo agrega
/// `agregar_extension.rb --activar`), `areActivitiesEnabled` es falso y aquí no
/// pasa nada. No cambia la firma.
enum SuenoActividadApp {
  /// Las próximas alarmas (ms), las guarda el canal al programar.
  static let kAlarmas = "matix_alarmas_ms"

  static func guardarAlarmas(_ fechas: [Date]) {
    UserDefaults.standard.set(fechas.map { $0.timeIntervalSince1970 * 1000 }, forKey: kAlarmas)
  }

  /// La alarma de esa mañana: la primera en las 16 h siguientes.
  static func proximaAlarma(despues t: Date) -> Date? {
    let arr = UserDefaults.standard.array(forKey: kAlarmas) as? [Double] ?? []
    return arr.map { Date(timeIntervalSince1970: $0 / 1000) }
      .filter { $0 > t && $0.timeIntervalSince(t) < 16 * 3600 }
      .min()
  }

  /// Un toque desde Siri, Atajos, el Centro de control o la actividad en
  /// vivo, en el proceso de la app (sin Flutter).
  static func marcar(_ tipo: String, en: Date) async {
    AlarmaStore.agregarEvento(tipo, en)
    if tipo == "dormir" {
      SuenoAtajosStore.silenciarRutina(en: en)
      await iniciar(acostado: en)
    } else if tipo == "despierto" {
      await terminar()
    }
  }

  static func iniciar(acostado: Date) async {
    // Un "Me voy a dormir" viejo (subido tarde de la cola) no abre nada.
    guard Date().timeIntervalSince(acostado) < 12 * 3600 else { return }
    guard #available(iOS 16.2, *) else { return }
    guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
    await terminar()
    let alarma = proximaAlarma(despues: acostado)
    let estado = SuenoActividadAtributos.ContentState(acostado: acostado, alarma: alarma)
    // Si nadie la cierra, deja de valer 3 h después de la alarma.
    let vence = (alarma ?? acostado.addingTimeInterval(10 * 3600)).addingTimeInterval(3 * 3600)
    do {
      _ = try Activity.request(
        attributes: SuenoActividadAtributos(),
        content: .init(state: estado, staleDate: vence),
        pushType: nil)
    } catch {
      NSLog("Matix: no pude iniciar la actividad de sueño (\(error.localizedDescription)).")
    }
  }

  static func terminar() async {
    guard #available(iOS 16.2, *) else { return }
    for a in Activity<SuenoActividadAtributos>.activities {
      await a.end(nil, dismissalPolicy: .immediate)
    }
  }
}
