import AppIntents
import Foundation
import UserNotifications

/// Marcar el sueño sin abrir Matix en el iPhone (sesión SUEÑO).
///
/// Dos App Intents en el target Runner (sin extensión ni capacidades nuevas:
/// no cambia la firma de TestFlight). Con ellos funcionan:
///  - Siri: "Me voy a dormir en Matix", "Ya estoy despierto en Matix".
///  - Spotlight y la app Atajos (aparecen solos como atajos de Matix).
///  - El botón de Acción (iPhone 15 Pro o más) y Tocar atrás (Accesibilidad).
///  - Automatización de Atajos "Cuando empieza la hora de dormir" / "Al
///    despertar" (docs/Sueno_Atajos_iPhone.md).
///
/// Cada intent deja un evento en la misma cola de la alarma
/// ([AlarmaStore.agregarEvento]) con la hora REAL; Flutter lo sube al volver a
/// la app (`procesarEventosAlarma`). "Me voy a dormir" además quita al toque los
/// avisos de rutina de esa noche: Dart guarda sus ids con `rutina`.
enum SuenoAtajosStore {
  static let kRutina = "matix_sueno_rutina"

  /// Lo mismo que `nocheDeAcostarse` en Dart: antes del mediodía de Lima es
  /// la noche de ayer. "yyyy-MM-dd".
  static func nocheDeAcostarse(_ instante: Date) -> String {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "America/Lima") ?? .current
    var dia = instante
    if cal.component(.hour, from: instante) < 12 {
      dia = cal.date(byAdding: .day, value: -1, to: instante) ?? instante
    }
    let c = cal.dateComponents([.year, .month, .day], from: dia)
    return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
  }

  /// Guarda las noches de la rutina con sus ids (lo manda Dart al programar).
  static func guardarRutina(_ noches: [[String: Any]]) {
    UserDefaults.standard.set(noches, forKey: kRutina)
  }

  /// Quita los avisos de rutina pendientes de la noche en que se acostó.
  static func silenciarRutina(en: Date) {
    let noche = nocheDeAcostarse(en)
    let arr = UserDefaults.standard.array(forKey: kRutina) as? [[String: Any]] ?? []
    var ids: [String] = []
    for e in arr where (e["noche"] as? String) == noche {
      for x in (e["ids"] as? [Any]) ?? [] {
        if let n = x as? NSNumber { ids.append(n.stringValue) }
      }
    }
    if !ids.isEmpty {
      UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }
  }

  static func hora(_ d: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "es_PE")
    f.timeZone = TimeZone(identifier: "America/Lima")
    f.dateFormat = "HH:mm"
    return f.string(from: d)
  }
}

@available(iOS 16.0, *)
struct MeVoyADormirIntent: AppIntent {
  static let title: LocalizedStringResource = "Me voy a dormir"
  static let description = IntentDescription(
    "Anota en Matix la hora en que te acuestas, sin abrir la app.")
  static let openAppWhenRun: Bool = false

  func perform() async throws -> some IntentResult & ProvidesDialog {
    let ahora = Date()
    // Evento en la cola, avisos de rutina fuera y actividad en vivo.
    await SuenoActividadApp.marcar("dormir", en: ahora)
    let texto = "Listo, que descanses. Anotado a las \(SuenoAtajosStore.hora(ahora))."
    return .result(dialog: "\(texto)")
  }
}

@available(iOS 16.0, *)
struct YaEstoyDespiertoIntent: AppIntent {
  static let title: LocalizedStringResource = "Ya estoy despierto"
  static let description = IntentDescription(
    "Anota en Matix la hora en que te despertaste, sin abrir la app.")
  static let openAppWhenRun: Bool = false

  func perform() async throws -> some IntentResult & ProvidesDialog {
    let ahora = Date()
    await SuenoActividadApp.marcar("despierto", en: ahora)
    let texto = "Buenos días. Te despertaste a las \(SuenoAtajosStore.hora(ahora))."
    return .result(dialog: "\(texto)")
  }
}

/// Atajos de Matix que el iPhone registra solo al instalar (Siri, Spotlight,
/// Atajos). Las frases deben llevar el nombre de la app.
@available(iOS 16.0, *)
struct MatixAtajos: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: MeVoyADormirIntent(),
      phrases: [
        "Me voy a dormir en \(.applicationName)",
        "Me voy a dormir con \(.applicationName)",
        "Hora de dormir en \(.applicationName)",
      ],
      shortTitle: "Me voy a dormir",
      systemImageName: "moon.zzz.fill"
    )
    AppShortcut(
      intent: YaEstoyDespiertoIntent(),
      phrases: [
        "Ya estoy despierto en \(.applicationName)",
        "Ya me desperté en \(.applicationName)",
        "Ya estoy despierto con \(.applicationName)",
      ],
      shortTitle: "Ya estoy despierto",
      systemImageName: "sun.max.fill"
    )
  }
}
