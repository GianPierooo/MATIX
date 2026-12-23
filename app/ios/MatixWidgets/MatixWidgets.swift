// Widgets de pantalla de inicio de Matix en el iPhone (WidgetKit, iOS 17+).
//
// APAGADO: este target no está en Runner.xcodeproj. Lo agrega
// `agregar_extension.rb` (el CI lo hace en una copia para comprobar que
// compila; para encenderlo de verdad, ver docs/Widgets.md §3).
//
// Igual que en Android:
//  - Solo pinta la "foto" que publica Dart (`publicarWidgets`) en el App Group
//    `group.dev.matix.matix` (home_widget guarda Strings en ese UserDefaults).
//  - Los botones (iOS 17, App Intents) escriben la acción en la cola con el
//    MISMO formato que Android y repintan; Dart la sube al abrir Matix.
//  - Sin lógica de negocio: solo lo que depende de la hora (botón de Sueño).

import AppIntents
import SwiftUI
import UIKit
import WidgetKit

let kGrupoMatix = "group.dev.matix.matix"

// MARK: - Datos y cola

struct DatosMatix {
  let d = UserDefaults(suiteName: kGrupoMatix)

  func s(_ k: String) -> String { d?.string(forKey: k) ?? "" }
  func n(_ k: String) -> Int64 { Int64(s(k)) ?? 0 }
  func i(_ k: String) -> Int { Int(s(k)) ?? 0 }

  var cola: [[String: Any]] {
    guard let t = d?.string(forKey: "cola"),
      let data = t.data(using: .utf8),
      let a = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
    else { return [] }
    return a
  }

  func pendientes(_ tipo: String) -> [[String: Any]] {
    cola.filter { ($0["t"] as? String) == tipo }
  }

  func pendiente(_ tipo: String, _ arg: String) -> Bool {
    !arg.isEmpty && pendientes(tipo).contains { ($0["a"] as? String) == arg }
  }

  /// Si ahora cae en una de las dos noches del horario de sueño que publica
  /// Dart (`noche_0_*`, `noche_1_*`). Igual que `WidgetsMatix.esNoche`.
  func esNoche() -> Bool {
    let ahora: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    for k in 0..<2 {
      let ini: Int64 = n("noche_\(k)_ini_ms")
      let fin: Int64 = n("noche_\(k)_fin_ms")
      if ini > 0 && ahora >= ini && ahora < fin { return true }
    }
    return false
  }

  /// La pose de Matix en Hoy: la que manda Dart, duerme de noche y celebra si
  /// lo último de hoy se marcó Hecho desde el widget. Igual que en Android.
  func poseHoy(todoHecho: Bool) -> String {
    let vacio: Bool = s("vacio") != "0"
    var base: String = s("hoy_pose")
    if base.isEmpty { base = vacio ? "visor-vacio" : "feliz" }
    if base == "visor-vacio" { return base }
    if esNoche() { return "duerme" }
    if todoHecho { return "celebra" }
    return base
  }
}

/// El nombre en el catálogo de assets de cada pose (`assets/mascota/`).
func imagenPose(_ pose: String) -> String {
  switch pose {
  case "sorpresa": return "MatixSorpresa"
  case "celebra": return "MatixCelebra"
  case "duerme": return "MatixDuerme"
  case "visor-vacio": return "MatixVisorVacio"
  default: return "MatixFeliz"
  }
}

/// Matix en un widget, al tamaño de un ícono.
struct MatixPose: View {
  let pose: String
  var tam: CGFloat = 28

  var body: some View {
    Image(imagenPose(pose)).resizable().scaledToFit().frame(width: tam, height: tam)
      .accessibilityLabel("Matix")
  }
}

/// Guarda el toque en la cola (mismo formato que `AccionWidgetReceiver` de
/// Android y que `cola_widgets.dart`).
func encolarAccion(_ tipo: String, _ arg: String) {
  guard let d = UserDefaults(suiteName: kGrupoMatix) else { return }
  var a: [[String: Any]] = DatosMatix().cola
  let ahora = Int64(Date().timeIntervalSince1970 * 1000)
  // Doble toque en menos de 1,5 s: cuenta una vez.
  for x in a {
    let mismo: Bool = (x["t"] as? String) == tipo && (x["a"] as? String) == arg
    let en: Int64 = (x["en"] as? NSNumber)?.int64Value ?? 0
    if mismo && ahora - en < 1500 { return }
  }
  a.append([
    "id": "\(ahora)-\(Int.random(in: 100000...999999))",
    "t": tipo,
    "a": arg,
    "en": ahora,
  ])
  if let data = try? JSONSerialization.data(withJSONObject: a),
    let t = String(data: data, encoding: .utf8)
  {
    d.set(t, forKey: "cola")
  }
  d.set("\(ahora)", forKey: "ultimo_toque_ms")
}

struct AccionMatixIntent: AppIntent {
  static let title: LocalizedStringResource = "Acción de Matix"
  static let openAppWhenRun: Bool = false

  @Parameter(title: "Tipo") var tipo: String
  @Parameter(title: "Dato") var arg: String

  init() {}

  init(tipo: String, arg: String) {
    self.tipo = tipo
    self.arg = arg
  }

  func perform() async throws -> some IntentResult {
    encolarAccion(tipo, arg)
    return .result()
  }
}

/// Deep link que entiende `home_widget` (necesita el parámetro `homeWidget`).
func enlace(_ payload: String) -> URL {
  let p = payload.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "hoy"
  return URL(string: "matixwidget://abrir?payload=\(p)&homeWidget")!
}

// MARK: - Paleta (espejo de lib/theme/matix_colors.dart)

extension Color {
  static func matix(_ claro: UInt32, _ oscuro: UInt32) -> Color {
    Color(
      UIColor { t in
        let v = t.userInterfaceStyle == .dark ? oscuro : claro
        return UIColor(
          red: CGFloat((v >> 16) & 0xFF) / 255,
          green: CGFloat((v >> 8) & 0xFF) / 255,
          blue: CGFloat(v & 0xFF) / 255,
          alpha: 1)
      })
  }
}

enum Paleta {
  static let fondo = Color.matix(0xFFFFFF, 0x161B2E)
  static let fondoHi = Color.matix(0xEAF0FA, 0x1B2138)
  static let texto = Color.matix(0x0F172A, 0xE8ECF4)
  static let suave = Color.matix(0x5B6478, 0x8A93A8)
  static let azul = Color.matix(0x1A66DB, 0x2D7FF9)
  static let verde = Color.matix(0x0B7A43, 0x21D07A)
  static let rojo = Color.matix(0xD42A3C, 0xFF4D5E)
  static let ambar = Color.matix(0x9A5B00, 0xE0A33A)
  static let morado = Color.matix(0x6B4FD8, 0x9B7BFF)
  static let teal = Color.matix(0x0B7474, 0x3CCFCF)
  static let sobreColor = Color.matix(0xFFFFFF, 0x0B0F1A)
}

struct Eti: View {
  let t: String
  var body: some View {
    Text(t.uppercased()).font(.system(size: 11, weight: .bold)).tracking(0.6)
      .foregroundStyle(Paleta.suave).lineLimit(1)
  }
}

struct Sub: View {
  let t: String
  var body: some View {
    Text(t).font(.system(size: 12)).foregroundStyle(Paleta.suave).lineLimit(1)
  }
}

struct Pildora: View {
  let t: String
  let color: Color
  var suave = false
  var body: some View {
    Text(t).font(.system(size: 13, weight: .bold))
      .foregroundStyle(suave ? Paleta.texto : Paleta.sobreColor)
      .padding(.horizontal, 12).padding(.vertical, 7)
      .background(suave ? Paleta.fondoHi : color, in: Capsule())
      .lineLimit(1)
  }
}

// MARK: - Línea de tiempo

struct Entrada: TimelineEntry {
  let date: Date
}

/// Las fotos las empuja la app; aquí solo se repinta cada 30 min (lo que
/// depende de la hora, como el botón de Sueño).
struct Proveedor: TimelineProvider {
  func placeholder(in context: Context) -> Entrada { Entrada(date: Date()) }

  func getSnapshot(in context: Context, completion: @escaping (Entrada) -> Void) {
    completion(Entrada(date: Date()))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<Entrada>) -> Void) {
    let ahora = Date()
    let entradas = (0..<5).map { Entrada(date: ahora.addingTimeInterval(Double($0) * 1800)) }
    completion(Timeline(entries: entradas, policy: .after(ahora.addingTimeInterval(9000))))
  }
}

// MARK: - Plata

struct PlataVista: View {
  @Environment(\.widgetFamily) var familia
  let d = DatosMatix()

  var body: some View {
    let hay = d.s("plata_hay") == "1"
    let neg = d.s("plata_neg") == "1"
    let chico = familia == .systemSmall
    VStack(alignment: .leading, spacing: 3) {
      HStack {
        Eti(t: hay ? d.s(chico ? "plata_eti_corta" : "plata_eti") : "Plata")
        Spacer()
        if !chico {
          Link(destination: enlace("anotar:gasto")) { Pildora(t: "+ gasto", color: Paleta.verde, suave: true) }
        }
      }
      Text(hay ? d.s(chico ? "plata_monto_corto" : "plata_monto") : "S/ --")
        .font(.system(size: 28, weight: .bold)).foregroundStyle(neg ? Paleta.rojo : Paleta.verde)
        .minimumScaleFactor(0.6).lineLimit(1)
      Sub(t: hay ? d.s("plata_sub") : "Abre Finanzas para calcularlo")
      // El tipo de cambio (solo con cuentas en dólares), en ámbar si no es el
      // de hoy. Igual que PlataWidgetProvider.kt.
      let tc: String = (hay && !chico) ? d.s("plata_tc") : ""
      if !tc.isEmpty {
        Text(tc).font(.system(size: 11))
          .foregroundStyle(d.s("plata_tc_viejo") == "1" ? Paleta.ambar : Paleta.suave)
          .lineLimit(2)
      }
      Spacer(minLength: 0)
      if chico {
        Link(destination: enlace("anotar:gasto")) { Pildora(t: "+ gasto", color: Paleta.verde, suave: true) }
      } else if d.s("plata_pago_hay") == "1" {
        HStack {
          VStack(alignment: .leading, spacing: 1) {
            Text(d.s("plata_pago_titulo")).font(.system(size: 14, weight: .medium))
              .foregroundStyle(Paleta.texto).lineLimit(1)
            Sub(t: d.s("plata_pago_sub"))
          }
          Spacer()
          let id = d.s("plata_pago_id")
          if !id.isEmpty && !d.s("plata_pago_accion").isEmpty {
            if d.pendiente("aviso", id) {
              Pildora(t: "Listo", color: Paleta.verde, suave: true)
            } else {
              Button(intent: AccionMatixIntent(tipo: "aviso", arg: id)) {
                Pildora(t: d.s("plata_pago_accion"), color: Paleta.verde)
              }.buttonStyle(.plain)
            }
          }
        }
      }
    }
    .widgetURL(enlace("finanzas"))
    .containerBackground(for: .widget) { Paleta.fondo }
  }
}

struct PlataWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "PlataWidget", provider: Proveedor()) { _ in PlataVista() }
      .configurationDisplayName("Plata")
      .description("Cuánto puedes gastar hoy y tu próximo pago.")
      .supportedFamilies([.systemSmall, .systemMedium])
  }
}

// MARK: - Sueño (misma regla que SuenoWidgetProvider.kt)

struct SuenoVista: View {
  let fecha: Date
  let d = DatosMatix()

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      let m = modo()
      HStack(spacing: 6) {
        Eti(t: m.eti)
        Spacer(minLength: 0)
        MatixPose(pose: "duerme")
      }
      Text(m.med).font(.system(size: 16, weight: .bold)).foregroundStyle(Paleta.texto).lineLimit(2)
      if !m.sub.isEmpty { Sub(t: m.sub) }
      // Ya despierto (sin botón): ¿a qué hora te dormiste?, si falta.
      if m.eti == "Buenos días" && m.boton == nil { PreguntaDormido(d: d) }
      Spacer(minLength: 0)
      if let b = m.boton {
        Button(intent: AccionMatixIntent(tipo: b.accion, arg: "")) {
          Pildora(t: b.texto, color: b.color, suave: b.suave).frame(maxWidth: .infinity)
        }.buttonStyle(.plain)
      }
    }
    .widgetURL(enlace("sueno"))
    .containerBackground(for: .widget) { Paleta.fondo }
  }

  struct Boton {
    let texto: String
    let accion: String
    let color: Color
    var suave = false
  }

  func modo() -> (eti: String, med: String, sub: String, boton: Boton?) {
    guard d.s("sueno_hay") == "1" else { return ("Sueño", "Pon tu horario de sueño", "", nil) }
    let hora: Int64 = 3_600_000
    let ahora = Int64(fecha.timeIntervalSince1970 * 1000)
    var acostado = d.n("sueno_acostado_ms")
    var despertado = d.n("sueno_despertado_ms")
    for a in d.cola {
      let en = (a["en"] as? NSNumber)?.int64Value ?? 0
      switch a["t"] as? String {
      case "dormir": acostado = en; despertado = 0
      case "despierto": despertado = en
      default: break
      }
    }
    if despertado > 0 && despertado < acostado { despertado = 0 }
    let diezHoras: Int64 = hora * 10
    let dieciseisHoras: Int64 = hora * 16
    if despertado > 0 && ahora - despertado > diezHoras { acostado = 0; despertado = 0 }
    if acostado > 0 && despertado == 0 && ahora - acostado > dieciseisHoras { acostado = 0 }
    let dormir = d.n("sueno_dormir_ms")
    let antes: Int64 = 30 * 60_000
    let despues: Int64 = hora * 3
    var ventana = false
    for x: Int64 in [d.n("sueno_despertar_ms"), d.n("sueno_desp_hoy_ms")] where x > 0 {
      let desde: Int64 = x - antes
      let hasta: Int64 = x + despues
      if ahora >= desde && ahora <= hasta { ventana = true }
    }
    let horaDormir = d.s("sueno_hora_dormir")
    let alarma = d.s("sueno_alarma")
    if acostado > 0 && despertado == 0 {
      if ventana {
        return ("Buenos días", "Te acostaste \(horaLima(acostado))", "",
          Boton(texto: "Ya estoy despierto", accion: "despierto", color: Paleta.ambar))
      }
      return ("Durmiendo", "desde las \(horaLima(acostado))", alarma.isEmpty ? "" : "Alarma \(alarma)",
        Boton(texto: "Ya estoy despierto", accion: "despierto", color: Paleta.morado, suave: true))
    }
    if despertado > 0 {
      let med = acostado > 0 ? "Dormiste \(duracion(despertado - acostado))" : "Ya estás despierto"
      return ("Buenos días", med, "Hoy duermes a las \(horaDormir)", nil)
    }
    if ventana {
      return ("Buenos días", "Hora de levantarte", "",
        Boton(texto: "Ya estoy despierto", accion: "despierto", color: Paleta.ambar))
    }
    var boton: Boton? = nil
    if dormir > 0 && ahora >= dormir - despues {
      boton = Boton(texto: "Me voy a dormir", accion: "dormir", color: Paleta.morado)
    }
    return ("Sueño", "Tu hora: \(horaDormir)", d.s("sueno_anoche"), boton)
  }

  func horaLima(_ ms: Int64) -> String {
    let f = DateFormatter()
    f.timeZone = TimeZone(identifier: "America/Lima")
    f.dateFormat = "HH:mm"
    return f.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
  }

  func duracion(_ ms: Int64) -> String {
    let total = max(ms / 60_000, 0)
    let h = total / 60
    let m = total % 60
    if h == 0 { return "\(m) min" }
    if m == 0 { return "\(h) h" }
    return "\(h) h \(m) min"
  }
}

struct SuenoWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "SuenoWidget", provider: Proveedor()) { e in SuenoVista(fecha: e.date) }
      .configurationDisplayName("Sueño")
      .description("Me voy a dormir y Ya estoy despierto en un toque.")
      .supportedFamilies([.systemSmall])
  }
}

// MARK: - Agua

struct AguaVista: View {
  let d = DatosMatix()

  var body: some View {
    let vaso = max(d.i("agua_vaso_ml"), 1)
    let meta = max(d.i("agua_meta_ml"), 1)
    let ml: Int = d.i("agua_ml") + mlEnCola()
    VStack(spacing: 6) {
      ZStack {
        Circle().stroke(Paleta.fondoHi, lineWidth: 8)
        Circle().trim(from: 0, to: min(CGFloat(ml) / CGFloat(meta), 1))
          .stroke(Paleta.teal, style: StrokeStyle(lineWidth: 8, lineCap: .round))
          .rotationEffect(.degrees(-90))
        Text(litros(ml)).font(.system(size: 13, weight: .bold)).foregroundStyle(Paleta.texto)
      }.frame(width: 64, height: 64)
      Sub(t: "de \(litros(meta)) · \(ml / vaso) vasos")
      Button(intent: AccionMatixIntent(tipo: "agua", arg: "\(vaso)")) {
        Pildora(t: "+1 vaso", color: Paleta.teal)
      }.buttonStyle(.plain)
    }
    .widgetURL(enlace("nutricion"))
    .containerBackground(for: .widget) { Paleta.fondo }
  }

  /// Vasos tocados que aún no sube la app.
  func mlEnCola() -> Int {
    var total = 0
    for x in d.pendientes("agua") {
      let texto: String = (x["a"] as? String) ?? ""
      total += Int(texto) ?? 0
    }
    return total
  }

  func litros(_ ml: Int) -> String {
    if ml < 1000 { return "\(ml) ml" }
    if ml % 1000 == 0 { return "\(ml / 1000) L" }
    return String(format: "%.1f L", Double(ml) / 1000)
  }
}

struct AguaWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "AguaWidget", provider: Proveedor()) { _ in AguaVista() }
      .configurationDisplayName("Agua")
      .description("Tu agua de hoy, con +1 vaso.")
      .supportedFamilies([.systemSmall])
  }
}

// MARK: - Hoy

struct HoyVista: View {
  @Environment(\.widgetFamily) var familia
  let d = DatosMatix()

  var body: some View {
    let maxFilas = familia == .systemLarge ? 6 : 3
    let n = min(d.i("hoy_count"), 4)
    let filas = (0..<n).filter { i in
      let pl = d.s("hoy_\(i)_payload")
      return !(pl.hasPrefix("tarea:") && d.pendiente("completar", String(pl.dropFirst(6))))
    }.prefix(maxFilas)
    let todoHecho: Bool = filas.isEmpty && d.s("vacio") == "0" && n > 0
    let pose: String = d.poseHoy(todoHecho: todoHecho)
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 6) {
        Eti(t: d.s("fecha").isEmpty ? "Hoy" : "Hoy · \(d.s("fecha"))")
        Spacer(minLength: 0)
        MatixPose(pose: pose)
      }
      if filas.isEmpty {
        Spacer()
        Sub(t: d.s("vacio") == "0" ? "Todo hecho por hoy." : "Abre Matix para ver tu día")
        Spacer()
      }
      ForEach(Array(filas), id: \.self) { i in
        let pl = d.s("hoy_\(i)_payload")
        HStack(spacing: 8) {
          if pl.hasPrefix("tarea:") {
            Button(intent: HechoIntent(tarea: String(pl.dropFirst(6)), nombre: d.s("hoy_\(i)_titulo"))) {
              Circle().stroke(d.s("hoy_\(i)_sub") == "Atrasada" ? Paleta.rojo : Paleta.suave, lineWidth: 2)
                .frame(width: 20, height: 20)
            }.buttonStyle(.plain)
          } else {
            RoundedRectangle(cornerRadius: 2).fill(Paleta.verde).frame(width: 3, height: 26)
              .padding(.horizontal, 8)
          }
          Link(destination: enlace(pl)) {
            VStack(alignment: .leading, spacing: 0) {
              Text(d.s("hoy_\(i)_titulo")).font(.system(size: 14, weight: .medium))
                .foregroundStyle(Paleta.texto).lineLimit(1)
              Sub(t: [d.s("hoy_\(i)_hora"), d.s("hoy_\(i)_sub")].filter { !$0.isEmpty }.joined(separator: " · "))
            }
          }
          Spacer(minLength: 0)
        }
      }
      Spacer(minLength: 0)
      FranjaDeshacer(d: d)
    }
    .widgetURL(enlace("hoy"))
    .containerBackground(for: .widget) { Paleta.fondo }
  }
}

struct HoyWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "HoyWidget", provider: ProveedorDinamico()) { _ in HoyVista() }
      .configurationDisplayName("Hoy")
      .description("Tu día de un vistazo, con Hecho de un toque.")
      .supportedFamilies([.systemMedium, .systemLarge])
  }
}

// MARK: - Anotar

struct AnotarVista: View {
  var body: some View {
    HStack {
      atajo("Tarea", "checkmark.circle", Paleta.azul, "anotar:tarea")
      atajo("Gasto", "wallet.pass", Paleta.verde, "anotar:gasto")
      atajo("Agua", "drop", Paleta.teal, "anotar:agua")
      atajo("Voz", "mic.fill", Paleta.morado, "anotar:voz")
    }
    .containerBackground(for: .widget) { Paleta.fondo }
  }

  func atajo(_ t: String, _ icono: String, _ color: Color, _ payload: String) -> some View {
    Link(destination: enlace(payload)) {
      VStack(spacing: 4) {
        Image(systemName: icono).font(.system(size: 18, weight: .semibold)).foregroundStyle(color)
          .frame(width: 44, height: 44)
          .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 14))
        Sub(t: t)
      }.frame(maxWidth: .infinity)
    }
  }
}

struct AnotarWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "AnotarWidget", provider: Proveedor()) { _ in AnotarVista() }
      .configurationDisplayName("Anotar")
      .description("Anota una tarea, un gasto, agua o por voz en dos toques.")
      .supportedFamilies([.systemMedium])
  }
}

// MARK: - Bundle

@main
struct MatixWidgetsBundle: WidgetBundle {
  var body: some Widget {
    HoyWidget()
    PlataWidget()
    SuenoWidget()
    AguaWidget()
    AnotarWidget()
    // Siguiente y Calendario (MatixWidgetsDinamicos.swift).
    SiguienteWidget()
    CalendarioWidget()
    // Sueño fuera de inicio (SuenoExtras.swift, sesión SUEÑO).
    SuenoBloqueoWidget()
    SuenoActividadWidget()
    if #available(iOS 18.0, *) {
      SuenoDormirControl()
      SuenoDespiertoControl()
    }
  }
}
