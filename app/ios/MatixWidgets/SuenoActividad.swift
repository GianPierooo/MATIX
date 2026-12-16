import ActivityKit
import AppIntents
import Foundation

// Compartido por Runner y MatixWidgets (sesión SUEÑO).
//
// - SuenoActividadAtributos: la actividad en vivo "Durmiendo" (la inicia la
//   app; la pinta la extensión). Tiene que ser el mismo tipo en los dos
//   targets.
// - SuenoTocarIntent: "Me voy a dormir" / "Ya estoy despierto" desde el Centro
//   de control y desde la actividad en vivo. Es LiveActivityIntent: el sistema
//   lo corre en el proceso de la app, que deja el evento en la cola de la
//   alarma (Dart lo sube al volver), apaga los avisos de rutina y prende o
//   cierra la actividad. Si alguna vez corre en la extensión (MATIX_EXTENSION,
//   lo pone agregar_extension.rb), escribe en la cola del App Group.

@available(iOS 16.1, *)
struct SuenoActividadAtributos: ActivityAttributes {
  public struct ContentState: Codable, Hashable {
    /// Cuándo tocó "Me voy a dormir".
    var acostado: Date
    /// La alarma de mañana (nil si no hay).
    var alarma: Date?
  }
}

@available(iOS 17.0, *)
struct SuenoTocarIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "Sueño en Matix"
  static let openAppWhenRun: Bool = false
  static let isDiscoverable: Bool = false

  /// "dormir" o "despierto" (los tipos de la cola del widget Sueño).
  @Parameter(title: "Tipo") var tipo: String

  init() {}

  init(tipo: String) {
    self.tipo = tipo
  }

  func perform() async throws -> some IntentResult {
    #if MATIX_EXTENSION
      encolarAccion(tipo, "")
    #else
      await SuenoActividadApp.marcar(tipo, en: Date())
    #endif
    return .result()
  }
}
