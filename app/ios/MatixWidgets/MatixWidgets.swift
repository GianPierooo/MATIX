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

/// La foto que publica Dart (una sola clave, `foto`, en JSON) y, si no está,
/// lo que escribe el propio widget (cola, deshacer, día elegido) o las claves
/// sueltas de versiones viejas. Igual que `DatosWidgets` de Android.
struct DatosMatix {
  let foto: [String: String]
  /// Datos inventados: la galería de widgets del iPhone y las pruebas.
  let demo: Bool

  init() {
    demo = false
    let t: String = UserDefaults(suiteName: kGrupoMatix)?.string(forKey: "foto") ?? ""
    let o = t.data(using: .utf8).flatMap { try? JSONSerialization.jsonObject(with: $0) }
    foto = (o as? [String: String]) ?? [:]
  }

  init(demo datos: [String: String]) {
    demo = true
    foto = datos
  }

  func s(_ k: String) -> String {
    if let v = foto[k] { return v }
    if demo { return "" }
    return UserDefaults(suiteName: kGrupoMatix)?.string(forKey: k) ?? ""
  }

  func json(_ k: String) -> Any? {
    guard let data = s(k).data(using: .utf8), !data.isEmpty else { return nil }
    return try? JSONSerialization.jsonObject(with: data)
  }

  func n(_ k: String) -> Int64 { Int64(s(k)) ?? 0 }
  func i(_ k: String) -> Int { Int(s(k)) ?? 0 }

  var cola: [[String: Any]] {
    (json("cola") as? [[String: Any]]) ?? []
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
    imagen.scaledToFit().frame(width: tam, height: tam).accessibilityHidden(true)
  }

  /// Con la pantalla teñida o transparente (iOS 18+), Matix conserva sus
  /// colores; si no, quedaría una mancha blanca.
  @ViewBuilder
  var imagen: some View {
    if #available(iOS 18.0, *) {
      Image(imagenPose(pose)).resizable().widgetAccentedRenderingMode(.fullColor)
    } else {
      Image(imagenPose(pose)).resizable()
    }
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
  static let base = Color.matix(0xFFFFFF, 0x121727)
  static let texto = Color.matix(0x0F172A, 0xF1F4FA)
  static let suave = Color.matix(0x5B6478, 0x9BA5BB)
  /// Lo que falta de un anillo o una barra, y los botones secundarios.
  static let pista = Paleta.texto.opacity(0.10)
  static let panel = Paleta.texto.opacity(0.06)
  static let azul = Color.matix(0x1A66DB, 0x6BA6FF)
  static let verde = Color.matix(0x0B7A43, 0x3DDC91)
  static let rojo = Color.matix(0xD42A3C, 0xFF6F7D)
  static let ambar = Color.matix(0x9A5B00, 0xF2B955)
  static let morado = Color.matix(0x6B4FD8, 0xB49CFF)
  static let teal = Color.matix(0x0B7474, 0x4FD8D8)
  static let naranja = Color.matix(0xB84B2A, 0xFF9A76)
  static let sobreColor = Color.matix(0xFFFFFF, 0x0B0F1A)
  // Sueño: iguales en claro y oscuro.
  static let nocheTexto = Color.matix(0xF4F2FF, 0xF4F2FF)
  static let nocheSuave = Color.matix(0xB9B4DE, 0xB9B4DE)
  static let nocheBoton = Color.matix(0xD9CEFF, 0xD9CEFF)
  static let nocheSobre = Color.matix(0x1C1746, 0x1C1746)
  static let albaTexto = Color.matix(0x3A1D0A, 0x3A1D0A)
  static let albaSuave = Color.matix(0x7A4326, 0x7A4326)
  static let albaSobre = Color.matix(0xFFF3E4, 0xFFF3E4)
}

/// El fondo de cada área: base limpia con luz del color del área en una
/// esquina; Sueño tiene su cielo de noche y su amanecer.
enum Fondo {
  case azul, verde, teal, morado, naranja, neutro, noche, alba

  var luz: Color {
    switch self {
    case .azul: return .matix(0xDCE8FD, 0x1B3158)
    case .verde: return .matix(0xD8F0E3, 0x123D35)
    case .teal: return .matix(0xD5EEEF, 0x123E48)
    case .morado: return .matix(0xE6DFFC, 0x2E2A5C)
    case .naranja: return .matix(0xFBE3DA, 0x472A27)
    default: return .matix(0xE9EEF8, 0x20283F)
    }
  }
}

struct FondoVista: View {
  let f: Fondo

  var body: some View {
    switch f {
    case .noche:
      ZStack {
        LinearGradient(
          colors: [.matix(0x2A2466, 0x2A2466), .matix(0x12102F, 0x12102F)],
          startPoint: .topLeading, endPoint: .bottomTrailing)
        RadialGradient(
          colors: [Color.matix(0x4B3F9E, 0x4B3F9E).opacity(0.6), .clear],
          center: UnitPoint(x: 0.9, y: 0), startRadius: 0, endRadius: 150)
        estrellas
      }
    case .alba:
      LinearGradient(
        colors: [.matix(0xFFE3B0, 0xFFE3B0), .matix(0xFFB98F, 0xFFB98F), .matix(0xF59BA6, 0xF59BA6)],
        startPoint: .topLeading, endPoint: .bottomTrailing)
    default:
      LinearGradient(
        stops: [
          .init(color: Paleta.base, location: 0), .init(color: Paleta.base, location: 0.35),
          .init(color: f.luz, location: 1),
        ],
        startPoint: .topLeading, endPoint: .bottomTrailing)
    }
  }

  var estrellas: some View {
    Canvas { c, t in
      let puntos: [(CGFloat, CGFloat, Double)] = [
        (0.42, 0.13, 0.4), (0.68, 0.22, 0.6), (0.55, 0.07, 0.3), (0.94, 0.46, 0.5),
        (0.30, 0.36, 0.3), (0.80, 0.62, 0.3), (0.12, 0.09, 0.4),
      ]
      for (x, y, a) in puntos {
        let r = CGRect(x: x * t.width, y: y * t.height, width: 2, height: 2)
        c.fill(Path(ellipseIn: r), with: .color(.white.opacity(a)))
      }
    }
  }
}

// MARK: - Piezas

/// Rótulo chico, con su ícono si lo tiene.
struct Eti: View {
  let t: String
  var icono: String? = nil
  var tinte: Color = Paleta.suave
  var color: Color = Paleta.suave

  var body: some View {
    HStack(spacing: 5) {
      if let i = icono {
        Image(systemName: i).font(.system(size: 12, weight: .semibold)).foregroundStyle(tinte)
      }
      Text(t).font(.system(size: 13, weight: .medium)).foregroundStyle(color)
        .lineLimit(1).minimumScaleFactor(0.85)
    }
  }
}

struct Sub: View {
  let t: String
  var color: Color = Paleta.suave
  var body: some View {
    Text(t).font(.system(size: 13)).monospacedDigit().foregroundStyle(color)
      .lineLimit(1).minimumScaleFactor(0.85)
  }
}

struct Titulo: View {
  let t: String
  var tam: CGFloat = 17
  var lineas = 1
  var body: some View {
    Text(t).font(.system(size: tam, weight: .bold)).foregroundStyle(Paleta.texto)
      .lineLimit(lineas).minimumScaleFactor(0.75)
  }
}

/// El dato grande: el número manda y su unidad va a la mitad ("S/ 48.50",
/// "7 h 16 min", "62%").
struct Hero: View {
  let t: String
  var tam: CGFloat = 36
  var color: Color = Paleta.texto

  var body: some View {
    Text(cifra).foregroundStyle(color).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
      .widgetAccentable()
  }

  var cifra: AttributedString {
    var a = AttributedString(t)
    a.font = .system(size: tam, weight: .bold, design: .rounded)
    let patron = "S/\\s?|\\.\\d\\d$|(?<=\\d) ?(?:h|min|%|L)(?![a-z])"
    guard let re = try? NSRegularExpression(pattern: patron) else { return a }
    for m in re.matches(in: t, range: NSRange(t.startIndex..., in: t)) {
      if let r = Range(m.range, in: t), let ra = Range(r, in: a) {
        a[ra].font = .system(size: tam * 0.5, weight: .bold, design: .rounded)
      }
    }
    return a
  }
}

/// La forma de un botón. Con la pantalla teñida o transparente el sistema
/// pinta todo de un color, así que ahí el relleno pasa a translúcido (si no,
/// el texto desaparece).
struct Pildora: View {
  @Environment(\.widgetRenderingMode) var modo
  let t: String
  var fondo: Color? = nil
  var sobre: Color? = nil
  var alto: CGFloat = 32
  var ancha = false
  var margen: CGFloat = 12

  var body: some View {
    let lleno: Bool = modo == .fullColor
    Text(t).font(.system(size: 14, weight: .bold))
      .foregroundStyle(lleno ? (sobre ?? (fondo == nil ? Paleta.texto : Paleta.sobreColor)) : Color.white)
      .lineLimit(1).minimumScaleFactor(0.7)
      .padding(.horizontal, margen)
      .frame(maxWidth: ancha ? .infinity : nil).frame(height: alto)
      .background(lleno ? (fondo ?? Paleta.pista) : Color.white.opacity(fondo == nil ? 0.12 : 0.25), in: Capsule())
  }
}

struct Anillo: View {
  let avance: Double
  let color: Color
  var grosor: CGFloat = 10

  var body: some View {
    ZStack {
      Circle().stroke(Paleta.pista, lineWidth: grosor)
      Circle().trim(from: 0, to: avance <= 0 ? 0 : min(max(avance, 0.012), 1))
        .stroke(color, style: StrokeStyle(lineWidth: grosor, lineCap: .round))
        .rotationEffect(.degrees(-90)).widgetAccentable()
    }
    .padding(grosor / 2)
  }
}

struct Barra: View {
  let avance: Double
  let color: Color

  var body: some View {
    GeometryReader { g in
      ZStack(alignment: .leading) {
        Capsule().fill(Paleta.pista)
        Capsule().fill(color).frame(width: g.size.width * min(max(avance, 0), 1)).widgetAccentable()
      }
    }.frame(height: 6)
  }
}

/// Sin nada que mostrar: Matix, qué pasa y qué hacer.
struct Vacio: View {
  let familia: WidgetFamily
  let pose: String
  let titulo: String
  var sub = ""
  /// Texto y destino. En el chico no hay enlaces: el toque abre el widget.
  var boton: (String, String, Color)? = nil

  var body: some View {
    if familia == .systemSmall {
      VStack(alignment: .leading, spacing: 4) {
        MatixPose(pose: pose, tam: 48)
        Spacer(minLength: 0)
        Titulo(t: titulo, tam: 15, lineas: 2)
        if !sub.isEmpty {
          Text(sub).font(.system(size: 12)).foregroundStyle(Paleta.suave).lineLimit(2)
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    } else {
      HStack(spacing: 14) {
        MatixPose(pose: pose, tam: 64)
        VStack(alignment: .leading, spacing: 4) {
          Titulo(t: titulo, lineas: 2)
          if !sub.isEmpty { Sub(t: sub) }
          if let b = boton {
            Link(destination: enlace(b.1)) { Pildora(t: b.0, fondo: b.2) }.padding(.top, 4)
          }
        }
        Spacer(minLength: 0)
      }.frame(maxHeight: .infinity)
    }
  }
}

/// Botón que corre una acción de la cola sin abrir la app.
struct BotonAccion: View {
  let t: String
  let tipo: String
  var arg = ""
  var fondo: Color? = nil
  var sobre: Color? = nil
  var ancha = false
  var margen: CGFloat = 12

  var body: some View {
    Button(intent: AccionMatixIntent(tipo: tipo, arg: arg)) {
      Pildora(t: t, fondo: fondo, sobre: sobre, ancha: ancha, margen: margen)
    }.buttonStyle(.plain)
  }
}

extension View {
  /// Lo que lleva todo widget: adónde va el toque y su fondo.
  func tarjeta(_ payload: String, _ f: Fondo) -> some View {
    #if GALERIA
      padding(16).background(FondoVista(f: f))
    #else
      widgetURL(enlace(payload)).containerBackground(for: .widget) { FondoVista(f: f) }
    #endif
  }
}

// MARK: - Línea de tiempo

struct Entrada: TimelineEntry {
  let date: Date
  var demo = false

  /// En la galería del iPhone se ven datos inventados, no los tuyos.
  var d: DatosMatix { demo ? DatosMatix(demo: datosDemo()) : DatosMatix() }
}

/// Las fotos las empuja la app; aquí solo se repinta cada 30 min (lo que
/// depende de la hora, como el botón de Sueño).
struct Proveedor: TimelineProvider {
  func placeholder(in context: Context) -> Entrada { Entrada(date: Date(), demo: true) }

  func getSnapshot(in context: Context, completion: @escaping (Entrada) -> Void) {
    completion(Entrada(date: Date(), demo: context.isPreview))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<Entrada>) -> Void) {
    let ahora = Date()
    let entradas = (0..<5).map { Entrada(date: ahora.addingTimeInterval(Double($0) * 1800)) }
    completion(Timeline(entries: entradas, policy: .after(ahora.addingTimeInterval(9000))))
  }
}

/// Pasa el tamaño a cada vista como dato, para poder pintarlas también fuera
/// de WidgetKit (la galería de pruebas).
struct ConTamano<V: View>: View {
  @Environment(\.widgetFamily) var familia
  @ViewBuilder let hacer: (WidgetFamily) -> V
  var body: some View { hacer(familia) }
}

// MARK: - Plata

struct PlataVista: View {
  let familia: WidgetFamily
  let d: DatosMatix

  var body: some View {
    let hay: Bool = d.s("plata_hay") == "1"
    let neg: Bool = d.s("plata_neg") == "1"
    Group {
      if !hay {
        Vacio(
          familia: familia, pose: "feliz", titulo: "Cuánto puedes gastar hoy",
          sub: "Mira Finanzas", boton: ("+ Gasto", "anotar:gasto", Paleta.verde))
      } else if familia == .systemSmall {
        chico(neg)
      } else {
        mediano(neg)
      }
    }
    .tarjeta("finanzas", hay && neg ? .naranja : .verde)
  }

  func chico(_ neg: Bool) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Eti(t: d.s("plata_eti_corta"), icono: "creditcard.fill", tinte: Paleta.verde)
      Spacer(minLength: 0)
      Hero(t: d.s("plata_monto_corto"), tam: 40, color: neg ? Paleta.rojo : Paleta.texto)
      Sub(t: d.s("plata_sub"))
      Spacer(minLength: 0)
      if d.s("plata_pago_hay") == "1" {
        Text(d.s("plata_pago_titulo")).font(.system(size: 13, weight: .semibold))
          .foregroundStyle(Paleta.texto).lineLimit(1)
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
  }

  func mediano(_ neg: Bool) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .top) {
        VStack(alignment: .leading, spacing: 0) {
          Eti(t: d.s("plata_eti"), icono: "creditcard.fill", tinte: Paleta.verde)
          Hero(t: d.s("plata_monto"), color: neg ? Paleta.rojo : Paleta.texto)
          Sub(t: d.s("plata_sub"))
        }
        Spacer(minLength: 8)
        VStack(alignment: .trailing, spacing: 6) {
          Link(destination: enlace("anotar:gasto")) { Pildora(t: "+ Gasto") }
          // El tipo de cambio (solo con cuentas en dólares), en ámbar si no
          // es el de hoy. Igual que PlataWidgetProvider.kt.
          if !d.s("plata_tc").isEmpty {
            Text(d.s("plata_tc")).font(.system(size: 11)).multilineTextAlignment(.trailing)
              .foregroundStyle(d.s("plata_tc_viejo") == "1" ? Paleta.ambar : Paleta.suave).lineLimit(2)
          }
        }
      }
      Spacer(minLength: 4)
      if d.s("plata_pago_hay") == "1" { pago }
    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
  }

  var pago: some View {
    HStack(spacing: 8) {
      Link(destination: enlace(d.s("plata_pago_ruta").isEmpty ? "pagos" : d.s("plata_pago_ruta"))) {
        VStack(alignment: .leading, spacing: 0) {
          Text(d.s("plata_pago_titulo")).font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Paleta.texto).lineLimit(1)
          Text(d.s("plata_pago_sub")).font(.system(size: 12)).foregroundStyle(Paleta.suave).lineLimit(1)
        }
      }
      Spacer(minLength: 0)
      let id: String = d.s("plata_pago_id")
      let accion: String = d.s("plata_pago_accion")
      if !id.isEmpty && !accion.isEmpty {
        if d.pendiente("aviso", id) {
          Pildora(t: "Listo")
        } else {
          BotonAccion(t: accion, tipo: "aviso", arg: id, fondo: Paleta.verde)
        }
      }
    }
  }
}

struct PlataWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "PlataWidget", provider: Proveedor()) { e in
      ConTamano { PlataVista(familia: $0, d: e.d) }
    }
    .configurationDisplayName("Plata")
    .description("Cuánto puedes gastar hoy y tu próximo pago.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

// MARK: - Sueño (misma regla que SuenoWidgetProvider.kt)

/// En qué momento de la noche o la mañana estás. Lo usan el widget de inicio y
/// el de la pantalla de bloqueo (SuenoExtras.swift).
struct EstadoSueno {
  enum Caso { case sinHorario, noche, durmiendo, manana, despierto }

  struct Boton {
    let texto: String
    let accion: String
    var suave = false
  }

  var caso: Caso
  var eti: String
  var hero: String
  var sub = ""
  var boton: Boton? = nil

  var alba: Bool { caso == .manana || caso == .despierto }

  static func leer(_ d: DatosMatix, _ fecha: Date) -> EstadoSueno {
    guard d.s("sueno_hay") == "1" else {
      return EstadoSueno(caso: .sinHorario, eti: "Sueño", hero: "Pon tu horario")
    }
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
    var ventana: Int64 = 0
    for x: Int64 in [d.n("sueno_despertar_ms"), d.n("sueno_desp_hoy_ms")] where x > 0 {
      let desde: Int64 = x - antes
      let hasta: Int64 = x + despues
      if ahora >= desde && ahora <= hasta { ventana = x }
    }
    let horaDormir = d.s("sueno_hora_dormir")
    let alarma = d.s("sueno_alarma")
    if despertado > 0 {
      return EstadoSueno(
        caso: .despierto,
        eti: acostado > 0 ? "Dormiste" : "Despierto desde",
        hero: acostado > 0 ? duracion(despertado - acostado) : horaLimaMs(despertado),
        sub: "Hoy a las \(horaDormir)")
    }
    if ventana > 0 {
      return EstadoSueno(
        caso: .manana, eti: "Buenos días", hero: horaLimaMs(ventana),
        sub: acostado > 0 ? "Te acostaste \(horaLimaMs(acostado))" : "Hora de levantarte",
        boton: Boton(texto: "Ya desperté", accion: "despierto"))
    }
    if acostado > 0 {
      return EstadoSueno(
        caso: .durmiendo, eti: "Duermes desde", hero: horaLimaMs(acostado),
        sub: alarma.isEmpty ? "" : "Alarma \(alarma)",
        boton: Boton(texto: "Ya desperté", accion: "despierto", suave: true))
    }
    var e = EstadoSueno(caso: .noche, eti: "Hora de dormir", hero: horaDormir, sub: d.s("sueno_anoche"))
    if dormir > 0 && ahora >= dormir - despues {
      e.boton = Boton(texto: "Me voy a dormir", accion: "dormir")
    }
    return e
  }

  static func duracion(_ ms: Int64) -> String {
    let total = max(ms / 60_000, 0)
    let h = total / 60
    let m = total % 60
    if h == 0 { return "\(m) min" }
    if m == 0 { return "\(h) h" }
    return "\(h) h \(m) min"
  }
}

struct SuenoVista: View {
  let familia: WidgetFamily
  let fecha: Date
  let d: DatosMatix

  var body: some View {
    let e = EstadoSueno.leer(d, fecha)
    Group {
      if e.caso == .sinHorario {
        Vacio(
          familia: familia, pose: "duerme", titulo: "Pon tu horario de sueño",
          sub: "Y Matix te avisa cuándo")
      } else {
        contenido(e)
      }
    }
    .tarjeta("sueno", e.caso == .sinHorario ? .morado : (e.alba ? .alba : .noche))
  }

  func contenido(_ e: EstadoSueno) -> some View {
    let texto: Color = e.alba ? Paleta.albaTexto : Paleta.nocheTexto
    let suave: Color = e.alba ? Paleta.albaSuave : Paleta.nocheSuave
    let horas: [(String, String)] = e.caso == .despierto ? opciones : []
    let chico: Bool = familia == .systemSmall
    return VStack(alignment: .leading, spacing: 2) {
      HStack(alignment: .top) {
        VStack(alignment: .leading, spacing: 0) {
          Eti(t: e.eti, icono: e.alba ? "sun.max.fill" : "moon.stars.fill", tinte: suave, color: suave)
          Hero(t: e.hero, tam: chico ? 34 : 38, color: texto)
          if horas.isEmpty && !e.sub.isEmpty { Sub(t: e.sub, color: suave) }
        }
        if !chico {
          Spacer(minLength: 8)
          MatixPose(pose: e.alba ? "feliz" : "duerme", tam: 56)
        }
      }
      Spacer(minLength: 0)
      if !horas.isEmpty {
        Text(pregunta(chico)).font(.system(size: 12, weight: .medium)).foregroundStyle(suave)
          .lineLimit(1).minimumScaleFactor(0.8)
        HStack(spacing: 6) {
          ForEach(horas.prefix(chico ? 2 : 4), id: \.1) { h in
            BotonAccion(
              t: chico ? String(h.0.prefix { $0 != " " }) : h.0,
              tipo: d.s("dormido_tipo").isEmpty ? "dormido" : d.s("dormido_tipo"), arg: h.1,
              fondo: Color.white.opacity(0.45), sobre: texto, ancha: true, margen: 5)
          }
        }
      } else if let b = e.boton {
        let lleno: Color = e.alba ? Paleta.albaTexto : Paleta.nocheBoton
        let sobre: Color = e.alba ? Paleta.albaSobre : Paleta.nocheSobre
        BotonAccion(
          t: b.texto, tipo: b.accion, fondo: b.suave ? Color.white.opacity(0.18) : lleno,
          sobre: b.suave ? texto : sobre, ancha: true)
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
  }

  func pregunta(_ chico: Bool) -> String {
    if d.s("dormido_est") == "1" { return "¿Te dormiste a esta hora?" }
    return chico ? "¿A qué hora dormiste?" : "¿A qué hora te dormiste?"
  }

  /// Horas de un toque cuando a la última noche le falta a qué hora se durmió
  /// y no se contestó ya (igual que en Android): texto y argumento.
  var opciones: [(String, String)] {
    let cola: [String] = d.cola.map { ($0["t"] as? String) ?? "" }
    let contestado: Bool = ["despierto", "dormido", "completar_dormir"].contains { cola.contains($0) }
    if d.s("dormido_preg") != "1" || contestado { return [] }
    return (0..<min(max(d.i("dormido_n"), 0), 4)).map { (d.s("dormido_hora_\($0)"), d.s("dormido_arg_\($0)")) }
  }
}

struct SuenoWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "SuenoWidget", provider: Proveedor()) { e in
      ConTamano { SuenoVista(familia: $0, fecha: e.date, d: e.d) }
    }
    .configurationDisplayName("Sueño")
    .description("Me voy a dormir y Ya desperté en un toque.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

// MARK: - Agua y comida

struct AguaVista: View {
  let familia: WidgetFamily
  let d: DatosMatix

  var body: some View {
    let vaso: Int = d.i("agua_vaso_ml") > 0 ? d.i("agua_vaso_ml") : 250
    let meta: Int = d.i("agua_meta_ml") > 0 ? d.i("agua_meta_ml") : 2000
    let ml: Int = d.i("agua_ml") + mlEnCola()
    HStack(spacing: 18) {
      VStack(spacing: 8) {
        ZStack {
          Anillo(avance: Double(ml) / Double(meta), color: Paleta.teal, grosor: 9)
          VStack(spacing: 0) {
            Hero(t: litros(ml), tam: 21)
            Text(ml >= meta ? "Meta lista" : "de \(litros(meta))").font(.system(size: 11))
              .foregroundStyle(Paleta.suave)
          }.padding(12)
        }.aspectRatio(1, contentMode: .fit)
        BotonAccion(t: "+1 vaso", tipo: "agua", arg: "\(vaso)", fondo: Paleta.teal, ancha: true)
      }.frame(maxWidth: familia == .systemSmall ? .infinity : 110)
      if familia != .systemSmall {
        VStack(alignment: .leading, spacing: 14) {
          macro("Calorías", d.i("kcal"), d.i("kcal_meta"), "", Paleta.ambar)
          macro("Proteína", d.i("prot"), d.i("prot_meta"), " g", Paleta.morado)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .tarjeta("nutricion", .teal)
  }

  func macro(_ t: String, _ hay: Int, _ meta: Int, _ u: String, _ color: Color) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Eti(t: t)
      HStack(alignment: .firstTextBaseline, spacing: 4) {
        Text("\(miles(hay))\(u)").font(.system(size: 20, weight: .bold, design: .rounded))
          .foregroundStyle(Paleta.texto)
        if meta > 0 { Sub(t: "de \(miles(meta))\(u)") }
      }
      if meta > 0 { Barra(avance: Double(hay) / Double(meta), color: color) }
    }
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

  func miles(_ n: Int) -> String {
    n < 1000 ? "\(n)" : "\(n / 1000),\(String(format: "%03d", n % 1000))"
  }

  func litros(_ ml: Int) -> String {
    let dl: Int = Int((Double(ml) / 100).rounded())
    return dl % 10 == 0 ? "\(dl / 10) L" : "\(dl / 10).\(dl % 10) L"
  }
}

struct AguaWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "AguaWidget", provider: Proveedor()) { e in
      ConTamano { AguaVista(familia: $0, d: e.d) }
    }
    .configurationDisplayName("Agua y comida")
    .description("Tu agua de hoy con +1 vaso, calorías y proteína.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

// MARK: - Anotar

struct AnotarVista: View {
  var body: some View {
    HStack(spacing: 8) {
      atajo("Tarea", "checkmark.circle.fill", Paleta.azul, "anotar:tarea")
      atajo("Gasto", "creditcard.fill", Paleta.verde, "anotar:gasto")
      atajo("Agua", "drop.fill", Paleta.teal, "anotar:agua")
      atajo("Voz", "mic.fill", Paleta.morado, "anotar:voz")
    }
    .tarjeta("anotar:tarea", .neutro)
  }

  func atajo(_ t: String, _ icono: String, _ color: Color, _ payload: String) -> some View {
    Link(destination: enlace(payload)) {
      VStack(spacing: 8) {
        Image(systemName: icono).font(.system(size: 26, weight: .semibold)).foregroundStyle(color)
          .frame(height: 30).widgetAccentable()
        Text(t).font(.system(size: 13, weight: .semibold)).foregroundStyle(Paleta.texto).lineLimit(1)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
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

#if !GALERIA
@main
struct MatixWidgetsBundle: WidgetBundle {
  var body: some Widget {
    // Siguiente, Calendario y Hoy (MatixWidgetsDinamicos.swift).
    SiguienteWidget()
    CalendarioWidget()
    HoyWidget()
    SuenoWidget()
    AnotarWidget()
    PlataWidget()
    AguaWidget()
    // Meta, Entreno y Pregúntale (MatixWidgetsMas.swift).
    MasWidgets().body
    // Sueño fuera de inicio (SuenoExtras.swift, sesión SUEÑO).
    SuenoBloqueoWidget()
    SuenoActividadWidget()
    if #available(iOS 18.0, *) {
      SuenoDormirControl()
      SuenoDespiertoControl()
    }
  }
}
#endif
