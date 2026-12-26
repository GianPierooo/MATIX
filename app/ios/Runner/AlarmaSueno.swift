import Flutter
import Foundation
import SwiftUI
import UIKit
import UserNotifications
#if canImport(AlarmKit)
import AlarmKit
import AppIntents
#endif

/// Alarma de despertar de Sueño (sesión SUEÑO). Canal `dev.matix.matix/alarma`.
///
/// - iOS 26 o más: AlarmKit. Alarma de verdad: suena en silencio y en Focus,
///   con pantalla de alarma del sistema. El botón principal lo pone el sistema
///   (desde iOS 26.1 su texto no se puede cambiar; en 26.0 dice "Ya estoy
///   despierto"). El secundario es "5 min más" (tope configurable, 2 por
///   defecto): programa otra alarma fija a +5 min, sin cuenta regresiva, así no
///   hace falta una extensión de widget.
/// - iOS anterior: no hay alarmas para apps. Se programan 3 notificaciones
///   locales (a la hora, +2 y +4 min) con nivel "sensible al tiempo". No suenan
///   en modo silencio: es un aviso, no una alarma.
///
/// Lo que el usuario toca queda como evento en UserDefaults y Flutter lo
/// consume al volver (`eventos`) para registrar la hora real.
enum AlarmaStore {
  static let d = UserDefaults.standard
  private static let kEventos = "matix_alarma_eventos"
  static let kPospuso = "matix_alarma_pospuso"
  static let kMax = "matix_alarma_posponer_max"
  static let kMin = "matix_alarma_posponer_min"
  static let kTitulo = "matix_alarma_titulo"
  /// Volver a sonar a los N min de apagarla para ver si sigue de pie.
  static let kComprobar = "matix_alarma_comprobar"
  static let kComprobarMin = "matix_alarma_comprobar_min"
  static let kModoComprobar = "matix_alarma_modo_comprobar"

  static var titulo: String { d.string(forKey: kTitulo) ?? "Ya tienes que levantarte" }
  static var posponerMax: Int { d.object(forKey: kMax) as? Int ?? 2 }
  static var posponerMin: Int { d.object(forKey: kMin) as? Int ?? 5 }
  static var comprobar: Bool { d.bool(forKey: kComprobar) }
  static var comprobarMin: Int { d.object(forKey: kComprobarMin) as? Int ?? 5 }

  static func agregarEvento(_ tipo: String, _ en: Date = Date()) {
    var arr = d.array(forKey: kEventos) as? [[String: Any]] ?? []
    arr.append(["tipo": tipo, "en": Int64(en.timeIntervalSince1970 * 1000)])
    if arr.count > 30 { arr.removeFirst(arr.count - 30) }
    d.set(arr, forKey: kEventos)
  }

  static func consumirEventos() -> [[String: Any]] {
    let arr = d.array(forKey: kEventos) as? [[String: Any]] ?? []
    d.set([], forKey: kEventos)
    return arr
  }
}

#if canImport(AlarmKit)
@available(iOS 26.0, *)
struct MatixAlarmaMeta: AlarmMetadata {}

@available(iOS 26.0, *)
enum AlarmaKit {
  static func alerta(conPosponer: Bool, texto: String? = nil) -> AlarmPresentation.Alert {
    let titulo = LocalizedStringResource(String.LocalizationValue(texto ?? AlarmaStore.titulo))
    let posponer = AlarmButton(
      text: LocalizedStringResource(String.LocalizationValue("\(AlarmaStore.posponerMin) min más")),
      textColor: .white,
      systemImageName: "zzz")
    if #available(iOS 26.1, *) {
      return AlarmPresentation.Alert(
        title: titulo,
        secondaryButton: conPosponer ? posponer : nil,
        secondaryButtonBehavior: conPosponer ? .custom : nil)
    } else {
      return AlarmPresentation.Alert(
        title: titulo,
        stopButton: AlarmButton(text: "Ya estoy despierto", textColor: .white, systemImageName: "sun.max"),
        secondaryButton: conPosponer ? posponer : nil,
        secondaryButtonBehavior: conPosponer ? .custom : nil)
    }
  }

  @discardableResult
  static func programar(en fecha: Date, conPosponer: Bool, texto: String? = nil) async throws -> UUID {
    let id = UUID()
    let attrs = AlarmAttributes<MatixAlarmaMeta>(
      presentation: AlarmPresentation(alert: alerta(conPosponer: conPosponer, texto: texto)),
      metadata: MatixAlarmaMeta(),
      tintColor: Color.orange)
    let config = AlarmManager.AlarmConfiguration<MatixAlarmaMeta>(
      countdownDuration: nil,
      schedule: .fixed(fecha),
      attributes: attrs,
      stopIntent: DespiertoIntent(alarmID: id.uuidString),
      secondaryIntent: conPosponer ? PosponerIntent(alarmID: id.uuidString) : nil)
    _ = try await AlarmManager.shared.schedule(id: id, configuration: config)
    return id
  }

  static func cancelarTodas() {
    let todas = (try? AlarmManager.shared.alarms) ?? []
    for a in todas { try? AlarmManager.shared.cancel(id: a.id) }
  }

  static func estadoPermiso() -> String {
    switch AlarmManager.shared.authorizationState {
    case .authorized: return "autorizada"
    case .denied: return "denegada"
    case .notDetermined: return "sin_decidir"
    @unknown default: return "sin_decidir"
    }
  }
}

@available(iOS 26.0, *)
struct DespiertoIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "Ya estoy despierto"
  static let openAppWhenRun: Bool = false

  @Parameter(title: "Alarma")
  var alarmID: String

  init() { alarmID = "" }
  init(alarmID: String) { self.alarmID = alarmID }

  func perform() async throws -> some IntentResult {
    if let id = UUID(uuidString: alarmID) { try? AlarmManager.shared.stop(id: id) }
    AlarmaStore.d.set(0, forKey: AlarmaStore.kPospuso)
    if AlarmaStore.d.bool(forKey: AlarmaStore.kModoComprobar) {
      // "¿Sigues de pie?" apagada: listo, no vuelve a sonar.
      AlarmaStore.d.set(false, forKey: AlarmaStore.kModoComprobar)
      return .result()
    }
    AlarmaStore.agregarEvento("despierto")
    if AlarmaStore.comprobar {
      // Vuelve a sonar en unos minutos, sin posponer, para ver si sigue de pie.
      AlarmaStore.d.set(true, forKey: AlarmaStore.kModoComprobar)
      let en = Date().addingTimeInterval(TimeInterval(AlarmaStore.comprobarMin * 60))
      _ = try? await AlarmaKit.programar(en: en, conPosponer: false, texto: "¿Sigues de pie?")
    }
    return .result()
  }
}

@available(iOS 26.0, *)
struct PosponerIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "5 min más"
  static let openAppWhenRun: Bool = false

  @Parameter(title: "Alarma")
  var alarmID: String

  init() { alarmID = "" }
  init(alarmID: String) { self.alarmID = alarmID }

  func perform() async throws -> some IntentResult {
    if let id = UUID(uuidString: alarmID) { try? AlarmManager.shared.stop(id: id) }
    let usadas = AlarmaStore.d.integer(forKey: AlarmaStore.kPospuso) + 1
    AlarmaStore.d.set(usadas, forKey: AlarmaStore.kPospuso)
    AlarmaStore.agregarEvento("pospuso")
    let en = Date().addingTimeInterval(TimeInterval(AlarmaStore.posponerMin * 60))
    _ = try? await AlarmaKit.programar(en: en, conPosponer: usadas < AlarmaStore.posponerMax)
    return .result()
  }
}
#endif

/// Respaldo antes de iOS 26: 3 avisos locales seguidos.
enum AlarmaAvisos {
  static let prefijo = "matix-alarma-"

  static func programar(_ fechas: [(Int, Date)]) {
    let c = UNUserNotificationCenter.current()
    cancelar {
      for (id, fecha) in fechas {
        for k in 0..<3 {
          let cuando = fecha.addingTimeInterval(TimeInterval(k * 120))
          if cuando <= Date() { continue }
          let contenido = UNMutableNotificationContent()
          contenido.title = AlarmaStore.titulo
          contenido.body = k == 0
            ? "Toca para abrir Matix y marcar que ya estás despierto."
            : "Sigue sonando. Ábreme y toca \"Ya estoy despierto\"."
          contenido.sound = .default
          if #available(iOS 15.0, *) { contenido.interruptionLevel = .timeSensitive }
          contenido.userInfo = ["payload": "sueno_despertar"]
          let comps = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: cuando)
          let req = UNNotificationRequest(
            identifier: "\(prefijo)\(id)-\(k)",
            content: contenido,
            trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
          c.add(req)
        }
      }
    }
  }

  static func cancelar(_ luego: (() -> Void)? = nil) {
    let c = UNUserNotificationCenter.current()
    c.getPendingNotificationRequests { reqs in
      let ids = reqs.map(\.identifier).filter { $0.hasPrefix(prefijo) }
      c.removePendingNotificationRequests(withIdentifiers: ids)
      c.removeDeliveredNotifications(withIdentifiers: ids)
      luego?()
    }
  }
}

final class AlarmaSuenoPlugin: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let canal = FlutterMethodChannel(name: "dev.matix.matix/alarma", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(AlarmaSuenoPlugin(), channel: canal)
  }

  private var usaAlarmKit: Bool {
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *) { return true }
    #endif
    return false
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "programar":
      if let t = args["titulo"] as? String { AlarmaStore.d.set(t, forKey: AlarmaStore.kTitulo) }
      if let m = args["posponerMax"] as? Int { AlarmaStore.d.set(m, forKey: AlarmaStore.kMax) }
      if let m = args["posponerMin"] as? Int { AlarmaStore.d.set(m, forKey: AlarmaStore.kMin) }
      AlarmaStore.d.set(args["comprobar"] as? Bool ?? false, forKey: AlarmaStore.kComprobar)
      if let m = args["comprobarMin"] as? Int { AlarmaStore.d.set(m, forKey: AlarmaStore.kComprobarMin) }
      let lista = (args["alarmas"] as? [[String: Any]] ?? []).compactMap { m -> (Int, Date)? in
        guard let id = (m["id"] as? NSNumber)?.intValue,
              let en = (m["en"] as? NSNumber)?.doubleValue else { return nil }
        return (id, Date(timeIntervalSince1970: en / 1000))
      }.filter { $0.1 > Date() }
      // La actividad en vivo muestra la alarma de esa mañana.
      SuenoActividadApp.guardarAlarmas(lista.map { $0.1 })
      programar(lista, result: result)
    case "cancelar":
      SuenoActividadApp.guardarAlarmas([])
      cancelar()
      result(true)
    case "actividadIniciar":
      let ms = (args["acostado"] as? NSNumber)?.doubleValue ?? Date().timeIntervalSince1970 * 1000
      Task { await SuenoActividadApp.iniciar(acostado: Date(timeIntervalSince1970: ms / 1000)) }
      result(true)
    case "actividadTerminar":
      Task { await SuenoActividadApp.terminar() }
      result(true)
    case "estado":
      estado(result)
    case "pedirPermiso":
      pedirPermiso(result)
    case "eventos":
      result(AlarmaStore.consumirEventos())
    case "rutina":
      // Ids de los avisos de rutina por noche, para que "Me voy a dormir"
      // desde Siri o Atajos los quite sin abrir la app (SuenoAtajos.swift).
      SuenoAtajosStore.guardarRutina(args["noches"] as? [[String: Any]] ?? [])
      result(true)
    case "detener":
      AlarmaAvisos.cancelar()
      result(true)
    case "abrirAjustesExactas", "abrirAjustesPantallaCompleta":
      if let url = URL(string: UIApplication.openSettingsURLString) {
        UIApplication.shared.open(url)
      }
      result(true)
    case "crearEnReloj":
      // Apple no deja que las apps creen alarmas en el Reloj.
      result(false)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func programar(_ lista: [(Int, Date)], result: @escaping FlutterResult) {
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *) {
      Task {
        AlarmaKit.cancelarTodas()
        AlarmaAvisos.cancelar()
        var n = 0
        for (_, fecha) in lista {
          do {
            try await AlarmaKit.programar(en: fecha, conPosponer: AlarmaStore.posponerMax > 0)
            n += 1
          } catch {
            NSLog("Matix alarma: no pude programar (\(error))")
          }
        }
        AlarmaStore.d.set(0, forKey: AlarmaStore.kPospuso)
        await MainActor.run { result(n) }
      }
      return
    }
    #endif
    AlarmaAvisos.programar(lista)
    result(lista.count)
  }

  private func cancelar() {
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *) { AlarmaKit.cancelarTodas() }
    #endif
    AlarmaAvisos.cancelar()
  }

  private func estado(_ result: @escaping FlutterResult) {
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *) {
      let permiso = AlarmaKit.estadoPermiso()
      result([
        "plataforma": "alarmkit",
        "soportada": true,
        "autorizada": permiso == "autorizada",
        "permiso": permiso,
        "pantallaCompleta": true,
        "notificaciones": true,
        "sonando": false,
      ])
      return
    }
    #endif
    UNUserNotificationCenter.current().getNotificationSettings { s in
      let ok = s.authorizationStatus == .authorized || s.authorizationStatus == .provisional
      DispatchQueue.main.async {
        result([
          "plataforma": "notificacion",
          "soportada": false,
          "autorizada": ok,
          "pantallaCompleta": false,
          "notificaciones": ok,
          "sonando": false,
        ])
      }
    }
  }

  private func pedirPermiso(_ result: @escaping FlutterResult) {
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *) {
      Task {
        let r = (try? await AlarmManager.shared.requestAuthorization()) ?? .denied
        await MainActor.run { result(r == .authorized) }
      }
      return
    }
    #endif
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in
      DispatchQueue.main.async { result(ok) }
    }
  }
}
